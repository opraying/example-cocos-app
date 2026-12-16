///|
extern "js" fn make_sysview_dom_js() -> @JsRuntime.Any =
  #|() => {
  #|  const makeEl = (tag) => {
  #|    const classes = new Set();
  #|    const attrs = {};
  #|    const listeners = {};
  #|    const el = {
  #|      tagName: tag.toUpperCase(),
  #|      style: {},
  #|      children: [],
  #|      textContent: "",
  #|      value: "",
  #|      checked: false,
  #|      disabled: false,
  #|      clientWidth: 800,
  #|      clientHeight: 600,
  #|      parentNode: null,
  #|      __listeners: listeners,
  #|      classList: {
  #|        add: (c) => classes.add(c),
  #|        remove: (c) => classes.delete(c),
  #|        contains: (c) => classes.has(c),
  #|      },
  #|      setAttribute: (k, v) => { attrs[k] = String(v); },
  #|      removeAttribute: (k) => { delete attrs[k]; },
  #|      getAttribute: (k) => (k in attrs ? attrs[k] : null),
  #|      appendChild: (c) => { c.parentNode = el; el.children.push(c); return c; },
  #|      insertBefore: (c, ref) => {
  #|        c.parentNode = el;
  #|        const idx = el.children.indexOf(ref);
  #|        if (idx >= 0) el.children.splice(idx, 0, c); else el.children.push(c);
  #|        return c;
  #|      },
  #|      remove: () => {
  #|        if (el.parentNode) {
  #|          const i = el.parentNode.children.indexOf(el);
  #|          if (i >= 0) el.parentNode.children.splice(i, 1);
  #|          el.parentNode = null;
  #|        }
  #|      },
  #|      addEventListener: (type, fn, opts) => {
  #|        (listeners[type] ||= []).push(fn);
  #|        const sig = opts && opts.signal;
  #|        if (sig) sig.addEventListener("abort", () => el.removeEventListener(type, fn));
  #|      },
  #|      removeEventListener: (type, fn) => {
  #|        const xs = listeners[type] || [];
  #|        const i = xs.indexOf(fn);
  #|        if (i >= 0) xs.splice(i, 1);
  #|      },
  #|      contains: (other) => other === el || el.children.includes(other),
  #|    };
  #|    Object.defineProperty(el, "className", {
  #|      get: () => Array.from(classes).join(" "),
  #|      set: (v) => {
  #|        classes.clear();
  #|        for (const part of String(v).split(/\s+/)) if (part) classes.add(part);
  #|      },
  #|    });
  #|    return el;
  #|  };
  #|  const head = makeEl("head");
  #|  const body = makeEl("body");
  #|  const container = makeEl("div");
  #|  body.appendChild(container);
  #|  const doc = {
  #|    title: "",
  #|    head,
  #|    body,
  #|    documentElement: makeEl("html"),
  #|    getElementById: () => null,
  #|    createElement: (tag) => makeEl(tag),
  #|    addEventListener: () => {},
  #|    removeEventListener: () => {},
  #|  };
  #|  return { doc, container };
  #|}

///|
/// Simulate a user interaction: optionally assign `key = value` on `el`,
/// then dispatch `type` to its registered listeners.
extern "js" fn sysview_fire_js(
  el : @JsRuntime.Any,
  type_ : String,
  key : String,
  value : @JsRuntime.Any,
) -> Unit =
  #|(el, type, key, value) => {
  #|  if (key) el[key] = value;
  #|  for (const fn of [...(el.__listeners[type] || [])]) fn({ type, target: el });
  #|}

///|
extern "js" fn sysview_listener_count_js(el : @JsRuntime.Any) -> Int32 =
  #|(el) => Object.values(el.__listeners).reduce((n, xs) => n + xs.length, 0)

///|
fn sysview_fixture() -> (
  DomNativeSurface,
  @UiHost.UiHostSession[Int32],
  Array[(Int32, @UiHostCore.HostEvent)],
) {
  let bundle = make_sysview_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let container : @Dom.Element = @JsRuntime.from_any(
    bundle.get_prop("container"),
  )
  let surface = DomNativeSurface::new(doc, container)
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
  )
  let events : Array[(Int32, @UiHostCore.HostEvent)] = []
  session.set_global_event_sink(Some(fn(id, ev) { events.push((id, ev)) }))
  (surface, session, events)
}

///|
fn sysview_mount(
  surface : DomNativeSurface,
  session : @UiHost.UiHostSession[Int32],
  name : String,
  props : Array[(String, @UiHostCore.HostPropValue)],
) -> (Int32, @JsRuntime.Any) {
  session.begin_batch()
  let id = session.create_node(Custom(name))
  for p in props {
    session.set_raw_prop(id, p.0, p.1)
  }
  session.insert_before(session.root_node().id, id)
  session.end_batch()
  session.flush()
  let el = surface.element_of(session.host_node_of(id).unwrap()).unwrap()
  (id, el.as_any())
}

///|
fn js_str(v : @JsRuntime.Any) -> String {
  v.to_string()
}

