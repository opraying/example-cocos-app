///|
/// Layout conversion helpers and `StylePatch` lowering for `@Taffy.LayoutStyle`.

///|
fn css_length_to_taffy_dim(
  len : @TailwindTokens.CssLength,
  viewport_w : Double,
  viewport_h : Double,
) -> @Taffy.Dimension {
  match len {
    Auto | None_ | Raw(_) => @Taffy.Dimension::auto()
    Points(px) => @Taffy.Dimension::length(px)
    Percent(pct) => @Taffy.Dimension::percent(pct / 100.0)
    Ch(v) => @Taffy.Dimension::length(v * 8.0)
    Screen | Svw | Lvw | Dvw => @Taffy.Dimension::length(viewport_w)
    Svh | Lvh | Dvh => @Taffy.Dimension::length(viewport_h)
    MinContent => @Taffy.Dimension::min_content()
    MaxContent => @Taffy.Dimension::max_content()
    FitContent => @Taffy.Dimension::fit_content_keyword()
  }
}

///|
fn css_length_to_edge_px(
  len : @TailwindTokens.CssLength?,
  fallback : Double,
) -> Double {
  match len {
    Some(Points(px)) => px
    Some(Ch(v)) => v * 8.0
    _ => fallback
  }
}

///|
fn css_length_to_edge_dim(
  len : @TailwindTokens.CssLength?,
  fallback : @Taffy.Dimension,
) -> @Taffy.Dimension {
  match len {
    Some(Points(px)) => @Taffy.Dimension::length(px)
    Some(Percent(pct)) => @Taffy.Dimension::percent(pct / 100.0)
    Some(Ch(v)) => @Taffy.Dimension::length(v * 8.0)
    Some(Auto) => @Taffy.Dimension::auto()
    _ => fallback
  }
}

///|
fn tw_display_to_taffy(d : @TailwindTokens.Display) -> @Taffy.LayoutDisplay {
  match d {
    NoneDisplay => @Taffy.LayoutDisplay::DisplayNone
    Flex | InlineFlex => @Taffy.LayoutDisplay::Flex
    Grid | InlineGrid => @Taffy.LayoutDisplay::Grid
    Block | Inline | InlineBlock => @Taffy.LayoutDisplay::Block
    FlowRoot => @Taffy.LayoutDisplay::FlowRoot
    Table => @Taffy.LayoutDisplay::Table
    TableRow => @Taffy.LayoutDisplay::TableRow
    TableCell => @Taffy.LayoutDisplay::TableCell
    Contents => @Taffy.LayoutDisplay::Flex
  }
}

///|
fn tw_position_to_taffy(p : @TailwindTokens.Position) -> @Taffy.Position {
  match p {
    Static => @Taffy.Position::Static
    Relative => @Taffy.Position::Relative
    Absolute => @Taffy.Position::Absolute
    Fixed => @Taffy.Position::Fixed
    Sticky => @Taffy.Position::Sticky
  }
}

///|
fn tw_flex_dir_to_taffy(
  d : @TailwindTokens.FlexDirection,
) -> @Taffy.FlexDirection {
  match d {
    Row => @Taffy.FlexDirection::Row
    RowReverse => @Taffy.FlexDirection::RowReverse
    Column => @Taffy.FlexDirection::Column
    ColumnReverse => @Taffy.FlexDirection::ColumnReverse
  }
}

///|
fn tw_flex_wrap_to_taffy(w : @TailwindTokens.FlexWrap) -> @Taffy.FlexWrap {
  match w {
    NoWrap => @Taffy.FlexWrap::NoWrap
    Wrap => @Taffy.FlexWrap::Wrap
    WrapReverse => @Taffy.FlexWrap::WrapReverse
  }
}

