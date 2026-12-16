/// - **Overlay**: builder-values — Full CSS `LayoutStyle` descriptor (Flex, Grid, Block, Table, Out-of-Flow, Sticky, WritingMode, Overflow).

///|
/// Taffy/`LayoutTree` display mode. `DisplayNone` maps to taffy `Display::None`
/// (MoonBit reserves bare `None` for options).
#derive(Eq, Debug)
pub(all) enum LayoutDisplay {
  DisplayNone
  Flex
  Block
  Grid
  FlowRoot
  /// CSS `display: table` (auto table layout lite).
  Table
  /// CSS `display: table-row`.
  TableRow
  /// CSS `display: table-cell`.
  TableCell
  /// CSS `display: table-caption`.
  TableCaption
  /// CSS `display: table-header-group` (thead).
  TableHeaderGroup
  /// CSS `display: table-row-group` (tbody).
  TableRowGroup
  /// CSS `display: table-footer-group` (tfoot).
  TableFooterGroup
  /// CSS `display: table-column` (col). No principal box; width seeds tracks.
  TableColumn
  /// CSS `display: table-column-group` (colgroup).
  TableColumnGroup
}

///|
/// Length used by layout style size / flex-basis / grid track fields
/// (taffy 0.16 `Dimension` + `fr` + intrinsic sizing keywords).
#derive(Eq, Debug)
pub(all) enum Dimension {
  Auto
  Length(Double)
  Percent(Double)
  /// CSS `fr` flexible length (grid track sizing). Treat as Auto outside grid.
  Fr(Double)
  /// CSS `min-content` intrinsic sizing keyword.
  MinContent
  /// CSS `max-content` intrinsic sizing keyword.
  MaxContent
  /// CSS `fit-content(<length>)` bounded intrinsic sizing function.
  FitContent(Double)
  /// CSS `fit-content(<percentage>)` bounded intrinsic sizing function (fraction `0.0..=1.0`).
  FitContentPercent(Double)
  /// CSS `fit-content` keyword (clamped to available stretch size).
  FitContentKeyword
  /// CSS `stretch` sizing keyword.
  Stretch
  /// CSS `content` keyword (`flex-basis: content` — size based on item's content, ignoring width/height).
  Content
  /// CSS `calc(...)` expression identified by an integer handle resolved via `LayoutTree::set_calc_resolver`.
  Calc(Int32)
}

///|
/// `Dimension::auto` layout helper.
pub fn Dimension::auto() -> Dimension {
  Auto
}

///|
/// `Dimension::length` layout helper.
pub fn Dimension::length(v : Double) -> Dimension {
  Length(v)
}

///|
/// `Dimension::percent` layout helper.
pub fn Dimension::percent(v : Double) -> Dimension {
  Percent(v)
}

///|
/// `Dimension::fr` layout helper.
pub fn Dimension::fr(v : Double) -> Dimension {
  Fr(v)
}

///|
/// Construct `Dimension::MinContent`.
pub fn Dimension::min_content() -> Dimension {
  MinContent
}

///|
/// Construct `Dimension::MaxContent`.
pub fn Dimension::max_content() -> Dimension {
  MaxContent
}

///|
/// Construct `Dimension::FitContent(v)` (`fit-content(<length>)`).
pub fn Dimension::fit_content(v : Double) -> Dimension {
  FitContent(v)
}

///|
/// Construct `Dimension::FitContentPercent(v)` (`fit-content(<percentage>)`).
pub fn Dimension::fit_content_percent(v : Double) -> Dimension {
  FitContentPercent(v)
}

///|
/// Construct `Dimension::FitContentKeyword` (bare `fit-content` keyword).
pub fn Dimension::fit_content_keyword() -> Dimension {
  FitContentKeyword
}

///|
/// Construct `Dimension::Stretch` (`stretch` keyword).
pub fn Dimension::stretch() -> Dimension {
  Stretch
}

///|
/// Construct `Dimension::Calc(id)` resolved via `LayoutTree::set_calc_resolver`.
pub fn Dimension::calc(id : Int32) -> Dimension {
  Calc(id)
}

///|
/// Fixed points length (taffy `CompactLength::LENGTH_TAG`), for boundary checks.
pub fn Dimension::is_fixed_length(self : Dimension) -> Bool {
  match self {
    Length(_) => true
    Auto
    | Percent(_)
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch
    | Content
    | Calc(_) => false
  }
}

