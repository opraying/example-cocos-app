///|
/// Whitebox parity tests for the Fabric hot paths optimized in this package:
/// `visual_patch_to_view_props` (locals + single record build) and
/// `ElementDeliveryRouter::register_node` (O(1) mount-order membership).

///|
/// Verbatim copy of the pre-optimization `visual_patch_to_view_props`
/// (`{ ..out, field }` per emitted property), used as the parity oracle.
fn ref_visual_patch_to_view_props(
  prev : @FabricStyle.NodeVisuals?,
  next : @FabricStyle.NodeVisuals,
  patch : @FabricStyle.VisualPatch,
) -> (ViewPropsPatch, Bool) {
  let zero_rgba : ColorRGBA = { r: 0.0, g: 0.0, b: 0.0, a: 0.0, }
  let mut out = ViewPropsPatch::empty()
  let mut changed = false
  match patch.background {
    Set(bg) =>
      if bg.a() > 0 || prev is Some(_) {
        out = { ..out, background: Some(rgba_to_color_rgba(bg)), }
        changed = true
      }
    Keep => ()
  }
  match patch.border_sides {
    Set(Some(bs)) => {
      let max_w = bs.top_width
        .max(bs.right_width)
        .max(bs.bottom_width)
        .max(bs.left_width)
      out = {
        ..out,
        border_width: Some(max_w),
        border_color: Some(rgba_u32_to_color_rgba(bs.top_color)),
        border_widths: Some(
          (bs.top_width, bs.right_width, bs.bottom_width, bs.left_width),
        ),
        border_colors: Some(
          (
            rgba_u32_to_color_rgba(bs.top_color),
            rgba_u32_to_color_rgba(bs.right_color),
            rgba_u32_to_color_rgba(bs.bottom_color),
            rgba_u32_to_color_rgba(bs.left_color),
          ),
        ),
        border_style: Some(border_line_code(bs.style)),
      }
      changed = true
    }
    Set(None) =>
      match prev {
        Some(p) if p.view.border_sides is Some(_) => {
          out = {
            ..out,
            border_width: Some(0.0),
            border_color: Some(zero_rgba),
            border_widths: Some((0.0, 0.0, 0.0, 0.0)),
            border_colors: Some((zero_rgba, zero_rgba, zero_rgba, zero_rgba)),
            border_style: Some(0),
          }
          changed = true
        }
        _ => ()
      }
    Keep => ()
  }
  match patch.corner_radii {
    Set(Some(cr)) => {
      let max_r = cr.tl.max(cr.tr).max(cr.br).max(cr.bl)
      out = {
        ..out,
        corner_radius: Some(max_r),
        corner_radii: Some((cr.tl, cr.tr, cr.br, cr.bl)),
        corner_continuous: Some(
          cr.curve == @TailwindTokens.CornerCurve::Continuous,
        ),
      }
      changed = true
    }
    Set(None) =>
      match prev {
        Some(p) if p.view.corner_radii is Some(_) => {
          out = {
            ..out,
            corner_radius: Some(0.0),
            corner_radii: Some((0.0, 0.0, 0.0, 0.0)),
            corner_continuous: Some(false),
          }
          changed = true
        }
        _ => ()
      }
    Keep => ()
  }
  let shadows_or_outline_dirty = match (patch.shadows, patch.outline) {
    (Keep, Keep) => false
    _ => true
  }
  if shadows_or_outline_dirty {
    let mut emitted_ring = false
    let mut emitted_shadow = false
    for sh in next.view.shadows {
      if !emitted_ring &&
        sh.dx == 0.0 &&
        sh.dy == 0.0 &&
        sh.blur == 0.0 &&
        sh.spread > 0.0 {
        out = {
          ..out,
          ring: Some(
            (
              sh.spread,
              0.0,
              rgba_u32_to_color_rgba(sh.color),
              { r: 1.0, g: 1.0, b: 1.0, a: 1.0, },
              sh.inset,
            ),
          ),
        }
        emitted_ring = true
        changed = true
      } else if !emitted_shadow {
        out = {
          ..out,
          shadow: Some(
            (
              sh.dx,
              sh.dy,
              sh.blur,
              sh.spread,
              rgba_u32_to_color_rgba(sh.color),
              sh.inset,
            ),
          ),
        }
        emitted_shadow = true
        changed = true
      }
    }
    match next.view.outline {
      Some(ol) if ol.is_visible() => {
        out = {
          ..out,
          ring: Some(
            (
              ol.width,
              ol.offset,
              rgba_u32_to_color_rgba(ol.color),
              { r: 1.0, g: 1.0, b: 1.0, a: 1.0, },
              false,
            ),
          ),
        }
        emitted_ring = true
        changed = true
      }
      _ => ()
    }
    if !emitted_shadow {
      match prev {
        Some(p) if !p.view.shadows.is_empty() => {
          out = { ..out, shadow: Some((0.0, 0.0, 0.0, 0.0, zero_rgba, false)), }
          changed = true
        }
        _ => ()
      }
    }
    if !emitted_ring {
      match prev {
        Some(p) if p.view.outline is Some(_) || !p.view.shadows.is_empty() => {
          out = { ..out, ring: Some((0.0, 0.0, zero_rgba, zero_rgba, false)), }
          changed = true
        }
        _ => ()
      }
    }
  }
  match patch.gradient {
    Set(Some(g)) if g.stops.length() >= 2 => {
      let (gtype, gdir) = match g.kind {
        Linear(deg) | LinearIn(deg, _) => (1, 256 + deg.round().to_int())
        Radial | RadialCustom(_) => (2, 0)
        Conic => (3, 256)
        ConicFrom(deg, _) => (3, 256 + deg.round().to_int())
      }
      let from_c = rgba_u32_to_color_rgba(g.stops[0].color)
      let to_c = rgba_u32_to_color_rgba(g.stops[g.stops.length() - 1].color)
      let (via_opt, via_pos) = if g.stops.length() >= 3 {
        (Some(rgba_u32_to_color_rgba(g.stops[1].color)), g.stops[1].position)
      } else {
        (None, 0.5)
      }
      out = {
        ..out,
        gradient: Some((gtype, gdir, from_c, via_opt, via_pos, to_c)),
      }
      changed = true
    }
    Set(_) =>
      match prev {
        Some(p) if p.view.gradient is Some(_) => {
          out = {
            ..out,
            gradient: Some((0, 0, zero_rgba, None, 0.5, zero_rgba)),
          }
          changed = true
        }
        _ => ()
      }
    Keep => ()
  }
  match patch.backdrop_filter {
    Set(Some(f)) =>
      match f.blur_px {
        Some(blur) if blur > 0.0 => {
          out = { ..out, backdrop_blur: Some(blur), }
          changed = true
        }
        _ =>
          match prev {
            Some(p) =>
              match p.view.backdrop_filter {
                Some(pf) if pf.blur_px is Some(_) => {
                  out = { ..out, backdrop_blur: Some(0.0), }
                  changed = true
                }
                _ => ()
              }
            None => ()
          }
      }
    Set(None) =>
      match prev {
        Some(p) =>
          match p.view.backdrop_filter {
            Some(pf) if pf.blur_px is Some(_) => {
              out = { ..out, backdrop_blur: Some(0.0), }
              changed = true
            }
            _ => ()
          }
        None => ()
      }
    Keep => ()
  }
  match patch.clips {
    Set(c) =>
      if c || prev is Some(_) {
        out = { ..out, clips: Some(c), }
        changed = true
      }
    Keep => ()
  }
  match patch.hidden {
    Set(h) =>
      if h || prev is Some(_) {
        out = { ..out, hidden: Some(h), }
        changed = true
      }
    Keep => ()
  }
  match patch.cursor {
    Set(Some(cur)) => {
      out = { ..out, cursor: Some(cur.to_code()), }
      changed = true
    }
    Set(None) =>
      match prev {
        Some(p) if p.view.cursor is Some(_) => {
          out = { ..out, cursor: Some(0), }
          changed = true
        }
        _ => ()
      }
    Keep => ()
  }
  match patch.pointer_events {
    Set(Some(mode)) => {
      out = { ..out, pointer_events: Some(mode), }
      changed = true
    }
    Set(None) =>
      match prev {
        Some(p) if p.view.pointer_events is Some(_) => {
          out = { ..out, pointer_events: Some(Auto), }
          changed = true
        }
        _ => ()
      }
    Keep => ()
  }
  match patch.user_select {
    Set(Default) =>
      match prev {
        Some(p) if p.view.user_select != Default => {
          out = { ..out, user_select: Some(Default), }
          changed = true
        }
        _ => ()
      }
    Set(mode) => {
      out = { ..out, user_select: Some(mode), }
      changed = true
    }
    Keep => ()
  }
  match patch.scroll {
    Set(spec) =>
      if spec.is_specified() {
        out = { ..out, scroll: Some(spec), }
        changed = true
      } else {
        match prev {
          Some(p) if p.view.scroll.is_specified() => {
            out = { ..out, scroll: Some(spec), }
            changed = true
          }
          _ => ()
        }
      }
    Keep => ()
  }
  match patch.touch_action {
    Set(spec) =>
      if spec.is_specified() {
        out = { ..out, touch_action: Some(spec), }
        changed = true
      } else {
        match prev {
          Some(p) if p.view.touch_action.is_specified() => {
            out = { ..out, touch_action: Some(spec), }
            changed = true
          }
          _ => ()
        }
      }
    Keep => ()
  }
  match patch.tab_index {
    Set(Some(ti)) => {
      out = { ..out, focusable: Some(pack_focusable_patch(true, ti)), }
      changed = true
    }
    Set(None) =>
      match prev {
        Some(p) if p.view.tab_index is Some(_) => {
          out = { ..out, focusable: Some(0), }
          changed = true
        }
        _ => ()
      }
    Keep => ()
  }
  match patch.text_color {
    Set(tc) =>
      if next.text.color_explicit || prev is Some(_) {
        out = { ..out, text_color: Some(rgba_to_color_rgba(tc)), }
        changed = true
      }
    Keep => ()
  }
  match patch.font_size {
    Set(fs) =>
      if prev is Some(_) || fs != 14.0 {
        out = { ..out, font_size: Some(fs), }
        changed = true
      }
    Keep => ()
  }
  match patch.font_weight {
    Set(fw) =>
      if prev is Some(_) || fw != 400 {
        out = { ..out, font_weight: Some(fw), }
        changed = true
      }
    Keep => ()
  }
  match patch.font_family {
    Set(Some(ff)) => {
      out = { ..out, font_family: Some(ff), }
      changed = true
    }
    Set(None) =>
      match prev {
        Some(p) if p.text.font_family is Some(_) => {
          out = { ..out, font_family: Some(""), }
          changed = true
        }
        _ => ()
      }
    Keep => ()
  }
  match patch.italic {
    Set(it) =>
      if it || prev is Some(_) {
        out = { ..out, italic: Some(it), }
        changed = true
      }
    Keep => ()
  }
  match patch.line_height {
    Set(lh) =>
      if lh > 0.0 || prev is Some(_) {
        out = { ..out, line_height: Some(lh), }
        changed = true
      }
    Keep => ()
  }
  match patch.letter_spacing {
    Set(ls) =>
      if ls != 0.0 || prev is Some(_) {
        out = { ..out, letter_spacing: Some(ls), }
        changed = true
      }
    Keep => ()
  }
  match patch.text_align {
    Set(ta) =>
      if ta != 0 || prev is Some(_) {
        out = { ..out, text_align: Some(ta), }
        changed = true
      }
    Keep => ()
  }
  match patch.max_lines {
    Set(ml) =>
      if ml != 0 || prev is Some(_) {
        out = { ..out, max_lines: Some(ml), }
        changed = true
      }
    Keep => ()
  }
  match patch.text_decoration {
    Set(td) =>
      if td != 0 || prev is Some(_) {
        out = { ..out, text_decoration: Some(td), }
        changed = true
      }
    Keep => ()
  }
  match patch.placeholder_color {
    Set(Some(pc)) => {
      out = { ..out, placeholder_color: Some(rgba_to_color_rgba(pc)), }
      changed = true
    }
    Set(None) =>
      match prev {
        Some(p) if p.text.placeholder_color is Some(_) => {
          out = { ..out, placeholder_color: Some(zero_rgba), }
          changed = true
        }
        _ => ()
      }
    Keep => ()
  }
  match patch.system {
    Set(Some(sys)) => {
      let bezel_code : Int32? = match sys.kind {
        Button(b) => Some(system_bezel_code(b))
        _ => None
      }
      out = {
        ..out,
        background: Some(zero_rgba),
        border_width: Some(0.0),
        border_widths: Some((0.0, 0.0, 0.0, 0.0)),
        shadow: Some((0.0, 0.0, 0.0, 0.0, zero_rgba, false)),
        native_bezel: bezel_code,
        native_control_size: Some(control_size_code(sys.control_size)),
        native_tint: sys.tint_color.map(rgba_to_color_rgba),
      }
      changed = true
    }
    _ => ()
  }
  (out, changed)
}

