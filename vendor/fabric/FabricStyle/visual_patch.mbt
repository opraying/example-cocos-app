///|
/// Visual patch helpers, `PropOverride::Unset` masking, and `SystemChromeSpec` projection.

///|
fn[T] mask_override(
  base : PropOverride[T],
  inline_val : PropOverride[T],
) -> PropOverride[T] {
  match inline_val {
    Unset => Unchanged
    _ => base
  }
}

///|
fn[T] prop_is_unset(p : PropOverride[T]) -> Bool {
  p is Unset
}

///|
fn StylePatch::has_any_unset(self : StylePatch) -> Bool {
  prop_is_unset(self.width) ||
  prop_is_unset(self.height) ||
  prop_is_unset(self.min_width) ||
  prop_is_unset(self.max_width) ||
  prop_is_unset(self.min_height) ||
  prop_is_unset(self.max_height) ||
  prop_is_unset(self.padding) ||
  prop_is_unset(self.margin) ||
  prop_is_unset(self.gap_row) ||
  prop_is_unset(self.gap_col) ||
  prop_is_unset(self.flex_direction) ||
  prop_is_unset(self.flex_grow) ||
  prop_is_unset(self.flex_shrink) ||
  prop_is_unset(self.align_items) ||
  prop_is_unset(self.justify_content) ||
  prop_is_unset(self.flex_wrap) ||
  prop_is_unset(self.background) ||
  prop_is_unset(self.text_color) ||
  prop_is_unset(self.border_color) ||
  prop_is_unset(self.border_width) ||
  prop_is_unset(self.corner_radius) ||
  prop_is_unset(self.opacity) ||
  prop_is_unset(self.transform) ||
  prop_is_unset(self.font_size) ||
  prop_is_unset(self.font_weight) ||
  prop_is_unset(self.font_family) ||
  prop_is_unset(self.italic) ||
  prop_is_unset(self.text_decoration) ||
  prop_is_unset(self.tint_color) ||
  prop_is_unset(self.control_size) ||
  prop_is_unset(self.cursor) ||
  prop_is_unset(self.pointer_events) ||
  prop_is_unset(self.user_select) ||
  prop_is_unset(self.scroll) ||
  prop_is_unset(self.touch_action) ||
  prop_is_unset(self.tab_index)
}

///|
/// Clear any `base_patch` field that `inline_patch` explicitly marks as `Unset`,
/// ensuring `Unset` restores class/inherited defaults even when `base_patch` set an override.
fn mask_base_patch_by_inline(
  base_patch : StylePatch?,
  inline_patch : StylePatch?,
) -> StylePatch? {
  match (base_patch, inline_patch) {
    (Some(bp), Some(ip)) => {
      let is_empty_base = match style_singletons.empty_style_patch {
        Some(ep) => physical_equal(bp, ep)
        None => false
      }
      if is_empty_base || !ip.has_any_unset() {
        return base_patch
      }
      Some({
        width: mask_override(bp.width, ip.width),
        height: mask_override(bp.height, ip.height),
        min_width: mask_override(bp.min_width, ip.min_width),
        max_width: mask_override(bp.max_width, ip.max_width),
        min_height: mask_override(bp.min_height, ip.min_height),
        max_height: mask_override(bp.max_height, ip.max_height),
        padding: mask_override(bp.padding, ip.padding),
        margin: mask_override(bp.margin, ip.margin),
        gap_row: mask_override(bp.gap_row, ip.gap_row),
        gap_col: mask_override(bp.gap_col, ip.gap_col),
        flex_direction: mask_override(bp.flex_direction, ip.flex_direction),
        flex_grow: mask_override(bp.flex_grow, ip.flex_grow),
        flex_shrink: mask_override(bp.flex_shrink, ip.flex_shrink),
        align_items: mask_override(bp.align_items, ip.align_items),
        justify_content: mask_override(bp.justify_content, ip.justify_content),
        flex_wrap: mask_override(bp.flex_wrap, ip.flex_wrap),
        background: mask_override(bp.background, ip.background),
        text_color: mask_override(bp.text_color, ip.text_color),
        border_color: mask_override(bp.border_color, ip.border_color),
        border_width: mask_override(bp.border_width, ip.border_width),
        corner_radius: mask_override(bp.corner_radius, ip.corner_radius),
        opacity: mask_override(bp.opacity, ip.opacity),
        transform: mask_override(bp.transform, ip.transform),
        font_size: mask_override(bp.font_size, ip.font_size),
        font_weight: mask_override(bp.font_weight, ip.font_weight),
        font_family: mask_override(bp.font_family, ip.font_family),
        italic: mask_override(bp.italic, ip.italic),
        text_decoration: mask_override(bp.text_decoration, ip.text_decoration),
        tint_color: mask_override(bp.tint_color, ip.tint_color),
        control_size: mask_override(bp.control_size, ip.control_size),
        cursor: mask_override(bp.cursor, ip.cursor),
        pointer_events: mask_override(bp.pointer_events, ip.pointer_events),
        user_select: mask_override(bp.user_select, ip.user_select),
        scroll: mask_override(bp.scroll, ip.scroll),
        touch_action: mask_override(bp.touch_action, ip.touch_action),
        tab_index: mask_override(bp.tab_index, ip.tab_index),
      })
    }
    _ => base_patch
  }
}

