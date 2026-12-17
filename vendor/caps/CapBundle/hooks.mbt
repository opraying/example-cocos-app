///|
/// Portable OS Capability APIs (`opraying/caps/CapBundle`) backed directly by a single
/// active `NativeCapBundle` (shared across Mode 1/2/3 with zero flat `AppCapHooks`
/// middle layer).

///|
priv struct ActiveCapState {
  bundle : NativeCapBundle
  tray_host : @caps_tray.TrayHost
  hk_host : @caps_hotkeys.HotkeyHost
  aud_host : &@caps_audio.AudioGraphDriver
  crypto_sess : @caps_crypto.CryptoSession
  dlg_host : @caps_desktop_io.DialogHost
  notif_host : @caps_desktop_io.NotificationHost
  clip_host : @caps_clipboard.ClipboardHost
  menu_host : @caps_menu.MenuHost
}

///|
fn ActiveCapState::from_bundle(bundle : NativeCapBundle) -> ActiveCapState {
  {
    bundle,
    tray_host: @caps_tray.TrayHost::new(bundle.tray),
    hk_host: @caps_hotkeys.HotkeyHost::new(bundle.hotkeys),
    aud_host: bundle.audio,
    crypto_sess: @caps_crypto.CryptoSession::new_dyn(bundle.crypto),
    dlg_host: @caps_desktop_io.DialogHost::new_dyn(bundle.dialog),
    notif_host: @caps_desktop_io.NotificationHost::new_dyn(bundle.notification),
    clip_host: @caps_clipboard.ClipboardHost::new_dyn(bundle.clipboard),
    menu_host: @caps_menu.MenuHost::new_dyn(bundle.menu),
  }
}

///|
let active_caps : Ref[ActiveCapState] = {
  val: ActiveCapState::from_bundle(NativeCapBundle::default()),
}

///|
pub fn set_cap_bundle(bundle : NativeCapBundle) -> Unit {
  active_caps.val = ActiveCapState::from_bundle(bundle)
}

///|
pub fn active_cap_bundle() -> NativeCapBundle {
  active_caps.val.bundle
}

///|
pub fn reset_cap_bundle() -> Unit {
  active_caps.val = ActiveCapState::from_bundle(NativeCapBundle::default())
}

///|
pub fn clipboard_read_text() -> String {
  (active_caps.val.bundle.core.clipboard_read)()
}

///|
pub fn clipboard_write_text(text : String) -> Unit {
  (active_caps.val.bundle.core.clipboard_write)(text)
}

///|
pub fn kv_get(key : String) -> String? {
  (active_caps.val.bundle.core.kv_get)(key)
}

///|
pub fn kv_set(key : String, value : String) -> Unit {
  (active_caps.val.bundle.core.kv_set)(key, value)
}

///|
pub fn kv_remove(key : String) -> Unit {
  (active_caps.val.bundle.core.kv_remove)(key)
}

///|
pub fn secret_get(key : String) -> String? {
  (active_caps.val.bundle.core.secret_get)(key)
}

///|
pub fn secret_set(key : String, value : String) -> Bool {
  (active_caps.val.bundle.core.secret_set)(key, value)
}

///|
pub fn secret_delete(key : String) -> Bool {
  (active_caps.val.bundle.core.secret_delete)(key)
}

///|
pub fn sys_info() -> AppSysInfo {
  (active_caps.val.bundle.core.sys_info)()
}

///|
pub fn http_request(
  url : String,
  method_~ : String = "GET",
  headers~ : Array[(String, String)] = [],
  body~ : Bytes = b"",
  on_done : (Result[(Int32, Bytes), String]) -> Unit,
) -> Unit {
  (active_caps.val.bundle.core.http_request)(
    url, method_, headers, body, on_done,
  )
}

///|
pub fn pick_open_file(on_done : (String?) -> Unit) -> Unit {
  (active_caps.val.bundle.core.pick_open_file)(on_done)
}

///|
pub fn pick_save_file(
  default_name~ : String = "export.txt",
  on_done : (String?) -> Unit,
) -> Unit {
  (active_caps.val.bundle.core.pick_save_file)(default_name, on_done)
}

