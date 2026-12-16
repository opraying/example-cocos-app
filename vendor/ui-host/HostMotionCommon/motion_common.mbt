///|
/// Shared zero-FFI (`native+js`) UI motion lowering helpers used by every
/// `HostMotion*` driver (Core Animation, WAAPI, and the presentation sampler).
///
/// Single source of truth for converting `@UiHostCore.AnimTransition`,
/// `@Taffy.Rect`, `@FabricStyle.NodeVisuals`/`VisualPatch`, and
/// `@UiHostCore.PresenceEffect` into compositor `@MotionUi.Change` lists.

///|
/// Convert `@UiHostCore.AnimTransition` into `@MotionCurve.Curve`.
pub fn curve_of_transition(
  tr : @UiHostCore.AnimTransition,
) -> @MotionCurve.Curve {
  match tr {
    Immediate => Instant
    Timing(duration_ms~, easing~, delay_ms~) => {
      let dur = duration_ms / 1000.0
      let delay = (delay_ms / 1000.0).max(0.0)
      if dur <= 0.0 && delay <= 0.0 {
        return Instant
      }
      match easing {
        Linear => @MotionCurve.Curve::timing(dur, ease=Linear, delay~)
        EaseIn => @MotionCurve.Curve::timing(dur, ease=InCubic, delay~)
        EaseOut => @MotionCurve.Curve::timing(dur, ease=OutCubic, delay~)
        EaseInOut => @MotionCurve.Curve::timing(dur, ease=InOutCubic, delay~)
        CubicBezier(x1, y1, x2, y2) =>
          @MotionCurve.Curve::timing(dur, ease=Bezier(x1, y1, x2, y2), delay~)
        Spring(stiffness~, damping~, mass~) =>
          @MotionCurve.Curve::spring(
            @MotionCore.Spring::new(stiffness~, damping~, mass~),
            play_in=dur,
            delay~,
          )
      }
    }
    Spring(stiffness~, damping~, mass~, velocity~) =>
      @MotionCurve.Curve::spring(
        @MotionCore.Spring::new(stiffness~, damping~, mass~, velocity~),
      )
  }
}

///|
/// Convert a Tailwind `RgbaColor` (0–255) into a normalized `@MotionLower.Sample::Rgba`.
pub fn rgba_sample(c : @TailwindTokens.RgbaColor) -> @MotionLower.Sample {
  Rgba(
    c.r().to_double() / 255.0,
    c.g().to_double() / 255.0,
    c.b().to_double() / 255.0,
    c.a().to_double() / 255.0,
  )
}

///|
/// Extract a scalar corner radius from an optional Tailwind `CornerRadiiSpec`.
pub fn corner_radius_of(cr : @TailwindTokens.CornerRadiiSpec?) -> Double {
  match cr {
    Some(spec) if spec.curve != Square =>
      spec.tl.max(spec.tr).max(spec.br).max(spec.bl).max(0.0)
    _ => 0.0
  }
}

///|
/// Extract `(width, rgba_sample)` when all 4 border sides are uniform (or invisible);
/// returns `None` for non-uniform per-edge borders.
pub fn uniform_border_of(
  bs : @TailwindTokens.BorderSides?,
) -> (Double, @MotionLower.Sample)? {
  match bs {
    None => Some((0.0, Rgba(0.0, 0.0, 0.0, 0.0)))
    Some(s) if !s.is_visible() => Some((0.0, Rgba(0.0, 0.0, 0.0, 0.0)))
    Some(s) =>
      if s.top_width == s.right_width &&
        s.top_width == s.bottom_width &&
        s.top_width == s.left_width &&
        s.top_color == s.right_color &&
        s.top_color == s.bottom_color &&
        s.top_color == s.left_color {
        Some(
          (
            s.top_width,
            rgba_sample(@TailwindTokens.RgbaColor::from_u32(s.top_color)),
          ),
        )
      } else {
        None
      }
  }
}

