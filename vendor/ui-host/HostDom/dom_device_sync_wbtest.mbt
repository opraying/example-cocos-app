///|
/// Install stub `matchMedia` / `getComputedStyle` / `MutationObserver` /
/// window listeners on `globalThis` plus a mock document whose
/// `visibilityState` / `hasFocus()` read a mutable `env`.
extern "js" fn make_env_mock_js() -> @JsRuntime.Any =
  #|() => {
  #|  const env = { dark: false, reduce: false, contrast: false, dir: "ltr", hidden: false, focused: true };
  #|  const listeners = new Map();
  #|  const add = (key, fn) => {
  #|    if (!listeners.has(key)) listeners.set(key, new Set());
  #|    listeners.get(key).add(fn);
  #|  };
  #|  const remove = (key, fn) => {
  #|    const set = listeners.get(key);
  #|    if (set) set.delete(fn);
  #|  };
  #|  const saved = {};
  #|  for (const k of ["matchMedia", "getComputedStyle", "MutationObserver", "addEventListener", "removeEventListener"]) {
  #|    saved[k] = Object.prototype.hasOwnProperty.call(globalThis, k) ? { v: globalThis[k] } : null;
  #|  }
  #|  const mqMatches = (q) => {
  #|    if (q === "(prefers-color-scheme: dark)") return env.dark;
  #|    if (q === "(prefers-reduced-motion: reduce)") return env.reduce;
  #|    if (q === "(prefers-contrast: more)") return env.contrast;
  #|    return false;
  #|  };
  #|  globalThis.matchMedia = (q) => ({
  #|    get matches() { return mqMatches(q); },
  #|    addEventListener: (t, fn) => add("mq:" + q, fn),
  #|    removeEventListener: (t, fn) => remove("mq:" + q, fn),
  #|  });
  #|  globalThis.getComputedStyle = () => ({ direction: env.dir });
  #|  globalThis.MutationObserver = class {
  #|    constructor(fn) { this.fn = fn; }
  #|    observe() { add("mutation", this.fn); }
  #|    disconnect() { remove("mutation", this.fn); }
  #|  };
  #|  globalThis.addEventListener = (t, fn) => add("win:" + t, fn);
  #|  globalThis.removeEventListener = (t, fn) => remove("win:" + t, fn);
  #|  const makeEl = (tag) => {
  #|    const attrs = {};
  #|    const classes = new Set();
  #|    const el = {
  #|      tagName: tag.toUpperCase(),
  #|      style: {},
  #|      children: [],
  #|      clientWidth: 640,
  #|      clientHeight: 480,
  #|      classList: { add: (c) => classes.add(c), remove: (c) => classes.delete(c), contains: (c) => classes.has(c) },
  #|      setAttribute: (k, v) => { attrs[k] = String(v); },
  #|      removeAttribute: (k) => { delete attrs[k]; },
  #|      getAttribute: (k) => (k in attrs ? attrs[k] : null),
  #|      appendChild: (c) => { el.children.push(c); return c; },
  #|      addEventListener: () => {},
  #|      removeEventListener: () => {},
  #|    };
  #|    Object.defineProperty(el, "className", { get: () => Array.from(classes).join(" "), set: () => {} });
  #|    return el;
  #|  };
  #|  const container = makeEl("div");
  #|  const doc = {
  #|    head: makeEl("head"),
  #|    body: makeEl("body"),
  #|    documentElement: makeEl("html"),
  #|    getElementById: () => null,
  #|    createElement: (tag) => makeEl(tag),
  #|    get hidden() { return env.hidden; },
  #|    get visibilityState() { return env.hidden ? "hidden" : "visible"; },
  #|    hasFocus: () => env.focused,
  #|    addEventListener: (t, fn) => add("doc:" + t, fn),
  #|    removeEventListener: (t, fn) => remove("doc:" + t, fn),
  #|  };
  #|  const restore = () => {
  #|    for (const k of Object.keys(saved)) {
  #|      if (saved[k]) globalThis[k] = saved[k].v;
  #|      else delete globalThis[k];
  #|    }
  #|  };
  #|  const fire = (key) => {
  #|    for (const fn of Array.from(listeners.get(key) || [])) fn();
  #|  };
  #|  const count = () => {
  #|    let n = 0;
  #|    for (const set of listeners.values()) n += set.size;
  #|    return n;
  #|  };
  #|  return { env, doc, container, restore, fire, count };
  #|}

///|
extern "js" fn env_mock_set_js(
  mock : @JsRuntime.Any,
  key : String,
  value : @JsRuntime.Any,
) -> Unit =
  #|(mock, key, value) => { mock.env[key] = value; }

