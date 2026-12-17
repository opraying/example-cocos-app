///|
/// True-layer drag reorder controller (`ReorderController`) and interactive
/// `reorderable_list` component (`holt/components`):
/// Zero-screenshot drag reorder via real node offset / placeholder swap,
/// supporting drag threshold, section/disabled boundary clamping, live cross-item
/// swap, edge auto-scroll velocity, cancel/revert, and release commit callback.
///
/// P6 exception: `reorderable_list[T, Msg, R]` is generic over item type `T`,
/// so it remains a direct `@Ui.ViewNode` helper in `UiKitReactive` rather than
/// a monomorphic registry entry in `UiKitAuthoring`.

///|
/// Current lifecycle phase of a `ReorderController`.
#derive(Eq, Debug)
pub(all) enum ReorderPhase {
  Idle
  Armed(index~ : Int32, start_x~ : Double, start_y~ : Double)
  Dragging(
    from_index~ : Int32,
    current_index~ : Int32,
    dx~ : Double,
    dy~ : Double,
  )
}

///|
/// Result emitted when a drag reorder finishes on a different target slot.
#derive(Eq, Debug)
pub(all) struct ReorderCommit {
  from_index : Int32
  to_index : Int32
}

///|
/// Pure MoonBit state machine for zero-screenshot true-layer drag reorder.
pub struct ReorderController {
  mut item_count : Int32
  item_extent : Double
  spacing : Double
  drag_threshold : Double
  edge_scroll_zone : Double
  max_edge_scroll_speed : Double
  mut disabled_indices : Array[Int32]
  mut bounds_lo : Int32
  mut bounds_hi : Int32
  mut phase : ReorderPhase
  mut start_x : Double
  mut start_y : Double
  mut display_order : Array[Int32]
  mut edge_scroll_velocity : Double
}

///|
fn identity_order(count : Int32) -> Array[Int32] {
  let out : Array[Int32] = []
  for i in 0..<count {
    out.push(i)
  }
  out
}

///|
/// Construct a `ReorderController` with item geometry, drag threshold, and optional
/// immovable `disabled_indices` (which clamp legal reorder intervals like `.moveDisabled`).
pub fn ReorderController::new(
  item_count~ : Int32 = 0,
  item_extent~ : Double = 44.0,
  spacing~ : Double = 6.0,
  drag_threshold~ : Double = 4.0,
  edge_scroll_zone~ : Double = 48.0,
  max_edge_scroll_speed~ : Double = 420.0,
  disabled_indices~ : Array[Int32] = [],
) -> ReorderController {
  let n = if item_count > 0 { item_count } else { 0 }
  {
    item_count: n,
    item_extent: if item_extent > 1.0 {
      item_extent
    } else {
      44.0
    },
    spacing: if spacing >= 0.0 {
      spacing
    } else {
      0.0
    },
    drag_threshold: if drag_threshold >= 0.0 {
      drag_threshold
    } else {
      0.0
    },
    edge_scroll_zone: if edge_scroll_zone > 0.0 {
      edge_scroll_zone
    } else {
      48.0
    },
    max_edge_scroll_speed: if max_edge_scroll_speed > 0.0 {
      max_edge_scroll_speed
    } else {
      420.0
    },
    disabled_indices: disabled_indices.copy(),
    bounds_lo: 0,
    bounds_hi: if n > 0 {
      n - 1
    } else {
      0
    },
    phase: Idle,
    start_x: 0.0,
    start_y: 0.0,
    display_order: identity_order(n),
    edge_scroll_velocity: 0.0,
  }
}

///|
/// Update the item count (resets display order when idle).
pub fn ReorderController::set_item_count(
  self : ReorderController,
  count : Int32,
) -> Unit {
  let n = if count > 0 { count } else { 0 }
  if self.item_count == n {
    return
  }
  self.item_count = n
  self.phase = Idle
  self.bounds_lo = 0
  self.bounds_hi = if n > 0 { n - 1 } else { 0 }
  self.display_order = identity_order(n)
  self.edge_scroll_velocity = 0.0
}

///|
/// Replace the list of immovable (`disabled`) item indices.
pub fn ReorderController::set_disabled_indices(
  self : ReorderController,
  disabled : Array[Int32],
) -> Unit {
  self.disabled_indices = disabled.copy()
}

///|
/// Return the current `ReorderPhase`.
pub fn ReorderController::phase(self : ReorderController) -> ReorderPhase {
  self.phase
}

///|
/// Return `true` while actively dragging a lifted item.
pub fn ReorderController::is_dragging(self : ReorderController) -> Bool {
  match self.phase {
    Dragging(..) => true
    _ => false
  }
}

