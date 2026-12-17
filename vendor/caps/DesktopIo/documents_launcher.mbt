///|
/// Portable Document Lifecycle Manager (dirty tracking, content-hash conflict
/// detection, crash-recovery drafts, proxy-icon / edited-dot callbacks) and
/// Application Launcher (`InstalledApp`, `FrontmostApp`, `LauncherDriver`,
/// `MemoryLauncherDriver`, `LauncherHost`) for `caps/desktop_io` (`native+js`,
/// zero C stubs).

///|
fn u64_to_hex16(v : UInt64) -> String {
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for shift_idx in 0..<16 {
    let shift = (15 - shift_idx) * 4
    let nib = ((v >> shift) & 0xFUL).to_int()
    sb.write_string(hex[nib:nib + 1].to_owned())
  }
  sb.to_string()
}

///|
/// Deterministic 64-bit FNV-1a hex digest of UTF-16 code units, portable across
/// `native` and `js` with zero FFI.
pub fn document_content_hash(content : String) -> String {
  let mut hash : UInt64 = 0xcbf29ce484222325UL
  let prime : UInt64 = 0x100000001b3UL
  for c in content {
    let cp = c.to_int().to_uint64()
    hash = (hash ^ (cp & 0xFFUL)) * prime
    hash = (hash ^ ((cp >> 8) & 0xFFUL)) * prime
    hash = (hash ^ ((cp >> 16) & 0xFFUL)) * prime
  }
  u64_to_hex16(hash)
}

///|
fn sanitize_draft_component(raw : String) -> String {
  let sb = StringBuilder()
  for c in raw {
    if (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' {
      sb.write_char(c)
    } else {
      sb.write_char('_')
    }
  }
  let s = sb.to_string()
  if s == "" {
    "untitled"
  } else {
    s
  }
}

///|
fn compute_draft_path(
  draft_dir : String,
  doc_id : String,
  path : String?,
) -> String {
  let base_dir = if draft_dir == "" { ".app-drafts" } else { draft_dir }
  let sep = if base_dir.has_suffix("/") || base_dir.has_suffix("\\") {
    ""
  } else {
    "/"
  }
  let suffix = match path {
    Some(p) if p != "" => document_content_hash(p)[0:8].to_owned()
    _ => "unsaved"
  }
  "\{base_dir}\{sep}\{sanitize_draft_component(doc_id)}-\{suffix}.draft"
}

// ============================================================================
// Document Lifecycle Manager
// ============================================================================

///|
/// Tracked state of a managed document.
#derive(Eq, Debug)
pub(all) struct DocumentState {
  id : String
  path : String?
  title : String
  dirty : Bool
  last_saved_hash : String
  current_hash : String
  draft_path : String?
  has_recovery_draft : Bool
  last_saved_ms : Int64
  last_modified_ms : Int64
}

///|
/// External on-disk modification conflict detected against `last_saved_hash`.
#derive(Eq, Debug)
pub(all) struct DocumentConflict {
  doc_id : String
  path : String
  expected_hash : String
  external_hash : String
  local_dirty : Bool
}

///|
/// Strategy to resolve a `DocumentConflict`.
#derive(Eq, Debug)
pub(all) enum ConflictResolution {
  KeepLocal
  ReloadExternal
  SaveAs(String)
}

///|
/// Window chrome notification emitted when a document's represented path
/// (proxy icon) or edited indicator (macOS edited dot / title marker) changes.
#derive(Eq, Debug)
pub(all) struct DocumentChromeUpdate {
  doc_id : String
  represented_path : String?
  title : String
  edited : Bool
}

///|
/// Manages open documents, dirty-state transitions, external-modification
/// conflict detection, crash-recovery draft persistence callbacks, and window
/// proxy-icon / edited-dot notifications.
pub struct DocumentManager {
  priv docs : Map[String, DocumentState]
  priv draft_dir : String
  priv mut on_save_draft : ((String, String) -> Result[Unit, String])?
  priv mut on_load_draft : ((String) -> Result[String?, String])?
  priv mut on_clear_draft : ((String) -> Result[Unit, String])?
  priv mut on_chrome_update : ((DocumentChromeUpdate) -> Unit)?
}

///|
pub fn DocumentManager::new(
  draft_dir~ : String = ".app-drafts",
  on_save_draft~ : ((String, String) -> Result[Unit, String])? = None,
  on_load_draft~ : ((String) -> Result[String?, String])? = None,
  on_clear_draft~ : ((String) -> Result[Unit, String])? = None,
  on_chrome_update~ : ((DocumentChromeUpdate) -> Unit)? = None,
) -> DocumentManager {
  {
    docs: Map([]),
    draft_dir,
    on_save_draft,
    on_load_draft,
    on_clear_draft,
    on_chrome_update,
  }
}

