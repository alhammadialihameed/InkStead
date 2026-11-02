// SPDX-License-Identifier: GPL-3.0-or-later

//! Real-time collaboration (M8, `docs/collaboration.md`) for ArkTS: the
//! same API as the UniFFI bindings. Calls that wait for the network return
//! Promises; the presence calls return at once.

use inkstead_core as core;
use inkstead_core::sync as cs;
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::{AsyncTask, ToNapiValue, TypeName};
use napi_ohos::{Env, Error, Result, Task};

use crate::{InkLibrary, to_js_error};

/// Runs one network call on a worker thread.
pub struct Work<T>(Option<Box<dyn FnOnce() -> core::Result<T> + Send>>);

fn work<T>(run: impl FnOnce() -> core::Result<T> + Send + 'static) -> AsyncTask<Work<T>>
where
    Work<T>: Task,
{
    AsyncTask::new(Work(Some(Box::new(run))))
}

impl<T: ToNapiValue + TypeName + Send + 'static> Task for Work<T> {
    type Output = T;
    type JsValue = T;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output)
    }
}

#[napi(string_enum = "lowercase")]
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

#[napi(object)]
pub struct Member {
    pub person_id: String,
    pub name: String,
    /// ARGB.
    pub color: u32,
    pub role: MemberRole,
    pub this_person: bool,
    pub online: bool,
}

#[napi(object)]
pub struct Invite {
    pub id: String,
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

#[napi(object)]
pub struct JoinRequest {
    pub id: String,
    pub name: String,
    pub platform: String,
    pub role: MemberRole,
    pub confirm_code: String,
    pub created_ms: i64,
}

#[napi(object)]
pub struct InviteLink {
    /// Empty for an invite over the local network.
    pub server_url: String,
    pub library_name: String,
    /// A library without a server: joining needs the inviting device on
    /// the same network.
    pub over_lan: bool,
}

#[napi(object)]
pub struct CursorRange {
    pub anchor: u32,
    pub head: u32,
}

#[napi(object)]
pub struct PagePoint {
    pub x: f64,
    pub y: f64,
}

/// Page coordinates.
#[napi(object)]
pub struct PageRect {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

impl From<cs::PageRect> for PageRect {
    fn from(r: cs::PageRect) -> Self {
        PageRect {
            x: f64::from(r.x),
            y: f64::from(r.y),
            width: f64::from(r.width),
            height: f64::from(r.height),
        }
    }
}

#[napi(object)]
pub struct LiveStroke {
    pub color: u32,
    pub width: f64,
    /// x, y, pressure, ... in page coordinates.
    pub points: Vec<f64>,
}

#[napi(object)]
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
    pub viewport: Option<PageRect>,
    pub top: Option<u32>,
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
            pointer: p.pointer.map(|q| PagePoint {
                x: f64::from(q.x),
                y: f64::from(q.y),
            }),
            tool: p.tool,
            stroke: p.stroke.map(|s| LiveStroke {
                color: s.color,
                width: f64::from(s.width),
                points: s.points.into_iter().map(f64::from).collect(),
            }),
            viewport: p.viewport.map(Into::into),
            top: p.top,
            following: p.following,
            last_seen_ms: p.last_seen_ms,
        }
    }
}

#[napi(object)]
pub struct FollowTarget {
    pub person_id: String,
    pub name: String,
    pub color: u32,
    pub item: Option<String>,
    pub page: Option<String>,
    pub viewport: Option<PageRect>,
    pub top: Option<u32>,
}

#[napi(object)]
pub struct AuthorSpan {
    pub start: u32,
    pub end: u32,
    pub person_id: String,
    pub name: String,
    pub color: u32,
}

#[napi(object)]
pub struct StrokeAuthor {
    pub stroke_id: String,
    pub person_id: String,
    pub name: String,
    pub color: u32,
}

#[napi(object)]
pub struct Mount {
    pub id: String,
    pub parent: String,
    pub name: String,
    pub library_id: String,
    pub item: String,
    /// `library`, `folder`, `note` or `notebook`.
    pub kind: String,
}