///|
let bridge_palette : Array[String] = [
  "", "bg-blue-500", "bg-blue-500 border border-red-500 rounded-lg", "border-2 border-t-4 border-dashed border-green-500 rounded-t-lg rounded-b-none",
  "shadow-md ring-2 ring-blue-500", "shadow-lg", "ring-1 ring-inset ring-gray-300",
  "outline outline-2 outline-offset-2 outline-red-500", "bg-gradient-to-r from-pink-500 via-red-500 to-yellow-500",
  "bg-linear-45 from-blue-500 to-green-500", "bg-radial from-white to-black", "backdrop-blur-md bg-white/50",
  "overflow-hidden hidden", "cursor-pointer select-none pointer-events-none", "cursor-text select-text pointer-events-auto touch-pan-y",
  "overflow-y-auto snap-y snap-mandatory scroll-smooth overscroll-contain", "tab-index-0",
  "text-red-500 text-lg font-bold italic leading-7 tracking-wide text-center line-clamp-2 underline uppercase",
  "text-sm font-medium text-gray-900 truncate", "placeholder:text-gray-400 font-mono",
  "opacity-50 rotate-45 scale-110 translate-x-2", "appearance-auto bg-blue-500 text-white",
  "appearance-auto accent-pink-500 text-xs",
]

