// SPDX-License-Identifier: GPL-3.0-or-later

//! The roster: the person's devices and the library keys sealed for them,
//! kept by the devices themselves (SYN-09, SYN-29).
//!
//! With a server the server keeps the device list as a signed chain. LAN
//! and cloud sync have no one to keep a chain, so each device keeps a set
//! of the same signed device-list entries (`DeviceListEntry`, signed with
//! the person's identity key) and merges every set it is shown. A device is
//! a member once an `ADD` entry for it is in the set, and stops being one
//! for good once a `REMOVE` entry is. Order does not matter, so two devices
//! that each added a device while apart agree once they meet.
//!
//! Keyboxes (a library key sealed for one device's box key) are signed
//! too, so whoever can write to the cloud folder can't hand a device a
//! key of their own.

use std::collections::BTreeMap;

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::device_entry_signing_bytes;
use inkstead_sync_proto::v1::{DeviceAction, DeviceListEntry};
use serde::{Deserialize, Serialize};

use super::crypto::{SignKey, verify};
use crate::util::{b64_decode, b64_encode};

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct Roster {
    #[serde(default = "version")]
    pub v: u32,
    #[serde(default)]
    pub entries: Vec<SignedEntry>,
    #[serde(default)]
    pub keyboxes: Vec<RosterKeybox>,
}

fn version() -> u32 {
    1
}

/// A device-list entry and the identity key's signature over it.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct SignedEntry {
    pub entry: String,
    pub sig: String,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct RosterKeybox {
    pub epoch: u32,
    pub device: String,
    pub sealed: String,
    pub sig: String,
}

/// One device as the roster knows it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Member {
    pub device_pk: Vec<u8>,
    pub box_pk: Vec<u8>,
    pub sealed_meta: Vec<u8>,
    pub at_ms: i64,
    pub removed: bool,
}

pub(crate) fn keybox_signing_bytes(epoch: u32, device: &[u8], sealed: &[u8]) -> Vec<u8> {
    let mut out = b"inkstead-keybox-v1".to_vec();
    out.extend_from_slice(&epoch.to_be_bytes());
    out.extend_from_slice(&(device.len() as u16).to_be_bytes());
    out.extend_from_slice(device);
    out.extend_from_slice(sealed);
    out
}

impl Roster {
    pub(crate) fn new() -> Self {
        Roster {
            v: 1,
            ..Default::default()
        }
    }

    pub(crate) fn from_bytes(bytes: &[u8]) -> Option<Self> {
        serde_json::from_slice(bytes).ok()
    }

    pub(crate) fn to_bytes(&self) -> Vec<u8> {
        serde_json::to_vec(self).unwrap_or_default()
    }

    /// Adds a signed entry for a device.
    pub(crate) fn add_entry(
        &mut self,
        identity: &SignKey,
        action: DeviceAction,
        device_pk: &[u8],
        box_pk: &[u8],
        sealed_meta: Vec<u8>,
        at_ms: i64,
    ) {
        let entry = DeviceListEntry {
            idx: 0,
            prev_hash: Vec::new(),
            action: action as i32,
            device_pk: device_pk.to_vec(),
            box_pk: box_pk.to_vec(),
            at_ms,
            sealed_meta,
        };
        let bytes = entry.encode_to_vec();
        let sig = identity.sign(&device_entry_signing_bytes(&bytes));
        let signed = SignedEntry {
            entry: b64_encode(&bytes),
            sig: b64_encode(&sig),
        };
        if !self.entries.contains(&signed) {
            self.entries.push(signed);
        }
    }

    pub(crate) fn add_keybox(
        &mut self,
        identity: &SignKey,
        epoch: u32,
        device_pk: &[u8],
        sealed: &[u8],
    ) {
        let sig = identity.sign(&keybox_signing_bytes(epoch, device_pk, sealed));
        self.keyboxes
            .retain(|k| !(k.epoch == epoch && b64_decode(&k.device).as_deref() == Some(device_pk)));
        self.keyboxes.push(RosterKeybox {
            epoch,
            device: b64_encode(device_pk),
            sealed: b64_encode(sealed),
            sig: b64_encode(&sig),
        });
    }

    fn entry_valid(person_id: &[u8], e: &SignedEntry) -> bool {
        match (b64_decode(&e.entry), b64_decode(&e.sig)) {
            (Some(bytes), Some(sig)) => {
                verify(person_id, &device_entry_signing_bytes(&bytes), &sig)
                    && DeviceListEntry::decode(bytes.as_slice()).is_ok()
            }
            _ => false,
        }
    }

    fn keybox_valid(person_id: &[u8], k: &RosterKeybox) -> bool {
        match (
            b64_decode(&k.device),
            b64_decode(&k.sealed),
            b64_decode(&k.sig),
        ) {
            (Some(device), Some(sealed), Some(sig)) => verify(
                person_id,
                &keybox_signing_bytes(k.epoch, &device, &sealed),
                &sig,
            ),
            _ => false,
        }
    }

