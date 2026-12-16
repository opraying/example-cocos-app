/// - **Overlay**: builder-values — Consumer-neutral `ResolvedStyle` container covering layout, typography, colors, borders, shadows, filters, transforms, SVG, and interactivity.

///|
/// Consumer-neutral resolved style produced by evaluating a `CompiledClassList` against a `TwContext`.
#derive(Eq, Debug)
pub(all) struct ResolvedStyle {
  // Layout & Positioning
  mut display : Display?
  mut position : Position?
  mut box_sizing : BoxSizing?
  mut order : Int32?
  mut z_index : Int32
  mut width : CssLength?
  mut height : CssLength?
  mut min_width : CssLength?
  mut max_width : CssLength?
  mut min_height : CssLength?
  mut max_height : CssLength?
  mut aspect_ratio : Double?
  mut margin_top : CssLength?
  mut margin_right : CssLength?
  mut margin_bottom : CssLength?
  mut margin_left : CssLength?
  mut margin_start : CssLength?
  mut margin_end : CssLength?
  mut padding_top : CssLength?
  mut padding_right : CssLength?
  mut padding_bottom : CssLength?
  mut padding_left : CssLength?
  mut padding_start : CssLength?
  mut padding_end : CssLength?
  mut safe_area_top : Bool
  mut safe_area_right : Bool
  mut safe_area_bottom : Bool
  mut safe_area_left : Bool
  mut row_gap : CssLength?
  mut column_gap : CssLength?
  mut top : CssLength?
  mut right : CssLength?
  mut bottom : CssLength?
  mut left : CssLength?
  mut inset_start : CssLength?
  mut inset_end : CssLength?
  // Flex & Grid
  mut flex_direction : FlexDirection?
  mut flex_wrap : FlexWrap?
  mut flex_grow : Double?
  mut flex_shrink : Double?
  mut flex_basis : CssLength?
  mut align_items : AlignItems?
  mut align_self : AlignSelf?
  mut align_content : AlignContent?
  mut justify_content : JustifyContent?
  mut justify_items : String?
  mut justify_self : String?
  mut place_content : String?
  mut place_items : String?
  mut place_self : String?
  mut grid_cols : Int32?
  mut grid_rows : Int32?
  mut grid_cols_subgrid : Bool
  mut grid_rows_subgrid : Bool
  mut grid_auto_cols : String?
  mut grid_auto_rows : String?
  mut col_span : Int32?
  mut row_span : Int32?
  mut grid_col_start : Int32?
  mut grid_row_start : Int32?
  mut grid_col_end : Int32?
  mut grid_row_end : Int32?
  mut grid_auto_flow : GridAutoFlowSpec?
  mut grid_col_tracks : Array[GridTrackSpec]?
  mut grid_row_tracks : Array[GridTrackSpec]?
  // Typography
  mut text_color : RgbaColor?
  mut font_size : Double?
  mut font_weight : Int32?
  mut font_family : String?
  mut font_variant_numeric : String?
  mut italic : Bool?
  mut line_height : Double?
  mut line_height_points : Double?
  mut line_height_em : Double?
  mut letter_spacing : Double?
  mut letter_spacing_em : Double?
  mut own_text_mask : Int32
  mut text_align : TextAlign?
  mut text_decoration : TextDecoration?
  mut text_decoration_color : RgbaColor?
  mut text_decoration_style : String?
  mut text_decoration_thickness : String?
  mut underline_offset : String?
  mut text_indent : CssLength?
  mut vertical_align : String?
  mut overflow_wrap : String?
  mut word_break : String?
  mut text_wrap : String?
  mut text_transform : TextTransform?
  mut truncate : Bool
  mut ellipsize : EllipsizeMode?
  mut white_space : WhiteSpace?
  mut number_of_lines : Int32?
  // Background & Gradients
  mut background_color : RgbaColor
  mut gradient : GradientSpec?
  mut background_image : String?
  // Borders, Radii, Outlines
  mut border_sides : BorderSides?
  mut border_width : Double
  mut border_color : RgbaColor
  mut corner_radii : CornerRadiiSpec?
  mut border_radius : Double
  mut outline : OutlineSpec?
  mut outline_width : Double
  mut outline_offset : Double
  mut outline_color : RgbaColor
  // Shadows, Filters, Masks, Opacity
  mut box_shadows : Array[BoxShadowSpec]
  mut box_shadow : String?
  mut text_shadow : String?
  mut mask_image : String?
  mut filter : FilterSpec?
  mut filter_css : String?
  mut backdrop_filter : FilterSpec?
  mut backdrop_filter_css : String?
  mut backdrop_blur : Double?
  mut opacity : Double
  // Transforms, Transitions & Animations
  mut transforms : Array[TransformOp]
  mut transform_origin : String?
  mut transition : TransitionSpec?
  mut transition_property : String?
  mut transition_timing : String?
  mut animation : String?
  // SVG, Media & Visual Effects
  mut fill : String?
  mut stroke : String?
  mut stroke_width : String?
  mut object_fit : String?
  mut object_position : String?
  mut mix_blend_mode : String?
  mut isolation : String?
  mut accent_color : String?
  mut caret_color : String?
  // Overflow & Interactivity & Container & Custom Props
  mut overflow_x : OverflowMode?
  mut overflow_y : OverflowMode?
  mut overflow_hidden : Bool
  mut hidden : Bool
  mut cursor : CursorStyleSpec?
  mut pointer_events : PointerEvents?
  mut user_select : Bool?
  mut user_select_mode : UserSelect?
  mut appearance : String?
  mut resize : String?
  mut will_change : String?
  mut is_container : Bool
  mut container_name : String?
  custom_props : Map[String, String]
}

