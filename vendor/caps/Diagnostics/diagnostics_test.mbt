///|
/// Unit tests for `opraying/caps/Diagnostics` (`native+js`, 0 C stubs).

///|
test "ExitReasonKind wire_name round-trip covers all variants" {
  let kinds : Array[@diagnostics.ExitReasonKind] = [
    Normal,
    Anr,
    LowMemory,
    NativeCrash,
    JavaCrash,
    ExcessiveResourceUsage,
    UserRequested,
    SystemUpdate,
    Watchdog,
    Other("freezer"),
    Other(""),
  ]
  for k in kinds {
    assert_eq(@diagnostics.ExitReasonKind::from_wire_name(k.wire_name()), k)
  }
  assert_eq(
    @diagnostics.ExitReasonKind::from_wire_name("custom_vendor_code"),
    @diagnostics.ExitReasonKind::Other("custom_vendor_code"),
  )
}

///|
test "ProcessExitReport and HangReport JSON round-trip" {
  let exit_rep = @diagnostics.ProcessExitReport::new(
    kind=@diagnostics.ExitReasonKind::Anr,
    timestamp_ms=1733220000123L,
    process_name="app.example.demo",
    importance=100,
    pss_kb=81920L,
    rss_kb=131072L,
    description="Input dispatching timed out",
    trace_excerpt=Some(
      "main tid=1 Blocked\n  at android.os.MessageQueue.nativePollOnce",
    ),
  )
  let exit_parsed = @diagnostics.ProcessExitReport::from_json(
    @json.parse(exit_rep.to_json_string()),
  )
  assert_eq(exit_parsed, Ok(exit_rep))

  let hang_rep = @diagnostics.HangReport::new(
    duration_ms=2450L,
    thread_name="main",
    stack_summary="FrameLayout.onMeasure -> layout_pass",
    timestamp_ms=1733220005000L,
  )
  let hang_parsed = @diagnostics.HangReport::from_json(
    @json.parse(hang_rep.to_json_string()),
  )
  assert_eq(hang_parsed, Ok(hang_rep))
}

///|
test "MemoryDiagnosticsDriver and DiagnosticsHost typed queries and clear" {
  let drv = @diagnostics.MemoryDiagnosticsDriver::new()
  let host = @diagnostics.DiagnosticsHost::new(drv)
  assert_eq(host.last_exit_report(), None)
  assert_eq(host.recent_exit_reports(), [])
  assert_eq(host.recent_hang_reports(), [])

  let r1 = @diagnostics.ProcessExitReport::new(
    kind=@diagnostics.ExitReasonKind::LowMemory,
    timestamp_ms=1000L,
    process_name="app.example.demo",
    importance=300,
    pss_kb=200000L,
    rss_kb=260000L,
    description="lmkd kill",
  )
  let r2 = @diagnostics.ProcessExitReport::new(
    kind=@diagnostics.ExitReasonKind::NativeCrash,
    timestamp_ms=2000L,
    process_name="app.example.demo",
    importance=100,
    pss_kb=90000L,
    rss_kb=110000L,
    description="SIGSEGV",
    trace_excerpt=Some("pc 0x1234 libapp.so"),
  )
  drv.record_exit_report(r1)
  drv.record_exit_report(r2)
  assert_eq(drv.exit_report_count(), 2)
  assert_eq(host.last_exit_report(), Some(r2))
  assert_eq(host.recent_exit_reports(limit=1), [r2])
  assert_eq(host.recent_exit_reports(limit=10), [r2, r1])
  assert_eq(host.recent_exit_reports(limit=0), [])

  let h1 = @diagnostics.HangReport::new(
    duration_ms=800L,
    thread_name="main",
    stack_summary="frame_a",
    timestamp_ms=1500L,
  )
  let h2 = @diagnostics.HangReport::new(
    duration_ms=1600L,
    thread_name="render",
    stack_summary="frame_b",
    timestamp_ms=2500L,
  )
  drv.record_hang_report(h1)
  drv.record_hang_report(h2)
  assert_eq(drv.hang_report_count(), 2)
  assert_eq(host.recent_hang_reports(limit=1), [h2])
  assert_eq(host.recent_hang_reports(limit=5), [h2, h1])
  assert_eq(host.recent_hang_reports(limit=-1), [])

  host.clear_reports()
  assert_eq(drv.exit_report_count(), 0)
  assert_eq(drv.hang_report_count(), 0)
  assert_eq(host.last_exit_report(), None)
  assert_eq(host.recent_hang_reports(), [])
}

