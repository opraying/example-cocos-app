///|
test "ShellOpsHost validates paths and delegates to driver" {
  let drv = @desktop_io.MemoryShellOpsDriver::new()
  let host = @desktop_io.ShellOpsHost::new(drv)
  assert_eq(host.is_supported(), true)
  assert_eq(host.reveal_path("/tmp/report.pdf"), Ok(()))
  assert_eq(host.reveal_in_folder("/tmp/archive.zip"), Ok(()))
  assert_eq(host.move_to_trash("/tmp/old.log"), Ok(()))
  assert_eq(host.open_with_default("https://example.com"), Ok(()))
  assert_eq(host.quick_look_preview("/tmp/photo.png"), Ok(()))
  assert_true(host.reveal_path("") is Err(_))
  assert_true(host.reveal_in_folder("") is Err(_))
  assert_true(host.move_to_trash("/tmp/bad\u0000path") is Err(_))
  assert_true(host.quick_look_preview("") is Err(_))
  assert_true(host.quick_look_preview("/tmp/bad\u0000preview") is Err(_))
  assert_eq(drv.revealed_paths(), ["/tmp/report.pdf", "/tmp/archive.zip"])
  assert_eq(drv.trashed_paths(), ["/tmp/old.log"])
  assert_eq(drv.opened_paths(), ["https://example.com"])
  assert_eq(drv.quick_looked_paths(), ["/tmp/photo.png"])
}

///|
test "NoopShellOpsDriver defaults reject shell ops cleanly" {
  let host = @desktop_io.ShellOpsHost::new(
    @desktop_io.NoopShellOpsDriver::new(),
  )
  assert_eq(host.is_supported(), false)
  assert_true(host.reveal_in_folder("/tmp/a.txt") is Err(_))
  assert_true(host.move_to_trash("/tmp/a.txt") is Err(_))
  assert_true(host.quick_look_preview("/tmp/a.txt") is Err(_))
}
