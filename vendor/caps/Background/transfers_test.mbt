///|
/// Legacy driver implementing only the original 8 `BackgroundDriver` methods to
/// verify that defaulted transfer methods compile without breaking old drivers.
struct LegacyOnlyBackgroundDriver {
  ready : Bool
}

///|
impl @background.BackgroundDriver for LegacyOnlyBackgroundDriver with fn is_supported(
  self,
) {
  self.ready
}

///|
impl @background.BackgroundDriver for LegacyOnlyBackgroundDriver with fn begin_short_task(
  _self,
  _name,
) {
  Ok(1L)
}

///|
impl @background.BackgroundDriver for LegacyOnlyBackgroundDriver with fn end_short_task(
  _self,
  _token,
) {
  true
}

///|
impl @background.BackgroundDriver for LegacyOnlyBackgroundDriver with fn start_foreground_task(
  _self,
  _spec,
) {
  Ok(())
}

///|
impl @background.BackgroundDriver for LegacyOnlyBackgroundDriver with fn update_foreground_progress(
  _self,
  _id,
  _progress,
) {
  true
}

///|
impl @background.BackgroundDriver for LegacyOnlyBackgroundDriver with fn stop_foreground_task(
  _self,
  _id,
) {
  true
}

///|
impl @background.BackgroundDriver for LegacyOnlyBackgroundDriver with fn schedule_periodic(
  _self,
  _spec,
) {
  Ok(())
}

///|
impl @background.BackgroundDriver for LegacyOnlyBackgroundDriver with fn cancel_periodic(
  _self,
  _id,
) {
  true
}

///|
fn sample_download(id : String) -> @background.BackgroundTransferSpec {
  @background.BackgroundTransferSpec::new(
    id,
    @background.TransferDirection::Download,
    "https://cdn.example.com/big.bin",
    "/tmp/big.bin",
    headers=[("Authorization", "Bearer t")],
    expected_sha256=Some("abc123"),
    notification_title=Some("Downloading"),
  )
}

///|
test "build_resume_range_headers produces Range and optional If-Range" {
  assert_eq(@background.build_resume_range_headers(1024L, None), [
    ("Range", "bytes=1024-"),
  ])
  assert_eq(@background.build_resume_range_headers(0L, Some("\"v1\"")), [
    ("Range", "bytes=0-"),
    ("If-Range", "\"v1\""),
  ])
  assert_eq(@background.build_resume_range_headers(-5L, Some("  ")), [
    ("Range", "bytes=0-"),
  ])
}

///|
test "BackgroundTransferSpec::new defaults method by direction" {
  let d = sample_download("d1")
  assert_eq(d.http_method, "GET")
  assert_eq(d.expected_sha256, Some("abc123"))
  let u = @background.BackgroundTransferSpec::new(
    "u1",
    @background.TransferDirection::Upload,
    "https://up.example.com",
    "/tmp/up.bin",
  )
  assert_eq(u.http_method, "PUT")
  let p = @background.BackgroundTransferSpec::new(
    "u2",
    @background.TransferDirection::Upload,
    "https://up.example.com",
    "/tmp/up.bin",
    http_method="POST",
  )
  assert_eq(p.http_method, "POST")
}

///|
test "BackgroundHost download pause/resume with Range and If-Range" {
  let drv = @background.MemoryBackgroundDriver::new()
  let host = @background.BackgroundHost::new(drv)
  let spec = sample_download("dl-1")
  assert_eq(host.start_transfer(spec), Ok(()))
  assert_eq(
    host.transfer_state("dl-1"),
    Some(@background.TransferState::Queued),
  )
  assert_true(host.start_transfer(spec) is Err(_))

  assert_true(drv.simulate_transfer_progress("dl-1", 4096L, 10000L))
  assert_eq(
    host.transfer_state("dl-1"),
    Some(@background.TransferState::Running(4096L, 10000L)),
  )
  assert_true(drv.set_transfer_etag("dl-1", Some("\"etag-9\"")))
  assert_true(host.pause_transfer("dl-1"))
  assert_eq(
    host.transfer_state("dl-1"),
    Some(@background.TransferState::Paused(4096L, Some("\"etag-9\""))),
  )
  assert_false(drv.simulate_transfer_progress("dl-1", 5000L, 10000L))

  assert_eq(host.resume_transfer("dl-1"), Ok(()))
  assert_eq(
    host.transfer_state("dl-1"),
    Some(@background.TransferState::Running(4096L, 10000L)),
  )
  assert_eq(
    drv.transfer_request_headers("dl-1"),
    Some([
      ("Authorization", "Bearer t"),
      ("Range", "bytes=4096-"),
      ("If-Range", "\"etag-9\""),
    ]),
  )
  assert_eq(drv.transfer_resume_count("dl-1"), 1)
  assert_true(host.resume_transfer("dl-1") is Err(_))

  // Interruption is recoverable.
  assert_true(drv.simulate_transfer_progress("dl-1", 8000L, 10000L))
  assert_true(drv.simulate_transfer_interrupt("dl-1", "network lost"))
  assert_eq(
    host.transfer_state("dl-1"),
    Some(@background.TransferState::Interrupted("network lost")),
  )
  assert_eq(host.resume_transfer("dl-1"), Ok(()))
  assert_eq(
    drv.transfer_request_headers("dl-1"),
    Some([
      ("Authorization", "Bearer t"),
      ("Range", "bytes=8000-"),
      ("If-Range", "\"etag-9\""),
    ]),
  )

  assert_true(drv.simulate_transfer_complete("dl-1", 206))
  assert_eq(
    host.transfer_state("dl-1"),
    Some(@background.TransferState::Completed("/tmp/big.bin", 206)),
  )
  assert_false(host.cancel_transfer("dl-1"))
  assert_false(host.pause_transfer("dl-1"))
}