///|
test "DiagnosticsHost JSON-RPC dispatch_op handles all ops and errors" {
  let drv = @diagnostics.MemoryDiagnosticsDriver::new()
  let host = @diagnostics.DiagnosticsHost::new_dyn(drv)

  // Empty last_exit_report returns ok:true, report:null.
  let empty_resp = @json.parse(
    host.dispatch_op("{\"op\":\"last_exit_report\"}"),
  )
  match empty_resp {
    Object(m) => {
      assert_eq(m.get("ok"), Some(Json::boolean(true)))
      assert_eq(m.get("report"), Some(Json::null()))
    }
    _ => fail("expected JSON object")
  }

  let r_anr = @diagnostics.ProcessExitReport::new(
    kind=@diagnostics.ExitReasonKind::Anr,
    timestamp_ms=9999L,
    process_name="app.example.demo",
    importance=100,
    pss_kb=50000L,
    rss_kb=65000L,
    description="Broadcast timeout",
  )
  let h_main = @diagnostics.HangReport::new(
    duration_ms=3200L,
    thread_name="main",
    stack_summary="sqlite_lock",
    timestamp_ms=9998L,
  )
  drv.record_exit_report(r_anr)
  drv.record_hang_report(h_main)

  // last_exit_report returns encoded ProcessExitReport.
  let last_resp = @json.parse(host.dispatch_op("{\"op\":\"last_exit_report\"}"))
  match last_resp {
    Object(m) => {
      assert_eq(m.get("ok"), Some(Json::boolean(true)))
      match m.get("report") {
        Some(rep_json) =>
          assert_eq(
            @diagnostics.ProcessExitReport::from_json(rep_json),
            Ok(r_anr),
          )
        None => fail("missing report field")
      }
    }
    _ => fail("expected JSON object")
  }

  // recent_exit_reports with limit.
  let exits_resp = @json.parse(
    host.dispatch_op("{\"op\":\"recent_exit_reports\",\"limit\":5}"),
  )
  match exits_resp {
    Object(m) => {
      assert_eq(m.get("ok"), Some(Json::boolean(true)))
      match m.get("reports") {
        Some(Array(items)) => assert_eq(items.length(), 1)
        _ => fail("expected reports array")
      }
    }
    _ => fail("expected JSON object")
  }

  // recent_hang_reports with camelCase alias.
  let hangs_resp = @json.parse(
    host.dispatch_op("{\"op\":\"recentHangReports\",\"limit\":2}"),
  )
  match hangs_resp {
    Object(m) => {
      assert_eq(m.get("ok"), Some(Json::boolean(true)))
      match m.get("reports") {
        Some(Array(items)) => {
          assert_eq(items.length(), 1)
          assert_eq(@diagnostics.HangReport::from_json(items[0]), Ok(h_main))
        }
        _ => fail("expected reports array")
      }
    }
    _ => fail("expected JSON object")
  }

  // clear_reports empties stored reports.
  let clr_resp = @json.parse(host.dispatch_op("{\"op\":\"clear_reports\"}"))
  match clr_resp {
    Object(m) => assert_eq(m.get("ok"), Some(Json::boolean(true)))
    _ => fail("expected JSON object")
  }
  assert_eq(host.last_exit_report(), None)
  assert_eq(host.recent_hang_reports(), [])

  // Error handling: invalid JSON, unknown op, invalid limit type.
  for
    bad in [
      "{broken", "[]", "{\"op\":\"nope\"}", "{\"op\":\"recent_exit_reports\",\"limit\":\"bad\"}",
    ] {
    let err_resp = @json.parse(host.dispatch_op(bad))
    match err_resp {
      Object(m) => assert_eq(m.get("ok"), Some(Json::boolean(false)))
      _ => fail("expected error JSON object")
    }
  }
}
