///|
/// Reset-safe visual patch computed by `diff_visuals(prev, next)`.
#derive(Eq, @debug.Debug)
pub(all) struct VisualPatch {
  chrome_mode : PatchVal[ChromeMode]
  background : PatchVal[@TailwindTokens.RgbaColor]
  border_sides : PatchVal[@TailwindTokens.BorderSides?]
  corner_radii : PatchVal[@TailwindTokens.CornerRadiiSpec?]
  outline : PatchVal[@TailwindTokens.OutlineSpec?]
  shadows : PatchVal[Array[@TailwindTokens.BoxShadowSpec]]
  gradient : PatchVal[@TailwindTokens.GradientSpec?]
  background_paint : PatchVal[BackgroundPaint?]
  filter : PatchVal[@TailwindTokens.FilterSpec?]
  backdrop_filter : PatchVal[@TailwindTokens.FilterSpec?]
  opacity : PatchVal[Double]
  transform : PatchVal[Transform2D]
  transform_ops : PatchVal[Array[@TailwindTokens.TransformOp]]
  transform_origin : PatchVal[String?]
  clips : PatchVal[Bool]
  hidden : PatchVal[Bool]
  cursor : PatchVal[CursorMode?]
  pointer_events : PatchVal[PointerEventsMode?]
  user_select : PatchVal[UserSelectMode]
  scroll : PatchVal[ScrollStyleSpec]
  touch_action : PatchVal[TouchActionSpec]
  tab_index : PatchVal[Int32?]
  text_color : PatchVal[@TailwindTokens.RgbaColor]
  font_size : PatchVal[Double]
  font_weight : PatchVal[Int32]
  font_family : PatchVal[String?]
  italic : PatchVal[Bool]
  line_height : PatchVal[Double]
  letter_spacing : PatchVal[Double]
  text_align : PatchVal[Int32]
  max_lines : PatchVal[Int32]
  text_decoration : PatchVal[Int32]
  placeholder_color : PatchVal[@TailwindTokens.RgbaColor?]
  text_transform : PatchVal[Int32]
  text_shadows : PatchVal[Array[TextShadow]]
  animation : PatchVal[String?]
  system : PatchVal[SystemWidgetVisuals?]
}

///|
let empty_visual_patch : VisualPatch = {
  chrome_mode: Keep,
  background: Keep,
  border_sides: Keep,
  corner_radii: Keep,
  outline: Keep,
  shadows: Keep,
  gradient: Keep,
  background_paint: Keep,
  filter: Keep,
  backdrop_filter: Keep,
  opacity: Keep,
  transform: Keep,
  transform_ops: Keep,
  transform_origin: Keep,
  clips: Keep,
  hidden: Keep,
  cursor: Keep,
  pointer_events: Keep,
  user_select: Keep,
  scroll: Keep,
  touch_action: Keep,
  tab_index: Keep,
  text_color: Keep,
  font_size: Keep,
  font_weight: Keep,
  font_family: Keep,
  italic: Keep,
  line_height: Keep,
  letter_spacing: Keep,
  text_align: Keep,
  max_lines: Keep,
  text_decoration: Keep,
  placeholder_color: Keep,
  text_transform: Keep,
  text_shadows: Keep,
  animation: Keep,
  system: Keep,
}

///|
/// Return a shared no-op `VisualPatch` with every field set to `Keep`.
pub fn VisualPatch::empty() -> VisualPatch {
  empty_visual_patch
}

///|
fn[T : Eq] diff_value(prev : T, next : T, changed : Ref[Bool]) -> PatchVal[T] {
  if prev == next {
    Keep
  } else {
    changed.val = true
    Set(next)
  }
}

///|
fn[T : Eq] diff_array_fast(
  prev : Array[T],
  next : Array[T],
  changed : Ref[Bool],
) -> PatchVal[Array[T]] {
  if physical_equal(prev, next) || (prev.is_empty() && next.is_empty()) {
    Keep
  } else if prev == next {
    Keep
  } else {
    changed.val = true
    Set(next)
  }
}

///|
fn diff_opt_str(
  prev : String?,
  next : String?,
  changed : Ref[Bool],
) -> PatchVal[String?] {
  match (prev, next) {
    (None, None) => Keep
    (Some(a), Some(b)) if physical_equal(a, b) || a == b => Keep
    _ => {
      changed.val = true
      Set(next)
    }
  }
}