///|
pub fn DocumentManager::set_chrome_callback(
  self : DocumentManager,
  cb : ((DocumentChromeUpdate) -> Unit)?,
) -> Unit {
  self.on_chrome_update = cb
}

///|
pub fn DocumentManager::set_draft_callbacks(
  self : DocumentManager,
  on_save~ : ((String, String) -> Result[Unit, String])? = None,
  on_load~ : ((String) -> Result[String?, String])? = None,
  on_clear~ : ((String) -> Result[Unit, String])? = None,
) -> Unit {
  self.on_save_draft = on_save
  self.on_load_draft = on_load
  self.on_clear_draft = on_clear
}

///|
fn DocumentManager::notify_chrome(
  self : DocumentManager,
  state : DocumentState,
) -> Unit {
  match self.on_chrome_update {
    Some(cb) =>
      cb({
        doc_id: state.id,
        represented_path: state.path,
        title: state.title,
        edited: state.dirty,
      })
    None => ()
  }
}

///|
/// Register or re-open a document with initial saved content and emit an
/// initial chrome notification (proxy-icon path + clean state).
pub fn DocumentManager::open_document(
  self : DocumentManager,
  id : String,
  path~ : String? = None,
  title~ : String = "Untitled",
  content~ : String = "",
  draft_path~ : String? = None,
  timestamp_ms~ : Int64 = 0L,
) -> DocumentState {
  let digest = document_content_hash(content)
  let resolved_draft = match draft_path {
    Some(dp) if dp != "" => Some(dp)
    _ => Some(compute_draft_path(self.draft_dir, id, path))
  }
  let state : DocumentState = {
    id,
    path,
    title,
    dirty: false,
    last_saved_hash: digest,
    current_hash: digest,
    draft_path: resolved_draft,
    has_recovery_draft: false,
    last_saved_ms: timestamp_ms,
    last_modified_ms: timestamp_ms,
  }
  self.docs.set(id, state)
  self.notify_chrome(state)
  state
}

///|
pub fn DocumentManager::get_state(
  self : DocumentManager,
  id : String,
) -> DocumentState? {
  self.docs.get(id)
}

///|
pub fn DocumentManager::list_documents(
  self : DocumentManager,
) -> Array[DocumentState] {
  let out : Array[DocumentState] = []
  self.docs.each(fn(_k, v) { out.push(v) })
  out
}

///|
pub fn DocumentManager::has_dirty_documents(self : DocumentManager) -> Bool {
  let mut dirty = false
  self.docs.each(fn(_k, v) { if v.dirty { dirty = true } })
  dirty
}

///|
pub fn DocumentManager::dirty_document_ids(
  self : DocumentManager,
) -> Array[String] {
  let out : Array[String] = []
  self.docs.each(fn(k, v) { if v.dirty { out.push(k) } })
  out
}

///|
/// Record an in-memory edit to `id`. Automatically compares the content digest
/// against `last_saved_hash` (so undoing back to exact saved bytes clears
/// `dirty`) and fires the chrome callback whenever `dirty` changes.
pub fn DocumentManager::mark_modified(
  self : DocumentManager,
  id : String,
  content : String,
  timestamp_ms~ : Int64 = 0L,
) -> Result[DocumentState, String] {
  match self.docs.get(id) {
    None => Err("unknown document: \{id}")
    Some(cur) => {
      let next_hash = document_content_hash(content)
      let next_dirty = next_hash != cur.last_saved_hash
      let next : DocumentState = {
        ..cur,
        dirty: next_dirty,
        current_hash: next_hash,
        last_modified_ms: timestamp_ms,
      }
      self.docs.set(id, next)
      if next_dirty != cur.dirty {
        self.notify_chrome(next)
      }
      Ok(next)
    }
  }
}

