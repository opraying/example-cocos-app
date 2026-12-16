/// - **Overlay**: builder-values — Virtualized list state descriptors (`ListEdges`, `ListSlot`, `ListBlocks`, `ListStickyRange`, `ListContentStyle`, `ListWindowUpdate`).

///|
/// Headless virtualized list bookkeeping types (`ListEdges`, `ListSlot`,
/// `ListBlocks`, `ListContentStyle`, `ListViewability`, `ListCellSlot`).

///|
/// How far beyond the viewport cells are kept rendered, in viewports.
pub const LIST_OVERSCAN : Double = 1.0

///|
/// Default `loadMoreThreshold`, in viewports.
pub const LIST_END_THRESHOLD : Double = 1.0

///|
/// Default `loadMoreAtStartThreshold`, in viewports.
pub const LIST_START_THRESHOLD : Double = 1.0

///|
/// How far a reported offset may be from a pinned one and still count as
/// the same (platforms round offsets to pixels).
pub const LIST_PIN_SLACK : Double = 1.0

///|
/// Cell node key sentinel (`u32::MAX` in Rust) until the runtime creates it.
pub const LIST_CELL_NONE : UInt32 = 0xFFFFFFFFU

///|
/// Props a list in its parent's viewport ignores ([`ignored`] bits).
pub const LIST_IGNORED_INVERTED : UInt32 = 1U << 0

///|
pub const LIST_IGNORED_FOLLOW_END : UInt32 = 1U << 1

///|
pub const LIST_IGNORED_ON_SCROLL : UInt32 = 1U << 3

///|
pub const LIST_IGNORED_SCROLL_VALUE : UInt32 = 1U << 4

///|
pub const LIST_IGNORED_REFRESH : UInt32 = 1U << 5

///|
pub const LIST_IGNORED_BEHAVIOR : UInt32 = 1U << 6

///|
pub const LIST_IGNORED_SCROLLBAR : UInt32 = 1U << 7

///|
/// `viewport` changed after the list was made.
pub const LIST_IGNORED_VIEWPORT : UInt32 = 1U << 8

///|
/// Which of a list's load-more events a window update raises.
#derive(Eq, Debug)
pub(all) struct ListEdges {
  mut end : Bool
  mut start : Bool
}

///|
/// `ListEdges::default` layout helper.
pub fn ListEdges::default() -> ListEdges {
  { end: false, start: false, }
}

///|
/// A recycling slot: one cell node, bound to at most one item.
#derive(Debug)
pub(all) struct ListSlot {
  mut cell : UInt32
  mut index : UInt32?
  mut rendered : UInt32?
  mut requested : UInt32?
}

///|
/// `ListSlot::empty` layout helper.
pub fn ListSlot::empty() -> ListSlot {
  { cell: LIST_CELL_NONE, index: None, rendered: None, requested: None, }
}

///|
/// True when the cell shows its assigned item, so its size and position
/// belong to that item.
pub fn ListSlot::ready(self : ListSlot) -> UInt32? {
  match (self.index, self.rendered) {
    (Some(i), Some(r)) =>
      if i == r && self.cell != LIST_CELL_NONE {
        Some(i)
      } else {
        None
      }
    _ => None
  }
}

///|
/// A non-recycled cell: the header, footer or empty placeholder.
#derive(Eq, Debug)
pub(all) struct ListExtra {
  mut cell : UInt32
  mut size : Double
}

///|
/// `ListExtra::none` layout helper.
pub fn ListExtra::none() -> ListExtra {
  { cell: LIST_CELL_NONE, size: 0.0, }
}

///|
fn ListExtra::present(self : ListExtra) -> Bool {
  self.cell != LIST_CELL_NONE
}

///|
/// Which extra cell.
#derive(Eq, Debug)
pub(all) enum ListExtraKind {
  ListExtraKindHeader
  ListExtraKindFooter
  ListExtraKindEmpty
}

///|
fn ListExtraKind::index(self : ListExtraKind) -> Int32 {
  match self {
    ListExtraKindHeader => 0
    ListExtraKindFooter => 1
    ListExtraKindEmpty => 2
  }
}

///|
/// Where the blocks of a list's content start, in natural coordinates.
#valtype
#derive(Eq, Debug)
pub(all) struct ListBlocks {
  header : Double
  /// The first item row (or the empty placeholder).
  body : Double
  footer : Double
  /// Content length: everything plus the end padding.
  total : Double
}

///|
/// A scroll the core asked the platform for, not yet reflected in the
/// offsets it reports.
#derive(Eq, Debug)
pub(all) enum ListPendingScroll {
  ListPendingScrollBy(Double)
  ListPendingScrollTo(Double)
}