///|
/// Verified `Int32` diff: delegates the Keep/Set decision to
/// `@FabricKernel.style_patch_diff` (presence always present here).
fn diff_int32_value(
  prev : Int32,
  next : Int32,
  changed : Ref[Bool],
) -> PatchVal[Int32] {
  let outcome = @FabricKernel.style_patch_diff(true, prev, true, next)
  if outcome.is_set {
    changed.val = true
    Set(next)
  } else {
    Keep
  }
}

///|
/// Verified optional-`Int32` diff: a `Some(x) -> None` transition yields
/// `Set(None)` via the kernel outcome, so resets never leak the old value.
fn diff_opt_int32(
  prev : Int32?,
  next : Int32?,
  changed : Ref[Bool],
) -> PatchVal[Int32?] {
  let (prev_has, prev_val) = match prev {
    Some(v) => (true, v)
    None => (false, 0)
  }
  let (next_has, next_val) = match next {
    Some(v) => (true, v)
    None => (false, 0)
  }
  let outcome = @FabricKernel.style_patch_diff(
    prev_has, prev_val, next_has, next_val,
  )
  if outcome.is_set {
    changed.val = true
    Set(next)
  } else {
    Keep
  }
}

///|
/// Compute a reset-safe `VisualPatch` between `prev` and `next`, returning `(patch, any_changed)`.
///
/// Field comparisons read `prev` directly (no per-field `Option::map` closure
/// or intermediate `Option` box); a missing `prev` sets every field.
pub fn diff_visuals(
  prev : NodeVisuals?,
  next : NodeVisuals,
) -> (VisualPatch, Bool) {
  match prev {
    None => {
      let patch : VisualPatch = {
        chrome_mode: Set(next.chrome_mode),
        background: Set(next.view.background),
        border_sides: Set(next.view.border_sides),
        corner_radii: Set(next.view.corner_radii),
        outline: Set(next.view.outline),
        shadows: Set(next.view.shadows),
        gradient: Set(next.view.gradient),
        background_paint: Set(next.view.background_paint),
        filter: Set(next.view.filter),
        backdrop_filter: Set(next.view.backdrop_filter),
        opacity: Set(next.view.opacity),
        transform: Set(next.view.transform),
        transform_ops: Set(next.view.transform_ops),
        transform_origin: Set(next.view.transform_origin),
        clips: Set(next.view.clips),
        hidden: Set(next.view.hidden),
        cursor: Set(next.view.cursor),
        pointer_events: Set(next.view.pointer_events),
        user_select: Set(next.view.user_select),
        scroll: Set(next.view.scroll),
        touch_action: Set(next.view.touch_action),
        tab_index: Set(next.view.tab_index),
        text_color: Set(next.text.color),
        font_size: Set(next.text.font_size),
        font_weight: Set(next.text.font_weight),
        font_family: Set(next.text.font_family),
        italic: Set(next.text.italic),
        line_height: Set(next.text.line_height),
        letter_spacing: Set(next.text.letter_spacing),
        text_align: Set(next.text.text_align),
        max_lines: Set(next.text.max_lines),
        text_decoration: Set(next.text.text_decoration),
        placeholder_color: Set(next.text.placeholder_color),
        text_transform: Set(next.text.text_transform),
        text_shadows: Set(next.text.text_shadows),
        animation: Set(next.animation),
        system: Set(next.system),
      }
      (patch, true)
    }
    Some(p) => {
      if physical_equal(p, next) {
        return (empty_visual_patch, false)
      }
      let changed : Ref[Bool] = { val: false, }
      let patch : VisualPatch = {
        chrome_mode: diff_value(p.chrome_mode, next.chrome_mode, changed),
        background: diff_value(p.view.background, next.view.background, changed),
        border_sides: diff_value(
          p.view.border_sides,
          next.view.border_sides,
          changed,
        ),
        corner_radii: diff_value(
          p.view.corner_radii,
          next.view.corner_radii,
          changed,
        ),
        outline: diff_value(p.view.outline, next.view.outline, changed),
        shadows: diff_array_fast(p.view.shadows, next.view.shadows, changed),
        gradient: diff_value(p.view.gradient, next.view.gradient, changed),
        background_paint: diff_value(
          p.view.background_paint,
          next.view.background_paint,
          changed,
        ),
        filter: diff_value(p.view.filter, next.view.filter, changed),
        backdrop_filter: diff_value(
          p.view.backdrop_filter,
          next.view.backdrop_filter,
          changed,
        ),
        opacity: diff_value(p.view.opacity, next.view.opacity, changed),
        transform: diff_value(p.view.transform, next.view.transform, changed),
        transform_ops: diff_array_fast(
          p.view.transform_ops,
          next.view.transform_ops,
          changed,
        ),
        transform_origin: diff_opt_str(
          p.view.transform_origin,
          next.view.transform_origin,
          changed,
        ),
        clips: diff_value(p.view.clips, next.view.clips, changed),
        hidden: diff_value(p.view.hidden, next.view.hidden, changed),
        cursor: diff_value(p.view.cursor, next.view.cursor, changed),
        pointer_events: diff_value(
          p.view.pointer_events,
          next.view.pointer_events,
          changed,
        ),
        user_select: diff_value(
          p.view.user_select,
          next.view.user_select,
          changed,
        ),
        scroll: diff_value(p.view.scroll, next.view.scroll, changed),
        touch_action: diff_value(
          p.view.touch_action,
          next.view.touch_action,
          changed,
        ),
        tab_index: diff_opt_int32(
          p.view.tab_index,
          next.view.tab_index,
          changed,
        ),
        text_color: diff_value(p.text.color, next.text.color, changed),
        font_size: diff_value(p.text.font_size, next.text.font_size, changed),
        font_weight: diff_int32_value(
          p.text.font_weight,
          next.text.font_weight,
          changed,
        ),
        font_family: diff_opt_str(
          p.text.font_family,
          next.text.font_family,
          changed,
        ),
        italic: diff_value(p.text.italic, next.text.italic, changed),
        line_height: diff_value(
          p.text.line_height,
          next.text.line_height,
          changed,
        ),
        letter_spacing: diff_value(
          p.text.letter_spacing,
          next.text.letter_spacing,
          changed,
        ),
        text_align: diff_int32_value(
          p.text.text_align,
          next.text.text_align,
          changed,
        ),
        max_lines: diff_int32_value(
          p.text.max_lines,
          next.text.max_lines,
          changed,
        ),
        text_decoration: diff_int32_value(
          p.text.text_decoration,
          next.text.text_decoration,
          changed,
        ),
        placeholder_color: diff_value(
          p.text.placeholder_color,
          next.text.placeholder_color,
          changed,
        ),
        text_transform: diff_int32_value(
          p.text.text_transform,
          next.text.text_transform,
          changed,
        ),
        text_shadows: diff_array_fast(
          p.text.text_shadows,
          next.text.text_shadows,
          changed,
        ),
        animation: diff_opt_str(p.animation, next.animation, changed),
        system: diff_value(p.system, next.system, changed),
      }
      (patch, changed.val)
    }
  }
}

