///|
/// CSS `box-shadow` compositor for AppKit.
///
/// `CALayer` natively renders a single drop shadow that also shows through translucent
/// fills. CSS stacks any number of outer + inset layers (Tailwind `shadow-*` utilities
/// are two layers, `ring-*` is a zero-blur spread layer, design-system elevation
/// tokens mix all three) and never paints an outer shadow underneath its own box.
/// Every `BoxShadowSpec` therefore gets its own sublayer:
///
/// - outer layers live in a host masked to *outside* the border box (z = -3);
/// - inset layers live in a host clipped to the rounded border box (z = -1),
///   above the background / gradient and below child views.

///|
fn node_can_elide_shadow_mask(kind : @UiHostCore.NativeKind) -> Bool {
  match kind {
    Root
    | VStack
    | HStack
    | ZStack
    | Grid
    | RowButton
    | TextField
    | Switch
    | Image => true
    _ => false
  }
}

///|
fn node_compute_bg_opaque(node : AppKitNode) -> Bool {
  node_can_elide_shadow_mask(node.kind) &&
  node.bg_alpha >= 255 &&
  node.opacity >= 1.0 &&
  !node.has_backdrop_blur &&
  node.backdrop_view is None &&
  node.gradient_spec is None &&
  node.paint_spec is None
}

///|
fn clear_appkit_shadow_bg_cover(node : AppKitNode) -> Unit {
  match node.shadow_bg_cover_layer {
    Some(l) => {
      l.remove_from_superlayer()
      node.shadow_bg_cover_layer = None
    }
    None => ()
  }
}

///|
fn clear_cached_shadow_layers(node : AppKitNode) -> Unit {
  node.outer_shadow_mask_layer = None
  node.outer_shadow_sublayers.clear()
  node.outer_shadow_shape_layers.clear()
  node.inset_shadow_sublayers.clear()
  node.shadow_layers_ver = -1
}

///|
fn clear_appkit_outer_shadow(node : AppKitNode) -> Unit {
  node.shadow_sig = None
  clear_cached_shadow_layers(node)
  match node.outer_shadow_layer {
    Some(l) => {
      @QuartzCore.CATransaction::without_actions(fn() {
        l.remove_from_superlayer()
        clear_appkit_shadow_bg_cover(node)
      })
      node.outer_shadow_layer = None
    }
    None =>
      if node.shadow_bg_cover_layer is Some(_) {
        @QuartzCore.CATransaction::without_actions(fn() {
          clear_appkit_shadow_bg_cover(node)
        })
      }
  }
}

///|
fn shadow_extent(s : @TailwindTokens.BoxShadowSpec) -> Double {
  s.dx.abs() + s.dy.abs() + s.blur * 2.0 + s.spread.abs()
}

///|
fn rounded_rect_cg_path(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  radius : Double,
) -> @Objc2Runtime.CFRetained[@CoreGraphics.CGPath]? {
  if w <= 0.0 || h <= 0.0 {
    return None
  }
  let r = clamp_appkit_corner_radius(radius, w, h)
  @CoreGraphics.cg_path_with_rounded_rect(
    @CoreFoundation.CGRect::new(x, y, w, h),
    r,
    r,
  )
}

///|
/// Even-odd "frame" path: `outer` rectangle with a rounded-rect hole.
fn knockout_cg_path(
  outer : @CoreFoundation.CGRect,
  hx : Double,
  hy : Double,
  hw : Double,
  hh : Double,
  radius : Double,
) -> @Objc2Runtime.CFRetained[@CoreGraphics.CGPath]? {
  guard @CoreGraphics.cg_path_mutable() is Some(mp) else { return None }
  mp.with_raw(fn(raw) {
    @CoreGraphics.cg_path_add_rect(Some(raw), None, outer)
    if hw > 0.0 && hh > 0.0 {
      let r = clamp_appkit_corner_radius(radius, hw, hh)
      @CoreGraphics.cg_path_add_rounded_rect(
        Some(raw),
        None,
        @CoreFoundation.CGRect::new(hx, hy, hw, hh),
        r,
        r,
      )
    }
  })
  Some(mp.cast_unchecked())
}

