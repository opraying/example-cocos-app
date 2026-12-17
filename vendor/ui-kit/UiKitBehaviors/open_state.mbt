///|
/// Unified controlled/uncontrolled overlay open-state machine (`OpenState`)
/// and semantic `OpenChangeReason` taxonomy (compatible with `holt/core/element`
/// and `ui-sdk.dev` agent actions).

///|
#derive(Eq, Debug)
pub(all) enum OverlayKind {
  Popup
  Modal
  Hint
  Toast
  Sheet
}

///|
#derive(Eq, Debug)
pub(all) enum OpenChangeReason {
  TriggerPress
  PressOutside
  BackdropPress
  Swipe
  Cancel
  Select
  Hover
  Focus
  LongPress
  ContextMenu
  InputChange
  Agent
}

///|
pub fn OpenChangeReason::name(self : OpenChangeReason) -> String {
  match self {
    TriggerPress => "triggerPress"
    PressOutside => "pressOutside"
    BackdropPress => "backdropPress"
    Swipe => "swipe"
    Cancel => "cancel"
    Select => "select"
    Hover => "hover"
    Focus => "focus"
    LongPress => "longPress"
    ContextMenu => "contextMenu"
    InputChange => "inputChange"
    Agent => "agent"
  }
}

///|
/// Whether closing for this reason counts as a user/system dismissal
/// (emits `dismiss` in addition to `open_change`).
pub fn OpenChangeReason::dismisses(self : OpenChangeReason) -> Bool {
  match self {
    PressOutside | BackdropPress | Swipe | Cancel => true
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct OpenTransition {
  changed : Bool
  next_open : Bool
  emit_open_change : Bool
  emit_dismiss : Bool
  reason : OpenChangeReason
}

///|
/// Pure controlled/uncontrolled open-state machine.
/// When `controlled` is `Some(v)`, internal `own` is never mutated and callers
/// observe `emit_open_change` to update external state.
pub struct OpenState {
  priv mut own : Bool
}

///|
pub fn OpenState::new(default_open~ : Bool = false) -> OpenState {
  { own: default_open, }
}

///|
pub fn OpenState::is_open(self : OpenState, controlled? : Bool) -> Bool {
  match controlled {
    Some(v) => v
    None => self.own
  }
}

///|
pub fn OpenState::request(
  self : OpenState,
  next : Bool,
  reason : OpenChangeReason,
  controlled? : Bool,
) -> OpenTransition {
  let current = self.is_open(controlled?)
  if current == next {
    return {
      changed: false,
      next_open: current,
      emit_open_change: false,
      emit_dismiss: false,
      reason,
    }
  }
  if controlled is None {
    self.own = next
  }
  {
    changed: true,
    next_open: next,
    emit_open_change: true,
    emit_dismiss: !next && reason.dismisses(),
    reason,
  }
}

///|
pub fn OpenState::toggle(
  self : OpenState,
  reason~ : OpenChangeReason = TriggerPress,
  controlled? : Bool,
) -> OpenTransition {
  self.request(!self.is_open(controlled?), reason, controlled?)
}
