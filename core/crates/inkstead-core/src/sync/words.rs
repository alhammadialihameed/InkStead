// SPDX-License-Identifier: GPL-3.0-or-later

//! Six words instead of a QR code (SYN-06 step 10, docs/sync-protocol.md
//! 7.4).
//!
//! The words come from the EFF short word list (`eff_short_wordlist_1.txt`
//! next to this file: 1,296 words of 3 to 5 letters by Joseph Bonneau,
//! © 2016 Electronic Frontier Foundation, CC BY 3.0 US,
//! <https://www.eff.org/dice>). The list lives in the core, so every app
//! shows and reads the same words. Its "yo-yo" and "yoyo" count as one
//! word (shown as "yoyo"), so a hyphen can't make words differ: 1,295
//! words, and six of them are 62 bits.
//!
//! The first two words name the meeting slot on the server (the pair id,
//! which the server sees). All six are the password of a SPAKE2 exchange
//! (Ed25519 group). The new device speaks first; the offering device
//! answers with its own message and a tag that proves it holds the same
//! key, and both turn that key into the pairing secret the QR code
//! carries. From there the channel key, the frames and the 6-digit code
//! are the QR code's.
//!
//! Someone who sees the pair id or the frames has nothing to test words
//! against offline: each guess needs its own exchange with the offering
//! device, which opens one slot per try and stops after [`MAX_TRIES`].

use std::collections::HashMap;
use std::sync::OnceLock;

use spake2::{Ed25519Group, Identity, Password, Spake2};

use super::crypto::random;
use crate::error::{Error, Result};

/// Words in a code.
pub(crate) const WORDS: usize = 6;

/// Exchanges an offer takes before it gives up.
pub(crate) const MAX_TRIES: u8 = 3;

/// Starts both messages, so a stray frame is not read as a SPAKE2 message.
const MAGIC: &[u8; 4] = b"ikw1";
const SPAKE_LEN: usize = 33;
const TAG_LEN: usize = 16;

pub(crate) const WRONG_WORDS: &str =
    "These words do not match. Check them on your other device and try again.";
pub(crate) const TOO_MANY_TRIES: &str =
    "Wrong words were typed too often. Show a new code to add a device.";
pub(crate) const EXPIRED: &str =
    "This code is no longer valid. Show a new code on your other device.";

static LIST: &str = include_str!("eff_short_wordlist_1.txt");

struct WordList {
    words: Vec<&'static str>,
    index: HashMap<String, u16>,
}

fn list() -> &'static WordList {
    static WORD_LIST: OnceLock<WordList> = OnceLock::new();
    WORD_LIST.get_or_init(|| {
        let mut words = Vec::new();
        let mut index = HashMap::new();
        for word in LIST
            .lines()
            .filter_map(|line| line.split_whitespace().nth(1))
        {
            match index.entry(letters(word)) {
                std::collections::hash_map::Entry::Vacant(e) => {
                    e.insert(words.len() as u16);
                    words.push(word);
                }
                // Shown without the hyphen.
                std::collections::hash_map::Entry::Occupied(e) => {
                    words[usize::from(*e.get())] = word;
                }
            }
        }
        WordList { words, index }
    })
}

/// A word as it is matched: lowercase letters only ("Yo-Yo" is "yoyo").
fn letters(word: &str) -> String {
    word.chars()
        .filter(|c| c.is_alphabetic())
        .flat_map(char::to_lowercase)
        .collect()
}

fn index_of(word: &str) -> Option<u16> {
    list().index.get(&letters(word)).copied()
}

/// Whether `word` is on the list, for checking a field while it is typed.
pub fn is_pairing_word(word: &str) -> bool {
    index_of(word).is_some()
}

/// Six words, as indices into the list.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct WordCode([u16; WORDS]);

