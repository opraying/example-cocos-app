///|
fn AndroidSurface::apply_background(
  self : AndroidSurface,
  node : AndroidNode,
) -> Unit {
  let effective_surface = if node.pressed {
    match node.pressed_surface {
      Some(ps) => ps
      None => node.surface
    }
  } else {
    node.surface
  }
  let bg_color = surface_argb(effective_surface, dark=self.dark_mode)
  let needs_drawable = effective_surface != None ||
    node.corner_radius > 0.0 ||
    node.has_border
  let outer = node.outer_view()
  if needs_drawable {
    let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
    gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
    gd.set_color(bg_color)
    if node.corner_radius > 0.0 {
      gd.set_corner_radius(
        Float::from_double(self.px(node.corner_radius).to_double()),
      )
    }
    if node.has_border {
      let stroke_px = self.px(1.0).max(1)
      gd.set_stroke(stroke_px, border_argb(dark=self.dark_mode))
    }
    outer.set_background(gd.as_drawable())
  } else {
    match node.widget {
      ADivider(v) => v.set_background_color(border_argb(dark=self.dark_mode))
      AFrame(_) | ARowButton(_) | AScroll(_, _, _, _, _) =>
        outer.set_background_color(0x00000000)
      _ => ()
    }
  }
}

///|
fn AndroidSurface::apply_opacity(node : AndroidNode) -> Unit {
  let eff = if node.pressed {
    match node.pressed_opacity {
      Some(po) => po
      None => node.opacity
    }
  } else {
    node.opacity
  }
  node.outer_view().set_alpha(Float::from_double(clamp_double(eff, 0.0, 1.0)))
}

///|
fn AndroidSurface::apply_text_style(
  self : AndroidSurface,
  tv : @AndroidWidget.TextView,
  node : AndroidNode,
) -> Unit {
  let size_sp = match node.font_size {
    Some(fs) if fs > 0.0 => fs
    _ => node.text_role.default_font_size()
  }
  tv.set_text_size_int_float(
    @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
    Float::from_double(size_sp),
  )
  let weight = match node.font_weight {
    Some(w) => w
    None => node.text_role.default_weight()
  }
  let style_bits = match weight {
    Bold | Semibold => @AndroidGraphics.Typeface_BOLD
    Regular | Medium => @AndroidGraphics.Typeface_NORMAL
  }
  let base_tf = match node.text_role {
    Mono => @AndroidGraphics.Typeface::get_monospace()
    _ => @AndroidGraphics.Typeface::get_sans_serif()
  }
  tv.set_typeface_int(base_tf, style_bits)
  tv.set_text_color(color_argb(node.color_token, dark=self.dark_mode))
}

///|
fn AndroidSurface::apply_button_label(node : AndroidNode) -> Unit {
  let text = if node.symbol.is_empty() {
    node.title
  } else {
    let glyph = sf_symbol_to_glyph(node.symbol)
    if node.title.is_empty() {
      glyph
    } else {
      glyph + " " + node.title
    }
  }
  match node.widget {
    AButton(btn) => btn.set_text(text)
    AMenuButton(btn, _) =>
      btn.set_text(if text.is_empty() { "▾" } else { text + " ▾" })
    APopover(btn, _, _, _) => {
      btn.set_text(text)
      btn.set_visibility(
        if text.is_empty() {
          @AndroidView.View_GONE
        } else {
          @AndroidView.View_VISIBLE
        },
      )
    }
    _ => ()
  }
}

///|
fn android_rgba_to_argb(c : @TailwindTokens.RgbaColor) -> Int32 {
  (c.a() << 24) | (c.r() << 16) | (c.g() << 8) | c.b()
}

///|
fn android_border_from_visuals(
  border_sides : @TailwindTokens.BorderSides?,
) -> (Double, @TailwindTokens.RgbaColor)? {
  match border_sides {
    Some(bs) => {
      let w = bs.top_width
        .max(bs.right_width)
        .max(bs.bottom_width)
        .max(bs.left_width)
      if w > 0.0 {
        let color_u32 = if bs.top_width > 0.0 {
          bs.top_color
        } else if bs.right_width > 0.0 {
          bs.right_color
        } else if bs.bottom_width > 0.0 {
          bs.bottom_color
        } else {
          bs.left_color
        }
        Some((w, @TailwindTokens.RgbaColor::from_u32(color_u32)))
      } else {
        None
      }
    }
    None => None
  }
}