///|
fn[T] patch_is_set(p : PatchVal[T]) -> Bool {
  p is Set(_)
}

///|
fn[T] prop_changed(p : PropOverride[T]) -> Bool {
  !(p is Unchanged)
}

///|
fn border_widths_of(
  bs : @TailwindTokens.BorderSides?,
) -> (Double, Double, Double, Double) {
  match bs {
    Some(b) => (b.top_width, b.right_width, b.bottom_width, b.left_width)
    None => (0.0, 0.0, 0.0, 0.0)
  }
}

///|
fn system_layout_metrics_equal(
  prev : SystemWidgetVisuals?,
  next : SystemWidgetVisuals?,
) -> Bool {
  match (prev, next) {
    (None, None) => true
    (Some(p), Some(n)) =>
      p.kind == n.kind &&
      p.control_size == n.control_size &&
      p.font_size == n.font_size &&
      p.font_weight == n.font_weight &&
      p.font_family == n.font_family
    _ => false
  }
}

///|
/// Return `true` when every field in `self` is `Keep` (no visual or layout change).
pub fn VisualPatch::is_empty(self : VisualPatch) -> Bool {
  !patch_is_set(self.chrome_mode) &&
  !patch_is_set(self.background) &&
  !patch_is_set(self.border_sides) &&
  !patch_is_set(self.corner_radii) &&
  !patch_is_set(self.outline) &&
  !patch_is_set(self.shadows) &&
  !patch_is_set(self.gradient) &&
  !patch_is_set(self.background_paint) &&
  !patch_is_set(self.filter) &&
  !patch_is_set(self.backdrop_filter) &&
  !patch_is_set(self.opacity) &&
  !patch_is_set(self.transform) &&
  !patch_is_set(self.transform_ops) &&
  !patch_is_set(self.transform_origin) &&
  !patch_is_set(self.clips) &&
  !patch_is_set(self.hidden) &&
  !patch_is_set(self.cursor) &&
  !patch_is_set(self.pointer_events) &&
  !patch_is_set(self.user_select) &&
  !patch_is_set(self.scroll) &&
  !patch_is_set(self.touch_action) &&
  !patch_is_set(self.tab_index) &&
  !patch_is_set(self.text_color) &&
  !patch_is_set(self.font_size) &&
  !patch_is_set(self.font_weight) &&
  !patch_is_set(self.font_family) &&
  !patch_is_set(self.italic) &&
  !patch_is_set(self.line_height) &&
  !patch_is_set(self.letter_spacing) &&
  !patch_is_set(self.text_align) &&
  !patch_is_set(self.max_lines) &&
  !patch_is_set(self.text_decoration) &&
  !patch_is_set(self.placeholder_color) &&
  !patch_is_set(self.text_transform) &&
  !patch_is_set(self.text_shadows) &&
  !patch_is_set(self.animation) &&
  !patch_is_set(self.system)
}

