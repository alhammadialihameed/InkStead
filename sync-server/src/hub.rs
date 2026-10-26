// SPDX-License-Identifier: AGPL-3.0-or-later

//! In-memory routing between open connections: who is subscribed to which
//! space, and which connections belong to which device and person.

use std::collections::{HashMap, HashSet};
use std::sync::atomic::{AtomicU16, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};

use inkstead_sync_proto::v1::{Envelope, ServerMsg};
use tokio::sync::{Notify, mpsc, watch};

use crate::metrics::Metrics;

pub type ConnId = u64;

/// Capacity of a connection's outgoing queue (live messages and replies).
pub const QUEUE: usize = 4096;

/// Something for a connection's writer task.
#[derive(Debug)]
pub enum Outbound {
    Msg(ServerMsg),
    /// A new message in a subscribed space.
    Live {
        space: Vec<u8>,
        env: Arc<Envelope>,
    },
    /// Send everything after `since`, then go live for the space.
    CatchUp {
        space: Vec<u8>,
        since: u64,
        role: i32,
    },
    Unsubscribed(Vec<u8>),
    Close {
        code: u16,
        reason: &'static str,
    },
}

/// Closes a connection from outside, even when its queue is full.
#[derive(Default)]
pub struct Kill {
    code: AtomicU16,
    notify: Notify,
}

impl Kill {
    pub fn kill(&self, code: u16) {
        let _ = self
            .code
            .compare_exchange(0, code, Ordering::SeqCst, Ordering::SeqCst);
        self.notify.notify_waiters();
    }

    /// Resolves with the close code once [`Kill::kill`] was called.
    pub async fn wait(&self) -> u16 {
        loop {
            let notified = self.notify.notified();
            tokio::pin!(notified);
            notified.as_mut().enable();
            let code = self.code.load(Ordering::SeqCst);
            if code != 0 {
                return code;
            }
            notified.await;
        }
    }
}

#[derive(Clone)]
pub struct ConnHandle {
    pub id: ConnId,
    pub device: Vec<u8>,
    pub person: Vec<u8>,
    tx: mpsc::Sender<Outbound>,
    kill: Arc<Kill>,
}

impl ConnHandle {
    /// Queues a message; a full queue closes the connection (the device
    /// reconnects and resumes from its last seq).
    pub fn send(&self, out: Outbound) {
        if let Err(mpsc::error::TrySendError::Full(_)) = self.tx.try_send(out) {
            self.kill.kill(4008);
        }
    }

    pub fn kill(&self, code: u16) {
        self.kill.kill(code);
    }
}

#[derive(Default)]
struct Inner {
    conns: HashMap<ConnId, ConnHandle>,
    spaces: HashMap<Vec<u8>, HashSet<ConnId>>,
    heads: HashMap<Vec<u8>, watch::Sender<u64>>,
}

pub struct Hub {
    inner: Mutex<Inner>,
    next_id: AtomicU64,
    metrics: Arc<Metrics>,
}

impl Hub {
    pub fn new(metrics: Arc<Metrics>) -> Hub {
        Hub {
            inner: Mutex::default(),
            next_id: AtomicU64::new(1),
            metrics,
        }
    }

    fn lock(&self) -> std::sync::MutexGuard<'_, Inner> {
        self.inner.lock().expect("hub lock")
    }

    pub fn register(
        &self,
        device: Vec<u8>,
        person: Vec<u8>,
    ) -> (ConnHandle, mpsc::Receiver<Outbound>, Arc<Kill>) {
        let (tx, rx) = mpsc::channel(QUEUE);
        let kill = Arc::new(Kill::default());
        let handle = ConnHandle {
            id: self.next_id.fetch_add(1, Ordering::Relaxed),
            device,
            person,
            tx,
            kill: kill.clone(),
        };
        self.lock().conns.insert(handle.id, handle.clone());
        (handle, rx, kill)
    }

    pub fn unregister(&self, id: ConnId) {
        let mut inner = self.lock();
        inner.conns.remove(&id);
        inner.spaces.retain(|_, set| {
            set.remove(&id);
            !set.is_empty()
        });
    }

    pub fn subscribe(&self, id: ConnId, space: &[u8]) {
        self.lock()
            .spaces
            .entry(space.to_vec())
            .or_default()
            .insert(id);
    }

    pub fn unsubscribe(&self, id: ConnId, space: &[u8]) {
        let mut inner = self.lock();
        if let Some(set) = inner.spaces.get_mut(space) {
            set.remove(&id);
            if set.is_empty() {
                inner.spaces.remove(space);
            }
        }
    }

    pub fn is_subscribed(&self, id: ConnId, space: &[u8]) -> bool {
        self.lock()
            .spaces
            .get(space)
            .is_some_and(|set| set.contains(&id))
    }

    pub fn subscribers(&self, space: &[u8]) -> Vec<ConnHandle> {
        let inner = self.lock();
        inner
            .spaces
            .get(space)
            .map(|set| {
                set.iter()
                    .filter_map(|id| inner.conns.get(id).cloned())
                    .collect()
            })
            .unwrap_or_default()
    }

    /// Forwards a stored message to the space's subscribers, except the
    /// connection that sent it.
    pub fn forward(&self, env: Arc<Envelope>, except: Option<ConnId>) {
        let targets = self.subscribers(&env.space_id);
        for conn in targets {
            if Some(conn.id) == except {
                continue;
            }
            Metrics::inc(&self.metrics.messages_forwarded_total);
            conn.send(Outbound::Live {
                space: env.space_id.clone(),
                env: env.clone(),
            });
        }
        self.set_head(&env.space_id, env.seq);
    }

    /// Forwards an ephemeral message. Slow receivers just miss it.
    pub fn forward_awareness(&self, space: &[u8], msg: ServerMsg, except: ConnId) {
        for conn in self.subscribers(space) {
            if conn.id == except {
                continue;
            }
            match conn.tx.try_send(Outbound::Msg(msg.clone())) {
                Ok(()) => Metrics::inc(&self.metrics.awareness_forwarded_total),
                Err(_) => Metrics::inc(&self.metrics.awareness_dropped_total),
            }
        }
    }

    pub fn device_conns(&self, device: &[u8]) -> Vec<ConnHandle> {
        self.lock()
            .conns
            .values()
            .filter(|c| c.device == device)
            .cloned()
            .collect()
    }

    pub fn person_conns(&self, person: &[u8]) -> Vec<ConnHandle> {
        self.lock()
            .conns
            .values()
            .filter(|c| c.person == person)
            .cloned()
            .collect()
    }

    pub fn is_online(&self, device: &[u8]) -> bool {
        self.lock().conns.values().any(|c| c.device == device)
    }

    /// Closes every connection (server shutdown).
    pub fn close_all(&self, code: u16) {
        for conn in self.lock().conns.values() {
            conn.kill(code);
        }
    }

    /// A receiver that changes whenever a message is stored in the space
    /// (used by long polling).
    pub fn watch_head(&self, space: &[u8], current: u64) -> watch::Receiver<u64> {
        let mut inner = self.lock();
        inner
            .heads
            .entry(space.to_vec())
            .or_insert_with(|| watch::channel(current).0)
            .subscribe()
    }

    fn set_head(&self, space: &[u8], seq: u64) {
        let mut inner = self.lock();
        if let Some(tx) = inner.heads.get(space) {
            if tx.receiver_count() == 0 {
                inner.heads.remove(space);
            } else {
                tx.send_replace(seq);
            }
        }
    }

    pub fn cleanup(&self) {
        self.lock().heads.retain(|_, tx| tx.receiver_count() > 0);
    }
}
