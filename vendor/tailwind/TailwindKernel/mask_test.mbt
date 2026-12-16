///|
test "TailwindKernel variant mask algebra and merge laws" {
  assert_eq(@TailwindKernel.state_bit(0), 1)
  assert_eq(@TailwindKernel.state_bit(1), 2)
  assert_eq(@TailwindKernel.state_bit(9), 512)
  assert_eq(@TailwindKernel.state_bit(20), 1048576)
  assert_eq(@TailwindKernel.pos_bit(0), 1)
  assert_eq(@TailwindKernel.pos_bit(4), 16)
  assert_true(@TailwindKernel.state_bit_order_check(0, 20))
  assert_true(@TailwindKernel.state_bit_order_check(3, 4))
  assert_true(@TailwindKernel.pos_bit_order_check(0, 4))
  assert_eq(@TailwindKernel.mask_add_bit(0, 1), 2)
  assert_eq(@TailwindKernel.mask_add_bit(2, 1), 2)
  assert_eq(@TailwindKernel.mask_add_bit(2, 0), 3)
  assert_true(@TailwindKernel.mask_add_bit_idempotent_check(0, 5))
  assert_true(@TailwindKernel.mask_add_bit_idempotent_check(42, 3))
  assert_true(@TailwindKernel.mask_add_bit_monotone_check(0, 20))
  assert_true(@TailwindKernel.mask_add_bit_monotone_check(42, 3))
  assert_true(@TailwindKernel.mask_two_bits_disjoint_check(0, 20))
  assert_true(@TailwindKernel.mask_two_bits_disjoint_check(4, 11))
  assert_eq(
    @TailwindKernel.mask_add_bit(@TailwindKernel.mask_add_bit(0, 1), 20),
    @TailwindKernel.mask_add_bit(@TailwindKernel.mask_add_bit(0, 20), 1),
  )
  assert_true(@TailwindKernel.merge_blocked(true, false))
  assert_eq(@TailwindKernel.merge_blocked(true, true), false)
  assert_eq(@TailwindKernel.merge_blocked(false, false), false)
  assert_eq(@TailwindKernel.merge_value(10, 20, true), 20)
  assert_eq(@TailwindKernel.merge_value(10, 20, false), 10)
  assert_true(@TailwindKernel.merge_laws_check(10, 20, 30, true, true, false))
  assert_true(@TailwindKernel.merge_laws_check(10, 20, 30, false, false, true))
}