///|
/// Build an `@MotionLower.Sample::Affine` for a `Transform2D` pivoted around `(w/2, h/2)`.
/// Pass `w = 0.0, h = 0.0` for layers whose `anchorPoint` is already `(0.5, 0.5)` (e.g. UIKit).
pub fn affine_sample_of(
  w : Double,
  h : Double,
  tr : @FabricStyle.Transform2D,
) -> @MotionLower.Sample {
  Affine(
    @MotionUi.centered_affine(
      w,
      h,
      tx=tr.tx,
      ty=tr.ty,
      sx=tr.sx,
      sy=tr.sy,
      rotate_deg=tr.rotate_deg,
    ),
  )
}

///|
/// Lower a frame FLIP transition (`from_rect -> to_rect`) into `Position` and
/// `Bounds` compositor changes.
///
/// - `centered_anchor`: when `true` (UIKit `anchorPoint = (0.5, 0.5)`), `Position`
///   endpoints are rect centers `(x + w/2, y + h/2)` instead of top-left `(x, y)`.
/// - `bounds_mode`: `Residual` for Core Animation / Sampler, `FromPresentation` for WAAPI.
/// - `epsilon`: minimum delta threshold (`0.0` = exact inequality, `0.5` = sub-pixel guard for DOM).
pub fn build_frame_changes(
  from_rect : @Taffy.Rect,
  to_rect : @Taffy.Rect,
  curve : @MotionCurve.Curve,
  centered_anchor~ : Bool = false,
  bounds_mode~ : @MotionUi.Mode = Residual,
  epsilon~ : Double = 0.0,
) -> Array[@MotionUi.Change] {
  let changes : Array[@MotionUi.Change] = []
  let (fx, fy, tx, ty) = if centered_anchor {
    (
      from_rect.x + from_rect.w * 0.5,
      from_rect.y + from_rect.h * 0.5,
      to_rect.x + to_rect.w * 0.5,
      to_rect.y + to_rect.h * 0.5,
    )
  } else {
    (from_rect.x, from_rect.y, to_rect.x, to_rect.y)
  }
  let pos_moved = if epsilon > 0.0 {
    (fx - tx).abs() > epsilon || (fy - ty).abs() > epsilon
  } else {
    fx != tx || fy != ty
  }
  if pos_moved {
    changes.push(
      @MotionUi.Change::new(
        Position,
        from=Point(fx, fy),
        to=Point(tx, ty),
        curve~,
        mode=Residual,
      ),
    )
  }
  let size_changed = if epsilon > 0.0 {
    (from_rect.w - to_rect.w).abs() > epsilon ||
    (from_rect.h - to_rect.h).abs() > epsilon
  } else {
    from_rect.w != to_rect.w || from_rect.h != to_rect.h
  }
  if size_changed {
    changes.push(
      @MotionUi.Change::new(
        Bounds,
        from=Point(from_rect.w, from_rect.h),
        to=Point(to_rect.w, to_rect.h),
        curve~,
        mode=bounds_mode,
      ),
    )
  }
  changes
}

///|
/// GPU-composited DOM FLIP lowering (`from_rect -> to_rect`) that never mutates
/// CSS `width` / `height` on the main thread. When size changes, emits a single
/// centered `AffineTransform` (`matrix(sx, 0, 0, sy, dcx, dcy) -> identity`)
/// aligned with CSS `transform-origin: 50% 50%`; when only position changes,
/// emits a pure GPU `Position` translate.
pub fn build_dom_flip_changes(
  from_rect : @Taffy.Rect,
  to_rect : @Taffy.Rect,
  curve : @MotionCurve.Curve,
  epsilon~ : Double = 0.5,
) -> Array[@MotionUi.Change] {
  let dx = from_rect.x - to_rect.x
  let dy = from_rect.y - to_rect.y
  let dw = (from_rect.w - to_rect.w).abs()
  let dh = (from_rect.h - to_rect.h).abs()
  let pos_moved = if epsilon > 0.0 {
    dx.abs() > epsilon || dy.abs() > epsilon
  } else {
    dx != 0.0 || dy != 0.0
  }
  let size_changed = if epsilon > 0.0 {
    dw > epsilon || dh > epsilon
  } else {
    dw != 0.0 || dh != 0.0
  }
  if !pos_moved && !size_changed {
    return []
  }
  if size_changed && to_rect.w > 0.5 && to_rect.h > 0.5 {
    let sx = from_rect.w / to_rect.w
    let sy = from_rect.h / to_rect.h
    let dcx = from_rect.x + from_rect.w * 0.5 - (to_rect.x + to_rect.w * 0.5)
    let dcy = from_rect.y + from_rect.h * 0.5 - (to_rect.y + to_rect.h * 0.5)
    [
      @MotionUi.Change::new(
        AffineTransform,
        from=Affine(
          @MotionUi.centered_affine(0.0, 0.0, tx=dcx, ty=dcy, sx~, sy~),
        ),
        to=Affine(@MotionUi.centered_affine(0.0, 0.0)),
        curve~,
        mode=FromPresentation,
      ),
    ]
  } else if pos_moved {
    [
      @MotionUi.Change::new(
        Position,
        from=Point(from_rect.x, from_rect.y),
        to=Point(to_rect.x, to_rect.y),
        curve~,
        mode=Residual,
      ),
    ]
  } else {
    []
  }
}

