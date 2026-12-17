///|
test "Wave8B1 hardening hdb1_starts_with_opaque_full_fill validates device dims, alpha, finiteness" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(0.0, 0.0, 32.0, 20.5, 0.2, 0.4, 0.6, a=1.0)
  let bytes = b.to_bytes()
  // ph = round(20.5 * 2.0) = 41.0; surf_h = 41.0 covered -> true, surf_h = 42.0 leaves row uncovered -> false
  assert_true(
    hdb1_starts_with_opaque_full_fill(bytes, 32.0, 20.5, 2.0, 64.0, 41.0),
  )
  assert_false(
    hdb1_starts_with_opaque_full_fill(bytes, 32.0, 20.5, 2.0, 64.0, 42.0),
  )

  // a = 0.999 must be false; a = 1.0 must be true
  let a999 = @UiCanvas.DrawBatchBuilder::new()
  a999.fill_rect(0.0, 0.0, 32.0, 20.0, 0.1, 0.2, 0.3, a=0.999)
  assert_false(
    hdb1_starts_with_opaque_full_fill(
      a999.to_bytes(),
      32.0,
      20.0,
      2.0,
      64.0,
      40.0,
    ),
  )
  let a10 = @UiCanvas.DrawBatchBuilder::new()
  a10.fill_rect(0.0, 0.0, 32.0, 20.0, 0.1, 0.2, 0.3, a=1.0)
  assert_true(
    hdb1_starts_with_opaque_full_fill(
      a10.to_bytes(),
      32.0,
      20.0,
      2.0,
      64.0,
      40.0,
    ),
  )

  // NaN / Inf RGB or scale must be false
  let nan_val = 0.0 / 0.0
  let inf_val = 1.0 / 0.0
  let bad_rgb = @UiCanvas.DrawBatchBuilder::new()
  bad_rgb.fill_rect(0.0, 0.0, 32.0, 20.0, nan_val, 0.2, 0.3, a=1.0)
  assert_false(
    hdb1_starts_with_opaque_full_fill(
      bad_rgb.to_bytes(),
      32.0,
      20.0,
      2.0,
      64.0,
      40.0,
    ),
  )
  let bad_b = @UiCanvas.DrawBatchBuilder::new()
  bad_b.fill_rect(0.0, 0.0, 32.0, 20.0, 0.1, 0.2, inf_val, a=1.0)
  assert_false(
    hdb1_starts_with_opaque_full_fill(
      bad_b.to_bytes(),
      32.0,
      20.0,
      2.0,
      64.0,
      40.0,
    ),
  )
  assert_false(
    hdb1_starts_with_opaque_full_fill(
      a10.to_bytes(),
      32.0,
      20.0,
      nan_val,
      64.0,
      40.0,
    ),
  )
  assert_false(
    hdb1_starts_with_opaque_full_fill(
      a10.to_bytes(),
      32.0,
      20.0,
      inf_val,
      64.0,
      40.0,
    ),
  )
}
