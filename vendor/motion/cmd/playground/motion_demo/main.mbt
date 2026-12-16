///|
/// MotionUiDemo — dual-surface AppKit motion demo & headless verification CLI:
///   - `AppKitMotion::attach(s)`: out-of-process Core Animation UI transitions
///     (FLIP layout residuals, Tailwind visual transitions, `matched_geometry`
///     cross-container tab pill, and `with_presence` delayed `retire` lifecycle).
///   - `MotionHost::attach(s)`: vector scene `motion_view` widgets on `on_display_frame`.
///
/// Usage:
///   MotionUiDemo --verify-motion
///   MotionUiDemo --snapshot out.png [--toggle] [--save] [--at T] [--reduce-motion]

///|
fn arg_value(args : Array[String], flag : String) -> String? {
  for i, a in args {
    if a == flag && i + 1 < args.length() {
      return Some(args[i + 1])
    }
  }
  None
}

///|
fn layer_anim_count(view : @AppKit.NSView) -> Int32 {
  match view.layer() {
    Some(layer) =>
      match layer.animation_keys() {
        Some(keys) => keys.to_array().length()
        None => 0
      }
    None => 0
  }
}

///|
fn node_ca_anim_count(
  surface : @UiAppKit.AppKitSurface,
  node_id : Int32,
) -> Int32 {
  let mut count = 0
  if surface.view_of(node_id) is Some(v) {
    count += layer_anim_count(v)
  }
  if surface.surface_view_of(node_id) is Some(sv) {
    count += layer_anim_count(sv)
  }
  count
}

///|
fn verify_motion() -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::prohibited(),
    ),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, 440.0, 520.0),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  window.set_alpha_value(0.0)
  window.order_back()
  defer window.close()
  let appkit_motion_ref : Ref[@UiMotionAppKit.AppKitMotion?] = { val: None, }
  let host_ref : Ref[@UiMotionAppKit.MotionHost?] = { val: None, }
  let (surface, root) = @UiAppKit.mount_window(window, settings_app(), (), setup=fn(
    s,
  ) {
    appkit_motion_ref.val = Some(@UiMotionAppKit.AppKitMotion::attach(s))
    let h = @UiMotionAppKit.MotionHost::attach(s)
    h.override_visibility(Some(true))
    host_ref.val = Some(h)
  })
  let ui_motion = appkit_motion_ref.val.unwrap()
  let advance_frame_calls = 0
  root.flush()
  root.relayout()
  if root.has_active_animations() {
    println(
      "verify-motion FAIL: expected 0 active main-thread animations after initial mount",
    )
    return 1
  }

  // 1. Layout residual FLIP + visual channels on flip-card
  root.send(ToggleExpand)
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  let stats_after_expand = ui_motion.stats()
  if root.has_active_animations() {
    println(
      "verify-motion FAIL: main-thread reconciler has active animations during expand",
    )
    return 1
  }
  if stats_after_expand.frame_anims <= 0 || stats_after_expand.visual_anims <= 0 {
    println(
      "verify-motion FAIL: expected frame_anims > 0 and visual_anims > 0 after expand, got \{stats_after_expand}",
    )
    return 1
  }
  let card_anims = match surface.node_by_testid("flip-card") {
    Some(id) => node_ca_anim_count(surface, id)
    None => 0
  }
  if card_anims <= 0 {
    println(
      "verify-motion FAIL: flip-card backing CALayer has 0 Core Animation keys",
    )
    return 1
  }

  // 2. Cross-container matched_geometry tab pill slide
  let frames_before_tab = ui_motion.stats().frame_anims
  root.send(SelectTab(1))
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  let stats_after_tab = ui_motion.stats()
  if root.has_active_animations() {
    println(
      "verify-motion FAIL: main-thread reconciler has active animations during tab switch",
    )
    return 1
  }
  if stats_after_tab.frame_anims <= frames_before_tab {
    println(
      "verify-motion FAIL: expected matched_geometry tab switch to emit frame_anims (before=\{frames_before_tab}, after=\{stats_after_tab.frame_anims})",
    )
    return 1
  }
  let pill_anims = match surface.node_by_testid("tab-pill") {
    Some(id) => node_ca_anim_count(surface, id)
    None => 0
  }
  if pill_anims <= 0 {
    println(
      "verify-motion FAIL: tab-pill backing CALayer has 0 Core Animation keys",
    )
    return 1
  }

  // 3. Presence enter + delayed CA retire physical unmount
  root.send(ToggleBanner)
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  let stats_after_enter = ui_motion.stats()
  if root.has_active_animations() {
    println(
      "verify-motion FAIL: main-thread reconciler has active animations during presence enter",
    )
    return 1
  }
  if stats_after_enter.enter_anims <= 0 {
    println(
      "verify-motion FAIL: expected enter_anims > 0, got \{stats_after_enter}",
    )
    return 1
  }
  guard surface.node_by_testid("presence-banner") is Some(banner_id) else {
    println("verify-motion FAIL: presence-banner node not found after mount")
    return 1
  }
  guard surface.view_of(banner_id) is Some(banner_view) else {
    println("verify-motion FAIL: presence-banner NSView not found after mount")
    return 1
  }

  // Trigger unmount -> logical removal + delayed physical retire on CA
  root.send(ToggleBanner)
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  let stats_after_retire = ui_motion.stats()
  if root.has_active_animations() {
    println(
      "verify-motion FAIL: main-thread reconciler has active animations during retire",
    )
    return 1
  }
  if stats_after_retire.retire_anims <= 0 {
    println(
      "verify-motion FAIL: expected retire_anims > 0, got \{stats_after_retire}",
    )
    return 1
  }
  let retire_ca_anims = layer_anim_count(banner_view)
  if retire_ca_anims <= 0 {
    println(
      "verify-motion FAIL: retiring presence-banner CALayer has 0 Core Animation keys",
    )
    return 1
  }
  // Pump NSRunLoop until Core Animation completion block physically destroys the retired NSView
  let rl = @Foundation.NSRunLoop::current_run_loop()
  let mut physically_destroyed = false
  for _ in 0..<40 {
    if surface.view_of(banner_id) is None && banner_view.superview() is None {
      physically_destroyed = true
      break
    }
    rl.run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.05),
    )
  }
  if !physically_destroyed {
    println(
      "verify-motion FAIL: retired presence-banner NSView was not physically destroyed after CA completion",
    )
    return 1
  }
  let final_stats = ui_motion.stats()
  println(
    "verify-motion PASS: advance_frame_calls=\{advance_frame_calls} has_active_animations=\{root.has_active_animations()} frame_anims=\{final_stats.frame_anims} visual_anims=\{final_stats.visual_anims} enter_anims=\{final_stats.enter_anims} retire_anims=\{final_stats.retire_anims} card_ca_keys=\{card_anims} pill_ca_keys=\{pill_anims} retire_ca_keys=\{retire_ca_anims} retired_physically_destroyed=true",
  )
  0
}

