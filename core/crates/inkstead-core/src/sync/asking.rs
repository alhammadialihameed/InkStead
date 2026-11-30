// SPDX-License-Identifier: GPL-3.0-or-later

//! The device that asks to be added, and the answer to it (SYN-06), the
//! same for every way of pairing: the server, the LAN and a cloud folder.
//!
//! One device asks at a time: the next one is refused or tries again later,
//! and never takes the place of the one on screen. An answer names its
//! request. The id is new for each request and covers the keys that would
//! be added and everything the person sees, so a yes for one device can't
//! add another.

use std::collections::VecDeque;
use std::sync::{Arc, Mutex, MutexGuard};

use tokio::sync::oneshot;
use tokio::time::Instant;

use super::PairingRequest;
use super::crypto::random;
use super::engine::Engine;
use crate::error::{Error, Result};
use crate::util::b64_encode;

/// How many requests that ended are remembered.
const ENDED: usize = 16;

/// What became of a request to add a device.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PairingState {
    /// Waits for this device's user.
    Waiting,
    /// Was answered, yes or no.
    Answered,
    /// The other device left before it was answered.
    Withdrawn,
    /// Its time ran out, or sync stopped, before it was answered.
    Expired,
    /// Not a request this device knows (any more): of before the app
    /// started, or long ago.
    Unknown,
}

/// How the wait for an answer ended. Only [`Answer::No`] is told to the
/// other device as a no.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Answer {
    Yes,
    No,
    /// The other device left first.
    Left,
    /// Time ran out, or sync stopped, first.
    Expired,
}

/// A device that asks to be added.
pub(crate) struct NewDevice<'a> {
    pub device_pk: &'a [u8],
    pub box_pk: &'a [u8],
    pub name: &'a str,
    pub platform: &'a str,
    pub confirm_code: String,
}

impl NewDevice<'_> {
    fn request(&self) -> PairingRequest {
        let new: [u8; 16] = random();
        PairingRequest {
            id: bound_id(&[
                &new,
                self.device_pk,
                self.box_pk,
                self.name.as_bytes(),
                self.platform.as_bytes(),
                self.confirm_code.as_bytes(),
            ]),
            device_name: self.name.to_owned(),
            platform: self.platform.to_owned(),
            confirm_code: self.confirm_code.clone(),
        }
    }
}

/// An id that covers all `parts`: any change makes another id.
pub(crate) fn bound_id(parts: &[&[u8]]) -> String {
    let mut hash = blake3::Hasher::new();
    for part in parts {
        hash.update(&(part.len() as u64).to_le_bytes());
        hash.update(part);
    }
    b64_encode(hash.finalize().as_bytes())
}

struct Pending {
    request: PairingRequest,
    /// `None` once answered.
    answer: Option<oneshot::Sender<bool>>,
}

#[derive(Default)]
struct Slot {
    pending: Option<Pending>,
    /// The latest last.
    ended: VecDeque<(String, PairingState)>,
}

/// The device that asks now, if any.
#[derive(Default)]
pub(crate) struct Asking(Mutex<Slot>);

impl Asking {
    fn slot(&self) -> MutexGuard<'_, Slot> {
        self.0.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Asks this device's user: the request's id, and where the answer
    /// comes. `None` while another request is there, also one that was
    /// answered and whose device is still being added.
    fn ask(&self, device: &NewDevice<'_>) -> Option<(String, oneshot::Receiver<bool>)> {
        let mut slot = self.slot();
        if slot.pending.is_some() {
            return None;
        }
        let request = device.request();
        let id = request.id.clone();
        let (tx, rx) = oneshot::channel();
        slot.pending = Some(Pending {
            request,
            answer: Some(tx),
        });
        Some((id, rx))
    }

    /// The request that waits for an answer.
    pub(crate) fn request(&self) -> Option<PairingRequest> {
        let slot = self.slot();
        let pending = slot.pending.as_ref().filter(|p| p.answer.is_some())?;
        Some(pending.request.clone())
    }

    pub(crate) fn state(&self, id: &str) -> PairingState {
        let slot = self.slot();
        match &slot.pending {
            Some(p) if p.request.id == id => match p.answer {
                Some(_) => PairingState::Waiting,
                None => PairingState::Answered,
            },
            _ => slot
                .ended
                .iter()
                .rev()
                .find(|(ended, _)| ended == id)
                .map_or(PairingState::Unknown, |(_, state)| *state),
        }
    }

    /// Answers request `id` and no other. Anything else changes nothing and
    /// is an error that says what became of it.
    pub(crate) fn answer(&self, id: &str, accept: bool) -> Result<()> {
        {
            let mut slot = self.slot();
            if let Some(p) = slot.pending.as_mut().filter(|p| p.request.id == id)
                && let Some(tx) = p.answer.take()
            {
                if tx.send(accept).is_ok() {
                    return Ok(());
                }
                // Its task is gone, and takes the request away.
                slot.pending = None;
                remember(&mut slot, id, PairingState::Withdrawn);
            }
        }
        Err(Error::InvalidArgument(
            match self.state(id) {
                PairingState::Answered => "this request was already answered",
                PairingState::Withdrawn => {
                    "the device that asked to be added is no longer connected"
                }
                PairingState::Expired => "the request to add this device has expired",
                PairingState::Waiting | PairingState::Unknown => {
                    "this device is not waiting to be added"
                }
            }
            .into(),
        ))
    }

