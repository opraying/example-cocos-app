///|
/// One shot's playback state while a composition is recorded.
priv struct ShotRun {
  stage : @MotionCa.Stage
  player : @MotionCore.Player
  mut sent : Int
  pointer : Pointer
  caption : Caption
  notes : Array[(Double, String)]
}

///|
/// One stage drawn into the captured bitmap.
priv struct DrawOp {
  index : Int
  alpha : Double
  dx : Double
  dy : Double
  scale : Double
  clip : @MotionCore.ShotClip?
  flip_deg : Double
  flip_rotate_x : Bool
  flip_perspective : Double
}

///|
/// Draw list for the next captured frame, plus the canvas colour behind it.
priv struct FramePick {
  mut ops : Array[DrawOp]
  mut bg : @MotionCore.Color
  mut flash : Double
}

///|
/// Records `film --composition a,b,...` as one reel.
/// Shots are placed with `offset` seconds (negative overlaps).
/// A transition on the incoming shot (fade / slide / wipe / iris / clock-wipe / push-cut / flip)
/// blends the overlap;
/// `Cut` lets the later shot cover the earlier one.
///
/// Each Stage is rendered on its own, the same way a solo film renders it.
/// Parenting a Stage under another layer flips it, so the shots are not
/// added as sublayers.
fn record_composition(
  comp : @MotionCore.Composition,
  out : String,
  options : @FilmAppKit.Options,
) -> Unit raise {
  let (width, height) = comp.canvas()
  let runs : Array[ShotRun] = []
  for shot in comp.shots {
    let stage = @MotionCa.Stage::new(shot.scene, scale=options.scale, offscreen=true)
    let caption = Caption::new(
      stage.container,
      shot.scene.size.0,
      shot.scene.size.1,
      options.scale,
    )
    runs.push({
      stage,
      player: @MotionCore.Player::new(shot.scene),
      sent: 0,
      pointer: Pointer::from_script(shot.events, shot.scene.size.0, shot.scene.size.1),
      caption,
      notes: captions_of(shot.scene, shot.events),
    })
  }
  let pick : FramePick = { ops: [], bg: comp.background, flash: 0.0 }
  // Camera::tick stamps each captured frame with options.fps, so sampling uses the same rate.
  let fps = options.fps.to_double()
  let seconds = comp.duration()
  let frames = (seconds * fps).ceil().to_int()
  let cam = @FilmAppKit.Camera::from_renderer(
    size=(width, height),
    rep => draw_composition(rep, comp, runs, pick, width, height),
    title=comp.id,
    options~,
  )
  let starts = comp.starts()
  for f in 0..<frames {
    let t = f.to_double() / fps
    let view = comp.frame_at(t)
    for i, run in runs {
      if t + 1.0e-9 >= starts[i] {
        let local_t = comp.shot_time(i, t)
        let events = comp.shots[i].events
        while run.sent < events.length() && events[run.sent].at <= local_t {
          run.player.send(events[run.sent])
          run.sent += 1
        }
        @QuartzCore.CATransaction::begin()
        @QuartzCore.CATransaction::set_disable_actions(true)
        run.stage.show(run.player.frame(local_t))
        run.caption.show(
          run.notes.iter().find_first(n => local_t >= n.0 && local_t < n.0 + note_hold),
        )
        @QuartzCore.CATransaction::commit()
      }
    }
    pick.ops = blend_ops(comp, view, width, height)
    pick.flash = composition_flash(comp, view)
    pick.bg = canvas_background(comp, view)
    let pointer_shot = match view.incoming {
      Some(i) =>
        if view.outgoing is Some(o) && view.progress < 0.5 {
          Some(o)
        } else {
          Some(i)
        }
      None => None
    }
    match pointer_shot {
      Some(i) => {
        let local_t = comp.shot_time(i, t)
        let (ox, oy) = comp.origin(i)
        match runs[i].pointer.at(local_t) {
          Some((x, y)) => cam.point_xy(x + ox, y + oy)
          None => cam.hide_cursor()
        }
        cam.tick(click=runs[i].pointer.clicking(local_t))
      }
      None => {
        cam.hide_cursor()
        cam.tick(click=false)
      }
    }
  }
  for path in cam.write("\{out}/\{comp.id}") {
    println("film: \{path}")
  }
  let cursor_samples : Array[@MotionCore.VectorCursor] = []
  for f in 0..<frames {
    let t = f.to_double() / fps
    let view = comp.frame_at(t)
    let pointer_shot = match view.incoming {
      Some(i) =>
        if view.outgoing is Some(o) && view.progress < 0.5 {
          Some(o)
        } else {
          Some(i)
        }
      None => None
    }
    let sample = match pointer_shot {
      Some(i) => {
        let local_t = comp.shot_time(i, t)
        let (ox, oy) = comp.origin(i)
        match runs[i].pointer.at(local_t) {
          Some((x, y)) => ({
            x: x + ox,
            y: y + oy,
            visible: true,
            click: runs[i].pointer.clicking(local_t),
          } : @MotionCore.VectorCursor)
          None => ({ x: 0.0, y: 0.0, visible: false, click: false } : @MotionCore.VectorCursor)
        }
      }
      None => ({ x: 0.0, y: 0.0, visible: false, click: false } : @MotionCore.VectorCursor)
    }
    cursor_samples.push(sample)
  }
  let captions = if options.vector_captions {
    let notes : Array[(Double, String)] = []
    for i, run in runs {
      for n in run.notes {
        notes.push((starts[i] + n.0, n.1))
      }
    }
    @MotionCore.sample_vector_captions(notes, seconds, fps)
  } else {
    ([] : Array[@MotionCore.VectorCaption])
  }
  if options.vector_svg {
    let emit = @MotionCore.emit_composition_vector_svg(
      comp,
      fps,
      cursor=cursor_samples,
      captions~,
    )
    let path = "\{out}/\{comp.id}.vector.svg"
    match @Foundation.NSString::of(emit.output).data_using_encoding(
      @Foundation.NSUTF8StringEncoding,
    ) {
      Some(d) =>
        if d.write_to_file(path) {
          println("film: \{path} (vector ok=\{emit.ok}, notes=\{emit.notes.length()})")
        } else {
          fail("could not write \{path}")
        }
      None => fail("could not encode \{path}")
    }
  }
  if options.lottie {
    let emit = @MotionCore.emit_composition_lottie(
      comp,
      fps,
      cursor=cursor_samples,
      captions~,
    )
    let path = "\{out}/\{comp.id}.lottie.json"
    match @Foundation.NSString::of(emit.output).data_using_encoding(
      @Foundation.NSUTF8StringEncoding,
    ) {
      Some(d) =>
        if d.write_to_file(path) {
          println("film: \{path} (lottie ok=\{emit.ok}, notes=\{emit.notes.length()})")
        } else {
          fail("could not write \{path}")
        }
      None => fail("could not encode \{path}")
    }
  }
  let contract = contract_json(comp, fps, frames)
  let data = @Foundation.NSString::of(contract).data_using_encoding(
    @Foundation.NSUTF8StringEncoding,
  )
  let path = "\{out}/\{comp.id}.contract.json"
  match data {
    Some(d) =>
      if d.write_to_file(path) {
        println("film: \{path}")
      } else {
        fail("could not write \{path}")
      }
    None => fail("could not encode contract")
  }
}

