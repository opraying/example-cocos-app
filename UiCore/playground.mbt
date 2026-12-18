///|
/// `UiPlayground` core — 100% platform-neutral state machine (`native+js`,
/// zero OS FFI) for the embedded playground (Menu -> engine pages, async
/// race-safe GPU surface attach/rebind, unified pointer/wheel/key/gamepad
/// routing, and frame stepping). Host shells (AppKit, UIKit, Web DOM,
/// Android) own the window/runloop, acquire `&@core.GameGpu`, inject platform
/// `GameCaps` + optional `PageFactories`, forward `@UiGpu.GpuSurfaceEvent`
/// callbacks, and drive frames via `start_frame_loop` -> `tick_at`.
#derive(Eq)
pub enum Page {
  Menu
  Game
  Shaders
  Widgets
  Three
  Video
  Gltf
  Defender
  Configurator
}

///|
/// Host-injected platform capabilities (GPU surface opener, audio, gamepad,
/// quit, and diagnostic logging).
pub(all) struct GameCaps {
  make_audio : (() -> &@game.AudioDriver)?
  gamepad : &@caps_gamepad.GamepadDriver?
  on_quit : (() -> Unit)?
  on_log : ((String) -> Unit)?
  open_gpu : (@UiGpu.GpuSurfaceEvent, (Result[&@core.GameGpu, String]) -> Unit) -> Unit
  open_three_gpu : ((
    @UiGpu.GpuSurfaceEvent,
    (Result[&@core.GameGpu, String]) -> Unit,
  ) -> Unit)?
}

///|
pub fn GameCaps::new(
  open_gpu~ : (@UiGpu.GpuSurfaceEvent, (Result[&@core.GameGpu, String]) -> Unit) -> Unit,
  open_three_gpu? : (
    @UiGpu.GpuSurfaceEvent,
    (Result[&@core.GameGpu, String]) -> Unit,
  ) -> Unit,
  make_audio? : () -> &@game.AudioDriver,
  gamepad? : &@caps_gamepad.GamepadDriver,
  on_quit? : () -> Unit,
  on_log? : (String) -> Unit,
) -> GameCaps {
  { make_audio, gamepad, on_quit, on_log, open_gpu, open_three_gpu, }
}

///|
/// Optional host-specific page builders injected by each platform shell
/// (pages whose factory is `None` are omitted from the menu).
pub(all) struct PageFactories {
  attach_three : ((&@core.GameGpu, @UiGpu.GpuSurfaceEvent, @orbit.OrbitControls) -> (
    @director.Director[Unit],
    (Double, Double, Double) -> Unit,
    () -> Unit,
  ))?
  attach_video : ((&@core.GameGpu) -> @director.Director[Unit])?
  attach_gltf : ((&@core.GameGpu, @UiGpu.GpuSurfaceEvent, @orbit.OrbitControls) -> (
    @director.Director[Unit],
    (Double, Double, Double) -> Unit,
    () -> Unit,
  ))?
  attach_defender : ((&@core.GameGpu, &@game.AudioDriver) -> @director.Director[
    Unit,
  ])?
  attach_configurator : ((
    &@core.GameGpu,
    @UiGpu.GpuSurfaceEvent,
    @orbit.OrbitControls,
    &@game.AudioDriver,
  ) -> (
    @director.Director[Unit],
    (Double, Double, Double) -> Unit,
    () -> String,
    () -> Unit,
    () -> Unit,
  ))?
}

///|
pub fn PageFactories::new(
  attach_three? : (&@core.GameGpu, @UiGpu.GpuSurfaceEvent, @orbit.OrbitControls) -> (
    @director.Director[Unit],
    (Double, Double, Double) -> Unit,
    () -> Unit,
  ),
  attach_video? : (&@core.GameGpu) -> @director.Director[Unit],
  attach_gltf? : (&@core.GameGpu, @UiGpu.GpuSurfaceEvent, @orbit.OrbitControls) -> (
    @director.Director[Unit],
    (Double, Double, Double) -> Unit,
    () -> Unit,
  ),
  attach_defender? : (&@core.GameGpu, &@game.AudioDriver) -> @director.Director[
    Unit,
  ],
  attach_configurator? : (
    &@core.GameGpu,
    @UiGpu.GpuSurfaceEvent,
    @orbit.OrbitControls,
    &@game.AudioDriver,
  ) -> (
    @director.Director[Unit],
    (Double, Double, Double) -> Unit,
    () -> String,
    () -> Unit,
    () -> Unit,
  ),
) -> PageFactories {
  {
    attach_three,
    attach_video,
    attach_gltf,
    attach_defender,
    attach_configurator,
  }
}

