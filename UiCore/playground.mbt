///|
/// `UiPlayground` core — platform-neutral state machine for the embedded
/// playground (Menu -> Game page, engine attach/reattach, input routing,
/// frame stepping). Host shells (UiGameHost on macOS AppKit,
/// UiGameHostIos on iOS UIKit) own the window/runloop and forward
/// surface callbacks (`on_surface_ready`/`on_resize_dims`/
/// `on_destroy_surface`) and display-link ticks (`tick_at`) here.
///
/// Ownership follows the platform-view pattern (MTKView / Flutter
/// PlatformView): the UI host owns the window, runloop, layout, and the
/// `CAMetalLayer` surface lifecycle; the engine owns exactly one frame
/// of work per host tick and all GPU resources scoped to the surface.
///
/// Lifecycle notes:
/// - Surface destroy freezes the retained `Director` (`set_paused`);
///   the next surface rebinds fresh textures (`@game.rebind`) and
///   resumes in place — scene, actions, and scripts survive.
/// - Frame pacing comes from the host's display link (`tick_at`
///   timestamps), not a timer.
/// - Keyboard events are forwarded to the director (Esc also returns
///   to the menu).
pub enum Page {
  Menu
  Game
  Three
  Video
  Gltf
  Defender
  Configurator
}

///|
pub struct UiPlayground {
  priv session : @UiHost.UiHostSession[Int32]
  page : Ref[Page]
  priv container : Ref[Int32]
  priv start_btn : Ref[Int32]
  priv three_btn : Ref[Int32]
  priv video_btn : Ref[Int32]
  priv gltf_btn : Ref[Int32]
  priv defender_btn : Ref[Int32]
  priv configurator_btn : Ref[Int32]
  priv configurator_status : Ref[Int32]
  priv configurator_last_label : Ref[String]
  priv back_btn : Ref[Int32]
  priv pause_btn : Ref[Int32]
  priv gpu_node : Ref[Int32]
  priv gpu : Ref[@backend.CocosGpu?]
  game_session : Ref[@game.Session?]
  priv three_director : Ref[@director.Director[Unit]?]
  priv three_resize : Ref[((Double, Double, Double) -> Unit)?]
  // Page-owned orbit camera for the three/GLTF direct-present
  // pages: fed by the Pan/Scroll arms, applied by the demo's
  // animation step. Created on attach, cleared on surface destroy.
  priv orbit : Ref[@orbit.OrbitControls?]
  priv video_director : Ref[@director.Director[Unit]?]
  priv gltf_director : Ref[@director.Director[Unit]?]
  priv gltf_resize : Ref[((Double, Double, Double) -> Unit)?]
  priv defender_director : Ref[@director.Director[Unit]?]
  priv configurator_director : Ref[@director.Director[Unit]?]
  priv configurator_resize : Ref[((Double, Double, Double) -> Unit)?]
  priv configurator_state : Ref[@gamenative.ConfiguratorState?]
  priv configurator_cycle : Ref[(() -> Unit)?]
  priv audio : Ref[&@game.AudioDriver?]
  priv make_audio : Ref[(() -> &@game.AudioDriver)?]
  priv gamepad : Ref[&@caps_gamepad.GamepadDriver?]
  // Previous poll per pad index: (button bitmask, axis values).
  priv gamepad_prev : Ref[Map[Int32, (Int32, Array[Double])]]
  priv paused : Ref[Bool]
  priv last : Ref[Double]
  priv started : Ref[Double]
  priv frames : Ref[Int32]
  priv seconds : Double
  priv on_quit : Ref[(() -> Unit)?]
  priv display_sub : Ref[@Objc2Runtime.Subscription?]
  priv debug_path : String
  priv debug_lines : Ref[Array[String]]
}

///|
/// Append-only debug log to `$COCOS_APP_DEBUG_LOG` (no-op when unset).
/// stdout is block-buffered in this process, so lifecycle diagnostics go
/// to a file instead.
pub fn UiPlayground::dbg(self : UiPlayground, msg : String) -> Unit {
  if self.debug_path.is_empty() {
    return
  }
  self.debug_lines.val.push(msg)
  let text = self.debug_lines.val.join("\n") + "\n"
  let bytes = @utf8.encode(text)
  let data = @Foundation.NSData::data_with_bytes(
    bytes,
    length=bytes.length().to_uint64(),
  )
  ignore(data.write_to_file(self.debug_path, atomically=true))
}

///|
fn label(
  session : @UiHost.UiHostSession[Int32],
  text : String,
  class : String,
) -> Int32 {
  let id = session.create_node(Label)
  session.set_prop(id, Text(text))
  session.set_class(id, class)
  id
}

///|
fn button(
  session : @UiHost.UiHostSession[Int32],
  title : String,
  class : String,
) -> Int32 {
  let id = session.create_node(Button)
  session.set_prop(id, Title(title))
  session.set_class(id, class)
  session.set_node_events(id, true)
  id
}

