///|
/// How a platform capability is declared and wired (keep this model small):
///
/// 1. Contract — `opraying/caps/<Name>` defines a `*Driver` trait (and host types).
/// 2. Platform — each OS implements that trait in its own file,
///    `platforms/<os>/driver/<name>.mbt` (Linux: `platforms/linux/driver/caps/<name>.mbt`).
/// 3. Bundle — `cap_bundle.mbt` mounts those impls on `NativeCapBundle`.
///
/// `AppCapHooks` (`hooks.mbt`) is only a process-global view of the active bundle.
/// `CoreCapHooks` is the small Mode-3 bootstrap subset (clipboard / kv / secrets /
/// http / file pick) that predates per-cap drivers and still feeds those hooks.

///|
pub(all) struct CoreCapHooks {
  clipboard_read : () -> String
  clipboard_write : (String) -> Unit
  kv_get : (String) -> String?
  kv_set : (String, String) -> Unit
  kv_remove : (String) -> Unit
  secret_get : (String) -> String?
  secret_set : (String, String) -> Bool
  secret_delete : (String) -> Bool
  sys_info : () -> AppSysInfo
  http_request : (
    String,
    String,
    Array[(String, String)],
    Bytes,
    (Result[(Int32, Bytes), String]) -> Unit,
  ) -> Unit
  pick_open_file : ((String?) -> Unit) -> Unit
  pick_save_file : (String, (String?) -> Unit) -> Unit
  poll_tasks : () -> Unit
  has_pending : () -> Bool
  env_var : (String) -> String?
  sandbox_backend : (String) -> @sandbox.FsBackend
  wake_fn : () -> Unit
  kv_quota_bytes : Ref[Int32?]
}

///|
pub fn CoreCapHooks::memory(
  platform~ : String = "unknown",
  arch~ : String = "arm64",
  hostname~ : String = "localhost",
  locale~ : String = "en-US",
  os_version~ : String = "",
  cpu_count~ : Int32 = 1,
) -> CoreCapHooks {
  let kv_mem : Map[String, String] = Map([])
  let sec_mem : Map[String, String] = Map([])
  let clip_mem : Ref[String] = { val: "", }
  let kv_quota_bytes : Ref[Int32?] = { val: None, }
  {
    clipboard_read: fn() { clip_mem.val },
    clipboard_write: fn(s) { clip_mem.val = s },
    kv_get: fn(k) { kv_mem.get(k) },
    kv_set: fn(k, v) {
      kv_mem.set(k, v)
      if !k.has_prefix("defaults:") {
        kv_quota_bytes.val = None
      }
    },
    kv_remove: fn(k) {
      ignore(kv_mem.remove(k))
      if !k.has_prefix("defaults:") {
        kv_quota_bytes.val = None
      }
    },
    secret_get: fn(k) { sec_mem.get(k) },
    secret_set: fn(k, v) {
      sec_mem.set(k, v)
      true
    },
    secret_delete: fn(k) {
      let had = sec_mem.contains(k)
      ignore(sec_mem.remove(k))
      had
    },
    sys_info: fn() {
      { platform, arch, hostname, locale, os_version, cpu_count, }
    },
    http_request: fn(_url, _meth, _hdrs, _body, cb) {
      cb(Err("http_request: no transport mounted"))
    },
    pick_open_file: fn(cb) { cb(None) },
    pick_save_file: fn(_def, cb) { cb(None) },
    poll_tasks: fn() { () },
    has_pending: fn() { false },
    env_var: fn(name) { @env.get_env_var(name) },
    sandbox_backend: fn(root_dir) {
      if root_dir == "" || root_dir == ":memory:" {
        @sandbox.mem_fs_backend()
      } else {
        @sandbox.native_jailed_fs_backend(root_dir)
      }
    },
    wake_fn: fn() { () },
    kv_quota_bytes,
  }
}