    /// Ends request `id`, if it is still there. Any other one stays.
    fn end(&self, id: &str, unanswered: PairingState) -> bool {
        let mut slot = self.slot();
        let Some(p) = slot.pending.take_if(|p| p.request.id == id) else {
            return false;
        };
        let state = match p.answer {
            Some(_) => unanswered,
            None => PairingState::Answered,
        };
        remember(&mut slot, id, state);
        true
    }
}

fn remember(slot: &mut Slot, id: &str, state: PairingState) {
    slot.ended.push_back((id.to_owned(), state));
    if slot.ended.len() > ENDED {
        slot.ended.pop_front();
    }
}

/// A request this task made. However the task ends, only this request goes
/// with it; the app hears `Status` then, as when it came.
pub(crate) struct Asked {
    engine: Arc<Engine>,
    id: String,
    answer: oneshot::Receiver<bool>,
    unanswered: PairingState,
}

impl Asked {
    /// `None` while another device asks. The app reads `pairing_request()`.
    pub(crate) fn new(engine: &Arc<Engine>, device: &NewDevice<'_>) -> Option<Asked> {
        let (id, answer) = engine.pairing.ask(device)?;
        engine.notify_status_change();
        Some(Asked {
            engine: Arc::clone(engine),
            id,
            answer,
            unanswered: PairingState::Expired,
        })
    }

    /// Waits for the answer, until the device leaves (`left`) or `until`.
    pub(crate) async fn answer(
        &mut self,
        until: Instant,
        left: impl Future<Output = ()>,
    ) -> Answer {
        let (answer, unanswered) = wait(&mut self.answer, until, left).await;
        self.unanswered = unanswered;
        answer
    }
}

/// How the wait ended, and what becomes of the request when that wasn't an
/// answer.
async fn wait(
    answer: &mut oneshot::Receiver<bool>,
    until: Instant,
    left: impl Future<Output = ()>,
) -> (Answer, PairingState) {
    let decided = |yes: bool| if yes { Answer::Yes } else { Answer::No };
    let (ended, unanswered) = tokio::select! {
        biased;
        taken = &mut *answer => {
            return (taken.map_or(Answer::Expired, decided), PairingState::Expired);
        }
        () = left => (Answer::Left, PairingState::Withdrawn),
        () = tokio::time::sleep_until(until) => (Answer::Expired, PairingState::Expired),
    };
    // From here an answer is an error for the person. One that was just
    // taken still counts.
    answer.close();
    (answer.try_recv().map_or(ended, decided), unanswered)
}

