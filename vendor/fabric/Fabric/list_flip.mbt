///|
/// Visible-span FLIP preservation (`FlipQuietKind::{QuietReset, QuietDelta}`)
/// and quiet-frame detection (`is_quiet_frame`) (`native+js`, zero FFI).
///
/// Classifies list key mutations against the contiguous visible span covering
/// `showing ∪ before_showing`: mutations strictly outside that span return
/// `QuietDelta` so active FLIP animations are preserved across off-screen
/// prepends/appends, whereas any insertion, deletion, reorder, or mutation
/// touching the visible span or its boundaries returns `QuietReset`.

///|
/// Classification of how a keyed list mutation affects in-flight FLIP animations.
#derive(Eq, @debug.Debug)
pub(all) enum FlipQuietKind {
  QuietReset
  QuietDelta
}

///|
/// Half-open visible index range `[start_index, end_index)` within a list.
#derive(Eq, @debug.Debug)
pub(all) struct VisibleSpan {
  start_index : Int32
  end_index : Int32
}

///|
/// Construct a normalized half-open `VisibleSpan` (`[start_index, end_index)`).
pub fn VisibleSpan::new(start_index : Int32, end_index : Int32) -> VisibleSpan {
  let s = if start_index < 0 { 0 } else { start_index }
  let e = if end_index < s { s } else { end_index }
  { start_index: s, end_index: e, }
}

///|
/// Return `true` when this `VisibleSpan` covers zero items (`start_index >= end_index`).
pub fn VisibleSpan::is_empty(self : VisibleSpan) -> Bool {
  self.start_index >= self.end_index
}

///|
/// Convert a `VirtualWindow` to its half-open `VisibleSpan`.
pub fn VirtualWindow::to_visible_span(self : VirtualWindow) -> VisibleSpan {
  VisibleSpan::new(self.start_index, self.end_index)
}

///|
fn[K] slice_span_keys(keys : ArrayView[K], span : VisibleSpan) -> ArrayView[K] {
  let n = keys.length()
  if n == 0 || span.is_empty() {
    return keys[0:0]
  }
  let lo = span.start_index.clamp(min=0, max=n)
  let hi = span.end_index.clamp(min=lo, max=n)
  keys[lo:hi]
}

///|
/// Classify a list key update from `before_keys` to `after_keys` against the
/// contiguous visible span formed by `showing ∪ before_showing`.
///
/// - Returns `QuietDelta` when every key in the contiguous span `[lo..=hi]`
///   covering `showing ∪ before_showing` appears identically and in order in
///   both `before_keys` and `after_keys`, and none of `mutated_keys` touch it.
/// - Returns `QuietReset` when any key in `showing ∪ before_showing` is added,
///   deleted, reordered, replaced, or listed in `mutated_keys`.
pub fn[K : Eq + Hash] classify_flip_quiet(
  before_keys : ArrayView[K],
  after_keys : ArrayView[K],
  before_showing : ArrayView[K],
  showing : ArrayView[K],
  mutated_keys~ : ArrayView[K] = [],
) -> FlipQuietKind {
  if before_showing.is_empty() && showing.is_empty() {
    return QuietDelta
  }
  // Single state bitmask map: bit 1 = in span, bit 2 = seen in before,
  // bit 4 = seen in after, bit 8 = mutated.
  let state : Map[K, Int32] = Map(
    [],
    capacity=before_showing.length() + showing.length(),
  )
  let mut span_count = 0
  for k in before_showing {
    if !state.contains(k) {
      state.set(k, 1)
      span_count += 1
    }
  }
  for k in showing {
    if !state.contains(k) {
      state.set(k, 1)
      span_count += 1
    }
  }
  if span_count == 0 {
    return QuietDelta
  }

  let has_mutated = !mutated_keys.is_empty()
  if has_mutated {
    for k in mutated_keys {
      match state.get(k) {
        Some(v) => {
          if (v & 1) != 0 {
            return QuietReset
          }
          state.set(k, v | 8)
        }
        None => state.set(k, 8)
      }
    }
  }

  let mut before_hits = 0
  let mut before_lo = -1
  let mut before_hi = -1
  for i in 0..<before_keys.length() {
    let k = before_keys[i]
    match state.get(k) {
      Some(v) if (v & 1) != 0 => {
        if (v & 2) == 0 {
          state.set(k, v | 2)
          before_hits += 1
        }
        if before_lo < 0 {
          before_lo = i
        }
        before_hi = i
      }
      _ => ()
    }
  }
  if before_hits != span_count || before_lo < 0 {
    return QuietReset
  }

  let mut after_hits = 0
  let mut after_lo = -1
  let mut after_hi = -1
  for i in 0..<after_keys.length() {
    let k = after_keys[i]
    match state.get(k) {
      Some(v) if (v & 1) != 0 => {
        if (v & 4) == 0 {
          state.set(k, v | 4)
          after_hits += 1
        }
        if after_lo < 0 {
          after_lo = i
        }
        after_hi = i
      }
      _ => ()
    }
  }
  if after_hits != span_count || after_lo < 0 {
    return QuietReset
  }

  let before_len = before_hi - before_lo + 1
  let after_len = after_hi - after_lo + 1
  if before_len != after_len {
    return QuietReset
  }
  for i in 0..<before_len {
    let bk = before_keys[before_lo + i]
    if bk != after_keys[after_lo + i] {
      return QuietReset
    }
    if has_mutated {
      match state.get(bk) {
        Some(v) if (v & 8) != 0 => return QuietReset
        _ => ()
      }
    }
  }
  QuietDelta
}