///|
pub(all) struct NativeCapBundle {
  core : CoreCapHooks
  window_manager : &@caps_window.WindowManagerDriver
  tray : &@caps_tray.TrayDriver
  hotkeys : &@caps_hotkeys.HotkeyDriver
  audio : &@caps_audio.AudioGraphDriver
  audio_factory : (() -> &@caps_audio.AudioGraphDriver)?
  audio_pcm : &@caps_audio.AudioPcmDriver
  crypto : &@caps_crypto.CryptoDriver
  dialog : &@caps_desktop_io.DialogDriver
  notification : &@caps_desktop_io.NotificationDriver
  dnd_host : @caps_desktop_io.DndHost
  sqlite : &@caps_db.SqliteDriver
  pty : &@caps_terminal.PtyDriver
  clipboard : &@caps_clipboard.ClipboardDriver
  app_links : @caps_app_links.DeepLinkHost
  menu : &@caps_menu.MenuDriver
  camera : &@caps_camera.CameraDriver
  biometrics : &@caps_biometrics.BiometricDriver
  haptics : &@caps_haptics.HapticsDriver
  share : &@caps_share.ShareDriver
  process : &@caps_process.ProcessDriver
  netproxy : &@caps_netproxy.ProxyResolverDriver
  discovery : &@caps_discovery.DiscoveryDriver
  permissions : &@caps_permissions.PermissionDriver
  single_instance : &@caps_app_links.SingleInstanceDriver
  login_item : &@caps_app_links.LoginItemDriver
  sensors : &@caps_sensors.SensorDriver
  eyedropper : &@caps_desktop_io.EyedropperProvider
  updater : &@caps_updater.UpdaterDriver
  iap : &@caps_iap.IapDriver
  push : &@caps_push.PushDriver
  location : &@caps_location.LocationDriver
  auth : &@caps_auth.AuthDriver
  bluetooth : &@caps_bluetooth.BleDriver
  nfc : &@caps_nfc.NfcDriver
  power : &@caps_power.PowerDriver
  background : &@caps_background.BackgroundDriver
  speech : &@caps_speech.SpeechDriver
  now_playing : &@caps_now_playing.NowPlayingDriver
  vision : &@caps_vision.VisionDriver
  gamepad : &@caps_gamepad.GamepadDriver
  cloud_sync : &@caps_cloud_sync.CloudSyncDriver
  diagnostics : &@caps_diagnostics.DiagnosticsDriver
  compliance : &@caps_compliance.ComplianceDriver
  extensions : &@caps_extensions.ExtensionsDriver
  recorder : &@caps_recorder.RecorderDriver
  launcher : &@caps_desktop_io.LauncherDriver
  pim : &@caps_pim.PimDriver
  health : &@caps_health.HealthDriver
  device : &@caps_device.DeviceDriver
  print_pdf : &@caps_print_pdf.PrintPdfDriver
  gameservices : &@caps_gameservices.GameServicesDriver
  webrtc : &@caps_webrtc.WebRtcDriver
  maps : &@caps_maps.MapsDriver
  photos : &@caps_photos.PhotosDriver
  imageedit : &@caps_imageedit.ImageEditDriver
  analytics : &@caps_analytics.AnalyticsDriver
  recent_docs : &@caps_desktop_io.RecentDocsDriver
  companion : &@caps_companion.CompanionDriver
  kv_storage : &KvStorageDriver?
  secret_store : &SecretStoreDriver?
  net_io : &NetIoDriver?
  file_panel : &FilePanelDriver?
  file_panel_factory : ((() -> Unit) -> &FilePanelDriver)?
  service_state : ServiceDispatchState
}

