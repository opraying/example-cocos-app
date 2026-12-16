///|
fn UIKitSurface::surface_target_view(node : UIKitNode) -> @UIKit.UIView {
  if node.kind == Popover {
    node.content_view
  } else {
    node.view
  }
}

///|

///|
fn sync_uikit_shadows(node : UIKitNode) -> Unit {
  if node.kind == Spacer || node.kind == Popover {
    return
  }
  let target = UIKitSurface::surface_target_view(node)
  let layer = target.layer()
  if target.clips_to_bounds() || node.shadows_spec.is_empty() {
    layer.set_shadow_opacity(0.0)
    return
  }
  let mut first_outer : @TailwindTokens.BoxShadowSpec? = None
  for s in node.shadows_spec {
    if !s.inset {
      first_outer = Some(s)
      break
    }
  }
  match first_outer {
    Some(s) => {
      let c = @TailwindTokens.RgbaColor::from_u32(s.color)
      let alpha = c.a().to_double() / 255.0
      if alpha <= 0.0 {
        layer.set_shadow_opacity(0.0)
        return
      }
      @QuartzCore.CATransaction::without_actions(fn() {
        layer.set_shadow_opacity(alpha)
        layer.set_shadow_offset(@CoreFoundation.CGSize::new(s.dx, s.dy))
        layer.set_shadow_radius((s.blur * 0.5).max(0.0))
        if is_uikit_available() {
          let col_key = (c.r().reinterpret_as_uint() << 24) |
            (c.g().reinterpret_as_uint() << 16) |
            (c.b().reinterpret_as_uint() << 8) |
            0xFFU
          match
            uikit_cached_cgcolor(
              col_key,
              c.r().to_double() / 255.0,
              c.g().to_double() / 255.0,
              c.b().to_double() / 255.0,
              1.0,
            ) {
            Some(cg_col) =>
              cg_col.with_raw(fn(raw) { layer.set_shadow_color(Some(raw)) })
            None => ()
          }
          let (fw, fh) = uikit_node_layout_size(node)
          if fw > 0.0 && fh > 0.0 {
            let spread = s.spread
            let sx = -spread
            let sy = -spread
            let sw = (fw + spread * 2.0).max(0.0)
            let sh = (fh + spread * 2.0).max(0.0)
            let rad = clamp_uikit_corner_radius(
              (node.corner_radius + spread).max(0.0),
              sw,
              sh,
            )
            match
              @CoreGraphics.cg_path_with_rounded_rect(
                @CoreFoundation.CGRect::new(sx, sy, sw, sh),
                rad,
                rad,
              ) {
              Some(p) =>
                p.with_raw(fn(raw_p) { layer.set_shadow_path(Some(raw_p)) })
              None => layer.set_shadow_path(None)
            }
          }
        }
      })
    }
    None => layer.set_shadow_opacity(0.0)
  }
}

///|
fn clear_uikit_outline(node : UIKitNode) -> Unit {
  match node.outline_layer {
    Some(l) => {
      @QuartzCore.CATransaction::without_actions(fn() {
        l.as_calayer().remove_from_superlayer()
      })
      node.outline_layer = None
    }
    None => ()
  }
}

///|
fn sync_uikit_outline(node : UIKitNode, scale : Double) -> Unit {
  if !is_uikit_available() || node.kind == Spacer {
    clear_uikit_outline(node)
    return
  }
  guard node.outline_spec is Some(o) else {
    clear_uikit_outline(node)
    return
  }
  let target = UIKitSurface::surface_target_view(node)
  let (fw, fh) = uikit_node_layout_size(node)
  if !o.is_visible() || fw <= 0.0 || fh <= 0.0 {
    clear_uikit_outline(node)
    return
  }
  let parent_layer = target.layer()
  let eff_scale = scale.max(1.0)
  @QuartzCore.CATransaction::without_actions(fn() {
    let sl = match node.outline_layer {
      Some(existing) => {
        if existing.as_calayer().superlayer() != Some(parent_layer) {
          parent_layer.add_sublayer(existing.as_calayer())
        }
        existing.as_calayer().set_contents_scale(eff_scale)
        existing
      }
      None => {
        let l = @QuartzCore.CAShapeLayer::layer()
        let cal = l.as_calayer()
        cal.disable_implicit_actions()
        cal.set_contents_scale(eff_scale)
        cal.set_z_position(2.0)
        parent_layer.add_sublayer(cal)
        node.outline_layer = Some(l)
        l
      }
    }
    sl.as_calayer().set_frame_rect(0.0, 0.0, fw, fh)
    sl.set_fill_color(None)
    sl.set_line_width(o.width)
    let c = @TailwindTokens.RgbaColor::from_u32(o.color)
    match
      uikit_cached_cgcolor(
        o.color,
        c.r().to_double() / 255.0,
        c.g().to_double() / 255.0,
        c.b().to_double() / 255.0,
        c.a().to_double() / 255.0,
      ) {
      Some(cg_col) =>
        cg_col.with_raw(fn(raw) { sl.set_stroke_color(Some(raw)) })
      None => ()
    }
    let eff_rad = clamp_uikit_corner_radius(node.corner_radius, fw, fh)
    let outset = o.offset + o.width * 0.5
    let rw = (fw + outset * 2.0).max(0.0)
    let rh = (fh + outset * 2.0).max(0.0)
    let pr = if eff_rad > 0.0 {
      clamp_uikit_corner_radius((eff_rad + outset).max(0.0), rw, rh)
    } else {
      0.0
    }
    let rect = @CoreFoundation.CGRect::new(-outset, -outset, rw, rh)
    match @CoreGraphics.cg_path_with_rounded_rect(rect, pr, pr) {
      Some(p) => p.with_raw(fn(raw_p) { sl.set_path(Some(raw_p)) })
      None => sl.set_path(None)
    }
  })
}

