/// - **Overlay**: builder-values — `CompiledClassList::apply_with_props`, `apply`, and `resolve` cascade evaluator.

///|
priv struct AccumParts {
  mut borders : BorderSides?
  mut corners : CornerRadiiSpec?
  mut outline_touched : Bool
  mut outline_width : Double
  mut outline_offset : Double
  mut outline_color : UInt32?
  mut outline_style : BorderLineStyle?
  mut shadows : Array[BoxShadowSpec]?
  mut shadow_color : UInt32?
  mut inset_shadows : Array[BoxShadowSpec]?
  mut inset_shadow_color : UInt32?
  mut ring_width : Double
  mut ring_inset : Bool
  mut ring_color : UInt32?
  mut ring_offset : Double
  mut ring_offset_color : UInt32?
  mut inset_ring_width : Double
  mut inset_ring_color : UInt32?
  mut gradient_kind : GradientKindSpec?
  mut gradient_override : GradientSpec?
  mut gradient_cleared : Bool
  mut from_color : UInt32?
  mut from_pos : Double
  mut via_color : UInt32?
  mut via_pos : Double
  mut to_color : UInt32?
  mut to_pos : Double
  mut filter : FilterSpec?
  mut backdrop_filter : FilterSpec?
  transforms : Array[TransformOp]
  mut transforms_cleared : Bool
  mut trans_dur : Double
  mut trans_del : Double
  mut trans_spring : (Double, Double, Double)?
  mut trans_cleared : Bool
}

///|
fn AccumParts::empty() -> AccumParts {
  let nan = f64_nan
  {
    borders: None,
    corners: None,
    outline_touched: false,
    outline_width: nan,
    outline_offset: nan,
    outline_color: None,
    outline_style: None,
    shadows: None,
    shadow_color: None,
    inset_shadows: None,
    inset_shadow_color: None,
    ring_width: nan,
    ring_inset: false,
    ring_color: None,
    ring_offset: nan,
    ring_offset_color: None,
    inset_ring_width: nan,
    inset_ring_color: None,
    gradient_kind: None,
    gradient_override: None,
    gradient_cleared: false,
    from_color: None,
    from_pos: nan,
    via_color: None,
    via_pos: nan,
    to_color: None,
    to_pos: nan,
    filter: None,
    backdrop_filter: None,
    transforms: [],
    transforms_cleared: false,
    trans_dur: nan,
    trans_del: nan,
    trans_spring: None,
    trans_cleared: false,
  }
}

///|
fn ensure_filter(parts : AccumParts) -> FilterSpec {
  match parts.filter {
    Some(f) => f
    None => {
      let f = FilterSpec::default()
      parts.filter = Some(f)
      f
    }
  }
}

///|
fn ensure_backdrop_filter(parts : AccumParts) -> FilterSpec {
  match parts.backdrop_filter {
    Some(f) => f
    None => {
      let f = FilterSpec::default()
      parts.backdrop_filter = Some(f)
      f
    }
  }
}

///|
fn filter_op_same_kind(a : FilterOp, b : FilterOp) -> Bool {
  match (a, b) {
    (Blur(_), Blur(_))
    | (Brightness(_), Brightness(_))
    | (Contrast(_), Contrast(_))
    | (Grayscale(_), Grayscale(_))
    | (Saturate(_), Saturate(_))
    | (Sepia(_), Sepia(_))
    | (HueRotate(_), HueRotate(_))
    | (Invert(_), Invert(_))
    | (Opacity(_), Opacity(_))
    | (DropShadow(..), DropShadow(..)) => true
    _ => false
  }
}

///|
fn upsert_filter_op(f : FilterSpec, op : FilterOp) -> Unit {
  for i in 0..<f.ops.length() {
    if filter_op_same_kind(f.ops[i], op) {
      f.ops[i] = op
      return
    }
  }
  f.ops.push(op)
}

///|
fn remove_filter_op(f : FilterSpec, sample : FilterOp) -> Unit {
  let mut i = 0
  while i < f.ops.length() {
    if filter_op_same_kind(f.ops[i], sample) {
      let _ = f.ops.remove(i)
    } else {
      i += 1
    }
  }
}

