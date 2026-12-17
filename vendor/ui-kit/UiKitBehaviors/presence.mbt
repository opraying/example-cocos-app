///|
/// 4-state Presence lifecycle (`Closed -> Starting -> Open -> Ending -> Closed`)
/// driving `data-state`, `data-starting`, and `data-ending` hooks for both CSS
/// `@starting-style`/transitions and native `FabricStyle::TransitionTracker`.

///|
#derive(Eq, Debug)
pub(all) enum PresencePhase {
  Closed
  Starting
  Open
  Ending
}

///|
pub struct PresenceState {
  priv mut phase : PresencePhase
}

///|
pub fn PresenceState::new(initial_open~ : Bool = false) -> PresenceState {
  { phase: if initial_open { Open } else { Closed }, }
}

///|
pub fn PresenceState::phase(self : PresenceState) -> PresencePhase {
  self.phase
}

///|
pub fn PresenceState::is_mounted(self : PresenceState) -> Bool {
  self.phase != Closed
}

///|
pub fn PresenceState::is_starting(self : PresenceState) -> Bool {
  self.phase == Starting
}

///|
pub fn PresenceState::is_ending(self : PresenceState) -> Bool {
  self.phase == Ending
}

///|
pub fn PresenceState::data_state(self : PresenceState) -> String {
  match self.phase {
    Starting | Open => "open"
    Ending | Closed => "closed"
  }
}

///|
/// Synchronize presence with desired `open` state.
/// Under `reduce_motion = true` (or `has_exit_transition = false` when closing),
/// transitions skip intermediate phases immediately.
pub fn PresenceState::sync(
  self : PresenceState,
  open~ : Bool,
  reduce_motion~ : Bool = false,
  has_exit_transition~ : Bool = true,
) -> PresencePhase {
  if open {
    match self.phase {
      Closed | Ending =>
        self.phase = if reduce_motion { Open } else { Starting }
      Starting | Open => ()
    }
  } else {
    match self.phase {
      Starting | Open =>
        self.phase = if reduce_motion || !has_exit_transition {
          Closed
        } else {
          Ending
        }
      Ending | Closed => ()
    }
  }
  self.phase
}

///|
/// Advance `Starting -> Open` on the next animation frame.
pub fn PresenceState::on_enter_frame(self : PresenceState) -> PresencePhase {
  if self.phase == Starting {
    self.phase = Open
  }
  self.phase
}

///|
/// Advance `Ending -> Closed` when exit transition or timeout completes.
pub fn PresenceState::on_exit_complete(self : PresenceState) -> PresencePhase {
  if self.phase == Ending {
    self.phase = Closed
  }
  self.phase
}
