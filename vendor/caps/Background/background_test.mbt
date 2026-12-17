///|
test "BackgroundHost short tasks and RAII with_short_task" {
  let drv = @background.MemoryBackgroundDriver::new()
  let host = @background.BackgroundHost::new(drv)
  assert_true(host.is_supported())

  assert_true(host.begin_short_task("   ") is Err(_))

  let token = match host.begin_short_task("flush-db") {
    Ok(t) => t
    Err(msg) => fail(msg)
  }
  assert_eq(drv.active_short_task_count(), 1)
  assert_eq(drv.short_task_name(token), Some("flush-db"))
  assert_true(host.end_short_task(token))
  assert_false(host.end_short_task(token))
  assert_eq(drv.active_short_task_count(), 0)

  let res = host.with_short_task("sync-batch", fn() raise {
    assert_eq(drv.active_short_task_count(), 1)
    42
  })
  assert_eq(res, Ok(42))
  assert_eq(drv.active_short_task_count(), 0)

  let raised = try {
    let _ : Result[Int32, String] = host.with_short_task("failing-batch", fn() raise {
      assert_eq(drv.active_short_task_count(), 1)
      fail("boom")
    })
    false
  } catch {
    _ => true
  }
  assert_true(raised)
  assert_eq(drv.active_short_task_count(), 0)
}

///|
test "BackgroundHost foreground task lifecycle and progress clamping" {
  let drv = @background.MemoryBackgroundDriver::new()
  let host = @background.BackgroundHost::new_dyn(drv)

  let spec = @background.ForegroundTaskSpec::new(
    "sync-1",
    "Syncing library",
    "Uploading media",
    @background.ForegroundServiceKind::DataSync,
    progress=Some(0.25),
  )
  assert_eq(host.start_foreground_task(spec), Ok(()))
  assert_eq(drv.active_foreground_count(), 1)
  assert_eq(drv.foreground_task("sync-1"), Some(spec))

  assert_true(host.update_foreground_progress("sync-1", Some(1.4)))
  assert_eq(
    drv.foreground_task("sync-1").map(fn(s) { s.progress }),
    Some(Some(1.0)),
  )
  assert_true(host.update_foreground_progress("sync-1", None))
  assert_eq(drv.foreground_task("sync-1").map(fn(s) { s.progress }), Some(None))
  assert_false(host.update_foreground_progress("missing", Some(0.5)))

  assert_true(host.stop_foreground_task("sync-1"))
  assert_false(host.stop_foreground_task("sync-1"))
  assert_eq(drv.active_foreground_count(), 0)
}

///|
test "BackgroundHost periodic tasks and unsupported host" {
  let drv = @background.MemoryBackgroundDriver::new()
  let host = @background.BackgroundHost::new(drv)

  assert_true(
    host.schedule_periodic(
      @background.PeriodicTaskSpec::new("bad-interval", 0L),
    )
    is Err(_),
  )
  let spec = @background.PeriodicTaskSpec::new(
    "nightly-backup",
    3600L,
    requires_network=true,
    requires_charging=true,
  )
  assert_eq(host.schedule_periodic(spec), Ok(()))
  assert_eq(drv.scheduled_periodic_count(), 1)
  assert_eq(drv.periodic_task("nightly-backup"), Some(spec))
  assert_true(host.cancel_periodic("nightly-backup"))
  assert_false(host.cancel_periodic("nightly-backup"))
  assert_eq(drv.scheduled_periodic_count(), 0)

  let unsupported = @background.BackgroundHost::new(
    @background.MemoryBackgroundDriver::new(supported=false),
  )
  assert_false(unsupported.is_supported())
  assert_true(unsupported.begin_short_task("t") is Err(_))
  assert_true(
    unsupported.start_foreground_task(
      @background.ForegroundTaskSpec::new(
        "fg",
        "Title",
        "Body",
        @background.ForegroundServiceKind::MediaPlayback,
      ),
    )
    is Err(_),
  )
  assert_true(unsupported.schedule_periodic(spec) is Err(_))
}
