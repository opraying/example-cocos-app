///|
test "TaffyKernel relayout boundary standing, escaping-OOF, and backoff kernels" {
  // Escaping OOF MUST NEVER stand, even when exact_equal and clips_both are true!
  assert_true(
    !@TaffyKernel.boundary_output_stands(
      true, true, true, false, true, true, true,
    ),
  )
  // Baseline change when an ancestor aligns by baseline MUST NOT stand!
  assert_true(
    !@TaffyKernel.boundary_output_stands(
      false, true, true, true, false, true, false,
    ),
  )
  // Baseline change when NO ancestor aligns by baseline still keeps clipped fast path!
  assert_true(
    @TaffyKernel.boundary_output_stands(
      false, true, true, false, false, true, false,
    ),
  )
  // Margin change under overflow: clip MUST NOT stand!
  assert_true(
    !@TaffyKernel.boundary_output_stands(
      false, true, true, false, true, false, false,
    ),
  )
  // Clipped overflow-only change with same size/baseline/margins and no escaping OOF stands.
  assert_true(
    @TaffyKernel.boundary_output_stands(
      false, true, true, true, true, true, false,
    ),
  )
  // Unclipped overflow change does NOT stand.
  assert_true(
    !@TaffyKernel.boundary_output_stands(
      false, false, true, false, true, true, false,
    ),
  )
  // Backoff countdown terminates in exactly 3 ticks and saturates at 0.
  let s1 = @TaffyKernel.boundary_backoff_consume(3)
  assert_eq(s1, { first: 2, last: 1, })
  let s2 = @TaffyKernel.boundary_backoff_consume(s1.first)
  assert_eq(s2, { first: 1, last: 1, })
  let s3 = @TaffyKernel.boundary_backoff_consume(s2.first)
  assert_eq(s3, { first: 0, last: 1, })
  let s4 = @TaffyKernel.boundary_backoff_consume(s3.first)
  assert_eq(s4, { first: 0, last: 0, })
  // Dirty walk stop decision.
  assert_true(!@TaffyKernel.dirty_walk_should_stop(true, true, true, false))
  assert_true(!@TaffyKernel.dirty_walk_should_stop(false, false, false, false))
  assert_true(!@TaffyKernel.dirty_walk_should_stop(false, false, true, true))
  assert_true(@TaffyKernel.dirty_walk_should_stop(false, false, true, false))
}