///|
pub fn poll_cap_tasks() -> Unit {
  (active_caps.val.bundle.core.poll_tasks)()
}

///|
pub fn has_pending_cap_tasks() -> Bool {
  (active_caps.val.bundle.core.has_pending)()
}

///|
pub fn env_var(name : String) -> String? {
  (active_caps.val.bundle.core.env_var)(name)
}

///|
pub fn list_displays() -> Array[@caps_window.DisplayInfo] {
  active_caps.val.bundle.window_manager.list_displays()
}

///|
pub fn open_secondary_window(
  spec : @caps_window.SecondaryWindowSpec,
) -> Result[String, String] {
  active_caps.val.bundle.window_manager.open_window(spec)
}

///|
pub fn close_secondary_window(id : String) -> Bool {
  active_caps.val.bundle.window_manager.close_window(id)
}

///|
pub fn tray_create(
  id : String,
  title~ : String = "",
  tooltip~ : String = "",
  icon_name~ : String? = None,
) -> Result[Unit, String] {
  active_caps.val.tray_host.create(id, title~, tooltip~, icon_name~)
}

///|
pub fn tray_set_menu(
  id : String,
  items : Array[@caps_tray.TrayMenuItem],
) -> Result[Unit, String] {
  active_caps.val.tray_host.set_menu(id, items)
}

///|
pub fn tray_destroy(id : String) -> Bool {
  active_caps.val.tray_host.destroy(id)
}

///|
pub fn hotkey_register(
  id : String,
  accelerator : String,
) -> Result[String, String] {
  active_caps.val.hk_host.register(id, accelerator)
}

///|
pub fn hotkey_unregister(id : String) -> Bool {
  active_caps.val.hk_host.unregister(id)
}

///|
pub fn audio_host() -> &@caps_audio.AudioGraphDriver {
  active_caps.val.aud_host
}

///|
pub fn audio_create_context(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
) -> Int32 {
  audio_host().create_context(sample_rate, channels, 0)
}

