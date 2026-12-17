///|
test "PosixPtyDriver spawns real OS shell PTY and resizes" {
  let drv = @terminal.PosixPtyDriver::new()
  if @terminal.PtyDriver::is_supported(drv) {
    let host = @terminal.PtyHost::new(drv)
    let id = match
      host.open(
        @terminal.PtySpawnSpec::new(
          "/bin/sh",
          args=["-c", "sleep 1"],
          cols=80,
          rows=24,
        ),
      ) {
      Ok(h) => h
      Err(e) => fail(e)
    }
    assert_eq(host.resize(id, 100, 32), Ok(()))
    host.close_all()
    assert_eq(host.active_count(), 0)
  }
}
