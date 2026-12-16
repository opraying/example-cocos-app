///|
/// Portable system view fallbacks (`system_view_fallback_spec`) on the
/// headless `MockNativeHost`: no backend registration, yet every system view
/// renders a non-empty subtree and emits AppKit's event shape.

///|
fn mount_system_view(
  name : String,
  props : Array[(String, @UiHostCore.HostPropValue)],
) -> (
  @HostTesting.MockNativeHost,
  @UiHost.UiHostSession[Int32],
  Int32,
  Int32,
  Array[@UiHostCore.HostEvent],
) {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let diags : Array[String] = []
  session.set_diagnostic_handler(Some(fn(msg) { diags.push(msg) }))
  let events : Array[@UiHostCore.HostEvent] = []
  session.begin_batch()
  let id = session.create_node(Custom(name))
  for p in props {
    session.set_raw_prop(id, p.0, p.1)
  }
  session.set_event_listener(
    id,
    has_events=true,
    Some(fn(ev) { events.push(ev) }),
  )
  session.insert_before(session.root_node().id, id)
  session.end_batch()
  session.flush()
  assert_true(diags.is_empty()) catch {
    _ => abort("unexpected diagnostic for system view " + name)
  }
  let outer = session.host_node_of(id).unwrap()
  (mock, session, id, outer, events)
}

///|
test "system view fallbacks install on first use and report has_native_view=false" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  assert_eq(@UiHostCore.system_view_names().length(), 6)
  for name in @UiHostCore.system_view_names() {
    assert_true(session.is_fallback_view(name))
    assert_false(session.has_native_view(name))
    assert_false(session.has_view(name))
    let id = session.create_node(Custom(name))
    session.insert_before(session.root_node().id, id)
    assert_true(session.has_view(name))
    assert_false(session.has_native_view(name))
    assert_true(session.is_fallback_view(name))
  }
  assert_false(session.is_fallback_view("not_a_system_view"))
  // A backend/host define_view replaces the fallback and reports native.
  session.define_view(
    "radio",
    @UiHostCore.HostCustomViewSpec::make(create=fn() {
      mock.alloc_custom_node("radio")
    }),
  )
  assert_true(session.has_native_view("radio"))
  assert_false(session.is_fallback_view("radio"))
  session.dispose()
}

///|
test "radio fallback: Checkbox part, controlled checked, emits Press" {
  let (mock, session, _id, outer, events) = mount_system_view("radio", [
    ("title", Str("Option A")),
    ("checked", Bool(false)),
  ])
  let parts = mock.children_of(outer)
  assert_eq(parts.length(), 1)
  let cb = parts[0]
  assert_eq(mock.kind_of(cb), Some(Checkbox))
  assert_eq(mock.prop_of(cb, "title"), Some(Title("Option A")))
  mock.toggle_bool(cb, true)
  assert_eq(events, [Press])
  // Radio semantics: the local toggle is reverted to the controlled value.
  assert_eq(mock.prop_of(cb, "checked"), Some(Checked(false)))
  session.dispose()
}

///|
test "stepper fallback: -/+ buttons clamp to min/max/step and emit ChangeNum" {
  let (mock, session, id, outer, events) = mount_system_view("stepper", [
    ("num_value", Num(150.0)),
    ("min", Num(100.0)),
    ("max", Num(160.0)),
    ("step", Num(5.0)),
  ])
  let parts = mock.children_of(outer)
  assert_eq(parts.map(fn(p) { mock.kind_of(p).unwrap() }), [
    Button,
    Label,
    Button,
  ])
  assert_eq(mock.text_of(parts[1]), "150")
  mock.click(parts[2])
  mock.click(parts[2])
  mock.click(parts[2]) // clamped at max: no event
  mock.click(parts[0])
  assert_eq(events, [ChangeNum(155.0), ChangeNum(160.0), ChangeNum(155.0)])
  assert_eq(mock.text_of(parts[1]), "155")
  // Disabled suppresses events.
  session.set_raw_prop(id, "disabled", Bool(true))
  session.flush()
  mock.click(parts[0])
  assert_eq(events.length(), 3)
  // Non-empty intrinsic size and laid-out parts inside the container frame.
  let frame = mock.frame_of(outer).unwrap()
  assert_true(frame.w > 0.0 && frame.h > 0.0)
  let plus = mock.frame_of(parts[2]).unwrap()
  assert_true(plus.x > 0.0 && plus.x + plus.w <= frame.w + 0.5)
  session.dispose()
}

///|
test "text_area fallback: TextField part forwards Edit" {
  let (mock, session, _id, outer, events) = mount_system_view("text_area", [
    ("value", Str("hello")),
    ("placeholder", Str("Notes")),
  ])
  let parts = mock.children_of(outer)
  assert_eq(parts.length(), 1)
  assert_eq(mock.kind_of(parts[0]), Some(TextField))
  assert_eq(mock.prop_of(parts[0], "value"), Some(Value("hello")))
  assert_eq(mock.prop_of(parts[0], "placeholder"), Some(Placeholder("Notes")))
  mock.edit_text(parts[0], "hello world")
  assert_eq(events, [Edit("hello world")])
  let frame = mock.frame_of(outer).unwrap()
  // AppKit's NSTextView box height; width stretches with the column.
  assert_true(frame.w > 0.0)
  assert_eq(frame.h, 96.0)
  session.dispose()
}

