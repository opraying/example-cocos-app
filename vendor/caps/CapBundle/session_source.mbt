///|
priv struct CoreHooksKvAdapter {
  core : CoreCapHooks
  keys : Map[String, Bool]
}

///|
impl KvStorageDriver for CoreHooksKvAdapter with fn kv_get(self, k) {
  (self.core.kv_get)(k)
}

///|
impl KvStorageDriver for CoreHooksKvAdapter with fn kv_set(self, k, v) {
  self.keys[k] = true
  (self.core.kv_set)(k, v)
}

///|
impl KvStorageDriver for CoreHooksKvAdapter with fn kv_remove(self, k) {
  self.keys.remove(k)
  (self.core.kv_remove)(k)
}

///|
impl KvStorageDriver for CoreHooksKvAdapter with fn kv_clear(self) {
  let all : Array[String] = []
  self.keys.each(fn(k, _) { all.push(k) })
  for k in all {
    (self.core.kv_remove)(k)
  }
  self.keys.clear()
  self.core.kv_quota_bytes.val = None
}

///|
fn is_ecosystem_service_allowed(
  allowlist : Array[String],
  srv : String,
) -> Bool {
  allowlist.contains(srv) ||
  allowlist.contains("ecosystem." + srv) ||
  allowlist.contains("ecosystem.*")
}

///|
impl KvStorageDriver for CoreHooksKvAdapter with fn kv_keys(self) {
  let out : Array[String] = []
  self.keys.each(fn(k, _) { out.push(k) })
  out.sort()
  out
}

