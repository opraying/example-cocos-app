///|
test "TaffyKernel 1/64-px cumulative rounding zero-seam and text-ceiling kernels" {
  // Half-up boundary at +/- 32/64 px
  assert_eq(@TaffyKernel.snap_pixel64(31), 0)
  assert_eq(@TaffyKernel.snap_pixel64(32), 1)
  assert_eq(@TaffyKernel.snap_pixel64(-32), 0)
  assert_eq(@TaffyKernel.snap_pixel64(-33), -1)
  // Zero-seam telescoping + monotonicity
  assert_true(@TaffyKernel.rounding_zero_seam_and_monotone_check(-100, 17, 255))
  assert_true(@TaffyKernel.rounding_zero_seam_and_monotone_check(0, 32, 96))
  // Idempotence & shift-invariance
  assert_true(@TaffyKernel.rounding_idempotence_and_shift_check(19, 7))
  assert_true(@TaffyKernel.rounding_idempotence_and_shift_check(-45, -3))
  // same_snap soundness
  assert_eq(@TaffyKernel.frac64_int(-13), 51)
  assert_eq(@TaffyKernel.frac64_int(51), 51)
  assert_true(@TaffyKernel.same_snap_soundness_check(-13, 51, 100))
  // Text-ceiling never clips
  assert_eq(@TaffyKernel.text_span64(0, 64), 1)
  assert_eq(@TaffyKernel.text_span64(1, 64), 2)
  assert_eq(@TaffyKernel.text_span64(-1, 64), 2)
}
