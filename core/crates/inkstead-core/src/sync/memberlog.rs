// SPDX-License-Identifier: GPL-3.0-or-later

//! The members of a shared library without a server
//! (`docs/collaboration.md` 3.3): the devices keep the signed membership
//! log themselves, with each member's signed device list and the library
//! keys an owner or admin sealed for other people's devices, and pass them
//! on over the LAN.
//!
//! The log has the same entries as on a server, so the same replay checks
//! it. With nobody to put the entries in one order, two admins who change
//! the members while apart make two branches. Every device picks the same
//! one: the longer when one extends the other; otherwise the branch whose
//! first entry of its own was signed by the higher role (owner over
//! admin), then the one whose entry has the smaller hash. A device whose
//! entries lost writes them again on top, when they still apply. The first
//! entry is fixed: a log that starts differently is never taken.

use std::collections::{BTreeMap, BTreeSet};

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::membership_entry_signing_bytes;
use inkstead_sync_proto::v1::{MemberAction, MembershipEntry, Role};
use serde::{Deserialize, Serialize};
use serde_json::json;

use super::crypto::{BoxKey, SignKey, verify};
use super::roster::{Member as Device, Roster, SignedEntry, keybox_signing_bytes};
use crate::error::{Error, Result};
use crate::util::{b64_decode, b64_encode};

/// Store key of the members of a library shared without a server.
pub(crate) const STORE_KEY: &str = "lan_members";

/// What the devices of a library without a server know of its people.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct LanMembers {
    /// The membership log, oldest first.
    #[serde(default)]
    pub entries: Vec<SignedEntry>,
    /// Each member's own device list and keyboxes, by person (base64url).
    #[serde(default)]
    pub rosters: BTreeMap<String, Roster>,
    /// Library keys sealed for devices by an owner or admin: how a new key
    /// reaches the other people after someone was removed.
    #[serde(default)]
    pub keyboxes: Vec<MemberKeybox>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct MemberKeybox {
    pub epoch: u32,
    pub device: String,
    pub sealed: String,
    /// The person who sealed it.
    pub signer: String,
    pub sig: String,
}

/// The log replayed: roles by person, the next index and the head hash.
pub(crate) struct Replayed {
    pub roles: BTreeMap<Vec<u8>, i32>,
    pub next_idx: u64,
    pub head: Vec<u8>,
}

/// A person in the replayed log with the devices of their signed list.
pub(crate) struct Known {
    pub person: Vec<u8>,
    pub role: i32,
    pub devices: Vec<Device>,
}

fn entries_json(entries: &[SignedEntry]) -> serde_json::Value {
    json!({ "entries": entries })
}

fn decode(e: &SignedEntry) -> Option<MembershipEntry> {
    let bytes = b64_decode(&e.entry)?;
    MembershipEntry::decode(bytes.as_slice()).ok()
}

fn entry_hash(e: &SignedEntry) -> Vec<u8> {
    blake3::hash(&b64_decode(&e.entry).unwrap_or_default())
        .as_bytes()
        .to_vec()
}

fn rank(role: Option<&i32>) -> u8 {
    match role.copied() {
        Some(r) if r == Role::Owner as i32 => 2,
        Some(r) if r == Role::Admin as i32 => 1,
        _ => 0,
    }
}

/// The first entry of a log founded by `identity`. It is the same bytes on
/// every device of that person (no time, a deterministic signature), so
/// two of them that start sharing apart make the same log.
pub(crate) fn genesis(identity: &SignKey) -> SignedEntry {
    let entry = MembershipEntry {
        idx: 0,
        prev_hash: Vec::new(),
        action: MemberAction::Add as i32,
        person_id: identity.public.to_vec(),
        role: Role::Owner as i32,
        at_ms: 0,
        signer: identity.public.to_vec(),
    };
    sign_entry(identity, &entry)
}

fn sign_entry(identity: &SignKey, entry: &MembershipEntry) -> SignedEntry {
    let bytes = entry.encode_to_vec();
    SignedEntry {
        entry: b64_encode(&bytes),
        sig: b64_encode(&identity.sign(&membership_entry_signing_bytes(&bytes))),
    }
}

