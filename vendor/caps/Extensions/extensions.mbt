///|
/// Portable OS Extensions capability covering Home/Lock-Screen Widgets
/// (`WidgetKit` / Android `AppWidgetManager`), Live Activities (`ActivityKit` /
/// Live Updates), App Shortcuts (`UIApplicationShortcutItem` / `ShortcutManager`),
/// and Store Asset Packs (Apple Background Assets / Google Play Asset Delivery).
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Layout family for home screen and lock screen widgets.
#derive(Eq, Debug)
pub(all) enum WidgetFamily {
  Small
  Medium
  Large
  ExtraLarge
  AccessoryCircular
  AccessoryRectangular
  AccessoryInline
}

///|
/// Returns a stable wire key for a `WidgetFamily`.
pub fn WidgetFamily::key(self : WidgetFamily) -> String {
  match self {
    Small => "small"
    Medium => "medium"
    Large => "large"
    ExtraLarge => "extra_large"
    AccessoryCircular => "accessory_circular"
    AccessoryRectangular => "accessory_rectangular"
    AccessoryInline => "accessory_inline"
  }
}

///|
/// Scheduled timeline snapshot rendered by a platform widget extension.
#derive(Eq, Debug)
pub(all) struct WidgetTimelineEntry {
  timestamp_ms : Int64
  payload_json : String
}

///|
/// Dismissal timing policy when ending an active Live Activity.
#derive(Eq, Debug)
pub(all) enum LiveActivityDismissalPolicy {
  Immediate
  Default
  After(Int64)
}

///|
/// Snapshot of an active or newly started Live Activity.
#derive(Eq, Debug)
pub(all) struct LiveActivityState {
  activity_id : String
  push_token : String?
  payload_json : String
  stale_date_ms : Int64?
}

///|
/// Static or dynamic home-screen quick-action / App Shortcut descriptor.
#derive(Eq, Debug)
pub(all) struct AppShortcutItem {
  id : String
  title : String
  subtitle : String?
  icon_name : String?
  user_info_json : String
}

///|
/// Installation and download progress state for an on-demand store asset pack.
#derive(Eq, Debug)
pub(all) enum AssetPackState {
  NotInstalled
  Pending
  Downloading(Double)
  Installed(String)
  Failed(String)
}

///|
fn is_safe_asset_rel_path(path : String) -> Bool {
  let trimmed = path.trim().to_owned()
  if trimmed == "" || trimmed.contains("\u0000") {
    return false
  }
  if trimmed.has_prefix("/") || trimmed.has_prefix("\\") {
    return false
  }
  for part in trimmed.split("/") {
    if part == ".." {
      return false
    }
  }
  for part in trimmed.split("\\") {
    if part == ".." {
      return false
    }
  }
  true
}

///|
/// Platform driver contract for Widgets, Live Activities, App Shortcuts, and
/// Store Asset Packs. Every method provides a sensible default fallback so
/// OS drivers can selectively override only supported features.
pub(open) trait ExtensionsDriver {
  fn update_widget_timeline(
    Self,
    String,
    WidgetFamily,
    Array[WidgetTimelineEntry],
  ) -> Result[Unit, String] = _
  fn reload_widgets(Self, String?) -> Result[Unit, String] = _
  fn start_live_activity(Self, String, String, String) -> Result[
    LiveActivityState,
    String,
  ] = _
  fn update_live_activity(Self, String, String, String?, String?) -> Result[
    Unit,
    String,
  ] = _
  fn end_live_activity(Self, String, String?, LiveActivityDismissalPolicy) -> Result[
    Unit,
    String,
  ] = _
  fn on_live_activity_token(Self, (String, String) -> Unit) -> Unit = _
  fn set_shortcuts(Self, Array[AppShortcutItem]) -> Result[Unit, String] = _
  fn on_shortcut(Self, (AppShortcutItem) -> Unit) -> Unit = _
  fn asset_pack_state(Self, String) -> AssetPackState = _
  fn request_asset_pack(Self, String) -> Result[AssetPackState, String] = _
  fn read_asset_pack_file(Self, String, String) -> Result[Bytes, String] = _
  fn is_watch_extensions_supported(Self) -> Bool = _
  fn is_watch_complications_supported(Self) -> Bool = _
  fn is_wear_tiles_supported(Self) -> Bool = _
  fn set_watch_complications(Self, Array[WatchComplicationEntry]) -> Result[
    Unit,
    String,
  ] = _
  fn clear_watch_complications(Self) -> Result[Unit, String] = _
  fn set_wear_tile(Self, WearTileSpec) -> Result[Unit, String] = _
}

