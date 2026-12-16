///|
/// Records each example, deterministically, to WebP and MP4:
///   film [example...] [--out DIR]
/// Frame i shows scene time i / fps: the sampler sets every layer to
/// `Player::frame`, so nothing depends on wall-clock time. Pointer events of
/// the script become a drawn cursor with click rings; other input changes show
/// a caption.
fn main {
  let args = @env.args()
  let mut out = "docs/film"
  let given : Array[String] = []
  let mut composition : String? = None
  let mut offset = 0.0
  let mut transition_name = "cut"
  let mut transition_duration = 0.0
  let mut transition_duration_set = false
  let mut force_vector = false
  let mut force_lottie = false
  // Comma-separated rates matching composition shots; a single value
  // applies to every shot. Empty means all 1.0.
  let mut playback_rates_spec : String? = None
  // Comma-separated freeze times (seconds). `-` or empty entry = no freeze.
  // A single value freezes every shot. Empty means none.
  let mut freeze_spec : String? = None
  let mut i = 1
  while i < args.length() {
    if args[i] == "--out" && i + 1 < args.length() {
      out = args[i + 1]
      i += 2
      continue
    }
    if args[i] == "--composition" && i + 1 < args.length() {
      composition = Some(args[i + 1])
      i += 2
      continue
    }
    if args[i] == "--transition" && i + 1 < args.length() {
      transition_name = args[i + 1]
      i += 2
      continue
    }
    if args[i] == "--transition-duration" && i + 1 < args.length() {
      transition_duration = @string.parse_double(args[i + 1]) catch {
        _ => {
          println("film: bad --transition-duration \{args[i + 1]}")
          @env.exit(1)
          0.0
        }
      }
      transition_duration_set = true
      i += 2
      continue
    }
    if args[i] == "--offset" && i + 1 < args.length() {
      offset = @string.parse_double(args[i + 1]) catch {
        _ => {
          println("film: bad --offset \{args[i + 1]}")
          @env.exit(1)
          0.0
        }
      }
      i += 2
      continue
    }
    if args[i] == "--vector" {
      force_vector = true
      i += 1
      continue
    }
    if args[i] == "--lottie" {
      force_lottie = true
      i += 1
      continue
    }
    if args[i] == "--playback-rate" && i + 1 < args.length() {
      playback_rates_spec = Some(args[i + 1])
      i += 2
      continue
    }
    if args[i] == "--freeze" && i + 1 < args.length() {
      freeze_spec = Some(args[i + 1])
      i += 2
      continue
    }
    given.push(args[i])
    i += 1
  }
  let chosen = if given.is_empty() {
    @MotionExamples.all()
  } else {
    let found = given.filter_map(@MotionExamples.find)
    if found.length() != given.length() {
      println(
        "film: unknown example; have \{@MotionExamples.all().map(e => e.name).join(", ")}",
      )
      @env.exit(1)
    }
    found
  }
  ignore(
    @AppKit.ns_app().set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::prohibited(),
    ),
  )
  let env = @Foundation.NSProcessInfo::process_info().environment()
  // Export sampling only. Event / shot times stay in seconds.
  // Options::default fps is 30; when FILM_FPS is unset the film CLI samples at 60.
  let options = @FilmAppKit.Options::from_lookup(name => {
    match env.get_str(name) {
      Some(v) => Some(v.to_string())
      None => if name == "FILM_FPS" { Some("60") } else { None }
    }
  }) catch {
    e => {
      println("film: \{e}")
      @env.exit(1)
      return
    }
  }
  let options = {
    ..options,
    vector_svg: options.vector_svg || force_vector,
    lottie: options.lottie || force_lottie,
  }
  let fm = @Foundation.NSFileManager::default_manager()
  fm.create_directory_at_path_with_intermediate_directories(out, true) catch {
    _ => ()
  }
  let quality_set = env.get_str("FILM_WEBP_QUALITY") is Some(_)
  if composition is Some(spec) {
    let names = spec.split(",").map(part => part.to_owned()).filter(part => part != "").collect()
    let transition = match @MotionCore.parse_transition(transition_name) {
      Some(kind) => kind
      None => {
        println(
          "film: unknown --transition \{transition_name}; have cut, fade, slide, slide-right, slide-top, slide-bottom, wipe, wipe-right, wipe-top, wipe-bottom, iris, clock-wipe, push-cut, flip, flip-left, flip-right, flip-top, flip-bottom",
        )
        @env.exit(1)
        @MotionCore.Cut
      }
    }
    // A transition needs an overlap (seconds, not frames). If the caller did
    // not set --offset, pull the next shot back by --transition-duration.
    // Example: --transition fade --transition-duration 0.35 => offset -0.35.
    let shot_offset = if transition_duration_set && offset == 0.0 && !(transition is @MotionCore.Cut) {
      -transition_duration
    } else {
      offset
    }
    let rate_parts = match playback_rates_spec {
      Some(spec) =>
        spec
          .split(",")
          .map(part => part.to_owned())
          .filter(part => part != "")
          .collect()
      None => []
    }
    let freeze_parts = match freeze_spec {
      Some(spec) =>
        spec.split(",").map(part => part.to_owned()).collect()
      None => []
    }
    let shots : Array[@MotionCore.Shot] = []
    for k, name in names {
      match @MotionExamples.find(name) {
        Some(example) => {
          let rate = if rate_parts.is_empty() {
            1.0
          } else if rate_parts.length() == 1 {
            @string.parse_double(rate_parts[0]) catch {
              _ => {
                println("film: bad --playback-rate \{rate_parts[0]}")
                @env.exit(1)
                1.0
              }
            }
          } else if k < rate_parts.length() {
            @string.parse_double(rate_parts[k]) catch {
              _ => {
                println("film: bad --playback-rate \{rate_parts[k]}")
                @env.exit(1)
                1.0
              }
            }
          } else {
            println(
              "film: --playback-rate needs one value or one per shot (\{names.length()})",
            )
            @env.exit(1)
            1.0
          }
          if rate.is_nan() || rate.is_inf() || rate <= 0.0 {
            println("film: --playback-rate must be a positive finite number")
            @env.exit(1)
          }
          let freeze = if freeze_parts.is_empty() {
            None
          } else {
            let raw = if freeze_parts.length() == 1 {
              freeze_parts[0]
            } else if k < freeze_parts.length() {
              freeze_parts[k]
            } else {
              println(
                "film: --freeze needs one value or one per shot (\{names.length()})",
              )
              @env.exit(1)
              "-"
            }
            if raw == "" || raw == "-" || raw == "none" {
              None
            } else {
              let t = @string.parse_double(raw) catch {
                _ => {
                  println("film: bad --freeze \{raw}")
                  @env.exit(1)
                  0.0
                }
              }
              if t.is_nan() || t.is_inf() {
                println("film: --freeze must be a finite number of seconds")
                @env.exit(1)
                None
              } else {
                Some(t)
              }
            }
          }
          shots.push({
            name: example.name,
            scene: example.scene,
            events: example.script,
            duration: example.cycle,
            offset: if k == 0 { 0.0 } else { shot_offset },
            transition: if k == 0 { @MotionCore.Cut } else { transition },
            playback_rate: rate,
            freeze: freeze,
          })
        }
        None => {
          println(
            "film: unknown example; have \{@MotionExamples.all().map(e => e.name).join(", ")}",
          )
          @env.exit(1)
        }
      }
    }
    let comp = @MotionCore.Composition::new(
      names.join("-"),
      shots,
      fps=options.fps.to_double(),
    )
    record_composition(comp, out, options) catch {
      e => {
        println("film: \{comp.id}: \{e}")
        @env.exit(1)
      }
    }
    return
  }
  for example in chosen {
    let options = if quality_set {
      options
    } else {
      match webp_quality(example.name) {
        Some(q) => { ..options, webp_quality: q, }
        None => options
      }
    }
    record(example, out, options) catch {
      e => {
        println("film: \{example.name}: \{e}")
        @env.exit(1)
      }
    }
  }
}