///|
/// The engine director for the current engine page (fireworks session
/// or the three.js component), if one is built.
pub fn UiPlayground::active_director(
  self : UiPlayground,
) -> @director.Director[Unit]? {
  match self.page.val {
    Game =>
      match self.game_session.val {
        Some(sess) => Some(sess.director())
        None => None
      }
    Three => self.three_director.val
    Video => self.video_director.val
    Gltf => self.gltf_director.val
    Defender => self.defender_director.val
    Configurator => self.configurator_director.val
    Menu => None
  }
}

///|
fn UiPlayground::remove_container(self : UiPlayground) -> Unit {
  let cid = self.container.val
  if cid >= 0 {
    let root = self.session.root_node()
    match self.session.get_node(cid) {
      Some(node) => self.session.remove_child_nodes(root, node)
      None => ()
    }
    self.container.val = -1
  }
}

///|
pub fn UiPlayground::build_menu(self : UiPlayground) -> Unit {
  let session = self.session
  session.begin_batch()
  let root_id = session.root_node().id
  let container = session.create_node(VStack)
  session.set_class(
    container, "w-full h-full flex flex-col items-center justify-center gap-6 pt-12",
  )
  let title = label(session, "Cocos MBT Playground", "text-3xl font-bold")
  let sub = label(
    session, "Fireworks as a ui:custom:gpu component", "text-base text-neutral-500",
  )
  let start = button(session, "Start Fireworks", "px-8 py-3")
  let three = button(session, "Start Three Ocean", "px-8 py-3")
  let video_btn = button(session, "Start Video (caps)", "px-8 py-3")
  let gltf_btn = button(session, "Start GLTF Showroom", "px-8 py-3")
  let defender_btn = button(session, "Start Defender", "px-8 py-3")
  let configurator_btn = button(session, "Start Configurator", "px-8 py-3")
  let hint = label(
    session, "Click Start, then tap the sky to launch rockets.", "text-sm text-neutral-400",
  )
  let hint3 = label(
    session, "Three.js ocean as a ui:custom:gpu component (same host, shared GPU device).", "text-sm text-neutral-400",
  )
  session.insert_before(root_id, container)
  session.insert_before(container, title)
  session.insert_before(container, sub)
  session.insert_before(container, start)
  session.insert_before(container, three)
  session.insert_before(container, video_btn)
  session.insert_before(container, gltf_btn)
  session.insert_before(container, defender_btn)
  session.insert_before(container, configurator_btn)
  session.insert_before(container, hint)
  session.insert_before(container, hint3)
  session.end_batch()
  self.container.val = container
  self.start_btn.val = start
  self.three_btn.val = three
  self.video_btn.val = video_btn
  self.gltf_btn.val = gltf_btn
  self.defender_btn.val = defender_btn
  self.configurator_btn.val = configurator_btn
  self.configurator_status.val = -1
  self.back_btn.val = -1
  self.pause_btn.val = -1
  self.gpu_node.val = -1
  self.page.val = Menu
}

///|
fn UiPlayground::build_engine_page(
  self : UiPlayground,
  page : Page,
  status_text : String,
) -> Unit {
  let session = self.session
  session.begin_batch()
  let root_id = session.root_node().id
  let container = session.create_node(VStack)
  session.set_class(container, "w-full h-full flex flex-col pt-12")
  let overlay = session.create_node(HStack)
  session.set_class(
    overlay, "w-full h-14 flex flex-row items-center gap-3 px-4",
  )
  let back = button(session, "Back", "px-4 py-2")
  let pause = button(session, "Pause", "px-4 py-2")
  let status = match page {
    Configurator => button(session, status_text, "px-3 py-1 text-sm")
    _ => label(session, status_text, "text-sm")
  }
  session.insert_before(overlay, back)
  session.insert_before(overlay, pause)
  session.insert_before(overlay, status)
  let gpu_node = session.create_node(Custom("gpu"))
  session.set_class(gpu_node, "w-full flex-1")
  session.set_node_events(gpu_node, true)
  // UIKit-mechanism input path: with pan enabled the session owns the
  // gpu node's pointer stream and emits Pan(phase, gesture) instead of
  // raw PointerDown/Move/Up (`sync_pan_recognizer` in UiHost session).
  // Threshold 0 so `PanRecognizer::on_down` emits Start immediately:
  // the default threshold (10) only claims after movement, and a tap
  // (down+up) then emits nothing (`on_up` returns None unclaimed),
  // which would swallow fireworks taps. With 0 a tap is Start+End and
  // a drag is Start/Move.../End.
  session.set_prop(gpu_node, PanEnabled(true))
  session.set_prop(gpu_node, PanThreshold(0.0))
  session.insert_before(container, overlay)
  session.insert_before(container, gpu_node)
  session.insert_before(root_id, container)
  // NOTE: surface ready/resize callbacks fire synchronously during the
  // end_batch flush below — page/node state must be visible before it.
  self.container.val = container
  self.back_btn.val = back
  self.pause_btn.val = pause
  self.gpu_node.val = gpu_node
  self.configurator_status.val = status
  self.page.val = page
  session.end_batch()
}

