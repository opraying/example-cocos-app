///|
/// Headless Tooltip warmup hover delay group & per-tooltip open/focus/escape
/// state machine.

///|
pub struct TooltipGroup {
  warmup_ms : Double
  cooldown_ms : Double
  mut active_id : String?
  mut last_closed_ms : Double
}

///|
pub fn TooltipGroup::new(
  warmup_ms~ : Double = 500.0,
  cooldown_ms~ : Double = 300.0,
) -> TooltipGroup {
  {
    warmup_ms: warmup_ms.max(0.0),
    cooldown_ms: cooldown_ms.max(0.0),
    active_id: None,
    last_closed_ms: -10000.0,
  }
}

///|
/// Whether the group is currently warm (another tooltip is active or closed
/// within `cooldown_ms`), allowing immediate zero-delay open.
pub fn TooltipGroup::is_warm(self : TooltipGroup, now_ms : Double) -> Bool {
  self.active_id is Some(_) ||
  (
    now_ms - self.last_closed_ms >= 0.0 &&
    now_ms - self.last_closed_ms <= self.cooldown_ms
  )
}

///|
pub struct TooltipState {
  id : String
  mut open : Bool
  mut hovering : Bool
  mut focused : Bool
  disabled : Bool
  mut pending_open_at_ms : Double?
}

///|
pub fn TooltipState::new(id : String, disabled~ : Bool = false) -> TooltipState {
  {
    id,
    open: false,
    hovering: false,
    focused: false,
    disabled,
    pending_open_at_ms: None,
  }
}

///|
pub fn TooltipState::on_hover_enter(
  self : TooltipState,
  group : TooltipGroup,
  now_ms : Double,
) -> Bool {
  self.hovering = true
  if self.disabled {
    return false
  }
  if group.is_warm(now_ms) || group.warmup_ms <= 0.0 {
    self.pending_open_at_ms = None
    self.open = true
    group.active_id = Some(self.id)
  } else {
    self.pending_open_at_ms = Some(now_ms + group.warmup_ms)
  }
  self.open
}

///|
pub fn TooltipState::on_hover_leave(
  self : TooltipState,
  group : TooltipGroup,
  now_ms : Double,
) -> Bool {
  self.hovering = false
  self.pending_open_at_ms = None
  if !self.focused && self.open {
    self.open = false
    if group.active_id == Some(self.id) {
      group.active_id = None
    }
    group.last_closed_ms = now_ms
  }
  self.open
}

///|
pub fn TooltipState::on_focus(
  self : TooltipState,
  group : TooltipGroup,
) -> Bool {
  self.focused = true
  self.pending_open_at_ms = None
  if !self.disabled {
    self.open = true
    group.active_id = Some(self.id)
  }
  self.open
}

///|
pub fn TooltipState::on_blur(
  self : TooltipState,
  group : TooltipGroup,
  now_ms : Double,
) -> Bool {
  self.focused = false
  if !self.hovering && self.open {
    self.open = false
    if group.active_id == Some(self.id) {
      group.active_id = None
    }
    group.last_closed_ms = now_ms
  }
  self.open
}

///|
pub fn TooltipState::on_escape(
  self : TooltipState,
  group : TooltipGroup,
  now_ms : Double,
) -> Unit {
  self.focused = false
  self.pending_open_at_ms = None
  if self.open {
    self.open = false
    if group.active_id == Some(self.id) {
      group.active_id = None
    }
    group.last_closed_ms = now_ms
  }
}

///|
pub fn TooltipState::tick(
  self : TooltipState,
  group : TooltipGroup,
  now_ms : Double,
) -> Bool {
  match self.pending_open_at_ms {
    Some(deadline) if now_ms >= deadline && self.hovering && !self.disabled => {
      self.pending_open_at_ms = None
      self.open = true
      group.active_id = Some(self.id)
    }
    _ => ()
  }
  self.open
}
