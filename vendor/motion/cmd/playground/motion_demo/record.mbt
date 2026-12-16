///|
/// Frozen-clock Core Animation `presentation_layer` 30fps frame recorder for
/// `MotionUiDemo` (`--record-motion`) and `Kestrel Travel Notebook`
/// (`--record-notebook`).

///|
let record_clock_base : Double = 1000.0

///|
fn pad4(n : Int32) -> String {
  if n < 10 {
    "000\{n}"
  } else if n < 100 {
    "00\{n}"
  } else if n < 1000 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn freeze_layer_at(layer : @QuartzCore.CALayer, t : Double) -> Unit {
  let timing = layer.as_camediatiming()
  timing.set_speed(0.0)
  timing.set_begin_time(0.0)
  timing.set_time_offset(record_clock_base + t)
}

///|
fn presentation_rect_in_root(
  surface : @UiAppKit.AppKitSurface,
  root_layer : @QuartzCore.CALayer,
  testid : String,
) -> (Double, Double, Double, Double)? {
  guard surface.node_by_testid(testid) is Some(id) else { return None }
  guard surface.view_of(id) is Some(view) else { return None }
  guard view.layer() is Some(layer) else { return None }
  let pres = match layer.presentation_layer() {
    Some(p) => p
    None => layer
  }
  let root_pres = match root_layer.presentation_layer() {
    Some(rp) => rp
    None => root_layer
  }
  let r = pres.convert_rect_to_layer(pres.bounds(), l=root_pres)
  Some((r.origin.x, r.origin.y, r.size.width, r.size.height))
}

///|
fn render_presentation_frame(
  window : @AppKit.NSWindow,
  root_layer : @QuartzCore.CALayer,
  width : Double,
  height : Double,
  scale : Double,
  out_path : String?,
) -> Bytes? {
  window.display_if_needed()
  @QuartzCore.CATransaction::flush()
  let drawn = match root_layer.presentation_layer() {
    Some(p) => p
    None => root_layer
  }
  let w = (width * scale).ceil().to_int()
  let h = (height * scale).ceil().to_int()
  let pixels = Bytes::make(w * h * 4, b'\x00')
  let space = @CoreGraphics.cg_color_space_create_device_rgb()
  let info : @Objc2Runtime.Bitflags[@CoreGraphics.CGBitmapInfo] = @Objc2Runtime.Bitflags::from_bits(
    @CoreGraphics.kCGImageAlphaPremultipliedLast.to_int64(),
  )
  let made = match space {
    Some(cs) =>
      cs.with_raw(cs => {
        @CoreGraphics.cg_bitmap_context_create(
          pixels,
          w.to_uint64(),
          h.to_uint64(),
          8UL,
          (w * 4).to_uint64(),
          Some(cs),
          info,
        )
      })
    None => None
  }
  guard made is Some(context) else { return None }
  let ok = context.with_raw(ctx => {
    // Opaque light backdrop (#F5F5F7) to avoid transparent/black background artifacts.
    @CoreGraphics.cg_context_set_rgb_fill_color(
      Some(ctx),
      0.9608,
      0.9608,
      0.9686,
      1.0,
    )
    @CoreGraphics.cg_context_fill_rect(
      Some(ctx),
      @CoreFoundation.CGRect::new(0.0, 0.0, w.to_double(), h.to_double()),
    )
    if root_layer.is_geometry_flipped() {
      @CoreGraphics.cg_context_translate_ctm(Some(ctx), 0.0, h.to_double())
      @CoreGraphics.cg_context_scale_ctm(Some(ctx), scale, -scale)
    } else {
      @CoreGraphics.cg_context_scale_ctm(Some(ctx), scale, scale)
    }
    drawn.render_in_context(ctx)
    match out_path {
      Some(path) =>
        match @CoreGraphics.cg_bitmap_context_create_image(Some(ctx)) {
          Some(image) =>
            image.with_raw(img => {
              let rep = @AppKit.NSBitmapImageRep::new_with_cg_image(img)
              match
                rep.representation_using_type(
                  @AppKit.NSBitmapImageFileType::png(),
                  properties=@Foundation.NSDictionary::new(),
                ) {
                Some(data) =>
                  data.write_to_url_atomically(
                    @Foundation.NSURL::file_url_with_path(path),
                    true,
                  )
                None => false
              }
            })
          None => false
        }
      None => true
    }
  })
  if ok {
    Some(pixels)
  } else {
    None
  }
}

///|
fn render_presentation_png(
  window : @AppKit.NSWindow,
  root_layer : @QuartzCore.CALayer,
  width : Double,
  height : Double,
  scale : Double,
  out_path : String,
) -> Bool {
  render_presentation_frame(
    window,
    root_layer,
    width,
    height,
    scale,
    Some(out_path),
  )
  is Some(_)
}

///|
fn record_motion(out_dir : String) -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::accessory(),
    ),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let width = 460.0
  let height = 540.0
  let scale = 2.0
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, width, height),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  window.set_alpha_value(0.0)
  window.order_back()
  defer window.close()
  let ui_motion_ref : Ref[@UiMotionAppKit.AppKitMotion?] = { val: None, }
  let host_ref : Ref[@UiMotionAppKit.MotionHost?] = { val: None, }
  let (surface, root) = @UiAppKit.mount_window(window, settings_app(), (), setup=fn(
    s,
  ) {
    ui_motion_ref.val = Some(
      @UiMotionAppKit.AppKitMotion::attach(s, clock_origin=record_clock_base),
    )
    let h = @UiMotionAppKit.MotionHost::attach(s)
    h.override_visibility(Some(true))
    host_ref.val = Some(h)
  })
  let ui_motion = ui_motion_ref.val.unwrap()
  let motion_host = host_ref.val.unwrap()
  guard surface.root_nsview().ensure_layer() is Some(root_layer) else {
    println("record-motion FAIL: root NSView has no CALayer")
    return 1
  }
  root.flush()
  root.relayout()
  motion_host.step(0.0)
  freeze_layer_at(root_layer, 0.0)
  window.display_if_needed()
  @QuartzCore.CATransaction::flush()

  let events : Array[(Double, Msg)] = [
    (0.20, ToggleExpand),
    (0.75, SelectTab(1)),
    (1.15, SelectTab(2)),
    (1.50, ToggleBanner),
    (1.90, ToggleBanner),
  ]
  let keyframes : Map[Int32, String] = Map([
    (0, "\{out_dir}/kf_01_initial.png"),
    (18, "\{out_dir}/kf_02_expand_mid.png"),
    (52, "\{out_dir}/kf_03_tab1_mid.png"),
    (76, "\{out_dir}/kf_04_tab2_mid.png"),
    (96, "\{out_dir}/kf_05_banner_enter_mid.png"),
    (144, "\{out_dir}/kf_06_settled.png"),
  ])
  let fps = 60.0
  let total_frames = 145
  let mut ev_idx = 0
  for f in 0..<total_frames {
    let t = f.to_double() / fps
    while ev_idx < events.length() && events[ev_idx].0 <= t + 1.0e-6 {
      let (t_ev, msg) = events[ev_idx]
      ev_idx += 1
      freeze_layer_at(root_layer, t_ev)
      ui_motion.set_clock_origin(Some(record_clock_base + t_ev))
      root.send(msg)
      root.flush()
      root.relayout()
      window.display_if_needed()
      @QuartzCore.CATransaction::flush()
    }
    freeze_layer_at(root_layer, t)
    motion_host.step(1.0 / fps)
    let frame_path = "\{out_dir}/frames/frame_\{pad4(f + 1)}.png"
    if !render_presentation_png(
        window, root_layer, width, height, scale, frame_path,
      ) {
      println("record-motion FAIL: could not write \{frame_path}")
      return 1
    }
    if keyframes.get(f) is Some(kf_path) {
      if !render_presentation_png(
          window, root_layer, width, height, scale, kf_path,
        ) {
        println("record-motion FAIL: could not write \{kf_path}")
        return 1
      }
    }
  }
  let st = ui_motion.stats()
  println(
    "record-motion PASS: frames=\{total_frames} fps=60 out=\{out_dir} stats=\{st}",
  )
  0
}