///|
pub fn UiPlayground::show_game(self : UiPlayground) -> Unit {
  self.dbg("show_game: mounting canvas page")
  self.remove_container()
  self.paused.val = false
  self.build_engine_page(Game, "Tap the sky to launch rockets")
  println("UiPlayground: game page mounted, waiting for surface…")
}

///|
pub fn UiPlayground::show_three(self : UiPlayground) -> Unit {
  self.dbg("show_three: mounting three ocean page")
  self.remove_container()
  self.paused.val = false
  self.build_engine_page(Three, "Three.js ocean — shared GPU device")
  println("UiPlayground: three page mounted, waiting for surface…")
}

///|
pub fn UiPlayground::show_video(self : UiPlayground) -> Unit {
  self.dbg("show_video: mounting caps video page")
  self.remove_container()
  self.paused.val = false
  self.build_engine_page(Video, "caps video — AVFoundation frames")
  println("UiPlayground: video page mounted, waiting for surface…")
}

///|
pub fn UiPlayground::show_gltf(self : UiPlayground) -> Unit {
  self.dbg("show_gltf: mounting GLTF showroom page")
  self.remove_container()
  self.paused.val = false
  self.build_engine_page(Gltf, "GLTF showroom — three loaders on caps host")
  println("UiPlayground: GLTF showroom page mounted, waiting for surface…")
}

///|
pub fn UiPlayground::show_defender(self : UiPlayground) -> Unit {
  self.dbg("show_defender: mounting Orbit Defender page")
  self.remove_container()
  self.paused.val = false
  self.build_engine_page(Defender, "Orbit Defender — lane defense (drag/WASD/stick, Space fire)")
  println("UiPlayground: defender page mounted, waiting for surface…")
}

///|
pub fn UiPlayground::show_configurator(self : UiPlayground) -> Unit {
  self.dbg("show_configurator: mounting Aurora Lamp Configurator page")
  self.remove_container()
  self.paused.val = false
  self.build_engine_page(
    Configurator,
    "Aurora Pearl · Warm 2700K · auto-rotate on · keys 1-4 finishes, 5 temp, Space spin, R reset",
  )
  println("UiPlayground: configurator page mounted, waiting for surface…")
}

///|
pub fn UiPlayground::show_menu(self : UiPlayground) -> Unit {
  // Detach the GPU surface but retain the session: the director freezes
  // (paused) and resumes on the next mount after texture rebind.
  match self.active_director() {
    Some(d) => d.set_paused(true)
    None => ()
  }
  self.gpu.val = None
  self.remove_container()
  self.build_menu()
  println("UiPlayground: back to menu")
}

///|
///|
/// Video component attach: build a fresh video demo director on
/// this surface's device. Like three, its textures are
/// device-bound, so it rebuilds per surface instead of retaining.
fn UiPlayground::attach_video(
  self : UiPlayground,
  layer : @QuartzCore.CAMetalLayer,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  match self.gpu.val {
    Some(_) => ()
    None => {
      let gpu = @backend.CocosGpu::new_with_layer(
        layer,
        px_w.reinterpret_as_uint(),
        px_h.reinterpret_as_uint(),
        scale~,
      )
      let d = @gamenative.build_video_demo(gpu)
      @core.prepare_with(gpu.viewport(), d, design=@game.three_design)
      self.video_director.val = Some(d)
      self.gpu.val = Some(gpu)
      println(
        "UiPlayground: video surface ready \{px_w}x\{px_h} @\{scale}x, caps video attached",
      )
      self.dbg("attach_video: px=\{px_w}x\{px_h} scale=\{scale}")
    }
  }
}