///|
pub fn NativeCapBundle::new(
  core~ : CoreCapHooks,
  window_manager~ : &@caps_window.WindowManagerDriver,
  tray~ : &@caps_tray.TrayDriver,
  hotkeys~ : &@caps_hotkeys.HotkeyDriver,
  audio~ : &@caps_audio.AudioGraphDriver = @caps_audio.MemoryAudioGraphDriver::new(),
  audio_factory~ : (() -> &@caps_audio.AudioGraphDriver)? = None,
  audio_pcm~ : &@caps_audio.AudioPcmDriver = @caps_audio.NullAudioPcmDriver::new(),
  crypto~ : &@caps_crypto.CryptoDriver,
  dialog~ : &@caps_desktop_io.DialogDriver,
  notification~ : &@caps_desktop_io.NotificationDriver,
  dnd_host~ : @caps_desktop_io.DndHost,
  sqlite~ : &@caps_db.SqliteDriver,
  pty~ : &@caps_terminal.PtyDriver,
  clipboard~ : &@caps_clipboard.ClipboardDriver,
  app_links~ : @caps_app_links.DeepLinkHost,
  menu~ : &@caps_menu.MenuDriver,
  camera~ : &@caps_camera.CameraDriver = @caps_camera.MemoryCameraDriver::new(
    supported=false,
  ),
  biometrics~ : &@caps_biometrics.BiometricDriver = @caps_biometrics.MemoryBiometricsDriver::new(
    status=@caps_biometrics.BiometricStatus::Unavailable("none"),
  ),
  haptics~ : &@caps_haptics.HapticsDriver = @caps_haptics.NoopHapticsDriver::new(),
  share~ : &@caps_share.ShareDriver = @caps_share.MemoryShareDriver::new(
    supported=false,
  ),
  process~ : &@caps_process.ProcessDriver = @caps_process.MemoryProcessDriver::new(),
  netproxy~ : &@caps_netproxy.ProxyResolverDriver = @caps_netproxy.NoopProxyResolverDriver::new(),
  discovery~ : &@caps_discovery.DiscoveryDriver = @caps_discovery.MemoryDiscoveryDriver::new(),
  permissions~ : &@caps_permissions.PermissionDriver = @caps_permissions.MemoryPermissionDriver::new(),
  single_instance~ : &@caps_app_links.SingleInstanceDriver = @caps_app_links.MemorySingleInstanceDriver::new(),
  login_item~ : &@caps_app_links.LoginItemDriver = @caps_app_links.MemoryLoginItemDriver::new(),
  sensors~ : &@caps_sensors.SensorDriver = @caps_sensors.NoopSensorDriver::new(),
  eyedropper~ : &@caps_desktop_io.EyedropperProvider = @caps_desktop_io.NoopEyedropperProvider::new(),
  updater~ : &@caps_updater.UpdaterDriver = @caps_updater.NoopUpdaterDriver::new(),
  iap~ : &@caps_iap.IapDriver = @caps_iap.MemoryIapDriver::new(available=false),
  push~ : &@caps_push.PushDriver = @caps_push.MemoryPushDriver::new(
    supported=false,
  ),
  location~ : &@caps_location.LocationDriver = @caps_location.MemoryLocationDriver::new(
    supported=false,
  ),
  auth~ : &@caps_auth.AuthDriver = @caps_auth.MemoryAuthDriver::new(
    supported=false,
  ),
  bluetooth~ : &@caps_bluetooth.BleDriver = @caps_bluetooth.MemoryBleDriver::new(
    powered_on=false,
  ),
  nfc~ : &@caps_nfc.NfcDriver = @caps_nfc.MemoryNfcDriver::new(available=false),
  power~ : &@caps_power.PowerDriver = @caps_power.MemoryPowerDriver::new(),
  background~ : &@caps_background.BackgroundDriver = @caps_background.MemoryBackgroundDriver::new(
    supported=false,
  ),
  speech~ : &@caps_speech.SpeechDriver = @caps_speech.MemorySpeechDriver::new(
    stt_available=false,
    tts_available=false,
  ),
  now_playing~ : &@caps_now_playing.NowPlayingDriver = @caps_now_playing.MemoryNowPlayingDriver::new(
    supported=false,
  ),
  vision~ : &@caps_vision.VisionDriver = @caps_vision.MemoryVisionDriver::new(
    supported=false,
  ),
  gamepad~ : &@caps_gamepad.GamepadDriver = @caps_gamepad.MemoryGamepadDriver::new(
    supported=false,
  ),
  cloud_sync~ : &@caps_cloud_sync.CloudSyncDriver = @caps_cloud_sync.MemoryCloudSyncDriver::new(
    available=false,
  ),
  diagnostics~ : &@caps_diagnostics.DiagnosticsDriver = @caps_diagnostics.MemoryDiagnosticsDriver::new(),
  compliance~ : &@caps_compliance.ComplianceDriver = @caps_compliance.MemoryComplianceDriver::new(
    available=false,
    tracking_status=@caps_compliance.TrackingAuthStatus::NotApplicable,
  ),
  extensions~ : &@caps_extensions.ExtensionsDriver = @caps_extensions.MemoryExtensionsDriver::new(
    available=false,
  ),
  recorder~ : &@caps_recorder.RecorderDriver = @caps_recorder.MemoryRecorderDriver::new(
    available=false,
  ),
  launcher~ : &@caps_desktop_io.LauncherDriver = @caps_desktop_io.NoopLauncherDriver::new(),
  pim~ : &@caps_pim.PimDriver = @caps_pim.MemoryPimDriver::new(available=false),
  health~ : &@caps_health.HealthDriver = @caps_health.MemoryHealthDriver::new(
    available=false,
  ),
  device~ : &@caps_device.DeviceDriver = @caps_device.MemoryDeviceDriver::new(),
  print_pdf~ : &@caps_print_pdf.PrintPdfDriver = @caps_print_pdf.MemoryPrintPdfDriver::new(),
  gameservices~ : &@caps_gameservices.GameServicesDriver = @caps_gameservices.MemoryGameServicesDriver::new(
    available=false,
  ),
  webrtc~ : &@caps_webrtc.WebRtcDriver = @caps_webrtc.MemoryWebRtcDriver::new(
    available=false,
  ),
  maps~ : &@caps_maps.MapsDriver = @caps_maps.MemoryMapsDriver::new(
    available=false,
  ),
  photos~ : &@caps_photos.PhotosDriver = @caps_photos.UnsupportedPhotosDriver::new(),
  imageedit~ : &@caps_imageedit.ImageEditDriver = @caps_imageedit.UnsupportedImageEditDriver::new(),
  analytics~ : &@caps_analytics.AnalyticsDriver = @caps_analytics.MemoryAnalyticsDriver::new(
    enabled=false,
    consent=@caps_analytics.AnalyticsConsent::all_denied(),
  ),
  recent_docs~ : &@caps_desktop_io.RecentDocsDriver = @caps_desktop_io.NoopRecentDocsDriver::new(),
  companion~ : &@caps_companion.CompanionDriver = @caps_companion.UnsupportedCompanionDriver::new(),
  kv_storage~ : &KvStorageDriver? = None,
  secret_store~ : &SecretStoreDriver? = None,
  net_io~ : &NetIoDriver? = None,
  file_panel~ : &FilePanelDriver? = None,
  file_panel_factory~ : ((() -> Unit) -> &FilePanelDriver)? = None,
) -> NativeCapBundle {
  {
    core,
    window_manager,
    tray,
    hotkeys,
    audio,
    audio_factory,
    audio_pcm,
    crypto,
    dialog,
    notification,
    dnd_host,
    sqlite,
    pty,
    clipboard,
    app_links,
    menu,
    camera,
    biometrics,
    haptics,
    share,
    process,
    netproxy,
    discovery,
    permissions,
    single_instance,
    login_item,
    sensors,
    eyedropper,
    updater,
    iap,
    push,
    location,
    auth,
    bluetooth,
    nfc,
    power,
    background,
    speech,
    now_playing,
    vision,
    gamepad,
    cloud_sync,
    diagnostics,
    compliance,
    extensions,
    recorder,
    launcher,
    pim,
    health,
    device,
    print_pdf,
    gameservices,
    webrtc,
    maps,
    photos,
    imageedit,
    analytics,
    recent_docs,
    companion,
    kv_storage,
    secret_store,
    net_io,
    file_panel,
    file_panel_factory,
    service_state: ServiceDispatchState::new(wake=core.wake_fn),
  }
}

