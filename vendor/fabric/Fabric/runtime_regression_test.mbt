///|
test "FramePhaseTracker overflow nesting never double-counts tracked time" {
  let tracker = @Fabric.FramePhaseTracker::new()
  tracker.begin_frame(0L)
  tracker.begin_phase(@Fabric.FramePhase::Input, 0L)
  // Fill the 16-slot tracked stack (one phase every 10us).
  for i in 1..<16 {
    tracker.begin_phase(@Fabric.FramePhase::Layout, i.to_int64() * 10L)
  }
  assert_eq(tracker.depth(), 16)
  // Two overflow phases beyond tracked capacity: 160..200us.
  tracker.begin_phase(@Fabric.FramePhase::Style, 160L)
  tracker.begin_phase(@Fabric.FramePhase::Commit, 170L)
  assert_eq(tracker.depth(), 18)
  tracker.end_phase(180L)
  tracker.end_phase(200L)
  assert_eq(tracker.depth(), 16)
  tracker.end_phase(210L)
  let sample = tracker.finish_frame(220L)
  // Wall clock is 220us; the 40us spent in untracked overflow phases must
  // remain unattributed (`other_us`), not be credited to the tracked top.
  assert_eq(sample.other_us(), 40L)
  assert_eq(sample.total_us, 220L)
}

///|
test "ReadyGateTracker duplicate pending registration preserves original timer" {
  let gates = @Fabric.ReadyGateTracker::new()
  assert_true(gates.register(1, now_ms=100.0, timeout_ms=500.0))
  // Re-registering an already-pending gate is not newly holding and must
  // not restart its timeout clock.
  assert_false(gates.register(1, now_ms=400.0, timeout_ms=500.0))
  assert_eq(gates.tick(600.0), [1])
  assert_false(gates.is_holding(1))
}

///|
test "ReadyGateTracker set_ready on timed-out gate reports no visibility change" {
  let gates = @Fabric.ReadyGateTracker::new()
  assert_true(gates.register(2, now_ms=100.0, timeout_ms=200.0))
  assert_eq(gates.tick(300.0), [2])
  // Already revealed via timeout: an explicit ready signal is not a
  // second reveal transition.
  assert_eq(gates.set_ready(2, true, now_ms=310.0), None)
  assert_false(gates.is_holding(2))
}

///|
test "HoverTracker deduplicates repeated ids in the hit chain" {
  let tracker = @Fabric.HoverTracker::new()
  let events = tracker.move_over([1, 2, 2, 3, 1])
  assert_eq(tracker.over(), [1, 2, 3])
  assert_eq(events.length(), 3)
  assert_eq(events[0].id, 1)
  assert_eq(events[1].id, 2)
  assert_eq(events[2].id, 3)
  // Leaving the whole chain emits exactly one leave per id.
  let leaves = tracker.move_over([])
  assert_eq(leaves.length(), 3)
}
