///|
extern "js" fn make_mock_dom_js() -> @JsRuntime.Any =
  #|() => {
  #|  const makeEl = (tag) => {
  #|    const classes = new Set();
  #|    const attrs = {};
  #|    const el = {
  #|      tagName: tag.toUpperCase(),
  #|      style: {},
  #|      children: [],
  #|      textContent: "",
  #|      clientWidth: 800,
  #|      clientHeight: 600,
  #|      parentNode: null,
  #|      classList: {
  #|        add: (c) => classes.add(c),
  #|        remove: (c) => classes.delete(c),
  #|        contains: (c) => classes.has(c),
  #|      },
  #|      setAttribute: (k, v) => { attrs[k] = String(v); },
  #|      removeAttribute: (k) => { delete attrs[k]; },
  #|      getAttribute: (k) => (k in attrs ? attrs[k] : null),
  #|      appendChild: (c) => {
  #|        c.parentNode = el;
  #|        el.children.push(c);
  #|        return c;
  #|      },
  #|      insertBefore: (c, ref) => {
  #|        c.parentNode = el;
  #|        const idx = el.children.indexOf(ref);
  #|        if (idx >= 0) el.children.splice(idx, 0, c);
  #|        else el.children.push(c);
  #|        return c;
  #|      },
  #|      remove: () => {
  #|        if (el.parentNode) {
  #|          const i = el.parentNode.children.indexOf(el);
  #|          if (i >= 0) el.parentNode.children.splice(i, 1);
  #|          el.parentNode = null;
  #|        }
  #|      },
  #|      addEventListener: () => {},
  #|      removeEventListener: () => {},
  #|      contains: (other) => other === el || el.children.includes(other),
  #|    };
  #|    Object.defineProperty(el, "className", {
  #|      get: () => Array.from(classes).join(" "),
  #|      set: (v) => {
  #|        classes.clear();
  #|        for (const part of String(v).split(/\s+/)) {
  #|          if (part) classes.add(part);
  #|        }
  #|      },
  #|    });
  #|    return el;
  #|  };
  #|  const head = makeEl("head");
  #|  const body = makeEl("body");
  #|  const container = makeEl("div");
  #|  body.appendChild(container);
  #|  const customEl = makeEl("canvas");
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
  #|  return { doc, container, customEl };
  #|}

///|
test "DomNativeSurface::define_view wires custom_views into host_ops and UiHostSession" {
  let bundle = make_mock_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let container : @Dom.Element = @JsRuntime.from_any(
    bundle.get_prop("container"),
  )
  let custom_el : @Dom.Element = @JsRuntime.from_any(
    bundle.get_prop("customEl"),
  )
  let surface = DomNativeSurface::new(doc, container)
  let created = Ref(0)
  let destroyed = Ref(0)
  let seen_props : Array[String] = []
  surface.define_view(
    "sparkline",
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        created.val += 1
        surface.register_view(custom_el)
      },
      set_prop=fn(_id, prop) {
        match prop {
          @UiHostCore.HostProp::CustomProp(k, Str(v)) =>
            seen_props.push("\{k}=\{v}")
          _ => ()
        }
      },
      destroy=fn(_id) { destroyed.val += 1 },
    ),
  )
  let ops = surface.host_ops()
  assert_true(ops.custom_views.get("sparkline") is Some(_))

  let session = @UiHost.UiHostSession::new(ops, use_engine_layout=false)
  session.begin_batch()
  let nid = session.create_node(Custom("sparkline"))
  session.set_raw_prop(nid, "accent", Str("teal"))
  session.insert_before(session.root_node().id, nid)
  session.end_batch()

  assert_eq(created.val, 1)
  assert_true(seen_props.contains("accent=teal"))
  let child_len : Int32 = @JsRuntime.from_any(
    container.as_any().get_prop("children").get_prop("length"),
  )
  assert_eq(child_len, 1)

  session.destroy_node(nid)
  assert_eq(destroyed.val, 1)
  session.dispose()
  surface.close()
}
