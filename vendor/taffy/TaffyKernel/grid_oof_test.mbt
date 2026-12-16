///|
test "TaffyKernel grid OriginZero and OOF containing-block kernels" {
  assert_eq(@TaffyKernel.grid_clamp_oz_line(15000), 10000)
  assert_eq(@TaffyKernel.grid_clamp_oz_line(-15000), -10000)
  assert_eq(@TaffyKernel.grid_clamp_oz_line(42), 42)
  assert_true(@TaffyKernel.grid_clamp_oz_line_laws_check(-20000, 5))
  assert_eq(@TaffyKernel.grid_normalize_span(0), 1)
  assert_eq(@TaffyKernel.grid_normalize_span(-3), 1)
  assert_eq(@TaffyKernel.grid_normalize_span(4), 4)
  assert_eq(@TaffyKernel.grid_resolve_explicit_index(1, 3), 0)
  assert_eq(@TaffyKernel.grid_resolve_explicit_index(-1, 3), 3)
  assert_eq(@TaffyKernel.grid_resolve_line_pair(2, 2), { first: 2, last: 3, })
  assert_eq(@TaffyKernel.grid_resolve_line_pair(5, 2), { first: 2, last: 5, })
  assert_eq(@TaffyKernel.grid_resolve_line_span_forward(2, 0), {
    first: 2,
    last: 3,
  })
  assert_eq(@TaffyKernel.grid_resolve_line_span_backward(3, 5), {
    first: 2,
    last: 5,
  })
  for p in 0..<=4 {
    assert_true(@TaffyKernel.oof_cb_hierarchy_check(true, false, false, p))
    assert_true(@TaffyKernel.oof_cb_hierarchy_check(false, false, true, p))
    assert_true(@TaffyKernel.oof_cb_hierarchy_check(false, false, false, p))
  }
}
