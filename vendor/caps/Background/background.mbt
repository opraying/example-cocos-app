///|
/// Portable background execution, foreground service notifications, and periodic
/// job scheduling capability (`supported_targets = "native+js"`, 0 C stubs).
///
/// Maps onto `UIApplication.beginBackgroundTask` / `BGTaskScheduler` on iOS,
/// `ProcessInfo.beginActivity` / `NSBackgroundActivityScheduler` on macOS,
/// `ForegroundService` / `WorkManager` on Android, and Service Worker /
/// Periodic Background Sync on Web.

///|
/// Declared foreground service category for long-running user-visible tasks.
#derive(Eq, Debug)
pub(all) enum ForegroundServiceKind {
  DataSync
  MediaPlayback
  Location
  Microphone
  ConnectedDevice
}

///|
/// Descriptor for starting or updating a foreground background task.
#derive(Eq, Debug)
pub(all) struct ForegroundTaskSpec {
  id : String
  title : String
  body : String
  kind : ForegroundServiceKind
  progress : Double?
}

///|
/// Creates a `ForegroundTaskSpec` with optional progress (`None` for indeterminate).
pub fn ForegroundTaskSpec::new(
  id : String,
  title : String,
  body : String,
  kind : ForegroundServiceKind,
  progress~ : Double? = None,
) -> ForegroundTaskSpec {
  { id, title, body, kind, progress, }
}

///|
/// Descriptor for scheduling a recurring background task.
#derive(Eq, Debug)
pub(all) struct PeriodicTaskSpec {
  id : String
  interval_sec : Int64
  requires_network : Bool
  requires_charging : Bool
}

///|
/// Creates a `PeriodicTaskSpec` with constraint defaults (`false`).
pub fn PeriodicTaskSpec::new(
  id : String,
  interval_sec : Int64,
  requires_network~ : Bool = false,
  requires_charging~ : Bool = false,
) -> PeriodicTaskSpec {
  { id, interval_sec, requires_network, requires_charging, }
}

///|
/// Platform driver contract for short background assertions, foreground services,
/// and periodic scheduled work.
pub(open) trait BackgroundDriver {
  fn is_supported(Self) -> Bool
  fn begin_short_task(Self, String) -> Result[Int64, String]
  fn end_short_task(Self, Int64) -> Bool
  fn start_foreground_task(Self, ForegroundTaskSpec) -> Result[Unit, String]
  fn update_foreground_progress(Self, String, Double?) -> Bool
  fn stop_foreground_task(Self, String) -> Bool
  fn schedule_periodic(Self, PeriodicTaskSpec) -> Result[Unit, String]
  fn cancel_periodic(Self, String) -> Bool
  fn start_transfer(Self, BackgroundTransferSpec) -> Result[Unit, String] = _
  fn pause_transfer(Self, String) -> Bool = _
  fn resume_transfer(Self, String) -> Result[Unit, String] = _
  fn cancel_transfer(Self, String) -> Bool = _
  fn transfer_state(Self, String) -> TransferState? = _
  fn list_transfers(Self) -> Array[(BackgroundTransferSpec, TransferState)] = _
  fn forget_transfer(Self, String) -> Bool = _
}

///|
fn clamp_progress(progress : Double?) -> Double? {
  match progress {
    None => None
    Some(v) =>
      if v < 0.0 {
        Some(0.0)
      } else if v > 1.0 {
        Some(1.0)
      } else {
        Some(v)
      }
  }
}

///|
/// Deterministic in-memory `BackgroundDriver` for tests and headless environments.
pub struct MemoryBackgroundDriver {
  priv supported : Bool
  priv mut next_short_token : Int64
  priv short_tasks : Map[Int64, String]
  priv foreground_tasks : Map[String, ForegroundTaskSpec]
  priv periodic_tasks : Map[String, PeriodicTaskSpec]
  priv transfers : Map[String, TransferEntry]
  priv transfer_order : Array[String]
}

///|
/// Constructs a `MemoryBackgroundDriver`.
pub fn MemoryBackgroundDriver::new(
  supported~ : Bool = true,
) -> MemoryBackgroundDriver {
  {
    supported,
    next_short_token: 1L,
    short_tasks: Map([]),
    foreground_tasks: Map([]),
    periodic_tasks: Map([]),
    transfers: Map([]),
    transfer_order: [],
  }
}

///|
/// Returns the number of currently active short background tasks.
pub fn MemoryBackgroundDriver::active_short_task_count(
  self : MemoryBackgroundDriver,
) -> Int32 {
  self.short_tasks.length()
}

///|
/// Returns the name of an active short background task by token, if any.
pub fn MemoryBackgroundDriver::short_task_name(
  self : MemoryBackgroundDriver,
  token : Int64,
) -> String? {
  self.short_tasks.get(token)
}

///|
/// Returns an active foreground task specification by id, if running.
pub fn MemoryBackgroundDriver::foreground_task(
  self : MemoryBackgroundDriver,
  id : String,
) -> ForegroundTaskSpec? {
  self.foreground_tasks.get(id)
}

///|
/// Returns the number of currently active foreground tasks.
pub fn MemoryBackgroundDriver::active_foreground_count(
  self : MemoryBackgroundDriver,
) -> Int32 {
  self.foreground_tasks.length()
}