///|
fn transform_op_same_slot(a : TransformOp, b : TransformOp) -> Bool {
  match (a, b) {
    (TranslateX(_) | TranslateXPercent(_), TranslateX(_) | TranslateXPercent(_))
    | (
      TranslateY(_)
      | TranslateYPercent(_),
      TranslateY(_)
      | TranslateYPercent(_),
    )
    | (TranslateZ(_), TranslateZ(_))
    | (ScaleX(_), ScaleX(_))
    | (ScaleY(_), ScaleY(_))
    | (ScaleZ(_), ScaleZ(_))
    | (RotateDeg(_) | RotateZ(_), RotateDeg(_) | RotateZ(_))
    | (RotateX(_), RotateX(_))
    | (RotateY(_), RotateY(_))
    | (SkewX(_), SkewX(_))
    | (SkewY(_), SkewY(_))
    | (Perspective(_), Perspective(_)) => true
    _ => false
  }
}

///|
fn upsert_transform_op(parts : AccumParts, op : TransformOp) -> Unit {
  parts.transforms_cleared = false
  let mut replaced = false
  let mut i = 0
  while i < parts.transforms.length() {
    if transform_op_same_slot(parts.transforms[i], op) {
      if !replaced {
        parts.transforms[i] = op
        replaced = true
        i += 1
      } else {
        let _ = parts.transforms.remove(i)
      }
    } else {
      i += 1
    }
  }
  if !replaced {
    parts.transforms.push(op)
  }
}

///|
fn remove_transform_slot(parts : AccumParts, sample : TransformOp) -> Bool {
  let mut removed = false
  let mut i = 0
  while i < parts.transforms.length() {
    if transform_op_same_slot(parts.transforms[i], sample) {
      let _ = parts.transforms.remove(i)
      removed = true
    } else {
      i += 1
    }
  }
  removed
}

///|
fn apply_border_width_side(
  bs : BorderSides,
  side : BorderSideMask,
  w : Double,
  rtl : Bool,
) -> Unit {
  let val = w.max(0.0)
  match side {
    All => {
      bs.top_width = val
      bs.right_width = val
      bs.bottom_width = val
      bs.left_width = val
    }
    Horizontal => {
      bs.left_width = val
      bs.right_width = val
    }
    Vertical => {
      bs.top_width = val
      bs.bottom_width = val
    }
    Top => bs.top_width = val
    Right => bs.right_width = val
    Bottom => bs.bottom_width = val
    Left => bs.left_width = val
    Start => if rtl { bs.right_width = val } else { bs.left_width = val }
    End => if rtl { bs.left_width = val } else { bs.right_width = val }
  }
}

///|
fn apply_border_color_side(
  bs : BorderSides,
  side : BorderSideMask,
  col : UInt32,
  rtl : Bool,
) -> Unit {
  match side {
    All => {
      bs.top_color = col
      bs.right_color = col
      bs.bottom_color = col
      bs.left_color = col
    }
    Horizontal => {
      bs.left_color = col
      bs.right_color = col
    }
    Vertical => {
      bs.top_color = col
      bs.bottom_color = col
    }
    Top => bs.top_color = col
    Right => bs.right_color = col
    Bottom => bs.bottom_color = col
    Left => bs.left_color = col
    Start => if rtl { bs.right_color = col } else { bs.left_color = col }
    End => if rtl { bs.left_color = col } else { bs.right_color = col }
  }
}

///|
fn apply_corner_radius(
  cr : CornerRadiiSpec,
  mask : CornerMask,
  r : Double,
  rtl : Bool,
) -> Unit {
  let v = r.max(0.0)
  match mask {
    All => {
      cr.tl = v
      cr.tr = v
      cr.br = v
      cr.bl = v
    }
    Top => {
      cr.tl = v
      cr.tr = v
    }
    Right => {
      cr.tr = v
      cr.br = v
    }
    Bottom => {
      cr.br = v
      cr.bl = v
    }
    Left => {
      cr.tl = v
      cr.bl = v
    }
    TopLeft => cr.tl = v
    TopRight => cr.tr = v
    BottomRight => cr.br = v
    BottomLeft => cr.bl = v
    Start =>
      if rtl {
        cr.tr = v
        cr.br = v
      } else {
        cr.tl = v
        cr.bl = v
      }
    End =>
      if rtl {
        cr.tl = v
        cr.bl = v
      } else {
        cr.tr = v
        cr.br = v
      }
    StartStart => if rtl { cr.tr = v } else { cr.tl = v }
    StartEnd => if rtl { cr.tl = v } else { cr.tr = v }
    EndStart => if rtl { cr.br = v } else { cr.bl = v }
    EndEnd => if rtl { cr.bl = v } else { cr.br = v }
  }
}