///|
fn write_bytes(path : String, text : String) -> Unit raise {
  match @Foundation.NSString::of(text).data_using_encoding(
    @Foundation.NSUTF8StringEncoding,
  ) {
    Some(d) =>
      if !d.write_to_file(path) {
        fail("could not write \{path}")
      }
    None => fail("could not encode \{path}")
  }
}


///|
fn scene_needs_bitmap_bake(scene : @MotionCore.Scene) -> Bool {
  for n in scene.nodes {
    match n.kind {
      @MotionCore.Image(_) | @MotionCore.Shader(_) => return true
      _ => ()
    }
  }
  false
}

///|
fn empty_rep(
  width : Double,
  height : Double,
  scale : Double,
) -> @AppKit.NSBitmapImageRep? {
  if width <= 0.0 || height <= 0.0 {
    return None
  }
  guard @AppKit.ns_device_rgb_color_space() is Some(rgb) else { return None }
  guard
    @AppKit.NSBitmapImageRep::new_with_bitmap_data_planes(
      b"",
      pixels_wide=@Film.pixel_extent(width, scale),
      pixels_high=@Film.pixel_extent(height, scale),
      bits_per_sample=8L,
      samples_per_pixel=4L,
      has_alpha=true,
      is_planar=false,
      color_space_name=rgb,
      bytes_per_row=0L,
      bits_per_pixel=0L,
    )
      is Some(rep) else {
    return None
  }
  rep.as_nsimagerep().set_size(@CoreFoundation.CGSize::new(width, height))
  Some(rep)
}