///|
/// Return the originating index of the active drag, if dragging.
pub fn ReorderController::dragged_from(self : ReorderController) -> Int32? {
  match self.phase {
    Dragging(from_index~, ..) => Some(from_index)
    _ => None
  }
}

///|
/// Return the current placeholder slot index of the active drag, if dragging.
pub fn ReorderController::dragged_current(self : ReorderController) -> Int32? {
  match self.phase {
    Dragging(current_index~, ..) => Some(current_index)
    _ => None
  }
}

///|
/// Return the live `(dx, dy)` offset of the dragged item (`(0.0, 0.0)` when idle).
pub fn ReorderController::drag_offset(
  self : ReorderController,
) -> (Double, Double) {
  match self.phase {
    Dragging(dx~, dy~, ..) => (dx, dy)
    _ => (0.0, 0.0)
  }
}

///|
/// Return the current legal reorder interval `(lo, hi)` clamped by disabled items.
pub fn ReorderController::legal_bounds(
  self : ReorderController,
) -> (Int32, Int32) {
  (self.bounds_lo, self.bounds_hi)
}

///|
/// Return the current edge auto-scroll velocity in px/s (`< 0` scroll up, `> 0` scroll down).
pub fn ReorderController::edge_scroll_velocity(
  self : ReorderController,
) -> Double {
  self.edge_scroll_velocity
}

///|
/// Return a copy of the current live visual permutation `display_order`.
pub fn ReorderController::display_order(
  self : ReorderController,
) -> Array[Int32] {
  self.display_order.copy()
}

///|
fn ReorderController::rebuild_display_order(
  self : ReorderController,
  from_idx : Int32,
  to_idx : Int32,
) -> Unit {
  let order = identity_order(self.item_count)
  if from_idx >= 0 &&
    from_idx < self.item_count &&
    to_idx >= 0 &&
    to_idx < self.item_count &&
    from_idx != to_idx {
    let moved = order.remove(from_idx)
    order.insert(to_idx, moved)
  }
  self.display_order = order
}

///|
/// Compute the real-layer vertical translation offset (`dy`) for `original_index`:
/// - Dragged item receives raw `dy` (true-layer follow without screenshot).
/// - Sibling items between `from_index` and `current_index` shift by `±(item_extent + spacing)`.
/// - All other items return `0.0`.
pub fn ReorderController::visual_offset_for(
  self : ReorderController,
  original_index : Int32,
) -> Double {
  match self.phase {
    Dragging(from_index~, current_index~, dy~, ..) => {
      if original_index == from_index {
        return dy
      }
      let stride = self.item_extent + self.spacing
      if from_index < current_index {
        if original_index > from_index && original_index <= current_index {
          return -stride
        }
      } else if from_index > current_index {
        if original_index >= current_index && original_index < from_index {
          return stride
        }
      }
      0.0
    }
    _ => 0.0
  }
}

///|
/// Begin a drag reorder gesture on `index` at pointer `(start_x, start_y)`.
/// Returns `false` if `index` is out of bounds or listed in `disabled_indices`.
pub fn ReorderController::begin_drag(
  self : ReorderController,
  index : Int32,
  start_x~ : Double = 0.0,
  start_y~ : Double = 0.0,
) -> Bool {
  if index < 0 ||
    index >= self.item_count ||
    self.disabled_indices.contains(index) {
    return false
  }
  let mut lo = 0
  let mut hi = self.item_count - 1
  for d in self.disabled_indices {
    if d < index && d + 1 > lo {
      lo = d + 1
    }
    if d > index && d - 1 < hi {
      hi = d - 1
    }
  }
  self.bounds_lo = lo
  self.bounds_hi = hi
  self.start_x = start_x
  self.start_y = start_y
  self.display_order = identity_order(self.item_count)
  self.edge_scroll_velocity = 0.0
  if self.drag_threshold <= 0.0 {
    self.phase = Dragging(from_index=index, current_index=index, dx=0.0, dy=0.0)
  } else {
    self.phase = Armed(index~, start_x~, start_y~)
  }
  true
}