///|
/// Lower patched visual property differences (`opacity`, `transform`, `background`,
/// `corner_radii`, uniform `border_sides`) into compositor `@MotionUi.Change`s.
pub fn build_visual_changes(
  prev_vis : @FabricStyle.NodeVisuals,
  next_vis : @FabricStyle.NodeVisuals,
  patch : @FabricStyle.VisualPatch,
  curve : @MotionCurve.Curve,
  node_size : () -> (Double, Double),
) -> Array[@MotionUi.Change] {
  let changes : Array[@MotionUi.Change] = []
  if !(patch.opacity is Keep) && prev_vis.view.opacity != next_vis.view.opacity {
    changes.push(
      @MotionUi.Change::new(
        Opacity,
        from=Scalar(prev_vis.view.opacity),
        to=Scalar(next_vis.view.opacity),
        curve~,
      ),
    )
  }
  if !(patch.transform is Keep) &&
    prev_vis.view.transform != next_vis.view.transform {
    let (w, h) = node_size()
    changes.push(
      @MotionUi.Change::new(
        AffineTransform,
        from=affine_sample_of(w, h, prev_vis.view.transform),
        to=affine_sample_of(w, h, next_vis.view.transform),
        curve~,
      ),
    )
  }
  if next_vis.chrome_mode is Styled {
    if !(patch.background is Keep) &&
      prev_vis.view.background != next_vis.view.background {
      changes.push(
        @MotionUi.Change::new(
          BackgroundColor,
          from=rgba_sample(prev_vis.view.background),
          to=rgba_sample(next_vis.view.background),
          curve~,
        ),
      )
    }
    if !(patch.corner_radii is Keep) {
      let r0 = corner_radius_of(prev_vis.view.corner_radii)
      let r1 = corner_radius_of(next_vis.view.corner_radii)
      if r0 != r1 {
        changes.push(
          @MotionUi.Change::new(
            CornerRadius,
            from=Scalar(r0),
            to=Scalar(r1),
            curve~,
          ),
        )
      }
    }
    if !(patch.border_sides is Keep) {
      match
        (
          uniform_border_of(prev_vis.view.border_sides),
          uniform_border_of(next_vis.view.border_sides),
        ) {
        (Some((w0, c0)), Some((w1, c1))) => {
          if w0 != w1 {
            changes.push(
              @MotionUi.Change::new(
                BorderWidth,
                from=Scalar(w0),
                to=Scalar(w1),
                curve~,
              ),
            )
          }
          if c0 != c1 {
            changes.push(
              @MotionUi.Change::new(BorderColor, from=c0, to=c1, curve~),
            )
          }
        }
        _ => ()
      }
    }
  }
  changes
}

