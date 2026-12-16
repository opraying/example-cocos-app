///|
/// Sparse field-by-field idempotence diff for `ViewPropsPatch`.
/// Returns `(delta, changed)` containing only the fields of `self` that differ
/// from `prev`. User-editable input values/selections, focus triggers, and raw
/// canvas buffers are always forwarded when present so external OS edits and
/// pixel/batch uploads are never suppressed.
pub fn ViewPropsPatch::diff_from(
  self : ViewPropsPatch,
  prev : ViewPropsPatch,
) -> (ViewPropsPatch, Bool) {
  let mut changed = false
  let text = match self.text {
    Some(v) =>
      if !(prev.text is Some(p) && p == v) {
        changed = true
        self.text
      } else {
        None
      }
    None => None
  }
  let text_spans = match self.text_spans {
    Some(v) =>
      if !(prev.text_spans is Some(p) && p == v) {
        changed = true
        self.text_spans
      } else {
        None
      }
    None => None
  }
  let text_color = match self.text_color {
    Some(v) =>
      if !(prev.text_color is Some(p) && p == v) {
        changed = true
        self.text_color
      } else {
        None
      }
    None => None
  }
  let font_size = match self.font_size {
    Some(v) =>
      if !(prev.font_size is Some(p) && p == v) {
        changed = true
        self.font_size
      } else {
        None
      }
    None => None
  }
  let font_weight = match self.font_weight {
    Some(v) =>
      if !(prev.font_weight is Some(p) && p == v) {
        changed = true
        self.font_weight
      } else {
        None
      }
    None => None
  }
  let line_height = match self.line_height {
    Some(v) =>
      if !(prev.line_height is Some(p) && p == v) {
        changed = true
        self.line_height
      } else {
        None
      }
    None => None
  }
  let text_align = match self.text_align {
    Some(v) =>
      if !(prev.text_align is Some(p) && p == v) {
        changed = true
        self.text_align
      } else {
        None
      }
    None => None
  }
  let max_lines = match self.max_lines {
    Some(v) =>
      if !(prev.max_lines is Some(p) && p == v) {
        changed = true
        self.max_lines
      } else {
        None
      }
    None => None
  }
  let background = match self.background {
    Some(v) =>
      if !(prev.background is Some(p) && p == v) {
        changed = true
        self.background
      } else {
        None
      }
    None => None
  }
  let border_width = match self.border_width {
    Some(v) =>
      if !(prev.border_width is Some(p) && p == v) {
        changed = true
        self.border_width
      } else {
        None
      }
    None => None
  }
  let border_color = match self.border_color {
    Some(v) =>
      if !(prev.border_color is Some(p) && p == v) {
        changed = true
        self.border_color
      } else {
        None
      }
    None => None
  }
  let corner_radius = match self.corner_radius {
    Some(v) =>
      if !(prev.corner_radius is Some(p) && p == v) {
        changed = true
        self.corner_radius
      } else {
        None
      }
    None => None
  }
  let hidden = match self.hidden {
    Some(v) =>
      if !(prev.hidden is Some(p) && p == v) {
        changed = true
        self.hidden
      } else {
        None
      }
    None => None
  }
  let clips = match self.clips {
    Some(v) =>
      if !(prev.clips is Some(p) && p == v) {
        changed = true
        self.clips
      } else {
        None
      }
    None => None
  }
  let pointer_events = match self.pointer_events {
    Some(v) =>
      if !(prev.pointer_events is Some(p) && p == v) {
        changed = true
        self.pointer_events
      } else {
        None
      }
    None => None
  }
  let user_select = match self.user_select {
    Some(v) =>
      if !(prev.user_select is Some(p) && p == v) {
        changed = true
        self.user_select
      } else {
        None
      }
    None => None
  }
  let scroll = match self.scroll {
    Some(v) =>
      if !(prev.scroll is Some(p) && p == v) {
        changed = true
        self.scroll
      } else {
        None
      }
    None => None
  }
  let touch_action = match self.touch_action {
    Some(v) =>
      if !(prev.touch_action is Some(p) && p == v) {
        changed = true
        self.touch_action
      } else {
        None
      }
    None => None
  }
  let focusable = match self.focusable {
    Some(v) =>
      if !(prev.focusable is Some(p) && p == v) {
        changed = true
        self.focusable
      } else {
        None
      }
    None => None
  }
  let focused_visual = match self.focused_visual {
    Some(_) as v => {
      changed = true
      v
    }
    None => None
  }
  let image_uri = match self.image_uri {
    Some(v) =>
      if !(prev.image_uri is Some(p) && p == v) {
        changed = true
        self.image_uri
      } else {
        None
      }
    None => None
  }
  let svg_uri = match self.svg_uri {
    Some(v) =>
      if !(prev.svg_uri is Some(p) && p == v) {
        changed = true
        self.svg_uri
      } else {
        None
      }
    None => None
  }
  let input_placeholder = match self.input_placeholder {
    Some(v) =>
      if !(prev.input_placeholder is Some(p) && p == v) {
        changed = true
        self.input_placeholder
      } else {
        None
      }
    None => None
  }
  let input_value = match self.input_value {
    Some(_) as v => {
      changed = true
      v
    }
    None => None
  }
  let input_editable = match self.input_editable {
    Some(v) =>
      if !(prev.input_editable is Some(p) && p == v) {
        changed = true
        self.input_editable
      } else {
        None
      }
    None => None
  }
  let input_secure = match self.input_secure {
    Some(v) =>
      if !(prev.input_secure is Some(p) && p == v) {
        changed = true
        self.input_secure
      } else {
        None
      }
    None => None
  }
  let input_multiline = match self.input_multiline {
    Some(v) =>
      if !(prev.input_multiline is Some(p) && p == v) {
        changed = true
        self.input_multiline
      } else {
        None
      }
    None => None
  }
  let input_selection = match self.input_selection {
    Some(_) as v => {
      changed = true
      v
    }
    None => None
  }
  let canvas_rgba = match self.canvas_rgba {
    Some(_) as v => {
      changed = true
      v
    }
    None => None
  }
  let canvas_draw_batch = match self.canvas_draw_batch {
    Some(_) as v => {
      changed = true
      v
    }
    None => None
  }
  let border_widths = match self.border_widths {
    Some(v) =>
      if !(prev.border_widths is Some(p) && p == v) {
        changed = true
        self.border_widths
      } else {
        None
      }
    None => None
  }
  let border_colors = match self.border_colors {
    Some(v) =>
      if !(prev.border_colors is Some(p) && p == v) {
        changed = true
        self.border_colors
      } else {
        None
      }
    None => None
  }
  let border_style = match self.border_style {
    Some(v) =>
      if !(prev.border_style is Some(p) && p == v) {
        changed = true
        self.border_style
      } else {
        None
      }
    None => None
  }
  let corner_radii = match self.corner_radii {
    Some(v) =>
      if !(prev.corner_radii is Some(p) && p == v) {
        changed = true
        self.corner_radii
      } else {
        None
      }
    None => None
  }
  let corner_continuous = match self.corner_continuous {
    Some(v) =>
      if !(prev.corner_continuous is Some(p) && p == v) {
        changed = true
        self.corner_continuous
      } else {
        None
      }
    None => None
  }
  let shadow = match self.shadow {
    Some(v) =>
      if !(prev.shadow is Some(p) && p == v) {
        changed = true
        self.shadow
      } else {
        None
      }
    None => None
  }
  let ring = match self.ring {
    Some(v) =>
      if !(prev.ring is Some(p) && p == v) {
        changed = true
        self.ring
      } else {
        None
      }
    None => None
  }
  let gradient = match self.gradient {
    Some(v) =>
      if !(prev.gradient is Some(p) && p == v) {
        changed = true
        self.gradient
      } else {
        None
      }
    None => None
  }
  let backdrop_blur = match self.backdrop_blur {
    Some(v) =>
      if !(prev.backdrop_blur is Some(p) && p == v) {
        changed = true
        self.backdrop_blur
      } else {
        None
      }
    None => None
  }
  let cursor = match self.cursor {
    Some(v) =>
      if !(prev.cursor is Some(p) && p == v) {
        changed = true
        self.cursor
      } else {
        None
      }
    None => None
  }
  let font_family = match self.font_family {
    Some(v) =>
      if !(prev.font_family is Some(p) && p == v) {
        changed = true
        self.font_family
      } else {
        None
      }
    None => None
  }
  let italic = match self.italic {
    Some(v) =>
      if !(prev.italic is Some(p) && p == v) {
        changed = true
        self.italic
      } else {
        None
      }
    None => None
  }
  let letter_spacing = match self.letter_spacing {
    Some(v) =>
      if !(prev.letter_spacing is Some(p) && p == v) {
        changed = true
        self.letter_spacing
      } else {
        None
      }
    None => None
  }
  let text_decoration = match self.text_decoration {
    Some(v) =>
      if !(prev.text_decoration is Some(p) && p == v) {
        changed = true
        self.text_decoration
      } else {
        None
      }
    None => None
  }
  let placeholder_color = match self.placeholder_color {
    Some(v) =>
      if !(prev.placeholder_color is Some(p) && p == v) {
        changed = true
        self.placeholder_color
      } else {
        None
      }
    None => None
  }
  let appearance_dark = match self.appearance_dark {
    Some(v) =>
      if !(prev.appearance_dark is Some(p) && p == v) {
        changed = true
        self.appearance_dark
      } else {
        None
      }
    None => None
  }
  let native_kind = match self.native_kind {
    Some(v) =>
      if !(prev.native_kind is Some(p) && p == v) {
        changed = true
        self.native_kind
      } else {
        None
      }
    None => None
  }
  let native_value = match self.native_value {
    Some(v) =>
      if !(prev.native_value is Some(p) && p == v) {
        changed = true
        self.native_value
      } else {
        None
      }
    None => None
  }
  let native_min = match self.native_min {
    Some(v) =>
      if !(prev.native_min is Some(p) && p == v) {
        changed = true
        self.native_min
      } else {
        None
      }
    None => None
  }
  let native_max = match self.native_max {
    Some(v) =>
      if !(prev.native_max is Some(p) && p == v) {
        changed = true
        self.native_max
      } else {
        None
      }
    None => None
  }
  let native_options = match self.native_options {
    Some(v) =>
      if !(prev.native_options is Some(p) && p == v) {
        changed = true
        self.native_options
      } else {
        None
      }
    None => None
  }
  let native_date_mode = match self.native_date_mode {
    Some(v) =>
      if !(prev.native_date_mode is Some(p) && p == v) {
        changed = true
        self.native_date_mode
      } else {
        None
      }
    None => None
  }
  let native_bezel = match self.native_bezel {
    Some(v) =>
      if !(prev.native_bezel is Some(p) && p == v) {
        changed = true
        self.native_bezel
      } else {
        None
      }
    None => None
  }
  let native_control_size = match self.native_control_size {
    Some(v) =>
      if !(prev.native_control_size is Some(p) && p == v) {
        changed = true
        self.native_control_size
      } else {
        None
      }
    None => None
  }
  let native_tint = match self.native_tint {
    Some(v) =>
      if !(prev.native_tint is Some(p) && p == v) {
        changed = true
        self.native_tint
      } else {
        None
      }
    None => None
  }
  (
    {
      text,
      text_spans,
      text_color,
      font_size,
      font_weight,
      line_height,
      text_align,
      max_lines,
      background,
      border_width,
      border_color,
      corner_radius,
      hidden,
      clips,
      pointer_events,
      user_select,
      scroll,
      touch_action,
      focusable,
      focused_visual,
      image_uri,
      svg_uri,
      input_placeholder,
      input_value,
      input_editable,
      input_secure,
      input_multiline,
      input_selection,
      canvas_rgba,
      canvas_draw_batch,
      border_widths,
      border_colors,
      border_style,
      corner_radii,
      corner_continuous,
      shadow,
      ring,
      gradient,
      backdrop_blur,
      cursor,
      font_family,
      italic,
      letter_spacing,
      text_decoration,
      placeholder_color,
      appearance_dark,
      native_kind,
      native_value,
      native_min,
      native_max,
      native_options,
      native_date_mode,
      native_bezel,
      native_control_size,
      native_tint,
    },
    changed,
  )
}