impl WordCode {
    pub fn random() -> Self {
        let n = list().words.len() as u32;
        // Rejection sampling keeps every word equally likely.
        let limit = (1u32 << 16) - (1u32 << 16) % n;
        let mut out = [0u16; WORDS];
        let mut filled = 0;
        while filled < WORDS {
            let bytes: [u8; 32] = random();
            for pair in bytes.chunks(2) {
                let v = u32::from(u16::from_be_bytes([pair[0], pair[1]]));
                if v < limit && filled < WORDS {
                    out[filled] = (v % n) as u16;
                    filled += 1;
                }
            }
        }
        WordCode(out)
    }

    /// Reads six words typed by a person: case, numbering ("1 maple"),
    /// commas, dots, hyphens between words and extra spaces do not matter.
    pub fn parse(text: &str) -> Result<Self> {
        let mut found = Vec::new();
        for token in text.split(|c: char| c.is_whitespace() || ",;·.\u{060C}".contains(c)) {
            if letters(token).is_empty() {
                continue;
            }
            if let Some(i) = index_of(token) {
                found.push(i);
                continue;
            }
            // "maple-harbor-quiet" typed as one.
            for part in token.split(['-', '\u{2010}', '\u{2013}', '_', '/']) {
                if letters(part).is_empty() {
                    continue;
                }
                let i = index_of(part).ok_or_else(|| {
                    Error::InvalidArgument(format!(
                        "“{}” is not one of the words Inkstead shows. Check word {}.",
                        part.trim(),
                        found.len() + 1
                    ))
                })?;
                found.push(i);
            }
        }
        <[u16; WORDS]>::try_from(found.as_slice())
            .map(WordCode)
            .map_err(|_| Error::InvalidArgument("Type all six words, in the same order.".into()))
    }

    /// Whether `text` holds six words and nothing else.
    pub fn looks_like(text: &str) -> bool {
        Self::parse(text).is_ok()
    }

    pub fn words(&self) -> Vec<String> {
        self.0
            .iter()
            .map(|&i| list().words[usize::from(i)].to_owned())
            .collect()
    }

    /// The slot of try `attempt` on the server, from the first two words.
    pub fn pair_id(&self, attempt: u8) -> [u8; 16] {
        let mut input = Vec::with_capacity(5);
        input.extend_from_slice(&self.0[0].to_be_bytes());
        input.extend_from_slice(&self.0[1].to_be_bytes());
        input.push(attempt);
        let id = blake3::derive_key("inkstead pair words id v1", &input);
        let mut pair_id = [0u8; 16];
        pair_id.copy_from_slice(&id[..16]);
        pair_id
    }

    fn password(&self) -> Password {
        let mut pw = b"inkstead pair words v1:".to_vec();
        for i in self.0 {
            pw.extend_from_slice(&i.to_be_bytes());
        }
        Password::new(&pw)
    }
}

fn identities(pair_id: &[u8; 16]) -> (Identity, Identity) {
    let mut offer = b"inkstead offer ".to_vec();
    offer.extend_from_slice(pair_id);
    let mut join = b"inkstead join ".to_vec();
    join.extend_from_slice(pair_id);
    (Identity::new(&offer), Identity::new(&join))
}

/// The QR code's pairing secret from the SPAKE2 key.
fn secret_from(key: &[u8], pair_id: &[u8; 16]) -> [u8; 32] {
    let mut input = key.to_vec();
    input.extend_from_slice(pair_id);
    blake3::derive_key("inkstead pair words secret v1", &input)
}

fn offer_tag(secret: &[u8; 32]) -> [u8; TAG_LEN] {
    let tag = blake3::keyed_hash(secret, b"inkstead pair words offer");
    let mut out = [0u8; TAG_LEN];
    out.copy_from_slice(&tag.as_bytes()[..TAG_LEN]);
    out
}

/// Why an exchange on the offering side ended without a secret.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum OfferEnd {
    /// The five minutes are over.
    Expired,
    /// Every try was used.
    TooManyTries,
    /// Not a SPAKE2 message; the try is used.
    BadMessage,
}

