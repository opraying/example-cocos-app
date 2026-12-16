///|
/// List viewport visibility & readiness tracking (`ListSight[K]` and `ListSightTracker[K]`)
/// (`native+js`, zero FFI).
///
/// Separates transient scroll-frame visibility (`compute_live`) from deduplicated
/// settled visibility reports (`commit_settled`) and guards `whole` and `foot_whole`
/// so items still entering or unready (`!is_ready || is_entering`) never mark a
/// list item or footer as fully seen.

///|
/// Item geometry and readiness metadata consumed by `ListSightTracker`.
#derive(Eq, @debug.Debug)
pub(all) struct SightItem[K] {
  key : K
  start : Double
  end : Double
  is_ready : Bool
  is_entering : Bool
}

///|
/// Construct a `SightItem[K]` covering `[start, end)` along the scroll axis.
pub fn[K] SightItem::new(
  key : K,
  start : Double,
  end : Double,
  is_ready~ : Bool = true,
  is_entering~ : Bool = false,
) -> SightItem[K] {
  { key, start, end, is_ready, is_entering, }
}

///|
/// Computed visibility snapshot over a viewport range `[viewport_start, viewport_end)`.
#derive(Eq, @debug.Debug)
pub(all) struct ListSight[K] {
  first : K?
  last : K?
  whole : Array[K]
  at_foot : Bool
  foot_whole : Bool
}

///|
/// Construct an empty `ListSight[K]`.
pub fn[K] ListSight::empty() -> ListSight[K] {
  { first: None, last: None, whole: [], at_foot: false, foot_whole: false, }
}

///|
/// Evaluate raw `ListSight[K]` from ordered items against `[viewport_start, viewport_end)`.
///
/// Items with `!is_ready || is_entering` may appear in `first`/`last` when
/// overlapping the viewport, and the foot item may set `at_foot = true`,
/// but unready or entering items MUST NEVER enter `whole` or set `foot_whole = true`.
pub fn[K : Eq] evaluate_list_sight(
  items : ArrayView[SightItem[K]],
  viewport_start : Double,
  viewport_end : Double,
  foot_key~ : K? = None,
  whole_tolerance~ : Double = 0.001,
) -> ListSight[K] {
  if items.is_empty() || viewport_end <= viewport_start {
    return ListSight::empty()
  }
  let tol = if whole_tolerance > 0.0 { whole_tolerance } else { 0.0 }
  let mut first : K? = None
  let mut last : K? = None
  let whole : Array[K] = []
  let mut at_foot = false
  let mut foot_whole = false
  for item in items {
    if item.end <= item.start {
      continue
    }
    let overlaps = item.end > viewport_start && item.start < viewport_end
    if !overlaps {
      continue
    }
    if first is None {
      first = Some(item.key)
    }
    last = Some(item.key)
    let is_settled = item.is_ready && !item.is_entering
    let fits_whole = item.start >= viewport_start - tol &&
      item.end <= viewport_end + tol
    let item_whole = is_settled && fits_whole
    if item_whole {
      whole.push(item.key)
    }
    match foot_key {
      Some(fk) =>
        if item.key == fk {
          at_foot = true
          if item_whole {
            foot_whole = true
          }
        }
      None => ()
    }
  }
  { first, last, whole, at_foot, foot_whole, }
}

