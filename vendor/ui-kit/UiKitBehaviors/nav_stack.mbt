///|
/// Headless navigation stack state machine (`NavStackModel`, `NavEntry`,
/// `NavMode`) with monotonic `serial` identity, top-2 active / deeper-parked
/// lifecycle, and swipe-back commit arbitration (`should_commit_pop`).

///|
#derive(Eq, Hash, Debug)
pub(all) enum NavMode {
  Idle
  Pushing
  Popping
  Dragging
  Cancelling
}

///|
#derive(Eq, Hash, Debug)
pub(all) struct NavEntry[T] {
  serial : Int32
  route : T
  parked : Bool
}

///|
/// Commit swipe-back pop when progress >= 0.42 or horizontal flick vx >= 500 pt/s.
pub fn should_commit_pop(progress : Double, vx : Double) -> Bool {
  if progress.is_nan() || vx.is_nan() {
    false
  } else {
    progress >= 0.42 || vx >= 500.0
  }
}

///|
/// Horizontal edge-swipe claim guard (`x <= edge_width`, `dx > slop`, `dx >= 1.2 * |dy|`).
pub fn claims_nav_edge_swipe(
  x : Double,
  dx : Double,
  dy : Double,
  edge_width~ : Double = 28.0,
  slop~ : Double = 6.0,
) -> Bool {
  x >= 0.0 && x <= edge_width && dx > slop && dx >= 1.2 * dy.abs()
}

///|
pub struct NavStackModel[T] {
  entries : Array[NavEntry[T]]
  mut next_serial : Int32
  mut mode_val : NavMode
  mut progress_val : Double
}

///|
fn[T] recompute_nav_parked(entries : Array[NavEntry[T]]) -> Unit {
  let n = entries.length()
  for i = 0; i < n; i = i + 1 {
    let e = entries[i]
    let parked = i < n - 2
    if e.parked != parked {
      entries[i] = { ..e, parked, }
    }
  }
}

///|
pub fn[T] NavStackModel::new(root : T) -> NavStackModel[T] {
  {
    entries: [{ serial: 1, route: root, parked: false, }],
    next_serial: 2,
    mode_val: Idle,
    progress_val: 0.0,
  }
}

///|
pub fn[T] NavStackModel::depth(self : NavStackModel[T]) -> Int32 {
  self.entries.length()
}

///|
pub fn[T] NavStackModel::mode(self : NavStackModel[T]) -> NavMode {
  self.mode_val
}

///|
pub fn[T] NavStackModel::progress(self : NavStackModel[T]) -> Double {
  self.progress_val
}

///|
pub fn[T] NavStackModel::top(self : NavStackModel[T]) -> NavEntry[T] {
  self.entries[self.entries.length() - 1]
}

///|
pub fn[T] NavStackModel::items(self : NavStackModel[T]) -> Array[NavEntry[T]] {
  self.entries.copy()
}

///|
pub fn[T] NavStackModel::can_pop(self : NavStackModel[T]) -> Bool {
  self.entries.length() > 1
}

///|
/// Push a new route instance with a fresh monotonic `serial`, keeping only the
/// top 2 entries unparked and parking deeper entries.
pub fn[T] NavStackModel::push(
  self : NavStackModel[T],
  route : T,
  animate~ : Bool = true,
) -> NavEntry[T] {
  if self.mode_val == Popping && self.entries.length() > 1 {
    ignore(self.entries.pop())
  }
  let entry : NavEntry[T] = { serial: self.next_serial, route, parked: false, }
  self.next_serial = self.next_serial + 1
  self.entries.push(entry)
  recompute_nav_parked(self.entries)
  self.mode_val = if animate { Pushing } else { Idle }
  self.progress_val = 0.0
  entry
}

///|
/// Begin an animated pop transition if `depth > 1`.
pub fn[T] NavStackModel::begin_pop(self : NavStackModel[T]) -> Bool {
  if !self.can_pop() {
    return false
  }
  self.mode_val = Popping
  self.progress_val = 0.0
  true
}

///|
/// Begin an interactive swipe-back drag if `depth > 1`.
pub fn[T] NavStackModel::begin_drag(self : NavStackModel[T]) -> Bool {
  if !self.can_pop() {
    return false
  }
  self.mode_val = Dragging
  self.progress_val = 0.0
  true
}

///|
/// Update interactive swipe-back progress in `[0.0, 1.0]`.
pub fn[T] NavStackModel::drag_progress(
  self : NavStackModel[T],
  progress : Double,
) -> Double {
  if self.mode_val != Dragging || !self.can_pop() {
    return self.progress_val
  }
  self.progress_val = progress.clamp(min=0.0, max=1.0)
  self.progress_val
}

///|
/// Release interactive swipe-back with velocity `vx` (pt/s). Returns `true`
/// if committed (`Popping`), `false` if spring-cancelling (`Cancelling`).
pub fn[T] NavStackModel::release_drag(
  self : NavStackModel[T],
  vx : Double,
) -> Bool {
  if self.mode_val != Dragging || !self.can_pop() {
    return false
  }
  if should_commit_pop(self.progress_val, vx) {
    self.mode_val = Popping
    true
  } else {
    self.mode_val = Cancelling
    false
  }
}

///|
/// Complete any active transition (`Pushing`, `Popping`, or `Cancelling`),
/// returning the removed entry when a `Popping` transition finishes.
pub fn[T] NavStackModel::settle(self : NavStackModel[T]) -> NavEntry[T]? {
  match self.mode_val {
    Popping => {
      let popped = if self.entries.length() > 1 {
        let p = self.entries.pop()
        recompute_nav_parked(self.entries)
        p
      } else {
        None
      }
      self.mode_val = Idle
      self.progress_val = 0.0
      popped
    }
    Pushing | Cancelling => {
      self.mode_val = Idle
      self.progress_val = 0.0
      None
    }
    Idle | Dragging => None
  }
}

///|
/// Pop the top route immediately without an intermediate `Popping` phase.
pub fn[T] NavStackModel::pop_immediate(self : NavStackModel[T]) -> NavEntry[T]? {
  if !self.can_pop() {
    return None
  }
  let popped = self.entries.pop()
  recompute_nav_parked(self.entries)
  self.mode_val = Idle
  self.progress_val = 0.0
  popped
}