///|
/// three.js component attach: build a fresh direct-present demo
/// director on this surface's device/canvas. three GPU resources are
/// bound to the device wrapper they were created on, so unlike the
/// fireworks session the three director is not retained across surface
/// loss — it is dropped on destroy and rebuilt here (one PMREM bake).
fn UiPlayground::attach_three(
  self : UiPlayground,
  layer : @QuartzCore.CAMetalLayer,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  match self.gpu.val {
    Some(_) => ()
    None => {
      let gpu = @backend.CocosGpu::new_with_layer(
        layer,
        px_w.reinterpret_as_uint(),
        px_h.reinterpret_as_uint(),
        scale~,
      )
      let w_pt = px_w.to_double() / scale
      let h_pt = px_h.to_double() / scale
      // Adopt the demo setup's initial camera pose (70, 24, 130)
      // looking at the knot (0, 22, 0); slow auto-rotate for ambience.
      let controls = @orbit.OrbitControls::spherical_from_position(
        (70.0, 24.0, 130.0),
        (0.0, 22.0, 0.0),
        auto_rotate_speed=0.15,
      )
      let (d, on_resize) = @gamenative.build_three_demo_direct(
        gpu,
        w_pt,
        h_pt,
        scale,
        orbit=controls,
      )
      @core.prepare_with(
        gpu.viewport(),
        d,
        design=@math.Size(w_pt, h_pt),
      )
      self.three_director.val = Some(d)
      self.three_resize.val = Some(on_resize)
      self.orbit.val = Some(controls)
      self.gpu.val = Some(gpu)
      println(
        "UiPlayground: three surface ready \{px_w}x\{px_h} @\{scale}x, ocean attached (direct present)",
      )
      self.dbg("attach_three: px=\{px_w}x\{px_h} scale=\{scale}")
    }
  }
}

///|
/// GLTF showroom attach: build a fresh direct-present showroom
/// director on this surface's device/canvas (like three, its GPU
/// resources are device-bound, so it rebuilds per surface).
fn UiPlayground::attach_gltf(
  self : UiPlayground,
  layer : @QuartzCore.CAMetalLayer,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  match self.gpu.val {
    Some(_) => ()
    None => {
      let gpu = @backend.CocosGpu::new_with_layer(
        layer,
        px_w.reinterpret_as_uint(),
        px_h.reinterpret_as_uint(),
        scale~,
      )
      let w_pt = px_w.to_double() / scale
      let h_pt = px_h.to_double() / scale
      // 3/4 view of the unit box at the origin; slow auto-rotate.
      let controls = @orbit.OrbitControls::spherical_from_position(
        (4.0, 3.0, 6.0),
        (0.0, 0.0, 0.0),
        auto_rotate_speed=0.15,
      )
      let (d, on_resize) = @gamenative.build_gltf_demo_direct(
        gpu,
        w_pt,
        h_pt,
        scale,
        orbit=controls,
      )
      @core.prepare_with(
        gpu.viewport(),
        d,
        design=@math.Size(w_pt, h_pt),
      )
      self.gltf_director.val = Some(d)
      self.gltf_resize.val = Some(on_resize)
      self.orbit.val = Some(controls)
      self.gpu.val = Some(gpu)
      println(
        "UiPlayground: GLTF surface ready \{px_w}x\{px_h} @\{scale}x, showroom attached (direct present)",
      )
      self.dbg("attach_gltf: px=\{px_w}x\{px_h} scale=\{scale}")
    }
  }
}

///|
/// Orbit Defender attach: build a fresh game director on this
/// surface's device (device-bound textures/video, rebuilt per
/// surface like the video page), with audio from the same injected
/// `make_audio` factory path the fireworks session uses.
fn UiPlayground::attach_defender(
  self : UiPlayground,
  layer : @QuartzCore.CAMetalLayer,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  match self.gpu.val {
    Some(_) => ()
    None => {
      let gpu = @backend.CocosGpu::new_with_layer(
        layer,
        px_w.reinterpret_as_uint(),
        px_h.reinterpret_as_uint(),
        scale~,
      )
      let audio : &@game.AudioDriver = match self.audio.val {
        Some(a) => a
        None => {
          let a : &@game.AudioDriver = match self.make_audio.val {
            Some(f) => f()
            None => @aaudio.Driver::new()
          }
          self.audio.val = Some(a)
          a
        }
      }
      let d = @gamenative.build_defender(gpu, audio)
      @core.prepare_with(
        gpu.viewport(),
        d,
        design=@gamenative.defender_design,
      )
      self.defender_director.val = Some(d)
      self.gpu.val = Some(gpu)
      println(
        "UiPlayground: defender surface ready \{px_w}x\{px_h} @\{scale}x, Orbit Defender attached",
      )
      self.dbg("attach_defender: px=\{px_w}x\{px_h} scale=\{scale}")
    }
  }
}

///|
/// Sync the clickable overlay status button with the live
/// configurator state (finish/temp/spin). Called on status presses
/// and after each direct-present tick (keys mutate the state inside
/// the director during `frame_with`).
fn UiPlayground::refresh_configurator_status(self : UiPlayground) -> Unit {
  match self.configurator_state.val {
    Some(state) => {
      let label = @gamenative.configurator_status_label(state)
      if label != self.configurator_last_label.val {
        self.configurator_last_label.val = label
        if self.configurator_status.val >= 0 {
          let session = self.session
          session.begin_batch()
          session.set_prop(self.configurator_status.val, Title(label))
          session.end_batch()
        }
      }
    }
    None => ()
  }
}

