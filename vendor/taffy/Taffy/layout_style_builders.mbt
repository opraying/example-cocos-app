/// - **Overlay**: builder-values — `LayoutStyle` convenience constructors and `0.2.0` CSS Box/Grid/Flex builders (`with_box_sizing`, `with_scrollbar_width`, `with_justify_items`, `with_justify_self`, `with_grid_auto_columns`, `with_grid_auto_rows`, `with_flex_line_count`).

///|
/// Bridge from the MVP flex façade style into a flex `LayoutStyle`.
pub fn LayoutStyle::from_flex(flex : FlexStyle) -> LayoutStyle {
  fn dim(v : Double?) -> Dimension {
    match v {
      Some(x) => Length(x)
      None => Auto
    }
  }

  let justify : AlignContent = match flex.justify_content {
    Start => FlexStart
    Center => Center
    End => FlexEnd
    SpaceBetween => SpaceBetween
  }
  let align : AlignItems = match flex.align_items {
    Start => FlexStart
    Center => Center
    End => FlexEnd
    Stretch => Stretch
  }
  {
    ..LayoutStyle::unstyled_layout(),
    display: Flex,
    flex_direction: flex.direction,
    flex_grow: flex.flex_grow,
    flex_shrink: flex.flex_shrink,
    width: dim(flex.width),
    height: dim(flex.height),
    min_width: dim(flex.min_width),
    min_height: dim(flex.min_height),
    max_width: dim(flex.max_width),
    max_height: dim(flex.max_height),
    padding: flex.padding,
    margin: flex.margin,
    gap: flex.gap,
    row_gap: flex.gap,
    column_gap: flex.gap,
    justify_content: justify,
    align_items: align,
  }
}

///|
fn LayoutStyle::clone_with(
  self : LayoutStyle,
  display : LayoutDisplay,
  flex_direction : FlexDirection,
  flex_wrap : FlexWrap,
  writing_direction : WritingDirection,
  writing_mode : WritingMode,
  flex_grow : Double,
  flex_shrink : Double,
  flex_basis : Dimension,
  width : Dimension,
  height : Dimension,
  min_width : Dimension,
  min_height : Dimension,
  max_width : Dimension,
  max_height : Dimension,
  padding : Edges,
  margin : Edges,
  gap : Double,
  align_items : AlignItems,
  align_content : AlignContent,
  align_self : AlignItems?,
  css_float : CssFloat,
  clear : Clear,
  grid_template_columns : Array[GridTrackSize],
  grid_template_rows : Array[GridTrackSize],
  position : Position,
  inset : InsetEdges,
  z_index : Int32,
  opacity : Double,
  has_transform : Bool,
  has_filter : Bool,
  overflow_x : LayoutOverflow,
  overflow_y : LayoutOverflow,
  aspect_ratio : Double?,
  intrinsic_width : Double?,
  intrinsic_height : Double?,
  margin_auto : MarginAutos,
  scroll_padding : Edges,
  scroll_margin : Edges,
  border_collapse : BorderCollapse,
  border : Edges,
) -> LayoutStyle {
  {
    ..self,
    display,
    flex_direction,
    flex_wrap,
    writing_direction,
    writing_mode,
    flex_grow,
    flex_shrink,
    flex_basis,
    width,
    height,
    min_width,
    min_height,
    max_width,
    max_height,
    padding,
    margin,
    gap,
    align_items,
    align_content,
    align_self,
    css_float,
    clear,
    grid_template_columns,
    grid_template_rows,
    position,
    inset,
    z_index,
    opacity,
    has_transform,
    has_filter,
    overflow_x,
    overflow_y,
    aspect_ratio,
    intrinsic_width,
    intrinsic_height,
    margin_auto,
    scroll_padding,
    scroll_margin,
    border_collapse,
    border,
  }
}

///|
/// `LayoutStyle::with_gap` layout helper.
pub fn LayoutStyle::with_gap(self : LayoutStyle, gap : Double) -> LayoutStyle {
  { ..self, gap, row_gap: gap, column_gap: gap, }
}

///|
/// `LayoutStyle::with_row_gap` layout helper.
pub fn LayoutStyle::with_row_gap(
  self : LayoutStyle,
  row_gap : Double,
) -> LayoutStyle {
  if row_gap == 0.0 && self.gap != 0.0 {
    { ..self, gap: 0.0, row_gap, }
  } else {
    { ..self, row_gap, }
  }
}

///|
/// `LayoutStyle::with_column_gap` layout helper.
pub fn LayoutStyle::with_column_gap(
  self : LayoutStyle,
  column_gap : Double,
) -> LayoutStyle {
  if column_gap == 0.0 && self.gap != 0.0 {
    { ..self, gap: 0.0, column_gap, }
  } else {
    { ..self, column_gap, }
  }
}

///|
/// Set `box-sizing` (`BorderBox` or `ContentBox`).
pub fn LayoutStyle::with_box_sizing(
  self : LayoutStyle,
  box_sizing : BoxSizing,
) -> LayoutStyle {
  { ..self, box_sizing, }
}

///|
/// Set classic scrollbar gutter width (reserved on `Overflow::Scroll` axes).
pub fn LayoutStyle::with_scrollbar_width(
  self : LayoutStyle,
  scrollbar_width : Double,
) -> LayoutStyle {
  { ..self, scrollbar_width, }
}

///|
/// Set container inline-axis default item alignment (`justify-items`).
pub fn LayoutStyle::with_justify_items(
  self : LayoutStyle,
  justify_items : AlignItems,
) -> LayoutStyle {
  { ..self, justify_items, }
}

///|
/// Set item inline-axis self alignment (`justify-self`).
pub fn LayoutStyle::with_justify_self(
  self : LayoutStyle,
  justify_self : AlignItems?,
) -> LayoutStyle {
  { ..self, justify_self, }
}

///|
/// Set implicit grid column track sizing list (`grid-auto-columns`).
pub fn LayoutStyle::with_grid_auto_columns(
  self : LayoutStyle,
  grid_auto_columns : ArrayView[GridTrackSize],
) -> LayoutStyle {
  { ..self, grid_auto_columns: grid_auto_columns.to_owned(), }
}

///|
/// Set implicit grid row track sizing list (`grid-auto-rows`).
pub fn LayoutStyle::with_grid_auto_rows(
  self : LayoutStyle,
  grid_auto_rows : ArrayView[GridTrackSize],
) -> LayoutStyle {
  { ..self, grid_auto_rows: grid_auto_rows.to_owned(), }
}

///|
/// Set minimum line count for `FlexWrap::Balanced` (`flex-line-count`).
pub fn LayoutStyle::with_flex_line_count(
  self : LayoutStyle,
  flex_line_count : Int32?,
) -> LayoutStyle {
  { ..self, flex_line_count, }
}

///|
/// Convenience style with fixed `width` and `height` in points.
pub fn LayoutStyle::fixed(width : Double, height : Double) -> LayoutStyle {
  { ..LayoutStyle::default(), width: Length(width), height: Length(height), }
}

///|
/// Convenience style for a horizontal flex container (`display: Flex`, `flex_direction: Row`).
pub fn LayoutStyle::flex_row() -> LayoutStyle {
  { ..LayoutStyle::default(), display: Flex, flex_direction: Row, }
}

///|
/// Convenience style for a vertical flex container (`display: Flex`, `flex_direction: Column`).
pub fn LayoutStyle::flex_column() -> LayoutStyle {
  { ..LayoutStyle::default(), display: Flex, flex_direction: Column, }
}