///|
/// Default safe no-op capability bundle used before a platform installs its
/// concrete OS `NativeCapBundle`.
pub fn NativeCapBundle::default() -> NativeCapBundle {
  NativeCapBundle::new(
    core=CoreCapHooks::memory(platform="unknown"),
    window_manager=@caps_window.MemoryWindowManager::single_display(
      800.0, 600.0, 1.0,
    ),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    crypto=@caps_crypto.MemoryCryptoDriver::new(),
    dialog=@caps_desktop_io.NoopDialogDriver::new(),
    notification=@caps_desktop_io.NoopNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=@caps_db.MemorySqliteDriver::new(),
    pty=@caps_terminal.MemoryPtyDriver::new(),
    clipboard=@caps_clipboard.MemoryClipboardDriver::new(),
    app_links=@caps_app_links.DeepLinkHost::new(),
    menu=@caps_menu.NoopMenuDriver::new(),
  )
}

///|
pub fn NativeCapBundle::memory(
  platform~ : String = "memory",
) -> NativeCapBundle {
  let core = CoreCapHooks::memory(platform~)
  {
    core,
    window_manager: @caps_window.MemoryWindowManager::single_display(
      800.0, 600.0, 1.0,
    ),
    tray: @caps_tray.MemoryTrayDriver::new(),
    hotkeys: @caps_hotkeys.MemoryHotkeyDriver::new(),
    audio: @caps_audio.MemoryAudioGraphDriver::new(),
    audio_factory: None,
    audio_pcm: @caps_audio.NullAudioPcmDriver::new(),
    crypto: @caps_crypto.MemoryCryptoDriver::new(),
    dialog: @caps_desktop_io.MemoryDialogDriver::new(),
    notification: @caps_desktop_io.MemoryNotificationDriver::new(),
    dnd_host: @caps_desktop_io.DndHost::new(),
    sqlite: @caps_db.MemorySqliteDriver::new(),
    pty: @caps_terminal.MemoryPtyDriver::new(),
    clipboard: @caps_clipboard.MemoryClipboardDriver::new(),
    app_links: @caps_app_links.DeepLinkHost::new(),
    menu: @caps_menu.MemoryMenuDriver::new(),
    camera: @caps_camera.MemoryCameraDriver::new(),
    biometrics: @caps_biometrics.MemoryBiometricsDriver::new(),
    haptics: @caps_haptics.MemoryHapticsDriver::new(),
    share: @caps_share.MemoryShareDriver::new(),
    process: @caps_process.MemoryProcessDriver::new(),
    netproxy: @caps_netproxy.MemoryProxyResolverDriver::new(),
    discovery: @caps_discovery.MemoryDiscoveryDriver::new(),
    permissions: @caps_permissions.MemoryPermissionDriver::new(),
    single_instance: @caps_app_links.MemorySingleInstanceDriver::new(),
    login_item: @caps_app_links.MemoryLoginItemDriver::new(),
    sensors: @caps_sensors.MemorySensorDriver::new(),
    eyedropper: @caps_desktop_io.MemoryEyedropperProvider::new(),
    updater: @caps_updater.MemoryUpdaterDriver::new(),
    iap: @caps_iap.MemoryIapDriver::new(available=true),
    push: @caps_push.MemoryPushDriver::new(supported=true),
    location: @caps_location.MemoryLocationDriver::new(supported=true),
    auth: @caps_auth.MemoryAuthDriver::new(supported=true),
    bluetooth: @caps_bluetooth.MemoryBleDriver::new(powered_on=true),
    nfc: @caps_nfc.MemoryNfcDriver::new(available=true),
    power: @caps_power.MemoryPowerDriver::new(),
    background: @caps_background.MemoryBackgroundDriver::new(supported=true),
    speech: @caps_speech.MemorySpeechDriver::new(
      stt_available=true,
      tts_available=true,
    ),
    now_playing: @caps_now_playing.MemoryNowPlayingDriver::new(supported=true),
    vision: @caps_vision.MemoryVisionDriver::new(supported=true),
    gamepad: @caps_gamepad.MemoryGamepadDriver::new(supported=true),
    cloud_sync: @caps_cloud_sync.MemoryCloudSyncDriver::new(available=true),
    diagnostics: @caps_diagnostics.MemoryDiagnosticsDriver::new(),
    compliance: @caps_compliance.MemoryComplianceDriver::new(available=true),
    extensions: @caps_extensions.MemoryExtensionsDriver::new(available=true),
    recorder: @caps_recorder.MemoryRecorderDriver::new(available=true),
    launcher: @caps_desktop_io.MemoryLauncherDriver::new(),
    pim: @caps_pim.MemoryPimDriver::new(),
    health: @caps_health.MemoryHealthDriver::new(),
    device: @caps_device.MemoryDeviceDriver::new(),
    print_pdf: @caps_print_pdf.MemoryPrintPdfDriver::new(),
    gameservices: @caps_gameservices.MemoryGameServicesDriver::new(),
    webrtc: @caps_webrtc.MemoryWebRtcDriver::new(),
    maps: @caps_maps.MemoryMapsDriver::new(),
    photos: @caps_photos.MemoryPhotosDriver::new(),
    imageedit: @caps_imageedit.MemoryImageEditDriver::new(),
    analytics: @caps_analytics.MemoryAnalyticsDriver::new(),
    recent_docs: @caps_desktop_io.MemoryRecentDocsDriver::new(),
    companion: @caps_companion.MemoryCompanionDriver::new(),
    kv_storage: None,
    secret_store: None,
    net_io: None,
    file_panel: None,
    file_panel_factory: None,
    service_state: ServiceDispatchState::new(wake=core.wake_fn),
  }
}