///|
/// Merge two Tailwind utility class strings with conflict resolution (`b` overrides conflicting groups in `a`).
pub fn merge_classes(a : StringView, b : StringView) -> String {
  if a.is_empty() {
    b.to_owned()
  } else if b.is_empty() {
    a.to_owned()
  } else {
    @TailwindMerge.cn_merge_all([a.to_owned(), b.to_owned()])
  }
}

///|
/// Desaturate an accent/tint color when its host window is inactive (macOS/desktop inactive dimming).
pub fn dim_color_inactive(
  color : @TailwindTokens.RgbaColor,
) -> @TailwindTokens.RgbaColor {
  let a = color.a()
  if a == 0 {
    return color
  }
  let r = color.r().to_double()
  let g = color.g().to_double()
  let b = color.b().to_double()
  let luma = 0.299 * r + 0.587 * g + 0.114 * b
  let mix = 0.72
  let nr = (r * (1.0 - mix) + luma * mix).round().to_int()
  let ng = (g * (1.0 - mix) + luma * mix).round().to_int()
  let nb = (b * (1.0 - mix) + luma * mix).round().to_int()
  @TailwindTokens.RgbaColor::rgba(nr, ng, nb, a~)
}

///|
fn mask_states_for_disabled(states : UInt32) -> UInt32 {
  if (states & @Tailwind.TW_STATE_DISABLED) != 0U {
    let suppress = @Tailwind.TW_STATE_HOVERED |
      @Tailwind.TW_STATE_PRESSED |
      @Tailwind.TW_STATE_FOCUSED |
      @Tailwind.TW_STATE_FOCUS_VISIBLE
    states & suppress.lnot()
  } else {
    states
  }
}

///|
fn tw_text_align_code(a : @TailwindTokens.TextAlign) -> Int32 {
  match a {
    Left | Start => 0
    Center => 1
    Right | End => 2
    Justify => 3
  }
}

///|
fn tw_text_transform_code(t : @TailwindTokens.TextTransform) -> Int32 {
  match t {
    Uppercase => 1
    Lowercase => 2
    Capitalize => 3
    _ => 0
  }
}

///|
fn tw_text_decoration_code(d : @TailwindTokens.TextDecoration) -> Int32 {
  match d {
    None_ => 0
    Underline => 1
    LineThrough => 2
    Overline => 3
    UnderlineLineThrough => 4
  }
}

///|
/// Project resolved visuals + chrome specification into `SystemWidgetVisuals` for OS system-chrome controls.
pub fn resolve_system_chrome(
  spec : SystemChromeSpec,
  resolved_height : Double?,
  explicit_bg : @TailwindTokens.RgbaColor?,
  accent_color_str : String?,
  text : TextVisuals,
  disabled : Bool,
  window_active : Bool,
  explicit_tint? : @TailwindTokens.RgbaColor,
  explicit_control_size? : ControlSize,
) -> SystemWidgetVisuals {
  let control_size = match explicit_control_size {
    Some(cs) => cs
    None =>
      match spec.control_size {
        Some(cs) => cs
        None =>
          match resolved_height {
            Some(h) =>
              ControlSize::from_metrics(height=h, font_size=text.font_size)
            None => ControlSize::from_metrics(font_size=text.font_size)
          }
      }
  }
  let raw_tint : @TailwindTokens.RgbaColor? = match explicit_tint {
    Some(c) => Some(c)
    None =>
      match accent_color_str {
        Some(s) => @TailwindTokens.RgbaColor::parse(s)
        None =>
          match explicit_bg {
            Some(c) if c.a() > 0 => Some(c)
            _ => None
          }
      }
  }
  let tint_color = match raw_tint {
    Some(c) => Some(if window_active { c } else { dim_color_inactive(c) })
    None => None
  }
  {
    kind: spec.kind,
    control_size,
    tint_color,
    text_color: if text.color_explicit {
      Some(text.color)
    } else {
      None
    },
    font_size: text.font_size,
    font_weight: text.font_weight,
    font_family: text.font_family,
    disabled,
    window_active,
  }
}

