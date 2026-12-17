///|
/// macOS shell for the embedded playground: owns the `NSWindow`,
/// `AppKitSurface` session, shared `WebGpuCanvasHub`, `ui:custom:gpu`
/// registration, keyboard monitor, and `start_frame_loop`.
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
  let text_raster = @HostAppleCg.CoreTextCanvasText::new()
  let gpu_hub = @HostWebGPU.WebGpuCanvasHub::new(text=text_raster)
  let debug_path = @env.get_env_var("COCOS_APP_DEBUG_LOG").unwrap_or("")
  let debug_lines : Array[String] = []
  let caps = @uicore.GameCaps::new(
    open_gpu=fn(ev, cb) {
      let res : Result[&@core.GameGpu, String] = match
        gpu_hub.acquire_engine_surface(
          ev.host_node_id,
          ev.surface,
          ev.pixel_width,
          ev.pixel_height,
        ) {
        Ok(handle) =>
          Ok(
            (
              @wgpu_native.NativeEngineGpu::new(
                handle,
                ev.pixel_width,
                ev.pixel_height,
                ev.scale,
                text=text_raster,
              ) : &@core.GameGpu),
          )
        Err(e) => Err(e)
      }
      cb(res)
    },
    make_audio=fn() -> &@game.AudioDriver {
      (@acaps.Driver::new_macos() : &@game.AudioDriver)
    },
    gamepad=(gp_driver : &@caps_gamepad.GamepadDriver),
    on_quit=@backend_macos.stop_app,
    on_log=fn(msg) {
      if debug_path.is_empty() {
        return
      }
      debug_lines.push(msg)
      let bytes = @utf8.encode(debug_lines.join("\n") + "\n")
      let data = @Foundation.NSData::data_with_bytes(
        bytes,
        length=bytes.length().to_uint64(),
      )
      ignore(data.write_to_file(debug_path, atomically=true))
    },
  )
  let pages = @uicore.PageFactories::new(
    attach_three=fn(gpu, ev, controls) {
      @gamenative.build_three_demo_direct(
        gpu,
        ev.width,
        ev.height,
        ev.scale,
        orbit=controls,
      )
    },
    attach_video=fn(gpu) {
      @gamenative.build_video_demo(gpu, @vidhost.macos_video_driver())
    },
    attach_gltf=fn(gpu, ev, controls) {
      @gamenative.build_gltf_demo_direct(
        gpu,
        ev.width,
        ev.height,
        ev.scale,
        orbit=controls,
      )
    },
    attach_defender=fn(gpu, audio) {
      @gamenative.build_defender(
        gpu,
        audio,
        video=Some(@vidhost.macos_video_driver()),
      )
    },
    attach_configurator=fn(gpu, ev, controls, audio) {
      let (d, on_resize, state, cycle, on_dispose) = @gamenative.build_configurator_direct(
        gpu,
        ev.width,
        ev.height,
        ev.scale,
        orbit=controls,
        audio~,
      )
      (
        d,
        on_resize,
        fn() { @gamenative.configurator_status_label(state) },
        cycle,
        on_dispose,
      )
    },
  )
  let playground = @uicore.UiPlayground::new(session, caps, pages~, seconds~)
  let registry = @HostAppKit.register_gpu_view(
    surface,
    session,
    on_gpu_ready=fn(ev) { playground.on_gpu_surface_ready(ev) },
    on_gpu_resize=fn(ev) { playground.on_gpu_surface_resize(ev) },
    on_surface_destroy=fn(_id, _handle) { playground.on_gpu_surface_destroy() },
  )
  ignore(
    session.add_global_event_sink(fn(id, ev) { playground.on_event(id, ev) }),
  )
  playground.build_menu()
  playground.show_page_by_name(start_page)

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
  let stop_loop = surface.start_frame_loop(fn(ts_ms) {
    playground.tick_at(ts_ms)
  })
  playground.set_cancel_display(stop_loop)
  let key_sub = @AppKit.NSEvent::on_local_events(
    @AppKit.NSEventMask::key_down(),
    fn(ev) {
      match playground.page.val {
        Menu => Some(ev)
        _ => {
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
      }
    },
  )
  app_ns.run()
  key_sub.cancel()
  playground.stop_display()
  ignore(registry)
  session.dispose()
  gpu_hub.destroy()
  ignore(menu)
  ignore(controller)
}