///|
impl ExtensionsDriver with fn update_widget_timeline(
  _self,
  _kind,
  _family,
  _entries,
) {
  Err("widgets unsupported")
}

///|
impl ExtensionsDriver with fn reload_widgets(_self, _kind) {
  Err("widgets unsupported")
}

///|
impl ExtensionsDriver with fn start_live_activity(
  _self,
  _kind,
  _attributes_json,
  _content_json,
) {
  Err("live activities unsupported")
}

///|
impl ExtensionsDriver with fn update_live_activity(
  _self,
  _activity_id,
  _content_json,
  _alert_title,
  _alert_body,
) {
  Err("live activities unsupported")
}

///|
impl ExtensionsDriver with fn end_live_activity(
  _self,
  _activity_id,
  _final_content_json,
  _dismissal_policy,
) {
  Err("live activities unsupported")
}

///|
impl ExtensionsDriver with fn on_live_activity_token(_self, _cb) {
  ()
}

///|
impl ExtensionsDriver with fn set_shortcuts(_self, _items) {
  Err("app shortcuts unsupported")
}

///|
impl ExtensionsDriver with fn on_shortcut(_self, _cb) {
  ()
}

///|
impl ExtensionsDriver with fn asset_pack_state(_self, _pack_id) {
  AssetPackState::NotInstalled
}

///|
impl ExtensionsDriver with fn request_asset_pack(_self, _pack_id) {
  Err("asset packs unsupported")
}

///|
impl ExtensionsDriver with fn read_asset_pack_file(_self, _pack_id, _rel_path) {
  Err("asset packs unsupported")
}

///|
priv struct MemoryAssetPack {
  install_path : String
  files : Map[String, Bytes]
}

///|
/// Deterministic in-memory `ExtensionsDriver` for tests and headless environments.
pub struct MemoryExtensionsDriver {
  priv mut available : Bool
  priv widget_timelines : Map[String, Array[WidgetTimelineEntry]]
  priv widget_reloads : Array[String?]
  priv mut next_activity_seq : Int32
  priv live_activities : Map[String, LiveActivityState]
  priv ended_activities : Map[String, LiveActivityDismissalPolicy]
  priv token_listeners : Array[(String, String) -> Unit]
  priv mut shortcuts : Array[AppShortcutItem]
  priv shortcut_listeners : Array[(AppShortcutItem) -> Unit]
  priv asset_packs : Map[String, MemoryAssetPack]
  priv asset_pack_states : Map[String, AssetPackState]
  priv watch_ext : MemoryWatchExtensionsState
}

///|
/// Constructs a `MemoryExtensionsDriver`.
pub fn MemoryExtensionsDriver::new(
  available~ : Bool = true,
) -> MemoryExtensionsDriver {
  {
    available,
    widget_timelines: Map([]),
    widget_reloads: [],
    next_activity_seq: 0,
    live_activities: Map([]),
    ended_activities: Map([]),
    token_listeners: [],
    shortcuts: [],
    shortcut_listeners: [],
    asset_packs: Map([]),
    asset_pack_states: Map([]),
    watch_ext: MemoryWatchExtensionsState::new(),
  }
}