///|
fn VisualPatch::affects_core_layout(self : VisualPatch) -> Bool {
  patch_is_set(self.chrome_mode) ||
  patch_is_set(self.clips) ||
  patch_is_set(self.hidden) ||
  patch_is_set(self.scroll) ||
  patch_is_set(self.font_size) ||
  patch_is_set(self.font_weight) ||
  patch_is_set(self.font_family) ||
  patch_is_set(self.italic) ||
  patch_is_set(self.line_height) ||
  patch_is_set(self.letter_spacing) ||
  patch_is_set(self.text_transform) ||
  patch_is_set(self.max_lines)
}

///|
/// Return `true` when `self` modifies any property that can affect Taffy box geometry,
/// text measurement, overflow clipping, or native control intrinsic sizing.
///
/// Pure compositor/paint/interaction fields (`opacity`, `transform`, `background`,
/// `gradient`, `corner_radii`, `outline`, `shadows`, `filter`, `backdrop_filter`,
/// `cursor`, `pointer_events`, `user_select`, `touch_action`, `tab_index`,
/// `text_color`, `text_align`, `text_decoration`, `placeholder_color`) return `false`.
///
/// Note: without `prev`, `border_sides` and `system` conservatively return `true`
/// because they bundle layout metrics alongside paint colors. Call
/// `affects_layout_from(prev)` when the previous `NodeVisuals` is available to
/// distinguish border-color/style-only and native-tint-only updates.
pub fn VisualPatch::affects_layout(self : VisualPatch) -> Bool {
  self.affects_core_layout() ||
  patch_is_set(self.border_sides) ||
  patch_is_set(self.system)
}

///|
/// Return `true` when `self` touches no layout-affecting properties and Taffy layout
/// can be safely skipped (`!self.affects_layout()`).
pub fn VisualPatch::is_visual_only(self : VisualPatch) -> Bool {
  !self.affects_layout()
}

///|
/// Context-aware version of `affects_layout` that compares `border_sides` widths and
/// `system` widget metrics against `prev`, allowing pure `border_color`/`border_style`
/// and native `tint_color`/`window_active`/`disabled` transitions to stay visual-only.
pub fn VisualPatch::affects_layout_from(
  self : VisualPatch,
  prev : NodeVisuals?,
) -> Bool {
  if self.affects_core_layout() {
    return true
  }
  match self.border_sides {
    Set(next_bs) => {
      let prev_bs = match prev {
        Some(p) => p.view.border_sides
        None => None
      }
      if border_widths_of(prev_bs) != border_widths_of(next_bs) {
        return true
      }
    }
    Keep => ()
  }
  match self.system {
    Set(next_sys) => {
      let prev_sys = match prev {
        Some(p) => p.system
        None => None
      }
      if !system_layout_metrics_equal(prev_sys, next_sys) {
        return true
      }
    }
    Keep => ()
  }
  false
}