impl From<OfferEnd> for Error {
    fn from(end: OfferEnd) -> Self {
        Error::Sync(
            match end {
                OfferEnd::Expired => EXPIRED,
                OfferEnd::TooManyTries => TOO_MANY_TRIES,
                OfferEnd::BadMessage => "the new device sent an unreadable pairing message",
            }
            .into(),
        )
    }
}

/// The offering device's side: one slot per try, each answered once.
pub(crate) struct WordsOffer {
    code: WordCode,
    expires_ms: i64,
    /// Slots opened so far; the current one is `opened - 1`.
    opened: u8,
}

impl WordsOffer {
    pub fn new(code: WordCode, expires_ms: i64) -> Self {
        WordsOffer {
            code,
            expires_ms,
            opened: 0,
        }
    }

    pub fn code(&self) -> &WordCode {
        &self.code
    }

    pub fn tries_left(&self) -> u8 {
        MAX_TRIES - self.opened
    }

    /// The pair id of the next slot to open. Every slot is a try, also
    /// one the new device leaves without a word.
    pub fn next_slot(&mut self, now_ms: i64) -> std::result::Result<[u8; 16], OfferEnd> {
        if now_ms >= self.expires_ms {
            return Err(OfferEnd::Expired);
        }
        if self.opened >= MAX_TRIES {
            return Err(OfferEnd::TooManyTries);
        }
        self.opened += 1;
        Ok(self.code.pair_id(self.opened - 1))
    }

    /// Answers the new device's first message on the current slot: the
    /// reply to send and the pairing secret, which matches the new
    /// device's only when it typed the same words. Whether it did shows
    /// when its `PairRequest` opens with that secret.
    pub fn answer(
        &self,
        message: &[u8],
        now_ms: i64,
    ) -> std::result::Result<(Vec<u8>, [u8; 32]), OfferEnd> {
        if now_ms >= self.expires_ms {
            return Err(OfferEnd::Expired);
        }
        let Some(slot) = self.opened.checked_sub(1) else {
            return Err(OfferEnd::BadMessage);
        };
        let theirs = message
            .strip_prefix(MAGIC.as_slice())
            .filter(|m| m.len() == SPAKE_LEN)
            .ok_or(OfferEnd::BadMessage)?;
        let pair_id = self.code.pair_id(slot);
        let (a, b) = identities(&pair_id);
        let (state, ours) = Spake2::<Ed25519Group>::start_a(&self.code.password(), &a, &b);
        let key = state.finish(theirs).map_err(|_| OfferEnd::BadMessage)?;
        let secret = secret_from(&key, &pair_id);
        let mut reply = MAGIC.to_vec();
        reply.extend_from_slice(&ours);
        reply.extend_from_slice(&offer_tag(&secret));
        Ok((reply, secret))
    }
}

/// The new device's side of one try.
pub(crate) struct WordsJoin {
    state: Spake2<Ed25519Group>,
    pair_id: [u8; 16],
}

impl WordsJoin {
    /// Starts a try on slot `attempt`; send the message first.
    pub fn start(code: &WordCode, attempt: u8) -> (Self, Vec<u8>) {
        let pair_id = code.pair_id(attempt);
        let (a, b) = identities(&pair_id);
        let (state, ours) = Spake2::<Ed25519Group>::start_b(&code.password(), &a, &b);
        let mut message = MAGIC.to_vec();
        message.extend_from_slice(&ours);
        (WordsJoin { state, pair_id }, message)
    }

