///|
/// Resumable background HTTP transfers (`NSURLSession` background configuration
/// on Apple, `DownloadManager` / `WorkManager` on Android, Background Fetch API
/// on Web), built on defaulted methods of `BackgroundDriver`, implemented in
/// `MemoryBackgroundDriver`, and exposed on `BackgroundHost`.

///|
/// Direction of a background HTTP transfer.
#derive(Eq, Debug)
pub(all) enum TransferDirection {
  Download
  Upload
}

///|
/// Lifecycle state of a background transfer.
///
/// - `Running(done_bytes, total_bytes)` (`total_bytes` is `-1` when unknown)
/// - `Paused(offset, etag)` carries the resume offset and validator
/// - `Completed(local_path, http_status)`
/// - `Interrupted(reason)` is a recoverable network/OS interruption
#derive(Eq, Debug)
pub(all) enum TransferState {
  Queued
  Running(Int64, Int64)
  Paused(Int64, String?)
  Completed(String, Int32)
  Interrupted(String)
  Failed(String)
  Cancelled
}

///|
/// Returns `true` once a transfer can no longer make progress.
pub fn TransferState::is_terminal(self : TransferState) -> Bool {
  match self {
    Completed(_, _) | Failed(_) | Cancelled => true
    Queued | Running(_, _) | Paused(_, _) | Interrupted(_) => false
  }
}

///|
/// Descriptor for a resumable background HTTP transfer.
#derive(Eq, Debug)
pub(all) struct BackgroundTransferSpec {
  id : String
  direction : TransferDirection
  url : String
  http_method : String
  headers : Array[(String, String)]
  local_path : String
  expected_sha256 : String?
  notification_title : String?
}

///|
/// Creates a `BackgroundTransferSpec` (`GET` for downloads, `PUT` for uploads by default).
pub fn BackgroundTransferSpec::new(
  id : String,
  direction : TransferDirection,
  url : String,
  local_path : String,
  http_method? : String,
  headers~ : Array[(String, String)] = [],
  expected_sha256~ : String? = None,
  notification_title~ : String? = None,
) -> BackgroundTransferSpec {
  let verb = match http_method {
    Some(m) => m
    None =>
      match direction {
        Download => "GET"
        Upload => "PUT"
      }
  }
  {
    id,
    direction,
    url,
    http_method: verb,
    headers,
    local_path,
    expected_sha256,
    notification_title,
  }
}

///|
/// Builds the HTTP headers needed to resume a partial download:
/// `Range: bytes=<offset>-` plus `If-Range: <etag>` when a validator is known.
pub fn build_resume_range_headers(
  offset : Int64,
  etag : String?,
) -> Array[(String, String)] {
  let safe = if offset < 0L { 0L } else { offset }
  let out : Array[(String, String)] = [("Range", "bytes=\{safe}-")]
  match etag {
    Some(tag) if tag.trim().to_owned() != "" => out.push(("If-Range", tag))
    _ => ()
  }
  out
}

///|
/// Default `BackgroundDriver` fallback: transfers are unsupported unless overridden.
impl BackgroundDriver with fn start_transfer(_self, _spec) {
  Err("background transfers not supported by driver")
}

///|
impl BackgroundDriver with fn pause_transfer(_self, _id) {
  false
}

///|
impl BackgroundDriver with fn resume_transfer(_self, _id) {
  Err("background transfers not supported by driver")
}

///|
impl BackgroundDriver with fn cancel_transfer(_self, _id) {
  false
}

///|
impl BackgroundDriver with fn transfer_state(_self, _id) {
  None
}

///|
impl BackgroundDriver with fn list_transfers(_self) {
  []
}

///|
impl BackgroundDriver with fn forget_transfer(_self, _id) {
  false
}

///|
priv struct TransferEntry {
  spec : BackgroundTransferSpec
  mut state : TransferState
  mut offset : Int64
  mut total : Int64
  mut etag : String?
  mut resume_headers : Array[(String, String)]
  mut resume_count : Int32
}

