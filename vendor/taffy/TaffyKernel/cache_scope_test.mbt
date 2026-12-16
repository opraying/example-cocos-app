///|
test "TaffyKernel LayoutCache packing and sorted binary search kernels" {
  let seen : FixedArray[Bool] = FixedArray::make(8, false)
  for i in [false, true] {
    for t in [false, true] {
      for b in [false, true] {
        let m = @TaffyKernel.cache_pack_mode(i, t, b)
        assert_true(m >= 0 && m < 8)
        assert_true(!seen[m])
        seen[m] = true
      }
    }
  }
  assert_true(
    @TaffyKernel.cache_pack_mode_injective_check(
      true, false, true, true, false, true,
    ),
  )
  for a in 1..<=3 {
    for b in 1..<=3 {
      for c in 1..<=3 {
        assert_true(@TaffyKernel.cache_axis_preorder_check(a, b, c))
      }
    }
  }
  for slot in 1..<8 {
    let ko = @TaffyKernel.cache_overflow_key_offset(slot)
    let vo = @TaffyKernel.cache_overflow_val_offset(slot)
    assert_true(ko >= 0 && ko + 1 < 14)
    assert_true(vo >= 0 && vo + 2 < 21)
  }
  for slot in 0..<8 {
    let sh = @TaffyKernel.cache_mode_shift(slot)
    assert_true(sh >= 0 && sh + 3 <= 24)
    let next = @TaffyKernel.cache_clock_advance(slot)
    assert_eq(next, (slot + 1) % 8)
  }
  let arr : ReadOnlyArray[Int32] = [2, 5, 8, 12, 19, 30]
  assert_true(@TaffyKernel.sorted_binary_search(arr, 2))
  assert_true(@TaffyKernel.sorted_binary_search(arr, 12))
  assert_true(@TaffyKernel.sorted_binary_search(arr, 30))
  assert_true(!@TaffyKernel.sorted_binary_search(arr, 1))
  assert_true(!@TaffyKernel.sorted_binary_search(arr, 13))
  assert_true(!@TaffyKernel.sorted_binary_search(arr, 31))
  let empty : ReadOnlyArray[Int32] = []
  assert_true(!@TaffyKernel.sorted_binary_search(empty, 0))
}