///|
/// Construct a default unstyled `ResolvedStyle`.
pub fn ResolvedStyle::default() -> ResolvedStyle {
  {
    display: None,
    position: None,
    box_sizing: None,
    order: None,
    z_index: 0,
    width: None,
    height: None,
    min_width: None,
    max_width: None,
    min_height: None,
    max_height: None,
    aspect_ratio: None,
    margin_top: None,
    margin_right: None,
    margin_bottom: None,
    margin_left: None,
    margin_start: None,
    margin_end: None,
    padding_top: None,
    padding_right: None,
    padding_bottom: None,
    padding_left: None,
    padding_start: None,
    padding_end: None,
    safe_area_top: false,
    safe_area_right: false,
    safe_area_bottom: false,
    safe_area_left: false,
    row_gap: None,
    column_gap: None,
    top: None,
    right: None,
    bottom: None,
    left: None,
    inset_start: None,
    inset_end: None,
    flex_direction: None,
    flex_wrap: None,
    flex_grow: None,
    flex_shrink: None,
    flex_basis: None,
    align_items: None,
    align_self: None,
    align_content: None,
    justify_content: None,
    justify_items: None,
    justify_self: None,
    place_content: None,
    place_items: None,
    place_self: None,
    grid_cols: None,
    grid_rows: None,
    grid_cols_subgrid: false,
    grid_rows_subgrid: false,
    grid_auto_cols: None,
    grid_auto_rows: None,
    col_span: None,
    row_span: None,
    grid_col_start: None,
    grid_row_start: None,
    grid_col_end: None,
    grid_row_end: None,
    grid_auto_flow: None,
    grid_col_tracks: None,
    grid_row_tracks: None,
    text_color: None,
    font_size: None,
    font_weight: None,
    font_family: None,
    font_variant_numeric: None,
    italic: None,
    line_height: None,
    line_height_points: None,
    line_height_em: None,
    letter_spacing: None,
    letter_spacing_em: None,
    own_text_mask: 0,
    text_align: None,
    text_decoration: None,
    text_decoration_color: None,
    text_decoration_style: None,
    text_decoration_thickness: None,
    underline_offset: None,
    text_indent: None,
    vertical_align: None,
    overflow_wrap: None,
    word_break: None,
    text_wrap: None,
    text_transform: None,
    truncate: false,
    ellipsize: None,
    white_space: None,
    number_of_lines: None,
    background_color: RgbaColor::transparent(),
    gradient: None,
    background_image: None,
    border_sides: None,
    border_width: 0.0,
    border_color: RgbaColor::black(),
    corner_radii: None,
    border_radius: 0.0,
    outline: None,
    outline_width: 0.0,
    outline_offset: 0.0,
    outline_color: RgbaColor::black(),
    box_shadows: [],
    box_shadow: None,
    text_shadow: None,
    mask_image: None,
    filter: None,
    filter_css: None,
    backdrop_filter: None,
    backdrop_filter_css: None,
    backdrop_blur: None,
    opacity: 1.0,
    transforms: [],
    transform_origin: None,
    transition: None,
    transition_property: None,
    transition_timing: None,
    animation: None,
    fill: None,
    stroke: None,
    stroke_width: None,
    object_fit: None,
    object_position: None,
    mix_blend_mode: None,
    isolation: None,
    accent_color: None,
    caret_color: None,
    overflow_x: None,
    overflow_y: None,
    overflow_hidden: false,
    hidden: false,
    cursor: None,
    pointer_events: None,
    user_select: None,
    user_select_mode: None,
    appearance: None,
    resize: None,
    will_change: None,
    is_container: false,
    container_name: None,
    custom_props: Map([]),
  }
}

///|
/// Return `true` when any edge requests additive safe-area padding (`p-safe`, `px-safe`, `py-safe`, `pt-safe`, `pr-safe`, `pb-safe`, `pl-safe`, `ps-safe`, `pe-safe`).
pub fn ResolvedStyle::has_safe_area_padding(self : ResolvedStyle) -> Bool {
  self.safe_area_top ||
  self.safe_area_right ||
  self.safe_area_bottom ||
  self.safe_area_left
}

///|
/// Return the resolved line-height in pixels using `font_size` (or `16.0` when unset)
/// for multiplier and `em` line-heights.
pub fn ResolvedStyle::resolved_line_height_points(
  self : ResolvedStyle,
  fallback_font_size~ : Double = 16.0,
) -> Double? {
  let size = match self.font_size {
    Some(s) if s > 0.0 => s
    _ => if fallback_font_size > 0.0 { fallback_font_size } else { 16.0 }
  }
  match self.line_height_points {
    Some(p) => Some(p)
    None =>
      match self.line_height_em {
        Some(em) => Some(em * size)
        None =>
          match self.line_height {
            Some(m) => Some(m * size)
            None => None
          }
      }
  }
}

///|
/// Return the resolved letter-spacing in pixels using `font_size` (or `fallback_font_size`,
/// default `14.0`) for `em` tracking utilities such as `tracking-[-0.02em]`.
pub fn ResolvedStyle::resolved_letter_spacing_points(
  self : ResolvedStyle,
  fallback_font_size~ : Double = 14.0,
) -> Double? {
  match self.letter_spacing_em {
    Some(em) => {
      let size = match self.font_size {
        Some(s) if s > 0.0 => s
        _ => if fallback_font_size > 0.0 { fallback_font_size } else { 14.0 }
      }
      Some(em * size)
    }
    None => self.letter_spacing
  }
}
