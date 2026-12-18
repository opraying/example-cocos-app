///|
/// macOS application host for `CocosGpu`: an AppKit window whose content
/// view is a `CAMetalLayer`-backed game view (via `opraying/objc2`), driven
/// by an `NSTimer` tick that mirrors upstream's `run_game` frame logic
/// (camera fit → `Director::tick` → pure `draw_commands` → `RenderPlan`
/// batch → backend `submit`). Input arrives through an `NSView` subclass
/// created with `ClassDecl` (`NSResponder::on_mouse_down` etc.).

///|
fn ns(text : String) -> @Foundation.NSString {
  @Foundation.NSString::of(text)
}

///|
pub fn wake_app() -> Unit {
  let app = @AppKit.ns_app()
  match
    @AppKit.NSEvent::other_event_with_type(
      @AppKit.NSEventTypeApplicationDefined,
      location=@CoreFoundation.CGPoint::new(0.0, 0.0),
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
pub fn stop_app() -> Unit {
  @AppKit.ns_app().stop()
  wake_app()
}

///|
pub fn install_menu(
  app : @AppKit.NSApplication,
  title : String,
) -> @AppKit.NSMenu {
  let bar = @AppKit.NSMenu::new()
  let app_item = @AppKit.NSMenuItem::new()
  bar.add_item(app_item)
  let menu = @AppKit.NSMenu::new()
  let quit = @AppKit.NSMenuItem::alloc().init_with_title(
    ns("Quit \{title}"),
    action=Some(@Objc2Runtime.sel_register(b"terminate:")),
    key_equivalent=ns("q"),
  )
  menu.add_item(quit)
  app_item.set_submenu(Some(menu))
  app.set_main_menu(Some(bar))
  bar
}

///|
priv struct App[E] {
  gpu : @backend.CocosGpu
  director : @director.Director[E]
  gamepad : &@caps_gamepad.GamepadDriver?
  // Previous poll per pad index: (button bitmask, axis values).
  gamepad_prev : Ref[Map[Int32, (Int32, Array[Double])]]
  design : @math.Size
  clear : @math.Color
  window : @AppKit.NSWindow
  content : @AppKit.NSView
  view : @AppKit.NSView
  seconds : Double
  started : Ref[Double]
  last : Ref[Double]
  frames : Ref[Int32]
  tick_ms : Ref[Double]
  submit_ms : Ref[Double]
}

///|
fn[E] App::tick_at(self : App[E], ts_ms : Double) -> Unit {
  // Fill the window, then sync the GPU surface to the view's backing size.
  self.view.set_frame(self.content.bounds())
  let bounds = self.view.bounds()
  let scale = {
    let s = self.window.backing_scale_factor()
    if s > 0.0 {
      s
    } else {
      2.0
    }
  }
  self.gpu.sync_size(bounds.size.width, bounds.size.height, scale)

  if self.started.val == 0.0 {
    self.started.val = ts_ms
    self.last.val = ts_ms
  }
  let dt = ((ts_ms - self.last.val) / 1000.0).min(0.25).max(0.0)
  self.last.val = ts_ms
  self.frames.val += 1

  self.poll_gamepad()

  let t0 = @Foundation.NSProcessInfo::process_info().system_uptime()
  @core.frame_with(
    self.gpu.viewport(),
    self.director,
    design=self.design,
    clear=self.clear,
    dt~,
    submit=plan => self.gpu.submit(plan),
  )
  let t1 = @Foundation.NSProcessInfo::process_info().system_uptime()
  self.submit_ms.val += (t1 - t0) * 1000.0

  if self.seconds > 0.0 && (ts_ms - self.started.val) / 1000.0 >= self.seconds {
    let n = self.frames.val.to_double().max(1.0)
    println(
      "cocos-app: auto-quit after \{self.frames.val} frames (\{self.seconds}s limit), avg tick=\{(self.tick_ms.val / n)}ms submit(batch+gpu)=\{(self.submit_ms.val / n)}ms",
    )
    stop_app()
  }
}

///|
/// Poll the injected caps gamepad driver (if any) and forward button
/// edges / axis moves into the director as
/// `GamepadDown`/`GamepadUp`/`GamepadAxis` events. Axes are posted
/// deadzoned (caps snapshot convention) and only on change.
///
/// This deliberately mirrors `UiCore`'s `UiPlayground::poll_gamepad`
/// (`UiCore/playground.mbt`): `BackendMacos` stays below `UiCore` in
/// the dependency graph (importing it here would pull the embedded
/// playground into the standalone host), so the small poll-diff is
/// duplicated — keep the two in sync. Threshold `0.5` comes from
/// `GamepadSnapshot::is_pressed`; deadzone from `snapshot.axis`.
fn[E] App::poll_gamepad(self : App[E]) -> Unit {
  match self.gamepad {
    Some(driver) => {
      if !driver.is_supported() {
        return
      }
      let pads = driver.poll_pads()
      let seen : Array[Int32] = []
      for pad in pads {
        if !pad.connected {
          continue
        }
        seen.push(pad.index)
        let (prev_mask, prev_axes) = match
          self.gamepad_prev.val.get(pad.index) {
          Some(v) => v
          None => (0, [0.0, 0.0, 0.0, 0.0])
        }
        let mut mask = 0
        for i in 0..<16 {
          if pad.is_pressed(i) {
            mask = mask | (1 << i)
          }
        }
        for i in 0..<16 {
          let bit = 1 << i
          let now = (mask & bit) != 0
          let was = (prev_mask & bit) != 0
          match (was, now) {
            (false, true) =>
              match @input.GamepadButton::from_index(i) {
                Some(b) =>
                  self.director.post(
                    @input.GamepadDown(index=pad.index, button=b),
                  )
                None => ()
              }
            (true, false) =>
              match @input.GamepadButton::from_index(i) {
                Some(b) =>
                  self.director.post(
                    @input.GamepadUp(index=pad.index, button=b),
                  )
                None => ()
              }
            _ => ()
          }
        }
        for a in 0..<4 {
          let v = pad.axis(a)
          if (v - prev_axes[a]).abs() > 0.001 {
            match @input.GamepadAxis::from_index(a) {
              Some(ax) =>
                self.director.post(
                  @input.GamepadAxis(index=pad.index, axis=ax, value=v),
                )
              None => ()
            }
          }
          prev_axes[a] = v
        }
        self.gamepad_prev.val[pad.index] = (mask, prev_axes)
      }
      // Pads that vanished since the last poll: release held buttons.
      let gone : Array[Int32] = []
      for idx in self.gamepad_prev.val.keys().collect() {
        let (mask, _axes) = self.gamepad_prev.val
          .get(idx)
          .unwrap_or((0, [0.0, 0.0, 0.0, 0.0]))
        if !seen.contains(idx) && mask != 0 {
          gone.push(idx)
        }
      }
      for idx in gone {
        let (mask, _axes) = self.gamepad_prev.val
          .get(idx)
          .unwrap_or((0, [0.0, 0.0, 0.0, 0.0]))
        for i in 0..<16 {
          if (mask & (1 << i)) != 0 {
            match @input.GamepadButton::from_index(i) {
              Some(b) =>
                self.director.post(@input.GamepadUp(index=idx, button=b))
              None => ()
            }
          }
        }
        self.gamepad_prev.val.remove(idx)
      }
    }
    None => ()
  }
}

///|
fn post_pointer(
  sink : Ref[(@input.InputEvent) -> Unit],
  r : @AppKit.NSResponder,
  ev : @AppKit.NSEvent,
  kind : Int32,
) -> Unit {
  let view = @AppKit.NSView::from_object(r.as_object())
  let p = view.convert_point_from_view(ev.location_in_window())
  // Director expects screen-point coords (origin top-left, y down; see
  // Camera2D::screen_to_world). AppKit reports y-up points for a
  // non-flipped view, so flip against the view height — points here
  // match the camera viewport units (viewport_pts). A flipped view
  // already reports top-left points and passes through unchanged.
  let pos = if view.is_flipped() {
    @math.Vec2(p.x, p.y)
  } else {
    @math.Vec2(p.x, view.bounds().size.height - p.y)
  }
  let event = match kind {
    0 => @input.PointerDown(id=0, pos~)
    1 => @input.PointerMove(id=0, pos~)
    _ => @input.PointerUp(id=0, pos~)
  }
  (sink.val)(event)
}

///|
fn post_key(
  sink : Ref[(@input.InputEvent) -> Unit],
  ev : @AppKit.NSEvent,
) -> Unit {
  let key : @input.Key = match ev.key_code() {
    53 => @input.Escape
    49 => @input.Space
    36 | 76 => @input.Enter
    123 => @input.Left
    124 => @input.Right
    125 => @input.Down
    126 => @input.Up
    48 => @input.Tab
    51 => @input.Backspace
    56 | 60 => @input.Shift
    59 | 62 => @input.Control
    58 | 61 => @input.Alt
    _ => {
      let chars = ev.characters_ignoring_modifiers().unwrap_or("").to_lower()
      match chars.iter().next() {
        Some(ch) => @input.Char(ch)
        None => @input.Other("unknown")
      }
    }
  }
  (sink.val)(@input.KeyDown(key, repeat=ev.is_a_repeat()))
  if key == @input.Escape {
    stop_app()
  }
}

///|
fn make_game_view(
  sink : Ref[(@input.InputEvent) -> Unit],
  frame : @CoreFoundation.CGRect,
) -> @AppKit.NSView {
  let decl = @AppKit.NSView::subclass("CocosAppGameView").with_const_bool(
      "mouseDownCanMoveWindow", false,
    )
    |> @AppKit.NSResponder::on_mouse_down(fn(r, ev) {
      post_pointer(sink, r, ev, 0)
    })
    |> @AppKit.NSResponder::on_mouse_dragged(fn(r, ev) {
      post_pointer(sink, r, ev, 1)
    })
    |> @AppKit.NSResponder::on_mouse_up(fn(r, ev) {
      post_pointer(sink, r, ev, 2)
    })
    |> @AppKit.NSResponder::on_key_down(fn(_r, ev) { post_key(sink, ev) })
    |> @AppKit.NSResponder::on_accepts_first_responder(fn(_r) { true })
  match
    decl.instance_with(fn(o) {
      Some(@AppKit.NSView::from_object(o).init_with_frame(frame).as_object())
    }) {
    Some(obj) => @AppKit.NSView::from_object(obj)
    None => abort("failed to create game view instance")
  }
}

///|
pub fn schedule_tick(controller : @Objc2Runtime.Object) -> @Foundation.NSTimer {
  let timer = @Foundation.NSTimer::scheduled_timer_with_time_interval_target(
    1.0 / 60.0,
    @Foundation.NSObject::from_object(controller),
    selector=@Objc2Runtime.sel_register(b"tick:"),
    user_info=None,
    repeats=true,
  )
  let rl = @Foundation.NSRunLoop::main_run_loop()
  match @Foundation.NSRunLoop::common_modes() {
    Some(mode) => rl.add_timer(timer, for_mode=mode)
    None => ()
  }
  wake_app()
  timer
}

///|
/// Run a `Director` in an AppKit window backed by a `CAMetalLayer` WebGPU
/// surface. Mirrors upstream `run_game` semantics (camera fit, fixed
/// timestep inside `Director`, pure draw-command transitions).
/// `seconds > 0` auto-quits after that many seconds (CI/smoke runs).
pub fn[E] run_game(
  gpu : @backend.CocosGpu,
  director : @director.Director[E],
  design~ : @math.Size,
  clear~ : @math.Color = @math.black,
  title~ : String = "Cocos MBT Playground",
  seconds~ : Double = 0.0,
  gamepad? : &@caps_gamepad.GamepadDriver,
) -> Unit {
  @core.prepare_with(gpu.viewport(), director, design~)

  let app_ns = @AppKit.ns_app()
  ignore(
    app_ns.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::regular(),
    ),
  )
  let menu = install_menu(app_ns, title)

  let style = @AppKit.NSWindowStyleMask::titled() |
    @AppKit.NSWindowStyleMask::closable() |
    @AppKit.NSWindowStyleMask::miniaturizable() |
    @AppKit.NSWindowStyleMask::resizable()
  let win_w = (design.width * 2.0).max(320.0)
  let win_h = (design.height * 2.0).max(240.0)
  let win = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(120.0, 120.0, win_w, win_h),
    style,
  )
  win.set_title(title)
  win.set_content_min_size(@CoreFoundation.CGSize::new(320.0, 240.0))
  let content = match win.content_view() {
    Some(v) => v
    None => abort("window has no content view")
  }

  // Input sink: handlers post platform events; Director converts
  // screen points to world coordinates via the fitted camera.
  let sink : Ref[(@input.InputEvent) -> Unit] = {
    val: ev => director.post(ev),
  }
  let view = make_game_view(sink, content.bounds())
  view.set_wants_layer(true)
  view.set_layer(Some(gpu.layer().as_calayer()))
  view.set_layer_contents_redraw_policy(@AppKit.NSViewLayerContentsRedrawNever)
  view.set_frame(content.bounds())
  content.add_subview(view)

  let app : App[E] = {
    gpu,
    director,
    gamepad,
    gamepad_prev: { val: Map([]), },
    design,
    clear,
    window: win,
    content,
    view,
    seconds,
    started: { val: 0.0, },
    last: { val: 0.0, },
    frames: { val: 0, },
    tick_ms: { val: 0.0, },
    submit_ms: { val: 0.0, },
  }

  // Controller: tick timer + window-close/app-launch delegates.
  let decl = @Objc2Runtime.ClassDecl::anonymous()
    |> @AppKit.NSWindowDelegate::on_window_will_close(fn(_me, _note) {
      stop_app()
    })
    |> @AppKit.NSApplicationDelegate::on_application_did_finish_launching(fn(
      _me,
      _note,
    ) {
      @AppKit.ns_app().activate_ignoring_other_apps(true)
    })
  let (controller, controller_obj) = match decl.instance() {
    Some(obj) => (@Foundation.NSObject::from_object(obj), obj)
    None => abort("failed to create controller instance")
  }
  win.set_delegate(Some(@AppKit.NSWindowDelegate::from_object(controller_obj)))
  app_ns.set_delegate(
    Some(@AppKit.NSApplicationDelegate::from_object(controller_obj)),
  )

  win.make_key_and_order_front()
  ignore(win.make_first_responder(Some(view.as_nsresponder())))
  // Vsync pacing from the view's CADisplayLink (auto-paused while the
  // window is occluded); an NSTimer would be coalesced by macOS for
  // background apps and cap the frame rate.
  let display_sub = view.on_display_frame(
    fn(ts_ms) { app.tick_at(ts_ms) },
    preferred_frame_rate_range=@QuartzCore.CAFrameRateRange::new(
      60.0, 120.0, 120.0,
    ),
  )
  app_ns.run()
  display_sub.cancel()
  ignore(menu)
  ignore(controller)
}