///|
test "date_picker fallback: ISO text validated, emits ChangeNum(epoch_ms)" {
  // 2024-03-05T10:20Z
  let ms = 1709634000000.0
  let (mock, session, id, outer, events) = mount_system_view("date_picker", [
    ("num_value", Num(ms)),
    ("dateMode", Str("date")),
    ("dateModeCode", Num(0.0)),
  ])
  let field = mock.children_of(outer)[0]
  assert_eq(mock.kind_of(field), Some(TextField))
  assert_eq(mock.prop_of(field, "value"), Some(Value("2024-03-05")))
  mock.edit_text(field, "2024-02-30") // impossible date: ignored
  mock.edit_text(field, "2024-03-0") // incomplete: ignored
  mock.edit_text(field, "2024-03-06") // keeps the 10:20 time of day
  assert_eq(events, [ChangeNum(ms + 86400000.0)])
  session.set_raw_prop(id, "dateMode", Str("time"))
  session.flush()
  assert_eq(mock.prop_of(field, "value"), Some(Value("10:20")))
  mock.edit_text(field, "11:00")
  assert_eq(events[1], ChangeNum(ms + 86400000.0 + 40.0 * 60000.0))
  session.dispose()
}

///|
test "color_well fallback: swatch + hex field, emits ChangeStr(#rrggbb)" {
  let (mock, session, _id, outer, events) = mount_system_view("color_well", [
    ("value", Str("#0A84FF")),
  ])
  let parts = mock.children_of(outer)
  assert_eq(parts.length(), 2)
  assert_eq(mock.prop_of(parts[1], "value"), Some(Value("#0a84ff")))
  assert_true(mock.visuals_of(parts[0]) is Some(v) && v.view.background.a() > 0)
  mock.edit_text(parts[1], "zz")
  mock.edit_text(parts[1], "F00")
  assert_eq(events, [ChangeStr("#ff0000")])
  session.dispose()
}

///|
test "glass_view fallback: container keeps session children and a surface" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  session.begin_batch()
  let glass = session.create_node(Custom("glass_view"))
  session.set_raw_prop(glass, "padding", Str("16,16,16,16"))
  let label = session.create_node(Label)
  session.set_prop(label, Text("inside"))
  session.insert_before(glass, label)
  session.insert_before(session.root_node().id, glass)
  session.end_batch()
  session.flush()
  let outer = session.host_node_of(glass).unwrap()
  assert_eq(mock.kind_of(outer), Some(VStack))
  assert_eq(mock.prop_of(outer, "surface"), Some(Surface(SubtleCard)))
  assert_eq(mock.children_of(outer), [session.host_node_of(label).unwrap()])
  assert_eq(mock.text_of(outer), "inside")
  session.dispose()
}

///|
test "glass_view: a numeric padding prop insets its children" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  session.begin_batch()
  let glass = session.create_node(Custom("glass_view"))
  session.set_raw_prop(glass, "padding", Num(20.0))
  let label = session.create_node(Label)
  session.set_prop(label, Text("inside"))
  session.insert_before(glass, label)
  session.insert_before(session.root_node().id, glass)
  session.end_batch()
  session.flush()
  let outer = mock.frame_of(session.host_node_of(glass).unwrap()).unwrap()
  let inner = mock.frame_of(session.host_node_of(label).unwrap()).unwrap()
  assert_eq(inner.x, 20.0)
  assert_eq(inner.y, 20.0)
  assert_eq(outer.h, inner.h + 40.0)
  session.dispose()
}

///|
test "system view fallback destroy releases spec-owned parts" {
  let (mock, session, id, _outer, _events) = mount_system_view("stepper", [])
  let before = mock.live_node_count()
  assert_eq(before, 4)
  session.destroy_node(id)
  session.flush()
  assert_eq(mock.live_node_count(), 0)
  session.dispose()
}

///|
test "UiHostCore system view wire helpers" {
  assert_eq(@UiHostCore.format_date_wire(0.0, "datetime"), "1970-01-01T00:00")
  assert_eq(
    @UiHostCore.format_date_wire(-60000.0, "datetime"),
    "1969-12-31T23:59",
  )
  assert_eq(
    @UiHostCore.parse_date_wire("2000-02-29", "date"),
    Some(951782400000.0),
  )
  assert_eq(@UiHostCore.parse_date_wire("2001-02-29", "date"), None)
  assert_eq(
    @UiHostCore.parse_date_wire("2024-03-05 10:20", "datetime"),
    Some(1709634000000.0),
  )
  assert_eq(@UiHostCore.parse_date_wire("24:00", "time"), None)
  assert_eq(@UiHostCore.normalize_hex_color(" #AbC "), Some("#aabbcc"))
  assert_eq(@UiHostCore.normalize_hex_color("11223344"), Some("#112233"))
  assert_eq(@UiHostCore.normalize_hex_color("#12345"), None)
  assert_eq(@UiHostCore.date_mode_from_code(2.0), "datetime")
}
