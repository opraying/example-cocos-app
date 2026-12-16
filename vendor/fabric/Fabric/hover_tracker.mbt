///|
/// Platform-neutral ordered hover state machine and 2D inverse-transform hit-test helper.

///|
/// Hover transition event produced by `HoverTracker`.
#derive(Eq, Debug)
pub(all) enum HoverEventKind {
  MouseLeave
  MouseEnter
}

///|
#derive(Eq, Debug)
pub(all) struct HoverEvent {
  kind : HoverEventKind
  id : Int32
}

///|
/// Tracks currently hovered node IDs outermost-first (`over`), emitting
/// leaving views innermost-first then entering views outermost-first on move.
pub struct HoverTracker {
  priv over : Array[Int32]
}

///|
pub fn HoverTracker::new() -> HoverTracker {
  { over: [], }
}

///|
pub fn HoverTracker::over(self : HoverTracker) -> Array[Int32] {
  self.over.copy()
}

///|
pub fn HoverTracker::clear(self : HoverTracker) -> Unit {
  self.over.clear()
}

///|
pub fn HoverTracker::forget(self : HoverTracker, id : Int32) -> Unit {
  self.over.retain(fn(o) { o != id })
}

///|
/// Update the hovered stack to `under` (outermost first) and return ordered
/// leave (innermost first) then enter (outermost first) transitions.
pub fn HoverTracker::move_over(
  self : HoverTracker,
  under : Array[Int32],
) -> Array[HoverEvent] {
  // Deduplicate the hit chain (outermost-first) so repeated ids can never
  // emit duplicate enter/leave events.
  let chain : Array[Int32] = []
  for id in under {
    if !chain.contains(id) {
      chain.push(id)
    }
  }
  let events : Array[HoverEvent] = []
  let mut i = self.over.length() - 1
  while i >= 0 {
    let id = self.over[i]
    // Proved diff classification (`runtime_hover_event`): 1 == leave.
    if @FabricKernel.runtime_hover_event(true, chain.contains(id)) == 1 {
      events.push({ kind: MouseLeave, id, })
    }
    i -= 1
  }
  for id in chain {
    // Proved diff classification (`runtime_hover_event`): 2 == enter.
    if @FabricKernel.runtime_hover_event(self.over.contains(id), true) == 2 {
      events.push({ kind: MouseEnter, id, })
    }
  }
  self.over.clear()
  for id in chain {
    self.over.push(id)
  }
  events
}

///|
/// Map a point `(lx, ly)` in a node's untransformed local box back through
/// its centered `Transform2D` (`tx`, `ty`, `sx`, `sy`, `rotate_deg`).
/// Returns `None` when the transform is singular (`sx == 0` or `sy == 0`).
pub fn inv_transform_local_pt(
  lx : Double,
  ly : Double,
  frame : Rect,
  tr : Transform2D,
) -> (Double, Double)? {
  if tr.tx == 0.0 &&
    tr.ty == 0.0 &&
    tr.sx == 1.0 &&
    tr.sy == 1.0 &&
    tr.rotate_deg == 0.0 {
    return Some((lx, ly))
  }
  if tr.sx == 0.0 || tr.sy == 0.0 {
    return None
  }
  let cx = frame.w * 0.5
  let cy = frame.h * 0.5
  let px = lx - cx - tr.tx
  let py = ly - cy - tr.ty
  let (rx, ry) = if tr.rotate_deg != 0.0 {
    let rad = tr.rotate_deg * @math.PI / 180.0
    let c = @math.cos(rad)
    let s = @math.sin(rad)
    (px * c + py * s, -px * s + py * c)
  } else {
    (px, py)
  }
  Some((rx / tr.sx + cx, ry / tr.sy + cy))
}