///|
fn tw_align_items_to_taffy(a : @TailwindTokens.AlignItems) -> @Taffy.AlignItems {
  match a {
    FlexStart => @Taffy.AlignItems::FlexStart
    Center => @Taffy.AlignItems::Center
    FlexEnd => @Taffy.AlignItems::FlexEnd
    Stretch => @Taffy.AlignItems::Stretch
    Baseline => @Taffy.AlignItems::Baseline
  }
}

///|
fn tw_align_self_to_taffy(a : @TailwindTokens.AlignSelf) -> @Taffy.AlignItems? {
  match a {
    Auto => None
    FlexStart => Some(@Taffy.AlignItems::FlexStart)
    Center => Some(@Taffy.AlignItems::Center)
    FlexEnd => Some(@Taffy.AlignItems::FlexEnd)
    Stretch => Some(@Taffy.AlignItems::Stretch)
    Baseline => Some(@Taffy.AlignItems::Baseline)
  }
}

///|
fn tw_align_content_to_taffy(
  a : @TailwindTokens.AlignContent,
) -> @Taffy.AlignContent {
  match a {
    FlexStart => @Taffy.AlignContent::FlexStart
    Center => @Taffy.AlignContent::Center
    FlexEnd => @Taffy.AlignContent::FlexEnd
    SpaceBetween => @Taffy.AlignContent::SpaceBetween
    SpaceAround => @Taffy.AlignContent::SpaceAround
    SpaceEvenly => @Taffy.AlignContent::SpaceEvenly
    Stretch => @Taffy.AlignContent::Stretch
  }
}

///|
fn tw_justify_to_taffy(
  j : @TailwindTokens.JustifyContent,
) -> @Taffy.AlignContent {
  match j {
    FlexStart => @Taffy.AlignContent::FlexStart
    Center => @Taffy.AlignContent::Center
    FlexEnd => @Taffy.AlignContent::FlexEnd
    SpaceBetween => @Taffy.AlignContent::SpaceBetween
    SpaceAround => @Taffy.AlignContent::SpaceAround
    SpaceEvenly => @Taffy.AlignContent::SpaceEvenly
    Stretch => @Taffy.AlignContent::Stretch
    Normal => @Taffy.AlignContent::Normal
  }
}

///|
fn tw_overflow_to_taffy(
  o : @TailwindTokens.OverflowMode,
) -> @Taffy.LayoutOverflow {
  match o {
    Visible => @Taffy.LayoutOverflow::Visible
    Hidden => @Taffy.LayoutOverflow::Hidden
    Clip => @Taffy.LayoutOverflow::Clip
    Scroll | Auto => @Taffy.LayoutOverflow::Scroll
  }
}

///|
fn tw_track_to_taffy(t : @TailwindTokens.GridTrackSpec) -> @Taffy.GridTrackSize {
  match t {
    Fr(v) => @Taffy.GridTrackSize::fr(v)
    Px(v) => @Taffy.GridTrackSize::length(v)
    Percent(p) => @Taffy.GridTrackSize::percent(p / 100.0)
    Auto => @Taffy.GridTrackSize::auto()
  }
}

///|
fn tw_grid_flow_to_taffy(
  f : @TailwindTokens.GridAutoFlowSpec,
) -> @Taffy.GridAutoFlow {
  match f {
    Row => @Taffy.GridAutoFlow::Row
    Column => @Taffy.GridAutoFlow::Column
    RowDense => @Taffy.GridAutoFlow::RowDense
    ColumnDense => @Taffy.GridAutoFlow::ColumnDense
  }
}