///|
/// Update pointer position `(x, y)` during an armed or active drag.
/// Returns `true` when the live placeholder slot `current_index` changes (cross-item swap).
pub fn ReorderController::update_drag(
  self : ReorderController,
  x : Double,
  y : Double,
  viewport_y~ : Double = 0.0,
  viewport_h~ : Double = 0.0,
) -> Bool {
  match self.phase {
    Idle => false
    Armed(index~, start_x~, start_y~) => {
      let dx = x - start_x
      let dy = y - start_y
      if dx.abs() < self.drag_threshold && dy.abs() < self.drag_threshold {
        return false
      }
      self.phase = Dragging(from_index=index, current_index=index, dx~, dy~)
      self.update_drag(x, y, viewport_y~, viewport_h~)
    }
    Dragging(from_index~, current_index~, ..) => {
      let dx = x - self.start_x
      let dy = y - self.start_y
      let stride = self.item_extent + self.spacing
      let delta_slots = if stride > 0.0 {
        (dy / stride).round().to_int()
      } else {
        0
      }
      let raw_target = from_index + delta_slots
      let clamped = if raw_target < self.bounds_lo {
        self.bounds_lo
      } else if raw_target > self.bounds_hi {
        self.bounds_hi
      } else {
        raw_target
      }
      self.phase = Dragging(from_index~, current_index=clamped, dx~, dy~)
      // Linear edge auto-scroll when pointer approaches top/bottom of viewport.
      if viewport_h > 0.0 && self.edge_scroll_zone > 0.0 {
        let rel_y = y - viewport_y
        if rel_y < self.edge_scroll_zone {
          let ratio = ((self.edge_scroll_zone - rel_y) / self.edge_scroll_zone).clamp(
            min=0.0,
            max=1.0,
          )
          self.edge_scroll_velocity = -ratio * self.max_edge_scroll_speed
        } else if rel_y > viewport_h - self.edge_scroll_zone {
          let dist = rel_y - (viewport_h - self.edge_scroll_zone)
          let ratio = (dist / self.edge_scroll_zone).clamp(min=0.0, max=1.0)
          self.edge_scroll_velocity = ratio * self.max_edge_scroll_speed
        } else {
          self.edge_scroll_velocity = 0.0
        }
      } else {
        self.edge_scroll_velocity = 0.0
      }
      if clamped != current_index {
        self.rebuild_display_order(from_index, clamped)
        true
      } else {
        false
      }
    }
  }
}

///|
/// Shift the active drag target by `delta` slots (e.g. `-1` or `+1`) within legal bounds.
/// Returns `true` if `current_index` moved.
pub fn ReorderController::move_by_step(
  self : ReorderController,
  delta : Int32,
) -> Bool {
  match self.phase {
    Dragging(from_index~, current_index~, dx~, ..) => {
      let next = (current_index + delta).clamp(
        min=self.bounds_lo,
        max=self.bounds_hi,
      )
      if next == current_index {
        return false
      }
      let stride = self.item_extent + self.spacing
      let dy = (next - from_index).to_double() * stride
      self.phase = Dragging(from_index~, current_index=next, dx~, dy~)
      self.rebuild_display_order(from_index, next)
      true
    }
    _ => false
  }
}

///|
/// Cancel the active drag gesture and revert `display_order` back to identity.
/// Returns `true` if a drag or armed gesture was cancelled.
pub fn ReorderController::cancel(self : ReorderController) -> Bool {
  match self.phase {
    Idle => false
    Armed(..) | Dragging(..) => {
      self.phase = Idle
      self.display_order = identity_order(self.item_count)
      self.edge_scroll_velocity = 0.0
      true
    }
  }
}

///|
/// Finish the active drag gesture on release:
/// returns `Some({ from_index, to_index })` when the item moved to a new slot,
/// or `None` if released on its original slot (or idle).
pub fn ReorderController::commit(self : ReorderController) -> ReorderCommit? {
  let result = match self.phase {
    Dragging(from_index~, current_index~, ..) =>
      if from_index != current_index {
        Some({ from_index, to_index: current_index, })
      } else {
        None
      }
    _ => None
  }
  self.phase = Idle
  self.display_order = identity_order(self.item_count)
  self.edge_scroll_velocity = 0.0
  result
}

///|
/// Pure helper returning a new array with element at `from_index` moved to `to_index`.
pub fn[T] reorder_array(
  items : Array[T],
  from_index : Int32,
  to_index : Int32,
) -> Array[T] {
  let out = items.copy()
  let n = out.length()
  if from_index < 0 ||
    from_index >= n ||
    to_index < 0 ||
    to_index >= n ||
    from_index == to_index {
    return out
  }
  let moved = out.remove(from_index)
  out.insert(to_index, moved)
  out
}