///|
/// Resolve the configured `KvStorageDriver`, if any.
pub fn NativeCapBundle::kv_driver(self : NativeCapBundle) -> &KvStorageDriver? {
  self.kv_storage
}

///|
/// Resolve the configured `SecretStoreDriver`, if any.
pub fn NativeCapBundle::secret_driver(
  self : NativeCapBundle,
) -> &SecretStoreDriver? {
  self.secret_store
}

///|
/// Resolve the configured `NetIoDriver`, if any.
pub fn NativeCapBundle::net_io_driver(self : NativeCapBundle) -> &NetIoDriver? {
  self.net_io
}

///|
/// Resolve the configured `FilePanelDriver`, if any.
pub fn NativeCapBundle::file_panel_driver(
  self : NativeCapBundle,
) -> &FilePanelDriver? {
  self.file_panel
}

///|
pub fn NativeCapBundle::camera_host(
  self : NativeCapBundle,
) -> @caps_camera.CameraHost {
  @caps_camera.CameraHost::new_dyn(self.camera)
}

///|
pub fn NativeCapBundle::biometrics_host(
  self : NativeCapBundle,
) -> @caps_biometrics.BiometricsHost {
  @caps_biometrics.BiometricsHost::new_dyn(self.biometrics)
}

///|
pub fn NativeCapBundle::haptics_host(
  self : NativeCapBundle,
) -> @caps_haptics.HapticsHost {
  @caps_haptics.HapticsHost::new_dyn(self.haptics)
}

