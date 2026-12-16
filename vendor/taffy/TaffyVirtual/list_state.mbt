/// - **Overlay**: raii-async — Headless virtualized list state machine (`ListState`) managing variable item heights, slot pools, and anchor tracking.

///|
/// Headless virtualized list state: item sizes, Fenwick row offsets, render
/// window, cell recycling, sticky headers, and scroll anchoring.

///|
pub(all) struct ListState {
  mut count : UInt32
  mut estimated : Double
  /// Items per row (`numColumns`).
  mut columns : UInt32
  /// Measured main-axis sizes; NaN = not measured yet.
  mut sizes : Array[Double]
  /// Row sizes (largest item of each row) plus the gap after the row.
  mut rows : Fenwick
  mut slots : Array[ListSlot]
  mut by_index : Map[UInt32, UInt32]
  mut free : Array[UInt32]
  /// `[header, footer, empty]`.
  mut extras : Array[ListExtra]
  mut content : ListContentStyle
  mut content_style : ListContentStyle
  mut content_class : ListContentStyle
  mut horizontal : Bool
  /// Shown mirrored (horizontal RTL).
  mut mirrored : Bool
  mut inverted : Bool
  /// `maintainVisibleContentPosition` autoscroll threshold.
  mut follow_end : Double?
  mut sticky : Array[UInt32]
  mut kept : Array[UInt32]
  mut sticky_offset : Double
  /// TODO(animation): Core animated sticky node.
  mut sticky_node : Int32?
  mut sent_sticky : Array[ListStickyRange]
  mut viewability : ListViewability
  mut viewable : (UInt32, UInt32)?
  mut end_threshold : Double
  mut start_threshold : Double
  mut offset : Double
  mut viewport : Double
  mut dirty : Bool
  mut cells_cross : Double
  mut load_more_at : UInt32?
  mut load_more_at_start : UInt32?
  mut loads_at_start : Bool
  mut moved_by_scroll : Bool
  mut anchored_end : Double
  mut issued : UInt32
  mut pending : Array[(UInt32, ListPendingScroll)]
  mut moved : Array[(UInt32, UInt32)]
  mut items_changed : Bool
  mut paced : Bool
  mut lead : Double
  mut splice_anchor : Double
  mut pin : ListPin?
  mut parent : Bool
  mut outer : ListOuter?
  mut outer_start : Double
  mut limits_min : Double
  mut limits_max : Double
  /// TODO(taffy/Core): spacer NodeId + length in parent mode.
  mut spacer : (Int32, Double)?
  mut set_aside : ListSetAside?
  mut ignored : UInt32
  mut warned : UInt32
}

///|
/// `ListState::new` layout helper.
pub fn ListState::new() -> ListState {
  {
    count: 0U,
    estimated: 50.0,
    columns: 1U,
    sizes: [],
    rows: Fenwick::empty(),
    slots: [],
    by_index: Map([]),
    free: [],
    extras: [ListExtra::none(), ListExtra::none(), ListExtra::none()],
    content: ListContentStyle::default(),
    content_style: ListContentStyle::default(),
    content_class: ListContentStyle::default(),
    horizontal: false,
    mirrored: false,
    inverted: false,
    follow_end: None,
    sticky: [],
    kept: [],
    sticky_offset: 0.0,
    sticky_node: None,
    sent_sticky: [],
    viewability: ListViewability::default(),
    viewable: None,
    end_threshold: LIST_END_THRESHOLD,
    start_threshold: LIST_START_THRESHOLD,
    offset: 0.0,
    viewport: 0.0,
    dirty: true,
    cells_cross: @double.not_a_number,
    load_more_at: None,
    load_more_at_start: None,
    loads_at_start: false,
    moved_by_scroll: false,
    anchored_end: @double.not_a_number,
    issued: 0U,
    pending: [],
    moved: [],
    items_changed: false,
    paced: false,
    lead: 0.0,
    splice_anchor: 0.0,
    pin: None,
    parent: false,
    outer: None,
    outer_start: @double.not_a_number,
    limits_min: 0.0,
    limits_max: 0.0,
    spacer: None,
    set_aside: None,
    ignored: 0U,
    warned: 0U,
  }
}

///|
/// Switches to (or from) virtualizing against the view around the list.
pub fn ListState::set_parent(self : ListState, parent : Bool) -> Unit {
  if parent == self.parent {
    return
  }
  self.parent = parent
  self.outer = None
  self.outer_start = @double.not_a_number
  self.pin = None
  self.dirty = true
  self.anchored_end = @double.not_a_number
  if parent {
    let set_aside : ListSetAside = {
      inverted: self.inverted,
      follow_end: self.follow_end,
    }
    self.inverted = false
    self.follow_end = None
    if set_aside.inverted {
      self.ignored = self.ignored | LIST_IGNORED_INVERTED
    }
    match set_aside.follow_end {
      Some(_) => self.ignored = self.ignored | LIST_IGNORED_FOLLOW_END
      None => ()
    }
    self.set_aside = Some(set_aside)
  } else {
    match self.set_aside {
      None => ()
      Some(set_aside) => {
        self.inverted = set_aside.inverted
        self.follow_end = set_aside.follow_end
        self.set_aside = None
      }
    }
  }
}