///|
/// Aurora Lamp Configurator attach: build a fresh direct-present
/// director on this surface's device/canvas (like three, its GPU
/// resources are device-bound, so it rebuilds per surface), with
/// the caps/macOS audio click driver from the injected factory.
fn UiPlayground::attach_configurator(
  self : UiPlayground,
  layer : @QuartzCore.CAMetalLayer,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  match self.gpu.val {
    Some(_) => ()
    None => {
      let gpu = @backend.CocosGpu::new_with_layer(
        layer,
        px_w.reinterpret_as_uint(),
        px_h.reinterpret_as_uint(),
        scale~,
      )
      let w_pt = px_w.to_double() / scale
      let h_pt = px_h.to_double() / scale
      let audio : &@game.AudioDriver = match self.audio.val {
        Some(a) => a
        None => {
          let a : &@game.AudioDriver = match self.make_audio.val {
            Some(f) => f()
            None => @aaudio.Driver::new()
          }
          self.audio.val = Some(a)
          a
        }
      }
      // 3/4 view of the lamp on its pedestal; slow auto-rotate
      // (the configurator state mirrors this initial spin state).
      let controls = @orbit.OrbitControls::spherical_from_position(
        (3.4, 2.1, 4.4),
        (0.0, 1.05, 0.0),
        auto_rotate_speed=0.35,
      )
      let (d, on_resize, state, cycle) = @gamenative.build_configurator_direct(
        gpu,
        w_pt,
        h_pt,
        scale,
        orbit=controls,
        audio=audio,
      )
      @core.prepare_with(
        gpu.viewport(),
        d,
        design=@math.Size(w_pt, h_pt),
      )
      self.configurator_director.val = Some(d)
      self.configurator_resize.val = Some(on_resize)
      self.configurator_state.val = Some(state)
      self.configurator_cycle.val = Some(cycle)
      self.configurator_last_label.val =
        @gamenative.configurator_status_label(state)
      self.orbit.val = Some(controls)
      self.gpu.val = Some(gpu)
      println(
        "UiPlayground: configurator surface ready \{px_w}x\{px_h} @\{scale}x, Aurora Lamp attached (direct present)",
      )
      self.dbg("attach_configurator: px=\{px_w}x\{px_h} scale=\{scale}")
    }
  }
}

fn UiPlayground::attach(
  self : UiPlayground,
  layer : @QuartzCore.CAMetalLayer,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  match self.gpu.val {
    Some(_) => ()
    None => {
      let gpu = @backend.CocosGpu::new_with_layer(
        layer,
        px_w.reinterpret_as_uint(),
        px_h.reinterpret_as_uint(),
        scale~,
      )
      match self.game_session.val {
        Some(sess) => {
          @game.rebind(sess, gpu)
          sess.director().set_paused(self.paused.val)
          self.dbg("rebind: session retained, textures re-uploaded")
        }
        None => {
          let audio : &@game.AudioDriver = match self.audio.val {
            Some(a) => a
            None => {
              // Host shells inject the platform driver (caps-native
              // on macOS); the app-local webaudio driver is the
              // fallback for shells that don't provide one.
              let a : &@game.AudioDriver = match self.make_audio.val {
                Some(f) => f()
                None => @aaudio.Driver::new()
              }
              self.audio.val = Some(a)
              a
            }
          }
          let sess = @game.build(gpu, audio)
          @core.prepare_with(
            gpu.viewport(),
            sess.director(),
            design=@game.design,
          )
          self.game_session.val = Some(sess)
        }
      }
      self.gpu.val = Some(gpu)
      println(
        "UiPlayground: surface ready \{px_w}x\{px_h} @\{scale}x, engine attached",
      )
      self.dbg("attach: px=\{px_w}x\{px_h} scale=\{scale}")
    }
  }
}

///|
pub fn UiPlayground::on_surface_ready(
  self : UiPlayground,
  layer : @QuartzCore.CAMetalLayer,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  match self.page.val {
    Game => self.attach(layer, px_w, px_h, scale)
    Three => self.attach_three(layer, px_w, px_h, scale)
    Video => self.attach_video(layer, px_w, px_h, scale)
    Gltf => self.attach_gltf(layer, px_w, px_h, scale)
    Defender => self.attach_defender(layer, px_w, px_h, scale)
    Configurator => self.attach_configurator(layer, px_w, px_h, scale)
    Menu => ()
  }
}

///|
pub fn UiPlayground::set_display_sub(
  self : UiPlayground,
  sub : @Objc2Runtime.Subscription,
) -> Unit {
  self.display_sub.val = Some(sub)
}

