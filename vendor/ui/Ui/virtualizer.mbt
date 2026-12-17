/// - **Overlay**: builder-values — Pure host-agnostic Virtualizer layout, sticky pinning, dynamic measurement, and scroll-target reconciliation (`native + js`).

///|
/// Default number of overscan rows rendered on each side of the viewport.
pub const VIRTUALIZER_DEFAULT_OVERSCAN : Int32 = 3

///|
/// Default edge threshold (in host units) for `follow_end`.
pub const VIRTUALIZER_EDGE_THRESHOLD : Double = 1.0

///|
/// Where a scroll request goes: an item by index or by key, a distance from the
/// start of the list, or the end of the list.
#derive(Eq, Debug)
pub(all) enum ScrollTarget {
  Index(Int32)
  Key(String)
  Offset(Double)
  End
}

///|
/// Alignment of a requested item within the viewport.
/// `Nearest` leaves an item that is already in full view where it is, and otherwise
/// brings in its nearest edge.
#derive(Eq, Debug)
pub(all) enum VirtualAlign {
  Start
  Center
  End
  Nearest
}

///|
pub impl Show for VirtualAlign with fn output(self, logger) {
  let label = match self {
    Start => "start"
    Center => "center"
    End => "end"
    Nearest => "nearest"
  }
  logger.write_string(label)
}

///|
/// Scroll animation hint (`Instant` jumps immediately; `Smooth` glides on supporting hosts).
#derive(Eq, Debug)
pub(all) enum ScrollBehavior {
  Instant
  Smooth
}

///|
pub impl Show for ScrollBehavior with fn output(self, logger) {
  let label = match self {
    Instant => "instant"
    Smooth => "smooth"
  }
  logger.write_string(label)
}

///|
/// How virtualized items are laid out along the scroll axis.
#derive(Eq, Debug)
pub(all) enum VirtualLayout {
  Flow
  Absolute
}

///|
/// Controls whether the list keeps the end in view as it grows or resizes.
#derive(Eq, Debug)
pub(all) enum FollowEnd {
  Off
  Auto
  Config(threshold~ : Double, behavior~ : ScrollBehavior)
}

///|
/// A scroll request. A list scrolls once for each request that differs from the
/// last one it received; change `id` to scroll to the same target again.
#derive(Eq, Debug)
pub(all) struct ScrollTo {
  target : ScrollTarget
  align : VirtualAlign
  id : String?
  behavior : ScrollBehavior
}

///|
/// Construct a `ScrollTo` request targeting `target` with optional alignment, id, and behavior.
pub fn ScrollTo::make(
  target : ScrollTarget,
  align~ : VirtualAlign = Start,
  id? : String,
  behavior~ : ScrollBehavior = Instant,
) -> ScrollTo {
  { target, align, id, behavior, }
}

///|
/// An item identified by index, and by stable key when the list has `keys`.
#derive(Eq, Debug)
pub(all) struct VirtualItemRef {
  index : Int32
  key : String?
}

///|
/// A scroll position anchored to the item at the viewport's start and how far into it
/// the viewport starts, so it holds stable when items before it change size.
#derive(Eq, Debug)
pub(all) struct VirtualPosition {
  index : Int32
  key : String?
  offset : Double
}

///|
/// A rendered item as its host measured it: `top` and `size` along the scroll axis
/// from the start of the first item, and `left` across the cross axis.
#derive(Eq, Debug)
pub(all) struct MeasuredItem {
  index : Int32
  key : String?
  top : Double
  left : Double
  size : Double
}

///|
/// Construct a `MeasuredItem` record reported by a host layout observer.
pub fn MeasuredItem::make(
  index : Int32,
  size : Double,
  key? : String,
  top~ : Double = 0.0,
  left~ : Double = 0.0,
) -> MeasuredItem {
  { index, key, top, left, size, }
}

///|
/// The span of offsets a row covers (`start` is `None` for the first row and
/// `end` is `None` for the last row, since they reach past the list's edges).
#derive(Eq, Debug)
pub(all) struct VirtualBounds {
  start : Double?
  end : Double?
}

///|
/// A scroll request with its target resolved to an item index or an offset.
/// Both `index` and `offset` are `None` for `ScrollTarget::End`.
#derive(Eq, Debug)
pub(all) struct VirtualScrollRequest {
  scroll_to : ScrollTo
  index : Int32?
  offset : Double?
}

///|
/// Configuration props shared by every virtual list (Web `UiKit` and Native `opraying/ui-native`).
#derive(Eq, Debug)
pub(all) struct VirtualizerProps {
  count : Int32
  item_size : Double
  sizes : Array[Double]?
  measure : Bool
  keys : Array[String]?
  overscan : Int32
  initial_count : Int32?
  dataset : String?
  scroll_to : ScrollTo?
  follow_end : FollowEnd
  reserve_start : Double
  sticky : Array[Int32]
  layout : VirtualLayout
  horizontal : Bool
  track_scroll : Bool
}

///|
/// Construct `VirtualizerProps` with sensible defaults matching `effect/ui/Virtualizer`.
pub fn VirtualizerProps::make(
  count~ : Int32 = 0,
  item_size~ : Double,
  sizes? : ArrayView[Double],
  measure~ : Bool = true,
  keys? : ArrayView[String],
  overscan~ : Int32 = VIRTUALIZER_DEFAULT_OVERSCAN,
  initial_count? : Int32,
  dataset? : String,
  scroll_to? : ScrollTo,
  follow_end~ : FollowEnd = Off,
  reserve_start~ : Double = 0.0,
  sticky~ : ArrayView[Int32] = [],
  layout~ : VirtualLayout = Flow,
  horizontal~ : Bool = false,
  track_scroll~ : Bool = false,
) -> VirtualizerProps {
  {
    count,
    item_size,
    sizes: sizes.map(fn(xs) { xs.to_owned() }),
    measure,
    keys: keys.map(fn(xs) { xs.to_owned() }),
    overscan,
    initial_count,
    dataset,
    scroll_to,
    follow_end,
    reserve_start,
    sticky: sticky.to_owned(),
    layout,
    horizontal,
    track_scroll,
  }
}