/// True when `b` is the log every device should keep instead of `a`.
fn prefer(a: &[SignedEntry], b: &[SignedEntry]) -> bool {
    if b.is_empty() || super::collab::replay_membership(&entries_json(b)).is_err() {
        return false;
    }
    if a.is_empty() || super::collab::replay_membership(&entries_json(a)).is_err() {
        return true;
    }
    if a[0] != b[0] {
        return false;
    }
    let Some(fork) = (0..a.len().min(b.len())).find(|&i| a[i] != b[i]) else {
        // One extends the other.
        return b.len() > a.len();
    };
    let roles = super::collab::replay_membership(&entries_json(&a[..fork]))
        .map(|r| r.0)
        .unwrap_or_default();
    let signer = |e: &SignedEntry| decode(e).map(|d| d.signer).unwrap_or_default();
    let (ra, rb) = (
        rank(roles.get(&signer(&a[fork]))),
        rank(roles.get(&signer(&b[fork]))),
    );
    if ra != rb {
        return rb > ra;
    }
    entry_hash(&b[fork]) < entry_hash(&a[fork])
}

impl LanMembers {
    pub(crate) fn from_bytes(bytes: &[u8]) -> Option<Self> {
        serde_json::from_slice(bytes).ok()
    }

    pub(crate) fn to_bytes(&self) -> Vec<u8> {
        serde_json::to_vec(self).unwrap_or_default()
    }

    pub(crate) fn replay(&self) -> Result<Replayed> {
        let (roles, next_idx, head) =
            super::collab::replay_membership(&entries_json(&self.entries))?;
        Ok(Replayed {
            roles,
            next_idx,
            head,
        })
    }

    /// Everyone the log ever added, removed people too.
    fn ever_added(&self) -> BTreeSet<Vec<u8>> {
        self.entries
            .iter()
            .filter_map(decode)
            .filter(|e| e.action == MemberAction::Add as i32)
            .map(|e| e.person_id)
            .collect()
    }

    /// Starts the log with this person as owner, unless it has begun.
    pub(crate) fn found(&mut self, identity: &SignKey) {
        if self.entries.is_empty() {
            self.entries.push(genesis(identity));
        }
    }

    /// Appends a signed entry. Fails, and changes nothing, when the signer
    /// may not make it.
    pub(crate) fn append(
        &mut self,
        identity: &SignKey,
        action: MemberAction,
        person: &[u8],
        role: Role,
        at_ms: i64,
    ) -> Result<()> {
        let r = self.replay()?;
        let entry = MembershipEntry {
            idx: r.next_idx,
            prev_hash: r.head,
            action: action as i32,
            person_id: person.to_vec(),
            role: role as i32,
            at_ms,
            signer: identity.public.to_vec(),
        };
        self.entries.push(sign_entry(identity, &entry));
        if self.replay().is_err() {
            self.entries.pop();
            return Err(Error::InvalidArgument(
                "you may not make this change to the members".into(),
            ));
        }
        Ok(())
    }

    /// Takes in what `other` knows. Entries of `me` that the chosen log
    /// lacks are written again on top when they still apply. True when
    /// something changed.
    pub(crate) fn merge(&mut self, other: &LanMembers, me: Option<&SignKey>, now_ms: i64) -> bool {
        let mut changed = false;
        if prefer(&self.entries, &other.entries) {
            let old = std::mem::replace(&mut self.entries, other.entries.clone());
            changed = true;
            if let Some(identity) = me {
                self.reapply(&old, identity, now_ms);
            }
        }
        let ever = self.ever_added();
        for (pid, roster) in &other.rosters {
            let Some(person) = b64_decode(pid) else {
                continue;
            };
            if !ever.contains(&person) {
                continue;
            }
            changed |= self.roster_mut(pid).merge(roster, &person);
        }
        for k in &other.keyboxes {
            let present = self
                .keyboxes
                .iter()
                .any(|m| m.epoch == k.epoch && m.device == k.device && m.signer == k.signer);
            if !present && keybox_valid(k) {
                self.keyboxes.push(k.clone());
                changed = true;
            }
        }
        changed
    }