fn kind_name(kind: cs::MountKind) -> &'static str {
    match kind {
        cs::MountKind::Library => "library",
        cs::MountKind::Folder => "folder",
        cs::MountKind::Note => "note",
        cs::MountKind::Notebook => "notebook",
    }
}

impl From<cs::Mount> for Mount {
    fn from(m: cs::Mount) -> Self {
        Mount {
            id: m.id,
            parent: m.parent,
            name: m.name,
            library_id: m.library_id,
            item: m.item,
            kind: kind_name(m.kind).to_owned(),
        }
    }
}

/// The folder of a mount's library on this device, or null.
#[napi]
pub fn resolve_mount(mount: Mount, libraries_dir: String) -> Option<String> {
    let kind = match mount.kind.as_str() {
        "library" => cs::MountKind::Library,
        "note" => cs::MountKind::Note,
        "notebook" => cs::MountKind::Notebook,
        _ => cs::MountKind::Folder,
    };
    cs::resolve_mount(
        &cs::Mount {
            id: mount.id,
            parent: mount.parent,
            name: mount.name,
            library_id: mount.library_id,
            item: mount.item,
            kind,
        },
        &libraries_dir,
    )
}

#[napi(object)]
pub struct LibraryFolder {
    pub path: String,
    pub id: String,
    pub name: String,
}

/// The libraries directly inside `dir` (the app's folder of libraries
/// shared with it), by name.
#[napi]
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

/// What an invite link names, or `null` for anything else.
#[napi]
pub fn parse_invite_link(link: String) -> Option<InviteLink> {
    cs::parse_invite_link(&link).map(|l| InviteLink {
        server_url: l.server_url,
        library_name: l.library_name,
        over_lan: l.over_lan,
    })
}

/// Joining someone else's library: show `confirmCode()`, then call
/// `wait()` until it resolves with the library.
#[napi]
pub struct InviteJoin {
    inner: std::sync::Arc<cs::InviteJoin>,
}

#[napi]
impl InviteJoin {
    #[napi]
    pub fn confirm_code(&self) -> String {
        self.inner.confirm_code()
    }

    #[napi]
    pub fn library_name(&self) -> String {
        self.inner.library_name()
    }

    #[napi]
    pub fn role(&self) -> MemberRole {
        self.inner.role().into()
    }

    /// Resolves with the library once the other person said yes, or with
    /// `null` after `timeoutMs` without an answer.
    #[napi(ts_return_type = "Promise<InkLibrary | null>")]
    pub fn wait(&self, timeout_ms: u32) -> AsyncTask<Work<Option<InkLibrary>>> {
        let inner = std::sync::Arc::clone(&self.inner);
        work(move || Ok(inner.wait(u64::from(timeout_ms))?.map(InkLibrary::wrap)))
    }

    #[napi]
    pub fn cancel(&self) {
        self.inner.cancel();
    }
}