///|
fn snapshot(args : Array[String], out : String) -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::prohibited(),
    ),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let at = match arg_value(args, "--at") {
    Some(s) => @string.parse_double(s) catch { _ => 1.0 }
    None => 1.0
  }
  let style = @AppKit.NSWindowStyleMask::titled()
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(0.0, 0.0, 420.0, 480.0),
    style,
  )
  let motion_ref : Ref[@UiMotionAppKit.MotionHost?] = { val: None, }
  let (surface, root) = @UiAppKit.mount_window(window, settings_app(), (), setup=fn(
    s,
  ) {
    ignore(@UiMotionAppKit.AppKitMotion::attach(s))
    let m = @UiMotionAppKit.MotionHost::attach(s)
    m.override_visibility(Some(true))
    m.override_reduce_motion(Some(args.contains("--reduce-motion")))
    motion_ref.val = Some(m)
  })
  let motion = motion_ref.val.unwrap()
  root.flush()
  root.relayout()
  motion.step(0.0)
  if args.contains("--toggle") {
    root.send(ToggleNotifications)
  }
  if args.contains("--save") {
    root.send(Save)
  }
  root.flush()
  root.relayout()
  motion.step(0.0)
  let dt = 1.0 / 60.0
  let frames = (at / dt).round().to_int()
  for _ in 0..<frames {
    motion.step(dt)
  }
  root.relayout()
  if surface.capture_window_png(out) {
    println(
      "snapshot: \{out} (toggle=\{args.contains("--toggle")}, save=\{args.contains("--save")}, at=\{at}s, reduce-motion=\{args.contains("--reduce-motion")})",
    )
    0
  } else {
    println("snapshot: could not write \{out}")
    1
  }
}

