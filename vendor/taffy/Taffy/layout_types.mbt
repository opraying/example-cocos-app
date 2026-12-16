/// - **Overlay**: builder-values — Core layout arena types (`NodeId`, `RunMode`, `RequestedAxis`, `SizingMode`, `AvailableSpace`, `SizeSpace`, `LayoutInput`, `LayoutOutput`, `LayoutBox`, `ClipRect`, `AxisStaticPosition`, `LeafContext`).

///|
/// Stable index into [`LayoutTree`]’s slab (taffy `NodeId` / host-layout `LayoutId`).
#valtype
#derive(Eq, Compare, Hash, Debug)
pub(all) struct NodeId {
  index : Int32
}

///|
/// `NodeId::from_index` layout helper.
#inline
pub fn NodeId::from_index(index : Int32) -> NodeId {
  { index, }
}

///|
/// `NodeId::key` layout helper.
#inline
pub fn NodeId::key(self : NodeId) -> Int32 {
  self.index
}

///|
/// How many distinct leaf `(LayoutInput, LayoutOutput)` pairs a node keeps
/// for [`LayoutTree::measures_as_before`].
pub const MEASURED : Int32 = 8

///|
/// Layout execution mode (taffy `RunMode`).
#derive(Eq, Debug)
pub(all) enum RunMode {
  PerformLayout
  ComputeSize
  PerformHiddenLayout
}

///|
/// Which axis size is requested during `ComputeSize` (taffy `RequestedAxis`).
#derive(Eq, Debug)
pub(all) enum RequestedAxis {
  Horizontal
  Vertical
  Both
}

///|
/// Format `RequestedAxis` using its debug representation.
pub impl Show for RequestedAxis with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Whether a node's own style sizes (`width`/`height`) apply or only content size
/// is measured (taffy `SizingMode`).
#derive(Eq, Debug)
pub(all) enum SizingMode {
  ContentSize
  InherentSize
}

///|
/// Format `SizingMode` using its debug representation.
pub impl Show for SizingMode with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Available space constraint in one axis (taffy `AvailableSpace`).
#derive(Eq, Debug)
pub(all) enum AvailableSpace {
  Definite(Double)
  MinContent
  MaxContent
}

///|
/// Two-axis available space passed into layout / measure passes.
#valtype
#derive(Eq, Debug)
pub(all) struct SizeSpace {
  width : AvailableSpace
  height : AvailableSpace
}

///|
/// `SizeSpace::definite` layout helper.
pub fn SizeSpace::definite(width~ : Double, height~ : Double) -> SizeSpace {
  { width: Definite(width), height: Definite(height), }
}

///|
/// Physical edge alignment for an out-of-flow box's static position in one axis.
#derive(Eq, Debug)
pub(all) enum AxisStaticEdge {
  Start
  End
  Center
}

///|
/// Format `AxisStaticEdge` using its debug representation.
pub impl Show for AxisStaticEdge with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Static-position rectangle and alignment in one physical axis (taffy `AxisStaticPosition`).
#valtype
#derive(Eq, Debug)
pub(all) struct AxisStaticPosition {
  area_start : Double
  area_end : Double
  edge : AxisStaticEdge
  safe : Bool
}

///|
/// Construct a point-aligned static position at `coord` aligned to `Start`.
pub fn AxisStaticPosition::point(coord : Double) -> AxisStaticPosition {
  { area_start: coord, area_end: coord, edge: Start, safe: false, }
}

///|
/// Construct a static position spanning `[area_start, area_end]` with `edge` alignment.
pub fn AxisStaticPosition::new(
  area_start~ : Double,
  area_end~ : Double,
  edge~ : AxisStaticEdge = Start,
  safe~ : Bool = false,
) -> AxisStaticPosition {
  { area_start, area_end, edge, safe, }
}