///|
test "DomNativeSurface registers native system views (not the fallback)" {
  let (surface, session, _) = sysview_fixture()
  for name in @UiHostCore.system_view_names() {
    assert_true(session.has_native_view(name))
    assert_false(session.is_fallback_view(name))
  }
  // A host define_view after construction still wins.
  surface.define_view(
    "radio",
    @UiHostCore.HostCustomViewSpec::make(create=fn() {
      surface.create_node(VStack)
    }),
  )
  let (_, el) = sysview_mount(surface, session, "radio", [])
  assert_eq(js_str(el.get_prop("tagName")), "DIV")
  session.dispose()
  surface.close()
}

///|
test "Dom text_area: <textarea> value/placeholder, input -> Edit" {
  let (surface, session, events) = sysview_fixture()
  let (id, el) = sysview_mount(surface, session, "text_area", [
    ("value", Str("hello")),
    ("placeholder", Str("Notes")),
  ])
  assert_eq(js_str(el.get_prop("tagName")), "TEXTAREA")
  assert_eq(js_str(el.get_prop("value")), "hello")
  assert_eq(
    js_str(el.call("getAttribute", [@JsRuntime.any("placeholder")])),
    "Notes",
  )
  sysview_fire_js(el, "input", "value", @JsRuntime.any("hello\nworld"))
  assert_eq(events, [(id, Edit("hello\nworld"))])
  session.set_raw_prop(id, "disabled", Bool(true))
  session.flush()
  sysview_fire_js(el, "input", "value", @JsRuntime.any("x"))
  assert_eq(events.length(), 1)
  session.dispose()
  surface.close()
}

///|
test "Dom radio: input[type=radio] stays controlled, click -> Press" {
  let (surface, session, events) = sysview_fixture()
  let (id, label) = sysview_mount(surface, session, "radio", [
    ("title", Str("Option A")),
    ("checked", Bool(false)),
  ])
  assert_eq(js_str(label.get_prop("tagName")), "LABEL")
  let input = label.get_prop("children").get_index(0)
  let span = label.get_prop("children").get_index(1)
  assert_eq(
    js_str(input.call("getAttribute", [@JsRuntime.any("type")])),
    "radio",
  )
  assert_eq(js_str(span.get_prop("textContent")), "Option A")
  sysview_fire_js(input, "click", "checked", @JsRuntime.any(true))
  assert_eq(events, [(id, Press)])
  let checked : Bool = @JsRuntime.from_any(input.get_prop("checked"))
  assert_false(checked)
  session.set_raw_prop(id, "checked", Bool(true))
  session.flush()
  let checked2 : Bool = @JsRuntime.from_any(input.get_prop("checked"))
  assert_true(checked2)
  session.dispose()
  surface.close()
}

///|
test "Dom stepper: input[type=number] min/max/step, input -> clamped ChangeNum" {
  let (surface, session, events) = sysview_fixture()
  let (id, el) = sysview_mount(surface, session, "stepper", [
    ("num_value", Num(150.0)),
    ("min", Num(100.0)),
    ("max", Num(200.0)),
    ("step", Num(5.0)),
  ])
  assert_eq(js_str(el.call("getAttribute", [@JsRuntime.any("type")])), "number")
  assert_eq(js_str(el.call("getAttribute", [@JsRuntime.any("min")])), "100")
  assert_eq(js_str(el.call("getAttribute", [@JsRuntime.any("step")])), "5")
  assert_eq(js_str(el.get_prop("value")), "150")
  sysview_fire_js(el, "input", "valueAsNumber", @JsRuntime.any(155.0))
  sysview_fire_js(el, "input", "valueAsNumber", @JsRuntime.any(999.0))
  sysview_fire_js(el, "input", "valueAsNumber", @JsRuntime.any(0.0 / 0.0))
  assert_eq(events, [(id, ChangeNum(155.0)), (id, ChangeNum(200.0))])
  session.dispose()
  surface.close()
}

///|
test "Dom date_picker: input type follows dateMode, change -> ChangeNum(epoch_ms)" {
  let (surface, session, events) = sysview_fixture()
  let ms = 1709634000000.0 // 2024-03-05T10:20Z
  let (id, el) = sysview_mount(surface, session, "date_picker", [
    ("num_value", Num(ms)),
    ("dateMode", Str("date")),
  ])
  assert_eq(js_str(el.call("getAttribute", [@JsRuntime.any("type")])), "date")
  assert_eq(js_str(el.get_prop("value")), "2024-03-05")
  sysview_fire_js(el, "change", "value", @JsRuntime.any("2024-03-06"))
  sysview_fire_js(el, "change", "value", @JsRuntime.any(""))
  assert_eq(events, [(id, ChangeNum(ms + 86400000.0))])
  session.set_raw_prop(id, "dateModeCode", Num(2.0))
  session.flush()
  assert_eq(
    js_str(el.call("getAttribute", [@JsRuntime.any("type")])),
    "datetime-local",
  )
  assert_eq(js_str(el.get_prop("value")), "2024-03-06T10:20")
  session.dispose()
  surface.close()
}

