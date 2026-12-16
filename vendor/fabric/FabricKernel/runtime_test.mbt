///|
test "FabricKernel runtime phase stack began/end conservation" {
  let begun = @FabricKernel.runtime_phase_after_begin(0, 0, 16)
  assert_eq(begun.tracked, 1)
  assert_eq(begun.overflow, 0)
  assert_eq(begun.credit_top, 0)
  // Tracked-to-overflow transition credits the tracked top exactly once.
  let at_capacity = @FabricKernel.runtime_phase_after_begin(16, 0, 16)
  assert_eq(at_capacity.tracked, 16)
  assert_eq(at_capacity.overflow, 1)
  assert_eq(at_capacity.credit_top, 1)
  // Nesting further while overflow is open never re-credits the top.
  let deeper = @FabricKernel.runtime_phase_after_begin(16, 1, 16)
  assert_eq(deeper.overflow, 2)
  assert_eq(deeper.credit_top, 0)
  // Closing overflow resumes the tracked top without shrinking it.
  let resumed = @FabricKernel.runtime_phase_after_end(16, 2, 16)
  assert_eq(resumed.tracked, 16)
  assert_eq(resumed.overflow, 1)
  assert_eq(resumed.resume_top, 1)
  // Closing an empty stack is a no-op.
  let empty = @FabricKernel.runtime_phase_after_end(0, 0, 16)
  assert_eq(empty.tracked + empty.overflow, 0)
  assert_true(@FabricKernel.runtime_phase_roundtrip_check(3, 0, 16))
  assert_true(@FabricKernel.runtime_phase_roundtrip_check(16, 2, 16))
  assert_true(@FabricKernel.runtime_phase_roundtrip_check(16, 0, 16))
}

///|
test "FabricKernel runtime budget, ready gate, pool, hover, window, and counter kernels" {
  assert_eq(@FabricKernel.runtime_steps_remaining(0, 5), -1)
  assert_eq(@FabricKernel.runtime_steps_remaining(4, 1), 3)
  assert_eq(@FabricKernel.runtime_steps_remaining(4, 9), 0)
  assert_eq(@FabricKernel.runtime_clamp_nonneg_i64(-7L), 0L)
  assert_eq(@FabricKernel.runtime_clamp_nonneg_i64(7L), 7L)
  assert_eq(@FabricKernel.runtime_clamp_cap_i32(-2), 0)
  assert_eq(@FabricKernel.runtime_counter_bump(10L, 0L), 10L)
  assert_eq(@FabricKernel.runtime_counter_bump(10L, 5L), 15L)

  let pending_ready = @FabricKernel.runtime_ready_step(0, true)
  assert_eq(pending_ready.phase, 1)
  assert_eq(pending_ready.visibility, 2)
  let timed_out_ready = @FabricKernel.runtime_ready_step(2, true)
  assert_eq(timed_out_ready.phase, 1)
  assert_eq(timed_out_ready.visibility, 0)
  let ready_held = @FabricKernel.runtime_ready_step(1, false)
  assert_eq(ready_held.phase, 0)
  assert_eq(ready_held.visibility, 1)
  assert_true(@FabricKernel.runtime_ready_latch_check(0))
  assert_true(@FabricKernel.runtime_ready_latch_check(2))
  assert_true(@FabricKernel.runtime_register_accepts(false))
  assert_false(@FabricKernel.runtime_register_accepts(true))

  let grown = @FabricKernel.runtime_pool_recycle(1, 3, false)
  assert_eq(grown.len, 2)
  assert_eq(grown.accepted, 1)
  let full = @FabricKernel.runtime_pool_recycle(3, 3, false)
  assert_eq(full.len, 3)
  assert_eq(full.evicted, 1)
  let zero_cap = @FabricKernel.runtime_pool_recycle(0, 0, false)
  assert_eq(zero_cap.evicted, 1)
  let dup = @FabricKernel.runtime_pool_recycle(2, 3, true)
  assert_eq(dup.len, 2)
  assert_eq(dup.evicted, 0)

  assert_eq(@FabricKernel.runtime_hover_event(true, false), 1)
  assert_eq(@FabricKernel.runtime_hover_event(false, true), 2)
  assert_eq(@FabricKernel.runtime_hover_event(true, true), 0)
  assert_eq(@FabricKernel.runtime_hover_event(false, false), 0)

  let clamped = @FabricKernel.runtime_window_clamp(-3, 99, 10)
  assert_eq(clamped.start, 0)
  assert_eq(clamped.end, 10)
  let inverted = @FabricKernel.runtime_window_clamp(8, 2, 10)
  assert_eq(inverted.start, 8)
  assert_eq(inverted.end, 8)
}