///|
fn android_typeface_style(weight : Int32, italic : Bool) -> Int32 {
  let bold = weight >= 600
  if bold && italic {
    @AndroidGraphics.Typeface_BOLD_ITALIC
  } else if bold {
    @AndroidGraphics.Typeface_BOLD
  } else if italic {
    @AndroidGraphics.Typeface_ITALIC
  } else {
    @AndroidGraphics.Typeface_NORMAL
  }
}

///|
fn android_apply_text_visuals(
  node : AndroidNode,
  font_size : Double,
  font_weight : Int32,
  italic : Bool,
  text_color : @TailwindTokens.RgbaColor?,
  dark : Bool,
) -> Unit {
  let base_tf = match node.text_role {
    Mono => @AndroidGraphics.Typeface::get_monospace()
    _ => @AndroidGraphics.Typeface::get_sans_serif()
  }
  let eff_size = if font_size > 0.0 {
    font_size
  } else {
    match node.font_size {
      Some(fs) if fs > 0.0 => fs
      _ => node.text_role.default_font_size()
    }
  }
  let style_bits = android_typeface_style(font_weight, italic)
  let eff_argb = match text_color {
    Some(tc) => android_rgba_to_argb(tc)
    None => color_argb(node.color_token, dark~)
  }
  let text_view_opt : @AndroidWidget.TextView? = match node.widget {
    AText(tv, _) => Some(tv)
    AButton(btn) | AMenuButton(btn, _) | APopover(btn, _, _, _) =>
      Some(btn.as_text_view())
    ACheckbox(cb) => Some(cb.as_text_view())
    ASwitch(sw) => Some(sw.as_text_view())
    AEditText(et, _) => Some(et.as_text_view())
    _ => None
  }
  match text_view_opt {
    Some(tv) => {
      tv.set_text_size_int_float(
        @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
        Float::from_double(eff_size),
      )
      tv.set_typeface_int(base_tf, style_bits)
      tv.set_text_color(eff_argb)
    }
    None =>
      match node.widget {
        AImage(_, iv, tv) => {
          tv.set_text_size_int_float(
            @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
            Float::from_double(eff_size),
          )
          tv.set_text_color(eff_argb)
          match text_color {
            Some(_) => iv.set_color_filter_int(eff_argb)
            None => iv.clear_color_filter()
          }
        }
        _ => ()
      }
  }
}

///|
fn AndroidSurface::apply_visuals(
  self : AndroidSurface,
  id : Int32,
  visuals : @FabricStyle.NodeVisuals,
  _patch : @FabricStyle.VisualPatch,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  with_jni_frame(fn() { self.apply_visuals_to_node(node, visuals) })
}

///|
fn AndroidSurface::apply_node_transform(
  self : AndroidSurface,
  node : AndroidNode,
  ox~ : Double = 0.0,
  oy~ : Double = 0.0,
) -> Unit {
  let v = node.outer_view()
  let vis : @FabricStyle.ViewVisuals = {
    ..@FabricStyle.ViewVisuals::default(),
    transform: node.transform_base,
    transform_ops: node.transform_ops,
  }
  let tr = vis.resolve_transform_2d(node.frame_w, node.frame_h)
  v.set_translation_x(Float::from_double((tr.tx + ox) * self.density))
  v.set_translation_y(Float::from_double((tr.ty + oy) * self.density))
  v.set_scale_x(Float::from_double(tr.sx))
  v.set_scale_y(Float::from_double(tr.sy))
  v.set_rotation(Float::from_double(tr.rotate_deg))
}