///|
priv struct LayoutStyleBuf {
  mut display : @Taffy.LayoutDisplay
  mut position : @Taffy.Position
  mut box_sizing : @Taffy.BoxSizing
  mut flex_direction : @Taffy.FlexDirection
  mut flex_wrap : @Taffy.FlexWrap
  writing_direction : @Taffy.WritingDirection
  mut flex_grow : Double
  mut flex_shrink : Double
  mut flex_basis : @Taffy.Dimension
  mut align_items : @Taffy.AlignItems
  mut align_self : @Taffy.AlignItems?
  mut align_content : @Taffy.AlignContent
  mut justify_content : @Taffy.AlignContent
  mut width : @Taffy.Dimension
  mut height : @Taffy.Dimension
  mut min_width : @Taffy.Dimension
  mut max_width : @Taffy.Dimension
  mut min_height : @Taffy.Dimension
  mut max_height : @Taffy.Dimension
  mut aspect_ratio : Double?
  mut padding : @Taffy.Edges
  mut padding_dim : @Taffy.InsetEdges?
  mut margin : @Taffy.Edges
  mut margin_dim : @Taffy.InsetEdges?
  mut margin_auto : @Taffy.MarginAutos
  mut row_gap : Double
  mut row_gap_dim : @Taffy.Dimension?
  mut column_gap : Double
  mut column_gap_dim : @Taffy.Dimension?
  mut inset : @Taffy.InsetEdges
  mut border : @Taffy.Edges
  mut grid_template_columns : Array[@Taffy.GridTrackSize]
  mut grid_template_rows : Array[@Taffy.GridTrackSize]
  mut grid_auto_flow : @Taffy.GridAutoFlow
  mut grid_column_start : @Taffy.GridLine
  mut grid_column_end : @Taffy.GridLine
  mut grid_row_start : @Taffy.GridLine
  mut grid_row_end : @Taffy.GridLine
  mut overflow_x : @Taffy.LayoutOverflow
  mut overflow_y : @Taffy.LayoutOverflow
  mut z_index : Int32
  mut opacity : Double
  mut has_transform : Bool
  mut has_filter : Bool
}

///|
fn LayoutStyleBuf::new(
  base : @Taffy.LayoutStyle,
  default_row : Bool,
  default_align_center : Bool,
  rtl : Bool,
) -> LayoutStyleBuf {
  {
    display: base.display,
    position: base.position,
    box_sizing: base.box_sizing,
    flex_direction: if default_row {
      @Taffy.FlexDirection::Row
    } else {
      @Taffy.FlexDirection::Column
    },
    flex_wrap: base.flex_wrap,
    writing_direction: if rtl {
      @Taffy.WritingDirection::Rtl
    } else {
      @Taffy.WritingDirection::Ltr
    },
    flex_grow: base.flex_grow,
    // CSS initial value: flex items shrink (`min-width: auto` still protects content).
    flex_shrink: 1.0,
    flex_basis: base.flex_basis,
    align_items: if default_align_center {
      @Taffy.AlignItems::Center
    } else {
      @Taffy.AlignItems::Stretch
    },
    align_self: base.align_self,
    align_content: base.align_content,
    justify_content: base.justify_content,
    width: base.width,
    height: base.height,
    min_width: @Taffy.Dimension::length(0.0),
    max_width: base.max_width,
    min_height: @Taffy.Dimension::length(0.0),
    max_height: base.max_height,
    aspect_ratio: base.aspect_ratio,
    padding: base.padding,
    padding_dim: base.padding_dim,
    margin: base.margin,
    margin_dim: base.margin_dim,
    margin_auto: base.margin_auto,
    row_gap: base.row_gap,
    row_gap_dim: base.row_gap_dim,
    column_gap: base.column_gap,
    column_gap_dim: base.column_gap_dim,
    inset: base.inset,
    border: base.border,
    grid_template_columns: base.grid_template_columns,
    grid_template_rows: base.grid_template_rows,
    grid_auto_flow: base.grid_auto_flow,
    grid_column_start: base.grid_column_start,
    grid_column_end: base.grid_column_end,
    grid_row_start: base.grid_row_start,
    grid_row_end: base.grid_row_end,
    overflow_x: base.overflow_x,
    overflow_y: base.overflow_y,
    z_index: base.z_index,
    opacity: base.opacity,
    has_transform: base.has_transform,
    has_filter: base.has_filter,
  }
}

