/// - **Overlay**: host-facade — Headless test host over `@HostTesting.MockNativeHost`.

///|
pub using @HostTesting {
  type MockNativeHost,
  type MockGpuSurfaceEvent,
  type InputStep,
  type InputTape,
  type LayoutCacheDiff,
  type UiCraftAuditReport,
  type UiCraftFault,
  type UiCraftFaultKind,
  surface_slot,
  mock_surface_slot,
  assert_layout_cache_parity,
  assert_ui_craft,
  layout_cache_parity_diffs,
  light_audit,
  register_canvas_view,
  register_gpu_view,
  register_webview_view,
  register_video_view,
  register_default_plugins,
  scroll_faults,
  unnamed_press_faults,
  unseen_press_faults,
}

///|
/// Mount `comp` onto a fresh `@HostTesting.MockNativeHost` and return `(host, root)`.
pub fn[Props, Model, Msg] mount_root(
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  initial_url~ : String = "/",
  hydrated_state? : @json.Json,
  echo_controlled~ : Bool = false,
  viewport_w~ : Double = 1280.0,
  viewport_h~ : Double = 820.0,
  scale~ : Double = 1.0,
  titlebar_safe_left~ : Double = 0.0,
  setup_session? : (@HostTesting.MockNativeHost, @UiHost.UiHostSession[Int32]) -> Unit,
) -> (
  @HostTesting.MockNativeHost,
  @UiNativeReconciler.MountedNativeRoot[Int32, Model, Msg],
) {
  let host = @HostTesting.MockNativeHost::new(
    echo_controlled~,
    viewport_w~,
    viewport_h~,
    scale~,
    titlebar_safe_left~,
  )
  let root = @UiNativeReconciler.mount_root_host(
    host.host_ops(),
    comp,
    props,
    initial_url~,
    hydrated_state?,
    setup_session?=setup_session.map(fn(cb) { fn(sess) { cb(host, sess) } }),
  )
  (host, root)
}