///|
pub fn NativeCapBundle::share_host(
  self : NativeCapBundle,
) -> @caps_share.ShareHost {
  @caps_share.ShareHost::new_dyn(self.share)
}

///|
pub fn NativeCapBundle::process_host(
  self : NativeCapBundle,
) -> @caps_process.ProcessHost {
  @caps_process.ProcessHost::new_dyn(self.process)
}

///|
pub fn NativeCapBundle::netproxy_resolver(
  self : NativeCapBundle,
) -> @caps_netproxy.NetProxyResolver {
  @caps_netproxy.NetProxyResolver::new_dyn(self.netproxy)
}

///|
pub fn NativeCapBundle::discovery_host(
  self : NativeCapBundle,
) -> @caps_discovery.DiscoveryHost {
  @caps_discovery.DiscoveryHost::new_dyn(self.discovery)
}

///|
pub fn NativeCapBundle::permission_flow(
  self : NativeCapBundle,
  app_name~ : String = "App",
) -> @caps_permissions.PermissionFlow {
  @caps_permissions.PermissionFlow::new_dyn(app_name, self.permissions)
}

///|
pub fn NativeCapBundle::sensor_host(
  self : NativeCapBundle,
) -> @caps_sensors.SensorHost {
  @caps_sensors.SensorHost::new_dyn(self.sensors)
}