///|
/// Mark a document saved with `content` (and optional new `path` / `title`),
/// clearing `dirty`, removing any active crash-recovery draft, and emitting a
/// chrome update for the proxy icon and edited dot.
pub fn DocumentManager::mark_saved(
  self : DocumentManager,
  id : String,
  content : String,
  path~ : String? = None,
  title~ : String? = None,
  timestamp_ms~ : Int64 = 0L,
) -> Result[DocumentState, String] {
  match self.docs.get(id) {
    None => Err("unknown document: \{id}")
    Some(cur) => {
      let digest = document_content_hash(content)
      let next_path = match path {
        Some(p) if p != "" => Some(p)
        _ => cur.path
      }
      let next_title = match title {
        Some(t) if t != "" => t
        _ => cur.title
      }
      let old_draft = cur.draft_path
      if cur.has_recovery_draft {
        match (self.on_clear_draft, old_draft) {
          (Some(clear_fn), Some(dp)) => ignore(clear_fn(dp))
          _ => ()
        }
      }
      let next_draft = if next_path != cur.path {
        Some(compute_draft_path(self.draft_dir, id, next_path))
      } else {
        cur.draft_path
      }
      let next : DocumentState = {
        ..cur,
        path: next_path,
        title: next_title,
        dirty: false,
        last_saved_hash: digest,
        current_hash: digest,
        draft_path: next_draft,
        has_recovery_draft: false,
        last_saved_ms: timestamp_ms,
        last_modified_ms: timestamp_ms,
      }
      self.docs.set(id, next)
      if cur.dirty || next_path != cur.path || next_title != cur.title {
        self.notify_chrome(next)
      }
      Ok(next)
    }
  }
}

///|
/// Detect whether an external hash on disk diverged from `last_saved_hash`.
pub fn DocumentManager::detect_external_hash_conflict(
  self : DocumentManager,
  id : String,
  external_hash : String,
) -> Result[DocumentConflict?, String] {
  match self.docs.get(id) {
    None => Err("unknown document: \{id}")
    Some(cur) =>
      if external_hash == cur.last_saved_hash {
        Ok(None)
      } else {
        Ok(
          Some({
            doc_id: cur.id,
            path: cur.path.unwrap_or(""),
            expected_hash: cur.last_saved_hash,
            external_hash,
            local_dirty: cur.dirty,
          }),
        )
      }
  }
}

///|
/// Detect whether external file content on disk diverged from `last_saved_hash`.
pub fn DocumentManager::detect_external_conflict(
  self : DocumentManager,
  id : String,
  external_content : String,
) -> Result[DocumentConflict?, String] {
  self.detect_external_hash_conflict(
    id,
    document_content_hash(external_content),
  )
}

///|
/// Apply a user decision to resolve an external modification conflict.
pub fn DocumentManager::resolve_conflict(
  self : DocumentManager,
  id : String,
  resolution : ConflictResolution,
  external_content~ : String = "",
  timestamp_ms~ : Int64 = 0L,
) -> Result[DocumentState, String] {
  match self.docs.get(id) {
    None => Err("unknown document: \{id}")
    Some(cur) =>
      match resolution {
        ReloadExternal => {
          let ext_hash = document_content_hash(external_content)
          if cur.has_recovery_draft {
            match (self.on_clear_draft, cur.draft_path) {
              (Some(clear_fn), Some(dp)) => ignore(clear_fn(dp))
              _ => ()
            }
          }
          let next : DocumentState = {
            ..cur,
            dirty: false,
            last_saved_hash: ext_hash,
            current_hash: ext_hash,
            has_recovery_draft: false,
            last_saved_ms: timestamp_ms,
            last_modified_ms: timestamp_ms,
          }
          self.docs.set(id, next)
          if cur.dirty {
            self.notify_chrome(next)
          }
          Ok(next)
        }
        KeepLocal => {
          let next : DocumentState = {
            ..cur,
            dirty: true,
            last_modified_ms: timestamp_ms,
          }
          self.docs.set(id, next)
          if !cur.dirty {
            self.notify_chrome(next)
          }
          Ok(next)
        }
        SaveAs(new_path) => {
          if new_path == "" {
            return Err("save-as path must not be empty")
          }
          let next : DocumentState = {
            ..cur,
            path: Some(new_path),
            draft_path: Some(
              compute_draft_path(self.draft_dir, id, Some(new_path)),
            ),
            dirty: true,
            last_modified_ms: timestamp_ms,
          }
          self.docs.set(id, next)
          self.notify_chrome(next)
          Ok(next)
        }
      }
  }
}

///|
/// Persist a crash-recovery draft for `id` via the configured `on_save_draft`
/// callback and return the draft path.
pub fn DocumentManager::save_recovery_draft(
  self : DocumentManager,
  id : String,
  content : String,
) -> Result[String, String] {
  match self.docs.get(id) {
    None => Err("unknown document: \{id}")
    Some(cur) => {
      let dp = match cur.draft_path {
        Some(p) if p != "" => p
        _ => compute_draft_path(self.draft_dir, id, cur.path)
      }
      match self.on_save_draft {
        None => Err("no draft save callback configured")
        Some(save_fn) =>
          match save_fn(dp, content) {
            Err(e) => Err(e)
            Ok(_) => {
              let next : DocumentState = {
                ..cur,
                draft_path: Some(dp),
                has_recovery_draft: true,
              }
              self.docs.set(id, next)
              Ok(dp)
            }
          }
      }
    }
  }
}

