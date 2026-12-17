///|
/// macOS shell for the embedded playground: owns the `NSWindow`,
/// `AppKitSurface` session, `ui:custom:gpu` registration, keyboard
/// monitor, and display-link subscription; all page/engine state lives
/// in `@core.UiPlayground`.

///|
/// Run the embedded playground: own the `NSWindow` + `AppKitSurface` +
/// session, register the `ui:custom:gpu` surface plugin, show the menu,
/// and drive engine ticks from a timer until the window closes.
fn key_from_code(code : UInt16, chars : String) -> @input.Key {
  match code {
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
    _ =>
      match chars.to_lower().iter().next() {
        Some(ch) if chars.length() == 1 => @input.Char(ch)
        _ => @input.Other(chars)
      }
  }
}

///|
pub fn run(
  title~ : String = "Cocos MBT Playground (UI host)",
  seconds~ : Double = 0.0,
  start_page~ : String = "",
) -> Unit {
  @imghost.install_imageio_decoder()
  @httphost.install_caps_http_fetcher()
  @vidhost.install_macos_video_provider()
  let app_ns = @AppKit.ns_app()
  ignore(
    app_ns.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::regular(),
    ),
  )
  let menu = @backend_macos.install_menu(app_ns, title)

  let style = @AppKit.NSWindowStyleMask::titled() |
    @AppKit.NSWindowStyleMask::closable() |
    @AppKit.NSWindowStyleMask::miniaturizable() |
    @AppKit.NSWindowStyleMask::resizable()
  let win = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(120.0, 120.0, 960.0, 640.0),
    style,
  )
  win.set_title(title)
  win.set_content_min_size(@CoreFoundation.CGSize::new(640.0, 420.0))

  let surface = @HostAppKit.AppKitSurface::new(win)
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let gp_driver = @caps_apple.AppleGamepadDriver::new()
  let playground = @core.UiPlayground::new(
    session,
    seconds~,
    gamepad=(gp_driver : &@caps_gamepad.GamepadDriver),
    make_audio=fn() -> &@game.AudioDriver {
      (@acaps.Driver::new_macos() : &@game.AudioDriver)
    },
    on_quit=@backend_macos.stop_app,
  )
  let registry = @HostAppKit.register_gpu_view(
    surface,
    session,
    on_surface_ready=fn(ev) {
      playground.on_surface_ready(
        ev.metal_layer,
        ev.pixel_width,
        ev.pixel_height,
        ev.scale,
      )
    },
    on_surface_resize=fn(ev) {
      playground.on_resize_dims(ev.pixel_width, ev.pixel_height, ev.scale)
    },
    on_surface_destroy=fn(_id, _handle) { playground.on_destroy_surface() },
  )
  ignore(
    session.add_global_event_sink(fn(id, ev) { playground.on_event(id, ev) }),
  )
  playground.build_menu()
  match start_page {
    "game" | "fireworks" => playground.show_game()
    "three" => playground.show_three()
    "video" => playground.show_video()
    "gltf" => playground.show_gltf()
    "defender" => playground.show_defender()
    "configurator" => playground.show_configurator()
    _ => ()
  }

  let decl = @Objc2Runtime.ClassDecl::anonymous()
    |> @AppKit.NSWindowDelegate::on_window_will_close(fn(_me, _note) {
      @backend_macos.stop_app()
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
  // Frame pacing belongs to the host: the surface root view's
  // CADisplayLink drives engine ticks (vsync-locked, automatically
  // paused while the window is occluded), replacing the standalone
  // host's NSTimer (which macOS coalesces for background apps).
  let display_sub = surface
    .root_nsview()
    .on_display_frame(
      fn(ts_ms) { playground.tick_at(ts_ms) },
      preferred_frame_rate_range=@QuartzCore.CAFrameRateRange::new(
        60.0, 120.0, 120.0,
      ),
    )
  // Host-level keyboard policy: while the game page is up, the host
  // intercepts key-downs first (the canvas view does not reliably hold
  // first-responder status inside the retained tree), forwards them to
  // the director, and consumes them; Esc also returns to the menu.
  // On the menu page events pass through untouched.
  let key_sub = @AppKit.NSEvent::on_local_events(
    @AppKit.NSEventMask::key_down(),
    fn(ev) {
      match playground.page.val {
        Game | Three | Video | Gltf | Defender | Configurator => {
          let key = key_from_code(
            ev.key_code(),
            ev.characters_ignoring_modifiers().unwrap_or(""),
          )
          playground.dbg(
            "monitor keydown code=\{ev.key_code()} chars=\{ev.characters_ignoring_modifiers().unwrap_or("")}",
          )
          match playground.active_director() {
            Some(director) => {
              director.post(@input.KeyDown(key, repeat=ev.is_a_repeat()))
              if key == @input.Escape {
                playground.show_menu()
              }
            }
            None => ()
          }
          None
        }
        Menu => Some(ev)
      }
    },
  )
  playground.set_display_sub(display_sub)
  app_ns.run()
  key_sub.cancel()
  display_sub.cancel()
  ignore(registry)
  session.dispose()
  ignore(menu)
  ignore(controller)
}