///|
/// CSS `box-sizing` (`border-box` vs `content-box`).
#derive(Eq, Debug)
pub(all) enum BoxSizing {
  BorderBox
  ContentBox
}

///|
/// Format `BoxSizing` using its debug representation.
pub impl Show for BoxSizing with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
#derive(Eq, Debug)
pub(all) enum AlignItems {
  Stretch
  FlexStart
  FlexEnd
  Center
  Baseline
  Normal
  Start
  End
  SelfStart
  SelfEnd
  SafeStart
  SafeEnd
  SafeFlexStart
  SafeFlexEnd
  SafeCenter
  SafeSelfStart
  SafeSelfEnd
}

///|
/// `AlignItems::is_baseline` layout helper.
pub fn AlignItems::is_baseline(self : AlignItems) -> Bool {
  match self {
    Baseline => true
    _ => false
  }
}

///|
/// Writing direction for style equality with `unstyled_layout` (direction ignored).
#derive(Eq, Debug)
pub(all) enum WritingDirection {
  Ltr
  Rtl
}

///|
/// `WritingDirection::is_rtl` layout helper.
pub fn WritingDirection::is_rtl(self : WritingDirection) -> Bool {
  match self {
    Rtl => true
    Ltr => false
  }
}

///|
/// CSS writing-mode lite. Vertical modes stubbed (no axis swap yet).
#derive(Eq, Debug)
pub(all) enum WritingMode {
  HorizontalTb
  VerticalRl
  VerticalLr
}

///|
/// `WritingMode::is_horizontal` layout helper.
pub fn WritingMode::is_horizontal(self : WritingMode) -> Bool {
  match self {
    HorizontalTb => true
    VerticalRl | VerticalLr => false
  }
}

///|
/// CSS flex-wrap (taffy 0.16 `FlexWrap`, including Flexbox Level 2 `Balanced`).
#derive(Eq, Debug)
pub(all) enum FlexWrap {
  NoWrap
  Wrap
  WrapReverse
  /// CSS Flexbox Level 2 `flex-wrap: balance`.
  Balanced
  /// CSS Flexbox Level 2 `flex-wrap: balance wrap-reverse`.
  BalanceReverse
}

///|
/// `FlexWrap::is_wrap` layout helper.
pub fn FlexWrap::is_wrap(self : FlexWrap) -> Bool {
  match self {
    NoWrap => false
    Wrap | WrapReverse | Balanced | BalanceReverse => true
  }
}

///|
/// Return `true` when `self` uses CSS Flexbox Level 2 balanced line wrapping.
pub fn FlexWrap::is_balanced(self : FlexWrap) -> Bool {
  match self {
    Balanced | BalanceReverse => true
    NoWrap | Wrap | WrapReverse => false
  }
}

///|
/// Return `true` when `self` reverses the cross-axis line stacking order (`WrapReverse` / `BalanceReverse`).
pub fn FlexWrap::is_reverse(self : FlexWrap) -> Bool {
  match self {
    WrapReverse | BalanceReverse => true
    NoWrap | Wrap | Balanced => false
  }
}

///|
/// CSS align-content (taffy AlignContentKeyword + `Normal` + `Safe*` overflow protection).
#derive(Eq, Debug)
pub(all) enum AlignContent {
  Stretch
  FlexStart
  FlexEnd
  Center
  SpaceBetween
  SpaceAround
  SpaceEvenly
  Start
  End
  Normal
  SafeStart
  SafeEnd
  SafeFlexStart
  SafeFlexEnd
  SafeCenter
}

///|
/// CSS `text-align` legacy block alignment (`Auto`, `LegacyLeft`, `LegacyRight`, `LegacyCenter`).
#derive(Eq, Debug)
pub(all) enum TextAlign {
  Auto
  LegacyLeft
  LegacyRight
  LegacyCenter
}

///|
/// Format `TextAlign` using its debug representation.
pub impl Show for TextAlign with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// CSS `contain` bitflags (`size`, `inline-size`, `layout`, `style`, `paint`).
#valtype
#derive(Eq, Debug)
pub(all) struct Contain {
  size : Bool
  inline_size : Bool
  layout : Bool
  style : Bool
  paint : Bool
}

