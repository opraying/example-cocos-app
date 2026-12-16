///|
/// Finalization pass for `StyleEngine::resolve`: applies base patch, Tailwind resolved
/// visuals/typography, state patches, inline patch, dual-mode `ChromeMode` projection,
/// and Taffy layout lowering.

///|
#inline(never)
fn finalize_resolved_style(
  design : @TailwindTokens.DesignSystemSpec,
  corner_curve : @TailwindTokens.CornerCurve,
  resolved : @Tailwind.ResolvedStyle,
  class_props : @Tailwind.ClassProps,
  interactivity : InteractivityResolved,
  user_entry : ParsedClassEntry,
  base_entry : ParsedClassEntry?,
  effective_base_patch : StylePatch?,
  inline_patch : StylePatch?,
  state_patches : ArrayView[(UInt32, StylePatch)],
  inherited : InheritedContext,
  effective_states : UInt32,
  disabled : Bool,
  default_chrome : ChromeMode,
  chrome_override : ChromeMode?,
  default_row : Bool,
  default_align_center : Bool,
  parent_space_x : Double?,
  parent_space_y : Double?,
  deps : UInt32,
) -> ResolvedNodeStyle {
  // Build ViewVisuals and TextVisuals starting from InheritedContext -> base_patch -> Tailwind -> state_patches -> inline_patch.
  let view = ViewVisualsBuf::default()
  let text = TextVisualsBuf::from_inherited(inherited)
  let mut own_mask = 0
  // 1. Lowest-priority base_patch (masked by any inline_patch `Unset`).
  if effective_base_patch is Some(bp) {
    apply_visual_patch_into(view, text, bp, None, None)
    own_mask = apply_patch_own_text_mask(own_mask, bp, 0)
  }
  // 2. Tailwind resolved visuals.
  if resolved.background_color.a() > 0 {
    view.background = resolved.background_color
  }
  match resolved.border_sides {
    Some(bs) => view.border_sides = Some(bs)
    None =>
      if resolved.border_width > 0.0 {
        view.border_sides = Some(
          @TailwindTokens.BorderSides::uniform(
            resolved.border_width,
            resolved.border_color.to_u32(),
          ),
        )
      }
  }
  match resolved.corner_radii {
    Some(cr) => view.corner_radii = Some(cr)
    None =>
      if resolved.border_radius > 0.0 {
        view.corner_radii = Some(
          @TailwindTokens.CornerRadiiSpec::all(
            resolved.border_radius,
            curve=corner_curve,
          ),
        )
      }
  }
  match resolved.outline {
    Some(o) => view.outline = Some(o)
    None =>
      if resolved.outline_width > 0.0 {
        view.outline = Some({
          width: resolved.outline_width,
          offset: resolved.outline_offset,
          color: resolved.outline_color.to_u32(),
          style: @TailwindTokens.BorderLineStyle::Solid,
        })
      }
  }
  if !resolved.box_shadows.is_empty() {
    view.shadows = resolved.box_shadows
    // `[--tw-shadow-color:var(--color-primary-edge)]`: CSS recolors every
    // outer layer of the element's own shadow (`var(--tw-shadow-color, …)`).
    // Resolved here, against the live appearance, so dark-only edge tokens
    // (e.g. Pixel's neon clash) match the Web.
    match resolved.custom_props.get("--tw-shadow-color") {
      Some(raw) =>
        match
          resolve_css_paint_color(
            raw,
            design,
            dark=inherited.dark,
            current=text.color,
          ) {
          Some(c) => {
            let u = c.to_u32()
            view.shadows = resolved.box_shadows.map(fn(l) {
              if l.inset {
                l
              } else {
                { ..l, color: u, token: "", }
              }
            })
          }
          None => ()
        }
      None => ()
    }
  }
  if resolved.gradient is Some(g) {
    view.gradient = Some(g)
  }
  if resolved.filter is Some(f) {
    view.filter = Some(f)
  }
  match resolved.backdrop_filter {
    Some(f) => view.backdrop_filter = Some(f)
    None =>
      if resolved.backdrop_blur is Some(blur) {
        let f = @TailwindTokens.FilterSpec::default()
        f.blur_px = Some(blur)
        view.backdrop_filter = Some(f)
      }
  }
  if resolved.opacity != 1.0 {
    view.opacity = resolved.opacity
  }
  // Arbitrary paint properties tailwind keeps raw: multi-layer
  // `background-image` (+ size / blend) and `[opacity:var(--token)]`.
  if !resolved.custom_props.is_empty() {
    if resolved.custom_props.get("background-image") is Some(img) {
      view.background_paint = parse_background_paint(
        img,
        design,
        size=resolved.custom_props.get("background-size").unwrap_or("auto"),
        blend=match resolved.custom_props.get("mix-blend-mode") {
          Some(b) => b
          None => resolved.mix_blend_mode.unwrap_or("normal")
        },
        attachment=resolved.custom_props
          .get("background-attachment")
          .unwrap_or("scroll"),
        dark=inherited.dark,
        current_color=text.color,
      )
    }
    if resolved.custom_props.get("opacity") is Some(op) {
      let v : Double? = Some(
        @string.parse_double(resolve_css_var_value(op, design)),
      ) catch {
        _ => None
      }
      if v is Some(x) {
        view.opacity = x.max(0.0).min(1.0)
      }
    }
  }
  if !resolved.transforms.is_empty() {
    view.transform = extract_transform_2d(resolved.transforms)
    view.transform_ops = resolved.transforms.copy()
  }
  if resolved.transform_origin is Some(orig) {
    view.transform_origin = Some(orig)
  }
  if resolved.overflow_hidden ||
    resolved.overflow_x == Some(@TailwindTokens.OverflowMode::Hidden) ||
    resolved.overflow_x == Some(@TailwindTokens.OverflowMode::Clip) ||
    resolved.overflow_y == Some(@TailwindTokens.OverflowMode::Hidden) ||
    resolved.overflow_y == Some(@TailwindTokens.OverflowMode::Clip) {
    view.clips = true
  }
  if resolved.hidden {
    view.hidden = true
  }
  apply_interactivity_into_view(view, interactivity)
  // Typography from Tailwind.
  if resolved.text_color is Some(tc) {
    text.color = tc
    text.color_explicit = true
  }
  if resolved.font_size is Some(fs) {
    text.font_size = fs
  }
  if resolved.font_weight is Some(fw) {
    text.font_weight = fw
  }
  if resolved.font_family is Some(ff) {
    text.font_family = Some(ff)
  }
  if resolved.italic is Some(it) {
    text.italic = it
  }
  // Unitless line-heights (`leading-tight`, the ratio paired with `text-*`)
  // inherit as a ratio and rescale with the descendant's own font-size; lengths
  // (`leading-6`, `leading-[20px]`, em) inherit as the computed value.
  let mut lh_ratio = inherited.line_height_ratio
  match
    resolved.resolved_line_height_points(fallback_font_size=text.font_size) {
    Some(lh) => {
      text.line_height = lh
      lh_ratio = match resolved.line_height {
        Some(m) if resolved.line_height_points is None &&
          resolved.line_height_em is None => m
        _ => 0.0
      }
    }
    None => if lh_ratio > 0.0 { text.line_height = lh_ratio * text.font_size }
  }
  if resolved.resolved_letter_spacing_points(fallback_font_size=text.font_size)
    is Some(ls) {
    text.letter_spacing = ls
  }
  if resolved.text_align is Some(ta) {
    text.text_align = tw_text_align_code(ta)
  }
  match resolved.number_of_lines {
    Some(ml) => text.max_lines = ml
    None => if resolved.truncate { text.max_lines = 1 }
  }
  if resolved.text_decoration is Some(td) {
    text.text_decoration = tw_text_decoration_code(td)
  }
  if resolved.text_transform is Some(tt) {
    text.text_transform = tw_text_transform_code(tt)
  }
  if resolved.text_shadow is Some(raw) {
    text.text_shadows = parse_text_shadows(
      raw,
      design,
      dark=inherited.dark,
      font_size=text.font_size,
      current_color=text.color,
    )
  }
  own_mask = own_mask | resolved.own_text_mask
  // 3. Typed state patches (`hover`, `active`, `focus`, `disabled`, `window_inactive`).
  let need_pre_state = !state_patches.is_empty() || inline_patch is Some(_)
  let pre_state_view = if need_pre_state { Some(view.to_view()) } else { None }
  let pre_state_text = if need_pre_state { Some(text.to_text()) } else { None }
  let pre_state_own_mask = own_mask
  let full_states = effective_states |
    (if inherited.window_active { 0U } else { STATE_WINDOW_INACTIVE })
  for sp in state_patches {
    if (full_states & sp.0) == sp.0 {
      apply_visual_patch_into(view, text, sp.1, pre_state_view, pre_state_text)
      own_mask = apply_patch_own_text_mask(own_mask, sp.1, pre_state_own_mask)
    }
  }
  // 4. Highest-priority inline overrides.
  let mut explicit_tint : @TailwindTokens.RgbaColor? = None
  let mut explicit_control_size : ControlSize? = None
  if effective_base_patch is Some(bp) {
    if bp.tint_color is Override(c) {
      explicit_tint = Some(c)
    }
    if bp.control_size is Override(cs) {
      explicit_control_size = Some(cs)
    }
  }
  if inline_patch is Some(ip) {
    apply_visual_patch_into(view, text, ip, pre_state_view, pre_state_text)
    own_mask = apply_patch_own_text_mask(own_mask, ip, pre_state_own_mask)
    match ip.tint_color {
      Override(c) => explicit_tint = Some(c)
      Unset => explicit_tint = None
      Unchanged => ()
    }
    match ip.control_size {
      Override(cs) => explicit_control_size = Some(cs)
      Unset => explicit_control_size = None
      Unchanged => ()
    }
  }
  // 5. Dual-mode ChromeMode resolution (`Styled` vs `System`).
  let appearance_hint = if user_entry.appearance_hint != 0 {
    user_entry.appearance_hint
  } else {
    match resolved.appearance {
      Some("none") => 1
      Some("auto") => 2
      _ => 0
    }
  }
  let (default_is_system, default_spec) = match default_chrome {
    System(s) => (true, Some(s))
    Styled => (false, None)
  }
  let (has_override, override_system, override_spec) = match chrome_override {
    Some(System(s)) => (true, true, Some(s))
    Some(Styled) => (true, false, None)
    None => (false, false, None)
  }
  let chrome_decision = @FabricKernel.style_chrome_decision(
    appearance_hint, default_is_system, has_override, override_system,
  )
  let chrome_mode = if chrome_decision == 1 {
    match override_spec {
      Some(s) => ChromeMode::System(s)
      None =>
        match default_spec {
          Some(s) => ChromeMode::System(s)
          None => ChromeMode::System(SystemChromeSpec::new(Button(Push)))
        }
    }
  } else {
    ChromeMode::Styled
  }
  let resolved_height_px : Double? = match inline_patch {
    Some(ip) =>
      match ip.height {
        Override(Points(h)) => Some(h)
        _ =>
          match resolved.height {
            Some(Points(h)) => Some(h)
            _ => None
          }
      }
    None =>
      match resolved.height {
        Some(Points(h)) => Some(h)
        _ => None
      }
  }
  let final_text = text.to_text()
  if final_text.color_explicit {
    own_mask = own_mask | OWN_TEXT_COLOR
  }
  let (system_opt, uses_intrinsic_measure) = match chrome_mode {
    Styled => (None, false)
    System(spec) => {
      let sys = resolve_system_chrome(
        spec,
        resolved_height_px,
        if view.background.a() > 0 {
          Some(view.background)
        } else {
          None
        },
        resolved.accent_color,
        final_text,
        disabled,
        inherited.window_active,
        explicit_tint?,
        explicit_control_size?,
      )
      // Suppress conflicting outer box decorations for OS system controls (except GlassSurface).
      if !(spec.kind is GlassSurface) {
        view.background = @TailwindTokens.RgbaColor::transparent()
        view.border_sides = None
        view.shadows = empty_shadows
        view.gradient = None
        view.background_paint = None
        view.outline = None
      }
      (Some(sys), true)
    }
  }
  let final_view = view.to_view()
  // Compute child InheritedContext (propagating typography + `--*` CSS custom props).
  let mut has_css_vars = false
  for k, _ in resolved.custom_props {
    if k.has_prefix("--") {
      has_css_vars = true
      break
    }
  }
  let next_custom_props = if !has_css_vars {
    inherited.custom_props
  } else {
    let merged : Map[String, String] = Map([])
    inherited.custom_props.each(fn(k, v) { merged[k] = v })
    resolved.custom_props.each(fn(k, v) {
      if k.has_prefix("--") {
        merged[k] = v
      }
    })
    merged
  }
  let child_inherited : InheritedContext = {
    ..inherited,
    text_color: final_text.color,
    font_size: final_text.font_size,
    font_weight: final_text.font_weight,
    font_family: final_text.font_family,
    italic: final_text.italic,
    line_height: final_text.line_height,
    line_height_ratio: lh_ratio,
    letter_spacing: final_text.letter_spacing,
    text_align: final_text.text_align,
    text_transform: final_text.text_transform,
    custom_props: next_custom_props,
  }
  let layout = to_taffy_style_premasked(
    resolved,
    effective_base_patch,
    inline_patch,
    default_row~,
    default_align_center~,
    rtl=inherited.rtl,
    viewport_w=inherited.viewport_w,
    viewport_h=inherited.viewport_h,
    parent_space_x?,
    parent_space_y?,
    safe_area=inherited.safe_area,
  )
  let base_transition_layout = match base_entry {
    Some(be) => be.has_transition_layout
    None => false
  }
  let transition_layout = user_entry.has_transition_layout ||
    base_transition_layout ||
    resolved.transition_property == Some("layout")
  let visuals : NodeVisuals = {
    chrome_mode,
    view: final_view,
    text: final_text,
    rare: RareVisualBox::from_view(final_view),
    system: system_opt,
    transition: resolved.transition,
    transition_property: resolved.transition_property,
    transition_timing: resolved.transition_timing,
    animation: resolved.animation,
    transition_layout,
    uses_intrinsic_measure,
  }
  let mut tracked = user_entry.compiled.tracked_states
  match base_entry {
    Some(be) => tracked = tracked | be.compiled.tracked_states
    None => ()
  }
  for sp in state_patches {
    tracked = tracked | sp.0
  }
  let base_has_inactive = match base_entry {
    Some(be) => be.has_window_inactive
    None => false
  }
  {
    layout,
    visuals,
    child_inherited,
    class_props,
    tracked_states: tracked,
    deps,
    has_window_inactive: user_entry.has_window_inactive || base_has_inactive,
    own_text_mask: own_mask,
  }
}