///|
/// Build `SightItem[K]` descriptors for the active window of a `VirtualListState`.
pub fn[K] VirtualListState::build_sight_items(
  self : VirtualListState,
  keys : ArrayView[K],
  scroll_offset : Double,
  viewport_extent : Double,
  is_ready? : (Int32, K) -> Bool,
  is_entering? : (Int32, K) -> Bool,
  overscan~ : Double = 0.0,
) -> Array[SightItem[K]] {
  let n = keys.length().min(self.count)
  if n <= 0 || viewport_extent <= 0.0 {
    return []
  }
  let win = self.visible_window(scroll_offset, viewport_extent, overscan~)
  let start = win.start_index.clamp(min=0, max=n)
  let end = win.end_index.clamp(min=start, max=n)
  let out : Array[SightItem[K]] = Array(capacity=end - start)
  for idx = start; idx < end; idx = idx + 1 {
    let key = keys[idx]
    let item_start = self.item_offset(idx)
    let item_end = item_start + self.item_extent(idx)
    let ready = match is_ready {
      Some(f) => f(idx, key)
      None => self.is_item_measured(idx)
    }
    let entering = match is_entering {
      Some(f) => f(idx, key)
      None => false
    }
    out.push({
      key,
      start: item_start,
      end: item_end,
      is_ready: ready,
      is_entering: entering,
    })
  }
  out
}

///|
/// Stateful tracker separating transient `compute_live` visibility probes from
/// deduplicated `commit_settled` snapshots.
pub struct ListSightTracker[K] {
  priv mut live_sight : ListSight[K]?
  priv mut settled_sight : ListSight[K]?
  priv mut live_count : Int32
  priv mut settled_count : Int32
}

///|
/// Construct a fresh `ListSightTracker[K]` with empty live and settled history.
pub fn[K] ListSightTracker::new() -> ListSightTracker[K] {
  { live_sight: None, settled_sight: None, live_count: 0, settled_count: 0, }
}

///|
/// Return the most recent transient `ListSight[K]` from `compute_live`, if any.
pub fn[K] ListSightTracker::last_live(
  self : ListSightTracker[K],
) -> ListSight[K]? {
  self.live_sight
}

///|
/// Return the most recent committed steady `ListSight[K]` from `commit_settled`, if any.
pub fn[K] ListSightTracker::last_settled(
  self : ListSightTracker[K],
) -> ListSight[K]? {
  self.settled_sight
}

///|
/// Return total `compute_live` evaluations recorded by this tracker.
pub fn[K] ListSightTracker::live_count(self : ListSightTracker[K]) -> Int32 {
  self.live_count
}

///|
/// Return total deduplicated `commit_settled` state changes emitted by this tracker.
pub fn[K] ListSightTracker::settled_count(self : ListSightTracker[K]) -> Int32 {
  self.settled_count
}

///|
/// Clear stored live and settled snapshots and counters.
pub fn[K] ListSightTracker::reset(self : ListSightTracker[K]) -> Unit {
  self.live_sight = None
  self.settled_sight = None
  self.live_count = 0
  self.settled_count = 0
}

///|
/// Evaluate transient scroll-frame visibility without modifying `last_settled`.
pub fn[K : Eq] ListSightTracker::compute_live(
  self : ListSightTracker[K],
  items : ArrayView[SightItem[K]],
  viewport_start : Double,
  viewport_end : Double,
  foot_key~ : K? = None,
  whole_tolerance~ : Double = 0.001,
) -> ListSight[K] {
  let sight = evaluate_list_sight(
    items,
    viewport_start,
    viewport_end,
    foot_key~,
    whole_tolerance~,
  )
  self.live_sight = Some(sight)
  self.live_count += 1
  sight
}

///|
/// Evaluate steady-state visibility after scroll/animation settle and commit it if
/// changed. Returns `(sight, changed)` so identical settled states do not spam listeners.
pub fn[K : Eq] ListSightTracker::commit_settled(
  self : ListSightTracker[K],
  items : ArrayView[SightItem[K]],
  viewport_start : Double,
  viewport_end : Double,
  foot_key~ : K? = None,
  whole_tolerance~ : Double = 0.001,
) -> (ListSight[K], Bool) {
  let sight = evaluate_list_sight(
    items,
    viewport_start,
    viewport_end,
    foot_key~,
    whole_tolerance~,
  )
  self.live_sight = Some(sight)
  match self.settled_sight {
    Some(prev) => if prev == sight { return (sight, false) }
    None => ()
  }
  self.settled_sight = Some(sight)
  self.settled_count += 1
  (sight, true)
}