///|
/// Context-aware complement of `affects_layout_from(prev)`.
pub fn VisualPatch::is_visual_only_from(
  self : VisualPatch,
  prev : NodeVisuals?,
) -> Bool {
  !self.affects_layout_from(prev)
}

///|
/// Return `true` when every field in `self` is `Unchanged`.
pub fn StylePatch::is_empty(self : StylePatch) -> Bool {
  !self.affects_layout() &&
  !prop_changed(self.background) &&
  !prop_changed(self.text_color) &&
  !prop_changed(self.border_color) &&
  !prop_changed(self.corner_radius) &&
  !prop_changed(self.opacity) &&
  !prop_changed(self.transform) &&
  !prop_changed(self.text_decoration) &&
  !prop_changed(self.tint_color) &&
  !prop_changed(self.cursor) &&
  !prop_changed(self.pointer_events) &&
  !prop_changed(self.user_select) &&
  !prop_changed(self.touch_action) &&
  !prop_changed(self.tab_index)
}

///|
/// Return `true` when `self` overrides or unsets any geometry, padding, margin, flex,
/// border-width, typography-metric, scroll, or native `control_size` property.
pub fn StylePatch::affects_layout(self : StylePatch) -> Bool {
  prop_changed(self.width) ||
  prop_changed(self.height) ||
  prop_changed(self.min_width) ||
  prop_changed(self.max_width) ||
  prop_changed(self.min_height) ||
  prop_changed(self.max_height) ||
  prop_changed(self.padding) ||
  prop_changed(self.margin) ||
  prop_changed(self.gap_row) ||
  prop_changed(self.gap_col) ||
  prop_changed(self.flex_direction) ||
  prop_changed(self.flex_grow) ||
  prop_changed(self.flex_shrink) ||
  prop_changed(self.align_items) ||
  prop_changed(self.justify_content) ||
  prop_changed(self.flex_wrap) ||
  prop_changed(self.border_width) ||
  prop_changed(self.font_size) ||
  prop_changed(self.font_weight) ||
  prop_changed(self.font_family) ||
  prop_changed(self.italic) ||
  prop_changed(self.control_size) ||
  prop_changed(self.scroll)
}

///|
/// Return `true` when `self` only modifies compositor/paint/interaction properties
/// and cannot change Taffy layout (`!self.affects_layout()`).
pub fn StylePatch::is_visual_only(self : StylePatch) -> Bool {
  !self.affects_layout()
}