///|
/// Returns a scheduled periodic task specification by id, if registered.
pub fn MemoryBackgroundDriver::periodic_task(
  self : MemoryBackgroundDriver,
  id : String,
) -> PeriodicTaskSpec? {
  self.periodic_tasks.get(id)
}

///|
/// Returns the number of currently scheduled periodic tasks.
pub fn MemoryBackgroundDriver::scheduled_periodic_count(
  self : MemoryBackgroundDriver,
) -> Int32 {
  self.periodic_tasks.length()
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn begin_short_task(
  self,
  name,
) {
  if !self.supported {
    return Err("background tasks unsupported")
  }
  if name.trim().to_owned() == "" {
    return Err("short task name must not be empty")
  }
  let token = self.next_short_token
  self.next_short_token += 1L
  self.short_tasks.set(token, name)
  Ok(token)
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn end_short_task(
  self,
  token,
) {
  if !self.short_tasks.contains(token) {
    return false
  }
  self.short_tasks.remove(token)
  true
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn start_foreground_task(
  self,
  spec,
) {
  if !self.supported {
    return Err("background tasks unsupported")
  }
  if spec.id.trim().to_owned() == "" {
    return Err("foreground task id must not be empty")
  }
  let normalized : ForegroundTaskSpec = {
    ..spec,
    progress: clamp_progress(spec.progress),
  }
  self.foreground_tasks.set(spec.id, normalized)
  Ok(())
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn update_foreground_progress(
  self,
  id,
  progress,
) {
  if !self.supported {
    return false
  }
  match self.foreground_tasks.get(id) {
    Some(spec) => {
      self.foreground_tasks.set(id, {
        ..spec,
        progress: clamp_progress(progress),
      })
      true
    }
    None => false
  }
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn stop_foreground_task(
  self,
  id,
) {
  if !self.foreground_tasks.contains(id) {
    return false
  }
  self.foreground_tasks.remove(id)
  true
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn schedule_periodic(
  self,
  spec,
) {
  if !self.supported {
    return Err("background tasks unsupported")
  }
  if spec.id.trim().to_owned() == "" {
    return Err("periodic task id must not be empty")
  }
  if spec.interval_sec <= 0L {
    return Err("periodic task interval_sec must be positive")
  }
  self.periodic_tasks.set(spec.id, spec)
  Ok(())
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn cancel_periodic(
  self,
  id,
) {
  if !self.periodic_tasks.contains(id) {
    return false
  }
  self.periodic_tasks.remove(id)
  true
}

///|
/// High-level portable host facade over any `BackgroundDriver`.
pub struct BackgroundHost(&BackgroundDriver)

///|
/// Wraps a concrete `BackgroundDriver` implementation in a `BackgroundHost`.
pub fn[D : BackgroundDriver] BackgroundHost::new(driver : D) -> BackgroundHost {
  BackgroundHost(driver)
}

///|
/// Wraps a trait object `&BackgroundDriver` in a `BackgroundHost`.
pub fn BackgroundHost::new_dyn(driver : &BackgroundDriver) -> BackgroundHost {
  BackgroundHost(driver)
}

///|
/// Returns whether background execution is supported on the current host.
pub fn BackgroundHost::is_supported(self : BackgroundHost) -> Bool {
  self.0.is_supported()
}

///|
/// Begins a bounded short background task and returns its handle token.
pub fn BackgroundHost::begin_short_task(
  self : BackgroundHost,
  name : String,
) -> Result[Int64, String] {
  self.0.begin_short_task(name)
}

///|
/// Ends a previously started short background task by handle token.
pub fn BackgroundHost::end_short_task(
  self : BackgroundHost,
  token : Int64,
) -> Bool {
  self.0.end_short_task(token)
}

///|
/// Runs `body` while holding a short background task assertion, automatically
/// releasing it via `defer` even on early error unwind.
pub fn[T] BackgroundHost::with_short_task(
  self : BackgroundHost,
  name : String,
  body : () -> T raise?,
) -> Result[T, String] raise? {
  match self.0.begin_short_task(name) {
    Err(msg) => Err(msg)
    Ok(token) => {
      defer {
        let _ = self.0.end_short_task(token)
      }
      Ok(body())
    }
  }
}

///|
/// Starts or updates a user-visible foreground service task.
pub fn BackgroundHost::start_foreground_task(
  self : BackgroundHost,
  spec : ForegroundTaskSpec,
) -> Result[Unit, String] {
  self.0.start_foreground_task(spec)
}

///|
/// Updates progress (`0.0..=1.0`, or `None` for indeterminate) for a running foreground task.
pub fn BackgroundHost::update_foreground_progress(
  self : BackgroundHost,
  id : String,
  progress : Double?,
) -> Bool {
  self.0.update_foreground_progress(id, progress)
}

///|
/// Stops a running foreground task by id.
pub fn BackgroundHost::stop_foreground_task(
  self : BackgroundHost,
  id : String,
) -> Bool {
  self.0.stop_foreground_task(id)
}

///|
/// Schedules or replaces a periodic background task.
pub fn BackgroundHost::schedule_periodic(
  self : BackgroundHost,
  spec : PeriodicTaskSpec,
) -> Result[Unit, String] {
  self.0.schedule_periodic(spec)
}

///|
/// Cancels a scheduled periodic background task by id.
pub fn BackgroundHost::cancel_periodic(
  self : BackgroundHost,
  id : String,
) -> Bool {
  self.0.cancel_periodic(id)
}