    /// The pairing secret from the offering device's reply, or
    /// [`WRONG_WORDS`] when its tag shows other words.
    pub fn finish(self, reply: &[u8]) -> Result<[u8; 32]> {
        let unreadable = || Error::Sync("the other device sent an unreadable reply".into());
        let body = reply
            .strip_prefix(MAGIC.as_slice())
            .filter(|b| b.len() == SPAKE_LEN + TAG_LEN)
            .ok_or_else(unreadable)?;
        let (theirs, tag) = body.split_at(SPAKE_LEN);
        let key = self.state.finish(theirs).map_err(|_| unreadable())?;
        let secret = secret_from(&key, &self.pair_id);
        // Constant time is not needed: a wrong tag ends this try for good.
        if offer_tag(&secret).as_slice() != tag {
            return Err(Error::Sync(WRONG_WORDS.into()));
        }
        Ok(secret)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sync::crypto::{confirm_code, decrypt, encrypt, pair_channel_key};

    const NOW: i64 = 1_000_000;
    const LATER: i64 = NOW + 300_000;

    fn exchange(
        offer: &mut WordsOffer,
        typed: &WordCode,
        now: i64,
    ) -> (Result<[u8; 32]>, Option<[u8; 32]>) {
        offer.next_slot(now).expect("a slot");
        let attempt = MAX_TRIES - offer.tries_left() - 1;
        let (join, message) = WordsJoin::start(typed, attempt);
        let (reply, offer_secret) = offer.answer(&message, now).expect("an answer");
        (join.finish(&reply), Some(offer_secret))
    }

    #[test]
    fn the_list_is_the_eff_short_list() {
        let l = list();
        assert_eq!(l.words.len(), 1295, "yo-yo and yoyo are one word");
        assert_eq!(l.index.len(), 1295);
        assert_eq!(l.words[0], "acid");
        assert_eq!(l.words[1294], "zoom");
        assert_eq!(index_of("yoyo"), index_of("Yo-Yo"));
        assert!(l.words.iter().all(|w| (3..=5).contains(&letters(w).len())));
        assert!(is_pairing_word("Bacon"));
        assert!(is_pairing_word("yoyo"));
        assert!(!is_pairing_word("inkstead"));
    }

    #[test]
    fn typed_words_read_back() {
        for _ in 0..50 {
            let code = WordCode::random();
            let words = code.words();
            assert_eq!(words.len(), WORDS);
            assert_eq!(WordCode::parse(&words.join(" ")).unwrap(), code);
            let numbered: String = words
                .iter()
                .enumerate()
                .map(|(i, w)| format!("{} {}\n", i + 1, w.to_uppercase()))
                .collect();
            assert_eq!(WordCode::parse(&numbered).unwrap(), code);
            assert_eq!(WordCode::parse(&words.join("-")).unwrap(), code);
        }
        let code = WordCode::parse("acid, yo-yo, zoom  acorn·acre zone").unwrap();
        assert_eq!(code.words()[1], "yoyo");
        let err = WordCode::parse("acid acorn acre zone zoom").unwrap_err();
        assert!(err.to_string().contains("six words"), "{err}");
        let err = WordCode::parse("acid acorn mapel zone zoom acre").unwrap_err();
        assert!(err.to_string().contains("word 3"), "{err}");
        assert!(WordCode::looks_like("acid acorn acre zone zoom yo-yo"));
        assert!(!WordCode::looks_like("ABCD-EFGH-1234"));
    }

    #[test]
    fn random_codes_differ_and_use_the_whole_list() {
        let a = WordCode::random();
        let b = WordCode::random();
        assert_ne!(a, b);
        let mut seen = std::collections::HashSet::new();
        for _ in 0..2000 {
            seen.extend(WordCode::random().0);
        }
        assert!(seen.len() > 1200, "{}", seen.len());
        assert!(seen.iter().all(|&i| i < 1295));
    }

    #[test]
    fn slots_come_from_the_first_two_words_only() {
        let code = WordCode::parse("bacon cider quiet lunar seven oasis").unwrap();
        let other = WordCode::parse("bacon cider zoom zone acid acre").unwrap();
        assert_eq!(code.pair_id(0), other.pair_id(0));
        assert_ne!(code.pair_id(0), code.pair_id(1));
        let swapped = WordCode::parse("cider bacon quiet lunar seven oasis").unwrap();
        assert_ne!(code.pair_id(0), swapped.pair_id(0));
    }

    #[test]
    fn both_sides_derive_the_same_key() {
        let code = WordCode::random();
        let mut offer = WordsOffer::new(code, LATER);
        let (joined, offered) = exchange(&mut offer, &code, NOW);
        let secret = joined.unwrap();
        assert_eq!(Some(secret), offered);
        // From here it is the QR code's channel: same key, same digits.
        let key = pair_channel_key(&secret);
        let frame = encrypt(&key, b"PairRequest", &[]).unwrap();
        assert_eq!(
            decrypt(&pair_channel_key(&offered.unwrap()), &frame, &[]).unwrap(),
            b"PairRequest"
        );
        assert_eq!(
            confirm_code(&secret, &frame),
            confirm_code(&offered.unwrap(), &frame)
        );
        // Every exchange makes a new secret.
        let mut again = WordsOffer::new(code, LATER);
        let (second, _) = exchange(&mut again, &code, NOW);
        assert_ne!(second.unwrap(), secret);
    }

    #[test]
    fn wrong_words_fail_cleanly() {
        let code = WordCode::parse("bacon cider quiet lunar seven oasis").unwrap();
        // One word off, the slot still right.
        let typo = WordCode::parse("bacon cider quiet lunar seven oval").unwrap();
        let mut offer = WordsOffer::new(code, LATER);
        let (joined, _) = exchange(&mut offer, &typo, NOW);
        let err = joined.unwrap_err();
        assert_eq!(err.to_string(), format!("sync: {WRONG_WORDS}"));
        // The right words work on the next try.
        let (joined, offered) = exchange(&mut offer, &code, NOW);
        assert_eq!(Some(joined.unwrap()), offered);
        // Garbage is refused and costs the try.
        let mut offer = WordsOffer::new(code, LATER);
        offer.next_slot(NOW).unwrap();
        assert_eq!(
            offer.answer(b"hello", NOW).unwrap_err(),
            OfferEnd::BadMessage
        );
        let (_, mut message) = WordsJoin::start(&code, 0);
        message.truncate(10);
        assert_eq!(
            offer.answer(&message, NOW).unwrap_err(),
            OfferEnd::BadMessage
        );
        assert_eq!(offer.tries_left(), MAX_TRIES - 1);
        // A reply that is not one.
        let (join, _) = WordsJoin::start(&code, 0);
        assert!(join.finish(b"ikw1short").is_err());
    }

    #[test]
    fn tries_are_limited() {
        let code = WordCode::random();
        let wrong = WordCode::random();
        let mut offer = WordsOffer::new(code, LATER);
        for _ in 0..MAX_TRIES {
            let (joined, _) = exchange(&mut offer, &wrong, NOW);
            assert!(joined.is_err());
        }
        assert_eq!(offer.tries_left(), 0);
        assert_eq!(offer.next_slot(NOW).unwrap_err(), OfferEnd::TooManyTries);
        let err: Error = OfferEnd::TooManyTries.into();
        assert!(err.to_string().contains("too often"), "{err}");
        // Each try had its own slot.
        let ids: std::collections::HashSet<_> = (0..MAX_TRIES).map(|i| code.pair_id(i)).collect();
        assert_eq!(ids.len(), usize::from(MAX_TRIES));
    }

    #[test]
    fn a_code_expires() {
        let code = WordCode::random();
        let mut offer = WordsOffer::new(code, LATER);
        assert_eq!(offer.next_slot(LATER).unwrap_err(), OfferEnd::Expired);
        offer.next_slot(LATER - 1).unwrap();
        let (_, message) = WordsJoin::start(&code, 0);
        assert_eq!(
            offer.answer(&message, LATER).unwrap_err(),
            OfferEnd::Expired
        );
        assert!(offer.answer(&message, LATER - 1).is_ok());
        let err: Error = OfferEnd::Expired.into();
        assert!(err.to_string().contains("no longer valid"), "{err}");
    }
}