///|
fn canvas_background(
  comp : @MotionCore.Composition,
  view : @MotionCore.CompositionFrame,
) -> @MotionCore.Color {
  match view.outgoing {
    Some(i) => comp.shots[i].scene.background
    None =>
      match view.incoming {
        Some(i) => comp.shots[i].scene.background
        None => comp.background
      }
  }
}

///|
fn composition_flash(
  comp : @MotionCore.Composition,
  view : @MotionCore.CompositionFrame,
) -> Double {
  match (view.outgoing, view.incoming, view.transition) {
    (Some(_), Some(in_i), @MotionCore.PushCut) =>
      @MotionCore.push_cut_pose(view.progress, comp.overlap_frames(in_i)).flash
    _ => 0.0
  }
}

///|
fn blend_ops(
  comp : @MotionCore.Composition,
  view : @MotionCore.CompositionFrame,
  width : Double,
  height : Double,
) -> Array[DrawOp] {
  let ops : Array[DrawOp] = []
  let p = view.progress
  match (view.outgoing, view.incoming, view.transition) {
    (Some(out_i), Some(in_i), @MotionCore.Fade) => {
      ops.push({ index: out_i, alpha: 1.0, dx: 0.0, dy: 0.0, scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None })
      ops.push({ index: in_i, alpha: p, dx: 0.0, dy: 0.0, scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None })
    }
    (Some(out_i), Some(in_i), @MotionCore.Slide(edge)) => {
      let (odx, ody, idx, idy) = slide_shift(edge, p, width, height)
      ops.push({ index: out_i, alpha: 1.0, dx: odx, dy: ody, scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None })
      ops.push({ index: in_i, alpha: 1.0, dx: idx, dy: idy, scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None })
    }
    (Some(out_i), Some(in_i), @MotionCore.Wipe(edge)) => {
      ops.push({ index: out_i, alpha: 1.0, dx: 0.0, dy: 0.0, scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None })
      ops.push({
        index: in_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: Some(@MotionCore.wipe_clip(edge, p, width, height)),
      })
    }
    (Some(out_i), Some(in_i), @MotionCore.Iris) => {
      ops.push({ index: out_i, alpha: 1.0, dx: 0.0, dy: 0.0, scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None })
      ops.push({
        index: in_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: Some(@MotionCore.iris_clip(p, width, height)),
      })
    }
    (Some(out_i), Some(in_i), @MotionCore.ClockWipe) => {
      ops.push({ index: out_i, alpha: 1.0, dx: 0.0, dy: 0.0, scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None })
      ops.push({
        index: in_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: Some(@MotionCore.clock_wipe_clip(p, width, height)),
      })
    }
    (Some(out_i), Some(in_i), @MotionCore.PushCut) => {
      let pose = @MotionCore.push_cut_pose(p, comp.overlap_frames(in_i))
      ops.push({
        index: out_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: pose.outgoing_scale,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
      if pose.show_incoming {
        ops.push({
          index: in_i,
          alpha: 1.0,
          dx: 0.0,
          dy: 0.0,
          scale: pose.incoming_scale,
          flip_deg: 0.0,
          flip_rotate_x: false,
          flip_perspective: 1000.0,
          clip: None,
        })
      }
    }
    (Some(out_i), Some(in_i), @MotionCore.Flip(edge)) => {
      let persp = @MotionCore.flip_default_perspective()
      let out_deg = @MotionCore.flip_rotation(edge, false, p)
      let in_deg = @MotionCore.flip_rotation(edge, true, p)
      let rot_x = @MotionCore.flip_rotate_x(edge)
      if !@MotionCore.flip_faces_away(out_deg) {
        ops.push({
          index: out_i,
          alpha: 1.0,
          dx: 0.0,
          dy: 0.0,
          scale: 1.0,
          clip: None,
          flip_deg: out_deg,
          flip_rotate_x: rot_x,
          flip_perspective: persp,
        })
      }
      if !@MotionCore.flip_faces_away(in_deg) {
        ops.push({
          index: in_i,
          alpha: 1.0,
          dx: 0.0,
          dy: 0.0,
          scale: 1.0,
          clip: None,
          flip_deg: in_deg,
          flip_rotate_x: rot_x,
          flip_perspective: persp,
        })
      }
    }
    (_, Some(in_i), _) =>
      ops.push({ index: in_i, alpha: 1.0, dx: 0.0, dy: 0.0, scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None })
    _ => ()
  }
  ops
}

///|
/// Outgoing then incoming translation, in a y-down canvas.
fn slide_shift(
  edge : @MotionCore.SlideEdge,
  p : Double,
  width : Double,
  height : Double,
) -> (Double, Double, Double, Double) {
  match edge {
    FromLeft => (width * p, 0.0, -width * (1.0 - p), 0.0)
    FromRight => (-width * p, 0.0, width * (1.0 - p), 0.0)
    FromTop => (0.0, height * p, 0.0, -height * (1.0 - p))
    FromBottom => (0.0, -height * p, 0.0, height * (1.0 - p))
  }
}

///|
/// Clip the flipped y-down canvas to a rect, circle, or clock pie.
fn apply_shot_clip(cg : @CoreGraphics.CGContext, clip : @MotionCore.ShotClip) -> Unit {
  match clip {
    @MotionCore.Rect(x, y, w, h) =>
      @CoreGraphics.cg_context_clip_to_rect(
        Some(cg),
        @CoreFoundation.CGRect::new(x, y, w, h),
      )
    @MotionCore.Circle(cx, cy, r) => {
      if r <= 0.0 {
        @CoreGraphics.cg_context_clip_to_rect(
          Some(cg),
          @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0),
        )
      } else {
        match @CoreGraphics.cg_path_create_mutable() {
          Some(retained) => {
            let p = Some(retained.raw())
            @CoreGraphics.cg_path_add_ellipse_in_rect(
              p,
              None,
              @CoreFoundation.CGRect::new(cx - r, cy - r, r * 2.0, r * 2.0),
            )
            @CoreGraphics.cg_context_add_path(Some(cg), Some(retained.raw().as_cgpath()))
            @CoreGraphics.cg_context_clip(Some(cg))
          }
          None => ()
        }
      }
    }
    @MotionCore.Pie(cx, cy, r, progress) => {
      if r <= 0.0 || progress <= 0.0 {
        @CoreGraphics.cg_context_clip_to_rect(
          Some(cg),
          @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0),
        )
      } else if progress >= 1.0 {
        apply_shot_clip(cg, @MotionCore.Circle(cx, cy, r))
      } else {
        match @CoreGraphics.cg_path_create_mutable() {
          Some(retained) => {
            let p = Some(retained.raw())
            let two_pi = 6.283185307179586
            let start = -1.5707963267948966 // 12 o'clock in y-down user space
            let end = start + progress * two_pi
            @CoreGraphics.cg_path_move_to_point(p, None, cx, cy)
            @CoreGraphics.cg_path_add_line_to_point(p, None, cx, cy - r)
            // After the film flip, increasing CG angles sweep visually clockwise.
            @CoreGraphics.cg_path_add_arc(p, None, cx, cy, r, start, end, false)
            @CoreGraphics.cg_path_close_subpath(p)
            @CoreGraphics.cg_context_add_path(Some(cg), Some(retained.raw().as_cgpath()))
            @CoreGraphics.cg_context_clip(Some(cg))
          }
          None => ()
        }
      }
    }
  }
}


