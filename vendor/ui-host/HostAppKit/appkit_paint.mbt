///|
/// Multi-layer CSS `background-image` paint (`ViewVisuals.background_paint`):
/// one `CAGradientLayer` per full-box gradient (axial or radial), or a single
/// pattern-filled `CALayer` when the paint repeats (`background-size` tiles,
/// axis-aligned repeating gradients). Layers sit above the node's fill and
/// below its children, first CSS layer on top.

///|
fn clear_appkit_paint(node : AppKitNode) -> Unit {
  if !node.paint_layers.is_empty() {
    @QuartzCore.CATransaction::without_actions(fn() {
      for l in node.paint_layers {
        l.remove_from_superlayer()
      }
    })
    node.paint_layers = []
  }
  node.paint_tiled = false
  match node.paint_scroll_sub {
    Some(sub) => {
      sub.cancel()
      node.paint_scroll_sub = None
    }
    None => ()
  }
}

///|
/// Image box of a `background-attachment: fixed` paint in the node's own
/// (flipped) coordinates: `(top, height)` of the slice of the node that sits
/// in its scroll viewport, the viewport's height tall. `None` outside a scroll
/// view (the paint then covers the node like a normal background).
fn paint_fixed_box(target : @AppKit.NSView) -> (Double, Double)? {
  guard target.is_flipped() && target.enclosing_scroll_view() is Some(sv) else {
    return None
  }
  let clip = sv.content_view().as_nsview()
  let vis = target.convert_rect_from_view(clip.bounds(), view=clip)
  guard vis.size.height > 0.0 else { return None }
  Some((vis.origin.y.max(0.0), vis.size.height))
}

///|
/// Scroll tick for a fixed paint: slide the image box, nothing else changes.
fn reposition_fixed_paint(node : AppKitNode) -> Unit {
  guard !node.paint_tiled && !node.paint_layers.is_empty() else { return }
  let target = surface_target_view(node)
  guard paint_fixed_box(target) is Some((top, vh)) else { return }
  let (fw, _) = node_layout_size(node)
  @QuartzCore.CATransaction::without_actions(fn() {
    for l in node.paint_layers {
      l.set_frame_rect(0.0, top, fw, vh)
    }
  })
}

///|
/// Core Animation compositing filter for a CSS `mix-blend-mode` keyword.
fn paint_blend_filter(blend : String) -> String? {
  match blend {
    "multiply" => Some("multiplyBlendMode")
    "screen" => Some("screenBlendMode")
    "overlay" => Some("overlayBlendMode")
    "darken" => Some("darkenBlendMode")
    "lighten" => Some("lightenBlendMode")
    "color-dodge" => Some("colorDodgeBlendMode")
    "color-burn" => Some("colorBurnBlendMode")
    "hard-light" => Some("hardLightBlendMode")
    "soft-light" => Some("softLightBlendMode")
    "difference" => Some("differenceBlendMode")
    "exclusion" => Some("exclusionBlendMode")
    _ => None
  }
}

///|
fn apply_paint_layer_chrome(
  node : AppKitNode,
  layer : @QuartzCore.CALayer,
  fw : Double,
  fh : Double,
  blend : String,
  top~ : Double = 0.0,
  rounded~ : Bool = true,
) -> Unit {
  // A fixed image box slides inside the node: the node's own clip rounds it.
  let eff_rad = if rounded {
    clamp_appkit_corner_radius(node.corner_radius, fw, fh)
  } else {
    0.0
  }
  layer.set_frame_rect(0.0, top, fw, fh)
  layer.set_corner_radius(eff_rad)
  layer.set_masks_to_bounds(eff_rad > 0.0)
  apply_appkit_corner_curve(layer, node.corner_curve, fw~, fh~, eff_rad~)
  match paint_blend_filter(blend) {
    Some(name) =>
      layer.set_compositing_filter(
        Some(@Foundation.NSString::of(name).as_nsobject()),
      )
    None => layer.set_compositing_filter(None)
  }
}

///|
/// Rasterize one repeat tile at the window's backing scale and install it as
/// the layer's pattern fill.
fn fill_paint_tile(
  layer : @QuartzCore.CALayer,
  paint : @FabricStyle.BackgroundPaint,
  tw : Double,
  th : Double,
  scale : Double,
) -> Unit {
  let pw = (tw * scale).round().to_int()
  let ph = (th * scale).round().to_int()
  if pw <= 0 || ph <= 0 || pw > 1024 || ph > 1024 {
    layer.set_background_color(None)
    return
  }
  let bytes = paint.rasterize(pw, ph, scale~)
  match @CoreGraphics.CGImage::create_rgba8(pw, ph, bytes, premultiplied=true) {
    Some(cg) =>
      cg.with_raw(fn(raw) {
        let img = @AppKit.NSImage::new_with_cg_image(
          raw,
          size=@CoreFoundation.CGSize::new(tw, th),
        )
        let color = @AppKit.NSColor::color_with_pattern_image(img)
        layer.set_background_color(Some(color.cg_color()))
      })
    None => layer.set_background_color(None)
  }
}