///|
/// Event emitted by `Virtualizer::update` when visible items, edge flags, scrolling
/// state (or with `track_scroll`, offset/height/length) change.
#derive(Eq, Debug)
pub(all) struct ScrolledEvent {
  first : Int32
  last : Int32
  at_start : Bool
  at_end : Bool
  offset : Double
  height : Double
  length : Double
  scrolling : Bool
}

///|
/// Half-open item index range `[start, end)` to mount.
#derive(Eq, Debug)
pub(all) struct VirtualRange {
  start : Int32
  end : Int32
}

///|
/// Pure layout plan returned by `Virtualizer::plan` telling any host (DOM or Native)
/// which item ranges to mount (including pinned previous/approaching sticky items),
/// leading/between/trailing spacer sizes, and target jump offset reconciliation.
pub struct VirtualPlan {
  epoch : Int32
  count : Int32
  lanes : Int32
  gap : Double
  total : Double
  reserve_start : Double
  ranges : Array[VirtualRange]
  items : Array[Int32]
  window : VirtualRange
  before : Double
  gaps : Map[Int32, Double]
  after : Double
  first : VirtualBounds?
  last : VirtualBounds?
  fresh : ScrollTo?
  request : VirtualScrollRequest?
  waiting : Bool
  target_offset : Double?
  pinned_sticky : Int32?
  approaching_sticky : Int32?
  priv row_offsets : Array[Double]
}

///|
/// Return the offset along the scroll axis of the row holding `index`.
pub fn VirtualPlan::offset_of(self : VirtualPlan, index : Int32) -> Double {
  if self.count <= 0 || self.row_offsets.is_empty() {
    return 0.0
  }
  let clamped = if index < 0 {
    0
  } else if index >= self.count {
    self.count - 1
  } else {
    index
  }
  let row = clamped / self.lanes
  if row >= 0 && row < self.row_offsets.length() {
    self.row_offsets[row]
  } else {
    0.0
  }
}

///|
/// Return the spacer gap inserted immediately before `index`, if `index` starts a
/// disjoint mounted range (e.g. between a pinned sticky header and the main window).
pub fn VirtualPlan::gap_before(self : VirtualPlan, index : Int32) -> Double? {
  self.gaps.get(index)
}

///|
/// Return the total leading spacer size (`max(0.0, reserve_start) + before`).
pub fn VirtualPlan::leading_spacer(self : VirtualPlan) -> Double {
  let reserve = if self.reserve_start > 0.0 { self.reserve_start } else { 0.0 }
  reserve + self.before
}

///|
priv struct ScrollRecord {
  scroll_to : ScrollTo
  done : Bool
}

///|
/// Persistent state of a virtual list: scroll anchor, viewport geometry, measured
/// item sizes, focus retention, and latest scroll request.
pub struct VirtualizerModel {
  priv position_val : VirtualPosition?
  priv height_val : Double
  priv at_start_val : Bool
  priv at_end_val : Bool
  priv overflowing_val : Bool
  priv lanes_val : Int32
  priv gap_val : Double
  priv width_val : Double
  priv sizes_map : Map[String, Double]
  priv dataset_val : String?
  priv epoch_val : Int32
  priv focused_val : VirtualItemRef?
  priv scroll_rec : ScrollRecord?
  priv offset_val : Double
  priv length_val : Double
  priv scrolling_val : Bool
  priv announced_val : ScrolledEvent?
  priv lead_val : Double
}

///|
/// Read the current layout epoch (increments on dataset/width/lane reset).
pub fn VirtualizerModel::epoch(self : VirtualizerModel) -> Int32 {
  self.epoch_val
}

///|
/// Read the current scroll offset along the scroll axis.
pub fn VirtualizerModel::offset(self : VirtualizerModel) -> Double {
  self.offset_val
}

///|
/// Read the current viewport size along the scroll axis.
pub fn VirtualizerModel::height(self : VirtualizerModel) -> Double {
  self.height_val
}

///|
/// Read the latest reported scroll content length.
pub fn VirtualizerModel::length(self : VirtualizerModel) -> Double {
  self.length_val
}

///|
/// Read whether the viewport is currently at the start edge.
pub fn VirtualizerModel::at_start(self : VirtualizerModel) -> Bool {
  self.at_start_val
}

///|
/// Read whether the viewport is currently at the end edge.
pub fn VirtualizerModel::at_end(self : VirtualizerModel) -> Bool {
  self.at_end_val
}

///|
/// Read whether the list content overflows the viewport.
pub fn VirtualizerModel::overflowing(self : VirtualizerModel) -> Bool {
  self.overflowing_val
}

///|
/// Read the detected number of cross-axis lanes (`>= 1`).
pub fn VirtualizerModel::lanes(self : VirtualizerModel) -> Int32 {
  self.lanes_val
}

///|
/// Read the detected inter-row gap along the scroll axis.
pub fn VirtualizerModel::gap(self : VirtualizerModel) -> Double {
  self.gap_val
}

///|
/// Read the latest measured cross-axis viewport width.
pub fn VirtualizerModel::width(self : VirtualizerModel) -> Double {
  self.width_val
}

///|
/// Read whether a scroll gesture or momentum scroll is currently active.
pub fn VirtualizerModel::scrolling(self : VirtualizerModel) -> Bool {
  self.scrolling_val
}

///|
/// Read the currently focused item kept mounted for keyboard navigation.
pub fn VirtualizerModel::focused(self : VirtualizerModel) -> VirtualItemRef? {
  self.focused_val
}