///|
/// Toggles whether extension services are available in tests.
pub fn MemoryExtensionsDriver::set_available(
  self : MemoryExtensionsDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
fn timeline_key(kind : String, family : WidgetFamily) -> String {
  "\{kind}::\{family.key()}"
}

///|
/// Inspects the stored widget timeline entries for `(kind, family)`.
pub fn MemoryExtensionsDriver::widget_timeline(
  self : MemoryExtensionsDriver,
  kind : String,
  family : WidgetFamily,
) -> Array[WidgetTimelineEntry] {
  match self.widget_timelines.get(timeline_key(kind, family)) {
    Some(entries) => entries.copy()
    None => []
  }
}

///|
/// Returns the number of widget reload calls recorded so far.
pub fn MemoryExtensionsDriver::widget_reload_count(
  self : MemoryExtensionsDriver,
) -> Int32 {
  self.widget_reloads.length()
}

///|
/// Returns the current state of an active Live Activity, if still running.
pub fn MemoryExtensionsDriver::active_live_activity(
  self : MemoryExtensionsDriver,
  activity_id : String,
) -> LiveActivityState? {
  self.live_activities.get(activity_id)
}

///|
/// Returns the dismissal policy recorded for an ended Live Activity, if ended.
pub fn MemoryExtensionsDriver::ended_live_activity_policy(
  self : MemoryExtensionsDriver,
  activity_id : String,
) -> LiveActivityDismissalPolicy? {
  self.ended_activities.get(activity_id)
}

///|
/// Simulates OS delivery of an APNs/FCM Live Activity push token, updating the
/// stored activity state and notifying all `on_live_activity_token` listeners.
pub fn MemoryExtensionsDriver::simulate_live_activity_token(
  self : MemoryExtensionsDriver,
  activity_id : String,
  push_token : String,
) -> Bool {
  match self.live_activities.get(activity_id) {
    None => false
    Some(state) => {
      self.live_activities.set(activity_id, {
        ..state,
        push_token: Some(push_token),
      })
      for cb in self.token_listeners {
        cb(activity_id, push_token)
      }
      true
    }
  }
}

///|
/// Inspects the currently registered dynamic App Shortcuts.
pub fn MemoryExtensionsDriver::shortcuts(
  self : MemoryExtensionsDriver,
) -> Array[AppShortcutItem] {
  self.shortcuts.copy()
}

///|
/// Simulates user selection of a registered App Shortcut by `id`, dispatching
/// to all `on_shortcut` listeners. Returns `false` if no shortcut matches `id`.
pub fn MemoryExtensionsDriver::simulate_shortcut(
  self : MemoryExtensionsDriver,
  id : String,
) -> Bool {
  for item in self.shortcuts {
    if item.id == id {
      for cb in self.shortcut_listeners {
        cb(item)
      }
      return true
    }
  }
  false
}

///|
/// Registers a mock store asset pack with its install path and relative files.
pub fn MemoryExtensionsDriver::register_asset_pack(
  self : MemoryExtensionsDriver,
  pack_id : String,
  install_path : String,
  files : Map[String, Bytes],
  initially_installed~ : Bool = false,
) -> Unit {
  self.asset_packs.set(pack_id, { install_path, files, })
  self.asset_pack_states.set(
    pack_id,
    if initially_installed {
      AssetPackState::Installed(install_path)
    } else {
      AssetPackState::NotInstalled
    },
  )
}

///|
/// Overrides the simulated `AssetPackState` for `pack_id` (e.g. `Pending`, `Downloading(0.5)`, `Failed`).
pub fn MemoryExtensionsDriver::set_asset_pack_state(
  self : MemoryExtensionsDriver,
  pack_id : String,
  state : AssetPackState,
) -> Unit {
  self.asset_pack_states.set(pack_id, state)
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn update_widget_timeline(
  self,
  kind,
  family,
  entries,
) {
  if !self.available {
    return Err("extensions unavailable")
  }
  self.widget_timelines.set(timeline_key(kind, family), entries.copy())
  Ok(())
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn reload_widgets(
  self,
  kind,
) {
  if !self.available {
    return Err("extensions unavailable")
  }
  self.widget_reloads.push(kind)
  Ok(())
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn start_live_activity(
  self,
  kind,
  _attributes_json,
  content_json,
) {
  if !self.available {
    return Err("extensions unavailable")
  }
  self.next_activity_seq += 1
  let activity_id = "la_\{kind}_\{self.next_activity_seq}"
  let state : LiveActivityState = {
    activity_id,
    push_token: None,
    payload_json: content_json,
    stale_date_ms: None,
  }
  self.live_activities.set(activity_id, state)
  Ok(state)
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn update_live_activity(
  self,
  activity_id,
  content_json,
  _alert_title,
  _alert_body,
) {
  if !self.available {
    return Err("extensions unavailable")
  }
  match self.live_activities.get(activity_id) {
    None => Err("unknown live activity: \{activity_id}")
    Some(prev) => {
      self.live_activities.set(activity_id, {
        ..prev,
        payload_json: content_json,
      })
      Ok(())
    }
  }
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn end_live_activity(
  self,
  activity_id,
  final_content_json,
  dismissal_policy,
) {
  if !self.available {
    return Err("extensions unavailable")
  }
  match self.live_activities.get(activity_id) {
    None => Err("unknown live activity: \{activity_id}")
    Some(_) => {
      let _ = final_content_json
      self.live_activities.remove(activity_id)
      self.ended_activities.set(activity_id, dismissal_policy)
      Ok(())
    }
  }
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn on_live_activity_token(
  self,
  cb,
) {
  self.token_listeners.push(cb)
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn set_shortcuts(
  self,
  items,
) {
  if !self.available {
    return Err("extensions unavailable")
  }
  self.shortcuts = items.copy()
  Ok(())
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn on_shortcut(
  self,
  cb,
) {
  self.shortcut_listeners.push(cb)
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn asset_pack_state(
  self,
  pack_id,
) {
  match self.asset_pack_states.get(pack_id) {
    Some(state) => state
    None => AssetPackState::NotInstalled
  }
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn request_asset_pack(
  self,
  pack_id,
) {
  if !self.available {
    return Err("extensions unavailable")
  }
  match self.asset_packs.get(pack_id) {
    None => Err("unknown asset pack: \{pack_id}")
    Some(pack) =>
      match self.asset_pack_states.get(pack_id) {
        Some(AssetPackState::Installed(path)) =>
          Ok(AssetPackState::Installed(path))
        Some(AssetPackState::Downloading(p)) =>
          Ok(AssetPackState::Downloading(p))
        Some(AssetPackState::Failed(msg)) => Err(msg)
        _ => {
          let installed = AssetPackState::Installed(pack.install_path)
          self.asset_pack_states.set(pack_id, installed)
          Ok(installed)
        }
      }
  }
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn read_asset_pack_file(
  self,
  pack_id,
  rel_path,
) {
  if !is_safe_asset_rel_path(rel_path) {
    return Err("unsafe asset pack path: \{rel_path}")
  }
  match self.asset_pack_states.get(pack_id) {
    Some(AssetPackState::Installed(_)) =>
      match self.asset_packs.get(pack_id) {
        Some(pack) =>
          match pack.files.get(rel_path) {
            Some(bytes) => Ok(bytes)
            None => Err("asset file not found: \{pack_id}/\{rel_path}")
          }
        None => Err("unknown asset pack: \{pack_id}")
      }
    _ => Err("asset pack not installed: \{pack_id}")
  }
}

///|
/// High-level portable host facade over any `ExtensionsDriver`.
pub struct ExtensionsHost(&ExtensionsDriver)

///|
/// Wraps a concrete `ExtensionsDriver` in an `ExtensionsHost`.
pub fn[D : ExtensionsDriver] ExtensionsHost::new(driver : D) -> ExtensionsHost {
  ExtensionsHost(driver)
}

///|
/// Wraps a trait object `&ExtensionsDriver` in an `ExtensionsHost`.
pub fn ExtensionsHost::new_dyn(driver : &ExtensionsDriver) -> ExtensionsHost {
  ExtensionsHost(driver)
}

///|
/// Publishes timeline entries for the widget `kind` and `family`.
pub fn ExtensionsHost::update_widget_timeline(
  self : ExtensionsHost,
  kind : String,
  family : WidgetFamily,
  entries : Array[WidgetTimelineEntry],
) -> Result[Unit, String] {
  if kind.trim().to_owned() == "" {
    return Err("widget kind must not be empty")
  }
  self.0.update_widget_timeline(kind, family, entries)
}

///|
/// Requests the OS to reload widgets (for a specific `kind` or all if `None`).
pub fn ExtensionsHost::reload_widgets(
  self : ExtensionsHost,
  kind : String?,
) -> Result[Unit, String] {
  match kind {
    Some(k) if k.trim().to_owned() == "" =>
      return Err("widget kind must not be empty")
    _ => ()
  }
  self.0.reload_widgets(kind)
}

///|
/// Starts a new Live Activity of `kind` with static `attributes_json` and initial `content_json`.
pub fn ExtensionsHost::start_live_activity(
  self : ExtensionsHost,
  kind : String,
  attributes_json : String,
  content_json : String,
) -> Result[LiveActivityState, String] {
  if kind.trim().to_owned() == "" {
    return Err("live activity kind must not be empty")
  }
  self.0.start_live_activity(kind, attributes_json, content_json)
}

///|
/// Updates an active Live Activity's content payload and optional alert banner.
pub fn ExtensionsHost::update_live_activity(
  self : ExtensionsHost,
  activity_id : String,
  content_json : String,
  alert_title : String?,
  alert_body : String?,
) -> Result[Unit, String] {
  if activity_id.trim().to_owned() == "" {
    return Err("activity_id must not be empty")
  }
  self.0.update_live_activity(
    activity_id, content_json, alert_title, alert_body,
  )
}

///|
/// Ends an active Live Activity with optional final content and dismissal policy.
pub fn ExtensionsHost::end_live_activity(
  self : ExtensionsHost,
  activity_id : String,
  final_content_json : String?,
  dismissal_policy : LiveActivityDismissalPolicy,
) -> Result[Unit, String] {
  if activity_id.trim().to_owned() == "" {
    return Err("activity_id must not be empty")
  }
  self.0.end_live_activity(activity_id, final_content_json, dismissal_policy)
}

///|
/// Subscribes to Live Activity push token updates `(activity_id, push_token)`.
pub fn ExtensionsHost::on_live_activity_token(
  self : ExtensionsHost,
  cb : (String, String) -> Unit,
) -> Unit {
  self.0.on_live_activity_token(cb)
}

///|
/// Replaces the dynamic App Shortcuts list exposed by the OS launcher.
pub fn ExtensionsHost::set_shortcuts(
  self : ExtensionsHost,
  items : Array[AppShortcutItem],
) -> Result[Unit, String] {
  for item in items {
    if item.id.trim().to_owned() == "" || item.title.trim().to_owned() == "" {
      return Err("shortcut id and title must not be empty")
    }
  }
  self.0.set_shortcuts(items)
}

///|
/// Subscribes to incoming App Shortcut activations.
pub fn ExtensionsHost::on_shortcut(
  self : ExtensionsHost,
  cb : (AppShortcutItem) -> Unit,
) -> Unit {
  self.0.on_shortcut(cb)
}

///|
/// Queries the current state of an on-demand store asset pack.
pub fn ExtensionsHost::asset_pack_state(
  self : ExtensionsHost,
  pack_id : String,
) -> AssetPackState {
  if pack_id.trim().to_owned() == "" {
    return AssetPackState::NotInstalled
  }
  self.0.asset_pack_state(pack_id)
}

///|
/// Requests download/installation of a store asset pack.
pub fn ExtensionsHost::request_asset_pack(
  self : ExtensionsHost,
  pack_id : String,
) -> Result[AssetPackState, String] {
  if pack_id.trim().to_owned() == "" {
    return Err("pack_id must not be empty")
  }
  self.0.request_asset_pack(pack_id)
}

///|
/// Reads a relative file path from an installed store asset pack.
pub fn ExtensionsHost::read_asset_pack_file(
  self : ExtensionsHost,
  pack_id : String,
  rel_path : String,
) -> Result[Bytes, String] {
  if pack_id.trim().to_owned() == "" {
    return Err("pack_id must not be empty")
  }
  if !is_safe_asset_rel_path(rel_path) {
    return Err("unsafe asset pack path: \{rel_path}")
  }
  self.0.read_asset_pack_file(pack_id, rel_path)
}

///|
fn ext_err_json(msg : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("error", Json::string(msg))
  Json::object(m).stringify()
}

///|
fn parse_widget_family(s : String) -> WidgetFamily? {
  match s {
    "small" => Some(Small)
    "medium" => Some(Medium)
    "large" => Some(Large)
    "extra_large" => Some(ExtraLarge)
    "accessory_circular" => Some(AccessoryCircular)
    "accessory_rectangular" => Some(AccessoryRectangular)
    "accessory_inline" => Some(AccessoryInline)
    _ => None
  }
}

///|
fn asset_pack_state_json(state : AssetPackState) -> Json {
  let m : Map[String, Json] = Map([])
  match state {
    NotInstalled => m.set("state", Json::string("not_installed"))
    Pending => m.set("state", Json::string("pending"))
    Downloading(progress) => {
      m.set("state", Json::string("downloading"))
      m.set("progress", Json::number(progress))
    }
    Installed(path) => {
      m.set("state", Json::string("installed"))
      m.set("path", Json::string(path))
    }
    Failed(reason) => {
      m.set("state", Json::string("failed"))
      m.set("error", Json::string(reason))
    }
  }
  Json::object(m)
}

///|
fn opt_json_string(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
/// Dispatches a JSON extensions operation against this host.
///
/// Supported ops: `"updateWidgetTimeline"`, `"reloadWidgets"`,
/// `"startLiveActivity"`, `"updateLiveActivity"`, `"endLiveActivity"`,
/// `"setShortcuts"`, `"assetPackState"`, `"requestAssetPack"`.
pub fn ExtensionsHost::dispatch_op(
  self : ExtensionsHost,
  req_json : String,
) -> String {
  let parsed = @json.parse(req_json) catch {
    err => return ext_err_json("invalid json: \{err}")
  }
  let obj = match parsed {
    Object(m) => m
    _ => return ext_err_json("request must be a JSON object")
  }
  let op = match opt_json_string(obj, "op") {
    Some(s) => s
    None => return ext_err_json("missing string field 'op'")
  }
  match op {
    "updateWidgetTimeline" => {
      let kind = match opt_json_string(obj, "kind") {
        Some(s) => s
        None => return ext_err_json("missing string field 'kind'")
      }
      let family = match opt_json_string(obj, "family") {
        Some(s) =>
          match parse_widget_family(s) {
            Some(f) => f
            None => return ext_err_json("unknown widget family: \{s}")
          }
        None => return ext_err_json("missing string field 'family'")
      }
      let entries : Array[WidgetTimelineEntry] = []
      match obj.get("entries") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              Object(em) => {
                let ts = match em.get("timestamp_ms") {
                  Some(Number(n, ..)) => n.to_int64()
                  _ => 0L
                }
                let payload = match opt_json_string(em, "payload_json") {
                  Some(p) => p
                  None => "{}"
                }
                entries.push({ timestamp_ms: ts, payload_json: payload, })
              }
              _ => return ext_err_json("timeline entry must be a JSON object")
            }
          }
        None | Some(Null) => ()
        _ => return ext_err_json("field 'entries' must be an array")
      }
      match self.update_widget_timeline(kind, family, entries) {
        Ok(_) => "{\"ok\":true}"
        Err(msg) => ext_err_json(msg)
      }
    }
    "reloadWidgets" =>
      match self.reload_widgets(opt_json_string(obj, "kind")) {
        Ok(_) => "{\"ok\":true}"
        Err(msg) => ext_err_json(msg)
      }
    "startLiveActivity" => {
      let kind = match opt_json_string(obj, "kind") {
        Some(s) => s
        None => return ext_err_json("missing string field 'kind'")
      }
      let attrs = match opt_json_string(obj, "attributes_json") {
        Some(s) => s
        None => "{}"
      }
      let content = match opt_json_string(obj, "content_json") {
        Some(s) => s
        None => "{}"
      }
      match self.start_live_activity(kind, attrs, content) {
        Ok(st) => {
          let res : Map[String, Json] = Map([])
          res.set("ok", Json::boolean(true))
          res.set("activity_id", Json::string(st.activity_id))
          res.set("payload_json", Json::string(st.payload_json))
          Json::object(res).stringify()
        }
        Err(msg) => ext_err_json(msg)
      }
    }
    "updateLiveActivity" => {
      let id = match opt_json_string(obj, "activity_id") {
        Some(s) => s
        None => return ext_err_json("missing string field 'activity_id'")
      }
      let content = match opt_json_string(obj, "content_json") {
        Some(s) => s
        None => "{}"
      }
      match
        self.update_live_activity(
          id,
          content,
          opt_json_string(obj, "alert_title"),
          opt_json_string(obj, "alert_body"),
        ) {
        Ok(_) => "{\"ok\":true}"
        Err(msg) => ext_err_json(msg)
      }
    }
    "endLiveActivity" => {
      let id = match opt_json_string(obj, "activity_id") {
        Some(s) => s
        None => return ext_err_json("missing string field 'activity_id'")
      }
      let policy = match opt_json_string(obj, "dismissal_policy") {
        Some("immediate") => LiveActivityDismissalPolicy::Immediate
        Some("after") => {
          let ts = match obj.get("dismiss_after_ms") {
            Some(Number(n, ..)) => n.to_int64()
            _ => 0L
          }
          LiveActivityDismissalPolicy::After(ts)
        }
        _ => LiveActivityDismissalPolicy::Default
      }
      match
        self.end_live_activity(
          id,
          opt_json_string(obj, "final_content_json"),
          policy,
        ) {
        Ok(_) => "{\"ok\":true}"
        Err(msg) => ext_err_json(msg)
      }
    }
    "setShortcuts" => {
      let items : Array[AppShortcutItem] = []
      match obj.get("items") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              Object(sm) => {
                let id = match opt_json_string(sm, "id") {
                  Some(s) => s
                  None => return ext_err_json("shortcut missing 'id'")
                }
                let title = match opt_json_string(sm, "title") {
                  Some(s) => s
                  None => return ext_err_json("shortcut missing 'title'")
                }
                items.push({
                  id,
                  title,
                  subtitle: opt_json_string(sm, "subtitle"),
                  icon_name: opt_json_string(sm, "icon_name"),
                  user_info_json: match opt_json_string(sm, "user_info_json") {
                    Some(u) => u
                    None => "{}"
                  },
                })
              }
              _ => return ext_err_json("shortcut entry must be a JSON object")
            }
          }
        _ => return ext_err_json("missing array field 'items'")
      }
      match self.set_shortcuts(items) {
        Ok(_) => "{\"ok\":true}"
        Err(msg) => ext_err_json(msg)
      }
    }
    "assetPackState" => {
      let pack_id = match opt_json_string(obj, "pack_id") {
        Some(s) => s
        None => return ext_err_json("missing string field 'pack_id'")
      }
      let res : Map[String, Json] = Map([])
      res.set("ok", Json::boolean(true))
      res.set("pack", asset_pack_state_json(self.asset_pack_state(pack_id)))
      Json::object(res).stringify()
    }
    "requestAssetPack" => {
      let pack_id = match opt_json_string(obj, "pack_id") {
        Some(s) => s
        None => return ext_err_json("missing string field 'pack_id'")
      }
      match self.request_asset_pack(pack_id) {
        Ok(st) => {
          let res : Map[String, Json] = Map([])
          res.set("ok", Json::boolean(true))
          res.set("pack", asset_pack_state_json(st))
          Json::object(res).stringify()
        }
        Err(msg) => ext_err_json(msg)
      }
    }
    "is_watch_extensions_supported"
    | "isWatchExtensionsSupported"
    | "is_watch_complications_supported"
    | "isWatchComplicationsSupported"
    | "is_wear_tiles_supported"
    | "isWearTilesSupported"
    | "set_watch_complications"
    | "setWatchComplications"
    | "clear_watch_complications"
    | "clearWatchComplications"
    | "set_wear_tile"
    | "setWearTile" => self.dispatch_watch_complications_op(op, obj)
    other => ext_err_json("unknown extensions op: \{other}")
  }
}