///|
fn png_data_uri(rep : @AppKit.NSBitmapImageRep) -> String {
  match
    rep.representation_using_type(
      @AppKit.NSBitmapImageFileType::png(),
      properties=@Foundation.NSDictionary::new(),
    ) {
    Some(data) => {
      let b64 = @base64.encode(data.to_bytes()[:])
      "data:image/png;base64,\{b64}"
    }
    None => ""
  }
}

///|
/// Crop `src` (full scene bitmap, point-sized) to the point AABB.
fn crop_aabb_uri(
  src : @AppKit.NSBitmapImageRep,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  scale : Double,
) -> String {
  if w <= 0.5 || h <= 0.5 {
    return ""
  }
  guard empty_rep(w, h, scale) is Some(dst) else { return "" }
  guard @AppKit.NSGraphicsContext::graphics_context_with_bitmap_image_rep(dst)
    is Some(ctx) else {
    return ""
  }
  @AppKit.NSGraphicsContext::save_graphics_state_cls()
  @AppKit.NSGraphicsContext::set_current_context(Some(ctx))
  ignore(
    src.as_nsimagerep().draw_in_rect_from_rect(
      @CoreFoundation.CGRect::new(0.0, 0.0, w, h),
      @CoreFoundation.CGRect::new(x, y, w, h),
      operation=@AppKit.NSCompositingOperation::copy(),
      fraction=1.0,
      respect_flipped=true,
    ),
  )
  @AppKit.NSGraphicsContext::restore_graphics_state_cls()
  ctx.flush_graphics()
  png_data_uri(dst)
}