///|
/// Interactive true-layer drag-reorderable list component (`holt/ui/components`).
/// Uses real node `translate_y` + z-index classes (zero screenshots)
/// and provides both drag-handle pointer reorder and accessible Up/Down step controls.
pub fn[T, Msg, R] reorderable_list(
  items : () -> Array[T],
  render~ : (T, Int32, Bool) -> @Ui.ViewNode[Msg, R],
  on_reorder~ : (Int32, Int32) -> Unit,
  controller~ : ReorderController? = None,
  item_height~ : Double = 44.0,
  spacing~ : Double = 6.0,
  disabled_indices~ : Array[Int32] = [],
  class~ : String = "",
  id~ : String = "kit-reorder",
) -> @Ui.ViewNode[Msg, R] {
  let ctrl = match controller {
    Some(c) => c
    None =>
      ReorderController::new(
        item_extent=item_height,
        spacing~,
        disabled_indices~,
      )
  }
  reactive_scoped(key="reorder:" + id, fn() {
    let rev = owned_signal(0)
    let root_cls = if class == "" {
      "w-full gap-1.5"
    } else {
      "w-full \{class}"
    }
    reactive_dyn(key="reorder-" + id, fn() {
      let _ = rev.get()
      let data = items()
      ctrl.set_item_count(data.length())
      ctrl.set_disabled_indices(disabled_indices)
      let rows : Array[@Ui.ViewNode[Msg, R]] = []
      for i in 0..<data.length() {
        let idx = i
        let is_disabled = disabled_indices.contains(idx)
        let is_dragged = ctrl.dragged_from() == Some(idx)
        let offset_y = ctrl.visual_offset_for(idx)
        let can_up = !is_disabled &&
          idx > 0 &&
          !disabled_indices.contains(idx - 1)
        let can_down = !is_disabled &&
          idx + 1 < data.length() &&
          !disabled_indices.contains(idx + 1)
        let handle = comp_pressable(
          id="\{id}-handle-\{idx}",
          class=if is_disabled {
            "shrink-0 px-2 py-1 rounded-[4px] bg-elevated text-muted-foreground"
          } else if is_dragged {
            "shrink-0 px-2 py-1 rounded-[4px] bg-primary text-primary-foreground"
          } else {
            "shrink-0 px-2 py-1 rounded-[4px] bg-elevated hover:bg-hover text-muted-foreground"
          },
          disabled=is_disabled,
          on_click=Some(fn() {
            if ctrl.dragged_from() == Some(idx) {
              match ctrl.commit() {
                Some(c) => on_reorder(c.from_index, c.to_index)
                None => ()
              }
            } else {
              ignore(ctrl.cancel())
              ignore(ctrl.begin_drag(idx, start_x=0.0, start_y=0.0))
              ignore(ctrl.update_drag(0.0, ctrl.drag_threshold + 1.0))
            }
            ignore(rev.set(rev.peek() + 1))
          }),
          children=[
            comp_text(
              if is_disabled {
                "PIN"
              } else if is_dragged {
                "DROP"
              } else {
                "::"
              },
              class="text-[12px] font-mono font-semibold",
            ),
          ],
        )
        let move_up_btn = comp_pressable(
          id="\{id}-up-\{idx}",
          class=if can_up {
            "px-2 py-1 rounded-[4px] border border-border bg-card hover:bg-hover"
          } else {
            "px-2 py-1 rounded-[4px] border border-border bg-elevated opacity-50"
          },
          disabled=!can_up,
          on_click=Some(fn() {
            ignore(ctrl.cancel())
            on_reorder(idx, idx - 1)
            ignore(rev.set(rev.peek() + 1))
          }),
          children=[comp_text("↑", class="text-[12px] text-foreground")],
        )
        let move_down_btn = comp_pressable(
          id="\{id}-down-\{idx}",
          class=if can_down {
            "px-2 py-1 rounded-[4px] border border-border bg-card hover:bg-hover"
          } else {
            "px-2 py-1 rounded-[4px] border border-border bg-elevated opacity-50"
          },
          disabled=!can_down,
          on_click=Some(fn() {
            ignore(ctrl.cancel())
            on_reorder(idx, idx + 1)
            ignore(rev.set(rev.peek() + 1))
          }),
          children=[comp_text("↓", class="text-[12px] text-foreground")],
        )
        let row_cls = if is_dragged {
          "w-full flex-row items-center justify-between gap-2 px-3 rounded-[8px] border border-primary bg-elevated shadow-md z-50"
        } else {
          "w-full flex-row items-center justify-between gap-2 px-3 rounded-[8px] border border-border bg-card"
        }
        let row_node = comp_with_identity(
            @Ui.ViewBuilder::make("ui:hstack"),
            "\{id}-item-\{idx}",
            None,
            Some("\{idx}"),
          )
          .prop_str("class", row_cls)
          .prop_num("height", item_height)
          .prop_num("translate_y", offset_y)
          .children([
            comp_row(
              class="flex-1 items-center gap-2 min-w-0 overflow-hidden",
              children=[handle, render(data[idx], idx, is_dragged)],
            ),
            comp_row(class="shrink-0 items-center gap-1", children=[
              move_up_btn, move_down_btn,
            ]),
          ])
        rows.push(row_node)
      }
      comp_col(id~, class=root_cls, children=rows)
    })
  })
}