///|
fn apply_parts_decl(
  decl : TwDecl,
  ctx : TwContext,
  design : DesignSystemSpec,
  style : ResolvedStyle,
  props_opt : ClassProps?,
  parts : AccumParts,
  current : UInt32,
) -> Unit {
  match decl {
    SetCornerRadius(mask, r) => {
      let cr = match parts.corners {
        Some(existing) => existing
        None => {
          let fresh = CornerRadiiSpec::zero(curve=design.tokens.corner_curve)
          parts.corners = Some(fresh)
          fresh
        }
      }
      apply_corner_radius(cr, mask, r, ctx.rtl)
    }
    SetCornerCurve(curve) => {
      let cr = match parts.corners {
        Some(existing) => existing
        None => {
          let fresh = CornerRadiiSpec::zero(curve~)
          parts.corners = Some(fresh)
          fresh
        }
      }
      cr.curve = curve
    }
    SetBorderWidth(side, w) => {
      let bs = match parts.borders {
        Some(existing) => existing
        None => {
          let fresh = {
            ..BorderSides::none(),
            top_color: current,
            right_color: current,
            bottom_color: current,
            left_color: current,
          }
          parts.borders = Some(fresh)
          fresh
        }
      }
      apply_border_width_side(bs, side, w, ctx.rtl)
    }
    SetBorderColor(side, c) => {
      let bs = match parts.borders {
        Some(existing) => existing
        None => {
          let fresh = BorderSides::none()
          parts.borders = Some(fresh)
          fresh
        }
      }
      apply_border_color_side(bs, side, c, ctx.rtl)
    }
    SetBorderCurrent(side, a) => {
      let bs = match parts.borders {
        Some(existing) => existing
        None => {
          let fresh = BorderSides::none()
          parts.borders = Some(fresh)
          fresh
        }
      }
      apply_border_color_side(
        bs,
        side,
        @tokens.rgba_u32_with_alpha(current, a),
        ctx.rtl,
      )
    }
    SetBorderTheme(side, name, a) => {
      let bs = match parts.borders {
        Some(existing) => existing
        None => {
          let fresh = BorderSides::none()
          parts.borders = Some(fresh)
          fresh
        }
      }
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
        a,
      )
      apply_border_color_side(bs, side, c, ctx.rtl)
    }
    SetBorderStyle(st) => {
      let bs = match parts.borders {
        Some(existing) => existing
        None => {
          let fresh = {
            ..BorderSides::none(),
            top_color: current,
            right_color: current,
            bottom_color: current,
            left_color: current,
          }
          parts.borders = Some(fresh)
          fresh
        }
      }
      bs.style = st
    }
    SetOutlineWidth(w) => {
      parts.outline_touched = true
      parts.outline_width = w
      if w <= 0.0 {
        parts.outline_style = Some(BorderLineStyle::None)
      } else if parts.outline_style == Some(BorderLineStyle::None) {
        parts.outline_style = Some(BorderLineStyle::Solid)
      }
    }
    SetOutlineOffset(o) => {
      parts.outline_touched = true
      parts.outline_offset = o
    }
    SetOutlineColor(c) => {
      parts.outline_touched = true
      parts.outline_color = Some(c)
    }
    SetOutlineCurrent(a) => {
      parts.outline_touched = true
      parts.outline_color = Some(@tokens.rgba_u32_with_alpha(current, a))
    }
    SetOutlineTheme(name, a) => {
      parts.outline_touched = true
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
        a,
      )
      parts.outline_color = Some(c)
    }
    SetOutlineStyle(st) => {
      parts.outline_touched = true
      parts.outline_style = Some(st)
      if st == BorderLineStyle::None {
        parts.outline_width = 0.0
      }
    }
    SetShadow(layers) => parts.shadows = Some(layers.copy())
    SetShadowColor(c) => parts.shadow_color = Some(c)
    SetShadowColorTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x00000040U),
        a,
      )
      parts.shadow_color = Some(c)
    }
    SetInsetShadow(layers) => parts.inset_shadows = Some(layers.copy())
    SetInsetShadowColor(c) => parts.inset_shadow_color = Some(c)
    SetInsetShadowColorTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x0000000DU),
        a,
      )
      parts.inset_shadow_color = Some(c)
    }
    SetRingWidth(w) => parts.ring_width = w
    SetRingInset(b) => parts.ring_inset = b
    SetRingColor(c) => parts.ring_color = Some(c)
    SetRingCurrent(a) =>
      parts.ring_color = Some(@tokens.rgba_u32_with_alpha(current, a))
    SetRingTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x2563EBFFU),
        a,
      )
      parts.ring_color = Some(c)
    }
    SetRingOffset(w) => parts.ring_offset = w
    SetRingOffsetColor(c) => parts.ring_offset_color = Some(c)
    SetRingOffsetColorTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0xFFFFFFFFU),
        a,
      )
      parts.ring_offset_color = Some(c)
    }
    SetInsetRingWidth(w) => parts.inset_ring_width = w
    SetInsetRingColor(c) => parts.inset_ring_color = Some(c)
    SetInsetRingCurrent(a) =>
      parts.inset_ring_color = Some(@tokens.rgba_u32_with_alpha(current, a))
    SetInsetRingTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x2563EBFFU),
        a,
      )
      parts.inset_ring_color = Some(c)
    }
    SetGradientKind(opt) =>
      match opt {
        Some(k) => {
          parts.gradient_kind = Some(k)
          parts.gradient_override = None
          parts.gradient_cleared = false
        }
        None => {
          parts.gradient_kind = None
          parts.gradient_override = None
          parts.gradient_cleared = true
        }
      }
    SetGradientSpec(g) => {
      parts.gradient_override = Some(g)
      parts.gradient_cleared = false
    }
    SetGradientCss(raw, _) =>
      match
        @tokens.parse_css_gradient_spec(
          raw,
          design~,
          dark=ctx.dark,
          current_color=current,
        ) {
        Some(g) => {
          parts.gradient_override = Some(g)
          parts.gradient_cleared = false
        }
        None => ()
      }
    SetGradientFrom(c, pos) => {
      parts.from_color = Some(c)
      match pos {
        Some(p) => parts.from_pos = p
        None => ()
      }
    }
    SetGradientFromTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
        a,
      )
      parts.from_color = Some(c)
    }
    SetGradientFromCurrent(a) =>
      parts.from_color = Some(@tokens.rgba_u32_with_alpha(current, a))
    SetGradientVia(c, pos) => {
      parts.via_color = Some(c)
      match pos {
        Some(p) => parts.via_pos = p
        None => ()
      }
    }
    SetGradientViaTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
        a,
      )
      parts.via_color = Some(c)
    }
    SetGradientViaCurrent(a) =>
      parts.via_color = Some(@tokens.rgba_u32_with_alpha(current, a))
    SetGradientTo(c, pos) => {
      parts.to_color = Some(c)
      match pos {
        Some(p) => parts.to_pos = p
        None => ()
      }
    }
    SetGradientToTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
        a,
      )
      parts.to_color = Some(c)
    }
    SetGradientToCurrent(a) =>
      parts.to_color = Some(@tokens.rgba_u32_with_alpha(current, a))
    SetGradientFromPos(p) => parts.from_pos = p
    SetGradientViaPos(p) => parts.via_pos = p
    SetGradientToPos(p) => parts.to_pos = p
    SetDropShadow(ds) => {
      let f = ensure_filter(parts)
      if ds == "none" {
        f.drop_shadow = None
        remove_filter_op(f, DropShadow(dx=0.0, dy=0.0, blur=0.0, color=0U))
      } else {
        f.drop_shadow = Some(ds)
        match @tokens.parse_drop_shadow(ds) {
          Some(op) => upsert_filter_op(f, op)
          None =>
            remove_filter_op(f, DropShadow(dx=0.0, dy=0.0, blur=0.0, color=0U))
        }
      }
    }
    SetBackdropBlur(r) => {
      style.backdrop_blur = Some(r)
      let bf = ensure_backdrop_filter(parts)
      if r > 0.0 {
        bf.blur_px = Some(r)
        upsert_filter_op(bf, Blur(r))
      } else {
        bf.blur_px = None
        remove_filter_op(bf, Blur(0.0))
      }
    }
    SetBackdropBrightness(v) => {
      let bf = ensure_backdrop_filter(parts)
      bf.brightness = Some(v)
      upsert_filter_op(bf, Brightness(v))
    }
    SetBackdropContrast(v) => {
      let bf = ensure_backdrop_filter(parts)
      bf.contrast = Some(v)
      upsert_filter_op(bf, Contrast(v))
    }
    SetBackdropGrayscale(v) => {
      let bf = ensure_backdrop_filter(parts)
      bf.grayscale = Some(v)
      upsert_filter_op(bf, Grayscale(v))
    }
    SetBackdropHueRotate(v) => {
      let bf = ensure_backdrop_filter(parts)
      bf.hue_rotate_deg = Some(v)
      upsert_filter_op(bf, HueRotate(v))
    }
    SetBackdropInvert(v) => {
      let bf = ensure_backdrop_filter(parts)
      bf.invert = Some(v)
      upsert_filter_op(bf, Invert(v))
    }
    SetBackdropOpacity(v) => {
      let bf = ensure_backdrop_filter(parts)
      bf.opacity = Some(v)
      upsert_filter_op(bf, Opacity(v))
    }
    SetBackdropSaturate(v) => {
      let bf = ensure_backdrop_filter(parts)
      bf.saturate = Some(v)
      upsert_filter_op(bf, Saturate(v))
    }
    SetBackdropSepia(v) => {
      let bf = ensure_backdrop_filter(parts)
      bf.sepia = Some(v)
      upsert_filter_op(bf, Sepia(v))
    }
    SetBlur(r) => {
      match props_opt {
        Some(props) => props.blur_radius = Some(r)
        None => ()
      }
      let f = ensure_filter(parts)
      if r > 0.0 {
        f.blur_px = Some(r)
        upsert_filter_op(f, Blur(r))
      } else {
        f.blur_px = None
        remove_filter_op(f, Blur(0.0))
      }
    }
    SetFilterBrightness(v) => {
      let f = ensure_filter(parts)
      f.brightness = Some(v)
      upsert_filter_op(f, Brightness(v))
    }
    SetFilterContrast(v) => {
      let f = ensure_filter(parts)
      f.contrast = Some(v)
      upsert_filter_op(f, Contrast(v))
    }
    SetFilterGrayscale(v) => {
      let f = ensure_filter(parts)
      f.grayscale = Some(v)
      upsert_filter_op(f, Grayscale(v))
    }
    SetFilterSaturate(v) => {
      let f = ensure_filter(parts)
      f.saturate = Some(v)
      upsert_filter_op(f, Saturate(v))
    }
    SetFilterSepia(v) => {
      let f = ensure_filter(parts)
      f.sepia = Some(v)
      upsert_filter_op(f, Sepia(v))
    }
    SetFilterHueRotate(v) => {
      let f = ensure_filter(parts)
      f.hue_rotate_deg = Some(v)
      upsert_filter_op(f, HueRotate(v))
    }
    SetFilterInvert(v) => {
      let f = ensure_filter(parts)
      f.invert = Some(v)
      upsert_filter_op(f, Invert(v))
    }
    SetTransformOp(op) => upsert_transform_op(parts, op)
    SetTransformNone => {
      parts.transforms.clear()
      parts.transforms_cleared = true
    }
    SetTransition(dur, del, spring) =>
      if dur == 0.0 && del == 0.0 && spring is None {
        parts.trans_cleared = true
        parts.trans_dur = f64_nan
        parts.trans_del = f64_nan
        parts.trans_spring = None
      } else {
        parts.trans_cleared = false
        parts.trans_dur = dur
        if del > 0.0 {
          parts.trans_del = del
        }
        if spring is Some(_) {
          parts.trans_spring = spring
        }
      }
    SetTransitionDuration(dur) => {
      parts.trans_cleared = false
      parts.trans_dur = dur
    }
    SetTransitionDelay(del) => {
      parts.trans_cleared = false
      parts.trans_del = del
    }
    _ => ()
  }
}