///|
pub fn UiPlayground::on_resize_dims(
  self : UiPlayground,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  match self.page.val {
    Game | Three | Video | Gltf | Defender | Configurator =>
      match self.gpu.val {
        Some(gpu) => {
          gpu.sync_size(
            px_w.to_double() / scale,
            px_h.to_double() / scale,
            scale,
          )
          match self.page.val {
            Three =>
              match self.three_resize.val {
                Some(f) =>
                  f(px_w.to_double() / scale, px_h.to_double() / scale, scale)
                None => ()
              }
            Gltf =>
              match self.gltf_resize.val {
                Some(f) =>
                  f(px_w.to_double() / scale, px_h.to_double() / scale, scale)
                None => ()
              }
            Configurator =>
              match self.configurator_resize.val {
                Some(f) =>
                  f(px_w.to_double() / scale, px_h.to_double() / scale, scale)
                None => ()
              }
            _ => ()
          }
        }
        // Resize without a ready callback cannot attach (no layer);
        // the preceding ready callback always carries it.
        None => ()
      }
    Menu => ()
  }
}

///|
pub fn UiPlayground::on_destroy_surface(self : UiPlayground) -> Unit {
  self.dbg("surface destroyed: freezing director, retaining session")
  // Surface loss freezes the game in place; the session (director,
  // scene, scripts) is retained and rebinds on the next surface.
  // The three component instead drops its director (device-bound GPU
  // resources); it rebuilds on the next attach.
  match self.page.val {
    Three => {
      self.three_director.val = None
      self.three_resize.val = None
      self.orbit.val = None
    }
    Video => self.video_director.val = None
    Defender => self.defender_director.val = None
    Gltf => {
      self.gltf_director.val = None
      self.gltf_resize.val = None
      self.orbit.val = None
    }
    Configurator => {
      self.configurator_director.val = None
      self.configurator_resize.val = None
      self.configurator_state.val = None
      self.configurator_cycle.val = None
      self.orbit.val = None
    }
    _ =>
      match self.game_session.val {
        Some(sess) => sess.director().set_paused(true)
        None => ()
      }
  }
  self.gpu.val = None
  println("UiPlayground: surface destroyed, engine detached")
}

///|
fn UiPlayground::post_pointer(
  self : UiPlayground,
  kind : Int32,
  x : Double,
  y : Double,
) -> Unit {
  match (self.gpu.val, self.active_director()) {
    (Some(gpu), Some(director)) => {
      // Host coords are y-down (flipped AppKit container); cocos input
      // expects y-up viewport points. The Director converts to world.
      // (The three component's script currently ignores pointer input;
      // routing is shared so orbit control can hook in later.)
      let pos = @math.Vec2(x, gpu.viewport().height - y)
      let event = match kind {
        0 => @input.PointerDown(id=0, pos~)
        1 => @input.PointerMove(id=0, pos~)
        3 => @input.PointerCancel(id=0)
        _ => @input.PointerUp(id=0, pos~)
      }
      director.post(event)
    }
    _ => ()
  }
}

///|
/// Map a `Pan` phase to a `post_pointer` kind: 0=down, 1=move, 2=up,
/// 3=cancel.
fn pan_kind(phase : @UiHostCore.PanPhase) -> Int32 {
  match phase {
    @UiHostCore.PanPhase::Start => 0
    @UiHostCore.PanPhase::Move => 1
    @UiHostCore.PanPhase::End => 2
    @UiHostCore.PanPhase::Cancel => 3
  }
}

///|
pub fn UiPlayground::on_event(
  self : UiPlayground,
  id : Int32,
  ev : @UiHostCore.HostEvent,
) -> Unit {
  match ev {
    Press =>
      if id == self.start_btn.val {
        self.show_game()
      } else if id == self.three_btn.val {
        self.show_three()
      } else if id == self.video_btn.val {
        self.show_video()
      } else if id == self.gltf_btn.val {
        self.show_gltf()
      } else if id == self.defender_btn.val {
        self.show_defender()
      } else if id == self.configurator_btn.val {
        self.show_configurator()
      } else if id == self.configurator_status.val {
        match self.configurator_cycle.val {
          Some(cycle) => cycle()
          None => ()
        }
        self.refresh_configurator_status()
      } else if id == self.back_btn.val {
        self.show_menu()
      } else if id == self.pause_btn.val {
        self.paused.val = !self.paused.val
        match self.active_director() {
          Some(d) => d.set_paused(self.paused.val)
          None => ()
        }
        let session = self.session
        session.begin_batch()
        session.set_prop(
          self.pause_btn.val,
          Title(if self.paused.val { "Resume" } else { "Pause" }),
        )
        session.end_batch()
        println("UiPlayground: paused=\{self.paused.val}")
      }
    // Pan path (gpu node has pan_enabled): the session consumes raw
    // pointer events into Pan only, so these never double-post with
    // the raw arms below. Gesture current position is move_x/move_y
    // (== x0/y0 at Start); post_pointer applies the same y-flip to
    // Director coords as the raw path used.
    Pan(phase, gesture) if id == self.gpu_node.val =>
      match (self.page.val, self.orbit.val) {
        (Three | Gltf | Configurator, Some(controls)) =>
          controls.on_pan_gesture(phase, gesture.move_x, gesture.move_y)
        _ => self.post_pointer(pan_kind(phase), gesture.move_x, gesture.move_y)
      }
    PointerDown(x, y, _) if id == self.gpu_node.val =>
      self.post_pointer(0, x, y)
    PointerMove(x, y, _) if id == self.gpu_node.val =>
      self.post_pointer(1, x, y)
    PointerUp(x, y, _) if id == self.gpu_node.val => self.post_pointer(2, x, y)
    Scroll(dx, dy) if id == self.gpu_node.val =>
      match (self.page.val, self.orbit.val) {
        (Three | Gltf | Configurator, Some(controls)) => controls.on_wheel(dy)
        _ =>
          match (self.gpu.val, self.active_director()) {
            (Some(gpu), Some(director)) => {
              let vp = gpu.viewport()
              director.post(@input.Wheel(
                delta=@math.Vec2(dx, dy),
                pos=@math.Vec2(vp.width / 2.0, vp.height / 2.0),
              ))
            }
            _ => ()
          }
      }
    KeyDown(name) => {
      self.dbg("keydown id=\{id} name=\{name}")
      match self.page.val {
        Game | Three | Video | Gltf | Defender | Configurator =>
          match self.active_director() {
            Some(director) => {
              let key = key_from_name(name)
              director.post(@input.KeyDown(key, repeat=false))
              if key == @input.Escape {
                self.show_menu()
              }
            }
            None => ()
          }
        Menu => ()
      }
    }
    _ => ()
  }
}