///|
priv struct ViewVisualsBuf {
  mut background : @TailwindTokens.RgbaColor
  mut border_sides : @TailwindTokens.BorderSides?
  mut corner_radii : @TailwindTokens.CornerRadiiSpec?
  mut outline : @TailwindTokens.OutlineSpec?
  mut shadows : Array[@TailwindTokens.BoxShadowSpec]
  mut gradient : @TailwindTokens.GradientSpec?
  mut background_paint : BackgroundPaint?
  mut filter : @TailwindTokens.FilterSpec?
  mut backdrop_filter : @TailwindTokens.FilterSpec?
  mut opacity : Double
  mut transform : Transform2D
  mut transform_ops : Array[@TailwindTokens.TransformOp]
  mut transform_origin : String?
  mut clips : Bool
  mut hidden : Bool
  mut cursor : CursorMode?
  mut pointer_events : PointerEventsMode?
  mut user_select : UserSelectMode
  mut scroll : ScrollStyleSpec
  mut touch_action : TouchActionSpec
  mut tab_index : Int32?
}

///|
fn ViewVisualsBuf::default() -> ViewVisualsBuf {
  {
    background: @TailwindTokens.RgbaColor::transparent(),
    border_sides: None,
    corner_radii: None,
    outline: None,
    shadows: empty_shadows,
    gradient: None,
    background_paint: None,
    filter: None,
    backdrop_filter: None,
    opacity: 1.0,
    transform: Transform2D::identity(),
    transform_ops: empty_transform_ops,
    transform_origin: None,
    clips: false,
    hidden: false,
    cursor: None,
    pointer_events: None,
    user_select: Default,
    scroll: ScrollStyleSpec::default(),
    touch_action: TouchActionSpec::default(),
    tab_index: None,
  }
}

///|
fn ViewVisualsBuf::to_view(self : ViewVisualsBuf) -> ViewVisuals {
  {
    background: self.background,
    border_sides: self.border_sides,
    corner_radii: self.corner_radii,
    outline: self.outline,
    shadows: self.shadows,
    gradient: self.gradient,
    background_paint: self.background_paint,
    filter: self.filter,
    backdrop_filter: self.backdrop_filter,
    opacity: self.opacity,
    transform: self.transform,
    transform_ops: self.transform_ops,
    transform_origin: self.transform_origin,
    clips: self.clips,
    hidden: self.hidden,
    cursor: self.cursor,
    pointer_events: self.pointer_events,
    user_select: self.user_select,
    scroll: self.scroll,
    touch_action: self.touch_action,
    tab_index: self.tab_index,
  }
}

///|
priv struct TextVisualsBuf {
  mut color : @TailwindTokens.RgbaColor
  mut color_explicit : Bool
  mut font_size : Double
  mut font_weight : Int32
  mut font_family : String?
  mut italic : Bool
  mut line_height : Double
  mut letter_spacing : Double
  mut text_align : Int32
  mut max_lines : Int32
  mut text_decoration : Int32
  placeholder_color : @TailwindTokens.RgbaColor?
  mut text_transform : Int32
  mut text_shadows : Array[TextShadow]
}

///|
fn TextVisualsBuf::from_inherited(
  inherited : InheritedContext,
) -> TextVisualsBuf {
  {
    color: inherited.text_color,
    color_explicit: false,
    font_size: inherited.font_size,
    font_weight: inherited.font_weight,
    font_family: inherited.font_family,
    italic: inherited.italic,
    line_height: inherited.line_height,
    letter_spacing: inherited.letter_spacing,
    text_align: inherited.text_align,
    max_lines: 0,
    text_decoration: 0,
    placeholder_color: None,
    text_transform: inherited.text_transform,
    text_shadows: empty_text_shadows,
  }
}

///|
fn TextVisualsBuf::to_text(self : TextVisualsBuf) -> TextVisuals {
  {
    color: self.color,
    color_explicit: self.color_explicit,
    font_size: self.font_size,
    font_weight: self.font_weight,
    font_family: self.font_family,
    italic: self.italic,
    line_height: self.line_height,
    letter_spacing: self.letter_spacing,
    text_align: self.text_align,
    max_lines: self.max_lines,
    text_decoration: self.text_decoration,
    placeholder_color: self.placeholder_color,
    text_transform: self.text_transform,
    text_shadows: self.text_shadows,
  }
}