///|
fn clear_uikit_gradient(node : UIKitNode) -> Unit {
  match node.gradient_layer {
    Some(l) => {
      @QuartzCore.CATransaction::without_actions(fn() {
        l.as_calayer().remove_from_superlayer()
      })
      node.gradient_layer = None
    }
    None => ()
  }
}

///|
fn sync_uikit_gradient(node : UIKitNode, scale : Double) -> Unit {
  if !is_uikit_available() || node.kind == Spacer {
    clear_uikit_gradient(node)
    return
  }
  guard node.gradient_spec is Some(g) else {
    clear_uikit_gradient(node)
    return
  }
  let target = UIKitSurface::surface_target_view(node)
  let (fw, fh) = uikit_node_layout_size(node)
  if fw <= 0.0 || fh <= 0.0 {
    clear_uikit_gradient(node)
    return
  }
  match g.to_linear() {
    Some(lin) if lin.stops.length() >= 2 => {
      let parent_layer = target.layer()
      let eff_rad = clamp_uikit_corner_radius(node.corner_radius, fw, fh)
      let eff_scale = scale.max(1.0)
      @QuartzCore.CATransaction::without_actions(fn() {
        let gl = match node.gradient_layer {
          Some(existing) => {
            if existing.as_calayer().superlayer() != Some(parent_layer) {
              parent_layer.add_sublayer(existing.as_calayer())
            }
            existing.as_calayer().set_contents_scale(eff_scale)
            existing
          }
          None => {
            let l = @QuartzCore.CAGradientLayer::layer()
            let cal = l.as_calayer()
            cal.disable_implicit_actions()
            cal.set_contents_scale(eff_scale)
            cal.set_z_position(-0.5)
            parent_layer.add_sublayer(cal)
            node.gradient_layer = Some(l)
            l
          }
        }
        let gl_layer = gl.as_calayer()
        gl_layer.set_frame_rect(0.0, 0.0, fw, fh)
        gl_layer.set_corner_radius(eff_rad)
        gl_layer.set_masked_corners(node.corner_mask)
        gl_layer.set_masks_to_bounds(eff_rad > 0.0)
        apply_uikit_corner_curve(gl_layer, node.corner_curve)
        let colors : Array[(Double, Double, Double, Double)] = []
        let locs : Array[Double] = []
        for st in lin.stops {
          let c = @TailwindTokens.RgbaColor::from_u32(st.color)
          colors.push(
            (
              c.r().to_double() / 255.0,
              c.g().to_double() / 255.0,
              c.b().to_double() / 255.0,
              c.a().to_double() / 255.0,
            ),
          )
          locs.push(st.position)
        }
        gl.set_colors_rgba(colors[:])
        gl.set_location_stops(locs[:])
        let angle_rad = lin.angle_deg * 3.141592653589793 / 180.0
        let dx = @math.sin(angle_rad)
        let dy = -@math.cos(angle_rad)
        gl.set_start_point(
          @CoreFoundation.CGPoint::new(0.5 - dx * 0.5, 0.5 - dy * 0.5),
        )
        gl.set_end_point(
          @CoreFoundation.CGPoint::new(0.5 + dx * 0.5, 0.5 + dy * 0.5),
        )
      })
    }
    _ => clear_uikit_gradient(node)
  }
}

///|
fn uikit_backdrop_blur_px(spec : @TailwindTokens.FilterSpec?) -> Double? {
  guard spec is Some(f) else { return None }
  match f.blur_px {
    Some(b) if b > 0.0 => Some(b)
    _ => None
  }
}

///|
fn clear_uikit_backdrop_blur(node : UIKitNode) -> Unit {
  match node.backdrop_view {
    Some(bv) => {
      bv.as_uiview().remove_from_superview()
      node.backdrop_view = None
    }
    None => ()
  }
  node.has_backdrop_blur = false
}

///|
fn sync_uikit_backdrop_blur(
  node : UIKitNode,
  spec : @TailwindTokens.FilterSpec?,
) -> Unit {
  guard is_uikit_available() && node.kind != Spacer && node.kind != Popover else {
    clear_uikit_backdrop_blur(node)
    return
  }
  guard uikit_backdrop_blur_px(spec) is Some(blur) else {
    clear_uikit_backdrop_blur(node)
    return
  }
  let target = UIKitSurface::surface_target_view(node)
  let (fw, fh) = uikit_node_layout_size(node)
  let style = if blur <= 10.0 {
    @UIKit.UIBlurEffectStyle::system_thin_material()
  } else {
    @UIKit.UIBlurEffectStyle::system_material()
  }
  let eff_rad = clamp_uikit_corner_radius(node.corner_radius, fw, fh)
  let bv = match node.backdrop_view {
    Some(existing) => {
      existing.set_effect(
        Some(@UIKit.UIBlurEffect::effect_with_style(style).as_uivisualeffect()),
      )
      existing
    }
    None => {
      let eff = @UIKit.UIBlurEffect::effect_with_style(style).as_uivisualeffect()
      let v = @UIKit.UIVisualEffectView::new_with_effect(Some(eff))
      let uiv = v.as_uiview()
      uiv.set_user_interaction_enabled(false)
      target.insert_subview_at_index(uiv, 0L)
      node.backdrop_view = Some(v)
      v
    }
  }
  let uiv = bv.as_uiview()
  uiv.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, fw, fh))
  uiv.set_clips_to_bounds(true)
  let bvl = uiv.layer()
  bvl.set_corner_radius(eff_rad)
  bvl.set_masked_corners(node.corner_mask)
  apply_uikit_corner_curve(bvl, node.corner_curve)
  node.has_backdrop_blur = true
}