///|
fn MemoryBackgroundDriver::transfer_entry(
  self : MemoryBackgroundDriver,
  id : String,
) -> TransferEntry? {
  self.transfers.get(id)
}

///|
/// Simulates bytes arriving/sent for a running transfer (`total < 0` means unknown).
/// Returns `false` if the transfer is not currently running or queued.
pub fn MemoryBackgroundDriver::simulate_transfer_progress(
  self : MemoryBackgroundDriver,
  id : String,
  done : Int64,
  total : Int64,
) -> Bool {
  match self.transfer_entry(id) {
    Some(e) =>
      match e.state {
        Queued | Running(_, _) => {
          let d = if done < 0L { 0L } else { done }
          e.offset = d
          e.total = total
          e.state = Running(d, total)
          true
        }
        _ => false
      }
    None => false
  }
}

///|
/// Simulates a successful finish with the given HTTP status.
pub fn MemoryBackgroundDriver::simulate_transfer_complete(
  self : MemoryBackgroundDriver,
  id : String,
  http_status : Int32,
) -> Bool {
  match self.transfer_entry(id) {
    Some(e) =>
      match e.state {
        Queued | Running(_, _) => {
          e.state = Completed(e.spec.local_path, http_status)
          true
        }
        _ => false
      }
    None => false
  }
}

///|
/// Simulates a recoverable interruption (network loss, process kill).
pub fn MemoryBackgroundDriver::simulate_transfer_interrupt(
  self : MemoryBackgroundDriver,
  id : String,
  reason : String,
) -> Bool {
  match self.transfer_entry(id) {
    Some(e) =>
      match e.state {
        Running(_, _) => {
          e.state = Interrupted(reason)
          true
        }
        _ => false
      }
    None => false
  }
}

///|
/// Simulates a fatal transfer failure.
pub fn MemoryBackgroundDriver::simulate_transfer_failure(
  self : MemoryBackgroundDriver,
  id : String,
  reason : String,
) -> Bool {
  match self.transfer_entry(id) {
    Some(e) =>
      if e.state.is_terminal() {
        false
      } else {
        e.state = Failed(reason)
        true
      }
    None => false
  }
}

///|
/// Records the server validator (`ETag`) seen for a transfer, used for `If-Range`.
pub fn MemoryBackgroundDriver::set_transfer_etag(
  self : MemoryBackgroundDriver,
  id : String,
  etag : String?,
) -> Bool {
  match self.transfer_entry(id) {
    Some(e) => {
      e.etag = etag
      true
    }
    None => false
  }
}

///|
/// Returns the HTTP headers used the last time a transfer was (re)started.
pub fn MemoryBackgroundDriver::transfer_request_headers(
  self : MemoryBackgroundDriver,
  id : String,
) -> Array[(String, String)]? {
  match self.transfer_entry(id) {
    Some(e) => {
      let all = e.spec.headers.copy()
      for h in e.resume_headers {
        all.push(h)
      }
      Some(all)
    }
    None => None
  }
}

///|
/// Returns how many times a transfer has been resumed.
pub fn MemoryBackgroundDriver::transfer_resume_count(
  self : MemoryBackgroundDriver,
  id : String,
) -> Int32 {
  match self.transfer_entry(id) {
    Some(e) => e.resume_count
    None => 0
  }
}

