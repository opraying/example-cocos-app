///|
fn hk_call(
  m : @cap_mount.MountedCap[@hotkeys.HotkeyHost],
  op : String,
  args : Array[@HostValue.HostArg],
) -> String {
  match m.dispatch(op, args) {
    Ok(Bool(b)) => b.to_string()
    Ok(Str(s)) => s
    Ok(_) => "other"
    Err(e) => e.to_string()
  }
}

///|
test "hotkeys table: register, parse, list, triggers" {
  let hd = @hotkeys.MemoryHotkeyDriver::new()
  let m = @hotkeys.hotkeys_cap_mount(driver=Some(hd)).instance()
  assert_eq(hk_call(m, "isSupported", []), "true")
  assert_eq(
    hk_call(m, "register", [Str("hk1"), Str("cmdorctrl+shift+k")]),
    "CmdOrCtrl+Shift+K",
  )
  inspect(
    hk_call(m, "register", [Str("hk2"), Str("cmd+")]),
    content=(
      #|bad_args: invalid accelerator: UnknownToken()
    ),
  )
  inspect(
    hk_call(m, "register", [Str("hk2")]),
    content="bad_args: hotkeys.register: argument 2 (accelerator) expects string, got undefined",
  )
  let parsed = @json.parse(hk_call(m, "parse", [Str("alt+f4")]))
  guard parsed is Object(p) else { fail("parse") }
  assert_eq(p.get("canonical"), Some(Json::string("Alt+F4")))
  inspect(
    hk_call(m, "list", []),
    content=(
      #|[{"id":"hk1","accelerator":"CmdOrCtrl+Shift+K"}]
    ),
  )
  assert_true(hd.simulate_trigger(m.host().native_id("hk1")))
  let events = m.pump()
  assert_eq(events.length(), 1)
  assert_eq(
    @hotkeys.hotkeys_cap_table().check_payload("hotkeys", events[0].payload),
    Ok(()),
  )
  inspect(
    events[0].payload.stringify(),
    content=(
      #|{"id":"hk1","accelerator":"CmdOrCtrl+Shift+K"}
    ),
  )
  m.reload()
  assert_eq(hd.registered_count(), 0)
}

///|
test "hotkeys sessions namespace ids and own their hotkeys" {
  let hd = @hotkeys.MemoryHotkeyDriver::new()
  let mount = @hotkeys.hotkeys_cap_mount(driver=Some(hd))
  let a = mount.instance()
  let b = mount.instance()
  assert_eq(hk_call(a, "register", [Str("main"), Str("Ctrl+1")]), "Ctrl+1")
  assert_eq(hk_call(b, "register", [Str("main"), Str("Ctrl+2")]), "Ctrl+2")
  assert_eq(hk_call(b, "register", [Str("other"), Str("Ctrl+3")]), "Ctrl+3")
  assert_eq(hd.registered_count(), 3)
  let a_main = a.host().native_id("main")
  let b_main = b.host().native_id("main")
  assert_true(a_main != b_main)
  assert_true(hd.contains(a_main) && hd.contains(b_main))
  inspect(
    hk_call(a, "list", []),
    content=(
      #|[{"id":"main","accelerator":"Ctrl+1"}]
    ),
  )
  // A trigger reaches only its session, with the guest's id.
  assert_true(hd.simulate_trigger(b_main))
  assert_eq(a.pump(), [])
  inspect(
    b.pump()[0].payload.stringify(),
    content=(
      #|{"id":"main","accelerator":"Ctrl+2"}
    ),
  )
  // unregister and unregisterAll of b leave a's hotkey alone.
  assert_eq(hk_call(b, "unregister", [Str("main")]), "true")
  assert_true(hd.contains(a_main))
  assert_eq(hk_call(b, "unregisterAll", []), "true")
  assert_eq(hd.ids(), [a_main])
  // Reload of b (Destroy) does not touch a either; reload of a removes it.
  b.reload()
  assert_eq(hd.ids(), [a_main])
  a.reload()
  assert_eq(hd.registered_count(), 0)
}

///|
test "hotkeys d.ts" {
  inspect(
    @hotkeys.hotkeys_cap_table().to_dts(),
    content=(
      #|// Generated from the `hotkeys` CapTable (opraying/caps). Do not edit.
      #|
      #|/** System-wide keyboard shortcuts (desktop only). */
      #|export declare namespace hotkeys {
      #|  /** A registered hotkey was pressed. */
      #|  interface HotkeyEvent {
      #|    id: string;
      #|    /** Canonical accelerator, e.g. `CmdOrCtrl+Shift+K`. */
      #|    accelerator: string;
      #|  }
      #|
      #|  /** Whether the host can register global hotkeys. */
      #|  function isSupported(): boolean;
      #|  /** Parse an accelerator; JSON text of `{ canonical, xdg, macos?, win32? }`. */
      #|  function parse(accelerator: string): string;
      #|  /** Register (or replace) hotkey `id`; returns the canonical accelerator. */
      #|  function register(id: string, accelerator: string): string;
      #|  /** Remove hotkey `id`; `false` when it was not registered. */
      #|  function unregister(id: string): boolean;
      #|  /** Remove every hotkey of this session. */
      #|  function unregisterAll(): boolean;
      #|  /** JSON text of the registered `HotkeyEvent`-shaped `{ id, accelerator }` entries. */
      #|  function list(): string;
      #|  /** Listen for presses of the registered hotkeys. Returns the unsubscribe function. */
      #|  function onHotkeysEvent(cb: (event: HotkeyEvent) => void): () => void;
      #|}
      #|
    ),
  )
}
