///|
fn stop_app() -> Unit {
  let app = @AppKit.ns_app()
  app.stop()
  match
    @AppKit.NSEvent::other_event_with_type(
      @AppKit.NSEventTypeApplicationDefined,
      location=@CoreGraphics.CGPoint::new(0.0, 0.0),
      modifier_flags=@Objc2Runtime.Bitflags::new(0L),
      timestamp=0.0,
      window_number=0L,
      context=None,
      subtype=0,
      data1=0L,
      data2=0L,
    ) {
    Some(event) => app.post_event(event, at_start=true)
    None => ()
  }
}

///|
fn install_menu(app : @AppKit.NSApplication) -> Unit {
  let bar = @AppKit.NSMenu::new()
  let item = @AppKit.NSMenuItem::new()
  bar.add_item(item)
  let menu = @AppKit.NSMenu::new()
  menu.add_item(
    @AppKit.NSMenuItem::alloc().init_with_title(
      @Foundation.NSString::of("Quit mbt-motion"),
      action=Some(@Objc2Runtime.sel_register(b"terminate:")),
      key_equivalent=@Foundation.NSString::of("q"),
    ),
  )
  item.set_submenu(Some(menu))
  app.set_main_menu(Some(bar))
}

///|
/// Where a pane shows the scene: its view and the scene's origin and scale
/// in view coordinates.
priv struct Placement {
  view : @AppKit.NSView
  x : Double
  y : Double
  scale : Double
}

///|
/// A layer-backed pane showing `stage` scaled to fit, with a caption.
fn pane(
  content : @AppKit.NSView,
  stage : @MotionCa.Stage,
  x : Double,
  width : Double,
  height : Double,
  caption : String,
) -> Placement {
  let rect = @CoreFoundation.CGRect::new
  let avail_h = height - 56.0
  let view = @AppKit.NSView::with_frame(rect(x, 28.0, width, avail_h))
  view.set_wants_layer(true)
  content.add_subview(view)
  let host = match view.layer() {
    Some(layer) => layer
    None => abort("layer-backed view")
  }
  host.set_background_color(Some(@AppKit.NSColor::black_color().cg_color()))
  let (sw, sh) = stage.scene.size
  let s = if width / sw < avail_h / sh { width / sw } else { avail_h / sh }
  let ox = (width - sw * s) / 2.0
  let oy = (avail_h - sh * s) / 2.0
  let container = stage.container
  container.set_position(@CoreFoundation.CGPoint::new(ox, oy))
  container.set_transform({
    ..@QuartzCore.CATransform3D::identity(),
    m11: s,
    m22: s,
  })
  host.add_sublayer(container)
  let label = @AppKit.NSTextField::label(caption)
  label.as_nsview().set_frame(rect(x + 10.0, height - 24.0, width - 20.0, 20.0))
  content.add_subview(label.as_nsview())
  { view, x: ox, y: oy, scale: s, }
}

///|
/// Scene coordinates of the mouse if it is over the pane.
fn Placement::pointer(
  self : Placement,
  window : @AppKit.NSWindow,
  size : (Double, Double),
) -> (Double, Double)? {
  let p = self.view.convert_point_from_view(
    window.mouse_location_outside_of_event_stream(),
  )
  let x = (p.x - self.x) / self.scale
  let y = size.1 - (p.y - self.y) / self.scale
  if x < 0.0 || y < 0.0 || x > size.0 || y > size.1 {
    None
  } else {
    Some((x, y))
  }
}

