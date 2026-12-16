///|
/// Visual-only fast-path classification for `ViewPropsPatch`.
/// Allows hosts (`Holt`, `opraying/ui-native`) to skip Taffy layout passes on
/// pure compositor/paint/interaction frames.

///|
/// Return `true` when `self` modifies any field that can affect Taffy box geometry,
/// intrinsic text/image/SVG/input/native-widget measurement, overflow clipping,
/// visibility hiding, or scroll layout geometry.
///
/// Pure paint/compositor/interaction fields (`background`, `gradient`, `border_color`,
/// `border_colors`, `border_style`, `corner_radius`, `corner_radii`, `corner_continuous`,
/// `shadow`, `ring`, `backdrop_blur`, `cursor`, `pointer_events`, `user_select`,
/// `touch_action`, `focusable`, `focused_visual`, `text_color`, `text_align`,
/// `text_decoration`, `placeholder_color`, `appearance_dark`, `input_editable`,
/// `input_secure`, `input_selection`, `canvas_rgba`, `canvas_draw_batch`,
/// `native_value`, `native_min`, `native_max`, `native_tint`) return `false`.
pub fn ViewPropsPatch::affects_layout(self : ViewPropsPatch) -> Bool {
  self.text is Some(_) ||
  self.text_spans is Some(_) ||
  self.font_size is Some(_) ||
  self.font_weight is Some(_) ||
  self.line_height is Some(_) ||
  self.max_lines is Some(_) ||
  self.font_family is Some(_) ||
  self.italic is Some(_) ||
  self.letter_spacing is Some(_) ||
  self.border_width is Some(_) ||
  self.border_widths is Some(_) ||
  self.hidden is Some(_) ||
  self.clips is Some(_) ||
  self.scroll is Some(_) ||
  self.image_uri is Some(_) ||
  self.svg_uri is Some(_) ||
  self.input_placeholder is Some(_) ||
  self.input_value is Some(_) ||
  self.input_multiline is Some(_) ||
  self.native_kind is Some(_) ||
  self.native_options is Some(_) ||
  self.native_date_mode is Some(_) ||
  self.native_bezel is Some(_) ||
  self.native_control_size is Some(_)
}

///|
/// Return `true` when `self` touches no layout-affecting properties so Taffy layout
/// recomputation can be skipped (`!self.affects_layout()`).
pub fn ViewPropsPatch::is_visual_only(self : ViewPropsPatch) -> Bool {
  !self.affects_layout()
}

///|
/// Return `true` when every field in `self` is `None`.
pub fn ViewPropsPatch::is_empty(self : ViewPropsPatch) -> Bool {
  !self.affects_layout() &&
  self.text_color is None &&
  self.text_align is None &&
  self.text_decoration is None &&
  self.placeholder_color is None &&
  self.background is None &&
  self.border_color is None &&
  self.border_colors is None &&
  self.border_style is None &&
  self.corner_radius is None &&
  self.corner_radii is None &&
  self.corner_continuous is None &&
  self.shadow is None &&
  self.ring is None &&
  self.gradient is None &&
  self.backdrop_blur is None &&
  self.cursor is None &&
  self.pointer_events is None &&
  self.user_select is None &&
  self.touch_action is None &&
  self.focusable is None &&
  self.focused_visual is None &&
  self.appearance_dark is None &&
  self.input_editable is None &&
  self.input_secure is None &&
  self.input_selection is None &&
  self.canvas_rgba is None &&
  self.canvas_draw_batch is None &&
  self.native_value is None &&
  self.native_min is None &&
  self.native_max is None &&
  self.native_tint is None
}