///|
fn apply_visual_patch_into(
  v : ViewVisualsBuf,
  t : TextVisualsBuf,
  patch : StylePatch,
  fallback_view : ViewVisuals?,
  fallback_text : TextVisuals?,
) -> Unit {
  match patch.background {
    Override(c) => v.background = c
    Unset => if fallback_view is Some(fb) { v.background = fb.background }
    Unchanged => ()
  }
  match patch.border_width {
    Override(w) => {
      let col = match patch.border_color {
        Override(c) => c.to_u32()
        _ =>
          match v.border_sides {
            Some(bs) => bs.top_color
            None => 0x000000FFU
          }
      }
      v.border_sides = if w > 0.0 {
        Some(@TailwindTokens.BorderSides::uniform(w, col))
      } else {
        None
      }
    }
    Unset => if fallback_view is Some(fb) { v.border_sides = fb.border_sides }
    Unchanged =>
      match patch.border_color {
        Override(c) =>
          if v.border_sides is Some(bs) {
            let next = bs.copy()
            let u = c.to_u32()
            next.top_color = u
            next.right_color = u
            next.bottom_color = u
            next.left_color = u
            v.border_sides = Some(next)
          }
        Unset =>
          if fallback_view is Some(fb) {
            v.border_sides = fb.border_sides
          }
        Unchanged => ()
      }
  }
  match patch.corner_radius {
    Override(r) =>
      v.corner_radii = if r > 0.0 {
        Some(@TailwindTokens.CornerRadiiSpec::all(r))
      } else {
        None
      }
    Unset => if fallback_view is Some(fb) { v.corner_radii = fb.corner_radii }
    Unchanged => ()
  }
  match patch.opacity {
    Override(op) => v.opacity = op
    Unset => if fallback_view is Some(fb) { v.opacity = fb.opacity }
    Unchanged => ()
  }
  match patch.transform {
    Override(tr) => {
      v.transform = tr
      v.transform_ops = if tr.is_identity() {
        empty_transform_ops
      } else {
        transform_2d_to_ops(tr)
      }
    }
    Unset =>
      if fallback_view is Some(fb) {
        v.transform = fb.transform
        v.transform_ops = if fb.transform_ops.is_empty() {
          empty_transform_ops
        } else {
          fb.transform_ops
        }
        v.transform_origin = fb.transform_origin
      }
    Unchanged => ()
  }
  match patch.cursor {
    Override(c) => v.cursor = Some(c)
    Unset => if fallback_view is Some(fb) { v.cursor = fb.cursor }
    Unchanged => ()
  }
  match patch.pointer_events {
    Override(pe) => v.pointer_events = Some(pe)
    Unset =>
      if fallback_view is Some(fb) {
        v.pointer_events = fb.pointer_events
      }
    Unchanged => ()
  }
  match patch.user_select {
    Override(us) => v.user_select = us
    Unset => if fallback_view is Some(fb) { v.user_select = fb.user_select }
    Unchanged => ()
  }
  match patch.scroll {
    Override(sc) => v.scroll = sc
    Unset => if fallback_view is Some(fb) { v.scroll = fb.scroll }
    Unchanged => ()
  }
  match patch.touch_action {
    Override(ta) => v.touch_action = ta
    Unset => if fallback_view is Some(fb) { v.touch_action = fb.touch_action }
    Unchanged => ()
  }
  match patch.tab_index {
    Override(ti) => v.tab_index = Some(ti)
    Unset => if fallback_view is Some(fb) { v.tab_index = fb.tab_index }
    Unchanged => ()
  }
  match patch.text_color {
    Override(c) => {
      t.color = c
      t.color_explicit = true
    }
    Unset =>
      if fallback_text is Some(fb) {
        t.color = fb.color
        t.color_explicit = fb.color_explicit
      }
    Unchanged => ()
  }
  match patch.font_size {
    Override(fs) => t.font_size = fs
    Unset => if fallback_text is Some(fb) { t.font_size = fb.font_size }
    Unchanged => ()
  }
  match patch.font_weight {
    Override(fw) => t.font_weight = fw
    Unset => if fallback_text is Some(fb) { t.font_weight = fb.font_weight }
    Unchanged => ()
  }
  match patch.font_family {
    Override(ff) => t.font_family = Some(ff)
    Unset => if fallback_text is Some(fb) { t.font_family = fb.font_family }
    Unchanged => ()
  }
  match patch.italic {
    Override(it) => t.italic = it
    Unset => if fallback_text is Some(fb) { t.italic = fb.italic }
    Unchanged => ()
  }
  match patch.text_decoration {
    Override(td) => t.text_decoration = td
    Unset =>
      if fallback_text is Some(fb) {
        t.text_decoration = fb.text_decoration
      }
    Unchanged => ()
  }
}