///|
/// Parent mode: list starts at `start` of its view's content.
/// Returns whether the list's window moved.
pub fn ListState::set_outer(
  self : ListState,
  start : Double,
  offset : Double,
  viewport : Double,
  max : Double,
  settled : Bool,
) -> Bool {
  let shift = start - self.outer_start
  if shift != 0.0 && !shift.is_nan() {
    match self.pin {
      None => ()
      Some(pin) => pin.at = pin.at - shift
    }
  }
  self.outer_start = start
  let min_lim = -start
  let max_lim = (max - start).max(min_lim)
  self.limits_min = min_lim
  self.limits_max = max_lim
  let resized = viewport != self.viewport
  self.viewport = viewport
  let before = self.offset
  self.moved_to(offset - start, settled)
  resized || before != self.offset
}

///|
/// `ListState::clamped` layout helper.
pub fn ListState::clamped(self : ListState, offset : Double) -> Double {
  let (min, max) = self.offset_limits()
  offset.clamp(min~, max~)
}

///|
fn ListState::offset_limits(self : ListState) -> (Double, Double) {
  if self.parent {
    (self.limits_min, self.limits_max)
  } else {
    (0.0, (self.content_len() - self.viewport).max(0.0))
  }
}

///|
/// `ListState::take_splice_anchor` layout helper.
pub fn ListState::take_splice_anchor(self : ListState) -> Double {
  let a = self.splice_anchor
  self.splice_anchor = 0.0
  a
}

///|
/// `ListState::issue_scroll_by` layout helper.
pub fn ListState::issue_scroll_by(self : ListState, delta : Double) -> Unit {
  self.issued = self.issued + 1U
  self.pending.push((self.issued, ListPendingScrollBy(delta)))
}

///|
/// `ListState::issue_scroll_to` layout helper.
pub fn ListState::issue_scroll_to(self : ListState, offset : Double) -> Unit {
  self.issued = self.issued + 1U
  self.pending.push((self.issued, ListPendingScrollTo(offset)))
}

///|
/// `ListState::reported` layout helper.
pub fn ListState::reported(
  self : ListState,
  offset : Double,
  applied : UInt32,
) -> Unit {
  self.pending.retain(p => {
    let (n, _) = p
    n > applied
  })
  let at = list_replay_pending(offset, self.pending)
  self.moved_to(at, self.pending.is_empty())
}

///|
/// `ListState::settled` layout helper.
pub fn ListState::settled(self : ListState) -> Bool {
  self.pending.is_empty()
}

///|
fn ListState::moved_to(self : ListState, at : Double, settled : Bool) -> Unit {
  if at != self.offset {
    let step = at - self.offset
    self.lead = if self.inverted { -step } else { step }
    if (at - self.offset).abs() > LIST_PIN_SLACK {
      self.moved_by_scroll = true
    }
    self.offset = at
    self.dirty = true
  }
  match self.pin {
    None => ()
    Some(pin) =>
      if settled {
        if (at - pin.at).abs() <= LIST_PIN_SLACK {
          if pin.animating {
            pin.animating = false
            self.dirty = true
          }
        } else if !pin.animating {
          self.pin = None
        }
      }
  }
}

///|
/// `ListState::pin` layout helper.
pub fn ListState::pin(
  self : ListState,
  target : ListPinTarget?,
  offset : Double,
  animated : Bool,
) -> Unit {
  self.moved_by_scroll = true
  match target {
    None => self.pin = None
    Some(t) => self.pin = Some({ target: t, at: offset, animating: animated, })
  }
}

///|
/// `ListState::target_offset` layout helper.
pub fn ListState::target_offset(
  self : ListState,
  target : ListPinTarget,
) -> Double {
  match target {
    ListPinTargetEnd => self.end_offset()
    ListPinTargetIndex(index~, view_position~, view_offset~) =>
      self.offset_for_index(index, view_position, view_offset)
  }
}

///|
/// `ListState::follow_pin` layout helper.
pub fn ListState::follow_pin(self : ListState, anchored : Double) -> ListFollow {
  match self.pin {
    None => ListFollowStay
    Some(pin) => {
      if self.viewport <= 0.0 {
        return ListFollowStay
      }
      let target = self.target_offset(pin.target)
      if pin.animating {
        pin.at = pin.at + anchored
        let follow = if (target - pin.at).abs() > LIST_PIN_SLACK {
          pin.at = target
          ListFollowTo(target)
        } else {
          ListFollowStay
        }
        self.pin = Some(pin)
        return follow
      }
      let delta = target - self.offset
      if delta != 0.0 {
        self.jump(target)
      }
      pin.at = target
      if self.viewport_measured() {
        self.pin = None
      } else {
        self.pin = Some(pin)
      }
      if delta == 0.0 {
        ListFollowStay
      } else {
        ListFollowBy(delta)
      }
    }
  }
}

///|
/// Whether a scroll command's target is still followed.
pub fn ListState::pinned(self : ListState) -> Bool {
  match self.pin {
    None => false
    Some(_) => true
  }
}

///|
fn ListState::viewport_measured(self : ListState) -> Bool {
  let start = self.natural_offset()
  match self.items_in(start, start + self.viewport) {
    None => true
    Some((first, last)) => {
      let fi = first.reinterpret_as_int()
      let li = last.reinterpret_as_int()
      for i = fi; i <= li; i = i + 1 {
        if self.sizes[i].is_nan() {
          return false
        }
      }
      true
    }
  }
}