///|
fn LayoutStyleBuf::finish(
  self : LayoutStyleBuf,
  base : @Taffy.LayoutStyle,
) -> @Taffy.LayoutStyle {
  {
    ..base,
    display: self.display,
    position: self.position,
    box_sizing: self.box_sizing,
    flex_direction: self.flex_direction,
    flex_wrap: self.flex_wrap,
    writing_direction: self.writing_direction,
    flex_grow: self.flex_grow,
    flex_shrink: self.flex_shrink,
    flex_basis: self.flex_basis,
    align_items: self.align_items,
    align_self: self.align_self,
    align_content: self.align_content,
    justify_content: self.justify_content,
    width: self.width,
    height: self.height,
    min_width: self.min_width,
    max_width: self.max_width,
    min_height: self.min_height,
    max_height: self.max_height,
    aspect_ratio: self.aspect_ratio,
    padding: self.padding,
    padding_dim: self.padding_dim,
    margin: self.margin,
    margin_dim: self.margin_dim,
    margin_auto: self.margin_auto,
    row_gap: self.row_gap,
    row_gap_dim: self.row_gap_dim,
    column_gap: self.column_gap,
    column_gap_dim: self.column_gap_dim,
    inset: self.inset,
    border: self.border,
    grid_template_columns: self.grid_template_columns,
    grid_template_rows: self.grid_template_rows,
    grid_auto_flow: self.grid_auto_flow,
    grid_column_start: self.grid_column_start,
    grid_column_end: self.grid_column_end,
    grid_row_start: self.grid_row_start,
    grid_row_end: self.grid_row_end,
    overflow_x: self.overflow_x,
    overflow_y: self.overflow_y,
    z_index: self.z_index,
    opacity: self.opacity,
    has_transform: self.has_transform,
    has_filter: self.has_filter,
  }
}

///|
fn LayoutStyleBuf::apply_patch(
  self : LayoutStyleBuf,
  patch : StylePatch,
  viewport_w : Double,
  viewport_h : Double,
) -> Unit {
  if patch.width is Override(l) {
    self.width = css_length_to_taffy_dim(l, viewport_w, viewport_h)
  }
  if patch.height is Override(l) {
    self.height = css_length_to_taffy_dim(l, viewport_w, viewport_h)
  }
  if patch.min_width is Override(l) {
    self.min_width = css_length_to_taffy_dim(l, viewport_w, viewport_h)
  }
  if patch.max_width is Override(l) {
    self.max_width = css_length_to_taffy_dim(l, viewport_w, viewport_h)
  }
  if patch.min_height is Override(l) {
    self.min_height = css_length_to_taffy_dim(l, viewport_w, viewport_h)
  }
  if patch.max_height is Override(l) {
    self.max_height = css_length_to_taffy_dim(l, viewport_w, viewport_h)
  }
  if patch.padding is Override(e) {
    self.padding = e
    self.padding_dim = None
  }
  if patch.margin is Override(e) {
    self.margin = e
    self.margin_dim = None
  }
  if patch.gap_row is Override(v) {
    self.row_gap = v
    self.row_gap_dim = None
  }
  if patch.gap_col is Override(v) {
    self.column_gap = v
    self.column_gap_dim = None
  }
  if patch.flex_direction is Override(d) {
    self.flex_direction = tw_flex_dir_to_taffy(d)
  }
  if patch.flex_grow is Override(g) {
    self.flex_grow = g
  }
  if patch.flex_shrink is Override(s) {
    self.flex_shrink = s
  }
  if patch.align_items is Override(a) {
    self.align_items = tw_align_items_to_taffy(a)
  }
  if patch.justify_content is Override(j) {
    self.justify_content = tw_justify_to_taffy(j)
  }
  if patch.flex_wrap is Override(w) {
    self.flex_wrap = tw_flex_wrap_to_taffy(w)
  }
}