///|
/// Offscreen RGBA bitmap matching `dest`'s pixel size, sized in points.
fn composition_scratch_rep(
  width : Double,
  height : Double,
  dest : @AppKit.NSBitmapImageRep,
) -> @AppKit.NSBitmapImageRep? {
  guard @AppKit.ns_device_rgb_color_space() is Some(rgb) else { return None }
  let pw = dest.as_nsimagerep().pixels_wide()
  let ph = dest.as_nsimagerep().pixels_high()
  guard @AppKit.NSBitmapImageRep::new_with_bitmap_data_planes(
      b"",
      pixels_wide=pw,
      pixels_high=ph,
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
/// Clear `rep` to transparent, then render the stage with the solo-film y-flip
/// and shot origin. Does not reparent the stage.
fn render_shot_to_rep(
  rep : @AppKit.NSBitmapImageRep,
  run : ShotRun,
  ox : Double,
  oy : Double,
  width : Double,
  height : Double,
) -> Unit raise {
  guard @AppKit.NSGraphicsContext::graphics_context_with_bitmap_image_rep(rep)
    is Some(ctx) else {
    fail("no graphics context for flip scratch")
  }
  @AppKit.NSGraphicsContext::save_graphics_state_cls()
  @AppKit.NSGraphicsContext::set_current_context(Some(ctx))
  @AppKit.NSColor::clear_color().set_fill()
  @AppKit.NSBezierPath::fill_rect(
    @CoreFoundation.CGRect::new(0.0, 0.0, width, height),
  )
  @AppKit.NSGraphicsContext::restore_graphics_state_cls()
  let cg = ctx.cg_context()
  @CoreGraphics.cg_context_save_g_state(Some(cg))
  @CoreGraphics.cg_context_translate_ctm(Some(cg), 0.0, height)
  @CoreGraphics.cg_context_scale_ctm(Some(cg), 1.0, -1.0)
  @CoreGraphics.cg_context_translate_ctm(Some(cg), ox, oy)
  flip_shadow_offset_y(run.stage.container)
  run.stage.container.render_in_context(cg)
  flip_shadow_offset_y(run.stage.container)
  @CoreGraphics.cg_context_restore_g_state(Some(cg))
  ctx.flush_graphics()
}

///|
fn sample_rgba8(
  px : Bytes,
  width : Int,
  height : Int,
  x : Double,
  y : Double,
) -> (Double, Double, Double, Double) {
  // Bilinear sample; coordinates in pixel space with (0,0) top-left.
  if width <= 0 || height <= 0 {
    return (0.0, 0.0, 0.0, 0.0)
  }
  let max_x = (width - 1).to_double()
  let max_y = (height - 1).to_double()
  if x < 0.0 || y < 0.0 || x > max_x || y > max_y {
    return (0.0, 0.0, 0.0, 0.0)
  }
  let x0 = x.floor().to_int()
  let y0 = y.floor().to_int()
  let x1 = if x0 + 1 < width { x0 + 1 } else { x0 }
  let y1 = if y0 + 1 < height { y0 + 1 } else { y0 }
  let tx = x - x0.to_double()
  let ty = y - y0.to_double()
  fn at(ix : Int, iy : Int) -> (Double, Double, Double, Double) {
    let i = (iy * width + ix) * 4
    (
      px[i].to_int().to_double() / 255.0,
      px[i + 1].to_int().to_double() / 255.0,
      px[i + 2].to_int().to_double() / 255.0,
      px[i + 3].to_int().to_double() / 255.0,
    )
  }
  let c00 = at(x0, y0)
  let c10 = at(x1, y0)
  let c01 = at(x0, y1)
  let c11 = at(x1, y1)
  fn mix(a : Double, b : Double, t : Double) -> Double { a + (b - a) * t }
  let r0 = mix(c00.0, c10.0, tx)
  let g0 = mix(c00.1, c10.1, tx)
  let b0 = mix(c00.2, c10.2, tx)
  let a0 = mix(c00.3, c10.3, tx)
  let r1 = mix(c01.0, c11.0, tx)
  let g1 = mix(c01.1, c11.1, tx)
  let b1 = mix(c01.2, c11.2, tx)
  let a1 = mix(c01.3, c11.3, tx)
  (mix(r0, r1, ty), mix(g0, g1, ty), mix(b0, b1, ty), mix(a0, a1, ty))
}

///|
/// Perspective-resample a shot bitmap into a new RGBA8 buffer (top-left origin).
/// Each destination pixel integrates the inverse-projected source span across
/// that pixel, so a near-edge-on flip does not skip thin features between
/// point samples (the stair-stepped spindle on the raster path).
fn flip_resample_rgba(
  src : Bytes,
  src_w : Int,
  src_h : Int,
  degrees : Double,
  rotate_x : Bool,
  perspective : Double,
  canvas_w : Double,
  canvas_h : Double,
) -> Bytes {
  if src_w <= 0 || src_h <= 0 {
    return Bytes::make(0, b'\x00')
  }
  let sx = src_w.to_double() / canvas_w
  let sy = src_h.to_double() / canvas_h
  fn clamp_byte(v : Double) -> Byte {
    let n = (v * 255.0).round().to_int()
    (if n < 0 { 0 } else if n > 255 { 255 } else { n }).to_byte()
  }
  fn unproject(cx : Double, cy : Double) -> (Double, Double)? {
    @MotionCore.flip_unproject_point(
      cx,
      cy,
      degrees,
      rotate_x,
      perspective,
      canvas_w,
      canvas_h,
    )
  }
  Bytes::makei(src_w * src_h * 4, i => {
    let pix = i / 4
    let ch = i % 4
    let px = pix % src_w
    let py = pix / src_w
    let canvas_x = (px.to_double() + 0.5) / sx
    let canvas_y = (py.to_double() + 0.5) / sy
    let half_x = 0.5 / sx
    let half_y = 0.5 / sy
    let edge_a = if rotate_x {
      unproject(canvas_x, canvas_y - half_y)
    } else {
      unproject(canvas_x - half_x, canvas_y)
    }
    let edge_b = if rotate_x {
      unproject(canvas_x, canvas_y + half_y)
    } else {
      unproject(canvas_x + half_x, canvas_y)
    }
    let span = match (edge_a, edge_b) {
      (Some(a), Some(b)) =>
        if rotate_x {
          (b.1 - a.1).abs() * sy
        } else {
          (b.0 - a.0).abs() * sx
        }
      _ => 1.0
    }
    let mut samples = span.ceil().to_int()
    if samples < 1 {
      samples = 1
    }
    if samples > 24 {
      samples = 24
    }
    let mut acc_r = 0.0
    let mut acc_g = 0.0
    let mut acc_b = 0.0
    let mut acc_a = 0.0
    let mut hits = 0
    for k in 0..<samples {
      let t = (k.to_double() + 0.5) / samples.to_double()
      let cx = if rotate_x {
        canvas_x
      } else {
        canvas_x - half_x + (2.0 * half_x) * t
      }
      let cy = if rotate_x {
        canvas_y - half_y + (2.0 * half_y) * t
      } else {
        canvas_y
      }
      match unproject(cx, cy) {
        None => ()
        Some((sx_c, sy_c)) => {
          let src_x = sx_c * sx - 0.5
          let src_y = sy_c * sy - 0.5
          let (r, g, b, a) = sample_rgba8(src, src_w, src_h, src_x, src_y)
          acc_r = acc_r + r * a
          acc_g = acc_g + g * a
          acc_b = acc_b + b * a
          acc_a = acc_a + a
          hits = hits + 1
        }
      }
    }
    if hits == 0 || acc_a <= 0.0 {
      b'\x00'
    } else {
      let a = acc_a / hits.to_double()
      let r = acc_r / acc_a
      let g = acc_g / acc_a
      let b = acc_b / acc_a
      match ch {
        0 => clamp_byte(r)
        1 => clamp_byte(g)
        2 => clamp_byte(b)
        _ => clamp_byte(a)
      }
    }
  })
}

fn draw_flipped_shot(
  cg : @CoreGraphics.CGContext,
  dest : @AppKit.NSBitmapImageRep,
  run : ShotRun,
  ox : Double,
  oy : Double,
  width : Double,
  height : Double,
  op : DrawOp,
) -> Unit raise {
  guard composition_scratch_rep(width, height, dest) is Some(scratch) else {
    fail("could not allocate flip scratch bitmap")
  }
  render_shot_to_rep(scratch, run, ox, oy, width, height)
  guard scratch.cg_image().to_rgba_bytes(premultiplied=false, srgb=true)
    is Some((pw, ph, src)) else {
    fail("could not read flip scratch pixels")
  }
  let warped = flip_resample_rgba(
    src,
    pw,
    ph,
    op.flip_deg,
    op.flip_rotate_x,
    op.flip_perspective,
    width,
    height,
  )
  guard
    @CoreGraphics.CGImage::create_rgba8(pw, ph, warped, premultiplied=false)
    is Some(img) else {
    fail("could not build flip CGImage")
  }
  // Draw in the bitmap's native y-up space so row 0 (top) stays at the top.
  @CoreGraphics.cg_context_save_g_state(Some(cg))
  @CoreGraphics.cg_context_set_alpha(Some(cg), op.alpha)
  match op.clip {
    Some(clip) => {
      // Clips are authored in y-down canvas space; convert via the film flip.
      @CoreGraphics.cg_context_translate_ctm(Some(cg), 0.0, height)
      @CoreGraphics.cg_context_scale_ctm(Some(cg), 1.0, -1.0)
      apply_shot_clip(cg, clip)
      @CoreGraphics.cg_context_translate_ctm(Some(cg), 0.0, height)
      @CoreGraphics.cg_context_scale_ctm(Some(cg), 1.0, -1.0)
    }
    None => ()
  }
  @CoreGraphics.cg_context_begin_transparency_layer(Some(cg), None)
  @CoreGraphics.cg_context_draw_image(
    Some(cg),
    @CoreFoundation.CGRect::new(0.0, 0.0, width, height),
    Some(img.raw()),
  )
  @CoreGraphics.cg_context_end_transparency_layer(Some(cg))
  @CoreGraphics.cg_context_restore_g_state(Some(cg))
}

///|
fn draw_composition(
  rep : @AppKit.NSBitmapImageRep,
  comp : @MotionCore.Composition,
  runs : Array[ShotRun],
  pick : FramePick,
  width : Double,
  height : Double,
) -> Unit raise {
  guard @AppKit.NSGraphicsContext::graphics_context_with_bitmap_image_rep(rep)
    is Some(ctx) else {
    fail("no graphics context for the bitmap")
  }
  @AppKit.NSGraphicsContext::save_graphics_state_cls()
  @AppKit.NSGraphicsContext::set_current_context(Some(ctx))
  let bg = pick.bg
  @AppKit.NSColor::color_with_srgb_red(bg.r, green=bg.g, blue=bg.b, alpha=bg.a).set_fill()
  @AppKit.NSBezierPath::fill_rect(
    @CoreFoundation.CGRect::new(0.0, 0.0, width, height),
  )
  @AppKit.NSGraphicsContext::restore_graphics_state_cls()
  let cg = ctx.cg_context()
  for op in pick.ops {
    let (ox, oy) = comp.origin(op.index)
    if op.flip_deg != 0.0 {
      draw_flipped_shot(cg, rep, runs[op.index], ox, oy, width, height, op)
    } else {
      @CoreGraphics.cg_context_save_g_state(Some(cg))
      // Same flip as a solo film: bitmap is bottom-left, the stage is y-down.
      @CoreGraphics.cg_context_translate_ctm(Some(cg), 0.0, height)
      @CoreGraphics.cg_context_scale_ctm(Some(cg), 1.0, -1.0)
      // Group the whole shot first, then multiply by op.alpha once. CALayer
      // render_in_context does not reliably honour CGContextSetAlpha for
      // sublayers; a transparency layer composites the group with that alpha.
      @CoreGraphics.cg_context_set_alpha(Some(cg), op.alpha)
      match op.clip {
        Some(clip) => apply_shot_clip(cg, clip)
        None => ()
      }
      if op.scale != 1.0 {
        let cx = width / 2.0
        let cy = height / 2.0
        @CoreGraphics.cg_context_translate_ctm(Some(cg), cx, cy)
        @CoreGraphics.cg_context_scale_ctm(Some(cg), op.scale, op.scale)
        @CoreGraphics.cg_context_translate_ctm(Some(cg), -cx, -cy)
      }
      @CoreGraphics.cg_context_translate_ctm(Some(cg), op.dx + ox, op.dy + oy)
      @CoreGraphics.cg_context_begin_transparency_layer(Some(cg), None)
      flip_shadow_offset_y(runs[op.index].stage.container)
      runs[op.index].stage.container.render_in_context(cg)
      flip_shadow_offset_y(runs[op.index].stage.container)
      @CoreGraphics.cg_context_end_transparency_layer(Some(cg))
      @CoreGraphics.cg_context_restore_g_state(Some(cg))
    }
  }
  if pick.flash > 0.0 {
    let flash = @MotionCore.push_cut_flash_color()
    @CoreGraphics.cg_context_save_g_state(Some(cg))
    @CoreGraphics.cg_context_set_rgb_fill_color(
      Some(cg),
      flash.r,
      flash.g,
      flash.b,
      pick.flash,
    )
    @CoreGraphics.cg_context_fill_rect(
      Some(cg),
      @CoreFoundation.CGRect::new(0.0, 0.0, width, height),
    )
    @CoreGraphics.cg_context_restore_g_state(Some(cg))
  }
  ctx.flush_graphics()
}

///|
fn json_escape(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\n' => out.write_string("\\n")
      _ => out.write_char(c)
    }
  }
  out.to_string()
}

