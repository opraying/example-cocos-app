///|
/// What a mount does with its host when the guest reloads.
#derive(Eq, Debug)
pub(all) enum ReloadPolicy {
  /// Run `destroy` (release every resource the guest created) and keep the
  /// host object, so the reloaded guest starts from a clean state.
  Destroy
  /// Keep the host and its resources across the reload.
  Keep
}

///|
/// One host-to-guest event taken from a host: the channel (an
/// `EventSpec::channel` of the table) and its JSON payload.
#derive(Eq, Debug)
pub(all) struct CapEvent {
  channel : String
  payload : Json
}

///|
/// A capability table together with its host lifecycle, so the same
/// description serves a native session (which holds `H` directly through
/// `MountedCap`) and an engine extension (Hermes `extension_of`).
///
/// - `make_host`: creates the host on first use (or when the mount is
///   installed, when `eager`).
/// - `pump`: per-frame driver work, run before events are taken.
/// - `take_events`: removes and returns the host's pending events.
/// - `has_pending`: whether `take_events` would return something.
/// - `on_reload`: what a guest reload does to the host.
/// - `destroy`: releases every resource the guest created through the host.
/// - `eager`: engines create the host when they install the mount instead
///   of on first use, for hosts that must collect events before the guest
///   touches the namespace (deep links opened at launch). `MountedCap` itself
///   stays lazy; call `host()` to create it.
pub(all) struct CapMount[H] {
  table : @CapTable.CapTable[H]
  make_host : () -> H
  pump : ((H) -> Unit)?
  step_frame : ((H) -> Bool)?
  take_events : (H) -> Array[CapEvent]
  has_pending : (H) -> Bool
  on_reload : ReloadPolicy
  reload_host : ((H) -> Unit)?
  destroy : (H) -> Unit
  eager : Bool
}

///|
pub fn[H] CapMount::new(
  table : @CapTable.CapTable[H],
  make_host~ : () -> H,
  pump~ : ((H) -> Unit)? = None,
  step_frame~ : ((H) -> Bool)? = None,
  take_events~ : (H) -> Array[CapEvent] = fn(_) { [] },
  has_pending~ : (H) -> Bool = fn(_) { false },
  on_reload~ : ReloadPolicy = Destroy,
  reload_host~ : ((H) -> Unit)? = None,
  destroy~ : (H) -> Unit = fn(_) { () },
  eager~ : Bool = false,
) -> CapMount[H] {
  {
    table,
    make_host,
    pump,
    step_frame,
    take_events,
    has_pending,
    on_reload,
    reload_host,
    destroy,
    eager,
  }
}

///|
/// A live mount: holds the host, created lazily on first use.
pub struct MountedCap[H] {
  mount : CapMount[H]
  priv mut host : H?
}

///|
pub fn[H] CapMount::instance(self : CapMount[H]) -> MountedCap[H] {
  { mount: self, host: None, }
}

///|
/// The host, created on first call.
pub fn[H] MountedCap::host(self : MountedCap[H]) -> H {
  match self.host {
    Some(h) => h
    None => {
      let h = (self.mount.make_host)()
      self.host = Some(h)
      h
    }
  }
}

///|
/// Whether the host has been created.
pub fn[H] MountedCap::is_live(self : MountedCap[H]) -> Bool {
  self.host is Some(_)
}

///|
/// Run op `op` of the table on the host (created if needed).
pub fn[H] MountedCap::dispatch(
  self : MountedCap[H],
  op : String,
  args : Array[@HostValue.HostArg],
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  self.mount.table.dispatch(self.host(), op, args)
}

///|
/// Run op at ordinal `ord` in the table on the host in O(1) (created if needed).
pub fn[H] MountedCap::dispatch_ordinal(
  self : MountedCap[H],
  ord : Int32,
  args : Array[@HostValue.HostArg],
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  self.mount.table.dispatch_ordinal(self.host(), ord, args)
}

///|
/// Run op at ordinal `ord` with an explicit mutable `OutputBuffer` (created if needed).
pub fn[H] MountedCap::dispatch_ordinal_with_output(
  self : MountedCap[H],
  ord : Int32,
  args : Array[@HostValue.HostArg],
  output : @CapTable.OutputBuffer?,
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  self.mount.table.dispatch_ordinal_with_output(self.host(), ord, args, output)
}

///|
/// Pump the host (when live) and take its pending events.
pub fn[H] MountedCap::pump(self : MountedCap[H]) -> Array[CapEvent] {
  match self.host {
    Some(h) => {
      if self.mount.pump is Some(p) {
        p(h)
      }
      (self.mount.take_events)(h)
    }
    None => []
  }
}

///|
/// Remove and return pending events without running `pump` (when live).
pub fn[H] MountedCap::take_events(self : MountedCap[H]) -> Array[CapEvent] {
  match self.host {
    Some(h) => (self.mount.take_events)(h)
    None => []
  }
}

///|
/// Advance frame-synchronized host work (when live); returns `true` if another
/// frame wakeup is needed.
pub fn[H] MountedCap::step_frame(self : MountedCap[H]) -> Bool {
  match (self.host, self.mount.step_frame) {
    (Some(h), Some(sf)) => sf(h)
    _ => false
  }
}

///|
pub fn[H] MountedCap::has_pending(self : MountedCap[H]) -> Bool {
  match self.host {
    Some(h) => (self.mount.has_pending)(h)
    None => false
  }
}

///|
/// Apply the reload policy (`reload_host` overrides `on_reload`/`destroy` when set).
pub fn[H] MountedCap::reload(self : MountedCap[H]) -> Unit {
  match (self.mount.reload_host, self.mount.on_reload, self.host) {
    (Some(f), _, Some(h)) => f(h)
    (None, Destroy, Some(h)) => (self.mount.destroy)(h)
    _ => ()
  }
}

///|
/// Destroy the host's resources and drop it.
pub fn[H] MountedCap::close(self : MountedCap[H]) -> Unit {
  if self.host is Some(h) {
    self.host = None
    (self.mount.destroy)(h)
  }
}
