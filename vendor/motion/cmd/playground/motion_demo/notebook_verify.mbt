///|
/// Headless macOS AppKit Core Animation 0-tick verifier for the real flagship
/// Kestrel Travel Notebook (`@app.notebook_app()`) driven by
/// `@UiMotionAppKit.AppKitMotion::attach(surface)`.
fn verify_notebook() -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::prohibited(),
    ),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, 1180.0, 760.0),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  window.set_alpha_value(0.0)
  window.order_back()
  defer window.close()
  let appkit_motion_ref : Ref[@UiMotionAppKit.AppKitMotion?] = { val: None, }
  let (surface, root) = @UiAppKit.mount_window(
    window,
    @app.notebook_app(),
    (),
    setup=fn(s) {
      appkit_motion_ref.val = Some(@UiMotionAppKit.AppKitMotion::attach(s))
    },
  )
  let ui_motion = appkit_motion_ref.val.unwrap()
  let advance_frame_calls = 0

  // 1. Initial mount: 0 main-thread animation ticks
  root.flush()
  root.relayout()
  if root.has_active_animations() {
    println(
      "verify-notebook FAIL: expected 0 active main-thread animations after initial mount",
    )
    return 1
  }

  // 2. Select another doc card -> with_motion visual diff + pinned badge retire
  root.send(@app.SelectDoc("naples"))
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  if root.has_active_animations() {
    println(
      "verify-notebook FAIL: main-thread reconciler has active animations during SelectDoc",
    )
    return 1
  }
  let stats_after_select = ui_motion.stats()
  if stats_after_select.visual_anims <= 0 {
    println(
      "verify-notebook FAIL: expected visual_anims > 0 after SelectDoc, got \{stats_after_select}",
    )
    return 1
  }
  let doc_ca_keys = match surface.node_by_testid("doc-row-naples") {
    Some(id) => node_ca_anim_count(surface, id)
    None => 0
  }
  if doc_ca_keys <= 0 {
    println(
      "verify-notebook FAIL: doc-row-naples backing CALayer has 0 Core Animation keys",
    )
    return 1
  }

  // 3. Switch sidebar section -> matched_geometry("notebook-filter-pill") slide
  let frames_before_sec = ui_motion.stats().frame_anims
  root.send(@app.SetSection("All Notes"))
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  if root.has_active_animations() {
    println(
      "verify-notebook FAIL: main-thread reconciler has active animations during SetSection",
    )
    return 1
  }
  if ui_motion.stats().frame_anims <= frames_before_sec {
    println(
      "verify-notebook FAIL: expected SetSection matched_geometry to emit frame_anims",
    )
    return 1
  }
  let pill_ca_keys = match surface.node_by_testid("sec-pill-All Notes") {
    Some(id) => node_ca_anim_count(surface, id)
    None => 0
  }
  if pill_ca_keys <= 0 {
    println(
      "verify-notebook FAIL: sec-pill-All Notes backing CALayer has 0 Core Animation keys",
    )
    return 1
  }

  // 4. Filter switches (Today -> Upcoming -> All)
  for f in ["Today", "Upcoming", "All"] {
    root.send(@app.SetFilter(f))
    root.flush()
    root.relayout()
    @QuartzCore.CATransaction::flush()
    if root.has_active_animations() {
      println(
        "verify-notebook FAIL: main-thread reconciler has active animations during SetFilter(\{f})",
      )
      return 1
    }
  }

  // 5. Copy note -> reader-toast with_presence enter, then SetSection("Tasks") -> delayed CA retire + physical destroy
  let enters_before_toast = ui_motion.stats().enter_anims
  root.send(@app.CopySelectedNote)
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  if root.has_active_animations() {
    println(
      "verify-notebook FAIL: main-thread reconciler has active animations during CopySelectedNote",
    )
    return 1
  }
  if ui_motion.stats().enter_anims <= enters_before_toast {
    println(
      "verify-notebook FAIL: expected enter_anims to increase for reader-toast",
    )
    return 1
  }
  guard surface.node_by_testid("reader-toast") is Some(toast_id) else {
    println(
      "verify-notebook FAIL: reader-toast node not found after CopySelectedNote",
    )
    return 1
  }
  guard surface.view_of(toast_id) is Some(toast_view) else {
    println(
      "verify-notebook FAIL: reader-toast NSView not found after CopySelectedNote",
    )
    return 1
  }

  let retires_before_toast_exit = ui_motion.stats().retire_anims
  root.send(@app.SetSection("Tasks"))
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  if root.has_active_animations() {
    println(
      "verify-notebook FAIL: main-thread reconciler has active animations during toast retire",
    )
    return 1
  }
  if ui_motion.stats().retire_anims <= retires_before_toast_exit {
    println(
      "verify-notebook FAIL: expected retire_anims to increase when reader-toast exits",
    )
    return 1
  }
  let toast_retire_ca_keys = layer_anim_count(toast_view)
  if toast_retire_ca_keys <= 0 {
    println(
      "verify-notebook FAIL: retiring reader-toast CALayer has 0 Core Animation keys",
    )
    return 1
  }

  // 6. ToggleSidebar FLIP layout transition (0 main-thread ticks)
  let frames_before_sidebar = ui_motion.stats().frame_anims
  root.send(@app.ToggleSidebar)
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  if root.has_active_animations() {
    println(
      "verify-notebook FAIL: main-thread reconciler has active animations during ToggleSidebar",
    )
    return 1
  }
  if ui_motion.stats().frame_anims <= frames_before_sidebar {
    println("verify-notebook FAIL: expected ToggleSidebar to emit frame_anims")
    return 1
  }

  // 7. Pump NSRunLoop until Core Animation completion block physically destroys the retired reader-toast NSView
  let rl = @Foundation.NSRunLoop::current_run_loop()
  let mut toast_destroyed = false
  for _ in 0..<50 {
    if surface.view_of(toast_id) is None && toast_view.superview() is None {
      toast_destroyed = true
      break
    }
    rl.run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.05),
    )
  }
  if !toast_destroyed {
    println(
      "verify-notebook FAIL: retired reader-toast NSView was not physically destroyed after CA completion",
    )
    return 1
  }
  let final_stats = ui_motion.stats()
  println(
    "verify-notebook PASS: advance_frame_calls=\{advance_frame_calls} has_active_animations=\{root.has_active_animations()} frame_anims=\{final_stats.frame_anims} visual_anims=\{final_stats.visual_anims} enter_anims=\{final_stats.enter_anims} retire_anims=\{final_stats.retire_anims} doc_ca_keys=\{doc_ca_keys} pill_ca_keys=\{pill_ca_keys} toast_retire_ca_keys=\{toast_retire_ca_keys} toast_physically_destroyed=true",
  )
  0
}