///|
/// Format `Contain` using its debug representation.
pub impl Show for Contain with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Layout engine style for [`LayoutTree`] nodes.
///
/// Subset of taffy 0.15 `Style` plus host-layout RN defaults. Visual props stay in
/// `style`. The thin façade still uses [`FlexStyle`]; convert with
/// [`LayoutStyle::from_flex`].

///|
/// CSS `float` (taffy style/float.rs). Lite: Left/Right only.
/// Named `CssFloat` — MoonBit reserves `Float`.
#derive(Eq, Debug)
pub(all) enum CssFloat {
  FloatNone
  FloatLeft
  FloatRight
}

///|
/// CSS `clear`.
#derive(Eq, Debug)
pub(all) enum Clear {
  ClearNone
  ClearLeft
  ClearRight
  ClearBoth
}

///|
/// CSS overflow lite (clipping). `Scroll` treated like Hidden for clip rects.
#derive(Eq, Debug)
pub(all) enum LayoutOverflow {
  Visible
  Hidden
  Clip
  Scroll
}

///|

///|
/// Which margin sides are `auto` (point values in `margin` ignored when true).
#valtype
#derive(Eq, Debug)
pub(all) struct MarginAutos {
  left : Bool
  right : Bool
  top : Bool
  bottom : Bool
}

///|
/// `MarginAutos::none` layout helper.
pub fn MarginAutos::none() -> MarginAutos {
  { left: false, right: false, top: false, bottom: false, }
}

///|

///|
/// CSS `border-collapse` for tables (lite).
#derive(Eq, Debug)
pub(all) enum BorderCollapse {
  Separate
  Collapse
}

///|
/// CSS caption-side (tables). Default Top.
#derive(Eq, Debug)
pub(all) enum CaptionSide {
  Top
  Bottom
}

///|
/// CSS vertical-align for table cells (lite). Default Baseline≈Top stub.
#derive(Eq, Debug)
pub(all) enum VerticalAlign {
  Top
  Middle
  Bottom
  Baseline
}

///|
/// CSS table-layout. Default Auto.
#derive(Eq, Debug)
pub(all) enum TableLayout {
  TableAuto
  TableFixed
}

///|
/// CSS empty-cells (tables, separate borders). Default Show.
#derive(Eq, Debug)
pub(all) enum EmptyCells {
  Show
  Hide
}

///|
/// CSS visibility. Default Visible.
/// `Collapse` on table-row / table-column frees used track size but keeps
/// ghost sizing for the other axis (lite).
#derive(Eq, Debug)
pub(all) enum Visibility {
  Visible
  Hidden
  Collapse
}

///|
/// CSS border-style (table collapse conflict lite). Default Solid.
#derive(Eq, Debug)
pub(all) enum BorderStyle {
  BorderNone
  BorderHidden
  Dotted
  Dashed
  Solid
  Double
  Groove
  Ridge
  Inset
  Outset
}

///|
/// CSS `grid-auto-flow`: primary placement axis + optional `dense` packing.
#derive(Eq, Debug)
pub(all) enum GridAutoFlow {
  Row
  Column
  RowDense
  ColumnDense
}

///|
/// `GridAutoFlow::is_column` layout helper.
pub fn GridAutoFlow::is_column(self : GridAutoFlow) -> Bool {
  match self {
    Column | ColumnDense => true
    Row | RowDense => false
  }
}

///|
/// `GridAutoFlow::is_dense` layout helper.
pub fn GridAutoFlow::is_dense(self : GridAutoFlow) -> Bool {
  match self {
    RowDense | ColumnDense => true
    Row | Column => false
  }
}

///|
/// Parse CSS `grid-auto-flow` (`row`, `column`, `dense`, `row dense`, `column dense`).
pub fn GridAutoFlow::parse(raw : StringView) -> GridAutoFlow? {
  let s = raw.trim().to_lower().to_owned()
  if s == "row" {
    Some(Row)
  } else if s == "column" || s == "col" {
    Some(Column)
  } else if s == "dense" || s == "row dense" || s == "row-dense" {
    Some(RowDense)
  } else if s == "column dense" ||
    s == "col dense" ||
    s == "col-dense" ||
    s == "column-dense" {
    Some(ColumnDense)
  } else {
    None
  }
}

