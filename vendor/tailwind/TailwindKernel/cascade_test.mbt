///|
test "TailwindKernel breakpoint, container, and rank cascade ordering" {
  assert_eq(@TailwindKernel.breakpoint_milli(0), 0)
  assert_eq(@TailwindKernel.breakpoint_milli(1), 640000)
  assert_eq(@TailwindKernel.breakpoint_milli(2), 768000)
  assert_eq(@TailwindKernel.breakpoint_milli(3), 1024000)
  assert_eq(@TailwindKernel.breakpoint_milli(4), 1280000)
  assert_eq(@TailwindKernel.breakpoint_milli(5), 1536000)
  assert_true(@TailwindKernel.breakpoint_order_check(1, 5))
  assert_true(@TailwindKernel.breakpoint_order_check(2, 3))
  assert_eq(@TailwindKernel.container_milli(0), 0)
  assert_eq(@TailwindKernel.container_milli(1), 256000)
  assert_eq(@TailwindKernel.container_milli(4), 384000)
  assert_eq(@TailwindKernel.container_milli(13), 1280000)
  assert_true(@TailwindKernel.container_order_check(1, 13))
  assert_true(@TailwindKernel.container_order_check(5, 9))
  assert_eq(@TailwindKernel.breakpoint_rank_milli(1, false), 640000)
  assert_eq(@TailwindKernel.breakpoint_rank_milli(1, true), -640000)
  assert_eq(@TailwindKernel.breakpoint_rank_milli(5, true), -1536000)
  assert_true(@TailwindKernel.breakpoint_rank_order_check(1, 5))
  assert_true(@TailwindKernel.breakpoint_rank_order_check(2, 4))
  assert_eq(
    @TailwindKernel.rank_cmp(50, 2, -640000L, 0, 50, 2, -1536000L, 0),
    1,
  )
  assert_eq(@TailwindKernel.rank_cmp(51, 2, 640000L, 0, 51, 2, 768000L, 0), -1)
  assert_eq(@TailwindKernel.rank_cmp(34, 0, 0L, 0, 34, 0, 0L, 0), 0)
  assert_eq(@TailwindKernel.rank_cmp(34, 0, 0L, 1, 35, 0, 0L, 0), -1)
  assert_true(
    @TailwindKernel.rank_cmp_antisym_check(
      50, 2, -640000L, 3, 51, 2, 768000L, 3,
    ),
  )
  assert_true(
    @TailwindKernel.rank_cmp_trans_check(1, 0, 0L, 0, 2, 0, 0L, 0, 3, 0, 0L, 0),
  )
}