///|
#inline(never)
fn AndroidSurface::apply_visuals_to_node(
  self : AndroidSurface,
  node : AndroidNode,
  visuals : @FabricStyle.NodeVisuals,
) -> Unit {
  node.visuals = Some(visuals)
  let v = node.outer_view()
  v.set_visibility(
    if visuals.view.hidden {
      @AndroidView.View_GONE
    } else {
      @AndroidView.View_VISIBLE
    },
  )
  let op = clamp_double(visuals.view.opacity, 0.0, 1.0)
  node.opacity = op
  v.set_alpha(Float::from_double(op))
  node.transform_base = visuals.view.transform
  node.transform_ops = visuals.view.transform_ops.copy()
  self.apply_node_transform(node)
  match visuals.chrome_mode {
    Styled => {
      let rad = self.apply_styled_paint(node, visuals)
      let is_scroll = match node.widget {
        AScroll(_, _, _, _, _) => true
        _ => false
      }
      let clips = visuals.view.clips || is_scroll
      v.set_clip_to_outline(rad > 0.0 && clips)
      match node.widget {
        AScroll(outer, sv, hsv, _, _) => {
          outer.as_view_group().set_clip_children(true)
          sv.as_view_group().set_clip_children(true)
          hsv.as_view_group().set_clip_children(true)
        }
        AFrame(fl) | ARowButton(fl) =>
          fl.as_view_group().set_clip_children(clips)
        _ => ()
      }
      let text_col : @TailwindTokens.RgbaColor? = if visuals.text.color_explicit {
        Some(visuals.text.color)
      } else {
        None
      }
      android_apply_text_visuals(
        node,
        visuals.text.font_size,
        visuals.text.font_weight,
        visuals.text.italic,
        text_col,
        self.dark_mode,
      )
    }
    System(_) => {
      // Suppress conflicting styled container box fills/borders so native Material controls retain OS chrome.
      node.corner_radius = 0.0
      node.has_border = false
      v.set_clip_to_outline(false)
      match node.widget {
        AFrame(fl) | ARowButton(fl) => {
          v.set_background_color(0x00000000)
          fl.as_view_group().set_clip_children(false)
        }
        AScroll(outer, sv, hsv, _, _) => {
          v.set_background_color(0x00000000)
          outer.as_view_group().set_clip_children(true)
          sv.as_view_group().set_clip_children(true)
          hsv.as_view_group().set_clip_children(true)
        }
        _ => ()
      }
      match visuals.system {
        Some(sys) => {
          let eff_color = match sys.text_color {
            Some(tc) => Some(tc)
            None => sys.tint_color
          }
          android_apply_text_visuals(
            node,
            sys.font_size,
            sys.font_weight,
            false,
            eff_color,
            self.dark_mode,
          )
        }
        None => ()
      }
    }
  }
}

///|
/// Paint of a Fabric-styled node (`Styled` chrome): background drawable with
/// fill, corner radius and border. Returns the corner radius.
fn AndroidSurface::apply_styled_paint(
  self : AndroidSurface,
  node : AndroidNode,
  visuals : @FabricStyle.NodeVisuals,
) -> Double {
  let v = node.outer_view()
  let bg = visuals.view.background
  let argb = if bg.a() > 0 {
    android_rgba_to_argb(bg)
  } else {
    surface_argb(node.surface, dark=self.dark_mode)
  }
  let rad = match visuals.view.corner_radii {
    Some(cr) => cr.tl.max(0.0)
    None => node.corner_radius
  }
  node.corner_radius = rad
  let border_info = android_border_from_visuals(visuals.view.border_sides)
  node.has_border = border_info is Some(_)
  if bg.a() > 0 || node.surface != None || border_info is Some(_) || rad > 0.0 {
    let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
    gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
    gd.set_color(argb)
    if rad > 0.0 {
      gd.set_corner_radius(Float::from_double(rad * self.density))
    }
    match border_info {
      Some((bw, bc)) => {
        let stroke_px = self.px(bw).max(1)
        gd.set_stroke(stroke_px, android_rgba_to_argb(bc))
      }
      None => ()
    }
    v.set_background(gd.as_drawable())
  } else {
    match node.widget {
      ADivider(dv) => dv.set_background_color(border_argb(dark=self.dark_mode))
      AFrame(_)
      | ARowButton(_)
      | AScroll(_, _, _, _, _)
      | AText(_, _)
      | AImage(_, _, _)
      | ACustomView(_) => v.set_background_color(0x00000000)
      _ => ()
    }
  }
  rad
}

///|
/// Re-resolve every node's themed background and text colour after a
/// light / dark switch (`set_appearance`): Fabric-styled nodes re-apply
/// their last visuals (themed fallbacks re-resolve; the session sends any
/// visuals that change with the scheme), the rest their surface token.
/// Button variants keep the colours they were given.
fn AndroidSurface::restyle_all(self : AndroidSurface) -> Unit {
  self.nodes.each(fn(_, node) {
    if !node.disposed.val {
      if node.visuals is Some(vis) {
        self.apply_visuals_to_node(node, vis)
      } else {
        self.apply_background(node)
        let argb = color_argb(node.color_token, dark=self.dark_mode)
        match node.widget {
          AText(tv, _) | AImage(_, _, tv) => tv.set_text_color(argb)
          ACheckbox(cb) => cb.set_text_color(argb)
          ASwitch(sw) => sw.set_text_color(argb)
          _ => ()
        }
      }
    }
  })
}
