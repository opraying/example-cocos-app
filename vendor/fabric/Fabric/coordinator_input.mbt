///|
/// Native OS input event vocabulary (`HostInputEvent`) and synchronous / frame-driven
/// input queue dispatch for `FabricCoordinator[D]`.

///|
/// Native OS input event queued into `FabricCoordinator::push_input`.
#derive(Eq, @debug.Debug)
pub(all) enum HostInputEvent {
  PointerDown(x~ : Double, y~ : Double, hit_id~ : Int32)
  PointerMove(x~ : Double, y~ : Double, hit_id~ : Int32)
  PointerUp(x~ : Double, y~ : Double, hit_id~ : Int32)
  ContextMenu(x~ : Double, y~ : Double, hit_id~ : Int32)
  Pinch(
    x~ : Double,
    y~ : Double,
    hit_id~ : Int32,
    scale~ : Double,
    phase~ : Int32,
  )
  Rotation(
    x~ : Double,
    y~ : Double,
    hit_id~ : Int32,
    rotation~ : Double,
    phase~ : Int32,
  )
  ScrollDragBegin(scroll_id~ : Int32)
  ScrollDragBeginAt(scroll_id~ : Int32, timestamp_ms~ : Double)
  ScrollDragMove(scroll_id~ : Int32, dx~ : Double, dy~ : Double)
  ScrollDragMoveAt(
    scroll_id~ : Int32,
    dx~ : Double,
    dy~ : Double,
    timestamp_ms~ : Double,
  )
  ScrollDragEnd(scroll_id~ : Int32, vx~ : Double?, vy~ : Double?)
  ScrollDragEndAt(
    scroll_id~ : Int32,
    vx~ : Double?,
    vy~ : Double?,
    timestamp_ms~ : Double,
  )
  WheelStep(scroll_id~ : Int32, dx~ : Double, dy~ : Double)
  KeyDown(stroke~ : Keystroke, repeat~ : Bool)
  KeyUp(stroke~ : Keystroke)
  TextEdit(
    node_id~ : Int32,
    text~ : String,
    edit_count~ : Int32,
    composing~ : Bool,
  )
  TextSelection(node_id~ : Int32, start~ : Int32, end~ : Int32)
  TextSubmit(node_id~ : Int32)
  AxActivate(node_id~ : Int32, action_name~ : String)
  SystemBack
}

///|
/// Enqueue a native OS input event for the next display-frame tick or `flush_pending_inputs`.
pub fn[D] FabricCoordinator::push_input(
  self : FabricCoordinator[D],
  ev : HostInputEvent,
) -> Unit {
  self.input_queue.push(ev)
}

///|
/// Enqueue a scroll-drag move event carrying its exact OS hardware `timestamp_ms`,
/// avoiding single-frame `dt = 1.0ms` velocity inflation on high-rate touch/trackpad input.
pub fn[D] FabricCoordinator::push_scroll_drag_move_at(
  self : FabricCoordinator[D],
  scroll_id : Int32,
  dx : Double,
  dy : Double,
  timestamp_ms : Double,
) -> Unit {
  self.input_queue.push(ScrollDragMoveAt(scroll_id~, dx~, dy~, timestamp_ms~))
}

///|
fn input_event_target(ev : HostInputEvent) -> Int32 {
  match ev {
    PointerDown(hit_id~, ..)
    | PointerMove(hit_id~, ..)
    | PointerUp(hit_id~, ..)
    | ContextMenu(hit_id~, ..)
    | Pinch(hit_id~, ..)
    | Rotation(hit_id~, ..) => hit_id
    ScrollDragBegin(scroll_id~)
    | ScrollDragBeginAt(scroll_id~, ..)
    | ScrollDragMove(scroll_id~, ..)
    | ScrollDragMoveAt(scroll_id~, ..)
    | ScrollDragEnd(scroll_id~, ..)
    | ScrollDragEndAt(scroll_id~, ..)
    | WheelStep(scroll_id~, ..) => scroll_id
    TextEdit(node_id~, ..)
    | TextSelection(node_id~, ..)
    | TextSubmit(node_id~)
    | AxActivate(node_id~, ..) => node_id
    KeyDown(..) | KeyUp(..) | SystemBack => 0
  }
}

///|
/// Coalesce consecutive same-target `ScrollDragMove`, sub-millisecond `ScrollDragMoveAt`,
/// and `PointerMove` events within a single frame batch while preserving causal ordering
/// (`A1, B1, A2` stays separate; `A1, A2` coalesces, mirroring RN `EventQueue.cpp`).
pub fn coalesce_host_inputs(
  inputs : ArrayView[HostInputEvent],
) -> Array[HostInputEvent] {
  let out : Array[HostInputEvent] = []
  for ev in inputs {
    match ev {
      ScrollDragMove(scroll_id~, dx~, dy~) => {
        let mut merged = false
        let mut i = out.length() - 1
        while i >= 0 {
          if input_event_target(out[i]) == scroll_id {
            match out[i] {
              ScrollDragMove(scroll_id=prev_id, dx=prev_dx, dy=prev_dy) => {
                out[i] = ScrollDragMove(
                  scroll_id=prev_id,
                  dx=prev_dx + dx,
                  dy=prev_dy + dy,
                )
                merged = true
              }
              _ => ()
            }
            break
          }
          i -= 1
        }
        if !merged {
          out.push(ev)
        }
      }
      ScrollDragMoveAt(scroll_id~, dx~, dy~, timestamp_ms~) => {
        let mut merged = false
        let mut i = out.length() - 1
        while i >= 0 {
          if input_event_target(out[i]) == scroll_id {
            match out[i] {
              ScrollDragMoveAt(
                scroll_id=prev_id,
                dx=prev_dx,
                dy=prev_dy,
                timestamp_ms=prev_ts,
              ) if timestamp_ms - prev_ts < 1.0 => {
                let ts = if timestamp_ms > prev_ts {
                  timestamp_ms
                } else {
                  prev_ts
                }
                out[i] = ScrollDragMoveAt(
                  scroll_id=prev_id,
                  dx=prev_dx + dx,
                  dy=prev_dy + dy,
                  timestamp_ms=ts,
                )
                merged = true
              }
              _ => ()
            }
            break
          }
          i -= 1
        }
        if !merged {
          out.push(ev)
        }
      }
      PointerMove(x~, y~, hit_id~) => {
        let mut merged = false
        let mut i = out.length() - 1
        while i >= 0 {
          let prev = out[i]
          if input_event_target(prev) == hit_id {
            if prev is PointerMove(..) {
              out[i] = PointerMove(x~, y~, hit_id~)
              merged = true
            }
            break
          }
          if prev is PointerMove(..) {
            break
          }
          i -= 1
        }
        if !merged {
          out.push(ev)
        }
      }
      _ => out.push(ev)
    }
  }
  out
}