///|
/// Classify a list key update using half-open `VisibleSpan` index ranges in
/// `before_keys` and `after_keys`.
pub fn[K : Eq + Hash] classify_flip_quiet_spans(
  before_keys : ArrayView[K],
  after_keys : ArrayView[K],
  before_span : VisibleSpan,
  after_span : VisibleSpan,
  mutated_keys~ : ArrayView[K] = [],
) -> FlipQuietKind {
  let before_showing = slice_span_keys(before_keys, before_span)
  let showing = slice_span_keys(after_keys, after_span)
  classify_flip_quiet(
    before_keys,
    after_keys,
    before_showing,
    showing,
    mutated_keys~,
  )
}

///|
/// Classify a keyed update for this `VirtualListState` by resolving `showing`
/// at `(scroll_offset, viewport_extent, overscan)` and checking the contiguous
/// `showing ∪ before_showing` span.
pub fn[K : Eq + Hash] VirtualListState::classify_flip_quiet(
  self : VirtualListState,
  before_keys : ArrayView[K],
  after_keys : ArrayView[K],
  before_span : VisibleSpan,
  scroll_offset : Double,
  viewport_extent : Double,
  overscan~ : Double = 0.0,
  mutated_keys~ : ArrayView[K] = [],
) -> FlipQuietKind {
  let after_span = self
    .visible_window(scroll_offset, viewport_extent, overscan~)
    .to_visible_span()
  classify_flip_quiet_spans(
    before_keys,
    after_keys,
    before_span,
    after_span,
    mutated_keys~,
  )
}

///|
/// Stateful FLIP preservation tracker recording active FLIP animations,
/// `QuietDelta` preservations, `QuietReset` invalidations, and quiet frames.
pub struct ListFlipTracker[K] {
  priv mut keys : Array[K]
  priv mut showing : Array[K]
  priv mut active_flips : Int32
  priv mut delta_count : Int32
  priv mut reset_count : Int32
  priv mut quiet_frame_count : Int32
  priv mut last_kind : FlipQuietKind
}

///|
/// Construct a `ListFlipTracker` initialized with `keys` and `showing` keys.
pub fn[K] ListFlipTracker::new(
  keys~ : ArrayView[K] = [],
  showing~ : ArrayView[K] = [],
) -> ListFlipTracker[K] {
  {
    keys: keys.to_owned(),
    showing: showing.to_owned(),
    active_flips: 0,
    delta_count: 0,
    reset_count: 0,
    quiet_frame_count: 0,
    last_kind: QuietDelta,
  }
}

///|
/// Register `count` active FLIP animations on the currently visible rows.
pub fn[K] ListFlipTracker::begin_flips(
  self : ListFlipTracker[K],
  count : Int32,
) -> Unit {
  if count > 0 {
    self.active_flips = count
  }
}

///|
/// Return the number of active FLIP animations currently preserved.
pub fn[K] ListFlipTracker::active_flips(self : ListFlipTracker[K]) -> Int32 {
  self.active_flips
}