impl Drop for Asked {
    fn drop(&mut self) {
        if self.engine.pairing.end(&self.id, self.unanswered) {
            self.engine.notify_status_change();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn device(key: u8) -> NewDevice<'static> {
        let keys: &'static [u8] = Box::leak(vec![key; 32].into_boxed_slice());
        // The same name, platform and code: only the keys differ.
        NewDevice {
            device_pk: keys,
            box_pk: keys,
            name: "Tab",
            platform: "android",
            confirm_code: "123456".into(),
        }
    }

    fn refused(asking: &Asking, id: &str, why: &str) {
        for accept in [true, false] {
            let error = asking.answer(id, accept).unwrap_err().to_string();
            assert!(error.contains(why), "{error}");
        }
    }

    #[test]
    fn an_answer_goes_only_to_the_request_it_names() {
        let asking = Asking::default();
        let (a, mut a_answer) = asking.ask(&device(1)).unwrap();
        assert_eq!(asking.request().unwrap().id, a);
        // A ends and B comes, just before a yes for A.
        assert!(asking.end(&a, PairingState::Withdrawn));
        let (b, mut b_answer) = asking.ask(&device(2)).unwrap();
        assert_ne!(a, b);
        refused(&asking, &a, "no longer connected");
        assert!(a_answer.try_recv().is_err());
        assert!(b_answer.try_recv().is_err(), "B was answered");
        assert_eq!(asking.state(&b), PairingState::Waiting);
        assert_eq!(asking.request().unwrap().id, b);
        asking.answer(&b, true).unwrap();
        assert_eq!(b_answer.try_recv(), Ok(true));
    }

    #[test]
    fn a_second_device_never_takes_the_place_of_the_first() {
        let asking = Asking::default();
        let (a, mut a_answer) = asking.ask(&device(1)).unwrap();
        assert!(asking.ask(&device(2)).is_none());
        // The first wasn't refused by that, and is still the one on screen.
        assert_eq!(
            a_answer.try_recv(),
            Err(oneshot::error::TryRecvError::Empty)
        );
        assert_eq!(asking.request().unwrap().id, a);
        // Nor does one that ends take away another's request.
        assert!(!asking.end("another", PairingState::Expired));
        assert_eq!(asking.state(&a), PairingState::Waiting);
        asking.answer(&a, false).unwrap();
        assert_eq!(a_answer.try_recv(), Ok(false));
    }

    #[test]
    fn a_request_is_answered_once() {
        let asking = Asking::default();
        let (id, mut answer) = asking.ask(&device(1)).unwrap();
        asking.answer(&id, false).unwrap();
        // It isn't shown again, and no other device asks until it ended.
        assert!(asking.request().is_none());
        assert_eq!(asking.state(&id), PairingState::Answered);
        assert!(asking.ask(&device(2)).is_none());
        refused(&asking, &id, "already answered");
        assert_eq!(answer.try_recv(), Ok(false));
        // Also after it ended, whatever ended it.
        assert!(asking.end(&id, PairingState::Expired));
        assert!(!asking.end(&id, PairingState::Withdrawn));
        assert_eq!(asking.state(&id), PairingState::Answered);
        refused(&asking, &id, "already answered");
    }

    #[test]
    fn a_request_that_ended_is_never_accepted() {
        let asking = Asking::default();
        refused(&asking, "", "not waiting");
        let (expired, _answer) = asking.ask(&device(1)).unwrap();
        assert!(asking.end(&expired, PairingState::Expired));
        let (withdrawn, _answer) = asking.ask(&device(1)).unwrap();
        assert!(asking.end(&withdrawn, PairingState::Withdrawn));
        // Its task is gone, but didn't end it yet.
        let (gone, answer) = asking.ask(&device(1)).unwrap();
        drop(answer);
        refused(&asking, &gone, "no longer connected");
        assert!(asking.request().is_none());
        // The same device asks again: that is another request.
        let (again, mut answer) = asking.ask(&device(1)).unwrap();
        refused(&asking, &expired, "has expired");
        refused(&asking, &withdrawn, "no longer connected");
        refused(&asking, "unknown", "not waiting");
        assert!(answer.try_recv().is_err());
        for (id, state) in [
            (&expired, PairingState::Expired),
            (&withdrawn, PairingState::Withdrawn),
            (&gone, PairingState::Withdrawn),
            (&again, PairingState::Waiting),
        ] {
            assert_eq!(asking.state(id), state);
        }
        // The oldest are forgotten, and still refused.
        asking.end(&again, PairingState::Expired);
        for _ in 0..ENDED {
            let (id, _answer) = asking.ask(&device(1)).unwrap();
            asking.end(&id, PairingState::Expired);
        }
        assert_eq!(asking.state(&expired), PairingState::Unknown);
        refused(&asking, &expired, "not waiting");
    }

    #[test]
    fn only_a_no_is_a_no() {
        let never = std::future::pending::<()>;
        crate::sync::runtime().block_on(async {
            let soon = || Instant::now() + std::time::Duration::from_millis(20);
            let late = || Instant::now() + std::time::Duration::from_secs(60);

            // Nobody answers in time.
            let (tx, mut rx) = oneshot::channel();
            let ended = wait(&mut rx, soon(), never()).await;
            assert_eq!(ended, (Answer::Expired, PairingState::Expired));
            // An answer after that isn't taken.
            assert!(tx.send(true).is_err());

            // The device leaves.
            let (tx, mut rx) = oneshot::channel();
            let ended = wait(&mut rx, late(), async {}).await;
            assert_eq!(ended, (Answer::Left, PairingState::Withdrawn));
            assert!(tx.send(false).is_err());

            // Whoever could answer is gone.
            let (tx, mut rx) = oneshot::channel::<bool>();
            drop(tx);
            let ended = wait(&mut rx, late(), never()).await;
            assert_eq!(ended.0, Answer::Expired);

            // Someone answers, also as the time runs out or the device
            // leaves.
            for (yes, answer) in [(true, Answer::Yes), (false, Answer::No)] {
                let (tx, mut rx) = oneshot::channel();
                tx.send(yes).unwrap();
                assert_eq!(wait(&mut rx, late(), never()).await.0, answer);
                let (tx, mut rx) = oneshot::channel();
                tx.send(yes).unwrap();
                assert_eq!(wait(&mut rx, Instant::now(), async {}).await.0, answer);
            }
        });
    }

    #[test]
    fn an_id_covers_every_part() {
        let id = bound_id(&[b"ab", b"c"]);
        assert_eq!(id, bound_id(&[b"ab", b"c"]));
        assert_ne!(id, bound_id(&[b"a", b"bc"]));
        assert_ne!(id, bound_id(&[b"ab", b"d"]));
        assert_ne!(id, bound_id(&[b"ab", b"c", b""]));
    }
}