///|
/// Lower a `PresenceEffect` (`Fade`, `Grow`, `Pop`, `Slide`) enter or exit
/// transition into compositor `@MotionUi.Change`s.
pub fn build_presence_changes(
  w : Double,
  h : Double,
  effect : @UiHostCore.PresenceEffect,
  curve : @MotionCurve.Curve,
  entering : Bool,
) -> Array[@MotionUi.Change] {
  let out : Array[@MotionUi.Change] = []
  let (op_a, op_b) = if entering { (0.0, 1.0) } else { (1.0, 0.0) }
  match effect {
    None => ()
    Fade =>
      out.push(
        @MotionUi.Change::new(
          Opacity,
          from=Scalar(op_a),
          to=Scalar(op_b),
          curve~,
        ),
      )
    Grow(scale~) => {
      out.push(
        @MotionUi.Change::new(
          Opacity,
          from=Scalar(op_a),
          to=Scalar(op_b),
          curve~,
        ),
      )
      let scaled = @MotionLower.Sample::Affine(
        @MotionUi.centered_affine(w, h, sx=scale, sy=scale),
      )
      let rest = @MotionLower.Sample::Affine(@MotionUi.centered_affine(w, h))
      let (from_m, to_m) = if entering {
        (scaled, rest)
      } else {
        (rest, scaled)
      }
      out.push(
        @MotionUi.Change::new(AffineTransform, from=from_m, to=to_m, curve~),
      )
    }
    Pop(scale~) => {
      let pop_curve = if entering && curve is Timing(..) {
        @MotionCurve.Curve::pop(seconds=curve.duration().max(0.22))
      } else {
        curve
      }
      out.push(
        @MotionUi.Change::new(
          Opacity,
          from=Scalar(op_a),
          to=Scalar(op_b),
          curve=pop_curve,
        ),
      )
      let scaled = @MotionLower.Sample::Affine(
        @MotionUi.centered_affine(w, h, sx=scale, sy=scale),
      )
      let rest = @MotionLower.Sample::Affine(@MotionUi.centered_affine(w, h))
      let (from_m, to_m) = if entering {
        (scaled, rest)
      } else {
        (rest, scaled)
      }
      out.push(
        @MotionUi.Change::new(
          AffineTransform,
          from=from_m,
          to=to_m,
          curve=pop_curve,
        ),
      )
    }
    Slide(dx~, dy~) => {
      out.push(
        @MotionUi.Change::new(
          Opacity,
          from=Scalar(op_a),
          to=Scalar(op_b),
          curve~,
        ),
      )
      if entering {
        out.push(
          @MotionUi.Change::new(
            Position,
            from=Point(dx, dy),
            to=Point(0.0, 0.0),
            curve~,
            mode=Residual,
          ),
        )
      } else {
        let shifted = @MotionLower.Sample::Affine(
          @MotionUi.centered_affine(w, h, tx=dx, ty=dy),
        )
        let rest = @MotionLower.Sample::Affine(@MotionUi.centered_affine(w, h))
        out.push(
          @MotionUi.Change::new(AffineTransform, from=rest, to=shifted, curve~),
        )
      }
    }
  }
  out
}

///|
/// Recognized Tailwind CSS keyframe animation preset (`animate-*`).
#derive(Eq, Debug)
pub(all) enum TailwindKeyframeKind {
  Spin
  Pulse
  Bounce
  Ping
}

///|
pub impl Show for TailwindKeyframeKind with fn output(self, logger) {
  logger.write_string(
    match self {
      Spin => "Spin"
      Pulse => "Pulse"
      Bounce => "Bounce"
      Ping => "Ping"
    },
  )
}

///|
/// Parse a resolved Tailwind `animation` CSS string (`"spin 1s linear infinite"`,
/// `"pulse ..."`, `"bounce ..."`, `"ping ..."`, `"none"`) into a backend-neutral
/// `TailwindKeyframeKind?`. Returns `None` for `"none"` or unrecognized values.
pub fn parse_tailwind_keyframe(raw : String?) -> TailwindKeyframeKind? {
  guard raw is Some(s) else { return None }
  let trimmed = s.trim()
  if trimmed.is_empty() || trimmed == "none" {
    return None
  }
  if trimmed == "spin" || trimmed.has_prefix("spin ") {
    Some(Spin)
  } else if trimmed == "pulse" || trimmed.has_prefix("pulse ") {
    Some(Pulse)
  } else if trimmed == "bounce" || trimmed.has_prefix("bounce ") {
    Some(Bounce)
  } else if trimmed == "ping" || trimmed.has_prefix("ping ") {
    Some(Ping)
  } else {
    None
  }
}