///|
fn bridge_visuals() -> Array[@FabricStyle.NodeVisuals] {
  let engine = @FabricStyle.StyleEngine::new()
  let out : Array[@FabricStyle.NodeVisuals] = []
  for cls in bridge_palette {
    out.push(engine.resolve(class_str=cls).visuals)
    out.push(engine.resolve(class_str=cls, states=2U).visuals)
  }
  out.push(
    engine.resolve(
      class_str="text-sm",
      default_chrome=System(@FabricStyle.SystemChromeSpec::new(Switch)),
    ).visuals,
  )
  out.push(
    engine.resolve(
      class_str="bg-red-500",
      default_chrome=System(
        @FabricStyle.SystemChromeSpec::new(
          Button(AccentPush),
          control_size=Small,
        ),
      ),
    ).visuals,
  )
  out.push(
    engine.resolve(
      class_str="bg-white/40 rounded-xl",
      default_chrome=System(@FabricStyle.SystemChromeSpec::new(GlassSurface)),
    ).visuals,
  )
  // A NaN-bearing visual (never equal to itself) must keep forwarding.
  let nan = 0.0 / 0.0
  let base = @FabricStyle.NodeVisuals::default()
  out.push({
    ..base,
    view: { ..base.view, opacity: nan, },
    text: { ..base.text, font_size: nan, line_height: nan, },
  })
  out
}

