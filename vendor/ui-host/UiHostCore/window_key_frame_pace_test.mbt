///|
test "WindowKey bit-packing and WindowSlotTable stale-event rejection across slot reuse" {
  let inv = @UiHostCore.WindowKey::invalid()
  assert_false(inv.is_valid())
  assert_eq(inv.wid(), 0U)
  assert_eq(inv.gen(), 0U)

  let packed = @UiHostCore.WindowKey::make(7U, 42U)
  assert_true(packed.is_valid())
  assert_eq(packed.wid(), 7U)
  assert_eq(packed.gen(), 42U)
  assert_eq(@UiHostCore.WindowKey::from_raw(packed.raw()), packed)

  let table = @UiHostCore.WindowSlotTable::new()
  let k1 = table.alloc()
  let k2 = table.alloc()
  assert_eq(k1.wid(), 0U)
  assert_eq(k1.gen(), 1U)
  assert_eq(k2.wid(), 1U)
  assert_eq(k2.gen(), 1U)
  assert_eq(table.live_count(), 2)
  assert_true(table.gate_event(k1))
  assert_true(table.gate_event(k2))

  // Close k1 -> k1 becomes stale immediately and slot 0 is reused with gen=2
  assert_true(table.close(k1))
  assert_false(table.close(k1))
  assert_false(table.is_live(k1))
  assert_false(table.gate_event(k1))
  assert_eq(table.rejected_count(), 1L)

  let k3 = table.alloc()
  assert_eq(k3.wid(), 0U)
  assert_true(k3.gen() > k1.gen())
  assert_true(table.is_live(k3))
  assert_false(table.is_live(k1))
  assert_false(table.gate_event(k1))
  assert_true(table.gate_event(k3))
  assert_true(table.gate_event(k2))
  assert_eq(table.rejected_count(), 2L)
  assert_eq(table.live_count(), 2)
}

///|
test "FramePace integer divisor, tick-quantized wake delay, and FrameLateGate chain-break" {
  assert_eq(@UiHostCore.frame_pace_every(120, 120), 1)
  assert_eq(@UiHostCore.frame_pace_every(120, 60), 2)
  assert_eq(@UiHostCore.frame_pace_every(120, 30), 4)
  assert_eq(@UiHostCore.frame_pace_every(120, 24), 5)
  assert_eq(@UiHostCore.frame_pace_every(60, 30), 2)
  assert_eq(@UiHostCore.frame_pace_every(60, 90), 1)
  assert_eq(@UiHostCore.frame_pace_every(0, 60), 1)

  assert_eq(@UiHostCore.frame_pace_wake_delay_ms(0.0, top_hz=60), 0.0)
  let d1 = @UiHostCore.frame_pace_wake_delay_ms(10.0, top_hz=60)
  assert_true((d1 - 1000.0 / 60.0).abs() < 1.0e-6)
  let d2 = @UiHostCore.frame_pace_wake_delay_ms(20.0, top_hz=60)
  assert_true((d2 - 2000.0 / 60.0).abs() < 1.0e-6)
  let d3 = @UiHostCore.frame_pace_wake_delay_ms(10.0, top_hz=120, req_hz=60)
  assert_true((d3 - 1000.0 / 60.0).abs() < 1.0e-6)

  let pacer = @UiHostCore.FramePace::new(top_hz=120, req_hz=30)
  assert_eq(pacer.every(), 4)
  let fired : Array[Int32] = []
  for tick in 0..<9 {
    if pacer.on_vsync(tick.to_double() * 8.3333333) {
      fired.push(tick)
    }
  }
  assert_eq(fired, [0, 4, 8])
  assert_true(pacer.last_step_ms() is Some(_))

  let gate = @UiHostCore.FrameLateGate::new()
  assert_false(gate.is_running())
  let tok1 = gate.request_next().unwrap()
  assert_true(gate.is_running())
  assert_true(gate.is_scheduled())
  // Coalesced while in flight
  assert_true(gate.request_next() is None)

  // Step returning true keeps chain alive for next request
  assert_true(gate.on_frame(tok1, fn() { true }))
  let tok2 = gate.request_next().unwrap()
  // Step returning false breaks the chain and increments generation
  assert_false(gate.on_frame(tok2, fn() { false }))
  assert_false(gate.is_running())
  assert_false(gate.is_scheduled())
  assert_eq(gate.broken_count(), 1L)

  // Stale callback arriving after chain-break is rejected without invoking closure
  let mut stale_ran = false
  assert_false(
    gate.on_frame(tok2, fn() {
      stale_ran = true
      true
    }),
  )
  assert_false(stale_ran)
  assert_eq(gate.late_rejected_count(), 1L)
}

///|
test "FrameLateGate keeps a frame requested from inside the step" {
  let gate = @UiHostCore.FrameLateGate::new()
  let tok1 = gate.request_next().unwrap()
  // The step reports no more work, but something it ran (a flush arming a
  // transition) requested the next frame re-entrantly.
  let mut inner : UInt32? = None
  assert_false(
    gate.on_frame(tok1, fn() {
      inner = gate.request_next()
      false
    }),
  )
  assert_true(inner is Some(_))
  assert_true(gate.is_running())
  assert_true(gate.is_scheduled())
  assert_eq(gate.broken_count(), 0L)
  // That frame runs, and once it is done the gate is idle and restartable.
  let mut ran = false
  assert_false(
    gate.on_frame(inner.unwrap(), fn() {
      ran = true
      false
    }),
  )
  assert_true(ran)
  assert_false(gate.is_scheduled())
  assert_true(gate.request_next() is Some(_))
}
