///|
extern "js" fn make_mock_canvas_dom_js() -> @JsRuntime.Any =
  #|() => {
  #|  const calls = [];
  #|  const makeEl = (tag) => {
  #|    const classes = new Set();
  #|    const attrs = {};
  #|    let ctx2d = null;
  #|    const el = {
  #|      tagName: tag.toUpperCase(),
  #|      width: 0,
  #|      height: 0,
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
  #|      appendChild: (c) => { c.parentNode = el; el.children.push(c); return c; },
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
  #|    if (tag.toLowerCase() === "canvas") {
  #|      ctx2d = {
  #|        fillStyle: "",
  #|        strokeStyle: "",
  #|        lineWidth: 1,
  #|        font: "",
  #|        globalAlpha: 1,
  #|        setTransform: (a, b, c, d, e, f) => calls.push(`setTransform(${a},${d})`),
  #|        clearRect: (x, y, w, h) => calls.push(`clearRect(${x},${y},${w},${h})`),
  #|        fillRect: (x, y, w, h) => calls.push(`fillRect(${x},${y},${w},${h})`),
  #|        beginPath: () => calls.push("beginPath"),
  #|        arc: (cx, cy, r) => calls.push(`arc(${cx},${cy},${r})`),
  #|        fill: () => calls.push("fill"),
  #|        fillText: (t, x, y) => calls.push(`fillText(${t},${x},${y})`),
  #|        getImageData: (_x, _y, w, h) => ({ data: new Uint8Array(w * h * 4).fill(77) }),
  #|      };
  #|      el.getContext = (k) => (k === "2d" ? ctx2d : null);
  #|    }
  #|    Object.defineProperty(el, "className", {
  #|      get: () => Array.from(classes).join(" "),
  #|      set: (v) => {
  #|        classes.clear();
  #|        for (const p of String(v).split(/\s+/)) if (p) classes.add(p);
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
  #|  return { doc, container, calls };
  #|}

///|
extern "js" fn dom_canvas_calls_str_js(calls : @JsRuntime.Any) -> String =
  #|(calls) => Array.isArray(calls) ? calls.join("|") : ""

///|
test "HostDom 2D Canvas plugin replays HDB1 onto <canvas> 2d context and supports readback_rgba" {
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

  let events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    match ev {
      Custom(name, args) => events.push("\{id}:\{name}:\{args.length()}")
      _ => ()
    }
  })

  let batch = @UiCanvas.DrawBatchBuilder::new()
  batch.fill_rect(0.0, 0.0, 80.0, 40.0, 0.1, 0.2, 0.9, a=1.0)
  batch.fill_circle(40.0, 20.0, 10.0, 1.0, 0.0, 0.0, a=1.0)
  batch.draw_text("Dom2D", 8.0, 16.0, 14.0, 1.0, 1.0, 1.0, a=1.0)

  session.begin_batch()
  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_raw_prop(canvas, "width", Num(80.0))
  session.set_raw_prop(canvas, "height", Num(40.0))
  session.set_raw_prop(canvas, "scale", Num(1.0))
  session.set_raw_prop(canvas, "batch", Bytes(batch.to_bytes()))
  session.set_node_events(canvas, true)
  session.insert_before(root, canvas)
  session.end_batch()

  assert_eq(events, ["\{canvas}:rendered:3"])
  let log = dom_canvas_calls_str_js(bundle.get_prop("calls"))
  assert_true(log.contains("fillRect(0,0,80,40)"))
  assert_true(log.contains("arc(40,20,10)"))
  assert_true(log.contains("fillText(Dom2D,8,16)"))

  match session.run_op("canvas:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("dom-2d"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected canvas:info")
  }
  match session.run_op("stats", target_id=canvas) {
    Ok(Str(s)) => assert_true(s.contains("\"renders\":1"))
    _ => fail("unexpected stats")
  }
  match session.run_op("readback_rgba", target_id=canvas) {
    Ok(Bytes(bs)) => {
      assert_eq(bs.length(), 80 * 40 * 4)
      assert_eq(bs[0].to_int(), 77)
    }
    _ => fail("unexpected readback_rgba")
  }

  session.dispose()
  surface.close()
}

///|
test "HostDom canvas skips physical_equal and visually_empty batch redraws" {
  let bundle = make_mock_canvas_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let root_el : @Dom.Element = @JsRuntime.from_any(bundle.get_prop("container"))
  let surface = DomNativeSurface::new(doc, root_el)
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
  )
  register_canvas_view(surface, session)

  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_raw_prop(canvas, "width", Num(80.0))
  session.set_raw_prop(canvas, "height", Num(40.0))
  session.set_raw_prop(canvas, "scale", Num(1.0))

  // Two distinct visually-empty batches (state-only save/restore)
  let empty1 = @UiCanvas.DrawBatchBuilder::new()
  empty1.save()
  empty1.restore()
  let b1 = empty1.to_bytes()
  let empty2 = @UiCanvas.DrawBatchBuilder::new()
  empty2.save()
  empty2.restore()
  let b2 = empty2.to_bytes()

  session.begin_batch()
  session.set_raw_prop(canvas, "batch", Bytes(b1))
  session.insert_before(root, canvas)
  session.end_batch()

  // Replacing with an identical/equivalent visually-empty batch must not bump renders
  session.begin_batch()
  session.set_raw_prop(canvas, "batch", Bytes(b2))
  session.end_batch()
  match session.run_op("stats", target_id=canvas) {
    Ok(Str(s)) => assert_true(s.contains("\"renders\":1"))
    _ => fail("unexpected stats after empty batch")
  }

  // Non-empty batch renders once; re-setting the exact same Bytes skips redraw
  let draw = @UiCanvas.DrawBatchBuilder::new()
  draw.fill_rect(0.0, 0.0, 10.0, 10.0, 1.0, 0.0, 0.0, a=1.0)
  let db = draw.to_bytes()
  session.begin_batch()
  session.set_raw_prop(canvas, "batch", Bytes(db))
  session.end_batch()
  session.begin_batch()
  session.set_raw_prop(canvas, "batch", Bytes(db))
  session.end_batch()
  match session.run_op("stats", target_id=canvas) {
    Ok(Str(s)) => assert_true(s.contains("\"renders\":2"))
    _ => fail("unexpected stats after physical_equal batch")
  }

  session.dispose()
  surface.close()
}