///|
fn record_showcase(out_dir : String) -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::accessory(),
    ),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let width = 920.0
  let height = 640.0
  let scale = 2.0
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, width, height),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  window.set_alpha_value(0.0)
  window.order_back()
  defer window.close()
  let ui_motion_ref : Ref[@UiMotionAppKit.AppKitMotion?] = { val: None, }
  let host_ref : Ref[@UiMotionAppKit.MotionHost?] = { val: None, }
  let stats_fn = fn() -> @UiMotionAppKit.MotionStats {
    match ui_motion_ref.val {
      Some(m) => m.stats()
      None =>
        { frame_anims: 0, visual_anims: 0, enter_anims: 0, retire_anims: 0, }
    }
  }
  let (surface, root) = @UiAppKit.mount_window(
    window,
    showcase_app(stats_fn, fn(_slow) { () }),
    (),
    setup=fn(s) {
      ui_motion_ref.val = Some(
        @UiMotionAppKit.AppKitMotion::attach(s, clock_origin=record_clock_base),
      )
      let h = @UiMotionAppKit.MotionHost::attach(s)
      h.override_visibility(Some(true))
      host_ref.val = Some(h)
    },
  )
  let ui_motion = ui_motion_ref.val.unwrap()
  let motion_host = host_ref.val.unwrap()
  guard surface.root_nsview().ensure_layer() is Some(root_layer) else {
    println("record-showcase FAIL: root NSView has no CALayer")
    return 1
  }
  root.flush()
  root.relayout()
  motion_host.step(0.0)
  freeze_layer_at(root_layer, 0.0)
  window.display_if_needed()
  @QuartzCore.CATransaction::flush()

  let events : Array[(Double, StudioMsg)] = [
    (0.25, ToggleInspA),
    (0.90, SetAccent(2)),
    (1.45, SelectScene(1)),
    (1.85, AddTask),
    (2.35, RemoveTask(1)),
    (2.95, SelectScene(2)),
    (3.30, ToggleSheet),
    (3.70, PushToast),
    (4.25, ToggleSheet),
    (4.25, DismissTopToast),
  ]
  let keyframes : Map[Int32, String] = Map([
    (0, "\{out_dir}/sc_01_initial.png"),
    (24, "\{out_dir}/sc_02_inspector_mid.png"),
    (119, "\{out_dir}/sc_03_list_add_mid.png"),
    (149, "\{out_dir}/sc_04_list_flip_mid.png"),
    (231, "\{out_dir}/sc_05_sheet_toast_mid.png"),
    (288, "\{out_dir}/sc_06_settled.png"),
  ])
  let fps = 60.0
  let total_frames = 289
  let px_w = (width * scale).ceil().to_int()
  let px_h = (height * scale).ceil().to_int()
  let mut prev_rgba : Bytes? = None
  let mut active_moving_frames : Int32 = 0
  let mut tail_settled_ok = true
  let mut ev_idx = 0
  for f in 0..<total_frames {
    let t = f.to_double() / fps
    let mut switched_to_scene2 = false
    let mut just_selected_scene = false
    while ev_idx < events.length() && events[ev_idx].0 <= t + 1.0e-6 {
      let (t_ev, msg) = events[ev_idx]
      ev_idx += 1
      freeze_layer_at(root_layer, t_ev)
      ui_motion.set_clock_origin(Some(record_clock_base + t_ev))
      root.send(msg)
      root.flush()
      root.relayout()
      window.display_if_needed()
      @QuartzCore.CATransaction::flush()
      match msg {
        SelectScene(s) => {
          just_selected_scene = true
          if s == 2 {
            switched_to_scene2 = true
          }
        }
        _ => ()
      }
    }
    freeze_layer_at(root_layer, t)
    motion_host.step(1.0 / fps)
    let frame_path = "\{out_dir}/frames/frame_\{pad4(f + 1)}.png"
    guard render_presentation_frame(
        window,
        root_layer,
        width,
        height,
        scale,
        Some(frame_path),
      )
      is Some(rgba) else {
      println("record-showcase FAIL: could not write \{frame_path}")
      return 1
    }
    if switched_to_scene2 {
      if surface.node_by_testid("studio-task-1") is Some(_) ||
        surface.node_by_testid("studio-task-2") is Some(_) {
        println(
          "record-showcase FAIL: Scene 2 task cards ghosted after SelectScene(2)",
        )
        return 1
      }
    }
    if just_selected_scene {
      guard presentation_rect_in_root(surface, root_layer, "studio-top-bar")
        is Some((tx, ty, _tw, th)) else {
        println(
          "record-showcase FAIL: missing studio-top-bar presentation rect",
        )
        return 1
      }
      guard presentation_rect_in_root(surface, root_layer, "studio-tab-pill")
        is Some((px, py, _pw, ph)) else {
        println(
          "record-showcase FAIL: missing studio-tab-pill presentation rect",
        )
        return 1
      }
      if px < tx || py < ty - 2.0 || py + ph > ty + th + 2.0 {
        println(
          "record-showcase FAIL: matched_geometry studio-tab-pill escaped top bar: pill=(\{px},\{py},\{ph}) top_bar=(\{tx},\{ty},\{th})",
        )
        return 1
      }
    }
    if f >= 16 && f <= 40 {
      if presentation_rect_in_root(surface, root_layer, "studio-swatches")
        is Some((_sx, sy, _sw, sh)) &&
        presentation_rect_in_root(surface, root_layer, "accent-preview-card")
        is Some((_ax, ay, _aw, _ah)) {
        if sy + sh > ay + 1.0 {
          println(
            "record-showcase FAIL: studio-swatches (\{sy}+\{sh}) overlapped accent-preview-card (\{ay}) at frame \{f + 1}",
          )
          return 1
        }
      }
    }
    match prev_rgba {
      Some(prev) => {
        let diff = @HostTesting.diff_rgba_frames(prev, rgba, px_w, px_h)
        if diff.changed_pixels > 0 {
          active_moving_frames += 1
        }
        if f == total_frames - 1 && diff.changed_pixels != 0 {
          tail_settled_ok = false
        }
      }
      None => ()
    }
    prev_rgba = Some(rgba)
    if keyframes.get(f) is Some(kf_path) {
      if !render_presentation_png(
          window, root_layer, width, height, scale, kf_path,
        ) {
        println("record-showcase FAIL: could not write \{kf_path}")
        return 1
      }
    }
  }
  if active_moving_frames <= 0 || !tail_settled_ok {
    println(
      "record-showcase FAIL: pixel QA gate failed (active_moving_frames=\{active_moving_frames}, tail_settled_ok=\{tail_settled_ok})",
    )
    return 1
  }
  let st = ui_motion.stats()
  println(
    "record-showcase PASS: frames=\{total_frames} fps=60 moving_frames=\{active_moving_frames} settled=true spatial_qa=ok out=\{out_dir} stats=\{st}",
  )
  0
}

