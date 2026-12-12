// SPDX-License-Identifier: GPL-3.0-or-later

//! The Inkstead core: the library on disk, the ink format and the CRDT
//! document model shared by the iPadOS, Android and HarmonyOS apps.
//!
//! A library is a plain folder. Every notebook, page and note is a Yrs
//! document; the readable files (`book.json`, `.inkj`, `.md`) are written
//! from it, and every change is kept in a per-device log under
//! `.inkstead/crdt/`.

pub mod ai;
pub mod applock;
pub mod assets;
pub mod assistant;
pub mod audio;
pub mod backup;
pub mod bases;
pub mod book;
pub mod cache;
pub mod capture;
pub mod cloudfolder;
pub mod crash;
pub mod crdt;
pub mod daily;
pub mod datenames;
pub mod diagram;
pub mod display;
pub mod doc;
pub mod docann;
pub mod document;
pub mod edit;
pub mod epub;
pub mod error;
pub mod exchange;
pub mod fonts;
#[cfg(test)]
mod fuzz;
pub mod graph;
pub mod history;
pub mod hlc;
pub mod ids;
pub mod ignore;
pub mod import;
pub mod import_runs;
pub mod index;
pub mod ink;
pub mod inkblock;
pub mod inklinks;
pub mod layers;
pub mod library;
pub mod looks;
pub mod manifest;
pub mod markdown;
mod materialize;
pub mod math;
pub mod measure;
pub mod merge;
pub mod mirror;
pub mod notetitle;
pub mod objects;
pub mod order;
pub mod outline;
pub mod pageflow;
pub mod paper;
pub mod paths;
pub mod pdf;
pub mod penbox;
pub mod perf;
pub mod planner;
pub mod recognize;
mod relink;
mod remote;
pub mod render;
pub mod resolve;
mod samefile;
mod saved_searches;
pub mod scan;
pub mod secrets;
pub mod selection;
pub mod shapes;
pub mod slides;
pub mod smartink;
pub mod speech;
pub mod stickers;
pub mod study;
pub mod sync;
pub mod system_search;
mod tag_ops;
pub mod tasks;
pub mod template;
pub mod templates;
pub mod text;
pub mod touch;
pub mod touch_recording;
pub mod trash;
pub mod tree;
pub mod turn;
mod util;
pub mod vault;
pub mod whiteboard;
pub mod workspace;

pub use backup::nextcloud::{
    NextcloudCredentials, NextcloudLogin, nextcloud_login_poll, nextcloud_login_start,
};
pub use backup::{
    BackupEntry, BackupMade, BackupSchedule, BackupSettings, back_up_closed_library,
    backups_to_remove, check_folder_backup_password, check_webdav_backup_password,
    list_folder_backups, list_webdav_backups, restore_folder_backup, restore_webdav_backup,
    restore_webdav_backup_with_password, set_webdav_chunk_for_test, webdav_check,
};
pub use book::{BookFile, Direction, Layer, PageEntry};
pub use cloudfolder::{CloudDevice, CloudFolderStatus, conflict_copy_name};
pub use doc::note::Note;
pub use doc::notebook::{DELETED_PAGE_DAYS, DeletedPage, Notebook, PageSummary};
pub use doc::page::Page;
pub use edit::{PageChange, PageEditor, PendingSave, StrokeView};
pub use error::{Error, Result};
pub use exchange::set_onenote_endpoints_for_test;
pub use graph::{GraphEdge, GraphNode, GraphNodeKind, GraphOptions, LocalGraph};
pub use history::{DiffKind, DiffSpan, NoteVersion, PageVersion, VersionReason};
pub use ids::{DeviceId, ItemId, LayerId, NotebookId, ObjectId, PageId, StrokeId};
pub use index::api::{IndexStatus, LinkRef, SearchHit, TagCount};
pub use ink::inkj::InkjFile;
pub use ink::pressure::{PRESSURE_CURVE_KEY, PressureCurve};
pub use ink::{
    Brush, Color, InkPoint, LineStyle, NewStroke, Orientation, PaperSize, Stroke, StrokeStyle, Tool,
};
pub use library::{
    ChangeKind, Handoff, Library, LibraryChange, LibraryInfo, NotebookKind, NotebookSummary,
    Observer, OpenOptions,
};
pub use looks::{BuiltinCover, FOLDER_COLORS, FOLDER_SYMBOLS, builtin_cover_png, builtin_covers};
pub use markdown::props::Property;
pub use markdown::spans::{MdSpan, MdSpanKind};
pub use mirror::{MirrorAction, MirrorStep, RemoteFile};
pub use penbox::PenPreset;
pub use saved_searches::SavedSearch;
pub use sync::cloud::cloud_auth_start_for_join;
pub use sync::cloud::davbox::set_webdav_poll_for_test;
#[doc(hidden)]
pub use sync::cloud::oauth::set_cloud_endpoints_for_test;
pub use sync::transport::{
    CloudAuthRequest, CloudProvider, LAN_SERVICE_TYPE, LanAdapter, LanPeer, Transport,
};
pub use sync::{
    DeviceDetails, DeviceInfo, JoinPending, MoveServerResult, PairingOffer, PairingRequest,
    PairingState, SyncNotice, SyncNoticeLevel, SyncState, SyncStatus, device_fingerprint,
    is_pairing_word, recover_library, start_join,
};
pub use sync::{start_join_from_cloud, start_join_from_folder, start_join_from_webdav};
pub use tag_ops::{TagOperationReport, TagRemoval};
pub use template::builtin_templates;
pub use trash::TrashEntry;
pub use tree::{ItemKind, LibraryItem, SortField, SortOrder};
pub use vault::{EncryptionStatus, NotebookAccess, password_strength, set_work_factor_for_test};
pub use workspace::{MAIN_WINDOW, MAX_WINDOWS, Workspace, WorkspaceTab};

/// Style ranges for the Markdown editor (MD-01), in UTF-16 code units.
pub fn markdown_spans(text: &str) -> Vec<MdSpan> {
    markdown::spans::spans(text)
}

/// The reading view of a note outside any library: every wikilink renders
/// as unresolved and images keep their paths. Use
/// [`Library::markdown_html`] for a note in a library.
pub fn markdown_html_standalone(text: &str, note_path: &str) -> String {
    let resolver = resolve::Resolver::default();
    let ctx = markdown::html::HtmlContext {
        root: std::path::Path::new("/"),
        resolver: &resolver,
        read_note: &|_| None,
    };
    markdown::html::to_html(text, note_path, &ctx)
}

/// A note's YAML front matter as key and value pairs, in file order (MD-10).
pub fn note_properties(text: &str) -> Vec<Property> {
    markdown::props::properties(text)
}

/// Version of this crate.
pub const CORE_VERSION: &str = env!("CARGO_PKG_VERSION");

/// The core version string shown in the apps (Settings, About).
pub fn core_version() -> String {
    CORE_VERSION.to_owned()
}

/// Value written to the `generator` field of `.inkj` files. It names no
/// platform, so all platforms write identical files.
pub fn generator() -> String {
    format!("Inkstead {CORE_VERSION}")
}