///|
/// Immediately process any queued `HostInputEvent`s (such as synchronous IME `TextEdit`s)
/// and flush subsystem `GuestEvent`s without advancing scroll or navigation animations.
pub fn[D : ToolkitDriver] FabricCoordinator::flush_pending_inputs(
  self : FabricCoordinator[D],
  now_ms : Double,
) -> Unit {
  if self.input_queue.is_empty() {
    return
  }
  self.process_inputs(now_ms)
  self.flush_sub_events()
}

///|
fn[D] FabricCoordinator::hit_chain(
  self : FabricCoordinator[D],
  hit_id : Int32,
) -> Array[Int32] {
  let chain : Array[Int32] = []
  let mut cur = hit_id
  for _ in 0..<64 {
    if cur <= 0 {
      break
    }
    chain.push(cur)
    match self.node_parents.get(cur) {
      Some(p) if p > 0 && p != cur => cur = p
      _ => break
    }
  }
  chain
}

///|
fn[D : ToolkitDriver] FabricCoordinator::process_inputs(
  self : FabricCoordinator[D],
  now_ms : Double,
) -> Unit {
  let raw_inputs = self.input_queue
  self.input_queue = []
  let inputs = if raw_inputs.length() > 1 {
    coalesce_host_inputs(raw_inputs)
  } else {
    raw_inputs
  }
  let platform = self.driver.platform_kind()
  for ev in inputs {
    match ev {
      PointerDown(hit_id~, ..) => {
        let chain = self.hit_chain(hit_id)
        ignore(self.nav.handle_press_down(hit_id, chain, self.driver))
      }
      PointerMove(hit_id~, ..) => self.hovered_node = hit_id
      PointerUp(hit_id~, ..) => ignore(self.elements.deliver_press(hit_id))
      // ContextMenu, Pinch, Rotation, and KeyUp never synthesize primary presses,
      // scroll drags, KeyDown keymap shortcuts, or Tab focus traversal.
      ContextMenu(..) | Pinch(..) | Rotation(..) | KeyUp(..) => ()
      ScrollDragBegin(scroll_id~) => self.scrolls.drag_begin(scroll_id, now_ms)
      ScrollDragBeginAt(scroll_id~, timestamp_ms~) =>
        self.scrolls.drag_begin(scroll_id, timestamp_ms)
      ScrollDragMove(scroll_id~, dx~, dy~) =>
        self.scrolls.drag_move(scroll_id, dx, dy, now_ms)
      ScrollDragMoveAt(scroll_id~, dx~, dy~, timestamp_ms~) =>
        self.scrolls.drag_move(scroll_id, dx, dy, timestamp_ms)
      ScrollDragEnd(scroll_id~, vx~, vy~) =>
        self.scrolls.drag_end(scroll_id, now_ms, vx_override=vx, vy_override=vy)
      ScrollDragEndAt(scroll_id~, vx~, vy~, timestamp_ms~) =>
        self.scrolls.drag_end(
          scroll_id,
          timestamp_ms,
          vx_override=vx,
          vy_override=vy,
        )
      WheelStep(scroll_id~, dx~, dy~) =>
        self.scrolls.wheel_step(scroll_id, dx, dy, now_ms)
      KeyDown(stroke~, repeat~) => {
        let focus_path = self.elements.focus_path()
        let editing = self.elements.is_editing()
        let outcome = self.keymap.dispatch(
          stroke,
          focus_path,
          editing~,
          repeat~,
          platform~,
          claim_target=(target, key_name, rep) => {
            self.elements.claim_key(target, key_name, repeat=rep)
          },
          overlay_escape=() => self.nav.handle_escape(self.driver),
        )
        match outcome {
          Fired(owner_id~, binding_id~, ..) =>
            self.guest_events.push(KeyCommand(owner_id~, binding_id~))
          ConsumedByOverlay => self.sync_overlay_focus_trap()
          _ => ()
        }
      }
      TextEdit(node_id~, text~, edit_count~, composing~) =>
        ignore(
          self.elements.deliver_input_text(
            node_id,
            text,
            edit_count,
            composing~,
          ),
        )
      TextSelection(node_id~, start~, end~) =>
        self.elements.deliver_input_selection(node_id, start, end)
      TextSubmit(node_id~) => self.elements.deliver_input_submit(node_id)
      AxActivate(node_id~, action_name~) =>
        if self.ax.handle_ax_action(node_id, action_name) {
          ignore(self.elements.deliver_press(node_id))
        }
      SystemBack => {
        ignore(self.nav.handle_back(self.has_app_back_handler, self.driver))
        self.sync_overlay_focus_trap()
      }
    }
  }
}