///|
fn record_notebook(out_dir : String) -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::accessory(),
    ),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let width = 1180.0
  let height = 760.0
  let scale = 2.0
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, width, height),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  window.set_alpha_value(0.0)
  window.order_back()
  defer window.close()
  let ui_motion_ref : Ref[@UiMotionAppKit.AppKitMotion?] = { val: None, }
  let (surface, root) = @UiAppKit.mount_window(
    window,
    @app.notebook_app(),
    (),
    setup=fn(s) {
      ui_motion_ref.val = Some(
        @UiMotionAppKit.AppKitMotion::attach(s, clock_origin=record_clock_base),
      )
    },
  )
  let ui_motion = ui_motion_ref.val.unwrap()
  guard surface.root_nsview().ensure_layer() is Some(root_layer) else {
    println("record-notebook FAIL: root NSView has no CALayer")
    return 1
  }
  root.flush()
  root.relayout()
  freeze_layer_at(root_layer, 0.0)
  window.display_if_needed()
  @QuartzCore.CATransaction::flush()

  let events : Array[(Double, @app.NotebookMsg)] = [
    (0.20, @app.SelectDoc("naples")),
    (0.65, @app.SetSection("All Notes")),
    (1.15, @app.CopySelectedNote),
    (1.60, @app.ToggleSidebar),
    (2.05, @app.SetSection("Tasks")),
  ]
  let keyframes : Map[Int32, String] = Map([
    (0, "\{out_dir}/nb_01_initial.png"),
    (18, "\{out_dir}/nb_02_select_doc_mid.png"),
    (46, "\{out_dir}/nb_03_section_pill_mid.png"),
    (76, "\{out_dir}/nb_04_toast_enter_mid.png"),
    (102, "\{out_dir}/nb_05_sidebar_flip_mid.png"),
    (156, "\{out_dir}/nb_06_settled.png"),
  ])
  let fps = 60.0
  let total_frames = 157
  let mut ev_idx = 0
  for f in 0..<total_frames {
    let t = f.to_double() / fps
    while ev_idx < events.length() && events[ev_idx].0 <= t + 1.0e-6 {
      let (t_ev, msg) = events[ev_idx]
      ev_idx += 1
      freeze_layer_at(root_layer, t_ev)
      ui_motion.set_clock_origin(Some(record_clock_base + t_ev))
      root.send(msg)
      root.flush()
      root.relayout()
      window.display_if_needed()
      @QuartzCore.CATransaction::flush()
    }
    freeze_layer_at(root_layer, t)
    let frame_path = "\{out_dir}/frames/frame_\{pad4(f + 1)}.png"
    if !render_presentation_png(
        window, root_layer, width, height, scale, frame_path,
      ) {
      println("record-notebook FAIL: could not write \{frame_path}")
      return 1
    }
    if keyframes.get(f) is Some(kf_path) {
      if !render_presentation_png(
          window, root_layer, width, height, scale, kf_path,
        ) {
        println("record-notebook FAIL: could not write \{kf_path}")
        return 1
      }
    }
  }
  let st = ui_motion.stats()
  println(
    "record-notebook PASS: frames=\{total_frames} fps=60 out=\{out_dir} stats=\{st}",
  )
  0
}

