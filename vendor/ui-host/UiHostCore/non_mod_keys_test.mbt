///|
test "HeldKeySet handles sentinel-free key 0 (kVK_ANSI_A), repeat dedup, seq, and clear" {
  let set = @UiHostCore.HeldKeySet::new()
  assert_eq(set.count(), 0)
  assert_eq(set.seq(), 0UL)
  assert_false(set.contains(0))

  // Key 0 (`kVK_ANSI_A` on macOS) is valid and distinct from empty slots.
  assert_true(set.down(0))
  assert_true(set.contains(0))
  assert_eq(set.count(), 1)
  assert_eq(set.seq(), 1UL)

  // Auto-repeat `down(0)` is deduplicated without bumping count or seq.
  assert_false(set.down(0))
  assert_eq(set.count(), 1)
  assert_eq(set.seq(), 1UL)

  assert_true(set.down(13))
  assert_eq(set.count(), 2)
  assert_eq(set.seq(), 2UL)

  // Releasing key 0 removes it cleanly while leaving key 13 intact.
  assert_true(set.up(0))
  assert_false(set.contains(0))
  assert_true(set.contains(13))
  assert_eq(set.count(), 1)
  assert_eq(set.seq(), 3UL)

  // Spurious `up` on absent key returns false without changing seq.
  assert_false(set.up(0))
  assert_eq(set.seq(), 3UL)

  // `clear` on blur/hide wipes active keys and bumps seq once; second clear is no-op.
  set.clear()
  assert_eq(set.count(), 0)
  assert_false(set.contains(13))
  assert_eq(set.seq(), 4UL)
  set.clear()
  assert_eq(set.seq(), 4UL)
}

///|
test "HeldKeySet enforces fixed 32-slot capacity" {
  let set = @UiHostCore.HeldKeySet::new()
  for k = 0; k < 32; k = k + 1 {
    assert_true(set.down(k))
  }
  assert_eq(set.count(), 32)
  assert_eq(set.seq(), 32UL)
  assert_false(set.down(99))
  assert_false(set.contains(99))
  assert_eq(set.count(), 32)

  // Freeing a middle slot allows inserting a new key.
  assert_true(set.up(5))
  assert_true(set.down(99))
  assert_true(set.contains(99))
  assert_eq(set.count(), 32)
  assert_eq(set.keys_snapshot().length(), 32)
}

///|
test "win32_is_modifier_vk and win32_phys_key pair VK_PROCESSKEY IME keydown/keyup via 9-bit scancode" {
  assert_true(@UiHostCore.win32_is_modifier_vk(0x10)) // VK_SHIFT
  assert_true(@UiHostCore.win32_is_modifier_vk(0x11)) // VK_CONTROL
  assert_true(@UiHostCore.win32_is_modifier_vk(0x12)) // VK_MENU
  assert_true(@UiHostCore.win32_is_modifier_vk(0x14)) // VK_CAPITAL
  assert_true(@UiHostCore.win32_is_modifier_vk(0x5B)) // VK_LWIN
  assert_true(@UiHostCore.win32_is_modifier_vk(0xA0)) // VK_LSHIFT
  assert_true(@UiHostCore.win32_is_modifier_vk(0xA5)) // VK_RMENU
  assert_false(@UiHostCore.win32_is_modifier_vk(0x41)) // 'A'
  assert_false(
    @UiHostCore.win32_is_modifier_vk(@UiHostCore.win32_vk_processkey),
  )

  // IME intercepts keydown (`VK_PROCESSKEY = 0xE5`) with scancode 0x1E ('A'),
  // then IME toggles off before keyup arrives with `VK_A = 0x41` and scancode 0x1E.
  let ime_down_key = @UiHostCore.win32_phys_key(
    @UiHostCore.win32_vk_processkey, 0x1E, false,
  )
  let real_up_key = @UiHostCore.win32_phys_key(0x41, 0x1E, false)
  assert_eq(ime_down_key, real_up_key)
  assert_eq(ime_down_key, 0x1E)

  let set = @UiHostCore.HeldKeySet::new()
  assert_true(set.down(ime_down_key))
  assert_eq(set.count(), 1)
  assert_true(set.up(real_up_key))
  assert_eq(set.count(), 0)

  // Extended bit separates e.g. Return (0x1C) vs Numpad Enter (0x11C).
  let main_enter = @UiHostCore.win32_phys_key(0x0D, 0x1C, false)
  let numpad_enter = @UiHostCore.win32_phys_key(0x0D, 0x1C, true)
  assert_true(main_enter != numpad_enter)
  assert_eq(numpad_enter, 0x11C)

  // Synthetic fallback (scancode = 0) stays disjoint from 9-bit scancodes.
  let synth = @UiHostCore.win32_phys_key(0x41, 0, false)
  assert_eq(synth, 0x10041)
}
