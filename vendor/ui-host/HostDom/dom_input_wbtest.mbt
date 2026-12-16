///|
/// Finds the first `<canvas>` under the mock container and records the
/// listeners added to it from now on.
extern "js" fn dom_input_tap_canvas_js(
  container : @JsRuntime.Any,
) -> @JsRuntime.Any =
  #|(container) => {
  #|  const find = (el) => {
  #|    if (el.tagName === "CANVAS") return el;
  #|    for (const c of el.children || []) { const f = find(c); if (f) return f; }
  #|    return null;
  #|  };
  #|  const el = find(container);
  #|  const on = new Map();
  #|  el.addEventListener = (k, fn, opts) => {
  #|    on.set(k, fn);
  #|    const sig = opts && opts.signal;
  #|    if (sig) sig.addEventListener("abort", () => { if (on.get(k) === fn) on.delete(k); });
  #|  };
  #|  el.removeEventListener = (k) => { on.delete(k); };
  #|  el.getBoundingClientRect = () => ({ left: 10, top: 20, width: 80, height: 40 });
  #|  let prevented = 0;
  #|  const fire = (k, ev) => {
  #|    const fn = on.get(k);
  #|    if (!fn) return false;
  #|    fn({ ...ev, preventDefault: () => { prevented += 1; } });
  #|    return true;
  #|  };
  #|  return { el, fire, prevented: () => prevented, count: () => on.size };
  #|}

///|
extern "js" fn dom_input_fire_js(
  tap : @JsRuntime.Any,
  kind : String,
  ev : String,
) -> Bool =
  #|(tap, kind, ev) => tap.fire(kind, JSON.parse(ev))

///|
extern "js" fn dom_input_prevented_js(tap : @JsRuntime.Any) -> Int32 =
  #|(tap) => tap.prevented()

///|
extern "js" fn dom_input_listener_count_js(tap : @JsRuntime.Any) -> Int32 =
  #|(tap) => tap.count()

///|
test "input_enabled turns DOM pointer, wheel and key events into one input stream" {
  let bundle = make_mock_canvas_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let container : @Dom.Element = @JsRuntime.from_any(
    bundle.get_prop("container"),
  )
  let surface = DomNativeSurface::new(doc, container)
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
  )
  register_canvas_view(surface, session)
  let got : Array[@UiHostCore.InputEvent] = []
  let _ = session.add_global_event_sink(fn(_id, ev) {
    match ev.as_input() {
      Some(e) => got.push(e)
      None => ()
    }
  })
  session.begin_batch()
  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_raw_prop(canvas, "width", Num(80.0))
  session.set_raw_prop(canvas, "height", Num(40.0))
  session.set_node_events(canvas, true)
  session.insert_before(root, canvas)
  session.end_batch()
  let tap = dom_input_tap_canvas_js(bundle.get_prop("container"))
  session.begin_batch()
  session.set_raw_prop(canvas, "input_enabled", Bool(true))
  session.end_batch()
  assert_true(dom_input_listener_count_js(tap) >= 10)
  assert_true(
    dom_input_fire_js(
      tap, "pointerdown", "{\"clientX\":30,\"clientY\":25,\"button\":0,\"detail\":2,\"shiftKey\":true,\"timeStamp\":5}",
    ),
  )
  assert_true(
    dom_input_fire_js(tap, "pointermove", "{\"clientX\":40,\"clientY\":26}"),
  )
  // Vertical wheels scroll the page (`input_wheel` defaults to horizontal).
  assert_true(
    dom_input_fire_js(
      tap, "wheel", "{\"clientX\":40,\"clientY\":26,\"deltaX\":0,\"deltaY\":30,\"deltaMode\":0}",
    ),
  )
  assert_eq(dom_input_prevented_js(tap), 0)
  assert_true(
    dom_input_fire_js(
      tap, "wheel", "{\"clientX\":40,\"clientY\":26,\"deltaX\":24,\"deltaY\":2,\"deltaMode\":0}",
    ),
  )
  // A pinch arrives as a ctrlKey wheel.
  assert_true(
    dom_input_fire_js(
      tap, "wheel", "{\"clientX\":40,\"clientY\":26,\"deltaY\":-10,\"deltaMode\":0,\"ctrlKey\":true}",
    ),
  )
  assert_true(dom_input_fire_js(tap, "keydown", "{\"key\":\"ArrowLeft\"}"))
  assert_eq(dom_input_prevented_js(tap), 3)
  let none = @UiHostCore.InputModifiers::none()
  // The stream enters the node before the first press over it.
  assert_eq(got, [
    Pointer({
      phase: Enter,
      x: 20.0,
      y: 5.0,
      button: 0,
      pressed: false,
      clicks: 0,
      mods: { ..none, shift: true, },
      time_ms: 5.0,
    }),
    Pointer({
      phase: Down,
      x: 20.0,
      y: 5.0,
      button: 0,
      pressed: true,
      clicks: 2,
      mods: { ..none, shift: true, },
      time_ms: 5.0,
    }),
    Pointer({
      phase: Move,
      x: 30.0,
      y: 6.0,
      button: 0,
      pressed: true,
      clicks: 0,
      mods: none,
      time_ms: 0.0,
    }),
    Wheel({
      x: 30.0,
      y: 6.0,
      dx: -24.0,
      dy: -2.0,
      precise: true,
      momentum: false,
      phase: Move,
      mods: none,
      time_ms: 0.0,
    }),
    Magnify({ x: 30.0, y: 6.0, delta: 0.1, phase: Move, time_ms: 0.0, }),
    Key({ key: "ArrowLeft", down: true, repeat: false, mods: none, }),
  ])
  session.begin_batch()
  session.set_raw_prop(canvas, "input_enabled", Bool(false))
  session.end_batch()
  assert_eq(dom_input_listener_count_js(tap), 0)
}
