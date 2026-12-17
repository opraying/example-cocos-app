///|
/// Pluggable capability source powering `CapSession::new`, inverting the
/// `CapSession -> NativeCapBundle` dependency so lean/custom apps need not
/// compile or allocate a full OS bundle.
pub(open) trait CapSessionSource {
  fn mount_into(Self, CapSession) -> Unit
  fn poll_tasks(Self) -> Unit
  fn has_pending(Self) -> Bool
}

///|
/// Empty `CapSessionSource` mounting zero built-in capabilities (`CapSession::empty`).
pub struct EmptyCapSource(Unit)

///|
pub fn EmptyCapSource::new() -> EmptyCapSource {
  EmptyCapSource(())
}

///|
pub impl CapSessionSource for EmptyCapSource with fn mount_into(_self, _session) {
  ()
}

///|
pub impl CapSessionSource for EmptyCapSource with fn poll_tasks(_self) {
  ()
}

///|
pub impl CapSessionSource for EmptyCapSource with fn has_pending(_self) {
  false
}

///|
/// Self-contained in-memory `CapSessionSource` mounting the standard 23
/// namespaces without depending on `@CapBundle.NativeCapBundle`.
/// Note: `ecosystem` starts empty and `audio` mounts without a permission driver.
pub struct MemoryCapSource {
  priv platform : String
}

///|
pub fn MemoryCapSource::new(platform~ : String = "memory") -> MemoryCapSource {
  { platform, }
}

///|
pub impl CapSessionSource for MemoryCapSource with fn mount_into(self, session) {
  let prefix = session.scope().prefix()
  let get_app_id = fn() { session.effective_app_id() }
  let sys_info = fn() -> AppSysInfo {
    {
      platform: self.platform,
      arch: "arm64",
      hostname: "localhost",
      locale: "en-US",
      os_version: "",
      cpu_count: 1,
    }
  }
  let env_var = fn(name) { @env.get_env_var(name) }
  session.mount(
    tray_slot,
    @Tray.tray_cap_mount(driver=Some(@Tray.MemoryTrayDriver::new()), prefix~),
  )
  session.mount(
    hotkeys_slot,
    @Hotkeys.hotkeys_cap_mount(
      driver=Some(@Hotkeys.MemoryHotkeyDriver::new()),
      prefix~,
    ),
  )
  session.mount(
    app_links_slot,
    @AppLinks.app_links_cap_mount(@AppLinks.DeepLinkHost::new()),
  )
  session.mount(
    clipboard_slot,
    @Clipboard.clipboard_cap_mount(
      driver=Some(@Clipboard.MemoryClipboardDriver::new()),
    ),
  )
  session.mount(intl_slot, @Intl.intl_cap_mount())
  let dialog_driver = @DesktopIo.MemoryDialogDriver::new()
  session.mount(
    dialog_slot,
    @DesktopIo.dialog_cap_mount(driver=Some(dialog_driver)),
  )
  session.mount(
    notifications_slot,
    @DesktopIo.notifications_cap_mount(
      driver=Some(@DesktopIo.MemoryNotificationDriver::new()),
      prefix~,
    ),
  )
  session.mount(dnd_slot, @DesktopIo.dnd_cap_mount(@DesktopIo.DndHost::new()))
  session.mount(
    crypto_slot,
    @Crypto.crypto_cap_mount(driver=Some(@Crypto.MemoryCryptoDriver::new())),
  )
  session.mount(
    window_slot,
    @Window.window_cap_mount(
      driver=Some(
        @Window.MemoryWindowManager::single_display(800.0, 600.0, 1.0),
      ),
      get_hooks=fn() {
        session
        .primary_window()
        .map(fn(pw) -> @Window.WindowPrimaryHooks {
          {
            title: pw.title,
            chrome: pw.chrome,
            set_title: pw.set_title,
            resize: pw.resize,
            minimize: pw.minimize,
            toggle_maximize: pw.toggle_maximize,
            start_drag: pw.start_drag,
            close: pw.close,
            configure_chrome: pw.configure_chrome,
            dimensions: pw.dimensions,
          }
        })
      },
      fallback_dimensions=fn() { session.effective_fallback_dimensions() },
    ),
  )
  session.mount(
    db_slot,
    @Db.db_cap_mount(
      driver=Some(@Db.MemorySqliteDriver::new()),
      data_dir=session.scope().data_dir,
      ensure_dir=session.scope().fs_disk.map(fn(ops) {
        fn(d) { ignore((ops.ensure_dir)(d)) }
      }),
    ),
  )
  session.mount(
    fs_slot,
    @Fs.fs_cap_mount(
      data_dir=session.scope().data_dir,
      fs_root=session.scope().fs_root,
      fs_disk=session.scope().fs_disk,
    ),
  )
  session.mount(
    sys_slot,
    sys_cap_mount(
      sys_info~,
      env_var~,
      monotonic_nanos=session.scope().monotonic_nanos,
      get_app_id~,
    ),
  )
  session.mount(locale_slot, locale_cap_mount(sys_info~, get_app_id~))
  session.mount(device_slot, device_cap_mount(sys_info~, get_app_id~))
  session.mount(audio_slot, @Audio.audio_cap_mount())
  let origin_host = OriginCapHost::new(
    kv_driver=Some((MemoryKvStorageDriver::new() : &KvStorageDriver)),
    get_app_id~,
    get_cpu_count=fn() { session.effective_cpu_count(1) },
  )
  session.mount(origin_slot, origin_cap_mount(host=origin_host))
  session.mount(defaults_slot, defaults_cap_mount(host=origin_host))
  session.mount(
    secrets_slot,
    secrets_cap_mount(
      driver=Some((MemorySecretStoreDriver::new() : &SecretStoreDriver)),
    ),
  )
  session.mount(net_slot, net_cap_mount())
  session.mount(io_slot, io_cap_mount())
  session.mount(
    files_slot,
    files_cap_mount(
      driver=Some(
        DialogBackedFilePanel::new(
          dialog_driver,
          disk?=session.scope().fs_disk,
          wake=fn() { session.wake() },
        ),
      ),
    ),
  )
  session.mount(ecosystem_slot, ecosystem_cap_mount())
}

///|
pub impl CapSessionSource for MemoryCapSource with fn poll_tasks(_self) {
  ()
}

///|
pub impl CapSessionSource for MemoryCapSource with fn has_pending(_self) {
  false
}