///|
/// CSS Grid line placement (`grid-column-start` / `grid-column-end` / etc.).
#derive(Eq, Debug)
pub(all) enum GridLine {
  GridLineAuto
  /// 1-based line index; negative values count from the end of the explicit grid (`-1` = last line).
  GridLineIndex(Int32)
  /// `span N` (`N >= 1`).
  GridLineSpan(Int32)
  /// Named grid line `<ident>` with 1-based occurrence (`0` = bare custom-ident, `1` = explicit 1st, `-1` = last).
  GridLineNamed(String, Int32)
  /// Named grid line span `span N <ident>` (`N >= 1`).
  GridLineNamedSpan(String, Int32)
}

///|
/// `GridLine::auto` layout helper.
pub fn GridLine::auto() -> GridLine {
  GridLineAuto
}

///|
/// `GridLine::line` layout helper.
pub fn GridLine::line(index : Int32) -> GridLine {
  if index == 0 {
    GridLineAuto
  } else {
    GridLineIndex(index)
  }
}

///|
/// `GridLine::span` layout helper.
pub fn GridLine::span(count : Int32) -> GridLine {
  GridLineSpan(@TaffyKernel.grid_normalize_span(count))
}

///|
/// `GridLine::named` layout helper.
pub fn GridLine::named(name : String, occurrence~ : Int32 = 1) -> GridLine {
  GridLineNamed(name, if occurrence == 0 { 1 } else { occurrence })
}

///|
/// Rectangular named grid area from `grid-template-areas` (0-based track bounds `[start, end)`).
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct GridTemplateArea {
  name : String
  row_start : Int32
  row_end : Int32
  column_start : Int32
  column_end : Int32
}

///|
/// `GridTemplateArea::new` layout helper.
pub fn GridTemplateArea::new(
  name~ : String,
  row_start~ : Int32,
  row_end~ : Int32,
  column_start~ : Int32,
  column_end~ : Int32,
) -> GridTemplateArea {
  { name, row_start, row_end, column_start, column_end, }
}

