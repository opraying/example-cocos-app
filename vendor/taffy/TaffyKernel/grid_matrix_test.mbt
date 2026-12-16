///|
test "TaffyKernel grid matrix, table slot, sticky travel, and flex boundary kernels" {
  assert_eq(@TaffyKernel.grid_track_total(2, 3, 4), 9)
  assert_eq(@TaffyKernel.grid_oz_to_matrix_index(-2, 2), 0)
  assert_eq(@TaffyKernel.grid_oz_to_matrix_index(5, 2), 7)
  assert_true(@TaffyKernel.grid_matrix_index_in_bounds_check(-2, 2, 3, 4))
  assert_true(@TaffyKernel.grid_matrix_index_in_bounds_check(6, 2, 3, 4))
  assert_true(@TaffyKernel.grid_expand_negative_preserves_check(-1, 1, 3, 3, 2))
  assert_eq(@TaffyKernel.matrix_flat_index(2, 1, 4), 9)
  assert_eq(@TaffyKernel.matrix_flat_index(0, 0, 4), 0)
  assert_true(@TaffyKernel.matrix_flat_index_row_order_check(1, 3, 2, 4))
  assert_eq(@TaffyKernel.grid_clamp_oz_span_range(-5, 5), {
    first: -5,
    last: 5,
  })
  assert_eq(@TaffyKernel.grid_clamp_oz_span_range(9990, 10020), {
    first: 9970,
    last: 10000,
  })
  assert_eq(@TaffyKernel.grid_clamp_oz_span_range(-10020, -9990), {
    first: -10000,
    last: -9970,
  })
  assert_eq(@TaffyKernel.table_slot_key(1L, 2L), 4294967298L)
  assert_eq(@TaffyKernel.table_slot_key(0L, 4096L), 4096L)
  assert_true(
    @TaffyKernel.table_slot_key(1L, 0L) !=
    @TaffyKernel.table_slot_key(0L, 4096L),
  )
  assert_true(@TaffyKernel.table_slot_key_injective_check(2L, 7L, 2L, 7L))
  assert_eq(@TaffyKernel.sticky_travel_int(40, 200, 20), 140)
  assert_eq(@TaffyKernel.sticky_travel_int(40, 50, 20), 0)
  assert_true(
    @TaffyKernel.flex_boundary_eligible(
      true, false, true, true, true, true, true, true, false, false, true, true,
    ),
  )
  assert_false(
    @TaffyKernel.flex_boundary_eligible(
      true, false, true, true, true, false, true, true, false, false, true, true,
    ),
  )
  assert_false(
    @TaffyKernel.flex_boundary_eligible(
      true, false, true, true, true, true, true, true, false, false, false, true,
    ),
  )
  assert_false(
    @TaffyKernel.flex_boundary_eligible(
      true, false, true, true, true, true, true, true, false, false, true, false,
    ),
  )
}
