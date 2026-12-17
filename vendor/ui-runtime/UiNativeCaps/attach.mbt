///|
/// Handle connecting a `@CapSession.CapSession` to a `@UiNativeReconciler.MountedNativeRoot`.
pub struct AttachedCapSession[Node, Model, Msg] {
  priv root : @UiNativeReconciler.MountedNativeRoot[Node, Model, Msg]
  priv session : @CapSession.CapSession
  priv detached : Ref[Bool]
  priv pumping : Ref[Bool]
  priv drain_fn : () -> Unit
  priv unhook_flush : () -> Unit
  priv unbind_wake : () -> Unit
}

///|
/// Bind `caps` to `root`'s host session:
/// - After each UI flush, polls background capability tasks and drains cascading pump rounds.
/// - When `bind_wake` is `true` (default), adds a multi-listener wake callback via
///   `caps.add_wake_listener(...)` so shared sessions across multiple windows never clobber
///   each other or `SessionScope.wake`. Optional `schedule_main` dispatches background wakes
///   onto the UI thread safely.
/// - `step_frame()` shares the same re-entrancy guard and flushes `root` if `needs_flush()`.
/// - `close_on_dispose` defaults to `false` (safe for multi-window shared `CapSession`; pass
///   `close_on_dispose=true` when this window exclusively owns `caps`).
pub fn[Node, Model, Msg] attach_cap_session(
  root : @UiNativeReconciler.MountedNativeRoot[Node, Model, Msg],
  caps : @CapSession.CapSession,
  close_on_dispose~ : Bool = false,
  bind_wake~ : Bool = true,
  schedule_main? : (() -> Unit) -> Unit,
) -> AttachedCapSession[Node, Model, Msg] {
  let detached : Ref[Bool] = { val: false, }
  let pumping : Ref[Bool] = { val: false, }
  let host_session = root.session()
  let drain_fn = fn() {
    if detached.val || pumping.val || caps.is_closed() {
      return
    }
    pumping.val = true
    defer {
      pumping.val = false
    }
    let mut rounds = 0
    while rounds < 8 && !detached.val && !caps.is_closed() {
      caps.poll_tasks()
      let routed = caps.pump_subscribers()
      if routed == 0 && !caps.has_pending() {
        break
      }
      rounds += 1
    }
  }
  let unhook_flush = host_session.add_after_flush_hook(drain_fn)
  let unbind_wake = if bind_wake {
    let run_wake = fn() {
      if !detached.val && !pumping.val && !caps.is_closed() {
        drain_fn()
        if root.needs_flush() {
          root.flush()
        }
      }
    }
    caps.add_wake_listener(fn() {
      if detached.val || caps.is_closed() {
        return
      }
      match schedule_main {
        Some(sched) => sched(run_wake)
        None => run_wake()
      }
    })
  } else {
    fn() { () }
  }
  host_session.add_dispose_hook(fn() {
    if !detached.val {
      detached.val = true
      unhook_flush()
      unbind_wake()
      if close_on_dispose {
        caps.close()
      }
    }
  })
  {
    root,
    session: caps,
    detached,
    pumping,
    drain_fn,
    unhook_flush,
    unbind_wake,
  }
}

///|
pub fn[Node, Model, Msg] AttachedCapSession::session(
  self : AttachedCapSession[Node, Model, Msg],
) -> @CapSession.CapSession {
  self.session
}

///|
/// Explicitly pump tasks, deliver events, advance frame-synchronized streams,
/// and flush the mounted UI if dirty; returns `true` if another frame wakeup is requested.
pub fn[Node, Model, Msg] AttachedCapSession::step_frame(
  self : AttachedCapSession[Node, Model, Msg],
) -> Bool {
  if self.detached.val || self.session.is_closed() || self.pumping.val {
    return false
  }
  self.pumping.val = true
  defer {
    self.pumping.val = false
  }
  self.session.poll_tasks()
  ignore(self.session.pump())
  let keep = self.session.step_frame()
  if self.root.needs_flush() {
    self.root.flush()
  }
  keep
}

///|
/// Manually drain pending tasks and events under the re-entrancy guard.
pub fn[Node, Model, Msg] AttachedCapSession::drain(
  self : AttachedCapSession[Node, Model, Msg],
) -> Unit {
  (self.drain_fn)()
}

///|
/// Detach flush and wake listeners without closing `CapSession` (idempotent).
pub fn[Node, Model, Msg] AttachedCapSession::detach(
  self : AttachedCapSession[Node, Model, Msg],
) -> Unit {
  if !self.detached.val {
    self.detached.val = true
    (self.unhook_flush)()
    (self.unbind_wake)()
  }
}
