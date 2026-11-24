// SPDX-License-Identifier: GPL-3.0-or-later

//! Prefixed identifiers.
//!
//! New identifiers are a short type prefix, a dash and a ULID, for example
//! `p-01JBX4Q8RW3KZ5V7N2M4C6T8E0`. Identifiers read from files only have to
//! match `<prefix>-[A-Za-z0-9_-]{1,64}`, so hand-written ids like `l-main` work.

use std::fmt;

use serde::{Deserialize, Serialize};
use ulid::Ulid;

const MAX_ID_BODY: usize = 64;

/// Returned when a string is not a valid identifier of the expected kind.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InvalidId {
    pub expected_prefix: &'static str,
    pub value: String,
}

impl fmt::Display for InvalidId {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "{:?} is not a valid id (expected \"{}-\" followed by letters, digits, '_' or '-')",
            self.value, self.expected_prefix
        )
    }
}

impl std::error::Error for InvalidId {}

fn is_valid(prefix: &str, value: &str) -> bool {
    let Some(body) = value
        .strip_prefix(prefix)
        .and_then(|rest| rest.strip_prefix('-'))
    else {
        return false;
    };
    !body.is_empty()
        && body.len() <= MAX_ID_BODY
        && body
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
}

macro_rules! prefixed_id {
    ($(#[$meta:meta])* $name:ident, $prefix:literal) => {
        $(#[$meta])*
        #[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
        #[serde(try_from = "String", into = "String")]
        pub struct $name(String);

        impl $name {
            pub const PREFIX: &'static str = $prefix;

            /// Creates a new identifier from a fresh ULID.
            pub fn generate() -> Self {
                Self(format!("{}-{}", $prefix, Ulid::generate()))
            }

            pub fn parse(value: &str) -> Result<Self, InvalidId> {
                if is_valid($prefix, value) {
                    Ok(Self(value.to_owned()))
                } else {
                    Err(InvalidId { expected_prefix: $prefix, value: value.to_owned() })
                }
            }

            pub fn as_str(&self) -> &str {
                &self.0
            }
        }

        impl TryFrom<String> for $name {
            type Error = InvalidId;

            fn try_from(value: String) -> Result<Self, Self::Error> {
                if is_valid($prefix, &value) {
                    Ok(Self(value))
                } else {
                    Err(InvalidId { expected_prefix: $prefix, value })
                }
            }
        }

        impl From<$name> for String {
            fn from(id: $name) -> String {
                id.0
            }
        }

        impl AsRef<str> for $name {
            fn as_ref(&self) -> &str {
                &self.0
            }
        }

        impl fmt::Display for $name {
            fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
                f.write_str(&self.0)
            }
        }
    };
}

prefixed_id!(
    /// A notebook (`book.json` field `id`). Prefix `b`.
    NotebookId,
    "b"
);
prefixed_id!(
    /// A notebook page. The page file is `<id>.inkj`. Prefix `p`.
    PageId,
    "p"
);
prefixed_id!(
    /// A stroke on a page. Prefix `s`.
    StrokeId,
    "s"
);
prefixed_id!(
    /// A layer of a notebook. Prefix `l`.
    LayerId,
    "l"
);
prefixed_id!(
    /// A device that writes to a library. Its CRDT log lives in
    /// `.inkstead/crdt/<id>/`. Prefix `d`.
    DeviceId,
    "d"
);
prefixed_id!(
    /// An object on a page (text box, image, ...). Prefix `o`.
    ObjectId,
    "o"
);
prefixed_id!(
    /// An item in the library manifest (SYN-01): a folder, note, notebook
    /// or file. It survives renames and moves. Prefix `i`.
    ItemId,
    "i"
);

impl LayerId {
    /// The layer every new notebook starts with.
    pub fn main() -> Self {
        Self("l-main".to_owned())
    }
}

/// A new library id: a bare ULID without a prefix.
pub fn new_library_id() -> String {
    Ulid::generate().to_string()
}

/// Whether `id` can be a library id. It names a folder under
/// `<app-data>/libraries/`, and it comes from outside (a `library.json` in
/// a shared or cloud folder, a join answer), so it must be a plain name:
/// letters, digits, `-` and `_`, at most 64 of them.
/// The folder of library `id`'s own data in the app data folder (`libraries/<id>`). An id from
/// outside (a pairing peer, a recovery bundle, a shared `library.json`) that is not a plain
/// name is refused before it becomes a path.
pub(crate) fn library_data_dir(
    app_data: &std::path::Path,
    id: &str,
) -> crate::error::Result<std::path::PathBuf> {
    if !is_library_id(id) {
        return Err(crate::error::Error::InvalidArgument(
            "a library id must be a plain name".into(),
        ));
    }
    Ok(app_data.join("libraries").join(id))
}

pub fn is_library_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 64
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_library_data_dir_is_inside_libraries() {
        let app = std::path::Path::new("/app");
        assert_eq!(
            library_data_dir(app, "01JB9W6Q3K7Z8X9Y0A1B2C3D4E").unwrap(),
            app.join("libraries/01JB9W6Q3K7Z8X9Y0A1B2C3D4E")
        );
        for bad in ["", "..", "../x", "a/b", "a\\b", "/abs", "x\0y"] {
            assert!(library_data_dir(app, bad).is_err(), "{bad:?}");
        }
    }

    #[test]
    fn library_ids_are_plain_names() {
        assert!(is_library_id(&new_library_id()));
        assert!(is_library_id("lib-1"));
        for bad in [
            "",
            "..",
            "../x",
            "a/b",
            "a\\b",
            "/x",
            "x y",
            &"x".repeat(65),
        ] {
            assert!(!is_library_id(bad), "{bad:?}");
        }
    }

    #[test]
    fn generated_ids_have_prefix_and_ulid() {
        let id = PageId::generate();
        let body = id.as_str().strip_prefix("p-").unwrap();
        assert_eq!(body.len(), 26);
        assert!(Ulid::from_string(body).is_ok());
        assert_eq!(PageId::parse(id.as_str()).unwrap(), id);
    }

    #[test]
    fn parse_checks_prefix_and_characters() {
        assert!(LayerId::parse("l-main").is_ok());
        assert!(LayerId::parse("p-main").is_err());
        assert!(LayerId::parse("l-").is_err());
        assert!(PageId::parse("p-../../etc").is_err());
        assert!(PageId::parse("p-a b").is_err());
        assert!(PageId::parse(&format!("p-{}", "x".repeat(65))).is_err());
    }

    #[test]
    fn serde_rejects_invalid_ids() {
        let ok: StrokeId = serde_json::from_str("\"s-01JBX4Q8RW3K\"").unwrap();
        assert_eq!(ok.as_str(), "s-01JBX4Q8RW3K");
        assert!(serde_json::from_str::<StrokeId>("\"x-1\"").is_err());
    }
}