///|
/// Raster-bake every Image/Shader node over the same samples film exports.
fn bake_vector_bitmaps(
  example : @MotionExamples.Example,
  seconds : Double,
  fps : Double,
  scale : Double,
) -> Array[@MotionCore.VectorBitmap] raise {
  let scene = example.scene
  if !scene_needs_bitmap_bake(scene) {
    return []
  }
  let (width, height) = scene.size
  let stage = @MotionCa.Stage::new(scene, scale~, offscreen=true)
  let player = @MotionCore.Player::new(scene)
  let events = example.script
  let mut frames_n = (seconds * fps).ceil().to_int()
  if frames_n < 1 {
    frames_n = 1
  }
  // Discover keys from the first frame after applying early events.
  let keys : Array[String] = []
  let key_set : Map[String, Bool] = Map([])
  let probe = player.frame(0.0)
  for n in probe.nodes {
    match n.kind {
      @MotionCore.Image(_) | @MotionCore.Shader(_) =>
        if !key_set.contains(n.key) {
          key_set[n.key] = true
          keys.push(n.key)
        }
      _ => ()
    }
  }
  // Reset player for the real pass.
  let player = @MotionCore.Player::new(scene)
  let tiles : Map[String, (Array[String], Array[(Double, Double, Double, Double)])] = Map([])
  for k in keys {
    tiles[k] = ([], [])
  }
  let mut sent = 0
  for f in 0..<frames_n {
    let t = f.to_double() / fps
    while sent < events.length() && events[sent].at <= t {
      player.send(events[sent])
      sent += 1
    }
    let frame = player.frame(t)
    @QuartzCore.CATransaction::begin()
    @QuartzCore.CATransaction::set_disable_actions(true)
    stage.show(frame)
    @QuartzCore.CATransaction::commit()
    guard empty_rep(width, height, scale) is Some(rep) else {
      fail("bake: no bitmap")
    }
    draw(rep, stage, height)
    for n in frame.nodes {
      match n.kind {
        @MotionCore.Image(_) | @MotionCore.Shader(_) => {
          let (x, y, w, h) = @MotionCore.node_world_aabb(n)
          let uri = crop_aabb_uri(rep, x, y, w, h, scale)
          match tiles.get(n.key) {
            Some((uris, boxes)) => {
              // Pad if a previous frame missed this key.
              while uris.length() < f {
                uris.push("")
                boxes.push((0.0, 0.0, 0.0, 0.0))
              }
              uris.push(uri)
              boxes.push((x, y, w, h))
            }
            None => ()
          }
        }
        _ => ()
      }
    }
    // Pad keys missing this frame.
    for k in keys {
      match tiles.get(k) {
        Some((uris, boxes)) =>
          if uris.length() == f {
            uris.push("")
            boxes.push((0.0, 0.0, 0.0, 0.0))
          }
        None => ()
      }
    }
  }
  let out : Array[@MotionCore.VectorBitmap] = []
  for k in keys {
    match tiles.get(k) {
      Some((uris, boxes)) => out.push({ key: k, frames: uris, boxes: boxes })
      None => ()
    }
  }
  out
}

///|
/// Vector SVG / Lottie from the same Player timeline film records to video.
/// Independent of the bitmap reel: real `<path d>` / Bodymovin shapes.
fn write_vector_exports(
  example : @MotionExamples.Example,
  out : String,
  options : @FilmAppKit.Options,
  seconds : Double,
) -> Unit raise {
  if !(options.vector_svg || options.lottie) {
    return
  }
  if options.vector_svg {
    let demo = @MotionCore.morph_warp_demo_svg()
    let path = "\{out}/morph-warp-demo.svg"
    write_bytes(path, demo)
    println("film: \{path}")
  }
  let fps = options.fps.to_double()
  let (width, height) = example.scene.size
  let captions = if options.vector_captions {
    @MotionCore.sample_vector_captions(
      @MotionCore.caption_notes(example.scene, example.script),
      seconds,
      fps,
    )
  } else {
    ([] : Array[@MotionCore.VectorCaption])
  }
  let cursor = if options.vector_cursor {
    let pointer = Pointer::from_script(example.script, width, height)
    let mut frames_n = (seconds * fps).ceil().to_int()
    if frames_n < 1 {
      frames_n = 1
    }
    let samples : Array[@MotionCore.VectorCursor] = []
    for f in 0..<frames_n {
      let t = f.to_double() / fps
      match pointer.at(t) {
        Some((x, y)) =>
          samples.push({ x, y, visible: true, click: pointer.clicking(t) })
        None => samples.push({ x: 0.0, y: 0.0, visible: false, click: false })
      }
    }
    samples
  } else {
    ([] : Array[@MotionCore.VectorCursor])
  }
  let bitmaps = bake_vector_bitmaps(
    example,
    seconds,
    fps,
    options.scale,
  )
  if options.vector_svg {
    let player = @MotionCore.Player::new(example.scene)
    let emit = @MotionCore.emit_vector_svg(
      player,
      example.script,
      seconds,
      fps,
      width,
      height,
      background=example.scene.background,
      title=example.name,
      captions~,
      cursor~,
      bitmaps~,
    )
    let path = "\{out}/\{example.name}.vector.svg"
    write_bytes(path, emit.output)
    println("film: \{path} (vector ok=\{emit.ok}, notes=\{emit.notes.length()})")
  }
  if options.lottie {
    let player = @MotionCore.Player::new(example.scene)
    let emit = @MotionCore.emit_lottie(
      player,
      example.script,
      seconds,
      fps,
      width,
      height,
      name=example.name,
      captions~,
      cursor~,
      bitmaps~,
    )
    let path = "\{out}/\{example.name}.lottie.json"
    write_bytes(path, emit.output)
    println("film: \{path} (lottie ok=\{emit.ok}, notes=\{emit.notes.length()})")
  }
}