    /// Writes this person's entries from a log that lost again, on top of
    /// the one that won, as far as they still change something.
    fn reapply(&mut self, old: &[SignedEntry], identity: &SignKey, now_ms: i64) {
        let fork = (0..old.len().min(self.entries.len()))
            .find(|&i| old[i] != self.entries[i])
            .unwrap_or(old.len().min(self.entries.len()));
        for e in old[fork..].iter().filter_map(decode) {
            if e.signer != identity.public {
                continue;
            }
            let Ok(r) = self.replay() else { return };
            let now = r.roles.get(&e.person_id).copied();
            let action = MemberAction::try_from(e.action).unwrap_or(MemberAction::Unspecified);
            let needed = match action {
                MemberAction::Add | MemberAction::SetRole => now != Some(e.role),
                MemberAction::Remove => now.is_some(),
                MemberAction::Unspecified => false,
            };
            if needed {
                let role = Role::try_from(e.role).unwrap_or(Role::Unspecified);
                // Not allowed any more (this person lost the role): left out.
                let _ = self.append(identity, action, &e.person_id, role, now_ms);
            }
        }
    }

    /// The device list of a person, a new one (version 1) when none yet.
    fn roster_mut(&mut self, pid: &str) -> &mut Roster {
        if !self.rosters.contains_key(pid) {
            self.rosters.insert(pid.to_owned(), Roster::new());
        }
        self.rosters
            .get_mut(pid)
            .unwrap_or_else(|| unreachable!("inserted above"))
    }

    /// Puts this person's own device list in, as their devices know it.
    pub(crate) fn set_own_roster(&mut self, person: &[u8], roster: &Roster) -> bool {
        self.roster_mut(&b64_encode(person)).merge(roster, person)
    }

    /// Adds the device list someone sent with their join request.
    pub(crate) fn add_roster(&mut self, person: &[u8], roster: &Roster) -> bool {
        self.set_own_roster(person, roster)
    }

    /// The members with their devices, or `None` while there is no log.
    pub(crate) fn known(&self) -> Option<(Vec<Known>, u64, Vec<u8>)> {
        if self.entries.is_empty() {
            return None;
        }
        let r = self.replay().ok()?;
        let list = r
            .roles
            .iter()
            .map(|(person, role)| Known {
                person: person.clone(),
                role: *role,
                devices: self
                    .rosters
                    .get(&b64_encode(person))
                    .map(|roster| roster.members(person))
                    .unwrap_or_default(),
            })
            .collect();
        Some((list, r.next_idx, r.head))
    }

    /// True when `person` was in the log once and is not any more.
    pub(crate) fn removed(&self, person: &[u8]) -> bool {
        self.ever_added().contains(person)
            && self.replay().is_ok_and(|r| !r.roles.contains_key(person))
    }

    /// Seals a library key for another device, signed by this person.
    pub(crate) fn add_keybox(
        &mut self,
        identity: &SignKey,
        epoch: u32,
        device: &[u8],
        sealed: &[u8],
    ) {
        let signer = b64_encode(&identity.public);
        let device_id = b64_encode(device);
        self.keyboxes
            .retain(|k| !(k.epoch == epoch && k.device == device_id && k.signer == signer));
        self.keyboxes.push(MemberKeybox {
            epoch,
            device: device_id,
            sealed: b64_encode(sealed),
            sig: b64_encode(&identity.sign(&keybox_signing_bytes(epoch, device, sealed))),
            signer,
        });
    }

    /// The library keys sealed for `device` by someone who is an owner or
    /// admin now. A removed admin can't hand out a key.
    pub(crate) fn keys_for(&self, device: &[u8], opener: &BoxKey) -> Vec<(u32, [u8; 32])> {
        let Ok(r) = self.replay() else {
            return Vec::new();
        };
        let id = b64_encode(device);
        self.keyboxes
            .iter()
            .filter(|k| k.device == id && keybox_valid(k))
            .filter(|k| b64_decode(&k.signer).is_some_and(|s| rank(r.roles.get(&s)) > 0))
            .filter_map(|k| {
                let opened = opener.open(&b64_decode(&k.sealed)?).ok()?;
                Some((k.epoch, <[u8; 32]>::try_from(opened.as_slice()).ok()?))
            })
            .collect()
    }
}

