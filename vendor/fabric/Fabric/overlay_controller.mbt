///|
/// Overlay presentation, placement, focus-trap synchronization, tooltip hover delay,
/// Escape/backdrop/press-outside dismissal, and hardware Back routing.

///|
/// Register a tooltip overlay entry triggered after `hint_delay_ms` of anchor hover.
pub fn NavAndOverlayController::register_tooltip(
  self : NavAndOverlayController,
  entry : OverlayEntry,
) -> Unit {
  let tip : OverlayEntry = {
    ..entry,
    kind: Tooltip,
    open: false,
    traps_focus: false,
  }
  self.overlays.retain(o => o.id != tip.id)
  self.overlays.push(tip)
}

///|
/// Present/open an overlay layer (`Modal`, `Sheet`, `Popover`, `Menu`, `Tooltip`).
pub fn[D : ToolkitDriver] NavAndOverlayController::open_overlay(
  self : NavAndOverlayController,
  entry : OverlayEntry,
  driver : D,
) -> Unit {
  entry.open = true
  entry.ending = false
  let order = self.next_overlay_order
  self.next_overlay_order += 1
  let z_order = 1000 + order * 10
  self.overlays.retain(o => o.id != entry.id)
  let updated : OverlayEntry = { ..entry, order, }
  self.overlays.push(updated)
  driver.present_overlay(
    Present(
      id=updated.layer_id,
      kind=updated.kind,
      z_order~,
      backdrop_id=updated.backdrop_id,
    ),
  )
  self.place_overlay(updated, driver)
}

///|
fn[D : ToolkitDriver] NavAndOverlayController::place_overlay(
  self : NavAndOverlayController,
  o : OverlayEntry,
  driver : D,
) -> Unit {
  let (vw, vh, _) = driver.viewport_metrics()
  let rect = match o.kind {
    Modal =>
      Rect::new(
        x=(vw - o.width).max(0.0) / 2.0,
        y=(vh - o.height).max(0.0) / 2.0,
        w=o.width,
        h=o.height,
      )
    Sheet => Rect::new(x=0.0, y=(vh - o.height).max(0.0), w=vw, h=o.height)
    Popover | Menu | Tooltip => {
      let anchor = self.frame_of(o.anchor_id)
      let x = anchor.x.clamp(min=8.0, max=(vw - o.width - 8.0).max(8.0))
      let below_y = anchor.y + anchor.h + 4.0
      let above_y = anchor.y - o.height - 4.0
      let y = if below_y + o.height <= vh - 8.0 || above_y < 8.0 {
        below_y.clamp(min=8.0, max=(vh - o.height - 8.0).max(8.0))
      } else {
        above_y
      }
      Rect::new(x~, y~, w=o.width, h=o.height)
    }
    Alert =>
      Rect::new(
        x=(vw - o.width).max(0.0) / 2.0,
        y=(vh - o.height).max(0.0) / 2.0,
        w=o.width,
        h=o.height,
      )
  }
  self.node_frames.set(o.layer_id, rect)
  driver.present_overlay(Place(id=o.layer_id, rect~))
}

///|
/// Dismiss open overlay `id` with `reason`, returning `true` if it was open.
pub fn[D : ToolkitDriver] NavAndOverlayController::dismiss_overlay(
  self : NavAndOverlayController,
  id : Int32,
  reason : OpenChangeReason,
  driver : D,
) -> Bool {
  let mut dismissed = false
  for o in self.overlays {
    if o.id == id && o.open {
      o.open = false
      o.ending = true
      dismissed = true
      driver.present_overlay(Dismiss(id=o.layer_id))
      self.pending_events.push(OverlayOpenChange(id=o.id, open=false, reason~))
    }
  }
  dismissed
}

///|
/// Synchronize focus trap for the topmost open trapping overlay (`Modal`/`Sheet`).
/// Returns `(target_focus_scope, optional_focus_target_node)`.
pub fn NavAndOverlayController::resolve_focus_trap(
  self : NavAndOverlayController,
  current_focus : Int32,
  first_tab_stop_in : (Int32) -> Int32?,
) -> (Int32, Int32?) {
  let mut top_trap : OverlayEntry? = None
  for o in self.overlays {
    if o.open && o.traps_focus {
      match top_trap {
        Some(prev) if prev.order >= o.order => ()
        _ => top_trap = Some(o)
      }
    }
  }
  match top_trap {
    Some(trap) => {
      if trap.prev_scope == 0 {
        trap.prev_scope = self.active_focus_scope + 1
        trap.prev_focus = current_focus
      }
      self.active_focus_scope = trap.layer_id
      let inside = current_focus > 0 &&
        self.is_within(current_focus, trap.layer_id)
      let move_to = if !inside {
        if trap.initial_focus > 0 {
          Some(trap.initial_focus)
        } else {
          first_tab_stop_in(trap.layer_id)
        }
      } else {
        None
      }
      (trap.layer_id, move_to)
    }
    None => {
      let mut restore_to : Int32? = None
      let mut i = self.overlays.length() - 1
      while i >= 0 {
        let o = self.overlays[i]
        if !o.open && o.prev_scope != 0 {
          self.active_focus_scope = o.prev_scope - 1
          if o.prev_focus > 0 {
            restore_to = Some(o.prev_focus)
          }
          o.prev_scope = 0
          o.prev_focus = 0
          break
        }
        i -= 1
      }
      self.overlays.retain(o => o.open || o.kind == Tooltip || o.prev_scope != 0)
      (self.active_focus_scope, restore_to)
    }
  }
}

