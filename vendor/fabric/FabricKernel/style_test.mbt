///|
/// Concrete tests for the verified `FabricStyle/` kernels in
/// `style_math.mbt`, including the `Some(x) -> None` reset transitions.

///|
test "style_patch_diff is reset-safe for Some -> None" {
  let reset = @FabricKernel.style_patch_diff(true, 5, false, 5)
  assert_true(reset.is_set)
  assert_true(reset.changed)
  assert_false(reset.has_value)
  assert_eq(reset.value, 5)
  let applied = @FabricKernel.style_patch_apply(true, 5, reset)
  assert_false(applied.has_value)
}

///|
test "style_patch_diff Keep/Set characterization" {
  // Some(x) -> Some(x): Keep.
  let same = @FabricKernel.style_patch_diff(true, 3, true, 3)
  assert_false(same.is_set)
  assert_false(same.changed)
  // None -> None with differing stray payloads: still Keep.
  let both_absent = @FabricKernel.style_patch_diff(false, 1, false, 9)
  assert_false(both_absent.is_set)
  // None -> Some(x): Set carrying the new presence and payload.
  let added = @FabricKernel.style_patch_diff(false, 0, true, 7)
  assert_true(added.is_set)
  assert_true(added.has_value)
  assert_eq(added.value, 7)
  // Some(x) -> Some(y): Set carrying y.
  let moved = @FabricKernel.style_patch_diff(true, 3, true, 4)
  assert_true(moved.is_set)
  assert_eq(moved.value, 4)
}

///|
test "style_patch roundtrip and self-diff checks hold for all combos" {
  assert_true(@FabricKernel.style_patch_roundtrip_check(true, 5, false, 5))
  assert_true(@FabricKernel.style_patch_roundtrip_check(false, 5, true, 5))
  assert_true(@FabricKernel.style_patch_roundtrip_check(true, 5, true, 5))
  assert_true(@FabricKernel.style_patch_roundtrip_check(true, 5, true, 6))
  assert_true(@FabricKernel.style_patch_roundtrip_check(false, 5, false, 6))
  assert_true(@FabricKernel.style_patch_roundtrip_check(false, 0, false, 0))
  assert_true(@FabricKernel.style_patch_self_diff_check(true, 42))
  assert_true(@FabricKernel.style_patch_self_diff_check(false, 42))
}

///|
test "style_chrome_decision precedence: override > appearance-none > appearance-auto > default" {
  // Explicit override wins over everything.
  assert_eq(@FabricKernel.style_chrome_decision(1, false, true, true), 1)
  assert_eq(@FabricKernel.style_chrome_decision(2, true, true, false), 0)
  assert_eq(@FabricKernel.style_chrome_decision(0, false, true, false), 0)
  // appearance-none forces Styled; appearance-auto forces System.
  assert_eq(@FabricKernel.style_chrome_decision(1, true, false, true), 0)
  assert_eq(@FabricKernel.style_chrome_decision(1, false, false, false), 0)
  assert_eq(@FabricKernel.style_chrome_decision(2, false, false, false), 1)
  assert_eq(@FabricKernel.style_chrome_decision(2, true, false, false), 1)
  // No hint: host default decides.
  assert_eq(@FabricKernel.style_chrome_decision(0, true, false, false), 1)
  assert_eq(@FabricKernel.style_chrome_decision(0, false, false, false), 0)
  assert_eq(@FabricKernel.style_chrome_decision(7, true, false, false), 1)
}

///|
test "style_mask_intersects detects only common bits" {
  assert_true(
    @FabricKernel.style_mask_intersects(
      true, true, false, false, false, false, false, false, false, false, false,
      false, false, false, false, false, false, false, false, false, false, false,
      false, false, false, false, false, false, false, false,
    ),
  )
  assert_false(
    @FabricKernel.style_mask_intersects(
      true, false, false, true, false, false, false, false, false, false, false,
      false, false, false, false, false, false, false, false, false, false, false,
      false, false, false, false, false, false, false, false,
    ),
  )
  assert_false(
    @FabricKernel.style_mask_intersects(
      false, false, false, false, false, false, false, false, false, false, false,
      false, false, false, false, false, false, false, false, false, false, false,
      false, false, false, false, false, false, false, false,
    ),
  )
}

///|
test "style_transition_permille clamps to [0, 1000] with engine default duration" {
  assert_eq(@FabricKernel.style_transition_permille(0, 0, 200), 0)
  assert_eq(@FabricKernel.style_transition_permille(100, 0, 200), 500)
  assert_eq(@FabricKernel.style_transition_permille(200, 0, 200), 1000)
  assert_eq(@FabricKernel.style_transition_permille(500, 0, 200), 1000)
  // During delay: still 0.
  assert_eq(@FabricKernel.style_transition_permille(50, 100, 200), 0)
  assert_eq(@FabricKernel.style_transition_permille(200, 100, 200), 500)
  // Negative elapsed clamps to 0.
  assert_eq(@FabricKernel.style_transition_permille(-50, 0, 200), 0)
  // Non-positive duration falls back to the 150 ms engine default.
  assert_eq(@FabricKernel.style_transition_permille(75, 0, 0), 500)
  assert_eq(@FabricKernel.style_transition_permille(150, 0, 0), 1000)
}

///|
test "style_own_bit_present actions" {
  // Override sets the bit.
  assert_true(@FabricKernel.style_own_bit_present(false, 1, false))
  assert_true(@FabricKernel.style_own_bit_present(true, 1, false))
  // Unset restores the fallback presence.
  assert_false(@FabricKernel.style_own_bit_present(true, 2, false))
  assert_true(@FabricKernel.style_own_bit_present(false, 2, true))
  // Unchanged (and unknown actions) preserve presence.
  assert_true(@FabricKernel.style_own_bit_present(true, 0, false))
  assert_false(@FabricKernel.style_own_bit_present(false, 0, true))
  assert_true(@FabricKernel.style_own_bit_present(true, 9, false))
}