///|
/// Compare two `@Taffy.LayoutStyle` values for geometric equality, ignoring pure
/// compositor/paint metadata (`opacity`, `has_transform`, `has_filter`, `z_index`,
/// `border_style`, `border_color`).
pub fn layout_geometry_equal(
  a : @Taffy.LayoutStyle,
  b : @Taffy.LayoutStyle,
) -> Bool {
  if physical_equal(a, b) {
    return true
  }
  a.display == b.display &&
  a.position == b.position &&
  a.width == b.width &&
  a.height == b.height &&
  a.min_width == b.min_width &&
  a.max_width == b.max_width &&
  a.min_height == b.min_height &&
  a.max_height == b.max_height &&
  a.padding == b.padding &&
  a.margin == b.margin &&
  a.border == b.border &&
  a.inset == b.inset &&
  a.gap == b.gap &&
  a.row_gap == b.row_gap &&
  a.column_gap == b.column_gap &&
  a.flex_direction == b.flex_direction &&
  a.flex_wrap == b.flex_wrap &&
  a.flex_grow == b.flex_grow &&
  a.flex_shrink == b.flex_shrink &&
  a.flex_basis == b.flex_basis &&
  a.justify_content == b.justify_content &&
  a.align_items == b.align_items &&
  a.align_content == b.align_content &&
  a.align_self == b.align_self &&
  a.justify_items == b.justify_items &&
  a.justify_self == b.justify_self &&
  a.box_sizing == b.box_sizing &&
  a.aspect_ratio == b.aspect_ratio &&
  a.overflow_x == b.overflow_x &&
  a.overflow_y == b.overflow_y &&
  a.writing_direction == b.writing_direction &&
  a.writing_mode == b.writing_mode &&
  a.scrollbar_width == b.scrollbar_width &&
  a.flex_line_count == b.flex_line_count &&
  a.css_float == b.css_float &&
  a.clear == b.clear &&
  a.grid_template_columns == b.grid_template_columns &&
  a.grid_template_rows == b.grid_template_rows &&
  a.grid_auto_columns == b.grid_auto_columns &&
  a.grid_auto_rows == b.grid_auto_rows &&
  a.grid_template_areas == b.grid_template_areas &&
  a.grid_template_column_names == b.grid_template_column_names &&
  a.grid_template_row_names == b.grid_template_row_names &&
  a.grid_auto_flow == b.grid_auto_flow &&
  a.grid_column_start == b.grid_column_start &&
  a.grid_column_end == b.grid_column_end &&
  a.grid_row_start == b.grid_row_start &&
  a.grid_row_end == b.grid_row_end &&
  a.grid_area == b.grid_area &&
  a.intrinsic_width == b.intrinsic_width &&
  a.intrinsic_height == b.intrinsic_height &&
  a.margin_auto == b.margin_auto &&
  a.scroll_padding == b.scroll_padding &&
  a.scroll_margin == b.scroll_margin &&
  a.border_collapse == b.border_collapse &&
  a.colspan == b.colspan &&
  a.rowspan == b.rowspan &&
  a.caption_side == b.caption_side &&
  a.vertical_align == b.vertical_align &&
  a.table_layout == b.table_layout &&
  a.empty_cells == b.empty_cells &&
  a.visibility == b.visibility &&
  a.padding_dim == b.padding_dim &&
  a.margin_dim == b.margin_dim &&
  a.border_dim == b.border_dim &&
  a.row_gap_dim == b.row_gap_dim &&
  a.column_gap_dim == b.column_gap_dim &&
  a.text_align == b.text_align &&
  a.contain == b.contain &&
  a.item_is_table == b.item_is_table &&
  a.item_is_replaced == b.item_is_replaced
}

///|
fn visuals_layout_changed(prev : NodeVisuals, next : NodeVisuals) -> Bool {
  if physical_equal(prev, next) {
    return false
  }
  if prev.chrome_mode != next.chrome_mode ||
    prev.view.clips != next.view.clips ||
    prev.view.hidden != next.view.hidden ||
    prev.view.scroll != next.view.scroll ||
    prev.text.font_size != next.text.font_size ||
    prev.text.font_weight != next.text.font_weight ||
    prev.text.font_family != next.text.font_family ||
    prev.text.italic != next.text.italic ||
    prev.text.line_height != next.text.line_height ||
    prev.text.letter_spacing != next.text.letter_spacing ||
    prev.text.text_transform != next.text.text_transform ||
    prev.text.max_lines != next.text.max_lines {
    return true
  }
  if prev.view.border_sides != next.view.border_sides &&
    border_widths_of(prev.view.border_sides) !=
    border_widths_of(next.view.border_sides) {
    return true
  }
  if prev.system != next.system &&
    !system_layout_metrics_equal(prev.system, next.system) {
    return true
  }
  false
}

///|
/// Return `true` when transitioning a node from `prev` to `next` affects only
/// compositor/paint/interaction visuals so Taffy layout recomputation can be skipped.
pub fn ResolvedNodeStyle::is_visual_only_update(
  prev : ResolvedNodeStyle,
  next : ResolvedNodeStyle,
) -> Bool {
  if physical_equal(prev, next) {
    return true
  }
  if !layout_geometry_equal(prev.layout, next.layout) {
    return false
  }
  if prev.class_props.space_x != next.class_props.space_x ||
    prev.class_props.space_y != next.class_props.space_y {
    return false
  }
  if prev.visuals.uses_intrinsic_measure != next.visuals.uses_intrinsic_measure {
    return false
  }
  if !physical_equal(
      prev.child_inherited.custom_props,
      next.child_inherited.custom_props,
    ) &&
    prev.child_inherited.custom_props != next.child_inherited.custom_props {
    return false
  }
  !visuals_layout_changed(prev.visuals, next.visuals)
}
