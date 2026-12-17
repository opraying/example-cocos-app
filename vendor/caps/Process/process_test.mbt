///|
test "ProcessHost allowlist, 8MiB truncation, and isolation handle lifecycle" {
  let drv = @process.MemoryProcessDriver::new()
  drv.set_output("echo", {
    exit_code: 0,
    stdout: b"0123456789",
    stderr: b"",
    truncated: false,
  })
  let host = @process.ProcessHost::new(drv, allowlist=["echo"])

  let denied = host.run(@process.ProcessSpec::new("rm"))
  assert_true(denied is Err(_))

  let capped = host.run(@process.ProcessSpec::new("echo", max_output_bytes=4))
  match capped {
    Ok(out) => {
      assert_eq(out.stdout, b"0123")
      assert_eq(out.truncated, true)
    }
    Err(e) => fail(e)
  }

  let spawned = host.spawn(
    @process.ProcessSpec::new(
      "echo",
      isolation=@process.ProcessIsolation::JobObject,
    ),
  )
  match spawned {
    Ok(h) => {
      assert_eq(h.isolation(), @process.ProcessIsolation::JobObject)
      assert_eq(h.read_stdout(5), b"01234")
      assert_eq(h.kill_tree(), true)
      assert_eq(h.try_wait(), Some(-9))
    }
    Err(e) => fail(e)
  }
}