///|
/// Read the current anchored scroll position.
pub fn VirtualizerModel::position(self : VirtualizerModel) -> VirtualPosition? {
  self.position_val
}

///|
/// Read the last announced `ScrolledEvent`, if any.
pub fn VirtualizerModel::announced(self : VirtualizerModel) -> ScrolledEvent? {
  self.announced_val
}

///|
/// Look up a measured item size by size key (`Virtualizer::size_key`).
pub fn VirtualizerModel::measured_size(
  self : VirtualizerModel,
  key : String,
) -> Double? {
  self.sizes_map.get(key)
}

///|
/// Host messages fed into `Virtualizer::update`.
#derive(Eq, Debug)
pub(all) enum VirtualizerMsg {
  MovedViewport(
    start~ : Double,
    height~ : Double,
    anchor~ : VirtualPosition?,
    at_start~ : Bool,
    at_end~ : Bool,
    overflowing~ : Bool,
    length~ : Double,
    scrolled~ : ScrollTo?,
  )
  RequestedScroll(ScrollTo)
  ScrolledByUser
  MeasuredItems(epoch~ : Int32, width~ : Double, items~ : Array[MeasuredItem])
  MeasuredItemSize(index~ : Int32, key~ : String?, size~ : Double)
  FocusedItem(index~ : Int32, key~ : String?)
  BlurredItems
  ScrolledViewport(
    offset~ : Double,
    height~ : Double,
    length~ : Double,
    scrolling~ : Bool,
  )
  ScrollEnded
}

///|
/// Result of applying a `VirtualizerMsg`: updated `VirtualizerModel` and any emitted `ScrolledEvent`s.
pub(all) struct VirtualizerUpdate {
  model : VirtualizerModel
  events : Array[ScrolledEvent]
}

///|
/// Namespace struct exposing pure deterministic `Virtualizer` operations usable by
/// both `UiKit` and `opraying/ui-native`.
pub(all) struct Virtualizer(Unit)

///|
priv struct VirtualLayoutData {
  count : Int32
  lanes : Int32
  gap : Double
  rows : Int32
  offsets : Array[Double]
  total : Double
}

///|
priv struct VirtualBand {
  start : Double
  end : Double
}

///|
priv struct VirtualWindowData {
  ranges : Array[VirtualRange]
  window : VirtualRange
  before : Double
  after : Double
  gaps : Map[Int32, Double]
  visible : (Int32, Int32)?
  pinned_sticky : Int32?
  approaching_sticky : Int32?
}