///|
fn UIKitSurface::apply_node_chrome(
  self : UIKitSurface,
  node : UIKitNode,
) -> Unit {
  if node.kind == Spacer {
    return
  }
  let target = UIKitSurface::surface_target_view(node)
  let effective_surface = if node.is_pressed && node.pressed_surface != None {
    node.pressed_surface
  } else {
    node.surface_token
  }
  if node.kind == Button {
    if !is_filled_button_variant(node.button_variant) {
      match resolve_surface_uicolor(effective_surface) {
        Some(bg) => target.set_background_color(Some(bg))
        None =>
          if node.button_variant == "bezel" ||
            node.button_variant == "toolbar" ||
            node.button_variant == "capsule" ||
            node.button_variant == "pill" ||
            node.button_variant == "glass" ||
            node.button_variant.is_empty() {
            target.set_background_color(
              Some(@UIKit.UIColor::tertiary_system_fill_color()),
            )
          } else {
            target.set_background_color(Some(@UIKit.UIColor::clear_color()))
          }
      }
    }
  } else if node.kind == Divider {
    target.set_background_color(Some(@UIKit.UIColor::separator_color()))
  } else if node.kind == Popover {
    let bg = resolve_surface_uicolor(
      if effective_surface == None {
        Popover
      } else {
        effective_surface
      },
    )
    target.set_background_color(bg)
  } else if node.kind != TextField && node.kind != SearchField {
    match resolve_surface_uicolor(effective_surface) {
      Some(bg) => target.set_background_color(Some(bg))
      // Custom views (system views such as `text_area`, view plugins) own
      // their background; a trait change must not clear it.
      None =>
        if !(node.kind is Custom(_)) {
          target.set_background_color(Some(@UIKit.UIColor::clear_color()))
        }
    }
  }
  if node.kind is Custom(_) && node.corner_radius <= 0.0 && !node.has_border {
    return
  }

  let layer = target.layer()
  let raw_radius = if node.kind == Popover && node.corner_radius <= 0.0 {
    12.0
  } else if node.kind == Button &&
    node.corner_radius <= 0.0 &&
    node.button_variant != "plain" &&
    node.button_variant != "ghost" &&
    node.button_variant != "borderless" {
    7.0
  } else {
    node.corner_radius
  }
  let (fw, fh) = uikit_node_layout_size(node)
  let radius = clamp_uikit_corner_radius(raw_radius, fw, fh)
  node.last_applied_eff_radius = -1.0
  layer.set_corner_radius(radius)
  layer.set_masked_corners(all_ca_corners())
  apply_uikit_corner_curve(layer, node.corner_curve)
  target.set_clips_to_bounds(
    node.clips_to_bounds || node.kind == Image || node.kind == Scroll,
  )

  clear_uikit_border_layers(node)
  let want_border = node.has_border || node.kind == Popover
  if want_border {
    layer.set_border_width(1.0)
    if is_uikit_available() {
      let sep = @UIKit.UIColor::separator_color().resolved_color_with_trait_collection(
        self.root_view.as_uitraitenvironment().trait_collection(),
      )
      sep.with_cg_color(fn(cg) { layer.set_border_color(Some(cg)) })
    }
  } else {
    layer.set_border_width(0.0)
    layer.set_border_color(None)
  }
}

///|
fn UIKitSurface::refresh_all_chrome(self : UIKitSurface) -> Unit {
  self.nodes.each(fn(_, node) {
    if !node.visuals_active {
      self.apply_node_chrome(node)
    }
  })
  self.window.as_uiview().set_needs_display()
  self.root_view.set_needs_display()
}

///|
fn uikit_weight_from_css(weight : Int32) -> Double {
  if weight >= 700 {
    0.40
  } else if weight >= 600 {
    0.30
  } else if weight >= 500 {
    0.23
  } else if weight > 0 && weight <= 300 {
    -0.40
  } else {
    0.0
  }
}

///|
const UIKIT_COLOR_CACHE_HALF_CAP : Int32 = 256

///|
let uicolor_rgba_hot : Ref[Map[UInt32, @UIKit.UIColor]] = { val: Map([]), }

///|
let uicolor_rgba_warm : Ref[Map[UInt32, @UIKit.UIColor]] = { val: Map([]), }

///|
let cgcolor_rgba_hot : Ref[
  Map[UInt32, @Objc2Runtime.CFRetained[@CoreGraphics.CGColor]],
] = { val: Map([]), }

///|
let cgcolor_rgba_warm : Ref[
  Map[UInt32, @Objc2Runtime.CFRetained[@CoreGraphics.CGColor]],
] = { val: Map([]), }

