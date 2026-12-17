///|
test "parse_accelerator valid chords, aliases, case insensitivity, canonicalization" {
  let a = @hotkeys.parse_accelerator("cmdorctrl+shift+k")
  assert_eq(a.to_canonical_string(), "CmdOrCtrl+Shift+K")
  assert_eq(a.modifiers.cmd_or_ctrl, true)
  assert_eq(a.modifiers.shift, true)
  assert_eq(a.key, @hotkeys.HotkeyKey::Letter('K'))

  let b = @hotkeys.parse_accelerator("  Super + Opt + Space  ")
  assert_eq(b.to_canonical_string(), "Meta+Alt+Space")
  assert_eq(b.modifiers.meta, true)
  assert_eq(b.modifiers.alt, true)
  assert_eq(b.key, @hotkeys.HotkeyKey::Space)

  let c = @hotkeys.parse_accelerator("Control+Option+1")
  assert_eq(c.to_canonical_string(), "Ctrl+Alt+1")
  assert_eq(c.key, @hotkeys.HotkeyKey::Digit(1))

  assert_eq(
    @hotkeys.parse_accelerator("Meta+F12").to_canonical_string(),
    "Meta+F12",
  )
  assert_eq(
    @hotkeys.parse_accelerator("Ctrl+F24").to_canonical_string(),
    "Ctrl+F24",
  )
  assert_eq(
    @hotkeys.parse_accelerator("Shift+Tab").to_canonical_string(),
    "Shift+Tab",
  )
  assert_eq(@hotkeys.parse_accelerator("ArrowUp").to_canonical_string(), "Up")
  assert_eq(@hotkeys.parse_accelerator("Return").to_canonical_string(), "Enter")
  assert_eq(@hotkeys.parse_accelerator("Esc").to_canonical_string(), "Escape")
  assert_eq(
    @hotkeys.parse_accelerator("Ctrl+Minus").to_canonical_string(),
    "Ctrl+Minus",
  )
  assert_eq(
    @hotkeys.parse_accelerator("Cmd+Plus").to_canonical_string(),
    "Meta+Equal",
  )
  assert_eq(
    @hotkeys.parse_accelerator("Ctrl+[").to_canonical_string(),
    "Ctrl+BracketLeft",
  )
  assert_eq(
    @hotkeys.parse_accelerator("Alt+/").to_canonical_string(),
    "Alt+Slash",
  )
  assert_eq(@hotkeys.parse_accelerator("KeyA").to_canonical_string(), "A")
  assert_eq(@hotkeys.parse_accelerator("Digit9").to_canonical_string(), "9")
}

///|
test "parse_accelerator rejects invalid, empty, duplicate modifier, multi-key, modifier-only" {
  let bad_inputs = [
    "", "   ", "Ctrl", "CmdOrCtrl+Shift", "Ctrl+A+B", "Ctrl+Control+A", "Meta+Cmd+K",
    "Ctrl++K", "+K", "K+", "Ctrl+F0", "Ctrl+F25", "Ctrl+BogusKey",
  ]
  for raw in bad_inputs {
    let failed = try {
      ignore(@hotkeys.parse_accelerator(raw))
      false
    } catch {
      _ => true
    }
    assert_true(failed)
  }
}

