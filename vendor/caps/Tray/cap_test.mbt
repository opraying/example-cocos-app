///|
fn call(
  m : @cap_mount.MountedCap[@tray.TraySession],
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
test "tray table: ops, validation and errors" {
  let td = @tray.MemoryTrayDriver::new()
  let m = @tray.tray_cap_mount(driver=Some(td)).instance()
  assert_false(m.is_live())
  assert_eq(call(m, "isSupported", []), "true")
  assert_true(m.is_live())
  // Only the id is required; string booleans still work.
  assert_eq(call(m, "create", [Str("t1")]), "true")
  assert_eq(call(m, "setVisible", [Str("t1"), Str("false")]), "true")
  assert_eq(call(m, "setStatus", [Str("t1"), Str("attention")]), "true")
  inspect(
    call(m, "setStatus", [Str("t1"), Str("loud")]),
    content=(
      #|bad_args: tray.setStatus: argument 2 (status) expects one of "active", "attention", "passive", got "loud"
    ),
  )
  inspect(
    call(m, "create", [Number(1.0)]),
    content="bad_args: tray.create: argument 1 (id) expects string, got number",
  )
  inspect(
    call(m, "create", [Str("  ")]),
    content="bad_args: tray id must be non-empty",
  )
  inspect(
    call(m, "setTitle", [Str("nope"), Str("x")]),
    content="not_found: tray not found: nope",
  )
  inspect(
    call(m, "setIconRgba8", [
      Str("t1"),
      Number(1.0),
      Number(1.0),
      Bytes(b"\x00"),
    ]),
    content="bad_args: invalid RGBA8 tray icon dimensions",
  )
  inspect(
    call(m, "fly", []),
    content="unsupported_op: unsupported op: tray.fly",
  )
  m.close()
  assert_eq(td.active_count(), 0)
}

///|
test "tray setMenu: typed list, legacy JSON text and model checks" {
  let td = @tray.MemoryTrayDriver::new()
  let m = @tray.tray_cap_mount(driver=Some(td)).instance()
  assert_eq(call(m, "create", [Str("t1"), Str("App")]), "true")
  let menu =
    #|[{"id":"a","label":"A","accelerator":"CmdOrCtrl+A"},
    #| {"type":"separator"},
    #| {"id":"m","label":"More","type":"submenu","submenu":[
    #|   {"id":"r1","type":"radio","group":1,"checked":true},
    #|   {"id":"r2","type":"radio","group":1}]}]
  assert_eq(call(m, "setMenu", [Str("t1"), Str(menu)]), "true")
  let spec = m.host().host().get_spec(m.host().native_id("t1")).unwrap()
  assert_eq(@tray.flatten_tray_item_ids(spec.menu), ["a", "m", "r1", "r2"])
  inspect(
    call(m, "setMenu", [Str("t1"), Str("[{\"id\":\"a\",\"enabled\":\"yes\"}]")]),
    content=(
      #|bad_args: tray.setMenu: argument 2 (items) is not array of TrayMenuItem: value[0].enabled: expected boolean, got string
    ),
  )
  inspect(
    call(m, "setMenu", [Str("t1"), Str("[{\"id\":\"a\"},{\"id\":\"a\"}]")]),
    content="bad_args: invalid tray menu json: DuplicateItemId(a)",
  )
}

///|
test "tray sessions namespace ids and own their trays" {
  let td = @tray.MemoryTrayDriver::new()
  let mount = @tray.tray_cap_mount(driver=Some(td))
  let a = mount.instance()
  let b = mount.instance()
  assert_eq(call(a, "create", [Str("main")]), "true")
  assert_eq(call(b, "create", [Str("main")]), "true")
  assert_eq(td.active_count(), 2)
  assert_eq(a.host().ids(), ["main"])
  let a_main = a.host().native_id("main")
  let b_main = b.host().native_id("main")
  assert_true(a_main != b_main)
  assert_true(td.simulate_activate(b_main, 3.0, 4.0))
  assert_eq(a.pump(), [])
  let ev = b.pump()
  assert_eq(ev.length(), 1)
  assert_eq(ev[0].channel, "tray")
  inspect(
    ev[0].payload.stringify(),
    content=(
      #|{"trayId":"main","type":"activate","x":3,"y":4}
    ),
  )
  // Destroying all of b leaves a's tray alone.
  assert_eq(call(b, "destroyAll", []), "true")
  assert_eq(td.tray_ids(), [a_main])
  // Reload policy: Destroy.
  a.reload()
  assert_eq(td.active_count(), 0)
}

///|
test "tray pollEvents returns pending payloads once" {
  let td = @tray.MemoryTrayDriver::new()
  let m = @tray.tray_cap_mount(driver=Some(td)).instance()
  ignore(call(m, "create", [Str("t1")]))
  ignore(
    call(m, "setMenu", [
      Str("t1"),
      Str("[{\"id\":\"cb\",\"type\":\"checkbox\"}]"),
    ]),
  )
  assert_true(td.simulate_item_click(m.host().native_id("t1"), "cb"))
  assert_true(m.has_pending())
  inspect(
    call(m, "pollEvents", []),
    content=(
      #|[{"trayId":"t1","type":"click","itemId":"cb","checked":true}]
    ),
  )
  assert_eq(call(m, "pollEvents", []), "[]")
}

///|
test "every TrayEvent variant matches the payload descriptor" {
  let table = @tray.tray_cap_table()
  let events : Array[@tray.TrayEvent] = [
    Click(item_id="a", checked=None),
    Click(item_id="b", checked=Some(false)),
    TrayActivate(x=1.0, y=2.0),
    TraySecondaryActivate(x=1.0, y=2.0),
    ContextMenu(x=1.0, y=2.0),
  ]
  for e in events {
    let p = @tray.tray_event_payload("t", e)
    assert_eq(table.check_payload("tray", p), Ok(()))
    // Same JSON as the legacy codec, plus the tray id.
    let legacy = @json.parse(@tray.serialize_tray_event_json(e))
    guard (legacy, p) is (Object(l), Object(o)) else { fail("objects") }
    for k, v in l {
      assert_eq(o.get(k), Some(v))
    }
  }
}

///|
test "tray d.ts" {
  inspect(
    @tray.tray_cap_table().to_dts(),
    content=(
      #|// Generated from the `tray` CapTable (opraying/caps). Do not edit.
      #|
      #|/** System tray icons of this session (desktop only). */
      #|export declare namespace tray {
      #|  /** Indicator state of a tray icon. */
      #|  type TrayStatus = "active" | "attention" | "passive";
      #|
      #|  /** One entry of a tray menu. */
      #|  interface TrayMenuItem {
      #|    /** Item id, unique across the whole menu; required except for separators. */
      #|    id?: string;
      #|    /** Item kind (default `normal`). */
      #|    type?: "normal" | "checkbox" | "radio" | "separator" | "submenu";
      #|    label?: string;
      #|    /** Default `true`. */
      #|    enabled?: boolean;
      #|    /** Shortcut such as `CmdOrCtrl+Q`. */
      #|    accelerator?: string;
      #|    /** State of a `checkbox` or `radio` item. */
      #|    checked?: boolean;
      #|    /** Radio group of a `radio` item (default 0). */
      #|    group?: number;
      #|    /** Children of a `submenu` item. */
      #|    submenu?: TrayMenuItem[];
      #|  }
      #|
      #|  /** An event of one of the session's trays. */
      #|  type TrayEvent =
      #|    /** A menu item was chosen. */
      #|    | { type: "click"; trayId: string; itemId: string; checked?: boolean }
      #|    /** The icon was clicked. */
      #|    | { type: "activate"; trayId: string; x: number; y: number }
      #|    /** The icon was clicked with the secondary button. */
      #|    | { type: "secondaryActivate"; trayId: string; x: number; y: number }
      #|    /** The icon's context menu was requested. */
      #|    | { type: "contextMenu"; trayId: string; x: number; y: number };
      #|
      #|  /** Whether the host can show tray icons. */
      #|  function isSupported(): boolean;
      #|  /** Create (or replace) the tray `id`. */
      #|  function create(id: string, title?: string, tooltip?: string, iconName?: string): boolean;
      #|  function setTitle(id: string, title: string): boolean;
      #|  function setTooltip(id: string, tooltip: string): boolean;
      #|  /** Use a named system icon; empty or absent clears it. */
      #|  function setIconName(id: string, iconName?: string): boolean;
      #|  /** Use an RGBA8 bitmap (`width * height * 4` bytes) as the icon. */
      #|  function setIconRgba8(id: string, width: number, height: number, rgba: ArrayBufferView | ArrayBuffer): boolean;
      #|  function setStatus(id: string, status: TrayStatus): boolean;
      #|  /** Replace the tray's menu (validated: unique ids, valid accelerators, one checked radio per group). */
      #|  function setMenu(id: string, items: readonly TrayMenuItem[]): boolean;
      #|  /** Show or hide the tray (default: show). */
      #|  function setVisible(id: string, visible?: boolean): boolean;
      #|  /** Remove the tray `id`; `false` when it did not exist. */
      #|  function destroy(id: string): boolean;
      #|  /** Remove every tray of this session. */
      #|  function destroyAll(): boolean;
      #|  /** Listen for clicks on the session's trays and their menus. Returns the unsubscribe function. */
      #|  function onTrayEvent(cb: (event: TrayEvent) => void): () => void;
      #|}
      #|
    ),
  )
}