///|
/// Attempt to recover a persisted crash-recovery draft for `id`. When a draft
/// exists, updates the document's current hash / dirty state and notifies chrome.
pub fn DocumentManager::recover_draft(
  self : DocumentManager,
  id : String,
  timestamp_ms~ : Int64 = 0L,
) -> Result[String?, String] {
  match self.docs.get(id) {
    None => Err("unknown document: \{id}")
    Some(cur) => {
      let dp = match cur.draft_path {
        Some(p) if p != "" => p
        _ => return Ok(None)
      }
      match self.on_load_draft {
        None => Err("no draft load callback configured")
        Some(load_fn) =>
          match load_fn(dp) {
            Err(e) => Err(e)
            Ok(None) => Ok(None)
            Ok(Some(draft_content)) => {
              let draft_hash = document_content_hash(draft_content)
              let next_dirty = draft_hash != cur.last_saved_hash
              let next : DocumentState = {
                ..cur,
                dirty: next_dirty,
                current_hash: draft_hash,
                has_recovery_draft: true,
                last_modified_ms: timestamp_ms,
              }
              self.docs.set(id, next)
              if next_dirty != cur.dirty {
                self.notify_chrome(next)
              }
              Ok(Some(draft_content))
            }
          }
      }
    }
  }
}

///|
/// Discard any persisted crash-recovery draft for `id`.
pub fn DocumentManager::discard_recovery_draft(
  self : DocumentManager,
  id : String,
) -> Result[Unit, String] {
  match self.docs.get(id) {
    None => Err("unknown document: \{id}")
    Some(cur) => {
      match (self.on_clear_draft, cur.draft_path) {
        (Some(clear_fn), Some(dp)) =>
          match clear_fn(dp) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        _ => ()
      }
      self.docs.set(id, { ..cur, has_recovery_draft: false, })
      Ok(())
    }
  }
}

///|
pub fn DocumentManager::close_document(
  self : DocumentManager,
  id : String,
) -> Bool {
  let had = self.docs.contains(id)
  ignore(self.docs.remove(id))
  had
}

// ============================================================================
// Application Launcher (`InstalledApp`, `FrontmostApp`, `LauncherDriver`, `LauncherHost`)
// ============================================================================

///|
/// Metadata for an installed desktop application discoverable by a launcher.
#derive(Eq, Debug)
pub(all) struct InstalledApp {
  id : String
  name : String
  path : String
  version : String
  icon_path : String?
}

///|
pub fn InstalledApp::new(
  id : String,
  name : String,
  path : String,
  version~ : String = "",
  icon_path~ : String? = None,
) -> InstalledApp {
  { id, name, path, version, icon_path, }
}

///|
pub fn InstalledApp::to_json(self : InstalledApp) -> Json {
  let obj : Map[String, Json] = Map([
    ("id", Json::string(self.id)),
    ("name", Json::string(self.name)),
    ("path", Json::string(self.path)),
    ("version", Json::string(self.version)),
  ])
  match self.icon_path {
    Some(p) => obj.set("iconPath", Json::string(p))
    None => obj.set("iconPath", Json::null())
  }
  Json::object(obj)
}

///|
/// Active / foreground desktop application descriptor.
#derive(Eq, Debug)
pub(all) struct FrontmostApp {
  id : String
  name : String
  pid : Int32
  window_title : String
}

///|
pub fn FrontmostApp::new(
  id : String,
  name : String,
  pid : Int32,
  window_title~ : String = "",
) -> FrontmostApp {
  { id, name, pid, window_title, }
}

///|
pub fn FrontmostApp::to_json(self : FrontmostApp) -> Json {
  Json::object(
    Map([
      ("id", Json::string(self.id)),
      ("name", Json::string(self.name)),
      ("pid", Json::number(self.pid.to_double())),
      ("windowTitle", Json::string(self.window_title)),
    ]),
  )
}

///|
/// Platform backend trait for discovering/launching installed applications and
/// querying the current foreground application.
pub(open) trait LauncherDriver {
  fn is_supported(Self) -> Bool
  fn list_installed_apps(Self) -> Array[InstalledApp]
  fn launch_app(Self, String) -> Result[Unit, String]
  fn frontmost_app(Self) -> FrontmostApp?
}