/// Opens an invite link into the empty folder `targetDir` and asks to join.
#[napi(ts_return_type = "Promise<InviteJoin>")]
pub fn start_invite_join(
    link: String,
    target_dir: String,
    app_data_dir: String,
    person_name: String,
    device_name: String,
    platform: String,
) -> AsyncTask<Work<InviteJoin>> {
    work(move || {
        let inner = cs::start_invite_join(
            &link,
            &target_dir,
            &app_data_dir,
            &person_name,
            &device_name,
            &platform,
        )?;
        Ok(InviteJoin {
            inner: std::sync::Arc::new(inner),
        })
    })
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn is_shared(&self) -> bool {
        self.inner.is_shared()
    }

    #[napi]
    pub fn display_name(&self) -> String {
        self.inner.display_name()
    }

    #[napi]
    pub fn set_display_name(&self, name: String) -> Result<()> {
        self.inner.set_display_name(&name).map_err(to_js_error)
    }

    #[napi]
    pub fn members(&self) -> Vec<Member> {
        self.inner
            .members()
            .into_iter()
            .map(|m| Member {
                person_id: m.person_id,
                name: m.name,
                color: m.color,
                role: m.role.into(),
                this_person: m.this_person,
                online: m.online,
            })
            .collect()
    }

    #[napi]
    pub fn my_role(&self) -> Option<MemberRole> {
        self.inner.my_role().map(Into::into)
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn refresh_members(&self) -> AsyncTask<Work<()>> {
        let lib = self.inner.clone();
        work(move || lib.refresh_members())
    }

    #[napi(ts_return_type = "Promise<Invite>")]
    pub fn create_invite(
        &self,
        role: MemberRole,
        confirm: bool,
        valid_hours: u32,
        max_uses: u32,
    ) -> AsyncTask<Work<Invite>> {
        let lib = self.inner.clone();
        let role: cs::MemberRole = role.into();
        work(move || {
            lib.create_invite(role, confirm, valid_hours, max_uses)
                .map(Into::into)
        })
    }

    #[napi(ts_return_type = "Promise<Invite[]>")]
    pub fn invites(&self) -> AsyncTask<Work<Vec<Invite>>> {
        let lib = self.inner.clone();
        work(move || Ok(lib.invites()?.into_iter().map(Into::into).collect()))
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn revoke_invite(&self, id: String) -> AsyncTask<Work<()>> {
        let lib = self.inner.clone();
        work(move || lib.revoke_invite(&id))
    }

    #[napi]
    pub fn join_requests(&self) -> Vec<JoinRequest> {
        self.inner
            .join_requests()
            .into_iter()
            .map(|r| JoinRequest {
                id: r.id,
                name: r.name,
                platform: r.platform,
                role: r.role.into(),
                confirm_code: r.confirm_code,
                created_ms: r.created_ms,
            })
            .collect()
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn check_join_requests(&self) -> AsyncTask<Work<()>> {
        let lib = self.inner.clone();
        work(move || lib.check_join_requests())
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn answer_join_request(&self, id: String, accept: bool) -> AsyncTask<Work<()>> {
        let lib = self.inner.clone();
        work(move || lib.answer_join_request(&id, accept))
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn set_member_role(&self, person_id: String, role: MemberRole) -> AsyncTask<Work<()>> {
        let lib = self.inner.clone();
        let role: cs::MemberRole = role.into();
        work(move || lib.set_member_role(&person_id, role))
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn remove_member(&self, person_id: String) -> AsyncTask<Work<()>> {
        let lib = self.inner.clone();
        work(move || lib.remove_member(&person_id))
    }

    /// Makes a shared library of a folder or note in the empty folder
    /// `targetDir`; the item goes to this library's trash and a mount of
    /// the shared copy takes its place.
    #[napi(ts_return_type = "Promise<InkLibrary>")]
    pub fn share_item(
        &self,
        path: String,
        target_dir: String,
        person_name: String,
    ) -> AsyncTask<Work<InkLibrary>> {
        let lib = self.inner.clone();
        work(move || {
            lib.share_item(&path, std::path::Path::new(&target_dir), &person_name)
                .map(InkLibrary::wrap)
        })
    }

    #[napi]
    pub fn presence_view(&self, item: Option<String>, page: Option<String>) {
        self.inner.presence_view(item.as_deref(), page.as_deref());
    }

    #[napi]
    pub fn presence_cursor(&self, cursor: Option<CursorRange>) {
        self.inner.presence_cursor(cursor.map(|c| cs::CursorRange {
            anchor: c.anchor,
            head: c.head,
        }));
    }

    #[napi]
    pub fn presence_pointer(&self, point: Option<PagePoint>, tool: Option<String>) {
        self.inner.presence_pointer(
            point.map(|p| cs::PagePoint {
                x: p.x as f32,
                y: p.y as f32,
            }),
            tool.as_deref(),
        );
    }

    #[napi]
    pub fn presence_stroke_begin(&self, color: u32, width: f64) {
        self.inner.presence_stroke_begin(color, width as f32);
    }

    #[napi]
    pub fn presence_stroke_points(&self, points: Vec<f64>) {
        let points: Vec<f32> = points.into_iter().map(|p| p as f32).collect();
        self.inner.presence_stroke_points(&points);
    }

    #[napi]
    pub fn presence_stroke_end(&self) {
        self.inner.presence_stroke_end();
    }

    #[napi]
    pub fn presence_leave(&self) {
        self.inner.presence_leave();
    }

    #[napi]
    pub fn set_presence_visible(&self, visible: bool) {
        self.inner.set_presence_visible(visible);
    }

    #[napi]
    pub fn peers(&self) -> Vec<Peer> {
        self.inner.peers().into_iter().map(Into::into).collect()
    }

    #[napi]
    pub fn presence_viewport(&self, viewport: Option<PageRect>) {
        self.inner.presence_viewport(viewport.map(|r| cs::PageRect {
            x: r.x as f32,
            y: r.y as f32,
            width: r.width as f32,
            height: r.height as f32,
        }));
    }

    #[napi]
    pub fn presence_scroll(&self, top: Option<u32>) {
        self.inner.presence_scroll(top);
    }

    #[napi]
    pub fn follow(&self, person_id: String) -> Result<()> {
        self.inner.follow(&person_id).map_err(to_js_error)
    }

    #[napi]
    pub fn unfollow(&self) {
        self.inner.unfollow();
    }

    #[napi]
    pub fn following(&self) -> Option<String> {
        self.inner.following()
    }

    #[napi]
    pub fn follow_target(&self) -> Option<FollowTarget> {
        self.inner.follow_target().map(|t| FollowTarget {
            person_id: t.person_id,
            name: t.name,
            color: t.color,
            item: t.item,
            page: t.page,
            viewport: t.viewport.map(Into::into),
            top: t.top,
        })
    }

    #[napi]
    pub fn followers(&self) -> Vec<Peer> {
        self.inner.followers().into_iter().map(Into::into).collect()
    }

    #[napi]
    pub fn text_authors(&self, path: String) -> Result<Vec<AuthorSpan>> {
        Ok(self
            .inner
            .text_authors(&path)
            .map_err(to_js_error)?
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

    #[napi]
    pub fn stroke_authors(&self, page_id: String) -> Result<Vec<StrokeAuthor>> {
        Ok(self
            .inner
            .stroke_authors(&page_id)
            .map_err(to_js_error)?
            .into_iter()
            .map(|a| StrokeAuthor {
                stroke_id: a.stroke_id,
                person_id: a.person_id,
                name: a.name,
                color: a.color,
            })
            .collect())
    }

    #[napi]
    pub fn show_authors(&self) -> bool {
        self.inner.show_authors()
    }

    #[napi]
    pub fn set_show_authors(&self, show: bool) -> Result<()> {
        self.inner.set_show_authors(show).map_err(to_js_error)
    }

    #[napi]
    pub fn mounts(&self) -> Result<Vec<Mount>> {
        Ok(self
            .inner
            .mounts()
            .map_err(to_js_error)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    pub fn mounts_in(&self, folder: String) -> Result<Vec<Mount>> {
        Ok(self
            .inner
            .mounts_in(&folder)
            .map_err(to_js_error)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    pub fn add_mount(
        &self,
        folder: String,
        shared: &InkLibrary,
        item: String,
        name: Option<String>,
    ) -> Result<Mount> {
        self.inner
            .add_mount(&folder, &shared.inner, &item, name.as_deref())
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn add_library_mount(
        &self,
        folder: String,
        library_id: String,
        name: String,
    ) -> Result<Mount> {
        self.inner
            .add_library_mount(&folder, &library_id, &name)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn move_mount(&self, id: String, folder: String, name: Option<String>) -> Result<Mount> {
        self.inner
            .move_mount(&id, &folder, name.as_deref())
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn remove_mount(&self, id: String) -> Result<()> {
        self.inner.remove_mount(&id).map_err(to_js_error)
    }
}