///|
test "Dom color_well: input[type=color], input -> ChangeStr(#rrggbb)" {
  let (surface, session, events) = sysview_fixture()
  let (id, el) = sysview_mount(surface, session, "color_well", [
    ("value", Str("#0A84FF")),
  ])
  assert_eq(js_str(el.call("getAttribute", [@JsRuntime.any("type")])), "color")
  assert_eq(js_str(el.get_prop("value")), "#0a84ff")
  sysview_fire_js(el, "input", "value", @JsRuntime.any("#FF0000"))
  assert_eq(events, [(id, ChangeStr("#ff0000"))])
  session.dispose()
  surface.close()
}

///|
test "Dom glass_view: backdrop container hosts session children" {
  let (surface, session, _) = sysview_fixture()
  session.begin_batch()
  let glass = session.create_node(Custom("glass_view"))
  session.set_raw_prop(glass, "material", Str("clear"))
  let label = session.create_node(Label)
  session.insert_before(glass, label)
  session.insert_before(session.root_node().id, glass)
  session.end_batch()
  session.flush()
  let el = surface
    .element_of(session.host_node_of(glass).unwrap())
    .unwrap()
    .as_any()
  let cls = js_str(el.get_prop("className"))
  assert_true(cls.contains("uin-glass"))
  assert_true(cls.contains("uin-glass-clear"))
  let n : Int32 = @JsRuntime.from_any(
    el.get_prop("children").get_prop("length"),
  )
  assert_eq(n, 1)
  session.dispose()
  surface.close()
}

///|
test "Dom system view destroy cancels its DOM listeners" {
  let (surface, session, _) = sysview_fixture()
  let (id, el) = sysview_mount(surface, session, "text_area", [])
  assert_true(sysview_listener_count_js(el) > 0)
  session.destroy_node(id)
  session.flush()
  assert_eq(sysview_listener_count_js(el), 0)
  session.dispose()
  surface.close()
}

///|
test "Dom secure_field: __secure toggles input type=password" {
  let (surface, session, _) = sysview_fixture()
  session.begin_batch()
  let tf = session.create_node(TextField)
  session.set_raw_prop(tf, "__secure", Bool(true))
  session.insert_before(session.root_node().id, tf)
  session.end_batch()
  session.flush()
  let el = surface
    .element_of(session.host_node_of(tf).unwrap())
    .unwrap()
    .as_any()
  assert_eq(
    js_str(el.call("getAttribute", [@JsRuntime.any("type")])),
    "password",
  )
  session.set_raw_prop(tf, "__secure", Bool(false))
  session.flush()
  assert_eq(js_str(el.call("getAttribute", [@JsRuntime.any("type")])), "text")
  session.dispose()
  surface.close()
}

///|
test "Dom switch: input[role=switch], controlled_props=checked, controlled click revert, and commands" {
  let (surface, session, events) = sysview_fixture()
  assert_true(session.has_native_view("switch"))
  let (id, label) = sysview_mount(surface, session, "switch", [
    ("title", Str("Notifications")),
    ("checked", Bool(false)),
  ])
  assert_true(session.is_controlled_prop(Custom("switch"), "checked"))
  let input = label.get_prop("children").get_index(0)
  let span = label.get_prop("children").get_index(1)
  assert_eq(
    js_str(input.call("getAttribute", [@JsRuntime.any("type")])),
    "checkbox",
  )
  assert_eq(
    js_str(input.call("getAttribute", [@JsRuntime.any("role")])),
    "switch",
  )
  assert_eq(js_str(span.get_prop("textContent")), "Notifications")
  assert_eq(session.run_op("get_checked", target_id=id), Ok(Bool(false)))

  // Controlled click proposes ChangeBool(true) while keeping native checkbox unchecked.
  sysview_fire_js(input, "click", "checked", @JsRuntime.any(true))
  assert_eq(events, [(id, ChangeBool(true))])
  let checked1 : Bool = @JsRuntime.from_any(input.get_prop("checked"))
  assert_false(checked1)

  // Command set_checked behaves consistently with controlled guard, then parent applies Checked(true).
  assert_eq(
    session.run_op("set_checked", target_id=id, arg=Bool(true)),
    Ok(Bool(false)),
  )
  session.set_raw_prop(id, "checked", Bool(true))
  session.flush()
  let checked2 : Bool = @JsRuntime.from_any(input.get_prop("checked"))
  assert_true(checked2)
  assert_eq(session.run_op("get_checked", target_id=id), Ok(Bool(true)))

  // Disabled switch ignores clicks & commands.
  session.set_raw_prop(id, "disabled", Bool(true))
  session.flush()
  sysview_fire_js(input, "click", "checked", @JsRuntime.any(false))
  let checked3 : Bool = @JsRuntime.from_any(input.get_prop("checked"))
  assert_true(checked3)
  assert_eq(
    session.run_op("set_checked", target_id=id, arg=Bool(false)),
    Ok(Bool(true)),
  )
  assert_eq(events.length(), 2)
  session.dispose()
  surface.close()
}