///|
test "BackgroundHost upload cancel, failure, list and forget" {
  let drv = @background.MemoryBackgroundDriver::new()
  let host = @background.BackgroundHost::new_dyn(drv)
  let up = @background.BackgroundTransferSpec::new(
    "up-1",
    @background.TransferDirection::Upload,
    "https://up.example.com/v",
    "/tmp/video.mov",
  )
  assert_eq(host.start_transfer(up), Ok(()))
  assert_eq(host.start_transfer(sample_download("dl-2")), Ok(()))
  assert_eq(host.list_transfers().length(), 2)
  assert_eq(host.list_transfers()[0].0.id, "up-1")

  assert_true(drv.simulate_transfer_progress("up-1", 100L, 200L))
  assert_true(host.pause_transfer("up-1"))
  assert_eq(host.resume_transfer("up-1"), Ok(()))
  // Uploads never carry Range headers.
  assert_eq(drv.transfer_request_headers("up-1"), Some([]))

  assert_false(host.forget_transfer("up-1"))
  assert_true(host.cancel_transfer("up-1"))
  assert_eq(
    host.transfer_state("up-1"),
    Some(@background.TransferState::Cancelled),
  )
  assert_true(host.forget_transfer("up-1"))
  assert_eq(host.transfer_state("up-1"), None)

  assert_true(drv.simulate_transfer_failure("dl-2", "disk full"))
  assert_eq(
    host.transfer_state("dl-2"),
    Some(@background.TransferState::Failed("disk full")),
  )
  assert_false(drv.simulate_transfer_failure("dl-2", "again"))
  // Restarting a terminal id is allowed.
  assert_eq(host.start_transfer(sample_download("dl-2")), Ok(()))
  assert_eq(
    host.transfer_state("dl-2"),
    Some(@background.TransferState::Queued),
  )
  assert_eq(host.list_transfers().length(), 1)
  assert_eq(drv.transfer_count(), 1)

  assert_false(host.cancel_transfer("missing"))
  assert_true(host.resume_transfer("missing") is Err(_))
}

///|
test "Memory transfer validation and unsupported host" {
  let drv = @background.MemoryBackgroundDriver::new()
  let host = @background.BackgroundHost::new(drv)
  let base = sample_download("v1")
  assert_true(host.start_transfer({ ..base, id: "  ", }) is Err(_))
  assert_true(host.start_transfer({ ..base, url: "", }) is Err(_))
  assert_true(host.start_transfer({ ..base, local_path: "", }) is Err(_))
  assert_eq(drv.transfer_count(), 0)

  let off = @background.BackgroundHost::new(
    @background.MemoryBackgroundDriver::new(supported=false),
  )
  assert_true(off.start_transfer(base) is Err(_))
}

///|
test "BackgroundDriver defaulted transfer methods preserve legacy drivers" {
  let legacy : LegacyOnlyBackgroundDriver = { ready: true, }
  let host = @background.BackgroundHost::new_dyn(legacy)
  assert_true(host.is_supported())
  assert_true(host.start_transfer(sample_download("x")) is Err(_))
  assert_false(host.pause_transfer("x"))
  assert_true(host.resume_transfer("x") is Err(_))
  assert_false(host.cancel_transfer("x"))
  assert_eq(host.transfer_state("x"), None)
  assert_eq(host.list_transfers().length(), 0)
  assert_false(host.forget_transfer("x"))
}