///|
pub impl @CapSession.CapSessionSource for NativeCapBundle with fn mount_into(
  self,
  session,
) {
  let scope = session.scope()
  let prefix = scope.prefix()
  let get_app_id = fn() { session.effective_app_id() }
  session.mount(
    @CapSession.tray_slot,
    @caps_tray.tray_cap_mount(driver=Some(self.tray), prefix~),
  )
  session.mount(
    @CapSession.hotkeys_slot,
    @caps_hotkeys.hotkeys_cap_mount(driver=Some(self.hotkeys), prefix~),
  )
  session.mount(
    @CapSession.app_links_slot,
    @caps_app_links.app_links_cap_mount(self.app_links),
  )
  session.mount(
    @CapSession.clipboard_slot,
    @caps_clipboard.clipboard_cap_mount(driver=Some(self.clipboard)),
  )
  session.mount(@CapSession.intl_slot, @caps_intl.intl_cap_mount())
  session.mount(
    @CapSession.dialog_slot,
    @caps_desktop_io.dialog_cap_mount(driver=Some(self.dialog)),
  )
  session.mount(
    @CapSession.notifications_slot,
    @caps_desktop_io.notifications_cap_mount(
      driver=Some(self.notification),
      prefix~,
    ),
  )
  session.mount(
    @CapSession.dnd_slot,
    @caps_desktop_io.dnd_cap_mount(self.dnd_host),
  )
  session.mount(
    @CapSession.crypto_slot,
    @caps_crypto.crypto_cap_mount(driver=Some(self.crypto)),
  )
  session.mount(
    @CapSession.window_slot,
    @caps_window.window_cap_mount(
      driver=Some(self.window_manager),
      get_hooks=fn() {
        session
        .primary_window()
        .map(fn(pw) -> @caps_window.WindowPrimaryHooks {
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
    @CapSession.db_slot,
    @caps_db.db_cap_mount(
      driver=Some(self.sqlite),
      data_dir=scope.data_dir,
      ensure_dir=scope.fs_disk.map(fn(ops) {
        fn(d) { ignore((ops.ensure_dir)(d)) }
      }),
    ),
  )
  session.mount(
    @CapSession.fs_slot,
    @sandbox.fs_cap_mount(
      data_dir=scope.data_dir,
      fs_root=scope.fs_root,
      fs_disk=scope.fs_disk,
    ),
  )
  session.mount(
    @CapSession.sys_slot,
    @CapSession.sys_cap_mount(
      sys_info=self.core.sys_info,
      env_var=self.core.env_var,
      monotonic_nanos=scope.monotonic_nanos,
      get_app_id~,
    ),
  )
  session.mount(
    @CapSession.locale_slot,
    @CapSession.locale_cap_mount(sys_info=self.core.sys_info, get_app_id~),
  )
  session.mount(
    @CapSession.device_slot,
    @CapSession.device_cap_mount(sys_info=self.core.sys_info, get_app_id~),
  )
  session.mount(
    @CapSession.audio_slot,
    @caps_audio.audio_cap_mount(
      graph_driver_factory=self.audio_factory,
      pcm_driver=Some(self.audio_pcm),
      permission_driver=Some(self.permissions),
    ),
  )
  let eff_kv : &KvStorageDriver = match self.kv_driver() {
    Some(d) => d
    None => ({ core: self.core, keys: Map([]), } : CoreHooksKvAdapter)
  }
  let origin_host = @CapSession.OriginCapHost::new(
    kv_driver=Some(eff_kv),
    get_app_id~,
    get_cpu_count=fn() {
      session.effective_cpu_count((self.core.sys_info)().cpu_count)
    },
    quota_bytes=self.core.kv_quota_bytes,
  )
  session.mount(
    @CapSession.origin_slot,
    @CapSession.origin_cap_mount(host=origin_host),
  )
  session.mount(
    @CapSession.defaults_slot,
    @CapSession.defaults_cap_mount(host=origin_host),
  )
  session.mount(
    @CapSession.secrets_slot,
    @CapSession.secrets_cap_mount(driver=self.secret_driver()),
  )
  session.mount(
    @CapSession.net_slot,
    @CapSession.net_cap_mount(driver=self.net_io_driver()),
  )
  session.mount(
    @CapSession.io_slot,
    @CapSession.io_cap_mount(driver=self.net_io_driver()),
  )
  if session.is_cap_allowed("files") {
    let fp_driver : &@CapSession.FilePanelDriver = match
      self.file_panel_factory {
      Some(make_fp) => make_fp(fn() { session.wake() })
      None =>
        match self.file_panel_driver() {
          Some(d) => d
          None =>
            @CapSession.DialogBackedFilePanel::new(
              self.dialog,
              disk?=scope.fs_disk,
              wake=fn() { session.wake() },
            )
        }
    }
    session.mount(
      @CapSession.files_slot,
      @CapSession.files_cap_mount(driver=Some(fp_driver)),
    )
  }
  let service_state = ServiceDispatchState::new(wake=fn() { session.wake() })
  let (eco_fallback, eco_names) : (
    ((String, String, String) -> String)?,
    Array[String],
  ) = match scope.allowed_caps {
    None =>
      (
        Some(fn(srv, op, payload) {
          self.dispatch_service_op_with_state(service_state, srv, op, payload)
        }),
        NativeCapBundle::service_names(),
      )
    Some(allowlist) => {
      let allowed = allowlist.copy()
      let names = NativeCapBundle::service_names().filter(fn(srv) {
        is_ecosystem_service_allowed(allowed, srv)
      })
      (
        Some(fn(srv, op, payload) {
          if (srv == "poll_result" || srv == "pollResult") &&
            !allowed.contains("ecosystem.*") {
            return @CapSession.ecosystem_error_json("permission_denied")
          }
          self.dispatch_service_op_with_state(
            service_state,
            srv,
            op,
            payload,
            allowlist=allowed,
          )
        }),
        names,
      )
    }
  }
  session.mount(
    @CapSession.ecosystem_slot,
    @CapSession.ecosystem_cap_mount(
      fallback=eco_fallback,
      fallback_names=eco_names,
    ),
  )
}

///|
pub impl @CapSession.CapSessionSource for NativeCapBundle with fn poll_tasks(
  self,
) {
  (self.core.poll_tasks)()
}

///|
pub impl @CapSession.CapSessionSource for NativeCapBundle with fn has_pending(
  self,
) {
  (self.core.has_pending)()
}
