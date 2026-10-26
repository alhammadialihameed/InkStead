// SPDX-License-Identifier: AGPL-3.0-or-later

//! Group commit (SYN-14): one task appends all pending messages in one
//! transaction, then forwards them and answers the senders. Messages that
//! arrive while a transaction runs go into the next one, so a busy server
//! makes few syncs and an idle one adds no delay.

use std::sync::Arc;

use tokio::sync::{mpsc, oneshot};

use crate::hub::{ConnId, Hub};
use crate::metrics::Metrics;
use crate::store::{AppendError, Appended, NewMessage, Store};

/// Most messages in one transaction.
const MAX_BATCH: usize = 256;

pub type CommitResults = Vec<Result<Appended, AppendError>>;

struct Request {
    messages: Vec<NewMessage>,
    origin: Option<ConnId>,
    reply: oneshot::Sender<CommitResults>,
}

#[derive(Clone)]
pub struct Committer {
    tx: mpsc::Sender<Request>,
}

impl Committer {
    pub fn start(
        store: Arc<dyn Store>,
        hub: Arc<Hub>,
        metrics: Arc<Metrics>,
        max_space_bytes: u64,
    ) -> Committer {
        let (tx, rx) = mpsc::channel::<Request>(1024);
        tokio::spawn(run(rx, store, hub, metrics, max_space_bytes));
        Committer { tx }
    }

    /// Stores messages; resolves once they are durable (or refused).
    pub async fn submit(&self, messages: Vec<NewMessage>, origin: Option<ConnId>) -> CommitResults {
        let count = messages.len();
        let (reply, rx) = oneshot::channel();
        if self
            .tx
            .send(Request {
                messages,
                origin,
                reply,
            })
            .await
            .is_err()
        {
            return vec![Err(AppendError::Unavailable); count];
        }
        rx.await
            .unwrap_or_else(|_| vec![Err(AppendError::Unavailable); count])
    }
}

async fn run(
    mut rx: mpsc::Receiver<Request>,
    store: Arc<dyn Store>,
    hub: Arc<Hub>,
    metrics: Arc<Metrics>,
    max_space_bytes: u64,
) {
    while let Some(first) = rx.recv().await {
        let mut count = first.messages.len();
        let mut batch = vec![first];
        while count < MAX_BATCH {
            match rx.try_recv() {
                Ok(req) => {
                    count += req.messages.len();
                    batch.push(req);
                }
                Err(_) => break,
            }
        }
        let mut all = Vec::with_capacity(count);
        let mut replies = Vec::with_capacity(batch.len());
        for req in batch {
            all.extend(req.messages.iter().cloned());
            replies.push((req.messages, req.origin, req.reply));
        }
        let results = store.append_batch(all, max_space_bytes).await;
        Metrics::inc(&metrics.commit_batches_total);
        let mut results = results.into_iter();
        for (messages, origin, reply) in replies {
            let mine: CommitResults = results.by_ref().take(messages.len()).collect();
            for (msg, result) in messages.into_iter().zip(&mine) {
                match result {
                    Ok(appended) if !appended.duplicate => {
                        Metrics::inc(&metrics.messages_stored_total);
                        Metrics::add(
                            &metrics.message_bytes_total,
                            msg.env.ciphertext.len() as u64,
                        );
                        let mut env = msg.env;
                        env.seq = appended.seq;
                        hub.forward(Arc::new(env), origin);
                    }
                    Ok(_) => {}
                    Err(_) => Metrics::inc(&metrics.messages_rejected_total),
                }
            }
            let _ = reply.send(mine);
        }
    }
}