///|
test "to_macos_carbon, to_win32_hotkey, and to_xdg_portal_trigger projections" {
  let k_chord = @hotkeys.parse_accelerator("CmdOrCtrl+Shift+K")
  let (mac_kc, mac_mods) = k_chord.to_macos_carbon(is_macos=true)
  assert_eq(mac_kc, 0x28U)
  assert_eq(mac_mods, @hotkeys.CARBON_CMD_KEY | @hotkeys.CARBON_SHIFT_KEY)
  let (_, nonmac_mods) = k_chord.to_macos_carbon(is_macos=false)
  assert_eq(
    nonmac_mods,
    @hotkeys.CARBON_CONTROL_KEY | @hotkeys.CARBON_SHIFT_KEY,
  )

  let (win_vk, win_mods) = k_chord.to_win32_hotkey(is_win=true, no_repeat=true)
  assert_eq(win_vk, 0x4BU)
  assert_eq(
    win_mods,
    @hotkeys.WIN_MOD_CONTROL |
    @hotkeys.WIN_MOD_SHIFT |
    @hotkeys.WIN_MOD_NOREPEAT,
  )
  let (win_vk2, win_mods2) = k_chord.to_win32_hotkey(
    is_win=true,
    no_repeat=false,
  )
  assert_eq(win_vk2, 0x4BU)
  assert_eq(win_mods2, @hotkeys.WIN_MOD_CONTROL | @hotkeys.WIN_MOD_SHIFT)

  assert_eq(k_chord.to_xdg_portal_trigger(), "<Control><Shift>k")
  assert_eq(k_chord.to_xdg_portal_trigger(is_macos=true), "<Shift><Super>k")

  let space_chord = @hotkeys.parse_accelerator("Alt+Space")
  assert_eq(space_chord.to_xdg_portal_trigger(), "<Alt>space")
  let (sp_mac_kc, sp_mac_mods) = space_chord.to_macos_carbon()
  assert_eq(sp_mac_kc, 0x31U)
  assert_eq(sp_mac_mods, @hotkeys.CARBON_OPTION_KEY)

  let f12_chord = @hotkeys.parse_accelerator("Meta+F12")
  let (f12_mac_kc, _) = f12_chord.to_macos_carbon()
  assert_eq(f12_mac_kc, 0x6FU)
  let (f12_win_vk, f12_win_mods) = f12_chord.to_win32_hotkey()
  assert_eq(f12_win_vk, 0x7BU)
  assert_eq(f12_win_mods, @hotkeys.WIN_MOD_WIN | @hotkeys.WIN_MOD_NOREPEAT)
  assert_eq(f12_chord.to_xdg_portal_trigger(), "<Super>F12")

  let f24 = @hotkeys.parse_accelerator("Ctrl+F24")
  let (f24_vk, _) = f24.to_win32_hotkey()
  assert_eq(f24_vk, 0x87U)
  assert_eq(f24.to_xdg_portal_trigger(), "<Control>F24")
  let mac_f24_failed = try {
    ignore(f24.to_macos_carbon())
    false
  } catch {
    UnsupportedKeyForPlatform(_) => true
    _ => false
  }
  assert_true(mac_f24_failed)
}

///|
test "HotkeyHost register, trigger, poll, noop fallback, and HMR unregister_all" {
  let noop_host = @hotkeys.HotkeyHost::new(@hotkeys.NoopHotkeyDriver::new())
  assert_eq(noop_host.is_supported(), false)
  assert_true(noop_host.register("hk1", "CmdOrCtrl+K") is Err(_))

  let drv = @hotkeys.MemoryHotkeyDriver::new()
  let host = @hotkeys.HotkeyHost::new(drv)
  assert_eq(host.is_supported(), true)
  assert_eq(
    host.register("quick", "cmdorctrl+shift+k"),
    Ok("CmdOrCtrl+Shift+K"),
  )
  assert_eq(drv.registered_count(), 1)
  assert_true(drv.contains("quick"))

  // Replace existing id preserves 1 slot in driver
  assert_eq(host.register("quick", "alt+space"), Ok("Alt+Space"))
  assert_eq(drv.registered_count(), 1)

  assert_eq(drv.simulate_trigger("quick"), true)
  assert_eq(host.has_pending_events(), true)
  let ev_json = host.poll_events_json()
  assert_true(ev_json.contains("quick"))
  assert_true(ev_json.contains("Alt+Space"))
  assert_eq(host.has_pending_events(), false)
  assert_eq(host.poll_events_json(), "[]")

  // Unregister & HMR cleanup
  assert_eq(host.unregister("quick"), true)
  assert_eq(drv.registered_count(), 0)
  assert_eq(host.register("a", "Ctrl+1"), Ok("Ctrl+1"))
  assert_eq(host.register("b", "Ctrl+2"), Ok("Ctrl+2"))
  assert_eq(drv.registered_count(), 2)
  host.unregister_all()
  assert_eq(drv.registered_count(), 0)
  assert_eq(host.list().length(), 0)
}