///|
pub struct UiPlayground {
  priv session : @UiHost.UiHostSession[Int32]
  priv caps : GameCaps
  priv pages : PageFactories
  page : Ref[Page]
  priv container : Ref[Int32]
  priv start_btn : Ref[Int32]
  priv shaders_btn : Ref[Int32]
  priv widgets_btn : Ref[Int32]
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
  priv gpu : Ref[&@core.GameGpu?]
  priv gpu_gen : Ref[Int32]
  priv surface_destroyed : Ref[Bool]
  priv latest_surface_ev : Ref[@UiGpu.GpuSurfaceEvent?]
  game_session : Ref[@game.Session?]
  priv shaders_director : Ref[@director.Director[Unit]?]
  priv widgets_director : Ref[@director.Director[Unit]?]
  priv three_director : Ref[@director.Director[Unit]?]
  priv three_resize : Ref[((Double, Double, Double) -> Unit)?]
  priv orbit : Ref[@orbit.OrbitControls?]
  priv video_director : Ref[@director.Director[Unit]?]
  priv gltf_director : Ref[@director.Director[Unit]?]
  priv gltf_resize : Ref[((Double, Double, Double) -> Unit)?]
  priv defender_director : Ref[@director.Director[Unit]?]
  priv configurator_director : Ref[@director.Director[Unit]?]
  priv configurator_resize : Ref[((Double, Double, Double) -> Unit)?]
  priv configurator_label : Ref[(() -> String)?]
  priv configurator_cycle : Ref[(() -> Unit)?]
  priv transient_dispose : Ref[(() -> Unit)?]
  priv audio : Ref[&@game.AudioDriver?]
  priv gamepad_prev : Ref[Map[Int32, (Int32, Array[Double])]]
  priv paused : Ref[Bool]
  priv last : Ref[Double]
  priv started : Ref[Double]
  priv frames : Ref[Int32]
  priv seconds : Double
  priv cancel_display : Ref[(() -> Unit)?]
}

