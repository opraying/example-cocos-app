///|
test "PtyHost with MemoryPtyDriver write/read/resize/close" {
  let drv = @terminal.MemoryPtyDriver::new()
  let host = @terminal.PtyHost::new(drv)
  assert_eq(host.backend_name(), "memory-pty")
  let id = match
    host.open(@terminal.PtySpawnSpec::new("/bin/sh", cols=100, rows=30)) {
    Ok(h) => h
    Err(e) => fail(e)
  }
  assert_eq(host.active_count(), 1)
  assert_eq(host.write(id, b"echo hi\n"), Ok(8))
  assert_eq(host.read(id), b"echo hi\n")
  assert_eq(host.resize(id, 120, 40), Ok(()))
  assert_eq(host.close(id), true)
  assert_eq(host.active_count(), 0)
}