///|
/// Return the number of `QuietDelta` updates processed without resetting FLIPs.
pub fn[K] ListFlipTracker::delta_count(self : ListFlipTracker[K]) -> Int32 {
  self.delta_count
}

///|
/// Return the number of `QuietReset` updates that invalidated active FLIPs.
pub fn[K] ListFlipTracker::reset_count(self : ListFlipTracker[K]) -> Int32 {
  self.reset_count
}

///|
/// Return the number of zero-diff quiet list frames observed.
pub fn[K] ListFlipTracker::quiet_frame_count(
  self : ListFlipTracker[K],
) -> Int32 {
  self.quiet_frame_count
}

///|
/// Return the `FlipQuietKind` produced by the most recent `reconcile_keys` call.
pub fn[K] ListFlipTracker::last_kind(
  self : ListFlipTracker[K],
) -> FlipQuietKind {
  self.last_kind
}

///|
/// Reconcile `next_keys` and `next_showing` against the tracked visible span.
/// Preserves `active_flips` on `QuietDelta` and resets them to `0` on `QuietReset`.
pub fn[K : Eq + Hash] ListFlipTracker::reconcile_keys(
  self : ListFlipTracker[K],
  next_keys : ArrayView[K],
  next_showing : ArrayView[K],
  mutated_keys~ : ArrayView[K] = [],
) -> FlipQuietKind {
  let is_identical = mutated_keys.is_empty() &&
    self.keys[:] == next_keys &&
    self.showing[:] == next_showing
  if is_identical {
    self.quiet_frame_count += 1
  }
  let kind = classify_flip_quiet(
    self.keys[:],
    next_keys,
    self.showing[:],
    next_showing,
    mutated_keys~,
  )
  match kind {
    QuietDelta => self.delta_count += 1
    QuietReset => {
      self.reset_count += 1
      self.active_flips = 0
    }
  }
  self.keys = next_keys.to_owned()
  self.showing = next_showing.to_owned()
  self.last_kind = kind
  kind
}

///|
/// Return `true` when a frame produced zero structural, layout, or prop
/// mutations and has no active scroll/nav animations, allowing hosts to skip
/// redundant redraw and present calls.
pub fn is_quiet_frame(
  reconcile_mutations~ : Int32 = 0,
  layout_passes~ : Int32 = 0,
  prop_patches~ : Int32 = 0,
  scrolls_active~ : Bool = false,
  nav_active~ : Bool = false,
) -> Bool {
  reconcile_mutations == 0 &&
  layout_passes == 0 &&
  prop_patches == 0 &&
  !scrolls_active &&
  !nav_active
}

///|
/// Return `true` when `self` carries zero property updates (`self.is_empty()`),
/// allowing zero-diff visual frames to skip redundant redraw/present.
pub fn ViewPropsPatch::is_quiet_frame(self : ViewPropsPatch) -> Bool {
  self.is_empty()
}

///|
/// Return `true` when a `DisplayFrameSummary` reflects an idle zero-diff frame
/// (`!scrolls_active && !nav_active && ax_updates == 0 && !wants_next_frame && emitted_events == 0`).
pub fn DisplayFrameSummary::is_quiet_frame(self : DisplayFrameSummary) -> Bool {
  !self.scrolls_active &&
  !self.nav_active &&
  self.ax_updates == 0 &&
  !self.wants_next_frame &&
  self.emitted_events == 0
}

///|
/// Attach or detach an optional `WorkMeter` for frame instrumentation.
pub fn[D] FabricCoordinator::set_work_meter(
  self : FabricCoordinator[D],
  meter : WorkMeter?,
) -> Unit {
  self.work_meter = meter
}

///|
/// Return `true` when the most recently completed display frame was quiet
/// (zero structural/layout/prop mutations, zero AX updates, zero active animations).
pub fn[D] FabricCoordinator::is_quiet_frame(
  self : FabricCoordinator[D],
) -> Bool {
  self.last_frame_quiet
}

///|
/// Return `true` when the host should redraw/present after the latest display frame.
pub fn[D] FabricCoordinator::should_present_frame(
  self : FabricCoordinator[D],
) -> Bool {
  !self.last_frame_quiet
}