///|
extern "js" fn env_mock_fire_js(mock : @JsRuntime.Any, key : String) -> Unit =
  #|(mock, key) => mock.fire(key)

///|
extern "js" fn env_mock_count_js(mock : @JsRuntime.Any) -> Int32 =
  #|(mock) => mock.count()

///|
extern "js" fn env_mock_restore_js(mock : @JsRuntime.Any) -> Unit =
  #|(mock) => mock.restore()

///|
test "dom_env_device_changes maps a browser env snapshot onto the hub" {
  let hub = @UiHostCore.HostDeviceHub::new()
  let base : DomEnvSnapshot = {
    dark: true,
    reduce_motion: true,
    high_contrast: true,
    rtl: true,
    hidden: false,
    focused: false,
  }
  hub.apply_all(dom_env_device_changes(base, hub.state().accessibility))
  let st = hub.state()
  assert_eq(st.color_scheme, Dark)
  assert_true(st.accessibility.reduce_motion)
  assert_true(st.accessibility.high_contrast)
  assert_eq(st.direction, Rtl)
  assert_eq(st.app_state, Inactive)
  assert_false(hub.window_active())
  hub.apply_all(
    dom_env_device_changes(
      { ..base, focused: true, },
      hub.state().accessibility,
    ),
  )
  assert_eq(hub.state().app_state, Active)
  assert_true(hub.window_active())
  hub.apply_all(
    dom_env_device_changes(
      { ..base, focused: true, hidden: true, },
      hub.state().accessibility,
    ),
  )
  assert_eq(hub.state().app_state, Background)
  assert_false(hub.window_active())
}

///|
test "attach_device_hub follows matchMedia, direction, visibility and focus; close unsubscribes" {
  let mock = make_env_mock_js()
  let doc : @Dom.Document = @JsRuntime.from_any(mock.get_prop("doc"))
  let container : @Dom.Element = @JsRuntime.from_any(mock.get_prop("container"))
  let surface = DomNativeSurface::new(doc, container)
  let hub = @UiHostCore.HostDeviceHub::new()
  hub.set_app_state(Background)
  surface.attach_device_hub(hub)
  assert_eq(hub.state().color_scheme, Light)
  assert_eq(hub.state().direction, Ltr)
  assert_eq(hub.state().app_state, Active)
  assert_true(hub.window_active())
  assert_true(env_mock_count_js(mock) > 0)

  env_mock_set_js(mock, "dark", @JsRuntime.any(true))
  env_mock_fire_js(mock, "mq:(prefers-color-scheme: dark)")
  assert_eq(hub.state().color_scheme, Dark)

  env_mock_set_js(mock, "reduce", @JsRuntime.any(true))
  env_mock_fire_js(mock, "mq:(prefers-reduced-motion: reduce)")
  assert_true(hub.state().accessibility.reduce_motion)
  env_mock_set_js(mock, "contrast", @JsRuntime.any(true))
  env_mock_fire_js(mock, "mq:(prefers-contrast: more)")
  assert_true(hub.state().accessibility.high_contrast)

  env_mock_set_js(mock, "dir", @JsRuntime.any("rtl"))
  env_mock_fire_js(mock, "mutation")
  assert_eq(hub.state().direction, Rtl)

  env_mock_set_js(mock, "focused", @JsRuntime.any(false))
  env_mock_fire_js(mock, "win:blur")
  assert_eq(hub.state().app_state, Inactive)
  assert_false(hub.window_active())

  env_mock_set_js(mock, "hidden", @JsRuntime.any(true))
  env_mock_fire_js(mock, "doc:visibilitychange")
  assert_eq(hub.state().app_state, Background)

  env_mock_set_js(mock, "hidden", @JsRuntime.any(false))
  env_mock_set_js(mock, "focused", @JsRuntime.any(true))
  env_mock_fire_js(mock, "win:focus")
  assert_eq(hub.state().app_state, Active)
  assert_true(hub.window_active())

  // A forced `data-uin-theme` wins over `prefers-color-scheme`.
  surface.set_theme("light")
  assert_eq(hub.state().color_scheme, Light)
  surface.set_theme("system")
  assert_eq(hub.state().color_scheme, Dark)

  surface.close()
  assert_eq(env_mock_count_js(mock), 0)
  env_mock_set_js(mock, "dark", @JsRuntime.any(false))
  env_mock_fire_js(mock, "mq:(prefers-color-scheme: dark)")
  assert_eq(hub.state().color_scheme, Dark)
  env_mock_restore_js(mock)
}