///|
fn remove_all_sublayers(host : @QuartzCore.CALayer) -> Unit {
  match host.sublayers() {
    Some(subs) => {
      let arr = subs.to_array()
      for l in arr {
        l.remove_from_superlayer()
      }
    }
    None => ()
  }
}

///|
fn ensure_shadow_host(
  parent : @QuartzCore.CALayer,
  existing : @QuartzCore.CALayer?,
  z : Double,
  scale : Double,
  reuse_sublayers : Bool,
) -> @QuartzCore.CALayer {
  match existing {
    Some(l) => {
      if l.superlayer() != Some(parent) {
        parent.add_sublayer(l)
      }
      l.set_contents_scale(scale)
      if !reuse_sublayers {
        remove_all_sublayers(l)
      }
      l
    }
    None => {
      let l = @QuartzCore.CALayer::layer()
      configure_decoration_layer(l, scale)
      l.set_z_position(z)
      parent.add_sublayer(l)
      l
    }
  }
}

///|
fn sync_appkit_shadows(node : AppKitNode) -> Unit {
  if node.kind == Spacer {
    return
  }
  let mut visible_outer = 0
  let mut visible_inset = 0
  for s in node.shadows_spec {
    if s.is_visible() {
      if s.inset {
        visible_inset += 1
      } else {
        visible_outer += 1
      }
    }
  }
  let has_outer = visible_outer > 0
  let has_inset = visible_inset > 0
  if !has_outer &&
    !has_inset &&
    node.inset_shadow_layer is None &&
    node.outer_shadow_layer is None &&
    node.shadow_bg_cover_layer is None {
    node.shadow_sig = None
    return
  }
  let target = surface_target_view(node)
  let (fw, fh) = node_layout_size(node)
  guard node_ensure_layer(node) is Some(layer) else {
    clear_appkit_inset_shadow(node)
    return
  }
  if fw <= 0.0 || fh <= 0.0 || (!has_outer && !has_inset) {
    @QuartzCore.CATransaction::without_actions(fn() {
      clear_appkit_inset_shadow(node)
    })
    return
  }
  let eff_rad = clamp_appkit_corner_radius(node.corner_radius, fw, fh)
  let scale = node_effective_scale(node, target)
  let sig = (fw, fh, eff_rad, node.bg_opaque, node.shadow_ver, scale)
  let target_hidden = node.is_hidden
  if node.shadow_sig == Some(sig) &&
    (!has_outer || node.outer_shadow_layer is Some(_)) &&
    (!has_inset || node.inset_shadow_layer is Some(_)) {
    // Even on geometry cache hit, keep cover-layer color in sync if solid bg changed color.
    if has_outer && node.bg_opaque {
      match node.shadow_bg_cover_layer {
        Some(cov) =>
          @QuartzCore.CATransaction::without_actions(fn() {
            set_layer_bg_u32(cov, node.bg_rgba | 0xFFU)
            cov.set_masked_corners(node.corner_mask)
            apply_appkit_corner_curve(
              cov,
              node.corner_curve,
              fw~,
              fh~,
              eff_rad~,
            )
            cov.set_hidden(target_hidden)
          })
        None => ()
      }
    }
    return
  }
  node.shadow_sig = Some(sig)
  // Sublayers share the view's coordinate system: y grows downwards when flipped.
  let y_sign = if target.is_flipped() { 1.0 } else { -1.0 }
  let can_reuse_outer = has_outer &&
    node.outer_shadow_layer is Some(_) &&
    node.shadow_layers_ver == node.shadow_ver &&
    node.shadow_layers_opaque == node.bg_opaque &&
    node.outer_shadow_sublayers.length() == visible_outer
  let can_reuse_inset = has_inset &&
    node.inset_shadow_layer is Some(_) &&
    node.shadow_layers_ver == node.shadow_ver &&
    node.inset_shadow_sublayers.length() == visible_inset
  @QuartzCore.CATransaction::without_actions(fn() {
    // The layer's own single native shadow is no longer used.
    layer.set_shadow_opacity(0.0)
    layer.set_shadow_path(None)
    if has_outer {
      let host = ensure_shadow_host(
        layer,
        node.outer_shadow_layer,
        -3.0,
        scale,
        can_reuse_outer,
      )
      node.outer_shadow_layer = Some(host)
      host.set_z_position(-3.0)
      host.set_hidden(target_hidden)
      host.set_frame_rect(0.0, 0.0, fw, fh)
      if node.bg_opaque {
        host.set_mask(None)
        node.outer_shadow_mask_layer = None
        let cov = match node.shadow_bg_cover_layer {
          Some(existing) => {
            if existing.superlayer() != Some(layer) {
              layer.add_sublayer(existing)
            }
            existing.set_contents_scale(scale)
            existing
          }
          None => {
            let fresh = @QuartzCore.CALayer::layer()
            configure_decoration_layer(fresh, scale)
            fresh.set_z_position(-2.0)
            layer.add_sublayer(fresh)
            node.shadow_bg_cover_layer = Some(fresh)
            fresh
          }
        }
        cov.set_z_position(-2.0)
        cov.set_hidden(target_hidden)
        cov.set_frame_rect(0.0, 0.0, fw, fh)
        cov.set_corner_radius(eff_rad)
        cov.set_masked_corners(node.corner_mask)
        apply_appkit_corner_curve(cov, node.corner_curve, fw~, fh~, eff_rad~)
        set_layer_bg_u32(cov, node.bg_rgba | 0xFFU)
      } else {
        clear_appkit_shadow_bg_cover(node)
        let mut margin = 8.0
        for s in node.shadows_spec {
          if !s.inset && s.is_visible() {
            margin = margin.max(shadow_extent(s) + 8.0)
          }
        }
        let mask = match node.outer_shadow_mask_layer {
          Some(existing) if can_reuse_outer => {
            existing.as_calayer().set_contents_scale(scale)
            existing
          }
          _ => {
            let m = @QuartzCore.CAShapeLayer::layer()
            configure_decoration_layer(m.as_calayer(), scale)
            m.set_fill_rule(get_ca_fill_rule_even_odd_ns())
            node.outer_shadow_mask_layer = Some(m)
            host.set_mask(Some(m.as_calayer()))
            m
          }
        }
        mask.as_calayer().set_frame_rect(0.0, 0.0, fw, fh)
        match
          knockout_cg_path(
            @CoreFoundation.CGRect::new(
              -margin,
              -margin,
              fw + margin * 2.0,
              fh + margin * 2.0,
            ),
            0.0,
            0.0,
            fw,
            fh,
            eff_rad,
          ) {
          Some(p) => p.with_raw(fn(raw) { mask.set_path(Some(raw)) })
          None => mask.set_path(None)
        }
      }
      let n = node.shadows_spec.length()
      if can_reuse_outer {
        let mut slot = 0
        for i in 0..<n {
          let s = node.shadows_spec[n - 1 - i]
          if s.inset || !s.is_visible() {
            continue
          }
          let sw = fw + s.spread * 2.0
          let sh = fh + s.spread * 2.0
          let sr = if eff_rad > 0.0 {
            (eff_rad + s.spread).max(0.0)
          } else {
            0.0
          }
          if s.blur <= 0.0 {
            match node.outer_shadow_shape_layers[slot] {
              Some(fl) => {
                fl.as_calayer().set_contents_scale(scale)
                fl.as_calayer().set_frame_rect(0.0, 0.0, fw, fh)
                let solid_opt = if sw > 0.0 && sh > 0.0 {
                  rounded_rect_cg_path(
                    s.dx - s.spread,
                    s.dy * y_sign - s.spread,
                    sw,
                    sh,
                    sr,
                  )
                } else {
                  None
                }
                match solid_opt {
                  Some(solid) => {
                    fl.as_calayer().set_hidden(false)
                    solid.with_raw(fn(raw) { fl.set_path(Some(raw)) })
                  }
                  None => {
                    fl.as_calayer().set_hidden(true)
                    fl.set_path(None)
                  }
                }
              }
              None => ()
            }
          } else {
            let sl = node.outer_shadow_sublayers[slot]
            sl.set_contents_scale(scale)
            sl.set_frame_rect(0.0, 0.0, fw, fh)
            let path_opt = if sw > 0.0 && sh > 0.0 {
              rounded_rect_cg_path(-s.spread, -s.spread, sw, sh, sr)
            } else {
              None
            }
            match path_opt {
              Some(path) => {
                sl.set_hidden(false)
                path.with_raw(fn(raw) { sl.set_shadow_path(Some(raw)) })
              }
              None => {
                sl.set_hidden(true)
                sl.set_shadow_path(None)
              }
            }
          }
          slot += 1
        }
      } else {
        node.outer_shadow_sublayers.clear()
        node.outer_shadow_shape_layers.clear()
        for i in 0..<n {
          let s = node.shadows_spec[n - 1 - i]
          if s.inset || !s.is_visible() {
            continue
          }
          let sw = fw + s.spread * 2.0
          let sh = fh + s.spread * 2.0
          let sr = if eff_rad > 0.0 {
            (eff_rad + s.spread).max(0.0)
          } else {
            0.0
          }
          let c = @TailwindTokens.RgbaColor::from_u32(s.color)
          if s.blur <= 0.0 {
            let fl = @QuartzCore.CAShapeLayer::layer()
            let fl_base = fl.as_calayer()
            configure_decoration_layer(fl_base, scale)
            fl_base.set_frame_rect(0.0, 0.0, fw, fh)
            let solid_opt = if sw > 0.0 && sh > 0.0 {
              rounded_rect_cg_path(
                s.dx - s.spread,
                s.dy * y_sign - s.spread,
                sw,
                sh,
                sr,
              )
            } else {
              None
            }
            match solid_opt {
              Some(solid) => {
                fl_base.set_hidden(false)
                solid.with_raw(fn(raw) { fl.set_path(Some(raw)) })
              }
              None => {
                fl_base.set_hidden(true)
                fl.set_path(None)
              }
            }
            match rgba_u32_to_cgcolor(s.color) {
              Some(col) =>
                col.with_raw(fn(raw) { fl.set_fill_color(Some(raw)) })
              None => ()
            }
            host.add_sublayer(fl_base)
            node.outer_shadow_sublayers.push(fl_base)
            node.outer_shadow_shape_layers.push(Some(fl))
            continue
          }
          let sl = @QuartzCore.CALayer::layer()
          configure_decoration_layer(sl, scale)
          sl.set_frame_rect(0.0, 0.0, fw, fh)
          sl.set_shadow(
            r=c.r().to_double() / 255.0,
            g=c.g().to_double() / 255.0,
            b=c.b().to_double() / 255.0,
            a=1.0,
            opacity=c.a().to_double() / 255.0,
            offset_x=s.dx,
            offset_y=s.dy * y_sign,
            radius=(s.blur * 0.5).max(0.0),
          )
          let path_opt = if sw > 0.0 && sh > 0.0 {
            rounded_rect_cg_path(-s.spread, -s.spread, sw, sh, sr)
          } else {
            None
          }
          match path_opt {
            Some(path) => {
              sl.set_hidden(false)
              path.with_raw(fn(raw) { sl.set_shadow_path(Some(raw)) })
            }
            None => {
              sl.set_hidden(true)
              sl.set_shadow_path(None)
            }
          }
          host.add_sublayer(sl)
          node.outer_shadow_sublayers.push(sl)
          node.outer_shadow_shape_layers.push(None)
        }
      }
    } else {
      node.outer_shadow_mask_layer = None
      node.outer_shadow_sublayers.clear()
      node.outer_shadow_shape_layers.clear()
      match node.outer_shadow_layer {
        Some(l) => {
          l.remove_from_superlayer()
          node.outer_shadow_layer = None
        }
        None => ()
      }
      clear_appkit_shadow_bg_cover(node)
    }
    if has_inset {
      let host = ensure_shadow_host(
        layer,
        node.inset_shadow_layer,
        -1.0,
        scale,
        can_reuse_inset,
      )
      node.inset_shadow_layer = Some(host)
      host.set_frame_rect(0.0, 0.0, fw, fh)
      host.set_corner_radius(eff_rad)
      host.set_masks_to_bounds(true)
      apply_appkit_corner_curve(host, node.corner_curve, fw~, fh~, eff_rad~)
      let n = node.shadows_spec.length()
      if can_reuse_inset {
        let mut slot = 0
        for i in 0..<n {
          let s = node.shadows_spec[n - 1 - i]
          if !s.inset || !s.is_visible() {
            continue
          }
          let sl = node.inset_shadow_sublayers[slot]
          let ext = shadow_extent(s) + 8.0
          let park = fw + ext * 2.0 + 16.0
          let hw = fw - s.spread * 2.0
          let hh = fh - s.spread * 2.0
          let hr = (eff_rad - s.spread).max(0.0)
          sl.as_calayer().set_contents_scale(scale)
          sl.as_calayer().set_frame_rect(0.0, 0.0, fw, fh)
          match
            knockout_cg_path(
              @CoreFoundation.CGRect::new(
                -ext - park,
                -ext,
                fw + ext * 2.0,
                fh + ext * 2.0,
              ),
              s.spread - park,
              s.spread,
              hw,
              hh,
              hr,
            ) {
            Some(path) => path.with_raw(fn(raw) { sl.set_path(Some(raw)) })
            None => sl.set_path(None)
          }
          sl
          .as_calayer()
          .set_shadow_offset(
            @CoreFoundation.CGSize::new(s.dx + park, s.dy * y_sign),
          )
          slot += 1
        }
      } else {
        node.inset_shadow_sublayers.clear()
        for i in 0..<n {
          let s = node.shadows_spec[n - 1 - i]
          if !s.inset || !s.is_visible() {
            continue
          }
          let ext = shadow_extent(s) + 8.0
          let park = fw + ext * 2.0 + 16.0
          let hw = fw - s.spread * 2.0
          let hh = fh - s.spread * 2.0
          let hr = (eff_rad - s.spread).max(0.0)
          guard knockout_cg_path(
              @CoreFoundation.CGRect::new(
                -ext - park,
                -ext,
                fw + ext * 2.0,
                fh + ext * 2.0,
              ),
              s.spread - park,
              s.spread,
              hw,
              hh,
              hr,
            )
            is Some(path) else {
            continue
          }
          let c = @TailwindTokens.RgbaColor::from_u32(s.color)
          let sl = @QuartzCore.CAShapeLayer::layer()
          configure_decoration_layer(sl.as_calayer(), scale)
          sl.as_calayer().set_frame_rect(0.0, 0.0, fw, fh)
          sl.set_fill_rule(get_ca_fill_rule_even_odd_ns())
          path.with_raw(fn(raw) { sl.set_path(Some(raw)) })
          sl
          .as_calayer()
          .set_shadow(
            r=c.r().to_double() / 255.0,
            g=c.g().to_double() / 255.0,
            b=c.b().to_double() / 255.0,
            a=1.0,
            opacity=c.a().to_double() / 255.0,
            offset_x=s.dx + park,
            offset_y=s.dy * y_sign,
            radius=(s.blur * 0.5).max(0.0),
          )
          host.add_sublayer(sl.as_calayer())
          node.inset_shadow_sublayers.push(sl)
        }
      }
    } else {
      node.inset_shadow_sublayers.clear()
      match node.inset_shadow_layer {
        Some(l) => {
          l.remove_from_superlayer()
          node.inset_shadow_layer = None
        }
        None => ()
      }
    }
    node.shadow_layers_ver = node.shadow_ver
    node.shadow_layers_opaque = node.bg_opaque
  })
}