///|
fn v_abs(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn v_min_f(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn v_max_f(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn v_min_i(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn v_max_i(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn v_clamp_i(value : Int32, lo : Int32, hi : Int32) -> Int32 {
  if value < lo {
    lo
  } else if value > hi {
    hi
  } else {
    value
  }
}

///|
fn v_ceil_div(num : Int32, den : Int32) -> Int32 {
  if num <= 0 {
    0
  } else {
    (num + den - 1) / den
  }
}

///|
fn v_copy_sizes(src : Map[String, Double]) -> Map[String, Double] {
  let out : Map[String, Double] = Map([])
  for k, v in src {
    out[k] = v
  }
  out
}

///|
/// Return whether two offsets or sizes are equal within half a unit (`|a - b| < 0.5`).
pub fn Virtualizer::same(a : Double, b : Double) -> Bool {
  v_abs(a - b) < 0.5
}

///|
/// Return whether `offset` falls within `bounds`, give or take half a unit.
pub fn Virtualizer::within(bounds : VirtualBounds?, offset : Double) -> Bool {
  match bounds {
    None => false
    Some(b) => {
      let ok_start = match b.start {
        None => true
        Some(s) => offset >= s - 0.5
      }
      let ok_end = match b.end {
        None => true
        Some(e) => offset < e + 0.5
      }
      ok_start && ok_end
    }
  }
}

///|
fn v_count_of(props : VirtualizerProps) -> Int32 {
  match props.keys {
    Some(ks) => ks.length()
    None => if props.count > 0 { props.count } else { 0 }
  }
}

///|
/// Return the stable key of item `index`, or `None` when `props.keys` is omitted.
pub fn Virtualizer::key_of(props : VirtualizerProps, index : Int32) -> String? {
  match props.keys {
    Some(ks) =>
      if index >= 0 && index < ks.length() {
        Some(ks[index])
      } else {
        None
      }
    None => None
  }
}

///|
/// Return the map key under which `VirtualizerModel` stores the measured size of `index`.
pub fn Virtualizer::size_key(props : VirtualizerProps, index : Int32) -> String {
  match Virtualizer::key_of(props, index) {
    Some(k) => k
    None => index.to_string()
  }
}

///|
/// Return the distance threshold considered "at the end" while `follow_end` is enabled,
/// or `None` when `follow_end` is `Off`.
pub fn Virtualizer::end_threshold(props : VirtualizerProps) -> Double? {
  match props.follow_end {
    Off => None
    Auto => Some(VIRTUALIZER_EDGE_THRESHOLD)
    Config(threshold~, ..) => Some(threshold)
  }
}

///|
fn v_current(
  model : VirtualizerModel,
  props : VirtualizerProps,
) -> VirtualizerModel {
  if props.dataset == model.dataset_val {
    model
  } else {
    {
      ..model,
      dataset_val: props.dataset,
      sizes_map: Map([]),
      focused_val: None,
      epoch_val: model.epoch_val + 1,
    }
  }
}

///|
fn v_resolve(
  props : VirtualizerProps,
  item_ref : VirtualItemRef,
  fallback : Bool,
) -> Int32? {
  let count = v_count_of(props)
  match item_ref.key {
    Some(k) => {
      match props.keys {
        Some(ks) => {
          if item_ref.index >= 0 &&
            item_ref.index < ks.length() &&
            ks[item_ref.index] == k {
            return Some(item_ref.index)
          }
          for i in 0..<ks.length() {
            if ks[i] == k {
              return Some(i)
            }
          }
        }
        None => ()
      }
      if !fallback {
        return None
      }
    }
    None => ()
  }
  if count == 0 {
    None
  } else {
    Some(v_clamp_i(item_ref.index, 0, count - 1))
  }
}

///|
/// Parse `s` as the canonical decimal form of an index in `[0, count)`
/// (exactly the strings `Int::to_string` produces for such indices).
fn v_parse_index(s : String, count : Int32) -> Int32? {
  let n = s.length()
  if n == 0 || n > 10 || (n > 1 && s.unsafe_get(0) == '0') {
    return None
  }
  let mut v = 0L
  for i in 0..<n {
    let c = s.unsafe_get(i).to_int() - '0'.to_int()
    if c < 0 || c > 9 {
      return None
    }
    v = v * 10L + c.to_int64()
  }
  if v < count.to_int64() {
    Some(v.to_int())
  } else {
    None
  }
}

///|
/// Measured sizes keyed by an index's decimal string, as dense per-index
/// `(present, size)` tables (`None` when no measured key is an in-range
/// decimal index).
fn v_index_measured(
  sizes_map : Map[String, Double],
  count : Int32,
) -> (FixedArray[Bool], FixedArray[Double])? {
  let mut out : (FixedArray[Bool], FixedArray[Double])? = None
  for k, sz in sizes_map {
    match v_parse_index(k, count) {
      Some(i) => {
        let (has, vals) = match out {
          Some(t) => t
          None => {
            let t = (
              FixedArray::make(count, false),
              FixedArray::make(count, 0.0),
            )
            out = Some(t)
            t
          }
        }
        has[i] = true
        vals[i] = sz
      }
      None => ()
    }
  }
  out
}

///|
fn v_layout_of(
  model : VirtualizerModel,
  props : VirtualizerProps,
) -> VirtualLayoutData {
  let count = v_count_of(props)
  let flow = props.layout != Absolute
  let lanes = if flow { v_max_i(1, model.lanes_val) } else { 1 }
  let gap = if flow { model.gap_val } else { 0.0 }
  let rows = v_ceil_div(count, lanes)
  let estimate = if props.measure && !model.sizes_map.is_empty() {
    let mut sum = 0.0
    let mut n = 0
    for _, sz in model.sizes_map {
      sum += sz
      n += 1
    }
    sum / n.to_double()
  } else {
    props.item_size
  }
  // Without `keys`, an item's measured size is stored under its decimal index
  // (`v_count_of` makes `count == keys.length()` otherwise): resolve those
  // once instead of formatting and hashing `index.to_string()` per item.
  let by_index = if props.measure &&
    props.keys is None &&
    !model.sizes_map.is_empty() {
    v_index_measured(model.sizes_map, count)
  } else {
    None
  }
  let offsets : Array[Double] = Array(capacity=rows + 1)
  offsets.push(0.0)
  for row in 0..<rows {
    let mut size = 0.0
    let row_end = v_min_i(count, (row + 1) * lanes)
    for index in (row * lanes)..<row_end {
      let given : Double? = match props.sizes {
        Some(szs) =>
          if index >= 0 && index < szs.length() {
            Some(szs[index])
          } else {
            None
          }
        None => None
      }
      let item = if props.measure {
        let measured : Double? = match props.keys {
          Some(_) => model.sizes_map.get(Virtualizer::size_key(props, index))
          None =>
            match by_index {
              Some((has, vals)) =>
                if has[index] {
                  Some(vals[index])
                } else {
                  None
                }
              None => None
            }
        }
        match measured {
          Some(measured) => measured
          None =>
            match given {
              Some(g) => g
              None => estimate
            }
        }
      } else {
        match given {
          Some(g) => g
          None => props.item_size
        }
      }
      if item > size {
        size = item
      }
    }
    offsets.push(offsets[row] + size + gap)
  }
  let total = if rows == 0 { 0.0 } else { offsets[rows] - gap }
  { count, lanes, gap, rows, offsets, total, }
}

///|
fn v_row_at(layout : VirtualLayoutData, y : Double) -> Int32 {
  let mut low = 0
  let mut high = v_max_i(0, layout.rows - 1)
  while low < high {
    let middle = (low + high + 1) / 2
    if layout.offsets[middle] <= y {
      low = middle
    } else {
      high = middle - 1
    }
  }
  low
}

///|
fn v_row_of(layout : VirtualLayoutData, index : Int32) -> Int32 {
  index / layout.lanes
}

///|
/// Return whether the viewport offset has reached (or passed) the end boundary within `threshold` (`#11213`).
/// `scroll_limit` should be the viewport's full scroll length (including padding and trailing content),
/// or the list's total length when using an external scroll container.
pub fn Virtualizer::is_at_end(
  offset~ : Double,
  height~ : Double,
  scroll_limit~ : Double,
  threshold~ : Double = VIRTUALIZER_EDGE_THRESHOLD,
) -> Bool {
  if scroll_limit <= height {
    true
  } else {
    offset + height >= scroll_limit - threshold
  }
}

///|
fn v_end_edge(model : VirtualizerModel, layout : VirtualLayoutData) -> Double {
  if model.length_val > layout.total {
    model.length_val
  } else {
    layout.total
  }
}

///|
fn v_resting_band(
  model : VirtualizerModel,
  props : VirtualizerProps,
  layout : VirtualLayoutData,
) -> VirtualBand? {
  if layout.rows == 0 {
    return None
  }
  match model.position_val {
    None => None
    Some(pos) => {
      if Virtualizer::end_threshold(props) is Some(_) && model.at_end_val {
        let end_edge = v_end_edge(model, layout)
        return Some({
          start: v_max_f(0.0, end_edge - model.height_val),
          end: end_edge,
        })
      }
      let idx = v_resolve(props, { index: pos.index, key: pos.key, }, true).unwrap_or(
        0,
      )
      let row = v_row_of(layout, idx)
      let start = layout.offsets[row] + pos.offset
      Some({ start, end: start + model.height_val, })
    }
  }
}

///|
fn v_latest_of(model : VirtualizerModel) -> ScrollTo? {
  match model.scroll_rec {
    Some(r) => Some(r.scroll_to)
    None => None
  }
}

///|
fn v_held_of(model : VirtualizerModel) -> ScrollTo? {
  match model.scroll_rec {
    Some(r) => if r.done { None } else { Some(r.scroll_to) }
    None => None
  }
}

///|
/// Return a `scroll_to` prop that `model` has not yet recorded (to feed back via `RequestedScroll`).
pub fn Virtualizer::fresh_of(
  model : VirtualizerModel,
  props : VirtualizerProps,
) -> ScrollTo? {
  match props.scroll_to {
    None => None
    Some(req) =>
      match v_latest_of(model) {
        Some(prev) if prev == req => None
        _ => Some(req)
      }
  }
}

///|
/// Return the currently waiting `ScrollTo` request (either fresh from `props` or held in `model`).
pub fn Virtualizer::waiting_of(
  model : VirtualizerModel,
  props : VirtualizerProps,
) -> ScrollTo? {
  match Virtualizer::fresh_of(model, props) {
    Some(req) => Some(req)
    None => v_held_of(model)
  }
}

///|
fn v_pending_of(
  scroll_to : ScrollTo?,
  props : VirtualizerProps,
  layout : VirtualLayoutData,
) -> VirtualScrollRequest? {
  if layout.count == 0 {
    return None
  }
  match scroll_to {
    None => None
    Some(req) =>
      match req.target {
        Index(idx) =>
          Some({
            scroll_to: req,
            index: Some(v_clamp_i(idx, 0, layout.count - 1)),
            offset: None,
          })
        Key(k) =>
          match v_resolve(props, { index: -1, key: Some(k), }, false) {
            None => None
            Some(idx) =>
              Some({ scroll_to: req, index: Some(idx), offset: None, })
          }
        Offset(off) =>
          Some({ scroll_to: req, index: None, offset: Some(v_max_f(0.0, off)), })
        End => Some({ scroll_to: req, index: None, offset: None, })
      }
  }
}

///|
/// Compute the viewport start offset that shows `[top, bottom]` with alignment `align`,
/// given the current viewport start `view` and length `height`.
pub fn Virtualizer::aligned_start(
  top : Double,
  bottom : Double,
  view : Double,
  height : Double,
  align : VirtualAlign,
) -> Double {
  match align {
    Start => top
    End => bottom - height
    Center => (top + bottom - height) / 2.0
    Nearest =>
      if top < view {
        top
      } else if bottom > view + height {
        v_min_f(bottom - height, top)
      } else {
        view
      }
  }
}

///|
fn v_pending_band(
  model : VirtualizerModel,
  layout : VirtualLayoutData,
  pending : VirtualScrollRequest,
  resting : VirtualBand?,
) -> VirtualBand {
  let height = model.height_val
  let start = match pending.index {
    Some(idx) => {
      let row = v_row_of(layout, idx)
      let top = layout.offsets[row]
      let bottom = layout.offsets[row + 1] - layout.gap
      let view_start = match resting {
        Some(r) => r.start
        None => 0.0
      }
      Virtualizer::aligned_start(
        top,
        bottom,
        view_start,
        height,
        pending.scroll_to.align,
      )
    }
    None =>
      match pending.offset {
        Some(off) => off
        None => v_max_f(0.0, v_end_edge(model, layout) - height)
      }
  }
  { start, end: start + height, }
}

///|
fn v_visible_rows(
  layout : VirtualLayoutData,
  band : VirtualBand?,
) -> (Int32, Int32)? {
  if layout.rows == 0 {
    return None
  }
  match band {
    None => None
    Some(b) => {
      let r0 = v_row_at(layout, b.start)
      let r1 = v_row_at(layout, v_max_f(b.start, b.end - 1.0))
      Some((r0, r1))
    }
  }
}

///|
fn v_visible_items(
  layout : VirtualLayoutData,
  band : VirtualBand?,
) -> (Int32, Int32)? {
  match v_visible_rows(layout, band) {
    None => None
    Some((r0, r1)) =>
      Some(
        (r0 * layout.lanes, v_min_i(layout.count, (r1 + 1) * layout.lanes) - 1),
      )
  }
}

///|
fn v_keep_range(
  rows : Array[(Int32, Int32)],
  kept_start : Int32,
  kept_end : Int32,
) -> Unit {
  let mut ks = kept_start
  let mut ke = kept_end
  let mut at = 0
  while at < rows.length() && rows[at].1 < ks {
    at += 1
  }
  while at < rows.length() && rows[at].0 <= ke {
    let removed = rows.remove(at)
    ks = v_min_i(removed.0, ks)
    ke = v_max_i(removed.1, ke)
  }
  rows.insert(at, (ks, ke))
}

///|
/// Keep the last sticky item before the window's first row mounted (pinned previous header),
/// and the first sticky item after the window's last row mounted when it is close enough to
/// push a tall pinned header off the viewport (`effect` #11189, #11191, #11192).
fn v_keep_sticky(
  rows : Array[(Int32, Int32)],
  props : VirtualizerProps,
  layout : VirtualLayoutData,
  band : VirtualBand?,
  start_row : Int32,
  end_row : Int32,
) -> (Int32?, Int32?) {
  let mut before = -1
  let mut pinned = -1
  let mut next = layout.count
  for index in props.sticky {
    if index < 0 || index >= layout.count {
      continue
    }
    let row = v_row_of(layout, index)
    if row < start_row {
      before = v_max_i(before, index)
    }
    match band {
      None => ()
      Some(b) =>
        if layout.offsets[row] <= b.start {
          pinned = v_max_i(pinned, index)
        } else {
          next = v_min_i(next, index)
        }
    }
  }
  if before >= 0 {
    let row = v_row_of(layout, before)
    v_keep_range(rows, row, row + 1)
  }
  let pinned_opt = if pinned >= 0 { Some(pinned) } else { None }
  let approaching_opt = if next < layout.count { Some(next) } else { None }
  match band {
    None => (pinned_opt, approaching_opt)
    Some(b) => {
      if pinned >= 0 && next < layout.count && end_row < layout.rows {
        let at = v_row_of(layout, pinned)
        let row = v_row_of(layout, next)
        let pinned_size = layout.offsets[at + 1] - layout.offsets[at]
        let viewport_span = b.end - b.start
        if row >= end_row &&
          layout.offsets[row] <
          layout.offsets[end_row] + pinned_size - viewport_span {
          v_keep_range(rows, row, row + 1)
        }
      }
      (pinned_opt, approaching_opt)
    }
  }
}

///|
fn v_window_of(
  model : VirtualizerModel,
  props : VirtualizerProps,
  layout : VirtualLayoutData,
  band : VirtualBand?,
  lead : Double,
) -> VirtualWindowData {
  let overscan = v_max_i(0, props.overscan)
  let visible = v_visible_rows(layout, band)
  let ahead = match band {
    None => None
    Some(b) =>
      v_visible_rows(
        layout,
        Some({
          start: b.start + v_min_f(0.0, lead),
          end: b.end + v_max_f(0.0, lead),
        }),
      )
  }
  let mut start_row = 0
  let mut end_row = match ahead {
    None =>
      match props.initial_count {
        None => overscan + 1
        Some(ic) => v_ceil_div(v_max_i(0, ic), layout.lanes)
      }
    Some((_, a1)) => a1 + overscan + 1
  }
  match ahead {
    Some((a0, _)) => start_row = v_max_i(0, a0 - overscan)
    None => ()
  }
  end_row = v_min_i(layout.rows, end_row)
  start_row = v_min_i(start_row, end_row)
  let rows : Array[(Int32, Int32)] = [(start_row, end_row)]
  let focused = match model.focused_val {
    None => None
    Some(f) => v_resolve(props, f, true)
  }
  match focused {
    Some(fidx) => {
      let row = v_row_of(layout, fidx)
      v_keep_range(rows, v_max_i(0, row - 1), v_min_i(layout.rows, row + 2))
    }
    None => ()
  }
  let (pinned_sticky, approaching_sticky) = v_keep_sticky(
    rows, props, layout, band, start_row, end_row,
  )
  let ranges : Array[VirtualRange] = Array(capacity=rows.length())
  let mut win_idx = 0
  for i, pair in rows {
    let rs = pair.0 * layout.lanes
    let re = v_min_i(layout.count, pair.1 * layout.lanes)
    ranges.push({ start: rs, end: re, })
    if pair.0 <= start_row && end_row <= pair.1 {
      win_idx = i
    }
  }
  let last_row = rows[rows.length() - 1].1
  let before = layout.offsets[rows[0].0]
  let after = if last_row >= layout.rows {
    0.0
  } else {
    layout.offsets[layout.rows] - layout.offsets[last_row]
  }
  let gaps : Map[Int32, Double] = Map([])
  for i in 1..<rows.length() {
    let cur_start = rows[i].0
    let prev_end = rows[i - 1].1
    gaps[cur_start * layout.lanes] = layout.offsets[cur_start] -
      layout.offsets[prev_end]
  }
  {
    ranges,
    window: ranges[win_idx],
    before,
    after,
    gaps,
    visible,
    pinned_sticky,
    approaching_sticky,
  }
}

///|
fn v_bounds_of(layout : VirtualLayoutData, row : Int32) -> VirtualBounds {
  {
    start: if row == 0 {
      None
    } else {
      Some(layout.offsets[row])
    },
    end: if row >= layout.rows - 1 {
      None
    } else {
      Some(layout.offsets[row + 1])
    },
  }
}

///|
fn v_lanes_of(items : ArrayView[MeasuredItem]) -> Int32 {
  if items.is_empty() {
    return 0
  }
  let lefts : Array[Double] = Array(capacity=items.length())
  for item in items {
    lefts.push(item.left)
  }
  lefts.sort()
  let mut count = 0
  for i in 0..<lefts.length() {
    if i == 0 || !Virtualizer::same(lefts[i], lefts[i - 1]) {
      count += 1
    }
  }
  count
}

///|
fn v_apply_measured_items(
  model : VirtualizerModel,
  props : VirtualizerProps,
  epoch : Int32,
  width : Double,
  items : ArrayView[MeasuredItem],
) -> (VirtualizerModel, Bool) {
  if epoch != model.epoch_val || width == 0.0 {
    return (model, false)
  }
  let mut gap = model.gap_val
  let mut lanes = model.lanes_val
  let mut reset = model.width_val != 0.0 &&
    !Virtualizer::same(width, model.width_val)
  let mut changed = reset || model.width_val == 0.0
  let count = v_count_of(props)
  let flow = props.layout != Absolute
  let found = v_lanes_of(items)
  let lanes_changed = flow &&
    items.length() > 0 &&
    found != lanes &&
    (found < items.length() || found > lanes)
  if lanes_changed {
    lanes = found
    reset = true
    changed = true
  }
  let sizes : Map[String, Double] = if reset {
    Map([])
  } else {
    v_copy_sizes(model.sizes_map)
  }
  if props.measure {
    for item in items {
      let key = match item.key {
        Some(k) => k
        None => item.index.to_string()
      }
      let known = if reset { None } else { model.sizes_map.get(key) }
      let is_fresh = match known {
        None => true
        Some(kval) => !Virtualizer::same(kval, item.size)
      }
      if is_fresh {
        sizes[key] = item.size
        changed = true
      }
    }
  }
  if flow && !lanes_changed {
    let row_spans : Map[Int32, (Double, Double)] = Map([])
    for item in items {
      let ridx = item.index / lanes
      match row_spans.get(ridx) {
        None => row_spans[ridx] = (item.top, item.top + item.size)
        Some((t, b)) =>
          row_spans[ridx] = (
            v_min_f(t, item.top),
            v_max_f(b, item.top + item.size),
          )
      }
    }
    for ridx, span in row_spans {
      match row_spans.get(ridx - 1) {
        None => ()
        Some((_, above_bottom)) => {
          let measured_gap = v_max_f(0.0, span.0 - above_bottom)
          if !Virtualizer::same(measured_gap, gap) {
            gap = measured_gap
            changed = true
          }
          break
        }
      }
    }
  }
  if !changed {
    return (model, false)
  }
  match props.keys {
    Some(ks) =>
      if sizes.length() > 2 * count + 64 {
        let live : Map[String, Bool] = Map([])
        for k in ks {
          live[k] = true
        }
        let pruned : Map[String, Double] = Map([])
        for k, v in sizes {
          if live.contains(k) {
            pruned[k] = v
          }
        }
        return (
          {
            ..model,
            gap_val: gap,
            lanes_val: lanes,
            width_val: width,
            sizes_map: pruned,
            epoch_val: if reset {
              model.epoch_val + 1
            } else {
              model.epoch_val
            },
          },
          true,
        )
      }
    None => ()
  }
  (
    {
      ..model,
      gap_val: gap,
      lanes_val: lanes,
      width_val: width,
      sizes_map: sizes,
      epoch_val: if reset {
        model.epoch_val + 1
      } else {
        model.epoch_val
      },
    },
    true,
  )
}

///|
fn v_same_tracked(a : ScrolledEvent, b : ScrolledEvent) -> Bool {
  Virtualizer::same(a.offset, b.offset) &&
  Virtualizer::same(a.height, b.height) &&
  Virtualizer::same(a.length, b.length)
}

///|
fn v_announce(
  next : VirtualizerModel,
  props : VirtualizerProps,
  layout : VirtualLayoutData,
) -> VirtualizerUpdate {
  match v_visible_items(layout, v_resting_band(next, props, layout)) {
    None => { model: next, events: [], }
    Some((first, last)) => {
      let ev : ScrolledEvent = {
        first,
        last,
        at_start: next.at_start_val,
        at_end: next.at_end_val,
        offset: next.offset_val,
        height: next.height_val,
        length: next.length_val,
        scrolling: next.scrolling_val,
      }
      let suppress = match next.announced_val {
        None => false
        Some(prev) =>
          prev.first == ev.first &&
          prev.last == ev.last &&
          prev.at_start == ev.at_start &&
          prev.at_end == ev.at_end &&
          prev.scrolling == ev.scrolling &&
          (!props.track_scroll || v_same_tracked(prev, ev))
      }
      if suppress {
        { model: next, events: [], }
      } else {
        { model: { ..next, announced_val: Some(ev), }, events: [ev], }
      }
    }
  }
}

///|
/// Initialize a `VirtualizerModel` before the viewport has been measured.
pub fn Virtualizer::init(props : VirtualizerProps) -> VirtualizerModel {
  {
    position_val: None,
    height_val: 0.0,
    at_start_val: false,
    at_end_val: false,
    overflowing_val: false,
    lanes_val: 1,
    gap_val: 0.0,
    width_val: 0.0,
    sizes_map: Map([]),
    dataset_val: props.dataset,
    epoch_val: 0,
    focused_val: None,
    scroll_rec: match props.scroll_to {
      None => None
      Some(req) => Some({ scroll_to: req, done: false, })
    },
    offset_val: 0.0,
    length_val: 0.0,
    scrolling_val: false,
    announced_val: None,
    lead_val: 0.0,
  }
}

///|
/// Restore a `VirtualizerModel` from history, preserving measured sizes and anchor
/// position while clearing transient focus, lead, and active scrolling state.
pub fn Virtualizer::restore(model : VirtualizerModel) -> VirtualizerModel {
  { ..model, focused_val: None, lead_val: 0.0, scrolling_val: false, }
}

///|
/// Apply a host `VirtualizerMsg` deterministically to `stored`, returning the updated
/// model and any `ScrolledEvent`s to emit.
pub fn Virtualizer::update(
  stored : VirtualizerModel,
  props : VirtualizerProps,
  msg : VirtualizerMsg,
) -> VirtualizerUpdate {
  match msg {
    MovedViewport(
      start~,
      height~,
      anchor~,
      at_start~,
      at_end~,
      overflowing~,
      length~,
      scrolled~,
    ) => {
      let model = v_current(stored, props)
      let layout = v_layout_of(model, props)
      let row = v_row_at(layout, start)
      let position = match anchor {
        Some(a) => a
        None => {
          let row_offset = if row < layout.offsets.length() {
            layout.offsets[row]
          } else {
            0.0
          }
          let idx = row * layout.lanes
          {
            index: idx,
            key: Virtualizer::key_of(props, idx),
            offset: start - row_offset,
          }
        }
      }
      let before = v_resting_band(model, props, layout)
      let moved = match (scrolled, before) {
        (None, Some(b)) => start - b.start
        _ => 0.0
      }
      let lead = if v_abs(moved) <= height { moved } else { 0.0 }
      let next_scroll = match scrolled {
        None => model.scroll_rec
        Some(req) => Some({ scroll_to: req, done: true, })
      }
      let next : VirtualizerModel = {
        ..model,
        position_val: Some(position),
        height_val: height,
        at_start_val: at_start,
        at_end_val: at_end,
        overflowing_val: overflowing,
        offset_val: start,
        length_val: length,
        lead_val: lead,
        scroll_rec: next_scroll,
      }
      v_announce(next, props, layout)
    }
    RequestedScroll(req) => {
      let unchanged = match v_latest_of(stored) {
        Some(prev) => prev == req
        None => false
      }
      if unchanged {
        { model: stored, events: [], }
      } else {
        {
          model: {
            ..stored,
            scroll_rec: Some({ scroll_to: req, done: false, }),
          },
          events: [],
        }
      }
    }
    ScrolledByUser =>
      match stored.scroll_rec {
        None => { model: stored, events: [], }
        Some(rec) =>
          if rec.done {
            { model: stored, events: [], }
          } else {
            {
              model: {
                ..stored,
                scroll_rec: Some({ scroll_to: rec.scroll_to, done: true, }),
              },
              events: [],
            }
          }
      }
    MeasuredItems(epoch~, width~, items~) => {
      let model = v_current(stored, props)
      let (next, changed) = v_apply_measured_items(
        model,
        props,
        epoch,
        width,
        items[:],
      )
      if !changed {
        { model: stored, events: [], }
      } else {
        let layout = v_layout_of(next, props)
        v_announce(next, props, layout)
      }
    }
    MeasuredItemSize(index~, key~, size~) => {
      let model = v_current(stored, props)
      if !props.measure {
        return { model, events: [], }
      }
      let skey = match key {
        Some(k) => k
        None => Virtualizer::size_key(props, index)
      }
      let unchanged = match model.sizes_map.get(skey) {
        Some(prev) => Virtualizer::same(prev, size)
        None => false
      }
      if unchanged {
        { model, events: [], }
      } else {
        let sizes = v_copy_sizes(model.sizes_map)
        sizes[skey] = size
        let next : VirtualizerModel = { ..model, sizes_map: sizes, }
        let layout = v_layout_of(next, props)
        v_announce(next, props, layout)
      }
    }
    FocusedItem(index~, key~) => {
      let model = v_current(stored, props)
      { model: { ..model, focused_val: Some({ index, key, }), }, events: [], }
    }
    BlurredItems => {
      let model = v_current(stored, props)
      { model: { ..model, focused_val: None, }, events: [], }
    }
    ScrolledViewport(offset~, height~, length~, scrolling~) => {
      let model = v_current(stored, props)
      let next : VirtualizerModel = {
        ..model,
        offset_val: offset,
        height_val: height,
        length_val: length,
        scrolling_val: scrolling,
      }
      let layout = v_layout_of(next, props)
      v_announce(next, props, layout)
    }
    ScrollEnded => {
      let model = v_current(stored, props)
      if !model.scrolling_val {
        { model, events: [], }
      } else {
        let next : VirtualizerModel = {
          ..model,
          scrolling_val: false,
          lead_val: 0.0,
        }
        let layout = v_layout_of(next, props)
        v_announce(next, props, layout)
      }
    }
  }
}

///|
/// Compute the deterministic `VirtualPlan` (mounted ranges, item indices, sticky pinning,
/// spacer sizes, and target jump offset) for `stored` and `props`.
pub fn Virtualizer::plan(
  stored : VirtualizerModel,
  props : VirtualizerProps,
) -> VirtualPlan {
  let model = v_current(stored, props)
  let layout = v_layout_of(model, props)
  let resting = v_resting_band(model, props, layout)
  let fresh = Virtualizer::fresh_of(model, props)
  let waiting_req = match fresh {
    Some(r) => Some(r)
    None => v_held_of(model)
  }
  let request = v_pending_of(waiting_req, props, layout)
  let (band, target_offset) = match request {
    None => (resting, None)
    Some(req) => {
      let pb = v_pending_band(model, layout, req, resting)
      (Some(pb), Some(pb.start))
    }
  }
  let lead = match request {
    None => model.lead_val
    Some(_) => 0.0
  }
  let win = v_window_of(model, props, layout, band, lead)
  let items : Array[Int32] = []
  for r in win.ranges {
    for idx in r.start..<r.end {
      items.push(idx)
    }
  }
  let (first, last) = match win.visible {
    None => (None, None)
    Some((r0, r1)) =>
      (Some(v_bounds_of(layout, r0)), Some(v_bounds_of(layout, r1)))
  }
  {
    epoch: model.epoch_val,
    count: layout.count,
    lanes: layout.lanes,
    gap: layout.gap,
    total: layout.total,
    reserve_start: props.reserve_start,
    ranges: win.ranges,
    items,
    window: win.window,
    before: win.before,
    gaps: win.gaps,
    after: win.after,
    first,
    last,
    fresh,
    request,
    waiting: waiting_req is Some(_),
    target_offset,
    pinned_sticky: win.pinned_sticky,
    approaching_sticky: win.approaching_sticky,
    row_offsets: layout.offsets,
  }
}

///|
/// Return the viewport start offset where `scroll_to` lands, or `None` if its target
/// item is not present in the list.
pub fn Virtualizer::target_of(
  stored : VirtualizerModel,
  props : VirtualizerProps,
  scroll_to : ScrollTo,
) -> Double? {
  let model = v_current(stored, props)
  let layout = v_layout_of(model, props)
  match v_pending_of(Some(scroll_to), props, layout) {
    None => None
    Some(req) =>
      Some(
        v_pending_band(model, layout, req, v_resting_band(model, props, layout)).start,
      )
  }
}