///|
/// Opens the side-by-side window: Core Animation on the left (native tracks
/// plus the sampler for everything else), the pure sampler on the right.
/// The pointer drives the state machine in either pane; with `scripted`
/// the example's script replays every cycle instead.
fn run(
  example : @MotionExamples.Example,
  scripted~ : Bool,
  seconds~ : Double,
  frozen~ : Double?,
) -> Unit {
  let scene = example.scene
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(@AppKit.NSApplicationActivationPolicy::regular()),
  )
  install_menu(app)
  let lowering = @MotionLower.Native::new(scene)
  for reason in lowering.plan.sampled {
    println("sampler: \{reason}")
  }
  let native = @MotionCa.Stage::new(scene, native=lowering)
  let sampled = @MotionCa.Stage::new(scene)
  let pane_w = 560.0
  let height = pane_w * scene.size.1 / scene.size.0 + 56.0
  let style = @AppKit.NSWindowStyleMask::titled() |
    @AppKit.NSWindowStyleMask::closable() |
    @AppKit.NSWindowStyleMask::miniaturizable()
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(0.0, 0.0, pane_w * 2.0 + 8.0, height),
    style,
  )
  window.set_title("mbt-motion — \{example.name}")
  let content = match window.content_view() {
    Some(v) => v
    None => abort("contentView")
  }
  let left = pane(
    content,
    native,
    0.0,
    pane_w,
    height,
    "Core Animation: \{lowering.plan.tracks.length()} autoplay tracks, \{lowering.live.length()} live channels, \{lowering.plan.sampled.length()} sampled",
  )
  let right = pane(
    content,
    sampled,
    pane_w + 8.0,
    pane_w,
    height,
    "Sampler (core frame per tick)",
  )
  let status = @AppKit.NSTextField::label("")
  status
  .as_nsview()
  .set_frame(@CoreFoundation.CGRect::new(10.0, 4.0, pane_w * 2.0 - 20.0, 20.0))
  content.add_subview(status.as_nsview())
  let controller = @Objc2Runtime.ClassDecl::new("MotionDemoController")
    |> @AppKit.NSWindowDelegate::on_window_will_close(fn(_me, _note) {
      stop_app()
    })
  let delegate = match controller.instance() {
    Some(obj) => obj
    None => abort("controller")
  }
  window.set_delegate(Some(@AppKit.NSWindowDelegate::from_object(delegate)))
  window.center()
  window.make_key_and_order_front()
  app.activate_ignoring_other_apps(true)
  println("window \{window.window_number()}")
  let player = Ref(@MotionCore.Player::new(scene))
  let next = Ref(0)
  let started = Ref(@QuartzCore.ca_current_media_time())
  let launched = started.val
  let last_pointer : Ref[(Double, Double)?] = Ref(None)
  let was_down = Ref(false)
  native.start(player.val)
  match frozen {
    Some(t) => native.seek(t)
    None => native.play()
  }
  let tick = fn(_ts_ms : Double) {
    let now = @QuartzCore.ca_current_media_time()
    if seconds > 0.0 && now - launched >= seconds {
      stop_app()
      return
    }
    // One CATransaction for the whole tick: native.apply and show nest inside.
    native.drop_retired_contents()
    sampled.drop_retired_contents()
    @QuartzCore.CATransaction::begin()
    @QuartzCore.CATransaction::set_disable_actions(true)
    if scripted && frozen is None && now - started.val >= example.cycle {
      started.val = now
      player.val = @MotionCore.Player::new(scene)
      next.val = 0
      native.stop()
      native.start(player.val)
      native.play()
    }
    let t = match frozen {
      Some(at) => at
      None => now - started.val
    }
    let p = player.val
    let send = (e : @MotionCore.Event) => {
      while p.next_pass(e.at) is Some(x) {
        p.advance_to(x)
        native.apply(lowering.react(p, x))
      }
      p.send(e)
      native.apply(lowering.react(p, e.at))
    }
    if scripted || frozen is Some(_) {
      while next.val < example.script.length() &&
            example.script[next.val].at <= t {
        send(example.script[next.val])
        next.val += 1
      }
    } else {
      let at = match left.pointer(window, scene.size) {
        Some(q) => Some(q)
        None => right.pointer(window, scene.size)
      }
      let down = (@AppKit.NSEvent::pressed_mouse_buttons() & 1UL) != 0UL
      let (x, y) = match at {
        Some(q) => q
        None => (-1.0e6, -1.0e6)
      }
      if at != last_pointer.val {
        send({ at: t, kind: Pointer(Move, x, y), })
        last_pointer.val = at
      }
      if down != was_down.val {
        if at is Some(_) || !down {
          send({
            at: t,
            kind: Pointer(if down { Press } else { Release }, x, y),
          })
        }
        was_down.val = down
      }
    }
    while p.next_pass(t) is Some(x) {
      p.advance_to(x)
      native.apply(lowering.react(p, x))
    }
    let frame = p.frame(t)
    sampled.show(frame)
    native.show(frame)
    @QuartzCore.CATransaction::commit()
    let states = frame.states.map(s => "\{s.0}=\{s.1}").join("  ")
    let inputs = frame.inputs.map(s => "\{s.0}=\{s.1}").join("  ")
    status.set_text("t=\{(t * 100.0).round() / 100.0}  \{states}  \{inputs}")
  }
  // Same display-link path as ui-native MotionHost (ProMotion 60–120 Hz).
  let range = @QuartzCore.CAFrameRateRange::new(60.0, 120.0, 120.0)
  let display_sub = content.on_display_frame(
    tick,
    preferred_frame_rate_range=range,
  )
  app.run()
  display_sub.cancel()
  ignore(delegate)
}