///|
/// Poll the injected caps gamepad driver (if any) and forward
/// button edges / axis moves into the active director as
/// `GamepadDown`/`GamepadUp`/`GamepadAxis` events. Axes are posted
/// deadzoned (caps snapshot convention) and only on change.
fn UiPlayground::poll_gamepad(self : UiPlayground) -> Unit {
  match (self.gamepad.val, self.active_director()) {
    (Some(driver), Some(director)) => {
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
        let (prev_mask, prev_axes) =
          match self.gamepad_prev.val.get(pad.index) {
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
                  director.post(
                    @input.GamepadDown(index=pad.index, button=b),
                  )
                None => ()
              }
            (true, false) =>
              match @input.GamepadButton::from_index(i) {
                Some(b) =>
                  director.post(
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
                director.post(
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
        let (mask, _axes) =
          self.gamepad_prev.val.get(idx).unwrap_or((0, [0.0, 0.0, 0.0, 0.0]))
        if !seen.contains(idx) && mask != 0 {
          gone.push(idx)
        }
      }
      for idx in gone {
        let (mask, _axes) =
          self.gamepad_prev.val.get(idx).unwrap_or((0, [0.0, 0.0, 0.0, 0.0]))
        for i in 0..<16 {
          if (mask & (1 << i)) != 0 {
            match @input.GamepadButton::from_index(i) {
              Some(b) =>
                director.post(@input.GamepadUp(index=idx, button=b))
              None => ()
            }
          }
        }
        self.gamepad_prev.val.remove(idx)
      }
    }
    _ => ()
  }
}

///|
pub fn UiPlayground::tick_at(self : UiPlayground, ts_ms : Double) -> Unit {
  if self.started.val == 0.0 {
    self.started.val = ts_ms
    self.last.val = ts_ms
  }
  let dt = ((ts_ms - self.last.val) / 1000.0).min(0.25).max(0.0)
  self.last.val = ts_ms
  self.poll_gamepad()
  match (self.page.val, self.gpu.val, self.game_session.val) {
    (Game, Some(gpu), Some(sess)) => {
      ignore(
        @core.frame_with(
          gpu.viewport(),
          sess.director(),
          design=@game.design,
          dt~,
          submit=plan => gpu.submit(plan),
        ),
      )
      self.frames.val += 1
      if self.frames.val % 120 == 0 {
        self.dbg("tick frame=\{self.frames.val} page=Game attached=true")
      }
    }
    (Game, _, _) => {
      if self.frames.val % 120 == 0 {
        self.dbg("tick frame=\{self.frames.val} page=Game attached=false")
      }
      self.frames.val += 1
    }
    (Three, Some(gpu), _) =>
      match self.three_director.val {
        Some(d) => {
          // Direct present: three renders into the surface canvas
          // during the tick; the frame's submit only presents it (the
          // batched plan is empty — no cocos sprites on this page).
          ignore(
            @core.frame_with(
              gpu.viewport(),
              d,
              design=@game.three_design,
              dt~,
              submit=fn(_plan) { gpu.present_frame() },
            ),
          )
          self.frames.val += 1
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Three attached=true")
          }
        }
        None => {
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Three attached=false")
          }
          self.frames.val += 1
        }
      }
    (Video, Some(gpu), _) =>
      match self.video_director.val {
        Some(d) => {
          ignore(
            @core.frame_with(
              gpu.viewport(),
              d,
              design=@game.three_design,
              dt~,
              submit=plan => gpu.submit(plan),
            ),
          )
          self.frames.val += 1
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Video attached=true")
          }
        }
        None => {
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Video attached=false")
          }
          self.frames.val += 1
        }
      }
    (Defender, Some(gpu), _) =>
      match self.defender_director.val {
        Some(d) => {
          ignore(
            @core.frame_with(
              gpu.viewport(),
              d,
              design=@gamenative.defender_design,
              dt~,
              submit=plan => gpu.submit(plan),
            ),
          )
          self.frames.val += 1
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Defender attached=true")
          }
        }
        None => {
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Defender attached=false")
          }
          self.frames.val += 1
        }
      }
    (Gltf, Some(gpu), _) =>
      match self.gltf_director.val {
        Some(d) => {
          // Direct present, like the three page: the showroom
          // renders into the surface canvas during the tick; the
          // frame's submit only presents it.
          ignore(
            @core.frame_with(
              gpu.viewport(),
              d,
              design=@game.three_design,
              dt~,
              submit=fn(_plan) { gpu.present_frame() },
            ),
          )
          self.frames.val += 1
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Gltf attached=true")
          }
        }
        None => {
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Gltf attached=false")
          }
          self.frames.val += 1
        }
      }
    (Configurator, Some(gpu), _) =>
      match self.configurator_director.val {
        Some(d) => {
          // Direct present, like the three page: the configurator
          // renders into the surface canvas during the tick; the
          // frame's submit only presents it. Keys handled inside
          // the director mutate the finish state, synced back to
          // the clickable overlay status afterwards.
          ignore(
            @core.frame_with(
              gpu.viewport(),
              d,
              design=@game.three_design,
              dt~,
              submit=fn(_plan) { gpu.present_frame() },
            ),
          )
          self.refresh_configurator_status()
          self.frames.val += 1
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Configurator attached=true")
          }
        }
        None => {
          if self.frames.val % 120 == 0 {
            self.dbg("tick frame=\{self.frames.val} page=Configurator attached=false")
          }
          self.frames.val += 1
        }
      }
    _ => ()
  }
  if self.seconds > 0.0 && (ts_ms - self.started.val) / 1000.0 >= self.seconds {
    println(
      "UiPlayground: auto-quit after \{self.frames.val} engine frames (\{self.seconds}s limit)",
    )
    match self.on_quit.val {
      Some(f) => f()
      None => ()
    }
  }
}