fn keybox_valid(k: &MemberKeybox) -> bool {
    match (
        b64_decode(&k.device),
        b64_decode(&k.sealed),
        b64_decode(&k.signer),
        b64_decode(&k.sig),
    ) {
        (Some(device), Some(sealed), Some(signer), Some(sig)) => verify(
            &signer,
            &keybox_signing_bytes(k.epoch, &device, &sealed),
            &sig,
        ),
        _ => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use inkstead_sync_proto::v1::DeviceAction;

    fn person(seed: u8) -> SignKey {
        SignKey::from_seed(&[seed; 32])
    }

    fn roles(m: &LanMembers) -> BTreeMap<Vec<u8>, i32> {
        m.replay().unwrap().roles
    }

    #[test]
    fn the_first_entry_is_the_same_on_every_device() {
        let ali = person(1);
        assert_eq!(genesis(&ali), genesis(&ali));
        let mut a = LanMembers::default();
        a.found(&ali);
        let r = roles(&a);
        assert_eq!(r.get(ali.public.as_slice()), Some(&(Role::Owner as i32)));
    }

    #[test]
    fn only_owners_and_admins_change_the_members() {
        let (ali, sara, rami) = (person(1), person(2), person(3));
        let mut m = LanMembers::default();
        m.found(&ali);
        m.append(&ali, MemberAction::Add, &sara.public, Role::Editor, 1)
            .unwrap();
        // An editor can't add anyone.
        assert!(
            m.append(&sara, MemberAction::Add, &rami.public, Role::Editor, 2)
                .is_err()
        );
        assert_eq!(m.entries.len(), 2);
        m.append(&ali, MemberAction::SetRole, &sara.public, Role::Admin, 3)
            .unwrap();
        m.append(&sara, MemberAction::Add, &rami.public, Role::Reader, 4)
            .unwrap();
        // An admin can't touch the owner.
        assert!(
            m.append(
                &sara,
                MemberAction::Remove,
                &ali.public,
                Role::Unspecified,
                5
            )
            .is_err()
        );
        assert_eq!(roles(&m).len(), 3);
    }

    #[test]
    fn a_log_that_extends_another_wins_and_a_strange_start_never() {
        let (ali, sara, eve) = (person(1), person(2), person(9));
        let mut a = LanMembers::default();
        a.found(&ali);
        let mut b = a.clone();
        b.append(&ali, MemberAction::Add, &sara.public, Role::Editor, 1)
            .unwrap();
        assert!(a.merge(&b, None, 0));
        assert_eq!(a.entries, b.entries);
        // The shorter one does not win back.
        let mut short = LanMembers::default();
        short.found(&ali);
        assert!(!a.merge(&short, None, 0));
        // Someone else's log, however long, is not taken.
        let mut other = LanMembers::default();
        other.found(&eve);
        for i in 0..5 {
            other
                .append(&eve, MemberAction::Add, &[i; 32], Role::Editor, 1)
                .unwrap();
        }
        assert!(!a.merge(&other, None, 0));
        assert_eq!(a.entries, b.entries);
    }

    #[test]
    fn branches_meet_the_same_way_everywhere_and_lost_changes_come_back() {
        let (ali, sara, rami, nour) = (person(1), person(2), person(3), person(4));
        let mut base = LanMembers::default();
        base.found(&ali);
        base.append(&ali, MemberAction::Add, &sara.public, Role::Admin, 1)
            .unwrap();
        // Apart: Ali adds Rami, Sara adds Nour.
        let mut on_ali = base.clone();
        on_ali
            .append(&ali, MemberAction::Add, &rami.public, Role::Editor, 2)
            .unwrap();
        let mut on_sara = base.clone();
        on_sara
            .append(&sara, MemberAction::Add, &nour.public, Role::Reader, 2)
            .unwrap();
        // The owner's branch wins on both.
        let mut a = on_ali.clone();
        let mut s = on_sara.clone();
        a.merge(&on_sara, Some(&ali), 3);
        s.merge(&on_ali, Some(&sara), 3);
        assert_eq!(a.entries, on_ali.entries);
        // Sara's device wrote her change again on top.
        assert_eq!(s.entries.len(), 4);
        let r = roles(&s);
        assert_eq!(r.get(rami.public.as_slice()), Some(&(Role::Editor as i32)));
        assert_eq!(r.get(nour.public.as_slice()), Some(&(Role::Reader as i32)));
        // Ali takes that.
        assert!(a.merge(&s, Some(&ali), 4));
        assert_eq!(a.entries, s.entries);

        // Two admins apart: the smaller hash wins, the same on both sides.
        let mut p = base.clone();
        p.append(&sara, MemberAction::Add, &rami.public, Role::Editor, 6)
            .unwrap();
        let mut q = base.clone();
        q.append(&sara, MemberAction::Add, &nour.public, Role::Editor, 7)
            .unwrap();
        let (mut p2, mut q2) = (p.clone(), q.clone());
        p2.merge(&q, None, 8);
        q2.merge(&p, None, 8);
        assert_eq!(p2.entries, q2.entries);
    }

    #[test]
    fn device_lists_and_keys_come_from_the_right_people() {
        let (ali, sara, eve) = (person(1), person(2), person(9));
        let mut m = LanMembers::default();
        m.found(&ali);
        m.append(&ali, MemberAction::Add, &sara.public, Role::Editor, 1)
            .unwrap();
        let mut sara_roster = Roster::new();
        sara_roster.add_entry(&sara, DeviceAction::Add, &[20; 32], &[21; 32], vec![], 1);
        let mut eve_roster = Roster::new();
        eve_roster.add_entry(&eve, DeviceAction::Add, &[30; 32], &[31; 32], vec![], 1);
        let mut incoming = LanMembers::default();
        incoming
            .rosters
            .insert(b64_encode(&sara.public), sara_roster.clone());
        incoming.rosters.insert(b64_encode(&eve.public), eve_roster);
        // Sara's list signed by Ali's key does not count.
        incoming
            .rosters
            .insert(b64_encode(&ali.public), sara_roster);
        assert!(m.merge(&incoming, None, 0));
        let (known, _, _) = m.known().unwrap();
        let sara_known = known.iter().find(|k| k.person == sara.public).unwrap();
        assert_eq!(sara_known.devices.len(), 1);
        assert!(known.iter().all(|k| k.person != eve.public));
        let ali_known = known.iter().find(|k| k.person == ali.public).unwrap();
        assert!(ali_known.devices.is_empty());

        // A key for Sara's device, from the owner: taken. From Sara herself
        // (an editor): not.
        let opener = BoxKey::from_seed(&[5; 32]);
        let sealed = super::super::crypto::seal(&[7; 32], &opener.public).unwrap();
        m.add_keybox(&sara, 2, &[20; 32], &sealed);
        assert!(m.keys_for(&[20; 32], &opener).is_empty());
        m.add_keybox(&ali, 2, &[20; 32], &sealed);
        assert_eq!(m.keys_for(&[20; 32], &opener), vec![(2, [7; 32])]);
        // A forged keybox doesn't travel.
        let mut forged = LanMembers::default();
        let mut k = m.keyboxes[1].clone();
        k.epoch = 3;
        forged.keyboxes.push(k);
        assert!(!m.merge(&forged, None, 0));
        // Removing Sara.
        m.append(
            &ali,
            MemberAction::Remove,
            &sara.public,
            Role::Unspecified,
            2,
        )
        .unwrap();
        assert!(m.removed(&sara.public));
        assert!(!m.removed(&ali.public));
        let round = LanMembers::from_bytes(&m.to_bytes()).unwrap();
        assert_eq!(round, m);
    }
}