///|
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct LayoutStyle {
  display : LayoutDisplay
  /// Main-axis direction (flex-direction). host-layout unstyled default: [`Column`].
  flex_direction : FlexDirection
  flex_wrap : FlexWrap
  writing_direction : WritingDirection
  /// CSS writing-mode (vertical stub).
  writing_mode : WritingMode
  flex_grow : Double
  /// host-layout / RN default **0**, not CSS/taffy **1**.
  flex_shrink : Double
  flex_basis : Dimension
  width : Dimension
  height : Dimension
  min_width : Dimension
  min_height : Dimension
  max_width : Dimension
  max_height : Dimension
  padding : Edges
  margin : Edges
  gap : Double
  row_gap : Double
  column_gap : Double
  justify_content : AlignContent
  /// Grid inline-axis item default alignment (`justify-items`). Default `Normal`.
  justify_items : AlignItems
  /// Grid / OOF inline-axis self alignment (`justify-self`). `None` = `auto`.
  justify_self : AlignItems?
  align_items : AlignItems
  align_content : AlignContent
  /// `None` = `align-self: auto`.
  align_self : AlignItems?
  /// CSS `box-sizing` (`BorderBox` default, or `ContentBox`).
  box_sizing : BoxSizing
  /// Classic scrollbar gutter width reserved when `overflow` is `Scroll`.
  scrollbar_width : Double
  /// Minimum flex line count (`flex-line-count`) for `FlexWrap::Balanced`.
  flex_line_count : Int32?
  /// CSS float (lite).
  css_float : CssFloat
  clear : Clear
  /// Explicit grid column tracks (Length / Percent / Fr / Auto / minmax / repeat).
  grid_template_columns : Array[GridTrackSize]
  /// Explicit grid row tracks (Length / Percent / Fr / Auto / minmax / repeat).
  grid_template_rows : Array[GridTrackSize]
  /// Implicit grid column track sizing list (`grid-auto-columns`, cycled).
  grid_auto_columns : Array[GridTrackSize]
  /// Implicit grid row track sizing list (`grid-auto-rows`, cycled).
  grid_auto_rows : Array[GridTrackSize]
  /// Named grid areas (`grid-template-areas`).
  grid_template_areas : Array[GridTemplateArea]
  /// Explicit column grid line names (`0..=col_n`).
  grid_template_column_names : Array[Array[String]]
  /// Explicit row grid line names (`0..=row_n`).
  grid_template_row_names : Array[Array[String]]
  /// Grid auto-placement flow (`row` / `column` / `row dense` / `column dense`).
  grid_auto_flow : GridAutoFlow
  /// Item column start/end placement.
  grid_column_start : GridLine
  grid_column_end : GridLine
  /// Item row start/end placement.
  grid_row_start : GridLine
  grid_row_end : GridLine
  /// Named grid area target (`grid-area: <ident>`).
  grid_area : String?
  /// CSS position (scaffold).
  position : Position
  /// CSS inset (top/right/bottom/left).
  inset : InsetEdges
  /// CSS z-index (stacking lite). Default 0.
  z_index : Int32
  /// CSS opacity (1.0 = opaque). Values < 1 establish a stacking context.
  opacity : Double
  /// Lite stand-in for non-none transform (full matrix later).
  has_transform : Bool
  /// Lite stand-in for non-none filter (creates Fixed CB like transform).
  has_filter : Bool
  /// CSS overflow-x / overflow-y (clipping lite).
  overflow_x : LayoutOverflow
  overflow_y : LayoutOverflow
  /// CSS aspect-ratio (width/height). None = auto.
  aspect_ratio : Double?
  /// Replaced-element natural width (img/video lite). None = unknown.
  intrinsic_width : Double?
  /// Replaced-element natural height. None = unknown.
  intrinsic_height : Double?
  /// CSS margin:auto flags (horizontal centering / flex main distribute).
  margin_auto : MarginAutos
  /// CSS scroll-padding (scroller optimal viewing / sticky inset).
  scroll_padding : Edges
  /// CSS scroll-margin (sticky/snap target margin lite).
  scroll_margin : Edges
  /// CSS border-collapse (tables). Default Separate.
  border_collapse : BorderCollapse
  /// CSS border widths (table/cell collapse sizing lite).
  border : Edges
  /// HTML colspan on table cells (lite). Default 1.
  colspan : Int32
  /// HTML rowspan on table cells (lite). Default 1.
  rowspan : Int32
  /// CSS caption-side (tables). Default Top.
  caption_side : CaptionSide
  /// CSS vertical-align (table cells lite). Default Baseline.
  vertical_align : VerticalAlign
  /// CSS table-layout. Default Auto.
  table_layout : TableLayout
  /// CSS empty-cells (separate borders). Default Show.
  empty_cells : EmptyCells
  /// CSS visibility. Default Visible.
  visibility : Visibility
  /// CSS border-style (uniform; table collapse conflict lite). Default Solid.
  border_style : BorderStyle
  /// CSS border-color (uniform; table collapse conflict lite). Default black.
  border_color : UInt32
  /// Optional dimension-typed padding edges (`Percent`/`Calc`/`Length`); `None` uses pixel `padding`.
  padding_dim : InsetEdges?
  /// Optional dimension-typed margin edges (`Percent`/`Calc`/`Length`); `None` uses pixel `margin`.
  margin_dim : InsetEdges?
  /// Optional dimension-typed border edges (`Percent`/`Calc`/`Length`); `None` uses pixel `border`.
  border_dim : InsetEdges?
  /// Optional dimension-typed row gap (`Percent`/`Calc`/`Length`); `None` uses pixel `row_gap`.
  row_gap_dim : Dimension?
  /// Optional dimension-typed column gap (`Percent`/`Calc`/`Length`); `None` uses pixel `column_gap`.
  column_gap_dim : Dimension?
  /// CSS `text-align` legacy block child alignment.
  text_align : TextAlign
  /// CSS `contain` flags (`size`, `inline-size`, `layout`, `style`, `paint`).
  contain : Contain
  /// Marks this item as a CSS table box for intrinsic sizing / alignment rules.
  item_is_table : Bool
  /// Marks this item as a replaced element (e.g. `<img>`, `<canvas>`) for aspect-ratio / sizing rules.
  item_is_replaced : Bool
}

///|
let default_edges_zero_singleton : Edges = {
  top: 0.0,
  right: 0.0,
  bottom: 0.0,
  left: 0.0,
}

///|
let default_inset_auto_singleton : InsetEdges = {
  top: Auto,
  right: Auto,
  bottom: Auto,
  left: Auto,
}