///|
fn key_from_name(name : String) -> @input.Key {
  match name {
    "Escape" => @input.Escape
    "Enter" => @input.Enter
    "ArrowLeft" => @input.Left
    "ArrowRight" => @input.Right
    "ArrowUp" => @input.Up
    "ArrowDown" => @input.Down
    "Tab" => @input.Tab
    "Backspace" => @input.Backspace
    "Shift" => @input.Shift
    "Control" => @input.Control
    "Alt" => @input.Alt
    " " => @input.Space
    _ =>
      match name.to_lower().iter().next() {
        Some(ch) if name.length() == 1 => @input.Char(ch)
        _ => @input.Other(name)
      }
  }
}

///|

///|
pub fn UiPlayground::new(
  session : @UiHost.UiHostSession[Int32],
  seconds~ : Double = 0.0,
  on_quit? : () -> Unit,
  make_audio? : () -> &@game.AudioDriver,
  gamepad? : &@caps_gamepad.GamepadDriver,
) -> UiPlayground {
  {
    session,
    page: { val: Menu, },
    container: { val: -1, },
    start_btn: { val: -1, },
    three_btn: { val: -1, },
    back_btn: { val: -1, },
    pause_btn: { val: -1, },
    gpu_node: { val: -1, },
    gpu: { val: None, },
    game_session: { val: None, },
    three_director: { val: None, },
    three_resize: { val: None, },
    orbit: { val: None, },
    video_btn: { val: -1, },
    video_director: { val: None, },
    gltf_btn: { val: -1, },
    gltf_director: { val: None, },
    gltf_resize: { val: None, },
    defender_btn: { val: -1, },
    defender_director: { val: None, },
    configurator_btn: { val: -1, },
    configurator_status: { val: -1, },
    configurator_last_label: { val: "", },
    configurator_director: { val: None, },
    configurator_resize: { val: None, },
    configurator_state: { val: None, },
    configurator_cycle: { val: None, },
    audio: { val: None, },
    make_audio: { val: make_audio, },
    gamepad: { val: gamepad, },
    gamepad_prev: { val: Map([]), },
    paused: { val: false, },
    last: { val: 0.0, },
    started: { val: 0.0, },
    frames: { val: 0, },
    seconds,
    on_quit: { val: on_quit, },
    display_sub: { val: None, },
    debug_path: @env.get_env_var("COCOS_APP_DEBUG_LOG").unwrap_or(""),
    debug_lines: { val: [], },
  }
}