///|
pub fn NativeCapBundle::eyedropper_host(
  self : NativeCapBundle,
) -> @caps_desktop_io.EyedropperHost {
  @caps_desktop_io.EyedropperHost::new_dyn(self.eyedropper)
}

///|
pub fn NativeCapBundle::updater_host(
  self : NativeCapBundle,
) -> @caps_updater.UpdaterHost {
  @caps_updater.UpdaterHost::new_dyn(self.updater)
}

///|
pub fn NativeCapBundle::iap_host(self : NativeCapBundle) -> @caps_iap.IapHost {
  @caps_iap.IapHost::new_dyn(self.iap)
}

///|
pub fn NativeCapBundle::push_host(
  self : NativeCapBundle,
) -> @caps_push.PushHost {
  @caps_push.PushHost::new_dyn(self.push)
}

///|
pub fn NativeCapBundle::location_host(
  self : NativeCapBundle,
) -> @caps_location.LocationHost {
  @caps_location.LocationHost::new_dyn(self.location)
}

///|
pub fn NativeCapBundle::auth_host(
  self : NativeCapBundle,
) -> @caps_auth.AuthHost {
  @caps_auth.AuthHost::new_dyn(self.auth)
}

///|
pub fn NativeCapBundle::ble_host(
  self : NativeCapBundle,
) -> @caps_bluetooth.BleHost {
  @caps_bluetooth.BleHost::new_dyn(self.bluetooth)
}

///|
pub fn NativeCapBundle::nfc_host(self : NativeCapBundle) -> @caps_nfc.NfcHost {
  @caps_nfc.NfcHost::new_dyn(self.nfc)
}

///|
pub fn NativeCapBundle::power_host(
  self : NativeCapBundle,
) -> @caps_power.PowerHost {
  @caps_power.PowerHost::new_dyn(self.power)
}

///|
pub fn NativeCapBundle::background_host(
  self : NativeCapBundle,
) -> @caps_background.BackgroundHost {
  @caps_background.BackgroundHost::new_dyn(self.background)
}

///|
pub fn NativeCapBundle::speech_host(
  self : NativeCapBundle,
) -> @caps_speech.SpeechHost {
  @caps_speech.SpeechHost::new_dyn(self.speech)
}

///|
pub fn NativeCapBundle::now_playing_host(
  self : NativeCapBundle,
) -> @caps_now_playing.NowPlayingHost {
  @caps_now_playing.NowPlayingHost::new_dyn(self.now_playing)
}

///|
pub fn NativeCapBundle::vision_host(
  self : NativeCapBundle,
) -> @caps_vision.VisionHost {
  @caps_vision.VisionHost::new_dyn(self.vision)
}

///|
pub fn NativeCapBundle::gamepad_host(
  self : NativeCapBundle,
) -> @caps_gamepad.GamepadHost {
  @caps_gamepad.GamepadHost::new_dyn(self.gamepad)
}