///|
pub fn audio_create_offline_context(
  channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> Int32 {
  audio_host().create_context(sample_rate, channels, length)
}

///|
pub fn audio_destroy_context(ctx_id : Int32) -> Int32 {
  audio_host().destroy_context(ctx_id)
}

///|
pub fn audio_set_state(ctx_id : Int32, state : Int32) -> Int32 {
  audio_host().set_state(ctx_id, state)
}

///|
pub fn audio_get_state(ctx_id : Int32) -> Int32 {
  audio_host().get_state(ctx_id)
}

///|
pub fn audio_current_time(ctx_id : Int32) -> Double {
  audio_host().get_current_time(ctx_id)
}

///|
pub fn audio_render_offline(ctx_id : Int32, frames : Int32) -> Bytes {
  audio_host().render_offline_f32_le(ctx_id, frames)
}

///|
pub fn audio_pump_frames(ctx_id : Int32, frames : Int32) -> Bytes {
  audio_host().pump_interleaved_f32_le(ctx_id, frames)
}

///|
pub fn crypto_session() -> @caps_crypto.CryptoSession {
  active_caps.val.crypto_sess
}

///|
pub fn crypto_random_bytes(len : Int32) -> Bytes raise @caps_crypto.CryptoError {
  crypto_session().get_random_values(len)
}

///|
pub fn crypto_random_uuid() -> String raise @caps_crypto.CryptoError {
  crypto_session().random_uuid()
}

///|
pub fn dialog_open_file(
  spec : @caps_desktop_io.OpenFileDialogSpec,
) -> Result[Array[String]?, String] {
  Ok(active_caps.val.dlg_host.open_file(spec)) catch {
    err => Err("\{err}")
  }
}

///|
pub fn dialog_save_file(
  spec : @caps_desktop_io.SaveFileDialogSpec,
) -> Result[String?, String] {
  Ok(active_caps.val.dlg_host.save_file(spec)) catch {
    err => Err("\{err}")
  }
}

///|
pub fn dialog_message_box(
  spec : @caps_desktop_io.MessageBoxSpec,
) -> Result[Int32?, String] {
  Ok(active_caps.val.dlg_host.message_box(spec)) catch {
    err => Err("\{err}")
  }
}

///|
pub fn notification_show(
  spec : @caps_desktop_io.NotificationSpec,
) -> Result[Unit, String] {
  try {
    active_caps.val.notif_host.show(spec)
    Ok(())
  } catch {
    err => Err("\{err}")
  }
}

///|
pub fn notification_close(id : String) -> Unit {
  active_caps.val.notif_host.close(id)
}

///|
pub fn notification_close_all() -> Unit {
  active_caps.val.notif_host.close_all()
}

///|
pub fn dnd_drain_events() -> Array[@caps_desktop_io.FileDropEvent] {
  active_caps.val.bundle.dnd_host.drain_events()
}

///|
pub fn db_open(
  path : String,
  options~ : @caps_db.OpenOptions = @caps_db.OpenOptions::default(),
) -> Result[&@caps_db.SqliteConn, String] {
  Ok(active_caps.val.bundle.sqlite.open(path, options~)) catch {
    err => Err("\{err}")
  }
}

///|
pub fn pty_open(
  spec : @caps_terminal.PtySpawnSpec,
) -> Result[&@caps_terminal.PtyHandle, String] {
  active_caps.val.bundle.pty.spawn(spec)
}

///|
pub fn sandbox_backend(root_dir : String) -> @sandbox.FsBackend {
  (active_caps.val.bundle.core.sandbox_backend)(root_dir)
}

///|
pub fn clipboard_rich() -> @caps_clipboard.ClipboardHost {
  active_caps.val.clip_host
}

///|
pub fn window_menu_set(
  window_id : String,
  menu : @caps_menu.MenuSpec,
) -> Result[Unit, String] {
  active_caps.val.menu_host.set_window_menu(window_id, menu)
}

///|
pub fn deeplink_on_open(on_url : (String) -> Unit) -> Int32 {
  active_caps.val.bundle.app_links.on_open(on_url)
}

///|
pub fn encode_net_meta_json(
  url : String,
  meth : String,
  hdrs : Array[(String, String)],
) -> String {
  let hm : Map[String, Json] = Map([])
  for pair in hdrs {
    hm.set(pair.0, Json::string(pair.1))
  }
  Json::object({
    "url": Json::string(url),
    "method": Json::string(meth),
    "headers": Json::object(hm),
  }).stringify()
}

///|
pub fn settle_cap_net_poll(
  batch_opt : String?,
  take_buf : (Int32) -> Bytes?,
  pending : Map[Int32, (Result[(Int32, Bytes), String]) -> Unit],
  mark_dirty : () -> Unit,
) -> Unit {
  match batch_opt {
    Some(raw) if raw != "" && raw != "[]" => {
      let parsed : Result[Json, _] = Ok(@json.parse(raw)) catch { e => Err(e) }
      match parsed {
        Ok(Array(arr)) =>
          for item in arr {
            match item {
              Object(m) => {
                let h = match m.get("h") {
                  Some(Number(n, ..)) => n.to_int()
                  _ => -1
                }
                match pending.get(h) {
                  Some(cb) => {
                    ignore(pending.remove(h))
                    match m.get("t") {
                      Some(String("done")) => {
                        let st = match m.get("status") {
                          Some(Number(n, ..)) => n.to_int()
                          _ => 200
                        }
                        let b = take_buf(h).unwrap_or(b"")
                        cb(Ok((st, b)))
                      }
                      _ => {
                        let msg = match m.get("message") {
                          Some(String(s)) => s
                          _ => "network error"
                        }
                        cb(Err(msg))
                      }
                    }
                    mark_dirty()
                  }
                  None => ()
                }
              }
              _ => ()
            }
          }
        _ => ()
      }
    }
    _ => ()
  }
}

///|
pub fn parse_first_picked_file(info_json : String) -> String? {
  let parsed : Result[Json, _] = Ok(@json.parse(info_json)) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(m)) =>
      match m.get("items") {
        Some(Array([Object(first), ..])) =>
          match first.get("path") {
            Some(String(p)) if p != "" => Some(p)
            _ =>
              match first.get("name") {
                Some(String(n)) if n != "" => Some(n)
                _ => None
              }
          }
        _ => None
      }
    _ => None
  }
}