///|
/// Returns the number of tracked transfers (including terminal ones).
pub fn MemoryBackgroundDriver::transfer_count(
  self : MemoryBackgroundDriver,
) -> Int32 {
  self.transfers.length()
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn start_transfer(
  self,
  spec,
) {
  if !self.supported {
    return Err("background tasks unsupported")
  }
  if spec.id.trim().to_owned() == "" {
    return Err("transfer id must not be empty")
  }
  if spec.url.trim().to_owned() == "" {
    return Err("transfer url must not be empty")
  }
  if spec.local_path.trim().to_owned() == "" {
    return Err("transfer local_path must not be empty")
  }
  match self.transfers.get(spec.id) {
    Some(e) if !e.state.is_terminal() =>
      return Err("transfer already active: \{spec.id}")
    _ => ()
  }
  if !self.transfers.contains(spec.id) {
    self.transfer_order.push(spec.id)
  }
  self.transfers.set(spec.id, {
    spec,
    state: Queued,
    offset: 0L,
    total: -1L,
    etag: None,
    resume_headers: [],
    resume_count: 0,
  })
  Ok(())
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn pause_transfer(
  self,
  id,
) {
  match self.transfer_entry(id) {
    Some(e) =>
      match e.state {
        Queued | Running(_, _) => {
          e.state = Paused(e.offset, e.etag)
          true
        }
        _ => false
      }
    None => false
  }
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn resume_transfer(
  self,
  id,
) {
  if !self.supported {
    return Err("background tasks unsupported")
  }
  match self.transfer_entry(id) {
    None => Err("unknown transfer: \{id}")
    Some(e) =>
      match e.state {
        Paused(_, _) | Interrupted(_) => {
          e.resume_headers = match e.spec.direction {
            Download => build_resume_range_headers(e.offset, e.etag)
            Upload => []
          }
          e.resume_count += 1
          e.state = Running(e.offset, e.total)
          Ok(())
        }
        _ => Err("transfer not resumable in current state: \{id}")
      }
  }
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn cancel_transfer(
  self,
  id,
) {
  match self.transfer_entry(id) {
    Some(e) =>
      if e.state.is_terminal() {
        false
      } else {
        e.state = Cancelled
        true
      }
    None => false
  }
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn transfer_state(
  self,
  id,
) {
  match self.transfer_entry(id) {
    Some(e) => Some(e.state)
    None => None
  }
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn list_transfers(
  self,
) {
  let out : Array[(BackgroundTransferSpec, TransferState)] = []
  for id in self.transfer_order {
    match self.transfers.get(id) {
      Some(e) => out.push((e.spec, e.state))
      None => ()
    }
  }
  out
}

///|
pub impl BackgroundDriver for MemoryBackgroundDriver with fn forget_transfer(
  self,
  id,
) {
  match self.transfer_entry(id) {
    Some(e) if e.state.is_terminal() => {
      self.transfers.remove(id)
      let kept : Array[String] = []
      for k in self.transfer_order {
        if k != id {
          kept.push(k)
        }
      }
      self.transfer_order.clear()
      for k in kept {
        self.transfer_order.push(k)
      }
      true
    }
    _ => false
  }
}

///|
/// Starts a resumable background HTTP transfer.
pub fn BackgroundHost::start_transfer(
  self : BackgroundHost,
  spec : BackgroundTransferSpec,
) -> Result[Unit, String] {
  self.0.start_transfer(spec)
}

///|
/// Pauses a queued or running transfer, retaining its resume offset.
pub fn BackgroundHost::pause_transfer(
  self : BackgroundHost,
  id : String,
) -> Bool {
  self.0.pause_transfer(id)
}

///|
/// Resumes a paused or interrupted transfer using `Range` / `If-Range` headers.
pub fn BackgroundHost::resume_transfer(
  self : BackgroundHost,
  id : String,
) -> Result[Unit, String] {
  self.0.resume_transfer(id)
}

///|
/// Cancels a non-terminal transfer.
pub fn BackgroundHost::cancel_transfer(
  self : BackgroundHost,
  id : String,
) -> Bool {
  self.0.cancel_transfer(id)
}

///|
/// Returns the current state of a transfer, if tracked.
pub fn BackgroundHost::transfer_state(
  self : BackgroundHost,
  id : String,
) -> TransferState? {
  self.0.transfer_state(id)
}

///|
/// Lists all tracked transfers in start order.
pub fn BackgroundHost::list_transfers(
  self : BackgroundHost,
) -> Array[(BackgroundTransferSpec, TransferState)] {
  self.0.list_transfers()
}

///|
/// Forgets a terminal (completed / failed / cancelled) transfer record.
pub fn BackgroundHost::forget_transfer(
  self : BackgroundHost,
  id : String,
) -> Bool {
  self.0.forget_transfer(id)
}