///|
pub fn NativeCapBundle::cloud_sync_host(
  self : NativeCapBundle,
) -> @caps_cloud_sync.CloudSyncHost {
  @caps_cloud_sync.CloudSyncHost::new_dyn(self.cloud_sync)
}

///|
pub fn NativeCapBundle::diagnostics_host(
  self : NativeCapBundle,
) -> @caps_diagnostics.DiagnosticsHost {
  @caps_diagnostics.DiagnosticsHost::new_dyn(self.diagnostics)
}

///|
pub fn NativeCapBundle::compliance_host(
  self : NativeCapBundle,
) -> @caps_compliance.ComplianceHost {
  @caps_compliance.ComplianceHost::new_dyn(self.compliance)
}

///|
pub fn NativeCapBundle::extensions_host(
  self : NativeCapBundle,
) -> @caps_extensions.ExtensionsHost {
  @caps_extensions.ExtensionsHost::new_dyn(self.extensions)
}

///|
pub fn NativeCapBundle::recorder_host(
  self : NativeCapBundle,
) -> @caps_recorder.RecorderHost {
  @caps_recorder.RecorderHost::new_dyn(self.recorder)
}

///|
pub fn NativeCapBundle::launcher_host(
  self : NativeCapBundle,
) -> @caps_desktop_io.LauncherHost {
  @caps_desktop_io.LauncherHost::new_dyn(self.launcher)
}

///|
pub fn NativeCapBundle::pim_host(self : NativeCapBundle) -> @caps_pim.PimHost {
  @caps_pim.PimHost::new_dyn(self.pim)
}

///|
pub fn NativeCapBundle::health_host(
  self : NativeCapBundle,
) -> @caps_health.HealthHost {
  @caps_health.HealthHost::new_dyn(self.health)
}

///|
pub fn NativeCapBundle::device_host(
  self : NativeCapBundle,
) -> @caps_device.DeviceHost {
  @caps_device.DeviceHost::new_dyn(self.device)
}

///|
pub fn NativeCapBundle::print_pdf_host(
  self : NativeCapBundle,
) -> @caps_print_pdf.PrintPdfHost[&@caps_print_pdf.PrintPdfDriver] {
  @caps_print_pdf.PrintPdfHost::new(self.print_pdf)
}

///|
pub fn NativeCapBundle::gameservices_host(
  self : NativeCapBundle,
) -> @caps_gameservices.GameServicesHost {
  @caps_gameservices.GameServicesHost::new_dyn(self.gameservices)
}

///|
pub fn NativeCapBundle::webrtc_host(
  self : NativeCapBundle,
) -> @caps_webrtc.WebRtcHost {
  @caps_webrtc.WebRtcHost::new_dyn(self.webrtc)
}

///|
pub fn NativeCapBundle::maps_host(
  self : NativeCapBundle,
) -> @caps_maps.MapsHost {
  @caps_maps.MapsHost::new_dyn(self.maps)
}

///|
pub fn NativeCapBundle::photos_host(
  self : NativeCapBundle,
) -> @caps_photos.PhotosHost {
  @caps_photos.PhotosHost::new_dyn(self.photos)
}

///|
pub fn NativeCapBundle::imageedit_host(
  self : NativeCapBundle,
) -> @caps_imageedit.ImageEditHost {
  @caps_imageedit.ImageEditHost::new_dyn(self.imageedit)
}

///|
pub fn NativeCapBundle::analytics_host(
  self : NativeCapBundle,
) -> @caps_analytics.AnalyticsHost {
  @caps_analytics.AnalyticsHost::new_dyn(self.analytics)
}

///|
pub fn NativeCapBundle::recent_docs_host(
  self : NativeCapBundle,
) -> @caps_desktop_io.RecentDocsHost {
  @caps_desktop_io.RecentDocsHost::new_dyn(self.recent_docs)
}

///|
pub fn NativeCapBundle::companion_host(
  self : NativeCapBundle,
) -> @caps_companion.CompanionHost {
  @caps_companion.CompanionHost::new_dyn(self.companion)
}