///|
/// Headless / unsupported no-op `LauncherDriver`.
pub struct NoopLauncherDriver(Unit)

///|
pub fn NoopLauncherDriver::new() -> NoopLauncherDriver {
  NoopLauncherDriver(())
}

///|
pub extend NoopLauncherDriver with LauncherDriver::{
  is_supported,
  list_installed_apps,
  launch_app,
  frontmost_app,
}

///|
pub impl LauncherDriver for NoopLauncherDriver with fn is_supported(_self) {
  false
}

///|
pub impl LauncherDriver for NoopLauncherDriver with fn list_installed_apps(
  _self,
) {
  []
}

///|
pub impl LauncherDriver for NoopLauncherDriver with fn launch_app(
  _self,
  _target,
) {
  Err("app launcher unsupported on this platform")
}

///|
pub impl LauncherDriver for NoopLauncherDriver with fn frontmost_app(_self) {
  None
}

///|
/// Deterministic in-memory `LauncherDriver` for unit tests and headless hosts.
pub struct MemoryLauncherDriver {
  priv supported : Bool
  priv apps : Array[InstalledApp]
  priv mut frontmost : FrontmostApp?
  priv launched : Array[String]
}

///|
pub fn MemoryLauncherDriver::new(
  apps~ : Array[InstalledApp] = [],
  frontmost~ : FrontmostApp? = None,
  supported~ : Bool = true,
) -> MemoryLauncherDriver {
  { supported, apps: apps.copy(), frontmost, launched: [], }
}

///|
pub fn MemoryLauncherDriver::register_app(
  self : MemoryLauncherDriver,
  app : InstalledApp,
) -> Unit {
  self.apps.push(app)
}

///|
pub fn MemoryLauncherDriver::set_frontmost(
  self : MemoryLauncherDriver,
  app : FrontmostApp?,
) -> Unit {
  self.frontmost = app
}

///|
pub fn MemoryLauncherDriver::launched_targets(
  self : MemoryLauncherDriver,
) -> Array[String] {
  self.launched.copy()
}

///|
pub extend MemoryLauncherDriver with LauncherDriver::{
  is_supported,
  list_installed_apps,
  launch_app,
  frontmost_app,
}

///|
pub impl LauncherDriver for MemoryLauncherDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl LauncherDriver for MemoryLauncherDriver with fn list_installed_apps(
  self,
) {
  self.apps.copy()
}

///|
pub impl LauncherDriver for MemoryLauncherDriver with fn launch_app(
  self,
  target,
) {
  if !self.supported {
    return Err("app launcher unsupported on this platform")
  }
  for app in self.apps {
    if app.id == target || app.path == target || app.name == target {
      self.launched.push(target)
      return Ok(())
    }
  }
  Err("application not found: \{target}")
}

///|
pub impl LauncherDriver for MemoryLauncherDriver with fn frontmost_app(self) {
  self.frontmost
}

///|
/// Validating host wrapper over `&LauncherDriver` (matching `ShellOpsHost` /
/// `EyedropperHost` style).
pub struct LauncherHost(&LauncherDriver)

///|
pub fn[D : LauncherDriver] LauncherHost::new(driver : D) -> LauncherHost {
  LauncherHost(driver)
}

///|
pub fn LauncherHost::new_dyn(driver : &LauncherDriver) -> LauncherHost {
  LauncherHost(driver)
}

///|
pub fn LauncherHost::is_supported(self : LauncherHost) -> Bool {
  self.0.is_supported()
}

///|
pub fn LauncherHost::list_installed_apps(
  self : LauncherHost,
) -> Array[InstalledApp] {
  self.0.list_installed_apps()
}

///|
/// Case-insensitive substring search over installed apps (`name`, `id`, `path`).
pub fn LauncherHost::find_apps(
  self : LauncherHost,
  query : String,
) -> Array[InstalledApp] {
  let needle = query.trim().to_owned().to_lower()
  let all = self.0.list_installed_apps()
  if needle == "" {
    return all
  }
  let out : Array[InstalledApp] = []
  for app in all {
    if app.name.to_lower().contains(needle) ||
      app.id.to_lower().contains(needle) ||
      app.path.to_lower().contains(needle) {
      out.push(app)
    }
  }
  out
}

///|
pub fn LauncherHost::launch_app(
  self : LauncherHost,
  target : String,
) -> Result[Unit, String] {
  if target == "" || target.contains("\u0000") {
    return Err("invalid application target")
  }
  self.0.launch_app(target)
}

///|
pub fn LauncherHost::frontmost_app(self : LauncherHost) -> FrontmostApp? {
  self.0.frontmost_app()
}