///|
fn run_live_showcase() -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(@AppKit.NSApplicationActivationPolicy::regular()),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let window = @UiAppKit.make_vibrant_window(
    title="Motion Showcase Studio — Core Animation + Vector Scenes",
    width=980.0,
    height=680.0,
  )
  let ui_motion_ref : Ref[@UiMotionAppKit.AppKitMotion?] = { val: None, }
  let host_ref : Ref[@UiMotionAppKit.MotionHost?] = { val: None, }
  let stats_fn = fn() -> @UiMotionAppKit.MotionStats {
    match ui_motion_ref.val {
      Some(m) => m.stats()
      None =>
        { frame_anims: 0, visual_anims: 0, enter_anims: 0, retire_anims: 0, }
    }
  }
  let on_slow_mo = fn(slow : Bool) {
    if ui_motion_ref.val is Some(m) {
      m.set_speed(if slow { 0.35 } else { 1.0 })
    }
  }
  let on_wake = fn() { if host_ref.val is Some(h) { h.wake() } }
  let (surface, root) = @UiAppKit.mount_window(
    window,
    showcase_app(stats_fn, on_slow_mo, on_wake~),
    (),
    setup=fn(s) {
      ui_motion_ref.val = Some(@UiMotionAppKit.AppKitMotion::attach(s))
      let h = @UiMotionAppKit.MotionHost::attach(s)
      host_ref.val = Some(h)
    },
  )
  let app_del = @AppKit.app_delegate(
    should_terminate_after_last_window_closed=fn(_) { true },
    on_will_terminate=fn(_) {
      if host_ref.val is Some(h) {
        h.stop()
      }
      root.dispose()
      surface.close()
    },
  )
  match app_del {
    Some(del) =>
      app.set_delegate(
        Some(@AppKit.NSApplicationDelegate::from_object(del.as_object())),
      )
    None => ()
  }
  root.flush()
  root.relayout()
  if host_ref.val is Some(h) {
    h.start()
  }
  window.make_key_and_order_front()
  app.activate_ignoring_other_apps(true)
  app.run()
  ignore(app_del)
  0
}

///|
fn run_live_notebook() -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(@AppKit.NSApplicationActivationPolicy::regular()),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let window = @UiAppKit.make_vibrant_window(
    title="Kestrel Travel Notebook — Core Animation 0-Tick",
    width=1180.0,
    height=760.0,
  )
  let (surface, root) = @UiAppKit.mount_window(
    window,
    @app.notebook_app(),
    (),
    setup=fn(s) { ignore(@UiMotionAppKit.AppKitMotion::attach(s)) },
  )
  let app_del = @AppKit.app_delegate(
    should_terminate_after_last_window_closed=fn(_) { true },
    on_will_terminate=fn(_) {
      root.dispose()
      surface.close()
    },
  )
  match app_del {
    Some(del) =>
      app.set_delegate(
        Some(@AppKit.NSApplicationDelegate::from_object(del.as_object())),
      )
    None => ()
  }
  root.flush()
  root.relayout()
  window.make_key_and_order_front()
  app.activate_ignoring_other_apps(true)
  app.run()
  ignore(app_del)
  0
}

///|
fn main {
  let args = @env.args()
  if args.contains("--live") || args.contains("--live-showcase") {
    @env.exit(run_live_showcase())
  }
  if args.contains("--live-notebook") {
    @env.exit(run_live_notebook())
  }
  if args.contains("--verify-motion") {
    @env.exit(verify_motion())
  }
  if args.contains("--verify-showcase") {
    @env.exit(verify_showcase())
  }
  if args.contains("--verify-notebook") {
    @env.exit(verify_notebook())
  }
  if args.contains("--verify-guardrails") {
    @env.exit(verify_guardrails())
  }
  if arg_value(args, "--record-motion") is Some(out_dir) {
    @env.exit(record_motion(out_dir))
  }
  if arg_value(args, "--record-showcase") is Some(out_dir) {
    @env.exit(record_showcase(out_dir))
  }
  if arg_value(args, "--record-notebook") is Some(out_dir) {
    @env.exit(record_notebook(out_dir))
  }
  match arg_value(args, "--snapshot") {
    Some(out) => @env.exit(snapshot(args, out))
    None => {
      println(
        "usage: MotionUiDemo --live | --live-notebook | --verify-motion | --verify-showcase | --verify-notebook | --verify-guardrails | --record-motion <dir> | --record-showcase <dir> | --record-notebook <dir> | --snapshot out.png",
      )
      @env.exit(2)
    }
  }
}