///|
pub fn UiPlayground::dbg(self : UiPlayground, msg : String) -> Unit {
  match self.caps.on_log {
    Some(f) => f(msg)
    None => ()
  }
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
fn UiPlayground::get_or_make_audio(self : UiPlayground) -> &@game.AudioDriver {
  match self.audio.val {
    Some(a) => a
    None => {
      let a : &@game.AudioDriver = match self.caps.make_audio {
        Some(f) => f()
        None => (@game.NullAudioDriver::new() : &@game.AudioDriver)
      }
      self.audio.val = Some(a)
      a
    }
  }
}

///|
pub fn UiPlayground::active_director(
  self : UiPlayground,
) -> @director.Director[Unit]? {
  match self.page.val {
    Game =>
      match self.game_session.val {
        Some(sess) => Some(sess.director())
        None => None
      }
    Shaders => self.shaders_director.val
    Widgets => self.widgets_director.val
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
    self.session.destroy_node(cid)
    self.container.val = -1
  }
}

///|
pub fn UiPlayground::build_menu(self : UiPlayground) -> Unit {
  let session = self.session
  // Theme-coloured system bars for the menu (hosts without status bars
  // ignore the effect).
  ignore(session.run_host_effect("status_bar_style", "default"))
  session.begin_batch()
  let root_id = session.root_node().id
  let scroll = session.create_node(Scroll)
  session.set_class(scroll, "w-full h-full")
  let container = session.create_node(VStack)
  session.set_class(
    container, "w-full min-h-full flex flex-col items-center justify-center gap-3 p-6",
  )
  let title = label(session, "Cocos MBT Playground", "text-3xl font-bold")
  let sub = label(
    session, "Portable Cocos2D + Three.js + TypeGPU on ui:custom:gpu", "text-base text-neutral-500",
  )
  let start = button(session, "Start Fireworks", "px-8 py-2.5")
  let shaders = button(session, "Start Shader Gallery", "px-8 py-2.5")
  let widgets = button(session, "Start Widgets", "px-8 py-2.5")
  session.insert_before(root_id, scroll)
  session.insert_before(scroll, container)
  session.insert_before(container, title)
  session.insert_before(container, sub)
  session.insert_before(container, start)
  session.insert_before(container, shaders)
  session.insert_before(container, widgets)

  let three_id = match self.pages.attach_three {
    Some(_) => {
      let b = button(session, "Start Three Ocean", "px-8 py-2.5")
      session.insert_before(container, b)
      b
    }
    None => -1
  }
  let video_id = match self.pages.attach_video {
    Some(_) => {
      let b = button(session, "Start Video (caps)", "px-8 py-2.5")
      session.insert_before(container, b)
      b
    }
    None => -1
  }
  let gltf_id = match self.pages.attach_gltf {
    Some(_) => {
      let b = button(session, "Start GLTF Showroom", "px-8 py-2.5")
      session.insert_before(container, b)
      b
    }
    None => -1
  }
  let defender_id = match self.pages.attach_defender {
    Some(_) => {
      let b = button(session, "Start Defender", "px-8 py-2.5")
      session.insert_before(container, b)
      b
    }
    None => -1
  }
  let configurator_id = match self.pages.attach_configurator {
    Some(_) => {
      let b = button(session, "Start Configurator", "px-8 py-2.5")
      session.insert_before(container, b)
      b
    }
    None => -1
  }
  let hint = label(
    session, "Click Start, then tap or drag on the GPU canvas. Esc returns to menu.",
    "text-sm text-neutral-400",
  )
  session.insert_before(container, hint)
  session.end_batch()

  self.container.val = scroll
  self.start_btn.val = start
  self.shaders_btn.val = shaders
  self.widgets_btn.val = widgets
  self.three_btn.val = three_id
  self.video_btn.val = video_id
  self.gltf_btn.val = gltf_id
  self.defender_btn.val = defender_id
  self.configurator_btn.val = configurator_id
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
  // Full-bleed dark GPU page: light bar icons over a black bar backdrop so
  // the system bars blend into the canvas (Android edge-to-edge).
  ignore(session.run_host_effect("status_bar_style", "light_content"))
  session.begin_batch()
  let root_id = session.root_node().id
  // The menu was destroyed: forget its button ids so `on_event` can never
  // match a recycled node id against a stale menu button (the mirror of
  // `build_menu` resetting the engine-page ids).
  self.start_btn.val = -1
  self.shaders_btn.val = -1
  self.widgets_btn.val = -1
  self.three_btn.val = -1
  self.video_btn.val = -1
  self.gltf_btn.val = -1
  self.defender_btn.val = -1
  self.configurator_btn.val = -1
  // Full-bleed GPU surface with the page controls floating over it (the
  // example-three-ocean HUD pattern): the engine owns the whole window
  // instead of sitting under a stacked host toolbar strip.
  let container = session.create_node(ZStack)
  session.set_class(container, "w-full h-full relative bg-black")
  let overlay = session.create_node(VStack)
  session.set_class(
    overlay, "w-full h-full pointer-events-box-none p-3 flex flex-col items-start justify-between",
  )
  // Top-left: compact controls (kept clear of the scene's centred title).
  let hud = session.create_node(HStack)
  session.set_class(
    hud, "pointer-events-auto flex flex-row items-center gap-1.5 rounded-xl bg-black/55 border border-white/15 p-1.5 backdrop-blur-md",
  )
  let hud_button = "px-3 py-1 text-sm font-medium text-white rounded-lg bg-white/10"
  let back = button(session, "Back", hud_button)
  let pause = button(session, "Pause", hud_button)
  session.insert_before(hud, back)
  session.insert_before(hud, pause)
  session.insert_before(overlay, hud)
  // The configurator's status doubles as its "cycle" control: a tappable
  // pill in the bottom caption slot (one truncated line, so a long status
  // cannot push the HUD off a narrow portrait screen); other pages show
  // theirs as a passive caption there.
  let status = match page {
    Configurator => {
      // The pill chrome lives on a container (like the HUD): native
      // button widgets (AppKit) ignore background/border classes.
      let pill = session.create_node(HStack)
      session.set_class(
        pill, "self-end pointer-events-auto max-w-full flex flex-row items-center rounded-xl bg-black/55 border border-white/15 p-1.5 backdrop-blur-md",
      )
      let b = button(session, status_text, hud_button + " truncate")
      session.insert_before(pill, b)
      session.insert_before(overlay, pill)
      b
    }
    _ => {
      let caption = label(
        session, status_text, "self-end pointer-events-none text-xs text-white/75 bg-black/40 px-3 py-1 rounded-full",
      )
      session.insert_before(overlay, caption)
      caption
    }
  }
  let gpu_node = session.create_node(Custom("gpu"))
  session.set_class(gpu_node, "w-full h-full")
  session.set_node_events(gpu_node, true)
  session.set_prop(gpu_node, PanEnabled(true))
  session.set_prop(gpu_node, PanThreshold(0.0))
  session.set_raw_prop(gpu_node, "input_enabled", Bool(true))
  session.set_raw_prop(gpu_node, "input_wheel", Str("all"))
  session.set_raw_prop(gpu_node, "tabindex", Str("0"))
  session.insert_before(container, gpu_node)
  session.insert_before(container, overlay)
  session.insert_before(root_id, container)
  self.container.val = container
  self.back_btn.val = back
  self.pause_btn.val = pause
  self.gpu_node.val = gpu_node
  self.configurator_status.val = status
  self.page.val = page
  session.end_batch()
}

///|
fn UiPlayground::show_engine_page(
  self : UiPlayground,
  page : Page,
  status_text : String,
  label : String,
) -> Unit {
  self.dbg("show_page: mounting \{label}")
  self.release_gpu_and_reset_directors()
  self.remove_container()
  self.paused.val = false
  self.build_engine_page(page, status_text)
  println("UiPlayground: \{label} mounted, waiting for surface…")
}

///|
pub fn UiPlayground::show_game(self : UiPlayground) -> Unit {
  self.show_engine_page(Game, "Tap the sky to launch rockets", "game page")
}

///|
pub fn UiPlayground::show_shaders(self : UiPlayground) -> Unit {
  self.show_engine_page(
    Shaders,
    "TypeGPU Shader Gallery (12 fragment + compute tiles)",
    "shader gallery page",
  )
}

///|
pub fn UiPlayground::show_widgets(self : UiPlayground) -> Unit {
  self.show_engine_page(
    Widgets,
    "Cocos2D UI Widgets & Stencil Masks",
    "widgets page",
  )
}

///|
pub fn UiPlayground::show_three(self : UiPlayground) -> Unit {
  if self.pages.attach_three is Some(_) {
    self.show_engine_page(
      Three,
      "Three.js ocean — shared GPU device",
      "three ocean page",
    )
  }
}

///|
pub fn UiPlayground::show_video(self : UiPlayground) -> Unit {
  if self.pages.attach_video is Some(_) {
    self.show_engine_page(
      Video,
      "caps video — live frame stream",
      "caps video page",
    )
  }
}

///|
pub fn UiPlayground::show_gltf(self : UiPlayground) -> Unit {
  if self.pages.attach_gltf is Some(_) {
    self.show_engine_page(
      Gltf,
      "GLTF showroom — three loaders on shared GPU",
      "GLTF showroom page",
    )
  }
}

///|
pub fn UiPlayground::show_defender(self : UiPlayground) -> Unit {
  if self.pages.attach_defender is Some(_) {
    self.show_engine_page(
      Defender,
      "Orbit Defender — lane defense (drag/WASD/stick, Space fire)",
      "Orbit Defender page",
    )
  }
}

///|
pub fn UiPlayground::show_configurator(self : UiPlayground) -> Unit {
  if self.pages.attach_configurator is Some(_) {
    self.show_engine_page(
      Configurator,
      "Aurora Pearl · Warm 2700K · auto-rotate on · keys 1-4 finishes, 5 temp, Space spin, R reset",
      "Aurora Lamp Configurator page",
    )
  }
}

///|
pub fn UiPlayground::show_page_by_name(
  self : UiPlayground,
  name : String,
) -> Unit {
  match name.trim().to_lower().to_owned() {
    "game" | "fireworks" => self.show_game()
    "shaders" | "shader" | "gallery" => self.show_shaders()
    "widgets" | "widget" => self.show_widgets()
    "three" | "ocean" => self.show_three()
    "video" => self.show_video()
    "gltf" | "showroom" => self.show_gltf()
    "defender" => self.show_defender()
    "configurator" | "lamp" => self.show_configurator()
    _ => ()
  }
}

///|
fn UiPlayground::release_gpu_and_reset_directors(self : UiPlayground) -> Unit {
  self.gpu_gen.val += 1
  self.surface_destroyed.val = true
  self.shaders_director.val = None
  self.widgets_director.val = None
  self.three_director.val = None
  self.three_resize.val = None
  self.orbit.val = None
  self.video_director.val = None
  self.defender_director.val = None
  self.gltf_director.val = None
  self.gltf_resize.val = None
  self.configurator_director.val = None
  self.configurator_resize.val = None
  self.configurator_label.val = None
  self.configurator_cycle.val = None
  match self.game_session.val {
    Some(sess) => sess.director().set_paused(true)
    None => ()
  }
  match self.transient_dispose.val {
    Some(dispose_fn) => {
      self.transient_dispose.val = None
      dispose_fn()
    }
    None => ()
  }
  match self.gpu.val {
    Some(gpu) => {
      gpu.release()
      self.gpu.val = None
    }
    None => ()
  }
}

///|
pub fn UiPlayground::show_menu(self : UiPlayground) -> Unit {
  self.release_gpu_and_reset_directors()
  self.remove_container()
  self.build_menu()
  println("UiPlayground: back to menu")
}

///|
fn UiPlayground::refresh_configurator_status(self : UiPlayground) -> Unit {
  match self.configurator_label.val {
    Some(get_label) => {
      let label = get_label()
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
fn UiPlayground::attach_gpu_for_page(
  self : UiPlayground,
  gpu : &@core.GameGpu,
  ev : @UiGpu.GpuSurfaceEvent,
) -> Unit {
  let w_pt = ev.width
  let h_pt = ev.height
  let scale = ev.scale
  match self.page.val {
    Game => {
      match self.game_session.val {
        Some(sess) => {
          @game.rebind(sess, gpu)
          sess.director().set_paused(self.paused.val)
          self.dbg("rebind: session retained, textures re-uploaded")
        }
        None => {
          let audio = self.get_or_make_audio()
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
    }
    Shaders => {
      let d = @game.build_shader_gallery(gpu)
      @core.prepare_with(gpu.viewport(), d, design=@game.gallery_design)
      self.shaders_director.val = Some(d)
      self.gpu.val = Some(gpu)
    }
    Widgets => {
      let d = @game.build_widgets(gpu)
      @core.prepare_with(gpu.viewport(), d, design=@game.widgets_design)
      self.widgets_director.val = Some(d)
      self.gpu.val = Some(gpu)
    }
    Three =>
      match self.pages.attach_three {
        Some(attach_fn) => {
          let controls = @orbit.OrbitControls::spherical_from_position(
            (70.0, 24.0, 130.0),
            (0.0, 12.0, 0.0),
            max_polar=@cmath.PI * 0.495,
            auto_rotate_speed=0.15,
          )
          let (d, on_resize, on_dispose) = attach_fn(gpu, ev, controls)
          @core.prepare_with(gpu.viewport(), d, design=@math.Size(w_pt, h_pt))
          self.three_director.val = Some(d)
          self.three_resize.val = Some(on_resize)
          self.transient_dispose.val = Some(on_dispose)
          self.orbit.val = Some(controls)
          self.gpu.val = Some(gpu)
        }
        None => gpu.release()
      }
    Video =>
      match self.pages.attach_video {
        Some(attach_fn) => {
          let d = attach_fn(gpu)
          @core.prepare_with(gpu.viewport(), d, design=@game.three_design)
          self.video_director.val = Some(d)
          self.gpu.val = Some(gpu)
        }
        None => gpu.release()
      }
    Gltf =>
      match self.pages.attach_gltf {
        Some(attach_fn) => {
          let controls = @orbit.OrbitControls::spherical_from_position(
            (4.0, 3.0, 6.0),
            (0.0, 0.0, 0.0),
            auto_rotate_speed=0.15,
          )
          let (d, on_resize, on_dispose) = attach_fn(gpu, ev, controls)
          @core.prepare_with(gpu.viewport(), d, design=@math.Size(w_pt, h_pt))
          self.gltf_director.val = Some(d)
          self.gltf_resize.val = Some(on_resize)
          self.transient_dispose.val = Some(on_dispose)
          self.orbit.val = Some(controls)
          self.gpu.val = Some(gpu)
        }
        None => gpu.release()
      }
    Defender =>
      match self.pages.attach_defender {
        Some(attach_fn) => {
          let audio = self.get_or_make_audio()
          let d = attach_fn(gpu, audio)
          @core.prepare_with(gpu.viewport(), d, design=@math.Size(960, 640))
          self.defender_director.val = Some(d)
          self.gpu.val = Some(gpu)
        }
        None => gpu.release()
      }
    Configurator =>
      match self.pages.attach_configurator {
        Some(attach_fn) => {
          let audio = self.get_or_make_audio()
          let controls = @orbit.OrbitControls::spherical_from_position(
            (3.4, 2.1, 4.4),
            (0.0, 1.05, 0.0),
            auto_rotate_speed=0.35,
          )
          let (d, on_resize, get_label, cycle, on_dispose) = attach_fn(
            gpu, ev, controls, audio,
          )
          @core.prepare_with(gpu.viewport(), d, design=@math.Size(w_pt, h_pt))
          self.configurator_director.val = Some(d)
          self.configurator_resize.val = Some(on_resize)
          self.configurator_label.val = Some(get_label)
          self.configurator_cycle.val = Some(cycle)
          self.transient_dispose.val = Some(on_dispose)
          self.configurator_last_label.val = ""
          self.refresh_configurator_status()
          self.orbit.val = Some(controls)
          self.gpu.val = Some(gpu)
        }
        None => gpu.release()
      }
    Menu => gpu.release()
  }
  self.dbg("attach: px=\{ev.pixel_width}x\{ev.pixel_height} scale=\{scale}")
}

///|
/// Portable GPU surface-ready callback (async race-safe mailbox guard).
pub fn UiPlayground::on_gpu_surface_ready(
  self : UiPlayground,
  ev : @UiGpu.GpuSurfaceEvent,
) -> Unit {
  if self.page.val == Menu {
    return
  }
  if self.gpu.val is Some(_) {
    return
  }
  self.gpu_gen.val += 1
  self.surface_destroyed.val = false
  self.latest_surface_ev.val = Some(ev)
  let req_gen = self.gpu_gen.val
  let req_page = self.page.val
  let opener = match (req_page, self.caps.open_three_gpu) {
    (Three, Some(f)) => f
    _ => self.caps.open_gpu
  }
  opener(ev, fn(res) {
    match res {
      Err(err) => {
        self.dbg("open_gpu failed: \{err}")
        println("UiPlayground: open_gpu failed: \{err}")
      }
      Ok(gpu) => {
        if self.surface_destroyed.val ||
          self.gpu_gen.val != req_gen ||
          self.page.val != req_page {
          gpu.release()
          return
        }
        let eff_ev = match self.latest_surface_ev.val {
          Some(latest) => {
            if latest.pixel_width != ev.pixel_width ||
              latest.pixel_height != ev.pixel_height ||
              latest.scale != ev.scale {
              let w = if latest.width > 0.0 {
                latest.width
              } else {
                latest.pixel_width.to_double() / latest.scale.max(1.0)
              }
              let h = if latest.height > 0.0 {
                latest.height
              } else {
                latest.pixel_height.to_double() / latest.scale.max(1.0)
              }
              gpu.sync_size(w, h, latest.scale)
            }
            latest
          }
          None => ev
        }
        self.attach_gpu_for_page(gpu, eff_ev)
      }
    }
  })
}

///|
pub fn UiPlayground::set_cancel_display(
  self : UiPlayground,
  stop : () -> Unit,
) -> Unit {
  match self.cancel_display.val {
    Some(prev) => prev()
    None => ()
  }
  self.cancel_display.val = Some(stop)
}

///|
pub fn UiPlayground::stop_display(self : UiPlayground) -> Unit {
  match self.cancel_display.val {
    Some(stop) => {
      self.cancel_display.val = None
      stop()
    }
    None => ()
  }
}

///|
pub fn UiPlayground::on_gpu_surface_resize(
  self : UiPlayground,
  ev : @UiGpu.GpuSurfaceEvent,
) -> Unit {
  self.latest_surface_ev.val = Some(ev)
  if self.page.val == Menu {
    return
  }
  match self.gpu.val {
    Some(gpu) => {
      let scale = if ev.scale > 0.0 { ev.scale } else { 1.0 }
      let w = if ev.width > 0.0 {
        ev.width
      } else {
        ev.pixel_width.to_double() / scale
      }
      let h = if ev.height > 0.0 {
        ev.height
      } else {
        ev.pixel_height.to_double() / scale
      }
      gpu.sync_size(w, h, scale)
      match self.page.val {
        Three =>
          match self.three_resize.val {
            Some(f) => f(w, h, scale)
            None => ()
          }
        Gltf =>
          match self.gltf_resize.val {
            Some(f) => f(w, h, scale)
            None => ()
          }
        Configurator =>
          match self.configurator_resize.val {
            Some(f) => f(w, h, scale)
            None => ()
          }
        _ => ()
      }
    }
    None => ()
  }
}

///|
pub fn UiPlayground::on_gpu_surface_destroy(self : UiPlayground) -> Unit {
  let detail = if self.page.val == Game && self.game_session.val is Some(_) {
    "surface destroyed: freezing director, retaining game session"
  } else {
    "surface destroyed: releasing transient page"
  }
  self.dbg(detail)
  self.release_gpu_and_reset_directors()
  println("UiPlayground: \{detail}")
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
      // Hosts deliver node-local coords with a top-left origin (y
      // down): flipped AppKit views, UIKit/Android/DOM touches alike.
      // That is exactly Camera2D::screen_to_world's screen-point
      // convention (the Director flips into world space), so the
      // point passes through unchanged — flipping here mirrored the
      // Y axis for every embedded page (defender drag, fireworks tap).
      ignore(gpu)
      let p = @math.Vec2(x, y)
      match kind {
        0 => director.post(@input.PointerDown(id=0, pos=p))
        1 => director.post(@input.PointerMove(id=0, pos=p))
        2 => director.post(@input.PointerUp(id=0, pos=p))
        _ => director.post(@input.PointerCancel(id=0))
      }
    }
    _ => ()
  }
}

///|
fn pan_kind(phase : @UiHostCore.PanPhase) -> Int32 {
  match phase {
    @UiHostCore.PanPhase::Start => 0
    @UiHostCore.PanPhase::Move => 1
    @UiHostCore.PanPhase::End => 2
    @UiHostCore.PanPhase::Cancel => 3
  }
}

///|
fn UiPlayground::handle_wheel(
  self : UiPlayground,
  dx : Double,
  dy : Double,
) -> Unit {
  match (self.page.val, self.orbit.val) {
    (Three | Gltf | Configurator, Some(controls)) => controls.on_wheel(dy)
    _ =>
      match (self.gpu.val, self.active_director()) {
        (Some(gpu), Some(director)) => {
          let vp = gpu.viewport()
          director.post(
            @input.Wheel(
              delta=@math.Vec2(dx, dy),
              pos=@math.Vec2(vp.width / 2.0, vp.height / 2.0),
            ),
          )
        }
        _ => ()
      }
  }
}

///|
fn UiPlayground::handle_key_down(
  self : UiPlayground,
  name : String,
  repeat : Bool,
) -> Unit {
  match self.page.val {
    Menu => ()
    _ =>
      match self.active_director() {
        Some(director) => {
          let key = key_from_name(name)
          director.post(@input.KeyDown(key, repeat~))
          if key == @input.Escape {
            self.show_menu()
          }
        }
        None => ()
      }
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
      } else if id == self.shaders_btn.val {
        self.show_shaders()
      } else if id == self.widgets_btn.val {
        self.show_widgets()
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
    Scroll(dx, dy) if id == self.gpu_node.val => self.handle_wheel(dx, dy)
    KeyDown(name) => {
      self.dbg("keydown id=\{id} name=\{name}")
      self.handle_key_down(name, false)
    }
    _ =>
      match ev.as_input() {
        Some(Wheel(w)) if id == self.gpu_node.val =>
          self.handle_wheel(w.dx, w.dy)
        Some(Key(k)) if k.down => self.handle_key_down(k.key, k.repeat)
        _ => ()
      }
  }
}

///|
fn UiPlayground::poll_gamepad(self : UiPlayground) -> Unit {
  match (self.caps.gamepad, self.active_director()) {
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
                  director.post(@input.GamepadDown(index=pad.index, button=b))
                None => ()
              }
            (true, false) =>
              match @input.GamepadButton::from_index(i) {
                Some(b) =>
                  director.post(@input.GamepadUp(index=pad.index, button=b))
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
              Some(b) => director.post(@input.GamepadUp(index=idx, button=b))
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
  match (self.page.val, self.gpu.val) {
    (Game, Some(gpu)) =>
      match self.game_session.val {
        Some(sess) => {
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
        }
        None => ()
      }
    (Shaders, Some(gpu)) =>
      match self.shaders_director.val {
        Some(d) => {
          ignore(
            @core.frame_with(
              gpu.viewport(),
              d,
              design=@game.gallery_design,
              clear=@math.Color::rgb8(14, 18, 34),
              dt~,
              submit=plan => gpu.submit(plan),
            ),
          )
          self.frames.val += 1
        }
        None => ()
      }
    (Widgets, Some(gpu)) =>
      match self.widgets_director.val {
        Some(d) => {
          ignore(
            @core.frame_with(
              gpu.viewport(),
              d,
              design=@game.widgets_design,
              clear=@math.Color::rgb8(16, 20, 40),
              dt~,
              submit=plan => gpu.submit(plan),
            ),
          )
          self.frames.val += 1
        }
        None => ()
      }
    (Three, Some(gpu)) =>
      match self.three_director.val {
        Some(d) => {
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
        }
        None => ()
      }
    (Video, Some(gpu)) =>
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
        }
        None => ()
      }
    (Defender, Some(gpu)) =>
      match self.defender_director.val {
        Some(d) => {
          ignore(
            @core.frame_with(
              gpu.viewport(),
              d,
              design=@math.Size(960, 640),
              dt~,
              submit=plan => gpu.submit(plan),
            ),
          )
          self.frames.val += 1
        }
        None => ()
      }
    (Gltf, Some(gpu)) =>
      match self.gltf_director.val {
        Some(d) => {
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
        }
        None => ()
      }
    (Configurator, Some(gpu)) =>
      match self.configurator_director.val {
        Some(d) => {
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
        }
        None => ()
      }
    _ => ()
  }
  if self.seconds > 0.0 && (ts_ms - self.started.val) / 1000.0 >= self.seconds {
    println(
      "UiPlayground: auto-quit after \{self.frames.val} engine frames (\{self.seconds}s limit)",
    )
    match self.caps.on_quit {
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
pub fn UiPlayground::new(
  session : @UiHost.UiHostSession[Int32],
  caps : GameCaps,
  pages~ : PageFactories = PageFactories::new(),
  seconds~ : Double = 0.0,
) -> UiPlayground {
  {
    session,
    caps,
    pages,
    page: { val: Menu, },
    container: { val: -1, },
    start_btn: { val: -1, },
    shaders_btn: { val: -1, },
    widgets_btn: { val: -1, },
    three_btn: { val: -1, },
    video_btn: { val: -1, },
    gltf_btn: { val: -1, },
    defender_btn: { val: -1, },
    configurator_btn: { val: -1, },
    configurator_status: { val: -1, },
    configurator_last_label: { val: "", },
    back_btn: { val: -1, },
    pause_btn: { val: -1, },
    gpu_node: { val: -1, },
    gpu: { val: None, },
    gpu_gen: { val: 0, },
    surface_destroyed: { val: false, },
    latest_surface_ev: { val: None, },
    game_session: { val: None, },
    shaders_director: { val: None, },
    widgets_director: { val: None, },
    three_director: { val: None, },
    three_resize: { val: None, },
    orbit: { val: None, },
    video_director: { val: None, },
    gltf_director: { val: None, },
    gltf_resize: { val: None, },
    defender_director: { val: None, },
    configurator_director: { val: None, },
    configurator_resize: { val: None, },
    configurator_label: { val: None, },
    configurator_cycle: { val: None, },
    transient_dispose: { val: None, },
    audio: { val: None, },
    gamepad_prev: { val: Map([]), },
    paused: { val: false, },
    last: { val: 0.0, },
    started: { val: 0.0, },
    frames: { val: 0, },
    seconds,
    cancel_display: { val: None, },
  }
}
