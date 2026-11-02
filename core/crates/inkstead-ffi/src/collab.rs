// SPDX-License-Identifier: GPL-3.0-or-later

//! Real-time collaboration (M8, `docs/collaboration.md`): members, invites,
//! join requests, sharing a folder or note, and presence. Calls marked
//! "waits for the network" must run off the main thread; the presence
//! calls return at once and may be made for every pen sample.

use std::sync::Arc;

use inkstead_core::sync as cs;

use crate::{InkLibrary, InksteadError};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum MemberRole {
    Owner,
    Admin,
    Editor,
    Reader,
}

impl From<cs::MemberRole> for MemberRole {
    fn from(r: cs::MemberRole) -> Self {
        match r {
            cs::MemberRole::Owner => MemberRole::Owner,
            cs::MemberRole::Admin => MemberRole::Admin,
            cs::MemberRole::Editor => MemberRole::Editor,
            cs::MemberRole::Reader => MemberRole::Reader,
        }
    }
}

impl From<MemberRole> for cs::MemberRole {
    fn from(r: MemberRole) -> Self {
        match r {
            MemberRole::Owner => cs::MemberRole::Owner,
            MemberRole::Admin => cs::MemberRole::Admin,
            MemberRole::Editor => cs::MemberRole::Editor,
            MemberRole::Reader => cs::MemberRole::Reader,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Member {
    pub person_id: String,
    pub name: String,
    /// ARGB.
    pub color: u32,
    pub role: MemberRole,
    pub this_person: bool,
    pub online: bool,
}

impl From<cs::Member> for Member {
    fn from(m: cs::Member) -> Self {
        Member {
            person_id: m.person_id,
            name: m.name,
            color: m.color,
            role: m.role.into(),
            this_person: m.this_person,
            online: m.online,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Invite {
    pub id: String,
    /// The link to send (empty when this device doesn't know it).
    pub link: String,
    pub role: MemberRole,
    pub expires_ms: i64,
    pub max_uses: u32,
    pub uses: u32,
    pub confirm: bool,
}

impl From<cs::Invite> for Invite {
    fn from(i: cs::Invite) -> Self {
        Invite {
            id: i.id,
            link: i.link,
            role: i.role.into(),
            expires_ms: i.expires_ms,
            max_uses: i.max_uses,
            uses: i.uses,
            confirm: i.confirm,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct JoinRequest {
    pub id: String,
    pub name: String,
    pub platform: String,
    pub role: MemberRole,
    /// 6 digits; the person who asks sees the same.
    pub confirm_code: String,
    pub created_ms: i64,
}

impl From<cs::JoinRequest> for JoinRequest {
    fn from(r: cs::JoinRequest) -> Self {
        JoinRequest {
            id: r.id,
            name: r.name,
            platform: r.platform,
            role: r.role.into(),
            confirm_code: r.confirm_code,
            created_ms: r.created_ms,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct InviteLink {
    /// Empty for an invite over the local network.
    pub server_url: String,
    pub library_name: String,
    /// A library without a server: joining needs the inviting device on
    /// the same network.
    pub over_lan: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CursorRange {
    pub anchor: u32,
    pub head: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct PagePoint {
    pub x: f32,
    pub y: f32,
}

#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct PageRect {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
}

impl From<cs::PageRect> for PageRect {
    fn from(r: cs::PageRect) -> Self {
        PageRect {
            x: r.x,
            y: r.y,
            width: r.width,
            height: r.height,
        }
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct LiveStroke {
    /// ARGB.
    pub color: u32,
    pub width: f32,
    /// x, y, pressure, ... in page coordinates.
    pub points: Vec<f32>,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct Peer {
    pub person_id: String,
    pub name: String,
    pub color: u32,
    pub item: Option<String>,
    pub page: Option<String>,
    pub cursor: Option<CursorRange>,
    pub pointer: Option<PagePoint>,
    pub tool: String,
    pub stroke: Option<LiveStroke>,
    /// The part of the notebook page on their screen.
    pub viewport: Option<PageRect>,
    /// The first visible place in a Markdown note (UTF-16).
    pub top: Option<u32>,
    /// The person they follow.
    pub following: Option<String>,
    pub last_seen_ms: i64,
}

impl From<cs::Peer> for Peer {
    fn from(p: cs::Peer) -> Self {
        Peer {
            person_id: p.person_id,
            name: p.name,
            color: p.color,
            item: p.item,
            page: p.page,
            cursor: p.cursor.map(|c| CursorRange {
                anchor: c.anchor,
                head: c.head,
            }),
            pointer: p.pointer.map(|q| PagePoint { x: q.x, y: q.y }),
            tool: p.tool,
            stroke: p.stroke.map(|s| LiveStroke {
                color: s.color,
                width: s.width,
                points: s.points,
            }),
            viewport: p.viewport.map(Into::into),
            top: p.top,
            following: p.following,
            last_seen_ms: p.last_seen_ms,
        }
    }
}

/// What a person followed shows (Follow).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct FollowTarget {
    pub person_id: String,
    pub name: String,
    pub color: u32,
    pub item: Option<String>,
    pub page: Option<String>,
    pub viewport: Option<PageRect>,
    pub top: Option<u32>,
}

impl From<cs::FollowTarget> for FollowTarget {
    fn from(t: cs::FollowTarget) -> Self {
        FollowTarget {
            person_id: t.person_id,
            name: t.name,
            color: t.color,
            item: t.item,
            page: t.page,
            viewport: t.viewport.map(Into::into),
            top: t.top,
        }
    }
}

/// A run of text by one person (UTF-16 units, `start..end`).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AuthorSpan {
    pub start: u32,
    pub end: u32,
    pub person_id: String,
    pub name: String,
    pub color: u32,
}

/// The person who drew a stroke.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct StrokeAuthor {
    pub stroke_id: String,
    pub person_id: String,
    pub name: String,
    pub color: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum MountKind {
    Library,
    Folder,
    Note,
    Notebook,
}

/// A shared item shown in this library's tree.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Mount {
    pub id: String,
    /// The folder it is in (`""` for the root).
    pub parent: String,
    pub name: String,
    pub library_id: String,
    /// The item inside the shared library (`""` for all of it).
    pub item: String,
    pub kind: MountKind,
}

impl From<cs::Mount> for Mount {
    fn from(m: cs::Mount) -> Self {
        Mount {
            id: m.id,
            parent: m.parent,
            name: m.name,
            library_id: m.library_id,
            item: m.item,
            kind: match m.kind {
                cs::MountKind::Library => MountKind::Library,
                cs::MountKind::Folder => MountKind::Folder,
                cs::MountKind::Note => MountKind::Note,
                cs::MountKind::Notebook => MountKind::Notebook,
            },
        }
    }
}

impl From<Mount> for cs::Mount {
    fn from(m: Mount) -> Self {
        cs::Mount {
            id: m.id,
            parent: m.parent,
            name: m.name,
            library_id: m.library_id,
            item: m.item,
            kind: match m.kind {
                MountKind::Library => cs::MountKind::Library,
                MountKind::Folder => cs::MountKind::Folder,
                MountKind::Note => cs::MountKind::Note,
                MountKind::Notebook => cs::MountKind::Notebook,
            },
        }
    }
}

/// The folder of a mount's library on this device, among the libraries in
/// `libraries_dir`; `None` when this device doesn't have it.
#[uniffi::export]
pub fn resolve_mount(mount: Mount, libraries_dir: String) -> Option<String> {
    cs::resolve_mount(&mount.into(), &libraries_dir)
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct LibraryFolder {
    pub path: String,
    pub id: String,
    pub name: String,
}

/// The libraries directly inside `dir` (the app's folder of libraries
/// shared with it), by name.
#[uniffi::export]
pub fn libraries_in(dir: String) -> Vec<LibraryFolder> {
    cs::libraries_in(std::path::Path::new(&dir))
        .into_iter()
        .map(|l| LibraryFolder {
            path: l.path,
            id: l.id,
            name: l.name,
        })
        .collect()
}

/// What an invite link names, or `None` for anything else.
#[uniffi::export]
pub fn parse_invite_link(link: String) -> Option<InviteLink> {
    cs::parse_invite_link(&link).map(|l| InviteLink {
        server_url: l.server_url,
        library_name: l.library_name,
        over_lan: l.over_lan,
    })
}

/// Joining someone else's library: show `confirm_code`, then call `wait`
/// until it returns the library.
#[derive(uniffi::Object)]
pub struct InviteJoin {
    inner: cs::InviteJoin,
}

#[uniffi::export]
impl InviteJoin {
    pub fn confirm_code(&self) -> String {
        self.inner.confirm_code()
    }

    pub fn library_name(&self) -> String {
        self.inner.library_name()
    }

    pub fn role(&self) -> MemberRole {
        self.inner.role().into()
    }

    /// Waits up to `timeout_ms`: `None` while the other person has not
    /// answered yet. Waits for the network.
    pub fn wait(&self, timeout_ms: u64) -> Result<Option<Arc<InkLibrary>>, InksteadError> {
        Ok(self.inner.wait(timeout_ms)?.map(InkLibrary::wrap))
    }

    pub fn cancel(&self) {
        self.inner.cancel();
    }
}

/// Opens an invite link into the empty folder `target_dir` and asks to
/// join, as `person_name`. Waits for the network.
#[uniffi::export]
pub fn start_invite_join(
    link: String,
    target_dir: String,
    app_data_dir: String,
    person_name: String,
    device_name: String,
    platform: String,
) -> Result<Arc<InviteJoin>, InksteadError> {
    let inner = cs::start_invite_join(
        &link,
        &target_dir,
        &app_data_dir,
        &person_name,
        &device_name,
        &platform,
    )?;
    Ok(Arc::new(InviteJoin { inner }))
}

#[uniffi::export]
impl InkLibrary {
    pub fn is_shared(&self) -> bool {
        self.inner.is_shared()
    }

    pub fn display_name(&self) -> String {
        self.inner.display_name()
    }

    pub fn set_display_name(&self, name: String) -> Result<(), InksteadError> {
        Ok(self.inner.set_display_name(&name)?)
    }

    pub fn members(&self) -> Vec<Member> {
        self.inner.members().into_iter().map(Into::into).collect()
    }

    pub fn my_role(&self) -> Option<MemberRole> {
        self.inner.my_role().map(Into::into)
    }

    /// Waits for the network.
    pub fn refresh_members(&self) -> Result<(), InksteadError> {
        Ok(self.inner.refresh_members()?)
    }

    /// Waits for the network.
    pub fn create_invite(
        &self,
        role: MemberRole,
        confirm: bool,
        valid_hours: u32,
        max_uses: u32,
    ) -> Result<Invite, InksteadError> {
        Ok(self
            .inner
            .create_invite(role.into(), confirm, valid_hours, max_uses)?
            .into())
    }

    /// Waits for the network.
    pub fn invites(&self) -> Result<Vec<Invite>, InksteadError> {
        Ok(self.inner.invites()?.into_iter().map(Into::into).collect())
    }

    /// Waits for the network.
    pub fn revoke_invite(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.inner.revoke_invite(&id)?)
    }

    pub fn join_requests(&self) -> Vec<JoinRequest> {
        self.inner
            .join_requests()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Waits for the network.
    pub fn check_join_requests(&self) -> Result<(), InksteadError> {
        Ok(self.inner.check_join_requests()?)
    }

    /// Waits for the network.
    pub fn answer_join_request(&self, id: String, accept: bool) -> Result<(), InksteadError> {
        Ok(self.inner.answer_join_request(&id, accept)?)
    }

    /// Waits for the network.
    pub fn set_member_role(
        &self,
        person_id: String,
        role: MemberRole,
    ) -> Result<(), InksteadError> {
        Ok(self.inner.set_member_role(&person_id, role.into())?)
    }

    /// Waits for the network.
    pub fn remove_member(&self, person_id: String) -> Result<(), InksteadError> {
        Ok(self.inner.remove_member(&person_id)?)
    }

    /// Makes a shared library of a folder or note in the empty folder
    /// `target_dir`; the item goes to this library's trash and a mount of
    /// the shared copy takes its place. Waits for the network.
    pub fn share_item(
        &self,
        path: String,
        target_dir: String,
        person_name: String,
    ) -> Result<Arc<InkLibrary>, InksteadError> {
        let lib = self
            .inner
            .share_item(&path, std::path::Path::new(&target_dir), &person_name)?;
        Ok(InkLibrary::wrap(lib))
    }

    pub fn presence_view(&self, item: Option<String>, page: Option<String>) {
        self.inner.presence_view(item.as_deref(), page.as_deref());
    }

    pub fn presence_cursor(&self, cursor: Option<CursorRange>) {
        self.inner.presence_cursor(cursor.map(|c| cs::CursorRange {
            anchor: c.anchor,
            head: c.head,
        }));
    }

    pub fn presence_pointer(&self, point: Option<PagePoint>, tool: Option<String>) {
        self.inner.presence_pointer(
            point.map(|p| cs::PagePoint { x: p.x, y: p.y }),
            tool.as_deref(),
        );
    }

    pub fn presence_stroke_begin(&self, color: u32, width: f32) {
        self.inner.presence_stroke_begin(color, width);
    }

    pub fn presence_stroke_points(&self, points: Vec<f32>) {
        self.inner.presence_stroke_points(&points);
    }

    pub fn presence_stroke_end(&self) {
        self.inner.presence_stroke_end();
    }

    pub fn presence_leave(&self) {
        self.inner.presence_leave();
    }

    pub fn set_presence_visible(&self, visible: bool) {
        self.inner.set_presence_visible(visible);
    }

    pub fn peers(&self) -> Vec<Peer> {
        self.inner.peers().into_iter().map(Into::into).collect()
    }

    /// The part of the notebook page on screen (page coordinates).
    pub fn presence_viewport(&self, viewport: Option<PageRect>) {
        self.inner.presence_viewport(viewport.map(|r| cs::PageRect {
            x: r.x,
            y: r.y,
            width: r.width,
            height: r.height,
        }));
    }

    /// The first visible place of the Markdown note on screen (UTF-16).
    pub fn presence_scroll(&self, top: Option<u32>) {
        self.inner.presence_scroll(top);
    }

    /// Follows another person who is here now.
    pub fn follow(&self, person_id: String) -> Result<(), InksteadError> {
        Ok(self.inner.follow(&person_id)?)
    }

    pub fn unfollow(&self) {
        self.inner.unfollow();
    }

    pub fn following(&self) -> Option<String> {
        self.inner.following()
    }

    /// What to show while following; `None` when following nobody (or the
    /// person left, which ends following).
    pub fn follow_target(&self) -> Option<FollowTarget> {
        self.inner.follow_target().map(Into::into)
    }

    /// The people following this person.
    pub fn followers(&self) -> Vec<Peer> {
        self.inner.followers().into_iter().map(Into::into).collect()
    }

    /// Who wrote which part of a Markdown note.
    pub fn text_authors(&self, path: String) -> Result<Vec<AuthorSpan>, InksteadError> {
        Ok(self
            .inner
            .text_authors(&path)?
            .into_iter()
            .map(|a| AuthorSpan {
                start: a.start,
                end: a.end,
                person_id: a.person_id,
                name: a.name,
                color: a.color,
            })
            .collect())
    }

    /// Who drew each stroke of a notebook page.
    pub fn stroke_authors(&self, page_id: String) -> Result<Vec<StrokeAuthor>, InksteadError> {
        Ok(self
            .inner
            .stroke_authors(&page_id)?
            .into_iter()
            .map(|a| StrokeAuthor {
                stroke_id: a.stroke_id,
                person_id: a.person_id,
                name: a.name,
                color: a.color,
            })
            .collect())
    }

    /// "Show authors" on this device.
    pub fn show_authors(&self) -> bool {
        self.inner.show_authors()
    }

    pub fn set_show_authors(&self, show: bool) -> Result<(), InksteadError> {
        Ok(self.inner.set_show_authors(show)?)
    }

    pub fn mounts(&self) -> Result<Vec<Mount>, InksteadError> {
        Ok(self.inner.mounts()?.into_iter().map(Into::into).collect())
    }

    pub fn mounts_in(&self, folder: String) -> Result<Vec<Mount>, InksteadError> {
        Ok(self
            .inner
            .mounts_in(&folder)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// Shows `item` of the shared library (`""` for all of it) in `folder`.
    pub fn add_mount(
        &self,
        folder: String,
        shared: Arc<InkLibrary>,
        item: String,
        name: Option<String>,
    ) -> Result<Mount, InksteadError> {
        Ok(self
            .inner
            .add_mount(&folder, &shared.inner, &item, name.as_deref())?
            .into())
    }

    /// Shows a whole shared library, by its id and name, in `folder`.
    pub fn add_library_mount(
        &self,
        folder: String,
        library_id: String,
        name: String,
    ) -> Result<Mount, InksteadError> {
        Ok(self
            .inner
            .add_library_mount(&folder, &library_id, &name)?
            .into())
    }

    pub fn move_mount(
        &self,
        id: String,
        folder: String,
        name: Option<String>,
    ) -> Result<Mount, InksteadError> {
        Ok(self.inner.move_mount(&id, &folder, name.as_deref())?.into())
    }

    pub fn remove_mount(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.inner.remove_mount(&id)?)
    }
}