///|
let default_margin_autos_singleton : MarginAutos = {
  top: false,
  right: false,
  bottom: false,
  left: false,
}

///|
let default_empty_tracks : Array[GridTrackSize] = []

///|
let default_empty_areas : Array[GridTemplateArea] = []

///|
let default_empty_line_names : Array[Array[String]] = []

///|
let default_contain_none_singleton : Contain = {
  size: false,
  inline_size: false,
  layout: false,
  style: false,
  paint: false,
}

///|
let default_layout_style_singleton : LayoutStyle = {
  display: Flex,
  flex_direction: Column,
  flex_wrap: NoWrap,
  writing_direction: Ltr,
  writing_mode: HorizontalTb,
  flex_grow: 0.0,
  flex_shrink: 0.0,
  flex_basis: Auto,
  width: Auto,
  height: Auto,
  min_width: Length(0.0),
  min_height: Length(0.0),
  max_width: Auto,
  max_height: Auto,
  padding: default_edges_zero_singleton,
  margin: default_edges_zero_singleton,
  gap: 0.0,
  row_gap: 0.0,
  column_gap: 0.0,
  justify_content: FlexStart,
  justify_items: Normal,
  justify_self: None,
  align_items: Stretch,
  align_content: Stretch,
  align_self: None,
  box_sizing: BorderBox,
  scrollbar_width: 0.0,
  flex_line_count: None,
  css_float: FloatNone,
  clear: ClearNone,
  grid_template_columns: default_empty_tracks,
  grid_template_rows: default_empty_tracks,
  grid_auto_columns: default_empty_tracks,
  grid_auto_rows: default_empty_tracks,
  grid_template_areas: default_empty_areas,
  grid_template_column_names: default_empty_line_names,
  grid_template_row_names: default_empty_line_names,
  grid_auto_flow: Row,
  grid_column_start: GridLineAuto,
  grid_column_end: GridLineAuto,
  grid_row_start: GridLineAuto,
  grid_row_end: GridLineAuto,
  grid_area: None,
  position: Relative,
  inset: default_inset_auto_singleton,
  z_index: 0,
  opacity: 1.0,
  has_transform: false,
  has_filter: false,
  overflow_x: Visible,
  overflow_y: Visible,
  aspect_ratio: None,
  intrinsic_width: None,
  intrinsic_height: None,
  margin_auto: default_margin_autos_singleton,
  scroll_padding: default_edges_zero_singleton,
  scroll_margin: default_edges_zero_singleton,
  border_collapse: Separate,
  border: default_edges_zero_singleton,
  colspan: 1,
  rowspan: 1,
  caption_side: Top,
  vertical_align: Baseline,
  table_layout: TableAuto,
  empty_cells: Show,
  visibility: Visible,
  border_style: Solid,
  border_color: DEFAULT_BORDER_COLOR,
  padding_dim: None,
  margin_dim: None,
  border_dim: None,
  row_gap_dim: None,
  column_gap_dim: None,
  text_align: Auto,
  contain: default_contain_none_singleton,
  item_is_table: false,
  item_is_replaced: false,
}

///|
let css_default_layout_style_singleton : LayoutStyle = {
  ..default_layout_style_singleton,
  flex_direction: Row,
  flex_shrink: 1.0,
  min_width: Auto,
  min_height: Auto,
  position: Static,
  align_items: Normal,
  justify_items: Normal,
  align_content: Normal,
  justify_content: Normal,
}

///|
/// Unstyled default layout (flex column, `flex_shrink: 0`), writing direction `Ltr`.
pub fn LayoutStyle::unstyled_layout() -> LayoutStyle {
  default_layout_style_singleton
}

///|
/// Default new-node style: same as unstyled RN flex column.
pub fn LayoutStyle::default() -> LayoutStyle {
  default_layout_style_singleton
}

///|
/// CSS / upstream `taffy-0.16.0` `Style::DEFAULT`:
/// `flex_direction: Row`, `flex_shrink: 1.0`, `min_width: Auto`, `min_height: Auto`,
/// `position: Static`, `align_items: Normal`, `justify_items: Normal`,
/// `align_content: Normal`, `justify_content: Normal`.
pub fn LayoutStyle::css_default() -> LayoutStyle {
  css_default_layout_style_singleton
}