///|
/// Where the platform's reported `offset` ends up once the `pending`
/// scrolls (issued, not applied yet) are applied.
pub fn list_replay_pending(
  offset : Double,
  pending : ArrayView[(UInt32, ListPendingScroll)],
) -> Double {
  let mut at = offset
  for p in pending {
    let (_, scroll) = p
    match scroll {
      ListPendingScrollBy(d) => at = at + d
      ListPendingScrollTo(t) => at = t
    }
  }
  at
}

///|
/// The view a `viewport="parent"` list is virtualized against.
#valtype
#derive(Eq, Debug)
pub(all) struct ListOuter {
  view : UInt32
  /// It scrolls (a scroll view or a list); a root view does not.
  scrolls : Bool
  /// Views between the list and it.
  depth : UInt32
}

///|
/// What parent mode turns off, kept to give back.
#derive(Debug)
struct ListSetAside {
  inverted : Bool
  follow_end : Double?
}

///|
/// What a list scroll command asked to show.
#derive(Eq, Debug)
pub(all) enum ListPinTarget {
  ListPinTargetEnd
  ListPinTargetIndex(
    index~ : UInt32,
    view_position~ : Double,
    view_offset~ : Double,
  )
}

///|
/// A pinned scroll target and the offset the list was last sent to for it.
#derive(Debug)
struct ListPin {
  target : ListPinTarget
  mut at : Double
  /// An animated scroll the platform has not finished.
  mut animating : Bool
}

///|
/// How a pinned list follows its target (`ListState::follow_pin`).
#derive(Eq, Debug)
pub(all) enum ListFollow {
  ListFollowStay
  ListFollowBy(Double)
  ListFollowTo(Double)
}

///|
/// A sticky cell's range of travel, as scroll offsets along the main axis.
#derive(Eq, Debug)
pub(all) struct ListStickyRange {
  cell : UInt32
  start : Double
  end : Double
  /// Animated sticky offset node id; TODO(animation): wire Core NodeId.
  offset : Int32?
}

///|
/// Local padding for list content (ops `EdgeInsets` not imported).
#valtype
#derive(Eq, Debug)
pub(all) struct ListEdgeInsets {
  top : Double
  right : Double
  bottom : Double
  left : Double
}

///|
/// `ListEdgeInsets::default` layout helper.
pub fn ListEdgeInsets::default() -> ListEdgeInsets {
  { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0, }
}

///|
/// `ListEdgeInsets::px` layout helper.
pub fn ListEdgeInsets::px(
  top~ : Double = 0.0,
  right~ : Double = 0.0,
  bottom~ : Double = 0.0,
  left~ : Double = 0.0,
) -> ListEdgeInsets {
  { top, right, bottom, left, }
}

///|
/// A list's `contentStyle` / `contentClass` padding and gaps.
#valtype
#derive(Eq, Debug)
pub(all) struct ListContentStyle {
  padding : ListEdgeInsets
  row_gap : Double
  column_gap : Double
}

///|
/// `ListContentStyle::default` layout helper.
pub fn ListContentStyle::default() -> ListContentStyle {
  { padding: ListEdgeInsets::default(), row_gap: 0.0, column_gap: 0.0, }
}

///|
/// When list items count as viewable (RN `viewabilityConfig`).
#derive(Eq, Debug)
pub(all) struct ListViewability {
  /// `viewAreaCoverageThreshold` 0..1.
  view_area_coverage_threshold : Double?
  /// `itemVisibleThreshold` 0..1.
  item_visible_threshold : Double?
}

///|
/// `ListViewability::default` layout helper.
pub fn ListViewability::default() -> ListViewability {
  { view_area_coverage_threshold: None, item_visible_threshold: None, }
}

///|
/// Cell role for `add_slot_cell` (ops `CellSlot`).
#derive(Eq, Debug)
pub(all) enum ListCellSlot {
  ListCellSlotItem(UInt32)
  ListCellSlotHeader
  ListCellSlotFooter
  ListCellSlotEmpty
}

///|
/// Result of a virtualized list window update: edge load-more signals plus `(slot, item_index)` binds.
#derive(Eq, Debug)
pub(all) struct ListWindowUpdate {
  edges : ListEdges
  binds : Array[(UInt32, UInt32)]
}

///|
/// Format `ListEdges` using its debug representation.
pub impl Show for ListEdges with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Format `ListBlocks` using its debug representation.
pub impl Show for ListBlocks with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Format `ListStickyRange` using its debug representation.
pub impl Show for ListStickyRange with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}