///|
test "parity: visual_patch_to_view_props matches the reference over every prev/next pair" {
  let vis = bridge_visuals()
  let mut cases = 0
  let mut emitted = 0
  for next in vis {
    let prevs : Array[@FabricStyle.NodeVisuals?] = [None]
    for p in vis {
      prevs.push(Some(p))
    }
    for prev in prevs {
      let (patch, _) = @FabricStyle.diff_visuals(prev, next)
      let got = visual_patch_to_view_props(prev, next, patch)
      let want = ref_visual_patch_to_view_props(prev, next, patch)
      // Rendered comparison so NaN-carrying fields compare as equal text.
      assert_eq(@debug.to_string(got), @debug.to_string(want))
      cases += 1
      if got.1 {
        emitted += 1
      }
    }
  }
  assert_true(cases > 2000)
  assert_true(emitted > 1000)
}

///|
test "parity: register_node keeps mount_order unique and in first-mount order" {
  let r = ElementDeliveryRouter::new()
  r.register_node(5, 1, View)
  r.register_node(3, 1, Input)
  r.register_node(5, 2, Input) // re-register: record replaced, order kept
  r.register_node(7, 1, View)
  assert_eq(r.mount_order, [5, 3, 7])
  assert_eq(r.focus_nodes.length(), 3)
  match r.focus_nodes.get(5) {
    Some(rec) => {
      assert_eq(rec.parent, 2)
      assert_true(rec.focusable)
    }
    None => fail("missing node 5")
  }
  r.remove_node(5)
  assert_eq(r.mount_order, [3, 7])
  r.register_node(5, 1, View) // re-added after removal: appended
  assert_eq(r.mount_order, [3, 7, 5])
  r.register_node(3, 1, Input)
  assert_eq(r.mount_order, [3, 7, 5])
  // Large mount: no duplicates, insertion order preserved.
  let big = ElementDeliveryRouter::new()
  for i in 0..<1500 {
    big.register_node(i % 1000, 0, View)
  }
  assert_eq(big.mount_order.length(), 1000)
  for i in 0..<1000 {
    assert_eq(big.mount_order[i], i)
  }
}