///|
fn uikit_clear_color_caches() -> Unit {
  uicolor_rgba_hot.val.clear()
  uicolor_rgba_warm.val.clear()
  cgcolor_rgba_hot.val.clear()
  cgcolor_rgba_warm.val.clear()
}

///|
fn uikit_cached_cgcolor(
  u : UInt32,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> @Objc2Runtime.CFRetained[@CoreGraphics.CGColor]? {
  let hot = cgcolor_rgba_hot.val
  match hot.get(u) {
    Some(cached) => Some(cached)
    None => {
      let warm = cgcolor_rgba_warm.val
      match warm.get(u) {
        Some(cached) => {
          warm.remove(u)
          if hot.length() >= UIKIT_COLOR_CACHE_HALF_CAP {
            warm.clear()
            cgcolor_rgba_warm.val = hot
            cgcolor_rgba_hot.val = warm
          }
          cgcolor_rgba_hot.val[u] = cached
          Some(cached)
        }
        None => {
          if hot.length() >= UIKIT_COLOR_CACHE_HALF_CAP {
            warm.clear()
            cgcolor_rgba_warm.val = hot
            cgcolor_rgba_hot.val = warm
          }
          let built = @CoreGraphics.cg_color_srgb(r, g, b, a)
          match built {
            Some(cg) => cgcolor_rgba_hot.val[u] = cg
            None => ()
          }
          built
        }
      }
    }
  }
}

///|
fn rgba_to_uicolor(c : @TailwindTokens.RgbaColor) -> @UIKit.UIColor {
  let u = c.to_u32()
  let hot = uicolor_rgba_hot.val
  match hot.get(u) {
    Some(cached) => cached
    None => {
      let warm = uicolor_rgba_warm.val
      match warm.get(u) {
        Some(cached) => {
          warm.remove(u)
          if hot.length() >= UIKIT_COLOR_CACHE_HALF_CAP {
            warm.clear()
            uicolor_rgba_warm.val = hot
            uicolor_rgba_hot.val = warm
          }
          uicolor_rgba_hot.val[u] = cached
          cached
        }
        None => {
          if hot.length() >= UIKIT_COLOR_CACHE_HALF_CAP {
            warm.clear()
            uicolor_rgba_warm.val = hot
            uicolor_rgba_hot.val = warm
          }
          let built = @UIKit.UIColor::color_with_red(
            c.r().to_double() / 255.0,
            green=c.g().to_double() / 255.0,
            blue=c.b().to_double() / 255.0,
            alpha=c.a().to_double() / 255.0,
          )
          uicolor_rgba_hot.val[u] = built
          built
        }
      }
    }
  }
}

///|
fn all_ca_corners() -> @Objc2Runtime.Bitflags[@QuartzCore.CACornerMask] {
  @QuartzCore.CACornerMask::layer_min_x_min_y_corner() |
  @QuartzCore.CACornerMask::layer_max_x_min_y_corner() |
  @QuartzCore.CACornerMask::layer_min_x_max_y_corner() |
  @QuartzCore.CACornerMask::layer_max_x_max_y_corner()
}

///|
fn clamp_uikit_corner_radius(raw : Double, w : Double, h : Double) -> Double {
  let r = if raw > 0.0 { raw } else { 0.0 }
  if r <= 0.0 {
    return 0.0
  }
  if w > 0.0 && h > 0.0 {
    r.min(w * 0.5).min(h * 0.5)
  } else if r >= 999.0 {
    0.0
  } else {
    r
  }
}

///|
fn uikit_node_layout_size(node : UIKitNode) -> (Double, Double) {
  if node.kind == Popover {
    (node.popover_width, node.popover_height)
  } else {
    (node.last_w, node.last_h)
  }
}

///|
fn apply_uikit_corner_curve(
  layer : @QuartzCore.CALayer,
  curve : @TailwindTokens.CornerCurve,
) -> Unit {
  let b = layer.bounds()
  let short_side = b.size.width.min(b.size.height)
  let fits_continuous = short_side <= 0.0 ||
    layer.corner_radius() * 3.056 <= short_side
  let curve_name = match curve {
    Continuous if fits_continuous => @QuartzCore.k_ca_corner_curve_continuous()
    _ => @QuartzCore.k_ca_corner_curve_circular()
  }
  match curve_name {
    Some(name) => layer.set_corner_curve(name)
    None => ()
  }
}

///|
fn sync_uikit_corner_radius(node : UIKitNode, w : Double, h : Double) -> Unit {
  if node.kind == Spacer {
    return
  }
  let raw_radius = if node.kind == Popover && node.corner_radius <= 0.0 {
    12.0
  } else if !node.visuals_active &&
    node.kind == Button &&
    node.corner_radius <= 0.0 &&
    node.button_variant != "plain" &&
    node.button_variant != "ghost" &&
    node.button_variant != "borderless" {
    7.0
  } else {
    node.corner_radius
  }
  if raw_radius <= 0.0 {
    return
  }
  let eff = clamp_uikit_corner_radius(raw_radius, w, h)
  let short_side = w.min(h)
  let want_continuous = match node.corner_curve {
    Continuous => short_side <= 0.0 || eff * 3.056 <= short_side
    _ => false
  }
  if node.last_applied_eff_radius == eff &&
    node.last_applied_continuous == want_continuous {
    return
  }
  node.last_applied_eff_radius = eff
  node.last_applied_continuous = want_continuous
  let layer = UIKitSurface::surface_target_view(node).layer()
  layer.set_corner_radius(eff)
  apply_uikit_corner_curve(layer, node.corner_curve)
}

///|
fn resolve_uikit_corner_radii_and_mask(
  corner_radii : @TailwindTokens.CornerRadiiSpec?,
) -> (
  Double,
  @Objc2Runtime.Bitflags[@QuartzCore.CACornerMask],
  @TailwindTokens.CornerCurve,
) {
  let (tl, tr, br, bl, curve) = match corner_radii {
    Some(cr) if cr.curve != Square =>
      (cr.tl.max(0.0), cr.tr.max(0.0), cr.br.max(0.0), cr.bl.max(0.0), cr.curve)
    Some(cr) => (0.0, 0.0, 0.0, 0.0, cr.curve)
    _ => (0.0, 0.0, 0.0, 0.0, @TailwindTokens.CornerCurve::Circular)
  }
  let rad = tl.max(tr).max(br).max(bl)
  if rad <= 0.0 || (tl > 0.0 && tr > 0.0 && br > 0.0 && bl > 0.0) {
    return (rad, all_ca_corners(), curve)
  }
  let mut mask : @Objc2Runtime.Bitflags[@QuartzCore.CACornerMask] = @Objc2Runtime.Bitflags::empty()
  if tl > 0.0 {
    mask = mask | @QuartzCore.CACornerMask::layer_min_x_min_y_corner()
  }
  if tr > 0.0 {
    mask = mask | @QuartzCore.CACornerMask::layer_max_x_min_y_corner()
  }
  if br > 0.0 {
    mask = mask | @QuartzCore.CACornerMask::layer_max_x_max_y_corner()
  }
  if bl > 0.0 {
    mask = mask | @QuartzCore.CACornerMask::layer_min_x_max_y_corner()
  }
  (rad, mask, curve)
}

///|
fn clear_uikit_border_layers(node : UIKitNode) -> Unit {
  match node.border_layers {
    Some(arr) => {
      @QuartzCore.CATransaction::without_actions(fn() {
        for i in 0..<4 {
          match arr[i] {
            Some(l) => {
              l.remove_from_superlayer()
              arr[i] = None
            }
            None => ()
          }
        }
      })
      node.border_layers = None
    }
    None => ()
  }
  node.border_sides_spec = None
}

///|
fn sync_uikit_border_edge(
  parent_layer : @QuartzCore.CALayer,
  slots : FixedArray[@QuartzCore.CALayer?],
  idx : Int32,
  width : Double,
  color_u32 : UInt32,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  let visible = width > 0.0 && (color_u32 & 0xFFU) > 0U
  if !visible {
    match slots[idx] {
      Some(old) => {
        old.remove_from_superlayer()
        slots[idx] = None
      }
      None => ()
    }
    return
  }
  let edge = match slots[idx] {
    Some(existing) => {
      if existing.superlayer() != Some(parent_layer) {
        parent_layer.add_sublayer(existing)
      }
      existing
    }
    None => {
      let l = @QuartzCore.CALayer::layer()
      l.disable_implicit_actions()
      l.set_z_position(1.0)
      parent_layer.add_sublayer(l)
      slots[idx] = Some(l)
      l
    }
  }
  let c = @TailwindTokens.RgbaColor::from_u32(color_u32)
  edge.set_frame_rect(x, y, w.max(0.0), h.max(0.0))
  edge.set_background_rgba(
    c.r().to_double() / 255.0,
    c.g().to_double() / 255.0,
    c.b().to_double() / 255.0,
    c.a().to_double() / 255.0,
  )
}

///|
fn sync_uikit_border_layers(node : UIKitNode) -> Unit {
  guard node.border_sides_spec is Some(bs) else { return }
  let target = UIKitSurface::surface_target_view(node)
  let parent_layer = target.layer()
  let slots = match node.border_layers {
    Some(arr) => arr
    None => {
      let arr : FixedArray[@QuartzCore.CALayer?] = FixedArray::make(4, None)
      node.border_layers = Some(arr)
      arr
    }
  }
  let (w, h) = if node.kind == Popover {
    (node.popover_width.max(0.0), node.popover_height.max(0.0))
  } else {
    (node.last_w.max(0.0), node.last_h.max(0.0))
  }
  @QuartzCore.CATransaction::without_actions(fn() {
    sync_uikit_border_edge(
      parent_layer,
      slots,
      0,
      bs.top_width,
      bs.top_color,
      0.0,
      0.0,
      w,
      bs.top_width,
    )
    sync_uikit_border_edge(
      parent_layer,
      slots,
      1,
      bs.right_width,
      bs.right_color,
      (w - bs.right_width).max(0.0),
      0.0,
      bs.right_width,
      h,
    )
    sync_uikit_border_edge(
      parent_layer,
      slots,
      2,
      bs.bottom_width,
      bs.bottom_color,
      0.0,
      (h - bs.bottom_width).max(0.0),
      w,
      bs.bottom_width,
    )
    sync_uikit_border_edge(
      parent_layer,
      slots,
      3,
      bs.left_width,
      bs.left_color,
      0.0,
      0.0,
      bs.left_width,
      h,
    )
  })
}

///|
fn apply_uikit_border_sides(
  node : UIKitNode,
  border_sides : @TailwindTokens.BorderSides?,
) -> Unit {
  let target = UIKitSurface::surface_target_view(node)
  match border_sides {
    Some(bs) if bs.is_visible() => {
      let layer = target.layer()
      let uniform = bs.top_width > 0.0 &&
        (bs.top_color & 0xFFU) > 0U &&
        bs.top_width == bs.right_width &&
        bs.top_width == bs.bottom_width &&
        bs.top_width == bs.left_width &&
        bs.top_color == bs.right_color &&
        bs.top_color == bs.bottom_color &&
        bs.top_color == bs.left_color
      if uniform {
        clear_uikit_border_layers(node)
        node.has_border = true
        let bc = @TailwindTokens.RgbaColor::from_u32(bs.top_color)
        target.set_border_rgba(
          bc.r().to_double() / 255.0,
          bc.g().to_double() / 255.0,
          bc.b().to_double() / 255.0,
          bc.a().to_double() / 255.0,
          width=bs.top_width,
        )
      } else {
        layer.set_border_width(0.0)
        layer.set_border_color(None)
        node.has_border = true
        node.border_sides_spec = Some(bs.copy())
        sync_uikit_border_layers(node)
      }
    }
    _ =>
      if node.has_border ||
        node.border_layers is Some(_) ||
        node.border_sides_spec is Some(_) {
        clear_uikit_border_layers(node)
        node.has_border = false
        let layer = target.layer()
        layer.set_border_width(0.0)
        layer.set_border_color(None)
      }
  }
}

///|
fn sync_node_alpha(node : UIKitNode) -> Unit {
  let is_dimmed_disabled = node.disabled &&
    (node.kind == RowButton || node.kind == Button)
  let base = node.opacity * (if is_dimmed_disabled { 0.45 } else { 1.0 })
  let eff = if node.is_pressed && !node.disabled && node.pressed_opacity < 1.0 {
    base * node.pressed_opacity
  } else {
    base
  }
  if node.applied_alpha != eff {
    node.applied_alpha = eff
    node.view.set_alpha(eff)
  }
}

///|
fn UIKitSurface::resolve_cached_font(
  self : UIKitSurface,
  size : Double,
  weight : Int32,
  family : String?,
  italic : Bool,
) -> @UIKit.UIFont? {
  let font_sz = if size > 0.0 { size } else { 14.0 }
  let key : UIKitFontKey = {
    size_bits: font_sz.reinterpret_as_int64(),
    weight,
    family: family.unwrap_or(""),
    italic,
  }
  match self.font_cache.get(key) {
    Some(cached) => Some(cached)
    None => {
      if self.font_cache.length() >= 256 {
        self.font_cache.clear()
      }
      // A normalized stack ("Noto Sans, Roboto, sans") ends in the generic token;
      // UIKit resolves that token until per-family stack walking lands here.
      let family : String? = match family {
        Some(stack) if stack.contains(",") => {
          let mut last = ""
          for part in stack.split(",") {
            let name = part.trim().to_owned()
            if name != "" {
              last = name
            }
          }
          Some(last)
        }
        other => other
      }
      match
        @UIKit.UIFont::resolve_styled(
          size=font_sz,
          weight=uikit_weight_from_css(weight),
          family?,
          italic~,
        ) {
        Some(resolved) => {
          self.font_cache[key] = resolved
          Some(resolved)
        }
        None => None
      }
    }
  }
}

///|
fn uikit_node_has_text_control(node : UIKitNode) -> Bool {
  node.label is Some(_) ||
  node.field is Some(_) ||
  (node.button is Some(_) && node.kind != RowButton)
}

///|
fn UIKitSurface::apply_visuals(
  self : UIKitSurface,
  node_id : Int32,
  visuals : @FabricStyle.NodeVisuals,
  patch : @FabricStyle.VisualPatch,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  let was_applied = node.visuals_applied
  let full = !was_applied || !(patch.chrome_mode is Keep)
  node.visuals_applied = true
  node.visuals_active = true
  if full || !(patch.hidden is Keep) {
    if node.is_hidden != visuals.view.hidden {
      node.is_hidden = visuals.view.hidden
      node.view.set_hidden(visuals.view.hidden)
    }
  }
  if full || !(patch.opacity is Keep) {
    let op = if visuals.view.opacity < 0.0 {
      0.0
    } else if visuals.view.opacity > 1.0 {
      1.0
    } else {
      visuals.view.opacity
    }
    if node.opacity != op ||
      node.applied_alpha != op ||
      node.disabled ||
      node.is_pressed {
      node.opacity = op
      sync_node_alpha(node)
    }
  }
  if full || !(patch.shadows is Keep) {
    if node.shadows_spec != visuals.view.shadows {
      node.shadows_spec = visuals.view.shadows.copy()
    }
  }
  if full || !(patch.outline is Keep) {
    node.outline_spec = visuals.view.outline
  }
  if full || !(patch.gradient is Keep) {
    node.gradient_spec = visuals.view.gradient
  }
  if full || !(patch.pointer_events is Keep) {
    let pe_none = visuals.view.pointer_events ==
      Some(@FabricStyle.PointerEventsMode::None_)
    let passthrough_leaf = (
        node.kind == Label ||
        node.kind == Paragraph ||
        node.kind == Divider ||
        node.kind == Icon ||
        node.kind == Image
      ) &&
      !node.pan_enabled &&
      !node.hover_enabled &&
      visuals.view.pointer_events != Some(@FabricStyle.PointerEventsMode::Auto)
    if full || node.pointer_events_none != pe_none || passthrough_leaf {
      node.pointer_events_none = pe_none
      node.view.set_user_interaction_enabled(!pe_none && !passthrough_leaf)
    }
  }
  if full ||
    !(patch.transform is Keep) ||
    !(patch.transform_ops is Keep) ||
    !(patch.transform_origin is Keep) {
    let tr = visuals.view.transform
    if node.translate_x != tr.tx ||
      node.translate_y != tr.ty ||
      node.scale_x != tr.sx ||
      node.scale_y != tr.sy ||
      node.rotate_deg != tr.rotate_deg ||
      node.transform_ops != visuals.view.transform_ops ||
      node.transform_origin != visuals.view.transform_origin {
      node.translate_x = tr.tx
      node.translate_y = tr.ty
      node.scale_x = tr.sx
      node.scale_y = tr.sy
      node.rotate_deg = tr.rotate_deg
      node.transform_ops = visuals.view.transform_ops.copy()
      node.transform_origin = visuals.view.transform_origin
      apply_node_transform(node)
    }
  }
  let target = UIKitSurface::surface_target_view(node)
  match visuals.chrome_mode {
    Styled => {
      if full || !(patch.background is Keep) {
        let bg = visuals.view.background
        let bg_u32 = bg.to_u32()
        if !was_applied && bg.a() == 0 {
          ()
        } else if was_applied && bg_u32 == node.bg_rgba {
          ()
        } else {
          node.bg_rgba = bg_u32
          target.set_background_color(Some(rgba_to_uicolor(bg)))
        }
      }
      if full || !(patch.corner_radii is Keep) || !(patch.clips is Keep) {
        let fast_unclipped = node.kind != Image &&
          node.kind != Scroll &&
          visuals.view.corner_radii is None &&
          !visuals.view.clips &&
          node.corner_radius == 0.0 &&
          !node.clips_to_bounds &&
          !node.has_backdrop_blur
        if !fast_unclipped {
          let layer = target.layer()
          let (rad, mask, curve) = resolve_uikit_corner_radii_and_mask(
            visuals.view.corner_radii,
          )
          node.corner_radius = rad
          node.corner_mask = mask
          node.corner_curve = curve
          node.clips_to_bounds = visuals.view.clips
          let (fw, fh) = uikit_node_layout_size(node)
          let eff_rad = clamp_uikit_corner_radius(rad, fw, fh)
          node.last_applied_eff_radius = -1.0
          layer.set_corner_radius(eff_rad)
          layer.set_masked_corners(mask)
          apply_uikit_corner_curve(layer, curve)
          target.set_clips_to_bounds(
            visuals.view.clips || node.kind == Image || node.kind == Scroll,
          )
        }
      }
      if full ||
        !(patch.backdrop_filter is Keep) ||
        !(patch.corner_radii is Keep) {
        sync_uikit_backdrop_blur(node, visuals.view.backdrop_filter)
      }
      if full || !(patch.border_sides is Keep) {
        apply_uikit_border_sides(node, visuals.view.border_sides)
      }
      if full ||
        !(patch.shadows is Keep) ||
        !(patch.corner_radii is Keep) ||
        !(patch.clips is Keep) ||
        !(patch.background is Keep) {
        sync_uikit_shadows(node)
      }
      if full || !(patch.outline is Keep) || !(patch.corner_radii is Keep) {
        sync_uikit_outline(node, self.display_scale())
      }
      if full || !(patch.gradient is Keep) || !(patch.corner_radii is Keep) {
        sync_uikit_gradient(node, self.display_scale())
      }
      let has_text_ctl = uikit_node_has_text_control(node)
      let font_dirty = full ||
        !(patch.font_size is Keep) ||
        !(patch.font_weight is Keep) ||
        !(patch.font_family is Keep) ||
        !(patch.italic is Keep)
      if font_dirty && has_text_ctl {
        uikit_clear_label_measures(node)
        node.has_visual_font = true
        node.visual_font_size = visuals.text.font_size
        node.visual_font_weight = visuals.text.font_weight
        node.visual_font_family = visuals.text.font_family
        node.visual_italic = visuals.text.italic
        match
          self.resolve_cached_font(
            visuals.text.font_size,
            visuals.text.font_weight,
            visuals.text.font_family,
            visuals.text.italic,
          ) {
          Some(ui_font) => {
            match node.label {
              Some(lbl) => lbl.set_font(ui_font)
              None => ()
            }
            match node.field {
              Some(tf) => tf.set_font(Some(ui_font))
              None => ()
            }
            match node.button {
              Some(btn) if node.kind != RowButton =>
                match btn.title_label() {
                  Some(lbl) => lbl.set_font(ui_font)
                  None => ()
                }
              _ => ()
            }
          }
          None => ()
        }
      }
      if (full || !(patch.text_color is Keep)) && has_text_ctl {
        let has_text_col = visuals.text.color_explicit ||
          visuals.text.color.a() > 0
        let text_col = rgba_to_uicolor(visuals.text.color)
        match node.label {
          Some(lbl) =>
            if has_text_col {
              lbl.set_text_color(text_col)
            } else {
              lbl.set_text_color(resolve_uicolor(node.color))
            }
          None => ()
        }
        match node.field {
          Some(tf) =>
            if has_text_col {
              tf.set_text_color(Some(text_col))
            } else {
              tf.set_text_color(Some(@UIKit.UIColor::label_color()))
            }
          None => ()
        }
        match node.button {
          Some(btn) if node.kind != RowButton =>
            if has_text_col {
              btn.set_title_color(
                color=text_col,
                for_state=@UIKit.UIControlState::normal(),
              )
              btn.set_tint_color(text_col)
            } else {
              let fg = if node.button_variant == "accent" ||
                node.button_variant == "primary" ||
                node.button_variant == "danger" ||
                node.button_variant == "destructive" {
                @UIKit.UIColor::white_color()
              } else {
                @UIKit.UIColor::system_blue_color()
              }
              btn.set_title_color(
                color=fg,
                for_state=@UIKit.UIControlState::normal(),
              )
              btn.set_tint_color(fg)
            }
          _ => ()
        }
      }
      if (full || !(patch.text_align is Keep)) && has_text_ctl {
        if !was_applied &&
          visuals.text.text_align == 0 &&
          node.field is None &&
          node.label is Some(_) {
          ()
        } else {
          let align = match visuals.text.text_align {
            1 => @UIKit.NSTextAlignment(@UIKit.NS_TEXT_ALIGNMENT_CENTER)
            2 => @UIKit.NSTextAlignment(@UIKit.NS_TEXT_ALIGNMENT_RIGHT)
            3 => @UIKit.NSTextAlignment(@UIKit.NS_TEXT_ALIGNMENT_JUSTIFIED)
            _ => @UIKit.NSTextAlignment(@UIKit.NS_TEXT_ALIGNMENT_LEFT)
          }
          match node.label {
            Some(lbl) => lbl.set_text_alignment(align)
            None => ()
          }
          match node.field {
            Some(tf) => tf.set_text_alignment(align)
            None => ()
          }
        }
      }
      if (full || !(patch.max_lines is Keep)) &&
        (node.kind == Label || node.kind == Paragraph) {
        let ml = visuals.text.max_lines
        let lines_i32 = if ml > 0 {
          ml
        } else if node.kind == Paragraph {
          0
        } else {
          1
        }
        if full || node.text_max_lines != ml || node.label_lines != lines_i32 {
          node.text_max_lines = ml
          node.label_lines = lines_i32
          uikit_clear_label_measures(node)
          match node.label {
            Some(lbl) => {
              lbl.set_number_of_lines(lines_i32.to_int64())
              if ml == 1 || (ml <= 0 && node.kind == Label) {
                lbl.set_line_break_mode(
                  @UIKit.NSLineBreakMode::by_truncating_tail(),
                )
              } else {
                lbl.set_line_break_mode(
                  @UIKit.NSLineBreakMode::by_word_wrapping(),
                )
              }
            }
            None => ()
          }
        }
      }
    }
    System(_) => {
      if full {
        // Suppress conflicting outer box fills & borders so OS controls never get double chrome.
        let layer = target.layer()
        target.set_background_color(Some(@UIKit.UIColor::clear_color()))
        node.bg_rgba = 0U
        node.corner_radius = 0.0
        node.last_applied_eff_radius = -1.0
        node.corner_mask = all_ca_corners()
        node.has_border = false
        node.shadows_spec = []
        node.outline_spec = None
        node.gradient_spec = None
        clear_uikit_border_layers(node)
        clear_uikit_outline(node)
        clear_uikit_gradient(node)
        clear_uikit_backdrop_blur(node)
        layer.set_shadow_opacity(0.0)
        layer.set_corner_radius(0.0)
        layer.set_masked_corners(all_ca_corners())
        target.set_clips_to_bounds(node.kind == Image || node.kind == Scroll)
        layer.set_border_width(0.0)
        layer.set_border_color(None)
      }
      if full || !(patch.system is Keep) {
        match visuals.system {
          Some(sys) => {
            match sys.tint_color {
              Some(tc) => node.view.set_tint_color(rgba_to_uicolor(tc))
              None => ()
            }
            if sys.font_size > 0.0 {
              match
                self.resolve_cached_font(
                  sys.font_size,
                  sys.font_weight,
                  sys.font_family,
                  false,
                ) {
                Some(sys_font) => {
                  match node.label {
                    Some(lbl) => {
                      uikit_clear_label_measures(node)
                      node.has_visual_font = true
                      node.visual_font_size = sys.font_size
                      node.visual_font_weight = sys.font_weight
                      node.visual_font_family = sys.font_family
                      node.visual_italic = false
                      lbl.set_font(sys_font)
                    }
                    None => ()
                  }
                  match node.field {
                    Some(tf) => tf.set_font(Some(sys_font))
                    None => ()
                  }
                  match node.button {
                    Some(btn) if node.kind != RowButton =>
                      match btn.title_label() {
                        Some(lbl) => lbl.set_font(sys_font)
                        None => ()
                      }
                    _ => ()
                  }
                }
                None => ()
              }
            }
            match sys.text_color {
              Some(tc) => {
                let col = rgba_to_uicolor(tc)
                match node.label {
                  Some(lbl) => lbl.set_text_color(col)
                  None => ()
                }
                match node.field {
                  Some(tf) => tf.set_text_color(Some(col))
                  None => ()
                }
                match node.button {
                  Some(btn) if node.kind != RowButton =>
                    btn.set_title_color(
                      color=col,
                      for_state=@UIKit.UIControlState::normal(),
                    )
                  _ => ()
                }
              }
              None => ()
            }
          }
          None => ()
        }
      }
    }
  }
}