///|
/// Format `AxisStaticPosition` using its debug representation.
pub impl Show for AxisStaticPosition with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Local overflow clip rect in border-box coordinates.
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct ClipRect {
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
/// Parent-relative unrounded layout box (taffy `Layout` parity, including scrollable content size).
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct LayoutBox {
  order : UInt32
  /// CSS z-index (stacking). Default 0.
  z_index : Int32
  x : Double
  y : Double
  width : Double
  height : Double
  /// Scrollable content extent width (matching W3C `scrollWidth` / Taffy `content_size.width`).
  content_width : Double
  /// Scrollable content extent height (matching W3C `scrollHeight` / Taffy `content_size.height`).
  content_height : Double
  /// Local clip rect (border-box origin) when overflow clips; None = visible.
  clip : ClipRect?
}

///|
/// `LayoutBox::new` layout helper.
pub fn LayoutBox::new() -> LayoutBox {
  {
    order: 0U,
    z_index: 0,
    x: 0.0,
    y: 0.0,
    width: 0.0,
    height: 0.0,
    content_width: 0.0,
    content_height: 0.0,
    clip: None,
  }
}

///|
/// `LayoutBox::with_order` layout helper.
pub fn LayoutBox::with_order(order : UInt32) -> LayoutBox {
  {
    order,
    z_index: 0,
    x: 0.0,
    y: 0.0,
    width: 0.0,
    height: 0.0,
    content_width: 0.0,
    content_height: 0.0,
    clip: None,
  }
}

///|
/// Return a copy of `self` with updated scrollable `content_width` and `content_height`.
pub fn LayoutBox::with_content_size(
  self : LayoutBox,
  content_width~ : Double,
  content_height~ : Double,
) -> LayoutBox {
  { ..self, content_width, content_height, }
}

///|
/// Inputs to a layout/measure pass (taffy `LayoutInput`).
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct LayoutInput {
  run_mode : RunMode
  sizing_mode : SizingMode
  axis : RequestedAxis
  available : SizeSpace
  /// Parent-resolved outer size (taffy `known_dimensions`); `None` = unknown.
  known_width : Double?
  known_height : Double?
  /// Containing block / parent size for percentage resolution; `None` falls back to `available`.
  parent_width : Double?
  parent_height : Double?
  /// Whether vertical margins can collapse with parent at top/bottom (Block layout).
  collapsible_top : Bool
  collapsible_bottom : Bool
}

///|
/// `LayoutInput::perform_layout` layout helper.
pub fn LayoutInput::perform_layout(available : SizeSpace) -> LayoutInput {
  {
    run_mode: PerformLayout,
    sizing_mode: InherentSize,
    axis: Both,
    available,
    known_width: None,
    known_height: None,
    parent_width: None,
    parent_height: None,
    collapsible_top: false,
    collapsible_bottom: false,
  }
}

///|
/// `LayoutInput::compute_size` layout helper.
pub fn LayoutInput::compute_size(available : SizeSpace) -> LayoutInput {
  {
    run_mode: ComputeSize,
    sizing_mode: InherentSize,
    axis: Both,
    available,
    known_width: None,
    known_height: None,
    parent_width: None,
    parent_height: None,
    collapsible_top: false,
    collapsible_bottom: false,
  }
}

///|
/// Construct a single-axis or dual-axis `ComputeSize` input for cache-friendly measurement.
pub fn LayoutInput::compute_size_axis(
  available : SizeSpace,
  axis : RequestedAxis,
  known_width~ : Double? = None,
  known_height~ : Double? = None,
  parent_width~ : Double? = None,
  parent_height~ : Double? = None,
  sizing_mode~ : SizingMode = InherentSize,
) -> LayoutInput {
  {
    run_mode: ComputeSize,
    sizing_mode,
    axis,
    available,
    known_width,
    known_height,
    parent_width,
    parent_height,
    collapsible_top: false,
    collapsible_bottom: false,
  }
}

///|
/// `LayoutInput::perform_layout_known` layout helper.
pub fn LayoutInput::perform_layout_known(
  available : SizeSpace,
  known_width : Double?,
  known_height : Double?,
) -> LayoutInput {
  {
    run_mode: PerformLayout,
    sizing_mode: InherentSize,
    axis: Both,
    available,
    known_width,
    known_height,
    parent_width: None,
    parent_height: None,
    collapsible_top: false,
    collapsible_bottom: false,
  }
}

///|
/// `LayoutInput::hidden` layout helper.
pub fn LayoutInput::hidden() -> LayoutInput {
  {
    run_mode: PerformHiddenLayout,
    sizing_mode: InherentSize,
    axis: Both,
    available: SizeSpace::definite(width=0.0, height=0.0),
    known_width: None,
    known_height: None,
    parent_width: None,
    parent_height: None,
    collapsible_top: false,
    collapsible_bottom: false,
  }
}

///|
/// Attach explicit containing-block parent dimensions for percentage resolution.
pub fn LayoutInput::with_parent_size(
  self : LayoutInput,
  parent_width : Double?,
  parent_height : Double?,
) -> LayoutInput {
  { ..self, parent_width, parent_height, }
}

///|
/// Set the `SizingMode` (`InherentSize` vs `ContentSize`) on `LayoutInput`.
pub fn LayoutInput::with_sizing_mode(
  self : LayoutInput,
  sizing_mode : SizingMode,
) -> LayoutInput {
  { ..self, sizing_mode, }
}

///|
/// Set the `RequestedAxis` (`Horizontal`, `Vertical`, or `Both`) on `LayoutInput`.
pub fn LayoutInput::with_axis(
  self : LayoutInput,
  axis : RequestedAxis,
) -> LayoutInput {
  { ..self, axis, }
}

///|
/// Set whether vertical margins can collapse with parent at top/bottom.
pub fn LayoutInput::with_collapsible_margins(
  self : LayoutInput,
  collapsible_top : Bool,
  collapsible_bottom : Bool,
) -> LayoutInput {
  { ..self, collapsible_top, collapsible_bottom, }
}

///|
/// Result of a layout/measure pass (taffy `LayoutOutput`).
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct LayoutOutput {
  width : Double
  height : Double
  /// Scrollable content extent width (W3C `scrollWidth` / Taffy `content_size.width`).
  content_width : Double
  /// Scrollable content extent height (W3C `scrollHeight` / Taffy `content_size.height`).
  content_height : Double
  /// Scrollable overflow rectangle relative to inner border box (physical axes).
  overflow_left : Double
  overflow_top : Double
  overflow_right : Double
  overflow_bottom : Double
  first_baseline : Double?
  /// Positive/negative collapsible top margin set (Block layout).
  top_margin_pos : Double
  top_margin_neg : Double
  /// Positive/negative collapsible bottom margin set (Block layout).
  bottom_margin_pos : Double
  bottom_margin_neg : Double
  /// Whether this block is empty/self-collapsing so top & bottom margins collapse through.
  margins_can_collapse_through : Bool
  /// Absolute/fixed candidates bubbling to a containing block.
  oof_candidates : Array[OofCandidate]
}

///|
let empty_oof_candidates : Array[OofCandidate] = []

///|
let zero_layout_output_singleton : LayoutOutput = {
  width: 0.0,
  height: 0.0,
  content_width: 0.0,
  content_height: 0.0,
  overflow_left: 0.0,
  overflow_top: 0.0,
  overflow_right: 0.0,
  overflow_bottom: 0.0,
  first_baseline: None,
  top_margin_pos: 0.0,
  top_margin_neg: 0.0,
  bottom_margin_pos: 0.0,
  bottom_margin_neg: 0.0,
  margins_can_collapse_through: false,
  oof_candidates: empty_oof_candidates,
}

///|
/// `LayoutOutput::zero` layout helper.
pub fn LayoutOutput::zero() -> LayoutOutput {
  zero_layout_output_singleton
}

///|
/// `LayoutOutput::hidden` layout helper.
pub fn LayoutOutput::hidden() -> LayoutOutput {
  zero_layout_output_singleton
}

///|
/// `LayoutOutput::new` layout helper.
pub fn LayoutOutput::new(width~ : Double, height~ : Double) -> LayoutOutput {
  {
    width,
    height,
    content_width: 0.0,
    content_height: 0.0,
    overflow_left: 0.0,
    overflow_top: 0.0,
    overflow_right: 0.0,
    overflow_bottom: 0.0,
    first_baseline: None,
    top_margin_pos: 0.0,
    top_margin_neg: 0.0,
    bottom_margin_pos: 0.0,
    bottom_margin_neg: 0.0,
    margins_can_collapse_through: false,
    oof_candidates: empty_oof_candidates,
  }
}

///|
/// `LayoutOutput::with_baseline` layout helper.
pub fn LayoutOutput::with_baseline(
  width~ : Double,
  height~ : Double,
  baseline : Double?,
) -> LayoutOutput {
  {
    width,
    height,
    content_width: 0.0,
    content_height: 0.0,
    overflow_left: 0.0,
    overflow_top: 0.0,
    overflow_right: 0.0,
    overflow_bottom: 0.0,
    first_baseline: baseline,
    top_margin_pos: 0.0,
    top_margin_neg: 0.0,
    bottom_margin_pos: 0.0,
    bottom_margin_neg: 0.0,
    margins_can_collapse_through: false,
    oof_candidates: empty_oof_candidates,
  }
}

///|
/// `LayoutOutput::with_first_baseline` layout helper.
pub fn LayoutOutput::with_first_baseline(
  self : LayoutOutput,
  first_baseline : Double?,
) -> LayoutOutput {
  { ..self, first_baseline, }
}

///|
/// Attach scrollable content size and overflow bounds to a `LayoutOutput`.
pub fn LayoutOutput::with_content_size(
  self : LayoutOutput,
  content_width~ : Double,
  content_height~ : Double,
) -> LayoutOutput {
  {
    ..self,
    content_width,
    content_height,
    overflow_right: if content_width > self.overflow_right {
      content_width
    } else {
      self.overflow_right
    },
    overflow_bottom: if content_height > self.overflow_bottom {
      content_height
    } else {
      self.overflow_bottom
    },
  }
}

///|
/// Attach full physical scrollable overflow rectangle and computed content dimensions.
pub fn LayoutOutput::with_overflow_rect(
  self : LayoutOutput,
  left : Double,
  top : Double,
  right : Double,
  bottom : Double,
  content_width : Double,
  content_height : Double,
) -> LayoutOutput {
  {
    ..self,
    content_width,
    content_height,
    overflow_left: left,
    overflow_top: top,
    overflow_right: right,
    overflow_bottom: bottom,
  }
}

///|
/// Attach block-axis collapsible margin metadata to a `LayoutOutput`.
pub fn LayoutOutput::with_collapsible_margins(
  self : LayoutOutput,
  top_margin_pos : Double,
  top_margin_neg : Double,
  bottom_margin_pos : Double,
  bottom_margin_neg : Double,
  margins_can_collapse_through : Bool,
) -> LayoutOutput {
  {
    ..self,
    top_margin_pos,
    top_margin_neg,
    bottom_margin_pos,
    bottom_margin_neg,
    margins_can_collapse_through,
  }
}

///|
/// `LayoutOutput::with_oof` layout helper.
pub fn LayoutOutput::with_oof(
  self : LayoutOutput,
  oof_candidates : ArrayView[OofCandidate],
) -> LayoutOutput {
  { ..self, oof_candidates: owned_oof(oof_candidates), }
}

///|
/// Owned copy of `oof`, sharing the canonical empty array (as
/// `LayoutOutput::new` already does) instead of allocating one per layout.
fn owned_oof(oof : ArrayView[OofCandidate]) -> Array[OofCandidate] {
  if oof.length() == 0 {
    empty_oof_candidates
  } else {
    oof.to_owned()
  }
}

///|
/// One-allocation equivalent of
/// `LayoutOutput::new(..).with_first_baseline(..).with_overflow_rect(..).with_oof(..)`
/// used by the container algorithms' final output.
fn layout_output_box(
  width : Double,
  height : Double,
  first_baseline : Double?,
  left : Double,
  top : Double,
  right : Double,
  bottom : Double,
  content_width : Double,
  content_height : Double,
  oof : ArrayView[OofCandidate],
) -> LayoutOutput {
  {
    width,
    height,
    content_width,
    content_height,
    overflow_left: left,
    overflow_top: top,
    overflow_right: right,
    overflow_bottom: bottom,
    first_baseline,
    top_margin_pos: 0.0,
    top_margin_neg: 0.0,
    bottom_margin_pos: 0.0,
    bottom_margin_neg: 0.0,
    margins_can_collapse_through: false,
    oof_candidates: owned_oof(oof),
  }
}

///|
/// Resolved border for table collapse paint (width + style + color).
#valtype
#derive(Eq, Debug)
pub(all) struct TableBorderPaint {
  width : Double
  style : BorderStyle
  color : UInt32
}

///|
/// `TableBorderPaint::zero` layout helper.
pub fn TableBorderPaint::zero() -> TableBorderPaint {
  { width: 0.0, style: BorderNone, color: DEFAULT_BORDER_COLOR, }
}

///|
/// `TableBorderPaint::from_style` layout helper.
pub fn TableBorderPaint::from_style(
  width : Double,
  style : BorderStyle,
  color : UInt32,
) -> TableBorderPaint {
  { width, style, color, }
}

///|
/// Per-cell table paint hints stamped by `compute_table_layout`.
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct TableCellPaintInfo {
  /// Separate+empty-cells:Hide on an empty cell → suppress bg/border paint.
  suppress_chrome : Bool
  border_top : TableBorderPaint
  border_right : TableBorderPaint
  border_bottom : TableBorderPaint
  border_left : TableBorderPaint
}

///|
/// `TableCellPaintInfo::default` layout helper.
pub fn TableCellPaintInfo::default() -> TableCellPaintInfo {
  {
    suppress_chrome: false,
    border_top: TableBorderPaint::zero(),
    border_right: TableBorderPaint::zero(),
    border_bottom: TableBorderPaint::zero(),
    border_left: TableBorderPaint::zero(),
  }
}

///|
/// Grid / table metadata (taffy `DetailedLayoutInfo`).
#derive(Eq, Debug)
pub(all) enum DetailedLayoutInfo {
  DetailedNone
  TableCellPaint(TableCellPaintInfo)
  DetailedGrid(DetailedGridInfo)
}

///|
/// Leaf measure context stored on a node (stands in for Rust `LayoutTree<C>`).
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct LeafContext {
  text : String
}

///|
/// `LeafContext::new` layout helper.
pub fn LeafContext::new(text~ : String) -> LeafContext {
  { text, }
}

///|
/// Format `NodeId` using its debug representation.
pub impl Show for NodeId with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Format `LayoutBox` using its debug representation.
pub impl Show for LayoutBox with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Format `ClipRect` using its debug representation.
pub impl Show for ClipRect with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Format `LayoutOutput` using its debug representation.
pub impl Show for LayoutOutput with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}