///|
fn configure_paint_gradient(
  gl : @QuartzCore.CAGradientLayer,
  spec : @FabricStyle.BackgroundLayer,
  fw : Double,
  fh : Double,
  flipped : Bool,
) -> Unit {
  let colors : Array[(Double, Double, Double, Double)] = []
  let locs : Array[Double] = []
  for s in spec.unit_stops(fw, fh) {
    let (c, f) = s
    colors.push(
      (
        c.r().to_double() / 255.0,
        c.g().to_double() / 255.0,
        c.b().to_double() / 255.0,
        c.a().to_double() / 255.0,
      ),
    )
    locs.push(f.max(0.0).min(1.0))
  }
  gl.set_colors_rgba(colors[:])
  gl.set_location_stops(locs[:])
  let unit_y = fn(y : Double) -> Double {
    if flipped {
      y / fh
    } else {
      1.0 - y / fh
    }
  }
  match spec.kind {
    Linear(deg) => {
      gl.set_type("axial")
      let a = deg * 3.141592653589793 / 180.0
      let half = spec.line_length(fw, fh) * 0.5
      let dx = @math.sin(a) * half
      let dy = -@math.cos(a) * half
      gl.set_start_point(
        @CoreFoundation.CGPoint::new(
          (fw * 0.5 - dx) / fw,
          unit_y(fh * 0.5 - dy),
        ),
      )
      gl.set_end_point(
        @CoreFoundation.CGPoint::new(
          (fw * 0.5 + dx) / fw,
          unit_y(fh * 0.5 + dy),
        ),
      )
    }
    Radial(_, _, _, _) => {
      gl.set_type("radial")
      let (cx, cy, rx, ry) = spec.radial_geometry(fw, fh)
      gl.set_start_point(@CoreFoundation.CGPoint::new(cx / fw, unit_y(cy)))
      gl.set_end_point(
        @CoreFoundation.CGPoint::new((cx + rx) / fw, unit_y(cy + ry)),
      )
    }
  }
}

///|
/// Bring the node's paint layers in line with `node.paint_spec` and its
/// current layout size. `rebuild` drops cached layers (the spec changed);
/// otherwise only geometry is refreshed.
fn sync_appkit_paint(node : AppKitNode, rebuild~ : Bool = false) -> Unit {
  guard node.paint_spec is Some(paint) else {
    if !node.paint_layers.is_empty() {
      clear_appkit_paint(node)
    }
    return
  }
  let target = surface_target_view(node)
  let (fw, fh) = node_layout_size(node)
  guard node.kind != Spacer &&
    fw > 0.0 &&
    fh > 0.0 &&
    target.ensure_layer() is Some(parent) else {
    clear_appkit_paint(node)
    return
  }
  let scale = node_effective_scale(node, target)
  @QuartzCore.CATransaction::without_actions(fn() {
    match paint.tile_size() {
      Some((tw, th)) => {
        if rebuild || !node.paint_tiled || node.paint_layers.length() != 1 {
          clear_appkit_paint(node)
          let l = @QuartzCore.CALayer::layer()
          configure_decoration_layer(l, scale)
          l.set_z_position(-0.5)
          fill_paint_tile(l, paint, tw, th, scale)
          parent.add_sublayer(l)
          node.paint_layers = [l]
          node.paint_tiled = true
        }
        let l = node.paint_layers[0]
        l.set_contents_scale(scale)
        if l.superlayer() != Some(parent) {
          parent.add_sublayer(l)
        }
        apply_paint_layer_chrome(node, l, fw, fh, paint.blend)
      }
      None => {
        let n = paint.layers.length()
        if rebuild || node.paint_tiled || node.paint_layers.length() != n {
          clear_appkit_paint(node)
          let made : Array[@QuartzCore.CALayer] = []
          for _ in 0..<n {
            let l = @QuartzCore.CAGradientLayer::layer().as_calayer()
            configure_decoration_layer(l, scale)
            l.set_z_position(-0.5)
            made.push(l)
          }
          // Sublayers paint in insertion order: the last CSS layer goes first.
          for i in 0..<n {
            parent.add_sublayer(made[n - 1 - i])
          }
          node.paint_layers = made
        }
        let flipped = target.is_flipped()
        // background-attachment: fixed -> the image box is the viewport-high
        // slice of the node, kept in place by a scroll subscription.
        let fixed_box = if paint.fixed { paint_fixed_box(target) } else { None }
        let (top, fh) = fixed_box.unwrap_or((0.0, fh))
        match
          (fixed_box, node.paint_scroll_sub, target.enclosing_scroll_view()) {
          (Some(_), None, Some(sv)) =>
            node.paint_scroll_sub = Some(
              sv.on_did_scroll(fn(_) { reposition_fixed_paint(node) }),
            )
          _ => ()
        }
        for i in 0..<n {
          let l = node.paint_layers[i]
          l.set_contents_scale(scale)
          if l.superlayer() != Some(parent) {
            parent.add_sublayer(l)
          }
          apply_paint_layer_chrome(
            node,
            l,
            fw,
            fh,
            paint.blend,
            top~,
            rounded=fixed_box is None,
          )
          let spec = paint.layers[i]
          // A full-box CAGradientLayer cannot repeat.
          l.set_hidden(spec.repeating)
          if !spec.repeating {
            configure_paint_gradient(
              @QuartzCore.CAGradientLayer::from_object(l.as_object()),
              spec,
              fw,
              fh,
              flipped,
            )
          }
        }
      }
    }
  })
}
