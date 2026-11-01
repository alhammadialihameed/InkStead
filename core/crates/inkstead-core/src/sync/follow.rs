// SPDX-License-Identifier: GPL-3.0-or-later

//! "Follow" (SYN-26, `docs/collaboration.md` 6.5): this screen shows what
//! another person has open, the same page and the same part of it.
//!
//! The leader's devices already tell everyone where they are (item, page,
//! viewport or the first visible place of a note). Following is only a
//! choice on this device: the core keeps whom it follows, tells the
//! others (`fol`, so the leader sees who follows them), and gives the app
//! the target to show. Following ends when the leader leaves, when this
//! person goes somewhere else, starts writing, or says so.

use super::presence::{PageRect, Peer};
use crate::error::{Error, Result};
use crate::library::{ChangeKind, Library};
use crate::util::{b64_decode, b64_encode};

/// What the person followed shows right now.
#[derive(Clone, Debug, PartialEq)]
pub struct FollowTarget {
    pub person_id: String,
    pub name: String,
    /// ARGB.
    pub color: u32,
    /// The note or notebook they have open; `None` while they have nothing
    /// open (the app keeps what it shows).
    pub item: Option<String>,
    pub page: Option<String>,
    /// The part of the page on their screen.
    pub viewport: Option<PageRect>,
    /// The first visible place of a Markdown note, in UTF-16 units.
    pub top: Option<u32>,
}

/// The target for `leader` among the people here, or `None` when they are
/// not here (any more).
pub(crate) fn target(peers: &[Peer], leader: &str) -> Option<FollowTarget> {
    let p = peers.iter().find(|p| p.person_id == leader)?;
    Some(FollowTarget {
        person_id: p.person_id.clone(),
        name: p.name.clone(),
        color: p.color,
        item: p.item.clone(),
        page: p.page.clone(),
        viewport: p.viewport,
        top: p.top,
    })
}

/// True when opening `item` and `page` keeps following `target`: it is
/// what they have open (or they have nothing open). Anything else is this
/// person going their own way.
pub(crate) fn stays_with(target: &FollowTarget, item: Option<&str>, page: Option<&str>) -> bool {
    let Some(theirs) = target.item.as_deref() else {
        return true;
    };
    if item != Some(theirs) {
        return false;
    }
    match (target.page.as_deref(), page) {
        (Some(a), Some(b)) => a == b,
        _ => true,
    }
}

/// The people who follow `person` (base64url), by name.
pub(crate) fn followers_of(peers: &[Peer], person: &str) -> Vec<Peer> {
    peers
        .iter()
        .filter(|p| p.following.as_deref() == Some(person))
        .cloned()
        .collect()
}

impl Library {
    /// Starts following another person who is here now: from then on
    /// [`Library::follow_target`] tells the app what to show. Errors for
    /// this person or someone who is not here.
    pub fn follow(&self, person_id: &str) -> Result<()> {
        let engine = self
            .sync_engine()
            .ok_or_else(|| Error::InvalidArgument("sync is off for this library".into()))?;
        let person = b64_decode(person_id)
            .filter(|b| b.len() == 32)
            .ok_or_else(|| Error::InvalidArgument(format!("{person_id:?} is not a person id")))?;
        if person == engine.config().shared.person_id() {
            return Err(Error::InvalidArgument("you can't follow yourself".into()));
        }
        if target(&self.peers(), person_id).is_none() {
            return Err(Error::InvalidArgument(
                "that person isn't here right now".into(),
            ));
        }
        *engine
            .collab
            .following
            .lock()
            .unwrap_or_else(|e| e.into_inner()) = Some(person.clone());
        self.presence(|l| l.follow(Some(b64_encode(&person))));
        self.notify(ChangeKind::Presence, None);
        Ok(())
    }

    /// Stops following. Nothing happens when this device follows nobody.
    pub fn unfollow(&self) {
        let Some(engine) = self.sync_engine() else {
            return;
        };
        let was = engine
            .collab
            .following
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take();
        if was.is_some() {
            self.presence(|l| l.follow(None));
            self.notify(ChangeKind::Presence, None);
        }
    }

    /// The person followed (base64url), if any.
    pub fn following(&self) -> Option<String> {
        let engine = self.sync_engine()?;
        let person = engine
            .collab
            .following
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()?;
        Some(b64_encode(&person))
    }

    /// What to show while following: the leader's item, page and viewport.
    /// `None` when following nobody; when the leader has left, following
    /// ends here and this is `None` too.
    pub fn follow_target(&self) -> Option<FollowTarget> {
        let leader = self.following()?;
        match target(&self.peers(), &leader) {
            Some(t) => Some(t),
            None => {
                self.unfollow();
                None
            }
        }
    }

    /// The people following this person right now.
    pub fn followers(&self) -> Vec<Peer> {
        let Some(engine) = self.sync_engine() else {
            return Vec::new();
        };
        followers_of(
            &self.peers(),
            &b64_encode(&engine.config().shared.person_id()),
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn peer(id: &str, item: Option<&str>, page: Option<&str>) -> Peer {
        Peer {
            person_id: id.into(),
            name: id.to_uppercase(),
            color: 1,
            item: item.map(str::to_owned),
            page: page.map(str::to_owned),
            cursor: None,
            pointer: None,
            tool: String::new(),
            stroke: None,
            viewport: Some(PageRect {
                x: 0.0,
                y: 100.0,
                width: 600.0,
                height: 800.0,
            }),
            top: None,
            following: None,
            last_seen_ms: 0,
        }
    }

    #[test]
    fn the_target_is_what_the_leader_shows() {
        let peers = [
            peer("sara", Some("Book.inkbook"), Some("p2")),
            peer("rami", None, None),
        ];
        let t = target(&peers, "sara").unwrap();
        assert_eq!(t.item.as_deref(), Some("Book.inkbook"));
        assert_eq!(t.page.as_deref(), Some("p2"));
        assert_eq!(t.viewport.unwrap().y, 100.0);
        assert!(target(&peers, "nobody").is_none());
    }

    #[test]
    fn going_elsewhere_ends_following() {
        let t = target(&[peer("sara", Some("Book.inkbook"), Some("p2"))], "sara").unwrap();
        assert!(stays_with(&t, Some("Book.inkbook"), Some("p2")));
        assert!(!stays_with(&t, Some("Book.inkbook"), Some("p3")));
        assert!(!stays_with(&t, Some("Other.md"), None));
        assert!(!stays_with(&t, None, None));
        // A note has no pages.
        let t = target(&[peer("sara", Some("Plan.md"), None)], "sara").unwrap();
        assert!(stays_with(&t, Some("Plan.md"), None));
        // A leader with nothing open keeps this screen where it is.
        let t = target(&[peer("sara", None, None)], "sara").unwrap();
        assert!(stays_with(&t, Some("Anything.md"), None));
    }

    #[test]
    fn followers_are_those_who_name_the_person() {
        let mut a = peer("sara", None, None);
        a.following = Some("ali".into());
        let b = peer("rami", None, None);
        let followers = followers_of(&[a, b], "ali");
        assert_eq!(followers.len(), 1);
        assert_eq!(followers[0].person_id, "sara");
    }
}