///|
fn num(x : Double) -> String {
  let r = (x * 1000.0).round() / 1000.0
  r.to_string()
}

///|
/// Recording contract written beside the reel: timeline placement, the
/// transition into each shot, export sampling, and the prove result of each
/// shot's own script.
fn contract_json(
  comp : @MotionCore.Composition,
  fps : Double,
  frames : Int,
) -> String {
  let (width, height) = comp.canvas()
  let starts = comp.starts()
  let out = StringBuilder()
  out.write_string("{\n")
  out.write_string("  \"id\": \"\{json_escape(comp.id)}\",\n")
  out.write_string("  \"fps\": \{num(fps)},\n")
  out.write_string("  \"duration\": \{num(comp.duration())},\n")
  out.write_string("  \"frames\": \{frames},\n")
  out.write_string("  \"canvas\": [\{num(width)}, \{num(height)}],\n")
  out.write_string("  \"shots\": [\n")
  for i, shot in comp.shots {
    let overlap = match comp.incoming_overlap(i) {
      Some((a, b)) => "[\{num(a)}, \{num(b)}]"
      None => "null"
    }
    out.write_string("    {\n")
    out.write_string("      \"name\": \"\{json_escape(shot.name)}\",\n")
    out.write_string("      \"start\": \{num(starts[i])},\n")
    out.write_string("      \"duration\": \{num(shot.duration)},\n")
    out.write_string("      \"wall_duration\": \{num(shot.wall_duration())},\n")
    out.write_string("      \"playback_rate\": \{num(shot.rate())},\n")
    match shot.freeze {
      Some(t) => out.write_string("      \"freeze\": \{num(t)},\n")
      None => out.write_string("      \"freeze\": null,\n")
    }
    out.write_string("      \"offset\": \{num(shot.offset)},\n")
    out.write_string(
      "      \"transition\": \"\{shot.transition.label()}\",\n",
    )
    out.write_string("      \"overlap\": \{overlap}\n")
    if i + 1 == comp.shots.length() {
      out.write_string("    }\n")
    } else {
      out.write_string("    },\n")
    }
  }
  out.write_string("  ],\n")
  out.write_string("  \"prove\": [\n")
  for i, shot in comp.shots {
    let trace = @MotionQuery.Trace::new(shot.scene, events=shot.events)
    let stage = trace.stage()
    let frame = trace.frame(0.0)
    let keys = []
    for n in frame.nodes {
      if n.mask_of is None && !keys.contains(n.key) {
        keys.push(n.key)
      }
    }
    let checks : Array[@MotionQuery.NamedCheck] = []
    for key in keys {
      checks.push({
        label: "\{key} drawn",
        severity: @MotionQuery.Warning,
        holds: @MotionQuery.Holds::Frame(@MotionQuery.drawn(key)),
      })
      checks.push({
        label: "\{key} on stage",
        severity: @MotionQuery.Error,
        holds: @MotionQuery.Holds::Frame(@MotionQuery.on_stage(key, stage)),
      })
    }
    let report = @MotionQuery.prove(trace, shot.duration, checks)
    out.write_string("    {\n")
    out.write_string("      \"shot\": \"\{json_escape(shot.name)}\",\n")
    out.write_string("      \"ok\": \{report.ok},\n")
    out.write_string("      \"pass\": \{report.pass},\n")
    out.write_string("      \"fail\": \{report.fail},\n")
    out.write_string("      \"failures\": [\n")
    let fails = report.outcomes.filter(o => o is @MotionQuery.Fail(_))
    for j, o in fails {
      match o {
        @MotionQuery.Fail(label~, message~, ..) => {
          let comma = if j + 1 == fails.length() { "" } else { "," }
          out.write_string(
            "        {\"label\": \"\{json_escape(label)}\", \"message\": \"\{json_escape(message)}\"}\{comma}\n",
          )
        }
        _ => ()
      }
    }
    out.write_string("      ]\n")
    if i + 1 == comp.shots.length() {
      out.write_string("    }\n")
    } else {
      out.write_string("    },\n")
    }
  }
  out.write_string("  ]\n")
  out.write_string("}\n")
  out.to_string()
}