///|
fn has_tw_animate_key(
  surface : @UiAppKit.AppKitSurface,
  testid : String,
) -> Bool {
  guard surface.node_by_testid(testid) is Some(id) else { return false }
  guard surface.view_of(id) is Some(view) else { return false }
  guard view.layer() is Some(layer) else { return false }
  match layer.animation_keys() {
    Some(keys) =>
      keys.to_array().iter().any(fn(k) { k.to_string() == "tw.animate" })
    None => false
  }
}

///|
fn verify_guardrails() -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::prohibited(),
    ),
  )
  @UiAppKit.set_app_appearance(app, Some(false))
  let width = 460.0
  let height = 540.0
  let scale = 2.0
  let px_w = (width * scale).ceil().to_int()
  let px_h = (height * scale).ceil().to_int()

  // ── 1. Interruption / retargeting continuity, Slow-Mo speed, reduce_motion ──
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, width, height),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  window.set_alpha_value(0.0)
  window.order_back()
  let ui_motion_ref : Ref[@UiMotionAppKit.AppKitMotion?] = { val: None, }
  let host_ref : Ref[@UiMotionAppKit.MotionHost?] = { val: None, }
  let (surface, root) = @UiAppKit.mount_window(window, settings_app(), (), setup=fn(
    s,
  ) {
    ui_motion_ref.val = Some(
      @UiMotionAppKit.AppKitMotion::attach(s, clock_origin=record_clock_base),
    )
    let h = @UiMotionAppKit.MotionHost::attach(s)
    h.override_visibility(Some(true))
    host_ref.val = Some(h)
  })
  let ui_motion = ui_motion_ref.val.unwrap()
  let motion_host = host_ref.val.unwrap()
  guard surface.root_nsview().ensure_layer() is Some(root_layer) else {
    window.close()
    println("verify-guardrails FAIL: root NSView has no CALayer")
    return 1
  }
  root.flush()
  root.relayout()
  motion_host.step(0.0)

  // Verify Slow-Mo speed mutation on root layer before freezing clock.
  ui_motion.set_speed(0.5)
  let set_sp = root_layer.as_camediatiming().speed()
  if (set_sp - 0.5).abs() > 1.0e-5 {
    window.close()
    println("verify-guardrails FAIL: expected speed=0.5, got \{set_sp}")
    return 1
  }
  ui_motion.set_speed(1.0)

  // Start expand at t=0.0, advance to t=0.08s (mid-flight), then interrupt/reverse.
  freeze_layer_at(root_layer, 0.0)
  ui_motion.set_clock_origin(Some(record_clock_base))
  root.send(ToggleExpand)
  root.flush()
  root.relayout()
  window.display_if_needed()
  @QuartzCore.CATransaction::flush()

  freeze_layer_at(root_layer, 0.08)
  motion_host.step(0.08)
  guard presentation_rect_in_root(surface, root_layer, "flip-card")
    is Some((_, _, _, mid_h)) else {
    window.close()
    println(
      "verify-guardrails FAIL: missing flip-card presentation rect at 0.08s",
    )
    return 1
  }
  guard render_presentation_frame(
      window,
      root_layer,
      width,
      height,
      scale,
      None,
    )
    is Some(rgba_mid) else {
    window.close()
    println("verify-guardrails FAIL: could not render mid frame")
    return 1
  }

  // Interrupt mid-flight at t=0.08s by toggling back.
  ui_motion.set_clock_origin(Some(record_clock_base + 0.08))
  root.send(ToggleExpand)
  root.flush()
  root.relayout()
  window.display_if_needed()
  @QuartzCore.CATransaction::flush()
  freeze_layer_at(root_layer, 0.08)
  guard presentation_rect_in_root(surface, root_layer, "flip-card")
    is Some((_, _, _, after_h)) else {
    window.close()
    println(
      "verify-guardrails FAIL: missing flip-card presentation rect after retarget",
    )
    return 1
  }
  if (after_h - mid_h).abs() > 4.0 {
    window.close()
    println(
      "verify-guardrails FAIL: mid-flight retarget snapped height from \{mid_h} to \{after_h}",
    )
    return 1
  }
  freeze_layer_at(root_layer, 0.14)
  motion_host.step(0.06)
  guard render_presentation_frame(
      window,
      root_layer,
      width,
      height,
      scale,
      None,
    )
    is Some(rgba_retarget) else {
    window.close()
    println("verify-guardrails FAIL: could not render retarget frame")
    return 1
  }
  let retarget_diff = @HostTesting.diff_rgba_frames(
    rgba_mid, rgba_retarget, px_w, px_h,
  )
  if retarget_diff.changed_pixels <= 0 {
    window.close()
    println("verify-guardrails FAIL: expected visual motion after retarget")
    return 1
  }
  freeze_layer_at(root_layer, 0.65)
  motion_host.step(0.51)
  guard render_presentation_frame(
      window,
      root_layer,
      width,
      height,
      scale,
      None,
    )
    is Some(rgba_settled_1) else {
    window.close()
    return 1
  }
  freeze_layer_at(root_layer, 0.70)
  guard render_presentation_frame(
      window,
      root_layer,
      width,
      height,
      scale,
      None,
    )
    is Some(rgba_settled_2) else {
    window.close()
    return 1
  }
  let settled_diff = @HostTesting.diff_rgba_frames(
    rgba_settled_1, rgba_settled_2, px_w, px_h,
  )
  if settled_diff.changed_pixels != 0 {
    window.close()
    println(
      "verify-guardrails FAIL: retarget did not settle cleanly (tail changed_pixels=\{settled_diff.changed_pixels})",
    )
    return 1
  }
  if root.has_active_animations() {
    window.close()
    println("verify-guardrails FAIL: expected 0 main-thread active animations")
    return 1
  }

  // Verify reduce_motion = true emits 0 new compositor animations across actions.
  root.set_reduce_motion(true)
  let stats_rm_before = ui_motion.stats()
  root.send(ToggleExpand)
  root.send(SelectTab(1))
  root.send(ToggleBanner)
  root.flush()
  root.relayout()
  @QuartzCore.CATransaction::flush()
  let stats_rm_after = ui_motion.stats()
  if stats_rm_after != stats_rm_before {
    window.close()
    println(
      "verify-guardrails FAIL: reduce_motion emitted compositor animations: before=\{stats_rm_before} after=\{stats_rm_after}",
    )
    return 1
  }
  root.dispose()
  window.close()

  // ── 2. Tailwind animate-spin + animate-pulse on native CALayer with frozen clock ──
  let kf_w = 240.0
  let kf_h = 160.0
  let kf_px_w = (kf_w * scale).ceil().to_int()
  let kf_px_h = (kf_h * scale).ceil().to_int()
  let kf_win = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, kf_w, kf_h),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  kf_win.set_alpha_value(0.0)
  kf_win.order_back()
  defer kf_win.close()
  let kf_app : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiNative.component(
    "KeyframeGuardrail",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_h, _m) {
      @UiNative.hstack(
        class="w-full h-full items-center justify-center gap-6 bg-white p-6",
        [
          @UiNative.box(
            class="w-12 h-12 rounded-lg bg-blue-600 animate-spin",
            testid="spin-box",
            [],
          ),
          @UiNative.box(
            class="w-12 h-12 rounded-lg bg-emerald-500 animate-pulse",
            testid="pulse-box",
            [],
          ),
        ],
      )
    },
  )
  let (kf_surface, kf_root) = @UiAppKit.mount_window(kf_win, kf_app, (), setup=fn(
    s,
  ) {
    ignore(
      @UiMotionAppKit.AppKitMotion::attach(s, clock_origin=record_clock_base),
    )
  })
  guard kf_surface.root_nsview().ensure_layer() is Some(kf_root_layer) else {
    println("verify-guardrails FAIL: kf root NSView has no CALayer")
    return 1
  }
  kf_root.flush()
  kf_root.relayout()
  if kf_root.has_active_animations() {
    println("verify-guardrails FAIL: animate-* triggered main-thread stepping")
    return 1
  }
  if !has_tw_animate_key(kf_surface, "spin-box") ||
    !has_tw_animate_key(kf_surface, "pulse-box") {
    println(
      "verify-guardrails FAIL: expected tw.animate CAAnimation on spin-box & pulse-box",
    )
    return 1
  }
  freeze_layer_at(kf_root_layer, 0.0)
  guard render_presentation_frame(
      kf_win,
      kf_root_layer,
      kf_w,
      kf_h,
      scale,
      None,
    )
    is Some(kf0) else {
    return 1
  }
  freeze_layer_at(kf_root_layer, 0.25)
  guard render_presentation_frame(
      kf_win,
      kf_root_layer,
      kf_w,
      kf_h,
      scale,
      None,
    )
    is Some(kf25) else {
    return 1
  }
  freeze_layer_at(kf_root_layer, 0.50)
  guard render_presentation_frame(
      kf_win,
      kf_root_layer,
      kf_w,
      kf_h,
      scale,
      None,
    )
    is Some(kf50) else {
    return 1
  }
  let diff_0_25 = @HostTesting.diff_rgba_frames(kf0, kf25, kf_px_w, kf_px_h)
  let diff_25_50 = @HostTesting.diff_rgba_frames(kf25, kf50, kf_px_w, kf_px_h)
  if diff_0_25.changed_pixels <= 100 || diff_25_50.changed_pixels <= 100 {
    println(
      "verify-guardrails FAIL: animate-spin/pulse frozen-clock pixels did not animate (d1=\{diff_0_25.changed_pixels}, d2=\{diff_25_50.changed_pixels})",
    )
    return 1
  }
  kf_root.set_reduce_motion(true)
  if has_tw_animate_key(kf_surface, "spin-box") ||
    has_tw_animate_key(kf_surface, "pulse-box") {
    println("verify-guardrails FAIL: reduce_motion did not clear tw.animate")
    return 1
  }
  kf_root.dispose()

  // ── 3. 6-rapid-click folding stress + retiring detail z_position guardrails ──
  let sc_w = 920.0
  let sc_h = 640.0
  let sc_win = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, sc_w, sc_h),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  sc_win.set_alpha_value(0.0)
  sc_win.order_back()
  let sc_motion_ref : Ref[@UiMotionAppKit.AppKitMotion?] = { val: None, }
  let sc_host_ref : Ref[@UiMotionAppKit.MotionHost?] = { val: None, }
  let sc_stats = fn() -> @UiMotionAppKit.MotionStats {
    match sc_motion_ref.val {
      Some(m) => m.stats()
      None =>
        { frame_anims: 0, visual_anims: 0, enter_anims: 0, retire_anims: 0, }
    }
  }
  let (sc_surface, sc_root) = @UiAppKit.mount_window(
    sc_win,
    showcase_app(sc_stats, fn(_slow) { () }),
    (),
    setup=fn(s) {
      sc_motion_ref.val = Some(
        @UiMotionAppKit.AppKitMotion::attach(s, clock_origin=record_clock_base),
      )
      let mh = @UiMotionAppKit.MotionHost::attach(s)
      mh.override_visibility(Some(true))
      sc_host_ref.val = Some(mh)
    },
  )
  let sc_motion = sc_motion_ref.val.unwrap()
  let sc_motion_host = sc_host_ref.val.unwrap()
  guard sc_surface.root_nsview().ensure_layer() is Some(sc_root_layer) else {
    sc_win.close()
    println("verify-guardrails FAIL: showcase root NSView has no CALayer")
    return 1
  }
  sc_root.flush()
  sc_root.relayout()
  freeze_layer_at(sc_root_layer, 0.0)
  sc_win.display_if_needed()
  @QuartzCore.CATransaction::flush()
  guard presentation_rect_in_root(sc_surface, sc_root_layer, "insp-card-b")
    is Some((_, y_collapsed, _, _)) else {
    sc_win.close()
    println("verify-guardrails FAIL: missing initial insp-card-b rect")
    return 1
  }
  // Toggle open once at t=0.0 and sample settled expanded y at t=1.0s.
  sc_root.send(ToggleInspA)
  sc_root.flush()
  sc_root.relayout()
  freeze_layer_at(sc_root_layer, 1.0)
  sc_win.display_if_needed()
  @QuartzCore.CATransaction::flush()
  guard presentation_rect_in_root(sc_surface, sc_root_layer, "insp-card-b")
    is Some((_, y_expanded, _, _)) else {
    sc_win.close()
    println("verify-guardrails FAIL: missing expanded insp-card-b rect")
    return 1
  }
  let min_b_y = y_collapsed.min(y_expanded)
  let max_b_y = y_collapsed.max(y_expanded)
  // Reset back to settled collapsed state at t=1.0s before rapid clicks.
  sc_motion.set_clock_origin(Some(record_clock_base + 1.0))
  sc_root.send(ToggleInspA)
  sc_root.flush()
  sc_root.relayout()
  freeze_layer_at(sc_root_layer, 2.0)
  sc_win.display_if_needed()
  @QuartzCore.CATransaction::flush()

  fn check_descendant_z(view : @AppKit.NSView) -> (Bool, Bool) {
    let mut ok = true
    let mut seen = false
    if view.layer() is Some(l) {
      seen = true
      if l.z_position() < -1.0 {
        ok = false
      }
    }
    let subs = view.subviews()
    for i in 0..<subs.len() {
      let opt_sub : @AppKit.NSView? = subs.get_as(i)
      if opt_sub is Some(child) {
        let (cok, cseen) = check_descendant_z(child)
        if !cok {
          ok = false
        }
        if cseen {
          seen = true
        }
      }
    }
    (ok, seen)
  }

  let mut rapid_min_y = 1.0e9
  let mut rapid_max_y = -1.0e9
  let mut checked_retire_z = false
  for step_i in 0..<6 {
    let t_click = 2.0 + (step_i + 1).to_double() * 0.06
    sc_motion.set_clock_origin(Some(record_clock_base + t_click))
    sc_root.send(ToggleInspA)
    sc_root.flush()
    sc_root.relayout()
    freeze_layer_at(sc_root_layer, t_click)
    sc_win.display_if_needed()
    @QuartzCore.CATransaction::flush()
    if step_i % 2 == 1 {
      // Check retiring insp-a-detail view z_position remains >= -1.0 (not hidden behind parent fill).
      if sc_surface.node_by_testid("insp-card-a") is Some(card_a_id) &&
        sc_surface.view_of(card_a_id) is Some(card_a_view) {
        let (z_ok, z_seen) = check_descendant_z(card_a_view)
        if !z_ok {
          sc_win.close()
          println(
            "verify-guardrails FAIL: retiring subview z_position < -1.0 (hidden behind parent fill)",
          )
          return 1
        }
        if z_seen {
          checked_retire_z = true
        }
      }
    }
    // Sample 3 sub-frames across 60ms after each rapid click
    for sub_i in 0..<3 {
      let t_sample = t_click + sub_i.to_double() * 0.02
      freeze_layer_at(sc_root_layer, t_sample)
      ignore(
        render_presentation_frame(
          sc_win,
          sc_root_layer,
          sc_w,
          sc_h,
          scale,
          None,
        ),
      )
      if presentation_rect_in_root(sc_surface, sc_root_layer, "insp-card-b")
        is Some((_, by, _, _)) {
        rapid_min_y = rapid_min_y.min(by)
        rapid_max_y = rapid_max_y.max(by)
        if by < min_b_y - 25.0 || by > max_b_y + 25.0 {
          sc_win.close()
          println(
            "verify-guardrails FAIL: 6-rapid-click teleported insp-card-b to y=\{by} outside [\{min_b_y - 25.0}, \{max_b_y + 25.0}] at step=\{step_i}",
          )
          return 1
        }
      }
    }
  }
  // ── 4. Save checkmark stage container un-double-flipped guardrail + snapshot ──
  freeze_layer_at(sc_root_layer, 3.0)
  sc_root.send(StudioSave)
  sc_root.flush()
  sc_root.relayout()
  sc_win.display_if_needed()
  @QuartzCore.CATransaction::flush()
  sc_motion_host.step(0.0)
  for step_i in 0..<45 {
    freeze_layer_at(sc_root_layer, 3.0 + (step_i + 1).to_double() / 60.0)
    sc_motion_host.step(1.0 / 60.0)
  }
  sc_win.display_if_needed()
  @QuartzCore.CATransaction::flush()
  guard sc_surface.node_by_testid("studio-badge") is Some(badge_id) else {
    sc_win.close()
    println("verify-guardrails FAIL: missing studio-badge after StudioSave")
    return 1
  }
  guard sc_surface.view_of(badge_id) is Some(badge_view) else {
    sc_win.close()
    println("verify-guardrails FAIL: missing studio-badge NSView")
    return 1
  }
  guard badge_view.layer() is Some(badge_layer) else {
    sc_win.close()
    println("verify-guardrails FAIL: studio-badge has no CALayer")
    return 1
  }
  guard badge_layer.sublayers() is Some(badge_subs) && badge_subs.len() > 0 else {
    sc_win.close()
    println(
      "verify-guardrails FAIL: studio-badge has no stage container sublayer",
    )
    return 1
  }
  let opt_stage : @QuartzCore.CALayer? = badge_subs.get_as(0)
  guard opt_stage is Some(stage_layer) else {
    sc_win.close()
    println("verify-guardrails FAIL: could not read stage container sublayer")
    return 1
  }
  if stage_layer.is_geometry_flipped() {
    sc_win.close()
    println(
      "verify-guardrails FAIL: stage.container has is_geometry_flipped=true inside flipped NSView (checkmark upside down!)",
    )
    return 1
  }
  ignore(
    render_presentation_frame(
      sc_win,
      sc_root_layer,
      sc_w,
      sc_h,
      scale,
      Some("/tmp/motion_rec_v6_save_check.png"),
    ),
  )

  // ── 5. Real AppKit pointer click on Notifications switch + Heart Like ──
  guard sc_surface.node_by_testid("studio-switch") is Some(sw_id) else {
    sc_win.close()
    println("verify-guardrails FAIL: missing studio-switch")
    return 1
  }
  guard sc_surface.node_by_testid("studio-heart") is Some(heart_id) else {
    sc_win.close()
    println("verify-guardrails FAIL: missing studio-heart")
    return 1
  }
  sc_surface.dispatch_event(sw_id, @UiHostCore.PointerDown(28.0, 17.0, 0.0))
  sc_surface.dispatch_event(sw_id, @UiHostCore.PointerUp(28.0, 17.0, 16.0))
  sc_surface.dispatch_event(heart_id, @UiHostCore.PointerDown(64.0, 54.0, 20.0))
  sc_surface.dispatch_event(heart_id, @UiHostCore.PointerUp(64.0, 54.0, 36.0))
  for step_i in 0..<36 {
    freeze_layer_at(sc_root_layer, 3.8 + (step_i + 1).to_double() / 60.0)
    sc_motion_host.step(1.0 / 60.0)
  }
  // Verify unrelated re-render / flush does NOT revert pointer-toggled switch or heart back to OFF
  sc_root.send(SetAccent(1))
  sc_root.flush()
  sc_root.relayout()
  sc_motion_host.step(1.0 / 60.0)
  sc_win.display_if_needed()
  @QuartzCore.CATransaction::flush()
  if !sc_root.model().switch_ctl.bool_value("switch.on") {
    sc_win.close()
    println(
      "verify-guardrails FAIL: studio-switch failed to stay ON after pointer click + re-render",
    )
    return 1
  }
  if !sc_root.model().heart_ctl.bool_value("like.liked") {
    sc_win.close()
    println(
      "verify-guardrails FAIL: studio-heart failed to transition to liked after pointer click",
    )
    return 1
  }
  ignore(
    render_presentation_frame(
      sc_win,
      sc_root_layer,
      sc_w,
      sc_h,
      scale,
      Some("/tmp/motion_rec_v7_heart_switch.png"),
    ),
  )

  sc_root.dispose()
  sc_win.close()

  println(
    "verify-guardrails PASS: retarget_continuity=ok slow_mo_speed=0.5 reduce_motion_anims=0 animate_diffs=(\{diff_0_25.changed_pixels}, \{diff_25_50.changed_pixels}) rapid_6_y=[\{rapid_min_y}, \{rapid_max_y}] retire_z_ok=\{checked_retire_z} badge_stage_flipped=false switch_on=true heart_liked=true",
  )
  0
}
