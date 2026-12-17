///|
fn surface_target_view(node : AppKitNode) -> @AppKit.NSView {
  if node.kind == Popover {
    node.content_view
  } else {
    node.view
  }
}

///|
fn node_ensure_layer(node : AppKitNode) -> @QuartzCore.CALayer? {
  match node.cached_layer {
    Some(l) => Some(l)
    None => {
      let l = surface_target_view(node).ensure_layer()
      if l is Some(_) {
        node.cached_layer = l
      }
      l
    }
  }
}

///|
fn node_cached_layer(node : AppKitNode) -> @QuartzCore.CALayer? {
  match node.cached_layer {
    Some(l) => Some(l)
    None => {
      let l = surface_target_view(node).layer()
      if l is Some(_) {
        node.cached_layer = l
      }
      l
    }
  }
}

///|
fn configure_decoration_layer(
  layer : @QuartzCore.CALayer,
  scale : Double,
) -> Unit {
  layer.disable_implicit_actions()
  layer.set_contents_scale(if scale > 0.0 { scale } else { 2.0 })
}

///|
fn node_effective_scale(node : AppKitNode, _target : @AppKit.NSView) -> Double {
  if node.backing_scale > 0.0 {
    node.backing_scale
  } else {
    2.0
  }
}

///|
fn sync_layer_tree_scale(layer : @QuartzCore.CALayer, scale : Double) -> Unit {
  layer.set_contents_scale(scale)
  match layer.mask() {
    Some(m) => m.set_contents_scale(scale)
    None => ()
  }
  match layer.sublayers() {
    Some(subs) =>
      for child in subs.to_array() {
        child.set_contents_scale(scale)
      }
    None => ()
  }
}

///|
fn sync_node_decoration_scales(
  node : AppKitNode,
  scale : Double,
  rebuild_tiles~ : Bool = false,
) -> Unit {
  let s = if scale > 0.0 { scale } else { 2.0 }
  match node.border_layers {
    Some(arr) =>
      for i in 0..<4 {
        match arr[i] {
          Some(l) => l.set_contents_scale(s)
          None => ()
        }
      }
    None => ()
  }
  match node.border_dash_layer {
    Some(l) => l.as_calayer().set_contents_scale(s)
    None => ()
  }
  match node.outer_shadow_layer {
    Some(l) => sync_layer_tree_scale(l, s)
    None => ()
  }
  match node.shadow_bg_cover_layer {
    Some(l) => l.set_contents_scale(s)
    None => ()
  }
  match node.inset_shadow_layer {
    Some(l) => sync_layer_tree_scale(l, s)
    None => ()
  }
  match node.outline_layer {
    Some(l) => l.as_calayer().set_contents_scale(s)
    None => ()
  }
  match node.gradient_layer {
    Some(l) => l.as_calayer().set_contents_scale(s)
    None => ()
  }
  match node.cover_layer {
    Some(l) => l.set_contents_scale(s)
    None => ()
  }
  if node.paint_tiled && rebuild_tiles {
    sync_appkit_paint(node, rebuild=true)
  } else {
    for l in node.paint_layers {
      l.set_contents_scale(s)
    }
  }
}

///|
fn can_use_clip_container(kind : @UiHostCore.NativeKind) -> Bool {
  match kind {
    Root | VStack | HStack | ZStack | Grid | RowButton | Popover | Custom(_) =>
      true
    _ => false
  }
}

///|
fn node_children_host(node : AppKitNode) -> @AppKit.NSView {
  match node.clip_container {
    Some(cc) => cc
    None => node.content_view
  }
}

///|
fn ensure_clip_container(node : AppKitNode) -> @AppKit.NSView {
  match node.clip_container {
    Some(cc) => cc
    None => {
      let cc = make_flipped_container_view()
      cc.set_wants_layer(true)
      cc.set_clips_to_bounds(true)
      ignore(cc.set_pointer_events(@AppKit.PointerEvents::BoxNone))
      ignore(
        cc.set_first_mouse_behavior(
          @AppKit.FirstMouseBehavior::PropagateToSuperview,
        ),
      )
      let (fw, fh) = node_layout_size(node)
      cc.set_frame(
        @CoreFoundation.CGRect::new(0.0, 0.0, fw.max(0.0), fh.max(0.0)),
      )
      let host = node.content_view
      let existing_subs = host.subviews()
      let to_move : Array[@AppKit.NSView] = []
      for i in 0..<existing_subs.len() {
        match existing_subs.get_as(i) {
          Some(v) => {
            let is_backdrop = match node.backdrop_view {
              Some(bv) => bv == v
              None => false
            }
            let is_border = match node.border_box {
              Some(bx) => bx.as_nsview() == v
              None => false
            }
            if !is_backdrop && !is_border {
              to_move.push(v)
            }
          }
          None => ()
        }
      }
      match node.border_box {
        Some(bx) =>
          host.add_subview_positioned(
            cc,
            @AppKit.NSWindowOrderingMode::below(),
            relative_to=bx.as_nsview(),
          )
        None => host.add_subview(cc)
      }
      for v in to_move {
        v.remove_from_superview()
        cc.add_subview(v)
      }
      node.clip_container = Some(cc)
      node.cached_layer = None
      node.last_applied_eff_radius = -1.0
      cc
    }
  }
}

///|
fn teardown_clip_container(node : AppKitNode) -> Unit {
  guard node.clip_container is Some(cc) else { return }
  node.clip_container = None
  node.cached_layer = None
  node.last_applied_eff_radius = -1.0
  let host = node.content_view
  let subs = cc.subviews()
  let to_move : Array[@AppKit.NSView] = []
  for i in 0..<subs.len() {
    match subs.get_as(i) {
      Some(v) => to_move.push(v)
      None => ()
    }
  }
  cc.remove_from_superview()
  for v in to_move {
    v.remove_from_superview()
    match node.border_box {
      Some(bx) =>
        host.add_subview_positioned(
          v,
          @AppKit.NSWindowOrderingMode::below(),
          relative_to=bx.as_nsview(),
        )
      None => host.add_subview(v)
    }
  }
}

///|
fn sync_appkit_focus_ring_radius(node : AppKitNode, eff_rad : Double) -> Unit {
  if eff_rad <= 0.0 && !node.focus_ring_rad_set {
    return
  }
  let ring_view_opt : @AppKit.NSView? = match node.field {
    Some(tf) if node.kind == TextField || node.kind == SearchField =>
      Some(tf.as_nsview())
    _ =>
      if node.kind == RowButton ||
        node.kind == Button ||
        node.kind == Checkbox ||
        node.kind == Switch ||
        node.kind == Segmented ||
        node.kind == Slider ||
        node.kind == MenuButton ||
        node.kind == Popover ||
        node.tab_index_focusable {
        Some(node.view)
      } else {
        None
      }
  }
  match ring_view_opt {
    Some(v) =>
      if v.focus_ring_type() != @AppKit.NSFocusRingType::none() {
        if eff_rad > 0.0 {
          if v.set_focus_ring_corner_radius(Some(eff_rad)) {
            node.focus_ring_rad_set = true
          }
        } else if node.focus_ring_rad_set {
          ignore(v.set_focus_ring_corner_radius(None))
          node.focus_ring_rad_set = false
        }
      } else if node.focus_ring_rad_set {
        ignore(v.set_focus_ring_corner_radius(None))
        node.focus_ring_rad_set = false
      }
    None =>
      if node.focus_ring_rad_set {
        ignore(node.view.set_focus_ring_corner_radius(None))
        node.focus_ring_rad_set = false
      }
  }
}