///|
fn record(
  example : @MotionExamples.Example,
  out : String,
  options : @FilmAppKit.Options,
) -> Unit raise {
  let scene = example.scene
  let (width, height) = scene.size
  let player = @MotionCore.Player::new(scene)
  // Offscreen: shader nodes render into their layer contents, which
  // `renderInContext` draws (it cannot see `CAMetalLayer` output).
  let stage = @MotionCa.Stage::new(scene, scale=options.scale, offscreen=true)
  let caption = Caption::new(stage.container, width, height, options.scale)
  let pointer = Pointer::from_script(example.script, width, height)
  let notes = captions(example)
  let events = example.script
  let fps = options.fps.to_double()
  let seconds = duration(example, pointer, notes)
  let frames = (seconds * fps).ceil().to_int()
  let cam = @FilmAppKit.Camera::from_renderer(
    size=scene.size,
    rep => draw(rep, stage, height),
    title=example.name,
    options~,
  )
  let mut sent = 0
  for f in 0..<frames {
    let t = f.to_double() / fps
    while sent < events.length() && events[sent].at <= t {
      player.send(events[sent])
      sent += 1
    }
    @QuartzCore.CATransaction::begin()
    @QuartzCore.CATransaction::set_disable_actions(true)
    stage.show(player.frame(t))
    caption.show(notes.iter().find_first(n => t >= n.0 && t < n.0 + note_hold))
    @QuartzCore.CATransaction::commit()
    match pointer.at(t) {
      Some((x, y)) => cam.point_xy(x, y)
      None => cam.hide_cursor()
    }
    cam.tick(click=pointer.clicking(t))
  }
  for path in cam.write("\{out}/\{example.name}") {
    println("film: \{path}")
  }
  write_vector_exports(example, out, options, seconds)
}

///|
/// Flips the vertical shadow offset of `layer` and all its sublayers.
/// `CALayer.render(in:)` into a y-flipped CGContext draws drop shadows on the
/// opposite vertical side from the window-server composite used by the live
/// preview (measured: offset y=+16 lands above the shape in film, below it
/// on screen). Calling this twice restores the original offsets, so the layer
/// tree that the preview shares is left unchanged.
fn flip_shadow_offset_y(layer : @QuartzCore.CALayer) -> Unit {
  let off = layer.shadow_offset()
  if off.height != 0.0 {
    layer.set_shadow_offset(@CoreFoundation.CGSize::new(off.width, -off.height))
  }
  if layer.sublayers() is Some(subs) {
    subs.each(sub => flip_shadow_offset_y(sub))
  }
}

///|
/// Renders the layer tree into `rep` (bottom-left origin, points) flipped to
/// the stage's top-left origin.
fn draw(
  rep : @AppKit.NSBitmapImageRep,
  stage : @MotionCa.Stage,
  height : Double,
) -> Unit raise {
  guard @AppKit.NSGraphicsContext::graphics_context_with_bitmap_image_rep(rep)
    is Some(ctx) else {
    fail("no graphics context for the bitmap")
  }
  let cg = ctx.cg_context()
  @CoreGraphics.cg_context_translate_ctm(Some(cg), 0.0, height)
  @CoreGraphics.cg_context_scale_ctm(Some(cg), 1.0, -1.0)
  flip_shadow_offset_y(stage.container)
  stage.container.render_in_context(cg)
  flip_shadow_offset_y(stage.container)
  ctx.flush_graphics()
}

///|
/// WebP quality for examples whose frames compress poorly (full-frame
/// gradients, shader noise, many particles), so each recording stays under
/// about 1.5 MB at 60 fps. Others keep the default (85). `FILM_WEBP_QUALITY`
/// overrides this.
fn webp_quality(name : String) -> Int32? {
  match name {
    "glass-card" => Some(60)
    "voice-orb" | "onboarding" | "lab" => Some(70)
    _ => None
  }
}
