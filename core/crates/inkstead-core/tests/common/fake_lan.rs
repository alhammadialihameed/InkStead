// SPDX-License-Identifier: GPL-3.0-or-later

//! A fake local network for the LAN tests: every library sees the others'
//! advertisements, as Bonjour or NSD would on one network.

#![allow(dead_code)]

use std::collections::HashMap;
use std::sync::{Arc, Mutex, Weak};
use std::time::Duration;

use inkstead_core::{LanAdapter, Library};

/// A service on the network: port, TXT and the adapter that advertises it.
type Advertised = (u16, HashMap<String, String>, usize);

#[derive(Default)]
pub struct Net {
    /// service name to (port, TXT, the advertising adapter).
    services: Mutex<HashMap<String, Advertised>>,
    browsers: Mutex<Vec<(usize, Weak<Library>)>>,
    next: Mutex<usize>,
}

struct FakeAdapter {
    net: Arc<Net>,
    id: usize,
    lib: Weak<Library>,
    mine: Mutex<Option<String>>,
}

impl Net {
    pub fn adapter(self: &Arc<Self>, lib: &Arc<Library>) -> Arc<dyn LanAdapter> {
        let id = {
            let mut n = self.next.lock().unwrap();
            *n += 1;
            *n
        };
        Arc::new(FakeAdapter {
            net: Arc::clone(self),
            id,
            lib: Arc::downgrade(lib),
            mine: Mutex::new(None),
        })
    }

    /// Tells each browsing library except `from` (later, on another
    /// thread, as a real browser would).
    fn tell(&self, from: usize, f: impl Fn(&Library) + Send + 'static) {
        let targets: Vec<Weak<Library>> = self
            .browsers
            .lock()
            .unwrap()
            .iter()
            .filter(|(id, _)| *id != from)
            .map(|(_, l)| l.clone())
            .collect();
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_millis(20));
            for t in targets {
                if let Some(lib) = t.upgrade() {
                    f(&lib);
                }
            }
        });
    }
}

impl LanAdapter for FakeAdapter {
    fn start_advertising(&self, service_name: &str, port: u16, txt: &HashMap<String, String>) {
        assert_eq!(txt.get("v").map(String::as_str), Some("1"));
        assert_eq!(txt.len(), 2, "only v and h: {txt:?}");
        *self.mine.lock().unwrap() = Some(service_name.to_owned());
        self.net
            .services
            .lock()
            .unwrap()
            .insert(service_name.to_owned(), (port, txt.clone(), self.id));
        let (name, txt) = (service_name.to_owned(), txt.clone());
        self.net.tell(self.id, move |lib| {
            lib.lan_service_found(&name, "127.0.0.1", port, &txt)
        });
    }

    fn stop_advertising(&self) {
        let Some(name) = self.mine.lock().unwrap().take() else {
            return;
        };
        self.net.services.lock().unwrap().remove(&name);
        self.net
            .tell(self.id, move |lib| lib.lan_service_lost(&name));
    }

    fn start_browsing(&self) {
        {
            let mut b = self.net.browsers.lock().unwrap();
            b.retain(|(id, _)| *id != self.id);
            b.push((self.id, self.lib.clone()));
        }
        let found: Vec<(String, u16, HashMap<String, String>)> = self
            .net
            .services
            .lock()
            .unwrap()
            .iter()
            .filter(|(_, (_, _, owner))| *owner != self.id)
            .map(|(n, (p, t, _))| (n.clone(), *p, t.clone()))
            .collect();
        let lib = self.lib.clone();
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_millis(20));
            if let Some(lib) = lib.upgrade() {
                for (n, p, t) in found {
                    lib.lan_service_found(&n, "127.0.0.1", p, &t);
                }
            }
        });
    }

    fn stop_browsing(&self) {
        self.net
            .browsers
            .lock()
            .unwrap()
            .retain(|(id, _)| *id != self.id);
    }
}
