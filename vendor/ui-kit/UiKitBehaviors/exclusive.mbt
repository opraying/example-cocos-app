///|
/// Generation-guarded single-in-flight async action controller (`ExclusiveAction`,
/// `ExclusiveHandle`). Prevents re-entrant double submissions and ensures stale
/// callbacks from cancelled/reset runs cannot clear a newer round's busy state.

///|
pub struct ExclusiveAction {
  mut busy : Bool
  mut rev : Int32
}

///|
/// Handle handed to the single active async run, bound to its `rev` generation.
pub struct ExclusiveHandle {
  owner : ExclusiveAction
  rev : Int32
}

///|
pub fn ExclusiveAction::new() -> ExclusiveAction {
  { busy: false, rev: 0, }
}

///|
pub fn ExclusiveAction::busy(self : ExclusiveAction) -> Bool {
  self.busy
}

///|
pub fn ExclusiveAction::generation(self : ExclusiveAction) -> Int32 {
  self.rev
}

///|
/// Start an exclusive run if idle, returning a generation-bound handle, or `None`
/// if an active run is already in flight.
pub fn ExclusiveAction::run(self : ExclusiveAction) -> ExclusiveHandle? {
  if self.busy {
    return None
  }
  self.busy = true
  self.rev = self.rev + 1
  Some({ owner: self, rev: self.rev, })
}

///|
/// Cancel the active run (if any) and advance `generation` so late `finish()` calls
/// from earlier handles become no-ops.
pub fn ExclusiveAction::reset(self : ExclusiveAction) -> Unit {
  self.busy = false
  self.rev = self.rev + 1
}

///|
pub fn ExclusiveHandle::generation(self : ExclusiveHandle) -> Int32 {
  self.rev
}

///|
/// Returns `true` if this handle is already completed, superseded, or reset.
pub fn ExclusiveHandle::finished(self : ExclusiveHandle) -> Bool {
  !self.owner.busy || self.owner.rev != self.rev
}

///|
/// Complete the run bound to this handle. Returns `true` only if this handle
/// was still the active generation and cleared `busy`.
pub fn ExclusiveHandle::finish(self : ExclusiveHandle) -> Bool {
  if self.owner.busy && self.owner.rev == self.rev {
    self.owner.busy = false
    true
  } else {
    false
  }
}
