///|
test "TaffyKernel virtual math kernels match proved specifications" {
  for s in 0..<4 {
    let opp = @TaffyKernel.overlay_side_opposite_code(s)
    assert_true(opp != s)
    assert_eq(@TaffyKernel.overlay_side_opposite_code(opp), s)
    assert_eq(
      @TaffyKernel.overlay_side_is_horizontal_code(opp),
      @TaffyKernel.overlay_side_is_horizontal_code(s),
    )
  }
  assert_eq(@TaffyKernel.list_row_count(0, 3), 0)
  assert_eq(@TaffyKernel.list_row_count(7, 3), 3)
  assert_eq(@TaffyKernel.list_row_of(5, 3), 1)
  assert_eq(@TaffyKernel.list_col_of(5, 3), 2)
  assert_eq(@TaffyKernel.list_window_item_bounds(1, 2, 7, 3), {
    first: 3,
    last: 6,
  })
  assert_eq(@TaffyKernel.fenwick_clamp_index(-5, 10), 0)
  assert_eq(@TaffyKernel.fenwick_clamp_index(12, 10), 10)
  let sizes : ReadOnlyArray[Int32] = [10, 20, 0, 15]
  let ps : ReadOnlyArray[Int32] = [0, 10, 30, 30, 45]
  assert_eq(@TaffyKernel.fenwick_lower_bound_int(sizes, ps, 0), 0)
  assert_eq(@TaffyKernel.fenwick_lower_bound_int(sizes, ps, 9), 0)
  assert_eq(@TaffyKernel.fenwick_lower_bound_int(sizes, ps, 10), 1)
  assert_eq(@TaffyKernel.fenwick_lower_bound_int(sizes, ps, 29), 1)
  assert_eq(@TaffyKernel.fenwick_lower_bound_int(sizes, ps, 30), 3)
  assert_eq(@TaffyKernel.fenwick_lower_bound_int(sizes, ps, 45), 4)
}