///|
fn clamp_appkit_corner_radius(raw : Double, w : Double, h : Double) -> Double {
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
fn node_layout_size(node : AppKitNode) -> (Double, Double) {
  if node.kind == Popover {
    (node.popover_width, node.popover_height)
  } else {
    (node.last_w, node.last_h)
  }
}

///|
fn node_initial_overlay_rect(
  node : AppKitNode,
  target : @AppKit.NSView,
) -> @CoreFoundation.CGRect {
  let (fw, fh) = node_layout_size(node)
  if fw > 0.0 || fh > 0.0 {
    @CoreFoundation.CGRect::new(0.0, 0.0, fw.max(0.0), fh.max(0.0))
  } else {
    target.bounds()
  }
}

///|
fn node_has_outer_decoration(node : AppKitNode) -> Bool {
  match node.outline_spec {
    Some(o) if o.is_visible() => return true
    _ => ()
  }
  for s in node.shadows_spec {
    if !s.inset && s.is_visible() {
      return true
    }
  }
  false
}

///|
fn node_should_clip_bounds(node : AppKitNode) -> Bool {
  let must_clip = node.clips_to_bounds ||
    node.kind == Image ||
    node.kind == Scroll ||
    node.image_fit == Cover
  if must_clip {
    true
  } else {
    // CSS: `border-radius` alone never clips descendants (an absolutely
    // positioned accent bar or badge may sit on or outside the rounded edge);
    // only `overflow-hidden` and replaced content do.
    false
  }
}

///|

///|
let cached_ca_corner_continuous : Ref[@Foundation.NSString?] = { val: None, }

///|
let cached_ca_corner_circular : Ref[@Foundation.NSString?] = { val: None, }

///|
let cached_ca_fill_rule_even_odd : Ref[@Foundation.NSString?] = { val: None, }

///|
fn get_ca_corner_curve_ns(continuous : Bool) -> @Foundation.NSString? {
  if continuous {
    match cached_ca_corner_continuous.val {
      Some(s) => Some(s)
      None =>
        match @QuartzCore.k_ca_corner_curve_continuous() {
          Some(raw) => {
            let ns = @Foundation.NSString::of(raw)
            cached_ca_corner_continuous.val = Some(ns)
            Some(ns)
          }
          None => None
        }
    }
  } else {
    match cached_ca_corner_circular.val {
      Some(s) => Some(s)
      None =>
        match @QuartzCore.k_ca_corner_curve_circular() {
          Some(raw) => {
            let ns = @Foundation.NSString::of(raw)
            cached_ca_corner_circular.val = Some(ns)
            Some(ns)
          }
          None => None
        }
    }
  }
}

///|
fn get_ca_fill_rule_even_odd_ns() -> @Foundation.NSString {
  match cached_ca_fill_rule_even_odd.val {
    Some(s) => s
    None => {
      let ns = @Foundation.NSString::of(
        @QuartzCore.k_ca_fill_rule_even_odd().unwrap_or("even-odd"),
      )
      cached_ca_fill_rule_even_odd.val = Some(ns)
      ns
    }
  }
}

///|
fn corner_curve_fits_continuous(
  curve : @TailwindTokens.CornerCurve,
  eff_rad : Double,
  fw : Double,
  fh : Double,
) -> Bool {
  match curve {
    Continuous => {
      let short_side = fw.min(fh)
      if short_side <= 0.0 {
        true
      } else {
        eff_rad * 3.056 <= short_side
      }
    }
    _ => false
  }
}

///|
fn apply_appkit_corner_curve(
  layer : @QuartzCore.CALayer,
  curve : @TailwindTokens.CornerCurve,
  fw? : Double,
  fh? : Double,
  eff_rad? : Double,
) -> Unit {
  // A continuous (squircle) corner needs ~1.528x its radius of straight edge on each
  // side. Pills and near-pills (`rounded-full`, large radii on short boxes) cannot
  // provide that and CoreAnimation flattens them into a lozenge, so they stay
  // circular — exactly the capsule CSS draws.
  let fits_continuous = match curve {
    Continuous => {
      let short_side = match (fw, fh) {
        (Some(w), Some(h)) => w.min(h)
        _ => {
          let b = layer.bounds()
          b.size.width.min(b.size.height)
        }
      }
      if short_side <= 0.0 {
        true
      } else {
        let r = match eff_rad {
          Some(er) => er
          None => layer.corner_radius()
        }
        r * 3.056 <= short_side
      }
    }
    _ => false
  }
  match get_ca_corner_curve_ns(fits_continuous) {
    Some(name) => layer.set_corner_curve(name)
    None => ()
  }
}

///|
fn sync_appkit_clipping_and_corners(node : AppKitNode) -> Unit {
  if node.kind == Spacer {
    return
  }
  let target = surface_target_view(node)
  let (fw, fh) = node_layout_size(node)
  let eff = clamp_appkit_corner_radius(node.corner_radius, fw, fh)
  let clips = node_should_clip_bounds(node)
  let has_outer_dec = node_has_outer_decoration(node)
  if clips && has_outer_dec {
    if can_use_clip_container(node.kind) {
      let cc = ensure_clip_container(node)
      cc.set_frame(
        @CoreFoundation.CGRect::new(0.0, 0.0, fw.max(0.0), fh.max(0.0)),
      )
      cc.set_clips_to_bounds(true)
      cc.set_corner_radius(eff, masks_to_bounds=true)
      match cc.layer() {
        Some(cc_layer) => {
          cc_layer.set_masked_corners(node.corner_mask)
          apply_appkit_corner_curve(
            cc_layer,
            node.corner_curve,
            fw=fw.max(0.0),
            fh=fh.max(0.0),
            eff_rad=eff,
          )
        }
        None => ()
      }
      target.set_corner_radius(eff, masks_to_bounds=false)
      target.set_clips_to_bounds(false)
    } else if node.kind == Scroll {
      match node.clip_view {
        Some(clip) => {
          let cv = clip.as_nsview()
          cv.set_clips_to_bounds(true)
          cv.set_corner_radius(eff, masks_to_bounds=true)
          match cv.layer() {
            Some(cl) => {
              cl.set_masked_corners(node.corner_mask)
              apply_appkit_corner_curve(
                cl,
                node.corner_curve,
                fw~,
                fh~,
                eff_rad=eff,
              )
            }
            None => ()
          }
        }
        None => ()
      }
      target.set_corner_radius(eff, masks_to_bounds=false)
      target.set_clips_to_bounds(false)
    } else if node.kind == Image {
      match node.image_view {
        Some(iv) => {
          let iv_v = iv.as_nsview()
          iv_v.set_clips_to_bounds(true)
          iv_v.set_corner_radius(eff, masks_to_bounds=true)
          match iv_v.layer() {
            Some(il) => {
              il.set_masked_corners(node.corner_mask)
              apply_appkit_corner_curve(
                il,
                node.corner_curve,
                fw~,
                fh~,
                eff_rad=eff,
              )
            }
            None => ()
          }
        }
        None => ()
      }
      target.set_corner_radius(eff, masks_to_bounds=false)
      target.set_clips_to_bounds(false)
    } else {
      match node.field {
        Some(tf) if node.kind == TextField =>
          tf.as_nsview().set_clips_to_bounds(true)
        _ => ()
      }
      target.set_corner_radius(eff, masks_to_bounds=false)
      target.set_clips_to_bounds(false)
    }
  } else {
    teardown_clip_container(node)
    if node.kind == Scroll {
      match node.clip_view {
        Some(clip) => {
          let cv = clip.as_nsview()
          cv.set_clips_to_bounds(true)
          cv.set_corner_radius(0.0, masks_to_bounds=true)
        }
        None => ()
      }
    } else if node.kind == Image {
      match node.image_view {
        Some(iv) => {
          let iv_v = iv.as_nsview()
          iv_v.set_clips_to_bounds(true)
          iv_v.set_corner_radius(eff, masks_to_bounds=true)
          match iv_v.layer() {
            Some(il) => {
              il.set_masked_corners(node.corner_mask)
              apply_appkit_corner_curve(
                il,
                node.corner_curve,
                fw~,
                fh~,
                eff_rad=eff,
              )
            }
            None => ()
          }
        }
        None => ()
      }
    }
    if eff > 0.0 || clips || node_cached_layer(node) is Some(_) {
      target.set_corner_radius(eff, masks_to_bounds=clips)
    }
    target.set_clips_to_bounds(clips)
  }
  match node_cached_layer(node) {
    Some(layer) => {
      layer.set_masked_corners(node.corner_mask)
      apply_appkit_corner_curve(layer, node.corner_curve, fw~, fh~, eff_rad=eff)
    }
    None => ()
  }
  match node.backdrop_view {
    Some(bv) => {
      bv.set_corner_radius(eff)
      match bv.layer() {
        Some(layer) => {
          layer.set_masked_corners(node.corner_mask)
          apply_appkit_corner_curve(
            layer,
            node.corner_curve,
            fw~,
            fh~,
            eff_rad=eff,
          )
        }
        None => ()
      }
    }
    None => ()
  }
  match node.border_box {
    Some(bx) => bx.set_corner_radius(eff)
    None => ()
  }
  sync_appkit_focus_ring_radius(node, eff)
  node.last_applied_eff_radius = eff
  node.last_applied_continuous = corner_curve_fits_continuous(
    node.corner_curve,
    eff,
    fw,
    fh,
  )
}

///|
fn sync_appkit_corner_radius(node : AppKitNode, w : Double, h : Double) -> Unit {
  if node.kind == Spacer {
    return
  }
  if node.corner_radius <= 0.0 &&
    !node_has_outer_decoration(node) &&
    node.clip_container is None &&
    !node.clips_to_bounds &&
    node.kind != Image {
    return
  }
  let eff = clamp_appkit_corner_radius(node.corner_radius, w, h)
  let fits_cont = corner_curve_fits_continuous(node.corner_curve, eff, w, h)
  if node.last_applied_eff_radius == eff &&
    node.last_applied_continuous == fits_cont {
    match node.clip_container {
      Some(cc) =>
        cc.set_frame(
          @CoreFoundation.CGRect::new(0.0, 0.0, w.max(0.0), h.max(0.0)),
        )
      None => ()
    }
    return
  }
  sync_appkit_clipping_and_corners(node)
}

///|
fn effective_surface_token(node : AppKitNode) -> @UiHostCore.SurfaceToken {
  if node.is_pressed && !node.disabled && node.pressed_surface != None {
    node.pressed_surface
  } else if node.is_hovered && !node.disabled && node.hover_surface != None {
    node.hover_surface
  } else {
    node.surface_token
  }
}

///|
fn apply_surface_and_chrome(node : AppKitNode) -> Unit {
  if node.kind == Spacer {
    return
  }
  let target = surface_target_view(node)
  let (fw, fh) = node_layout_size(node)
  let init_rect = node_initial_overlay_rect(node, target)
  let eff_rad = clamp_appkit_corner_radius(node.corner_radius, fw, fh)
  match node.backdrop_view {
    Some(old_bv) => {
      old_bv.remove_from_superview()
      node.backdrop_view = None
    }
    None => ()
  }
  match effective_surface_token(node) {
    None | Window => target.set_background_rgba(0.0, 0.0, 0.0, 0.0)
    Sidebar => target.set_background_rgba(0.50, 0.52, 0.56, 0.06)
    Toolbar => target.set_background_rgba(0.50, 0.52, 0.56, 0.08)
    Card => {
      target.set_background_rgba(0.0, 0.0, 0.0, 0.0)
      let vev = @AppKit.make_visual_effect_view(
        init_rect,
        material=@AppKit.NSVisualEffectMaterial::content_background(),
        blending_mode=@AppKit.NSVisualEffectBlendingMode::within_window(),
        passthrough_hit_test=true,
      )
      if eff_rad > 0.0 {
        vev.set_corner_radius(eff_rad)
      }
      insert_backdrop_behind(target, vev)
      node.backdrop_view = Some(vev)
    }
    SelectedRow => target.set_background_rgba(0.50, 0.54, 0.62, 0.16)
    SubtleCard => target.set_background_rgba(0.50, 0.54, 0.62, 0.10)
    Banner => target.set_background_rgba(0.05, 0.48, 1.0, 0.11)
    Popover =>
      if node.kind == Popover {
        // NSPopover provides its own native translucent material.
        target.set_background_rgba(0.0, 0.0, 0.0, 0.0)
      } else {
        target.set_background_rgba(0.0, 0.0, 0.0, 0.0)
        let vev = @AppKit.make_visual_effect_view(
          init_rect,
          material=@AppKit.NSVisualEffectMaterial::popover(),
          blending_mode=@AppKit.NSVisualEffectBlendingMode::within_window(),
          passthrough_hit_test=true,
        )
        if eff_rad > 0.0 {
          vev.set_corner_radius(eff_rad)
        }
        insert_backdrop_behind(target, vev)
        node.backdrop_view = Some(vev)
      }
  }
  node.corner_mask = all_ca_corners()
  sync_appkit_clipping_and_corners(node)
  clear_appkit_border_layers(node)
  if node.has_border {
    match node.border_box {
      Some(bx) => {
        bx.set_corner_radius(eff_rad)
        bx.as_nsview().set_frame(init_rect)
      }
      None => {
        let bx = make_passthrough_border_box(eff_rad)
        bx.as_nsview().set_frame(init_rect)
        target.add_subview(bx.as_nsview())
        node.border_box = Some(bx)
      }
    }
  } else {
    match node.border_box {
      Some(bx) => {
        bx.as_nsview().remove_from_superview()
        node.border_box = None
      }
      None => ()
    }
  }
}

///|

///|
let nscolor_rgba_hot : Ref[Map[UInt32, @AppKit.NSColor]] = { val: Map([]), }

///|
let nscolor_rgba_warm : Ref[Map[UInt32, @AppKit.NSColor]] = { val: Map([]), }

///|
let cgcolor_rgba_hot : Ref[
  Map[UInt32, @Objc2Runtime.CFRetained[@CoreGraphics.CGColor]],
] = { val: Map([]), }

///|
let cgcolor_rgba_warm : Ref[
  Map[UInt32, @Objc2Runtime.CFRetained[@CoreGraphics.CGColor]],
] = { val: Map([]), }

///|
fn rgba_to_nscolor(c : @TailwindTokens.RgbaColor) -> @AppKit.NSColor {
  let u = c.to_u32()
  let hot = nscolor_rgba_hot.val
  match hot.get(u) {
    Some(cached) => cached
    None => {
      let warm = nscolor_rgba_warm.val
      match warm.get(u) {
        Some(cached) => {
          if hot.length() >= 512 {
            warm.clear()
            nscolor_rgba_warm.val = hot
            nscolor_rgba_hot.val = warm
          }
          nscolor_rgba_hot.val[u] = cached
          cached
        }
        None => {
          if hot.length() >= 512 {
            warm.clear()
            nscolor_rgba_warm.val = hot
            nscolor_rgba_hot.val = warm
          }
          let built = @AppKit.NSColor::color_with_srgb_red(
            c.r().to_double() / 255.0,
            green=c.g().to_double() / 255.0,
            blue=c.b().to_double() / 255.0,
            alpha=c.a().to_double() / 255.0,
          )
          nscolor_rgba_hot.val[u] = built
          built
        }
      }
    }
  }
}

///|
fn rgba_u32_to_cgcolor(
  u : UInt32,
) -> @Objc2Runtime.CFRetained[@CoreGraphics.CGColor]? {
  let hot = cgcolor_rgba_hot.val
  match hot.get(u) {
    Some(cached) => Some(cached)
    None => {
      let warm = cgcolor_rgba_warm.val
      match warm.get(u) {
        Some(cached) => {
          if hot.length() >= 512 {
            warm.clear()
            cgcolor_rgba_warm.val = hot
            cgcolor_rgba_hot.val = warm
          }
          cgcolor_rgba_hot.val[u] = cached
          Some(cached)
        }
        None => {
          if hot.length() >= 512 {
            warm.clear()
            cgcolor_rgba_warm.val = hot
            cgcolor_rgba_hot.val = warm
          }
          let c = @TailwindTokens.RgbaColor::from_u32(u)
          let built = @CoreGraphics.cg_color_srgb(
            c.r().to_double() / 255.0,
            c.g().to_double() / 255.0,
            c.b().to_double() / 255.0,
            c.a().to_double() / 255.0,
          )
          match built {
            Some(col) => cgcolor_rgba_hot.val[u] = col
            None => ()
          }
          built
        }
      }
    }
  }
}

///|
fn set_layer_bg_u32(layer : @QuartzCore.CALayer, u : UInt32) -> Unit {
  match rgba_u32_to_cgcolor(u) {
    Some(c) => c.with_raw(fn(raw) { layer.set_background_color(Some(raw)) })
    None => ()
  }
}

///|
fn set_node_bg_u32(node : AppKitNode, u : UInt32) -> Unit {
  match node_ensure_layer(node) {
    Some(layer) => set_layer_bg_u32(layer, u)
    None => ()
  }
}

///|
fn map_ns_control_size(sz : @FabricStyle.ControlSize) -> @AppKit.NSControlSize {
  match sz {
    Mini => @AppKit.NSControlSize::mini()
    Small => @AppKit.NSControlSize::small()
    Regular => @AppKit.NSControlSize::regular()
    Large => @AppKit.NSControlSize::large()
  }
}

///|
fn appkit_weight_from_css(w : Int32) -> Double {
  if w >= 700 {
    0.40
  } else if w >= 600 {
    0.30
  } else if w >= 500 {
    0.23
  } else if w > 0 && w <= 300 {
    -0.40
  } else {
    0.0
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
fn clear_appkit_inset_shadow(node : AppKitNode) -> Unit {
  node.shadow_sig = None
  clear_cached_shadow_layers(node)
  if node.inset_shadow_layer is None &&
    node.outer_shadow_layer is None &&
    node.shadow_bg_cover_layer is None {
    return
  }
  @QuartzCore.CATransaction::without_actions(fn() {
    match node.inset_shadow_layer {
      Some(l) => {
        l.remove_from_superlayer()
        node.inset_shadow_layer = None
      }
      None => ()
    }
    match node.outer_shadow_layer {
      Some(l) => {
        l.remove_from_superlayer()
        node.outer_shadow_layer = None
      }
      None => ()
    }
    clear_appkit_shadow_bg_cover(node)
  })
}

///|
fn clear_appkit_outline(node : AppKitNode) -> Unit {
  node.outline_style_sig = None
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
fn clear_appkit_gradient(node : AppKitNode) -> Unit {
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
fn sync_appkit_outline(node : AppKitNode) -> Unit {
  if node.kind == Spacer {
    clear_appkit_outline(node)
    return
  }
  guard node.outline_spec is Some(o) else {
    clear_appkit_outline(node)
    return
  }
  let target = surface_target_view(node)
  let (fw, fh) = node_layout_size(node)
  match node_ensure_layer(node) {
    Some(parent_layer) if o.is_visible() && fw > 0.0 && fh > 0.0 => {
      let scale = node_effective_scale(node, target)
      @QuartzCore.CATransaction::without_actions(fn() {
        let (sl, recreated) = match node.outline_layer {
          Some(existing) => {
            if existing.as_calayer().superlayer() != Some(parent_layer) {
              parent_layer.add_sublayer(existing.as_calayer())
            }
            existing.as_calayer().set_contents_scale(scale)
            (existing, false)
          }
          None => {
            let l = @QuartzCore.CAShapeLayer::layer()
            configure_decoration_layer(l.as_calayer(), scale)
            l.as_calayer().set_z_position(2.0)
            parent_layer.add_sublayer(l.as_calayer())
            node.outline_layer = Some(l)
            (l, true)
          }
        }
        sl.as_calayer().set_frame_rect(0.0, 0.0, fw, fh)
        let next_sig : (Double, UInt32) = (o.width, o.color)
        if recreated || node.outline_style_sig != Some(next_sig) {
          sl.set_fill_color(None)
          sl.set_line_width(o.width)
          match rgba_u32_to_cgcolor(o.color) {
            Some(cg_col) =>
              cg_col.with_raw(fn(raw) { sl.set_stroke_color(Some(raw)) })
            None => ()
          }
          node.outline_style_sig = Some(next_sig)
        }
        let eff_rad = clamp_appkit_corner_radius(node.corner_radius, fw, fh)
        let outset = o.offset + o.width * 0.5
        let rw = (fw + outset * 2.0).max(0.0)
        let rh = (fh + outset * 2.0).max(0.0)
        let pr = if eff_rad > 0.0 {
          clamp_appkit_corner_radius((eff_rad + outset).max(0.0), rw, rh)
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
    _ => clear_appkit_outline(node)
  }
}

///|
fn sync_appkit_gradient(node : AppKitNode) -> Unit {
  if node.kind == Spacer {
    clear_appkit_gradient(node)
    return
  }
  guard node.gradient_spec is Some(g) else {
    clear_appkit_gradient(node)
    return
  }
  let target = surface_target_view(node)
  let (fw, fh) = node_layout_size(node)
  match node_ensure_layer(node) {
    Some(parent_layer) if fw > 0.0 && fh > 0.0 =>
      match g.to_linear() {
        Some(lin) if lin.stops.length() >= 2 => {
          let eff_rad = clamp_appkit_corner_radius(node.corner_radius, fw, fh)
          let scale = node_effective_scale(node, target)
          @QuartzCore.CATransaction::without_actions(fn() {
            let gl = match node.gradient_layer {
              Some(existing) => {
                if existing.as_calayer().superlayer() != Some(parent_layer) {
                  parent_layer.add_sublayer(existing.as_calayer())
                }
                existing.as_calayer().set_contents_scale(scale)
                existing
              }
              None => {
                let l = @QuartzCore.CAGradientLayer::layer()
                configure_decoration_layer(l.as_calayer(), scale)
                l.as_calayer().set_z_position(-0.5)
                parent_layer.add_sublayer(l.as_calayer())
                node.gradient_layer = Some(l)
                l
              }
            }
            let gl_layer = gl.as_calayer()
            gl_layer.set_frame_rect(0.0, 0.0, fw, fh)
            gl_layer.set_corner_radius(eff_rad)
            gl_layer.set_masks_to_bounds(eff_rad > 0.0)
            apply_appkit_corner_curve(
              gl_layer,
              node.corner_curve,
              fw~,
              fh~,
              eff_rad~,
            )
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
            let cos_a = @math.cos(angle_rad)
            let dy = if target.is_flipped() { -cos_a } else { cos_a }
            gl.set_start_point(
              @CoreFoundation.CGPoint::new(0.5 - dx * 0.5, 0.5 - dy * 0.5),
            )
            gl.set_end_point(
              @CoreFoundation.CGPoint::new(0.5 + dx * 0.5, 0.5 + dy * 0.5),
            )
          })
        }
        _ => clear_appkit_gradient(node)
      }
    _ => clear_appkit_gradient(node)
  }
}

///|
fn resolve_corner_radii_and_mask(
  corner_radii : @TailwindTokens.CornerRadiiSpec?,
  flipped : Bool,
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
  if flipped {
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
  } else {
    if tl > 0.0 {
      mask = mask | @QuartzCore.CACornerMask::layer_min_x_max_y_corner()
    }
    if tr > 0.0 {
      mask = mask | @QuartzCore.CACornerMask::layer_max_x_max_y_corner()
    }
    if br > 0.0 {
      mask = mask | @QuartzCore.CACornerMask::layer_max_x_min_y_corner()
    }
    if bl > 0.0 {
      mask = mask | @QuartzCore.CACornerMask::layer_min_x_min_y_corner()
    }
  }
  (rad, mask, curve)
}

///|
fn clear_appkit_border_layers(node : AppKitNode) -> Unit {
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
  for i in 0..<4 {
    node.border_edge_colors[i] = 0U
  }
  clear_appkit_dashed_border(node)
  node.border_sides_spec = None
}

///|
fn clear_appkit_dashed_border(node : AppKitNode) -> Unit {
  match node.border_dash_layer {
    Some(l) => {
      @QuartzCore.CATransaction::without_actions(fn() {
        l.as_calayer().remove_from_superlayer()
      })
      node.border_dash_layer = None
    }
    None => ()
  }
}

///|
/// `border-dashed` / `border-dotted`: one stroked `CAShapeLayer`. Dash metrics
/// follow Chromium (`3w 2w` below 3px, `2w 1w` from 3px; dots are `w w`).
fn sync_appkit_dashed_border(
  node : AppKitNode,
  bs : @TailwindTokens.BorderSides,
  parent_layer : @QuartzCore.CALayer,
  w : Double,
  h : Double,
  flipped : Bool,
  scale : Double,
) -> Unit {
  let widths = [bs.top_width, bs.right_width, bs.bottom_width, bs.left_width]
  let colors = [bs.top_color, bs.right_color, bs.bottom_color, bs.left_color]
  let mut lw = 0.0
  let mut color = 0U
  for i in 0..<4 {
    if widths[i] > lw && (colors[i] & 0xFFU) > 0U {
      lw = widths[i]
      color = colors[i]
    }
  }
  if lw <= 0.0 || w <= 0.0 || h <= 0.0 {
    clear_appkit_dashed_border(node)
    return
  }
  let all_sides = widths[0] > 0.0 &&
    widths[1] > 0.0 &&
    widths[2] > 0.0 &&
    widths[3] > 0.0
  @QuartzCore.CATransaction::without_actions(fn() {
    let sl = match node.border_dash_layer {
      Some(existing) => {
        if existing.as_calayer().superlayer() != Some(parent_layer) {
          parent_layer.add_sublayer(existing.as_calayer())
        }
        existing.as_calayer().set_contents_scale(scale)
        existing
      }
      None => {
        let l = @QuartzCore.CAShapeLayer::layer()
        configure_decoration_layer(l.as_calayer(), scale)
        l.as_calayer().set_z_position(1.0)
        parent_layer.add_sublayer(l.as_calayer())
        node.border_dash_layer = Some(l)
        l
      }
    }
    sl.as_calayer().set_frame_rect(0.0, 0.0, w, h)
    sl.set_fill_color(None)
    sl.set_line_width(lw)
    match rgba_u32_to_cgcolor(color) {
      Some(cg_col) =>
        cg_col.with_raw(fn(raw) { sl.set_stroke_color(Some(raw)) })
      None => ()
    }
    let (dash, gap) = match bs.style {
      Dotted => (lw, lw)
      _ => if lw >= 3.0 { (lw * 2.0, lw) } else { (lw * 3.0, lw * 2.0) }
    }
    sl.set_line_dash_pattern(
      Some(
        @Foundation.NSArrayOf::from_nsarray(
          @Foundation.NSArray::from_objects([
            @Foundation.NSNumber::number_with_double(dash).as_nsobject(),
            @Foundation.NSNumber::number_with_double(gap).as_nsobject(),
          ]),
        ),
      ),
    )
    let half = lw * 0.5
    if all_sides {
      let rw = (w - lw).max(0.0)
      let rh = (h - lw).max(0.0)
      let eff = clamp_appkit_corner_radius(node.corner_radius, w, h)
      let pr = clamp_appkit_corner_radius((eff - half).max(0.0), rw, rh)
      match
        @CoreGraphics.cg_path_with_rounded_rect(
          @CoreFoundation.CGRect::new(half, half, rw, rh),
          pr,
          pr,
        ) {
        Some(p) => p.with_raw(fn(raw_p) { sl.set_path(Some(raw_p)) })
        None => sl.set_path(None)
      }
    } else {
      match @CoreGraphics.cg_path_mutable() {
        Some(mp) => {
          mp.with_raw(fn(raw) {
            let line = fn(x0 : Double, y0 : Double, x1 : Double, y1 : Double) {
              @CoreGraphics.cg_path_move_to_point(Some(raw), None, x0, y0)
              @CoreGraphics.cg_path_add_line_to_point(Some(raw), None, x1, y1)
            }
            let top_y = if flipped { half } else { h - half }
            let bot_y = if flipped { h - half } else { half }
            if widths[0] > 0.0 {
              line(0.0, top_y, w, top_y)
            }
            if widths[1] > 0.0 {
              line(w - half, 0.0, w - half, h)
            }
            if widths[2] > 0.0 {
              line(0.0, bot_y, w, bot_y)
            }
            if widths[3] > 0.0 {
              line(half, 0.0, half, h)
            }
          })
          let p : @Objc2Runtime.CFRetained[@CoreGraphics.CGPath] = mp.cast_unchecked()
          p.with_raw(fn(raw_p) { sl.set_path(Some(raw_p)) })
        }
        None => sl.set_path(None)
      }
    }
  })
}

///|
fn sync_appkit_border_edge(
  parent_layer : @QuartzCore.CALayer,
  slots : FixedArray[@QuartzCore.CALayer?],
  edge_colors : FixedArray[UInt32],
  idx : Int32,
  width : Double,
  color_u32 : UInt32,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  scale : Double,
) -> Unit {
  let visible = width > 0.0 && (color_u32 & 0xFFU) > 0U
  if !visible {
    edge_colors[idx] = 0U
    match slots[idx] {
      Some(old) => {
        old.remove_from_superlayer()
        slots[idx] = None
      }
      None => ()
    }
    return
  }
  let (edge, recreated) = match slots[idx] {
    Some(existing) => {
      if existing.superlayer() != Some(parent_layer) {
        parent_layer.add_sublayer(existing)
      }
      existing.set_contents_scale(scale)
      (existing, false)
    }
    None => {
      let l = @QuartzCore.CALayer::layer()
      configure_decoration_layer(l, scale)
      l.set_z_position(1.0)
      parent_layer.add_sublayer(l)
      slots[idx] = Some(l)
      (l, true)
    }
  }
  edge.set_frame_rect(x, y, w.max(0.0), h.max(0.0))
  if recreated || edge_colors[idx] != color_u32 {
    set_layer_bg_u32(edge, color_u32)
    edge_colors[idx] = color_u32
  }
}

///|
fn sync_appkit_border_layers(node : AppKitNode) -> Unit {
  guard node.border_sides_spec is Some(bs) else { return }
  let target = surface_target_view(node)
  guard node_ensure_layer(node) is Some(parent_layer) else { return }
  let scale = node_effective_scale(node, target)
  if bs.style is (Dashed | Dotted) {
    let (w, h) = if node.kind == Popover {
      (node.popover_width.max(0.0), node.popover_height.max(0.0))
    } else {
      (node.last_w.max(0.0), node.last_h.max(0.0))
    }
    sync_appkit_dashed_border(
      node,
      bs,
      parent_layer,
      w,
      h,
      target.is_flipped(),
      scale,
    )
    return
  }
  clear_appkit_dashed_border(node)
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
  let flipped = target.is_flipped()
  @QuartzCore.CATransaction::without_actions(fn() {
    let top_y = if flipped { 0.0 } else { (h - bs.top_width).max(0.0) }
    sync_appkit_border_edge(
      parent_layer,
      slots,
      node.border_edge_colors,
      0,
      bs.top_width,
      bs.top_color,
      0.0,
      top_y,
      w,
      bs.top_width,
      scale,
    )
    sync_appkit_border_edge(
      parent_layer,
      slots,
      node.border_edge_colors,
      1,
      bs.right_width,
      bs.right_color,
      (w - bs.right_width).max(0.0),
      0.0,
      bs.right_width,
      h,
      scale,
    )
    let bot_y = if flipped { (h - bs.bottom_width).max(0.0) } else { 0.0 }
    sync_appkit_border_edge(
      parent_layer,
      slots,
      node.border_edge_colors,
      2,
      bs.bottom_width,
      bs.bottom_color,
      0.0,
      bot_y,
      w,
      bs.bottom_width,
      scale,
    )
    sync_appkit_border_edge(
      parent_layer,
      slots,
      node.border_edge_colors,
      3,
      bs.left_width,
      bs.left_color,
      0.0,
      0.0,
      bs.left_width,
      h,
      scale,
    )
  })
}

///|
fn apply_appkit_border_sides(
  node : AppKitNode,
  border_sides : @TailwindTokens.BorderSides?,
) -> Unit {
  let target = surface_target_view(node)
  match border_sides {
    Some(bs) if bs.is_visible() => {
      let uniform = !(bs.style is (Dashed | Dotted)) &&
        bs.top_width > 0.0 &&
        (bs.top_color & 0xFFU) > 0U &&
        bs.top_width == bs.right_width &&
        bs.top_width == bs.bottom_width &&
        bs.top_width == bs.left_width &&
        bs.top_color == bs.right_color &&
        bs.top_color == bs.bottom_color &&
        bs.top_color == bs.left_color
      if uniform {
        clear_appkit_border_layers(node)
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
        target.set_border_rgba(0.0, 0.0, 0.0, 0.0, width=0.0)
        node.has_border = true
        if bs.style is (Dashed | Dotted) {
          // Solid edge layers of a previous style must not show through.
          let keep = node.border_dash_layer
          node.border_dash_layer = None
          clear_appkit_border_layers(node)
          node.border_dash_layer = keep
        }
        node.border_sides_spec = Some(bs.copy())
        sync_appkit_border_layers(node)
      }
    }
    _ =>
      if node.has_border ||
        node.border_layers is Some(_) ||
        node.border_dash_layer is Some(_) ||
        node.border_sides_spec is Some(_) {
        clear_appkit_border_layers(node)
        node.has_border = false
        target.set_border_rgba(0.0, 0.0, 0.0, 0.0, width=0.0)
      }
  }
}

///|
fn sync_node_alpha(node : AppKitNode) -> Unit {
  let is_dimmed_disabled = node.disabled && node.kind == RowButton
  let factor = if is_dimmed_disabled { 0.45 } else { 1.0 }
  let press_factor = if node.is_pressed &&
    !node.disabled &&
    node.pressed_opacity < 1.0 {
    node.pressed_opacity
  } else {
    1.0
  }
  let next_alpha = node.opacity * factor * press_factor
  if node.applied_alpha != next_alpha {
    node.applied_alpha = next_alpha
    node.view.set_alpha_value(next_alpha)
  }
}

///|
fn map_pointer_events_mode(
  mode : @FabricStyle.PointerEventsMode?,
) -> @AppKit.PointerEvents {
  match mode {
    Some(None_) => @AppKit.PointerEvents::None_
    Some(BoxNone) => @AppKit.PointerEvents::BoxNone
    Some(BoxOnly) => @AppKit.PointerEvents::BoxOnly
    None | Some(Auto) => @AppKit.PointerEvents::Auto
  }
}

///|
fn cursor_mode_to_nscursor(
  cursor : @FabricStyle.CursorMode?,
) -> @AppKit.NSCursor? {
  match cursor {
    None | Some(Auto) | Some(Default) => None
    Some(Pointer) => Some(@AppKit.NSCursor::pointing_hand())
    Some(Text) => Some(@AppKit.NSCursor::ibeam())
    Some(NotAllowed) => Some(@AppKit.NSCursor::operation_not_allowed())
    Some(Grab) | Some(Move) => Some(@AppKit.NSCursor::open_hand())
    Some(Grabbing) => Some(@AppKit.NSCursor::closed_hand())
    Some(EwResize) | Some(ColResize) =>
      Some(@AppKit.NSCursor::resize_left_right())
    Some(NsResize) | Some(RowResize) => Some(@AppKit.NSCursor::resize_up_down())
    Some(NwseResize) => Some(@AppKit.NSCursor::frame_resize_nwse())
    Some(NeswResize) => Some(@AppKit.NSCursor::frame_resize_nesw())
    Some(Crosshair) => Some(@AppKit.NSCursor::crosshair())
    Some(ZoomIn) => Some(@AppKit.NSCursor::zoom_in())
    Some(ZoomOut) => Some(@AppKit.NSCursor::zoom_out())
    Some(None_) => Some(@AppKit.NSCursor::invisible())
    Some(Wait) | Some(Progress) | Some(Help) => Some(@AppKit.NSCursor::arrow())
  }
}

///|
fn sync_appkit_cursor(node : AppKitNode) -> Unit {
  let effective = match node.prop_cursor_mode {
    Some(c) => Some(c)
    None => node.visual_cursor_mode
  }
  let effective_drag = match node.drag_cursor_mode {
    Some(c) => Some(c)
    None =>
      match effective {
        Some(Grab) => Some(Grabbing)
        _ => None
      }
  }
  node.cursor_mode = effective
  set_view_cursor(node.view, cursor_mode_to_nscursor(effective))
  set_view_drag_cursor(node.view, cursor_mode_to_nscursor(effective_drag))
}

///|
fn apply_appkit_cursor_mode(
  node : AppKitNode,
  cursor : @FabricStyle.CursorMode?,
) -> Unit {
  if node.visual_cursor_mode == cursor &&
    node.cursor_mode ==
    (match node.prop_cursor_mode {
      Some(c) => Some(c)
      None => cursor
    }) {
    return
  }
  node.visual_cursor_mode = cursor
  sync_appkit_cursor(node)
}

///|
fn AppKitSurface::resolve_cached_font_with_key(
  self : AppKitSurface,
  size : Double,
  weight : Int32,
  family : String?,
  italic : Bool,
) -> (@AppKit.NSFont, AppKitFontKey) {
  let font_sz = if size > 0.0 { size } else { 13.0 }
  let key : AppKitFontKey = {
    size_bits: font_sz.reinterpret_as_int64(),
    weight,
    family: family.unwrap_or(""),
    italic,
  }
  match self.font_cache.get(key) {
    Some(cached) => (cached, key)
    None => {
      if self.font_cache.length() >= 256 {
        self.font_cache.clear()
      }
      let resolved = appkit_resolve_font_stack(
        font_sz,
        appkit_weight_from_css(weight),
        family,
        italic,
      )
      self.font_cache[key] = resolved
      (resolved, key)
    }
  }
}

///|
fn AppKitSurface::resolve_cached_font(
  self : AppKitSurface,
  size : Double,
  weight : Int32,
  family : String?,
  italic : Bool,
) -> @AppKit.NSFont {
  self.resolve_cached_font_with_key(size, weight, family, italic).0
}

///|
fn appkit_node_has_text_control(node : AppKitNode) -> Bool {
  appkit_node_is_label(node) ||
  node.field is Some(_) ||
  (node.button is Some(_) && node.kind != RowButton)
}

///|
fn AppKitSurface::apply_visuals(
  self : AppKitSurface,
  node_id : Int32,
  visuals : @FabricStyle.NodeVisuals,
  patch : @FabricStyle.VisualPatch,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  self.apply_visuals_on_node(node, visuals, patch)
}

///|
#inline(never)
fn AppKitSurface::apply_visuals_on_node(
  self : AppKitSurface,
  node : AppKitNode,
  visuals : @FabricStyle.NodeVisuals,
  patch : @FabricStyle.VisualPatch,
) -> Unit {
  let was_applied = node.visuals_applied
  let full = !was_applied || !(patch.chrome_mode is Keep)
  node.visuals_applied = true
  let target = surface_target_view(node)
  if full || !(patch.hidden is Keep) {
    if node.is_hidden != visuals.view.hidden {
      node.is_hidden = visuals.view.hidden
      node.view.set_hidden(visuals.view.hidden)
      self.key_view_loop_dirty = true
      self.mark_ancestor_row_button_ax_dirty(node.id)
      self.sync_overflow_hit_upward(node.id)
      if node.parent_id > 0 {
        self.sync_overflow_hit_upward(node.parent_id)
      }
      match node.outer_shadow_layer {
        Some(host) =>
          @QuartzCore.CATransaction::without_actions(fn() {
            host.set_hidden(visuals.view.hidden)
          })
        None => ()
      }
      match node.shadow_bg_cover_layer {
        Some(cov) =>
          @QuartzCore.CATransaction::without_actions(fn() {
            cov.set_hidden(visuals.view.hidden)
          })
        None => ()
      }
      if visuals.view.hidden {
        self.release_subtree_layer_contents(node)
      } else {
        self.mark_subtree_needs_display(node)
      }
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
    node.opacity = op
    sync_node_alpha(node)
  }
  if full || !(patch.pointer_events is Keep) {
    // APPKIT-03 / B-P0-18: full 4-mode PointerEvents (Auto/None_/BoxNone/BoxOnly).
    let mode = map_pointer_events_mode(visuals.view.pointer_events)
    if mode != node.pointer_events && node.view.set_pointer_events(mode) {
      node.pointer_events = mode
      self.sync_overflow_hit_upward(node.id)
      if node.parent_id > 0 {
        self.sync_overflow_hit_upward(node.parent_id)
      }
    }
  }
  if full || !(patch.cursor is Keep) {
    apply_appkit_cursor_mode(node, visuals.view.cursor)
  }
  if full || !(patch.tab_index is Keep) {
    let prev_focusable = node.tab_index_focusable
    let prev_val = node.tab_index_val
    match visuals.view.tab_index {
      Some(ti) => {
        let focusable = ti >= 0
        node.tab_index_override = true
        node.tab_index_focusable = focusable
        node.tab_index_val = Some(ti)
        ignore(node.view.set_accepts_first_responder(Some(focusable)))
        ignore(node.view.set_needs_panel_to_become_key(Some(false)))
        ignore(
          focusable_view(node).set_can_become_key_view(
            Some(focusable && !node.disabled),
          ),
        )
      }
      None =>
        if node.tab_index_override {
          node.tab_index_override = false
          node.tab_index_focusable = false
          node.tab_index_val = None
          ignore(node.view.set_accepts_first_responder(None))
          ignore(node.view.set_needs_panel_to_become_key(None))
          ignore(
            focusable_view(node).set_can_become_key_view(
              if node.disabled {
                Some(false)
              } else {
                None
              },
            ),
          )
        }
    }
    if node.tab_index_val != prev_val ||
      node.tab_index_focusable != prev_focusable {
      self.key_view_loop_dirty = true
    }
    if node.tab_index_focusable != prev_focusable {
      let (fw, fh) = node_layout_size(node)
      sync_appkit_focus_ring_radius(
        node,
        clamp_appkit_corner_radius(node.corner_radius, fw, fh),
      )
    }
  }
  if full ||
    !(patch.transform is Keep) ||
    !(patch.transform_ops is Keep) ||
    !(patch.transform_origin is Keep) {
    let tr = visuals.view.transform
    let ops_changed = node.transform_ops != visuals.view.transform_ops
    let origin_changed = node.transform_origin != visuals.view.transform_origin
    let translate_changed = node.translate_x != tr.tx ||
      node.translate_y != tr.ty
    if translate_changed ||
      node.scale_x != tr.sx ||
      node.scale_y != tr.sy ||
      node.rotate_deg != tr.rotate_deg ||
      ops_changed ||
      origin_changed {
      node.translate_x = tr.tx
      node.translate_y = tr.ty
      node.scale_x = tr.sx
      node.scale_y = tr.sy
      node.rotate_deg = tr.rotate_deg
      node.transform_ops = visuals.view.transform_ops.copy()
      node.transform_origin = visuals.view.transform_origin
      apply_node_transform(node)
      if translate_changed && node.parent_id > 0 {
        self.sync_overflow_hit_upward(node.parent_id)
      }
    }
  }
  match visuals.chrome_mode {
    Styled => {
      if full {
        match node.button {
          Some(btn) if node.kind != RowButton && node.kind != Checkbox => {
            btn.set_bordered(false)
            btn.set_bezel_color(None)
          }
          _ => ()
        }
        match node.field {
          Some(tf) if node.kind == TextField || node.kind == SearchField => {
            tf.set_bezeled(false)
            tf.set_bordered(false)
            tf.set_draws_background(false)
            tf.set_background_color(Some(@AppKit.NSColor::clear_color()))
            tf.as_nsview().set_focus_ring_type(@AppKit.NSFocusRingType::none())
          }
          _ => ()
        }
        match node.backdrop_view {
          Some(old_bv) => {
            old_bv.remove_from_superview()
            node.backdrop_view = None
          }
          None => ()
        }
        node.has_backdrop_blur = false
        match node.border_box {
          Some(bx) => {
            bx.as_nsview().remove_from_superview()
            node.border_box = None
          }
          None => ()
        }
      }
      if full || !(patch.background is Keep) {
        let bg = visuals.view.background
        let bg_u32 = bg.to_u32()
        if !was_applied && bg.a() == 0 && node.scroll_view is None {
          ()
        } else if was_applied &&
          bg_u32 == node.bg_rgba &&
          node.scroll_view is None {
          ()
        } else {
          node.bg_alpha = bg.a()
          node.bg_rgba = bg_u32
          set_node_bg_u32(node, bg_u32)
          // NSScrollView owns its layer's fill: a plain layer background is
          // dropped, so `bg-*` on a scroll container goes through the scroll
          // view's own background (painted behind the clip view, padding included).
          match node.scroll_view {
            Some(sv) => {
              sv.set_background_color(rgba_to_nscolor(bg))
              sv.set_draws_background(bg.a() > 0)
            }
            None => ()
          }
        }
      }
      if full || !(patch.shadows is Keep) {
        if node.shadows_spec != visuals.view.shadows {
          node.shadows_spec = visuals.view.shadows.copy()
          node.shadow_ver += 1
        }
      }
      if full || !(patch.outline is Keep) {
        node.outline_spec = visuals.view.outline
      }
      if full || !(patch.gradient is Keep) {
        node.gradient_spec = visuals.view.gradient
      }
      let paint_changed = full || !(patch.background_paint is Keep)
      if paint_changed {
        node.paint_spec = visuals.view.background_paint
      }
      if full ||
        !(patch.corner_radii is Keep) ||
        !(patch.clips is Keep) ||
        !(patch.shadows is Keep) ||
        !(patch.outline is Keep) {
        let fast_unclipped = node.kind != Scroll &&
          node.kind != Image &&
          visuals.view.corner_radii is None &&
          !visuals.view.clips &&
          node.corner_radius == 0.0 &&
          !node.clips_to_bounds &&
          node.clip_container is None &&
          node.backdrop_view is None &&
          node.border_box is None &&
          !node.focus_ring_rad_set
        if !fast_unclipped {
          let (rad, mask, curve) = resolve_corner_radii_and_mask(
            visuals.view.corner_radii,
            target.is_flipped(),
          )
          let prev_clips = node.clips_to_bounds
          let prev_cc = node.clip_container is Some(_)
          node.corner_radius = rad
          node.corner_mask = mask
          node.corner_curve = curve
          node.clips_to_bounds = visuals.view.clips
          sync_appkit_clipping_and_corners(node)
          let cc_changed = (node.clip_container is Some(_)) != prev_cc
          if prev_clips != node.clips_to_bounds || cc_changed {
            self.sync_overflow_hit_upward(node.id)
            if cc_changed && node.parent_id > 0 {
              self.sync_overflow_hit_upward(node.parent_id)
            }
          }
        }
      }
      if full || !(patch.backdrop_filter is Keep) {
        let amounts = backdrop_filter_amounts(visuals.view.backdrop_filter)
        if amounts is Some((blur, sat)) {
          // A changed amount rebuilds the backdrop (theme switches only).
          if node.has_backdrop_blur && node.backdrop_amounts != (blur, sat) {
            match node.backdrop_view {
              Some(old_bv) => {
                old_bv.remove_from_superview()
                node.backdrop_view = None
              }
              None => ()
            }
          }
          if node.backdrop_view is None {
            let eff_rad = clamp_appkit_corner_radius(
              node.corner_radius,
              node_layout_size(node).0,
              node_layout_size(node).1,
            )
            let init_rect = node_initial_overlay_rect(node, target)
            let bv = match make_backdrop_filter_view(init_rect, blur, sat) {
              Some(v) => v
              None =>
                @AppKit.make_visual_effect_view(
                  init_rect,
                  material=@AppKit.NSVisualEffectMaterial::popover(),
                  blending_mode=@AppKit.NSVisualEffectBlendingMode::within_window(),
                  passthrough_hit_test=true,
                )
            }
            bv.set_corner_radius(eff_rad)
            match bv.layer() {
              Some(layer) =>
                apply_appkit_corner_curve(
                  layer,
                  node.corner_curve,
                  fw=node_layout_size(node).0,
                  fh=node_layout_size(node).1,
                  eff_rad~,
                )
              None => ()
            }
            insert_backdrop_behind(target, bv)
            node.backdrop_view = Some(bv)
          }
          node.backdrop_amounts = (blur, sat)
          node.has_backdrop_blur = true
        } else if node.has_backdrop_blur {
          match node.backdrop_view {
            Some(old_bv) => {
              old_bv.remove_from_superview()
              node.backdrop_view = None
            }
            None => ()
          }
          node.has_backdrop_blur = false
        }
      }
      if full || !(patch.border_sides is Keep) {
        match node.border_box {
          Some(bx) => {
            bx.as_nsview().remove_from_superview()
            node.border_box = None
          }
          None => ()
        }
        apply_appkit_border_sides(node, visuals.view.border_sides)
      }
      let next_bg_opaque = node_compute_bg_opaque(node)
      let opaque_changed = next_bg_opaque != node.bg_opaque
      node.bg_opaque = next_bg_opaque
      if full ||
        opaque_changed ||
        !(patch.shadows is Keep) ||
        !(patch.corner_radii is Keep) ||
        !(patch.background is Keep) {
        sync_appkit_shadows(node)
      }
      if full || !(patch.outline is Keep) || !(patch.corner_radii is Keep) {
        sync_appkit_outline(node)
      }
      if full || !(patch.gradient is Keep) || !(patch.corner_radii is Keep) {
        sync_appkit_gradient(node)
      }
      if paint_changed || !(patch.corner_radii is Keep) {
        sync_appkit_paint(node, rebuild=paint_changed)
      }
      let has_text_ctl = appkit_node_has_text_control(node)
      let font_dirty = full ||
        !(patch.font_size is Keep) ||
        !(patch.font_weight is Keep) ||
        !(patch.font_family is Keep) ||
        !(patch.italic is Keep)
      if font_dirty && has_text_ctl {
        let (ns_font, font_key) = self.resolve_cached_font_with_key(
          visuals.text.font_size,
          visuals.text.font_weight,
          visuals.text.font_family,
          visuals.text.italic,
        )
        if appkit_node_is_label(node) {
          appkit_label_set_font(node, ns_font, font_key)
        } else {
          match node.field {
            Some(tf) => tf.as_nscontrol().set_font(Some(ns_font))
            None => ()
          }
        }
        match node.button {
          Some(btn) if node.kind != RowButton =>
            btn.as_nscontrol().set_font(Some(ns_font))
          _ => ()
        }
      }
      if (full || !(patch.text_color is Keep)) && has_text_ctl {
        let has_text_col = visuals.text.color_explicit ||
          visuals.text.color.a() > 0
        let (text_col, text_col_key) = if has_text_col {
          (
            rgba_to_nscolor(visuals.text.color),
            visuals.text.color.to_u32().to_int64(),
          )
        } else {
          (resolve_color(node.color), color_token_key(node.color))
        }
        if appkit_node_is_label(node) {
          appkit_label_set_color(node, text_col, color_key=text_col_key)
        } else {
          match node.field {
            Some(tf) => tf.set_text_color(Some(text_col))
            None => ()
          }
        }
        match node.button {
          Some(btn) if node.kind != RowButton =>
            if has_text_col {
              btn.set_content_tint_color(
                Some(rgba_to_nscolor(visuals.text.color)),
              )
            } else {
              btn.set_content_tint_color(None)
            }
          _ => ()
        }
      }
      if (full || !(patch.text_align is Keep)) && has_text_ctl {
        if !was_applied &&
          visuals.text.text_align == 0 &&
          node.field is None &&
          appkit_node_is_label(node) {
          ()
        } else {
          let align = match visuals.text.text_align {
            1 => appkit_text_alignment_center()
            2 => appkit_text_alignment_right()
            3 => @AppKit.NSTextAlignment::justified()
            _ => @AppKit.NSTextAlignment::left()
          }
          if appkit_node_is_label(node) {
            appkit_label_set_alignment(node, align)
          } else {
            node.label_align = align
            match node.field {
              Some(tf) => {
                tf.as_nscontrol().set_alignment(align)
                if !node.placeholder_text.is_empty() &&
                  (node.kind == TextField || node.kind == SearchField) {
                  sync_field_placeholder(node)
                }
              }
              None => ()
            }
          }
        }
      }
      if node.kind == TextField &&
        (full || font_dirty) &&
        (node.last_w > 0.0 || node.last_h > 0.0) {
        layout_text_child(node, node.last_w, node.last_h)
      }
      if node.kind == Label || node.kind == Paragraph {
        let metrics_dirty = font_dirty ||
          !(patch.text_align is Keep) ||
          !(patch.line_height is Keep) ||
          !(patch.letter_spacing is Keep) ||
          !(patch.max_lines is Keep) ||
          !(patch.text_decoration is Keep) ||
          !(patch.text_transform is Keep)
        let paint_dirty = !(patch.text_color is Keep) ||
          !(patch.text_shadows is Keep)
        if metrics_dirty || paint_dirty {
          node.text_transform = visuals.text.text_transform
          node.text_shadows = visuals.text.text_shadows
          node.text_line_height = visuals.text.line_height
          node.text_letter_spacing = visuals.text.letter_spacing
          node.text_max_lines = visuals.text.max_lines
          node.text_decoration = visuals.text.text_decoration
          if metrics_dirty {
            sync_label_text(node)
          } else {
            sync_label_text_paint_only(node)
          }
        }
      } else if node.kind == TextField || node.kind == SearchField {
        if font_dirty ||
          !(patch.text_color is Keep) ||
          !(patch.placeholder_color is Keep) {
          node.placeholder_color = visuals.text.placeholder_color
          sync_field_placeholder(node)
        }
      }
    }
    System(_) => {
      if full {
        // Suppress conflicting outer box fills & borders so OS controls never get double bezels.
        node.bg_alpha = 0
        node.bg_rgba = 0U
        node.bg_opaque = false
        target.set_background_rgba(0.0, 0.0, 0.0, 0.0)
        match node.field {
          Some(tf) if node.kind == TextField || node.kind == SearchField => {
            tf.set_bezeled(true)
            tf.set_draws_background(true)
            tf.set_background_color(None)
            tf
            .as_nsview()
            .set_focus_ring_type(@AppKit.NSFocusRingType::default())
          }
          _ => ()
        }
        node.corner_radius = 0.0
        node.corner_curve = Circular
        node.has_border = false
        node.clips_to_bounds = false
        node.shadows_spec = []
        node.outline_spec = None
        node.gradient_spec = None
        node.paint_spec = None
        node.has_backdrop_blur = false
        if node.text_line_height != 0.0 ||
          node.text_letter_spacing != 0.0 ||
          node.text_max_lines != 0 ||
          node.text_transform != 0 ||
          node.text_shadows.length() > 0 ||
          node.text_decoration != 0 {
          node.text_transform = 0
          node.text_shadows = []
          node.text_line_height = 0.0
          node.text_letter_spacing = 0.0
          node.text_max_lines = 0
          node.text_decoration = 0
          sync_label_text(node)
        }
        if node.placeholder_color is Some(_) {
          node.placeholder_color = None
          sync_field_placeholder(node)
        }
        clear_appkit_border_layers(node)
        clear_appkit_inset_shadow(node)
        clear_appkit_outline(node)
        clear_appkit_gradient(node)
        clear_appkit_paint(node)
        node.corner_mask = all_ca_corners()
        let prev_cc = node.clip_container is Some(_)
        sync_appkit_clipping_and_corners(node)
        if (node.clip_container is Some(_)) != prev_cc {
          self.sync_overflow_hit_upward(node.id)
          if node.parent_id > 0 {
            self.sync_overflow_hit_upward(node.parent_id)
          }
        }
        @QuartzCore.CATransaction::without_actions(fn() {
          match node_cached_layer(node) {
            Some(layer) => {
              layer.set_shadow_opacity(0.0)
              layer.set_shadow_path(None)
            }
            None => ()
          }
        })
        target.set_border_rgba(0.0, 0.0, 0.0, 0.0, width=0.0)
        match node.border_box {
          Some(bx) => {
            bx.as_nsview().remove_from_superview()
            node.border_box = None
          }
          None => ()
        }
        if node.kind == TextField && (node.last_w > 0.0 || node.last_h > 0.0) {
          layout_text_child(node, node.last_w, node.last_h)
        }
      }
      if full || !(patch.system is Keep) {
        match visuals.system {
          Some(sys) => {
            let cs = map_ns_control_size(sys.control_size)
            let (sys_font, sys_font_key) = self.resolve_cached_font_with_key(
              sys.font_size,
              sys.font_weight,
              sys.font_family,
              false,
            )
            match node.button {
              Some(btn) => {
                btn.as_nscontrol().set_control_size(cs)
                match sys.kind {
                  Button(bezel) if node.kind != Checkbox &&
                    node.kind != RowButton => {
                    btn.set_bezel_color(None)
                    match bezel {
                      Borderless => btn.set_bordered(false)
                      Glass => {
                        btn.set_bordered(true)
                        btn.set_bezel_style(@AppKit.NSBezelStyle::glass())
                      }
                      Capsule => {
                        btn.set_bordered(true)
                        btn.set_bezel_style(
                          @AppKit.NSBezelStyle::accessory_bar_action(),
                        )
                      }
                      Toolbar => {
                        btn.set_bordered(true)
                        btn.set_bezel_style(@AppKit.NSBezelStyle::toolbar())
                      }
                      AccentPush => {
                        btn.set_bordered(true)
                        btn.set_bezel_style(@AppKit.NSBezelStyle::push())
                        btn.set_bezel_color(
                          Some(@AppKit.NSColor::control_accent_color()),
                        )
                      }
                      DestructivePush => {
                        btn.set_bordered(true)
                        btn.set_bezel_style(@AppKit.NSBezelStyle::push())
                        btn.set_bezel_color(
                          Some(@AppKit.NSColor::system_red_color()),
                        )
                      }
                      Push => {
                        btn.set_bordered(true)
                        btn.set_bezel_style(@AppKit.NSBezelStyle::push())
                      }
                    }
                    match sys.tint_color {
                      Some(tc) => btn.set_bezel_color(Some(rgba_to_nscolor(tc)))
                      None => ()
                    }
                  }
                  _ => ()
                }
                btn.as_nscontrol().set_font(Some(sys_font))
                let is_glass_bezel = match sys.kind {
                  Button(Glass) if node.kind != Checkbox &&
                    node.kind != RowButton => true
                  _ => false
                }
                match sys.text_color {
                  Some(tc) =>
                    btn.set_content_tint_color(Some(rgba_to_nscolor(tc)))
                  None =>
                    if is_glass_bezel {
                      btn.set_content_tint_color(
                        Some(@AppKit.NSColor::label_color()),
                      )
                    } else {
                      btn.set_content_tint_color(None)
                    }
                }
              }
              None => ()
            }
            match node.switch_ {
              Some(sw) => sw.as_nscontrol().set_control_size(cs)
              None => ()
            }
            match node.segmented {
              Some(seg) => seg.as_nscontrol().set_control_size(cs)
              None => ()
            }
            match node.slider {
              Some(sl) => {
                sl.as_nscontrol().set_control_size(cs)
                match sys.tint_color {
                  Some(tc) => sl.set_track_fill_color(Some(rgba_to_nscolor(tc)))
                  None => sl.set_track_fill_color(None)
                }
              }
              None => ()
            }
            if appkit_node_is_label(node) {
              if sys.font_size > 0.0 {
                appkit_label_set_font(node, sys_font, sys_font_key)
              }
              let (tc, tc_key) = match sys.text_color {
                Some(tc) => (rgba_to_nscolor(tc), tc.to_u32().to_int64())
                None => (@AppKit.NSColor::label_color(), -2L)
              }
              appkit_label_set_color(node, tc, color_key=tc_key)
              sync_label_text(node)
            }
            match node.field {
              Some(tf) if !appkit_node_is_label(node) => {
                if node.kind == SearchField || node.kind == TextField {
                  tf.as_nscontrol().set_control_size(cs)
                }
                if sys.font_size > 0.0 {
                  tf.as_nscontrol().set_font(Some(sys_font))
                }
                match sys.text_color {
                  Some(tc) => tf.set_text_color(Some(rgba_to_nscolor(tc)))
                  None =>
                    tf.set_text_color(Some(@AppKit.NSColor::label_color()))
                }
              }
              _ => ()
            }
          }
          None => ()
        }
      }
    }
  }
}