///|
/// Handle Escape key: closes the newest open overlay with `close_on_escape`.
pub fn[D : ToolkitDriver] NavAndOverlayController::handle_escape(
  self : NavAndOverlayController,
  driver : D,
) -> Bool {
  let mut best : OverlayEntry? = None
  for o in self.overlays {
    if !o.open {
      continue
    }
    if o.kind != Tooltip && !o.close_on_escape {
      continue
    }
    match best {
      Some(b) if b.order >= o.order => ()
      _ => best = Some(o)
    }
  }
  match best {
    None => false
    Some(o) => self.dismiss_overlay(o.id, Cancel, driver)
  }
}

///|
/// Handle pointer press down: dismiss backdrop-clicked overlay or desktop
/// popups watching press-outside when `hit_chain` lands outside overlay & anchor.
pub fn[D : ToolkitDriver] NavAndOverlayController::handle_press_down(
  self : NavAndOverlayController,
  hit_id : Int32,
  hit_chain : Array[Int32],
  driver : D,
) -> Bool {
  let mut consumed = false
  for o in self.overlays {
    if !o.open {
      continue
    }
    if o.backdrop_id > 0 && hit_id == o.backdrop_id {
      ignore(self.dismiss_overlay(o.id, Backdrop, driver))
      consumed = true
      continue
    }
    if o.watches_press_outside && driver.platform_kind().is_desktop() {
      let inside_layer = hit_chain.contains(o.layer_id)
      let inside_anchor = o.anchor_id > 0 && hit_chain.contains(o.anchor_id)
      if !inside_layer && !inside_anchor {
        ignore(self.dismiss_overlay(o.id, PressOutside, driver))
      }
    }
  }
  consumed
}

///|
/// Tick hover-delay tooltips against the currently `hovered_node` at `now_ms`.
pub fn[D : ToolkitDriver] NavAndOverlayController::tick_tooltips(
  self : NavAndOverlayController,
  hovered_node : Int32,
  now_ms : Double,
  driver : D,
) -> Unit {
  for o in self.overlays {
    if o.kind != Tooltip {
      continue
    }
    if o.anchor_id > 0 && hovered_node == o.anchor_id {
      if o.hover_since_ms < 0.0 {
        o.hover_since_ms = now_ms
      }
      if !o.open && now_ms - o.hover_since_ms >= o.hint_delay_ms {
        o.open = true
        self.pending_events.push(
          OverlayOpenChange(id=o.id, open=true, reason=HoverDelay),
        )
        self.place_overlay(o, driver)
      }
    } else {
      o.hover_since_ms = -1.0
      if o.open {
        ignore(self.dismiss_overlay(o.id, HoverDelay, driver))
      }
    }
  }
}

///|
/// Handle system/hardware Back navigation (`BackStack` inside modal, else `BackModal`, else `BackApp`).
pub fn[D : ToolkitDriver] NavAndOverlayController::handle_back(
  self : NavAndOverlayController,
  has_app_back_handler : Bool,
  driver : D,
) -> Bool {
  let mut top_modal : OverlayEntry? = None
  for o in self.overlays {
    if o.open && (o.kind == Modal || o.kind == Sheet) {
      match top_modal {
        Some(prev) if prev.order >= o.order => ()
        _ => top_modal = Some(o)
      }
    }
  }
  match top_modal {
    Some(m) => {
      for stack_id, screens in self.stacks {
        if screens.length() > 1 && self.is_within(stack_id, m.layer_id) {
          self.pending_events.push(NavRequestClose(stack_id~))
          return true
        }
      }
      ignore(self.dismiss_overlay(m.id, Cancel, driver))
      return true
    }
    None => ()
  }
  if has_app_back_handler {
    self.pending_events.push(NavAppBackPress)
    return true
  }
  for stack_id, screens in self.stacks {
    if screens.length() > 1 {
      self.pending_events.push(NavRequestClose(stack_id~))
      return true
    }
  }
  false
}

///|
/// Drain pending navigation and overlay `GuestEvent`s.
pub fn NavAndOverlayController::take_events(
  self : NavAndOverlayController,
) -> Array[GuestEvent] {
  let out = self.pending_events
  self.pending_events = []
  out
}
