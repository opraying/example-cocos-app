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
      @Foundation.NSString::of("Quit preview"),
      action=Some(@Objc2Runtime.sel_register(b"terminate:")),
      key_equivalent=@Foundation.NSString::of("q"),
    ),
  )
  item.set_submenu(Some(menu))
  app.set_main_menu(Some(bar))
}

///|
/// Opens the preview window and runs until it closes (or `seconds` pass).
/// `state` is rewritten as things change so a relaunch can pick up there.
fn run(
  example : Item,
  saved : Saved?,
  state : String?,
  seconds : Double,
) -> Unit {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(@AppKit.NSApplicationActivationPolicy::regular()),
  )
  install_menu(app)
  let ui = Ui::new(true, example)
  if saved is Some(s) {
    ui.load(example, Some(s))
  }
  let save = () => if state is Some(path) { write_state(path, ui.saved()) }
  let controller = @Objc2Runtime.ClassDecl::new("MotionPreviewController")
    |> @AppKit.NSWindowDelegate::on_window_will_close(fn(_me, _note) {
      save()
      stop_app()
    })
  let delegate = match controller.instance() {
    Some(obj) => obj
    None => abort("controller")
  }
  ui.window.set_delegate(Some(@AppKit.NSWindowDelegate::from_object(delegate)))
  match saved {
    Some({ window: Some((x, y)), .. }) =>
      ui.window.set_frame_origin(@CoreFoundation.CGPoint::new(x, y))
    _ => ui.window.center()
  }
  ui.window.make_key_and_order_front()
  app.activate_ignoring_other_apps(true)
  let launched = @QuartzCore.ca_current_media_time()
  let last = Ref(launched)
  let last_save = Ref(launched)
  let last_pointer : Ref[(Double, Double)?] = Ref(None)
  let was_down = Ref(false)
  let tick = fn(_ts_ms : Double) {
    let now = @QuartzCore.ca_current_media_time()
    if seconds > 0.0 && now - launched >= seconds {
      save()
      stop_app()
      return
    }
    ui.stage.drop_retired_contents()
    @QuartzCore.CATransaction::begin()
    @QuartzCore.CATransaction::set_disable_actions(true)
    let session = ui.session
    if session.clock.advance(now - last.val) {
      session.restart()
      ui.ca_at = -1.0
    }
    // Live ops must track the clock (forward play and reverse scrub).
    ui.sync_native()
    last.val = now
    let at = ui.pointer()
    let down = (@AppKit.NSEvent::pressed_mouse_buttons() & 1UL) != 0UL
    let (x, y) = at.unwrap_or((-1.0e6, -1.0e6))
    let t = session.clock.t
    if at != last_pointer.val {
      session.send({ at: t, kind: Pointer(Move, x, y), })
      last_pointer.val = at
      ui.ca_at = -1.0
    }
    if down != was_down.val {
      if at is Some(_) || !down {
        session.send({
          at: t,
          kind: Pointer(if down { Press } else { Release }, x, y),
        })
        ui.ca_at = -1.0
      }
      was_down.val = down
    }
    // sync_native already called above; re-run if pointer dirtied CA.
    ui.sync_native()
    ui.refresh()
    @QuartzCore.CATransaction::commit()
    if now - last_save.val >= 0.5 {
      last_save.val = now
      save()
    }
  }
  // Same display-link path as ui-native MotionHost (ProMotion 60–120 Hz).
  let range = @QuartzCore.CAFrameRateRange::new(60.0, 120.0, 120.0)
  let display_sub = ui.content.on_display_frame(
    tick,
    preferred_frame_rate_range=range,
  )
  app.run()
  display_sub.cancel()
  ignore(delegate)
}