    /// Takes in what `other` has and this roster lacks, if it is signed by
    /// the person. True when something was added.
    pub(crate) fn merge(&mut self, other: &Roster, person_id: &[u8]) -> bool {
        let mut changed = false;
        for e in &other.entries {
            if !self.entries.contains(e) && Self::entry_valid(person_id, e) {
                self.entries.push(e.clone());
                changed = true;
            }
        }
        for k in &other.keyboxes {
            let present = self
                .keyboxes
                .iter()
                .any(|m| m.epoch == k.epoch && m.device == k.device);
            if !present && Self::keybox_valid(person_id, k) {
                self.keyboxes.push(k.clone());
                changed = true;
            }
        }
        changed
    }

    /// Every device named in the roster. Entries were checked when they
    /// came in; they are checked again here, since the roster may come
    /// from disk.
    pub(crate) fn members(&self, person_id: &[u8]) -> Vec<Member> {
        let mut by_device: BTreeMap<Vec<u8>, Member> = BTreeMap::new();
        for e in &self.entries {
            if !Self::entry_valid(person_id, e) {
                continue;
            }
            let Some(entry) =
                b64_decode(&e.entry).and_then(|b| DeviceListEntry::decode(b.as_slice()).ok())
            else {
                continue;
            };
            match DeviceAction::try_from(entry.action) {
                Ok(DeviceAction::Add) => {
                    let slot = by_device
                        .entry(entry.device_pk.clone())
                        .or_insert_with(|| Member {
                            device_pk: entry.device_pk.clone(),
                            box_pk: entry.box_pk.clone(),
                            sealed_meta: entry.sealed_meta.clone(),
                            at_ms: entry.at_ms,
                            removed: false,
                        });
                    if entry.at_ms >= slot.at_ms || slot.box_pk.is_empty() {
                        slot.box_pk = entry.box_pk;
                        slot.sealed_meta = entry.sealed_meta;
                        slot.at_ms = entry.at_ms;
                    }
                }
                Ok(DeviceAction::Remove) => {
                    by_device
                        .entry(entry.device_pk.clone())
                        .or_insert_with(|| Member {
                            device_pk: entry.device_pk.clone(),
                            box_pk: Vec::new(),
                            sealed_meta: Vec::new(),
                            at_ms: entry.at_ms,
                            removed: true,
                        })
                        .removed = true;
                }
                _ => {}
            }
        }
        by_device
            .into_values()
            .filter(|m| !m.box_pk.is_empty() || m.removed)
            .collect()
    }

    /// Sealed keys for `device_pk`, by epoch.
    pub(crate) fn keyboxes_for(&self, person_id: &[u8], device_pk: &[u8]) -> Vec<(u32, Vec<u8>)> {
        let id = b64_encode(device_pk);
        self.keyboxes
            .iter()
            .filter(|k| k.device == id && Self::keybox_valid(person_id, k))
            .filter_map(|k| Some((k.epoch, b64_decode(&k.sealed)?)))
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rosters_merge_as_sets() {
        let identity = SignKey::from_seed(&[1; 32]);
        let person = identity.public.to_vec();
        let mut a = Roster::new();
        a.add_entry(
            &identity,
            DeviceAction::Add,
            &[10; 32],
            &[11; 32],
            vec![1],
            1,
        );
        let mut b = a.clone();
        // Two devices added apart.
        a.add_entry(
            &identity,
            DeviceAction::Add,
            &[20; 32],
            &[21; 32],
            vec![2],
            2,
        );
        b.add_entry(
            &identity,
            DeviceAction::Add,
            &[30; 32],
            &[31; 32],
            vec![3],
            3,
        );
        b.add_entry(&identity, DeviceAction::Remove, &[10; 32], &[], vec![], 4);
        b.add_keybox(&identity, 2, &[30; 32], b"sealed");
        assert!(a.merge(&b, &person));
        assert!(!a.merge(&b, &person));
        let members = a.members(&person);
        assert_eq!(members.len(), 3);
        assert!(
            members
                .iter()
                .find(|m| m.device_pk == [10; 32])
                .unwrap()
                .removed
        );
        assert!(
            !members
                .iter()
                .find(|m| m.device_pk == [30; 32])
                .unwrap()
                .removed
        );
        assert_eq!(
            a.keyboxes_for(&person, &[30; 32]),
            vec![(2, b"sealed".to_vec())]
        );

        // Entries signed by someone else are not taken.
        let stranger = SignKey::from_seed(&[2; 32]);
        let mut c = Roster::new();
        c.add_entry(
            &stranger,
            DeviceAction::Add,
            &[40; 32],
            &[41; 32],
            vec![],
            5,
        );
        c.add_keybox(&stranger, 3, &[30; 32], b"evil");
        assert!(!a.merge(&c, &person));
        assert_eq!(a.keyboxes_for(&person, &[30; 32]).len(), 1);
        let round = Roster::from_bytes(&a.to_bytes()).unwrap();
        assert_eq!(round, a);
    }
}
