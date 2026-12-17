// Differential parity tests for the hot-path rewrites in `v_layout_of`,
// `ViewNode::text_of`, `ViewBuilder::bool_attr` and `eval_field_errors`.
// Each `ref_*` function is a verbatim copy of the previous implementation.

///|
fn ref_v_layout_of(
  model : VirtualizerModel,
  props : VirtualizerProps,
) -> VirtualLayoutData {
  let count = v_count_of(props)
  let flow = props.layout != Absolute
  let lanes = if flow { v_max_i(1, model.lanes_val) } else { 1 }
  let gap = if flow { model.gap_val } else { 0.0 }
  let rows = v_ceil_div(count, lanes)
  let estimate = if props.measure && !model.sizes_map.is_empty() {
    let mut sum = 0.0
    let mut n = 0
    for _, sz in model.sizes_map {
      sum += sz
      n += 1
    }
    sum / n.to_double()
  } else {
    props.item_size
  }
  let offsets : Array[Double] = Array(capacity=rows + 1)
  offsets.push(0.0)
  for row in 0..<rows {
    let mut size = 0.0
    let row_end = v_min_i(count, (row + 1) * lanes)
    for index in (row * lanes)..<row_end {
      let given : Double? = match props.sizes {
        Some(szs) =>
          if index >= 0 && index < szs.length() {
            Some(szs[index])
          } else {
            None
          }
        None => None
      }
      let item = if props.measure {
        match model.sizes_map.get(Virtualizer::size_key(props, index)) {
          Some(measured) => measured
          None =>
            match given {
              Some(g) => g
              None => estimate
            }
        }
      } else {
        match given {
          Some(g) => g
          None => props.item_size
        }
      }
      if item > size {
        size = item
      }
    }
    offsets.push(offsets[row] + size + gap)
  }
  let total = if rows == 0 { 0.0 } else { offsets[rows] - gap }
  { count, lanes, gap, rows, offsets, total, }
}

///|
fn ref_collect_vnode_text(node : VNode[Unit], buf : StringBuilder) -> Unit {
  match node {
    Empty => ()
    Text(s) => buf.write_string(s)
    DynText(g) => buf.write_string(g())
    Fragment(items) =>
      for c in items {
        ref_collect_vnode_text(c, buf)
      }
    Element(children~, ..) =>
      for c in children {
        ref_collect_vnode_text(c, buf)
      }
    Child(_) => ()
    BoundPlace(fallback~, ..) =>
      match fallback {
        Some(fb) => ref_collect_vnode_text(fb, buf)
        None => ()
      }
    ClientOnly(child~, ..) => ref_collect_vnode_text(child, buf)
  }
}

///|
fn[Msg, R] ref_text_of(v : ViewNode[Msg, R]) -> String {
  let buf = StringBuilder()
  ref_collect_vnode_text(map_vnode(v.raw, fn(_) { () }), buf)
  buf.to_string()
}

///|
/// Conditionally set (`""`) or remove a boolean HTML attribute.
fn[Msg, R] ref_bool_attr(
  b : ViewBuilder[Msg, R],
  name : String,
  present : Bool,
) -> ViewBuilder[Msg, R] {
  if present {
    b.attr(name, "")
  } else {
    let kept : Array[(String, String)] = []
    for pair in b.attrs {
      if pair.0 != name {
        kept.push(pair)
      }
    }
    b.attrs.clear()
    for pair in kept {
      b.attrs.push(pair)
    }
    b
  }
}

///|
fn ref_eval_field_errors(f : FormFieldDef, value : String) -> Array[String] {
  let errs : Array[String] = []
  let trimmed = value.trim().to_owned()
  match f.required_msg {
    Some(msg) if trimmed == "" => {
      errs.push(msg)
      return errs
    }
    _ => ()
  }
  if trimmed != "" || f.required_msg is None {
    for rule in f.rules {
      match (rule.check)(value) {
        Some(msg) => errs.push(msg)
        None => ()
      }
    }
  }
  errs
}

///|
priv struct PRng {
  mut s : UInt64
}

///|
fn PRng::next(self : PRng, n : Int32) -> Int32 {
  self.s = self.s * 6364136223846793005UL + 1442695040888963407UL
  ((self.s >> 33).to_int() & 0x7fffffff) % n
}

///|
fn PRng::pick(self : PRng, xs : Array[String]) -> String {
  xs[self.next(xs.length())]
}

///|
fn assert_layout_eq(a : VirtualLayoutData, b : VirtualLayoutData) -> Unit raise {
  assert_eq(a.count, b.count)
  assert_eq(a.lanes, b.lanes)
  assert_eq(a.gap, b.gap)
  assert_eq(a.rows, b.rows)
  assert_eq(a.total, b.total)
  assert_eq(a.offsets.length(), b.offsets.length())
  for i, x in a.offsets {
    assert_eq(x, b.offsets[i])
  }
}

///|
test "v_layout_of matches the per-item string-key reference" {
  let rng = { s: 7, }
  let key_pool = [
    "0", "1", "2", "7", "9", "10", "11", "19", "25", "39", "40", "41", "99", "007",
    "01", "-1", "+3", " 4", "4 ", "1e2", "", "a", "k3", "2147483647", "2147483648",
    "99999999999", "\u{663}",
  ]
  for iter in 0..<3000 {
    let count = rng.next(45)
    let use_keys = rng.next(4) == 0
    let keys = Array::makei(count, fn(i) {
      if rng.next(2) == 0 {
        "k\{i}"
      } else {
        i.to_string()
      }
    })
    let sizes = Array::makei(rng.next(count + 3), fn(i) {
      (i % 5).to_double() * 3.5 + 1.0
    })
    let props = VirtualizerProps::make(
      count~,
      item_size=10.0 + rng.next(4).to_double(),
      sizes?=if rng.next(2) == 0 { Some(sizes[:]) } else { None },
      measure=rng.next(5) != 0,
      keys?=if use_keys { Some(keys[:]) } else { None },
      layout=if rng.next(3) == 0 { Absolute } else { Flow },
    )
    let m : Map[String, Double] = Map([])
    for _ in 0..<rng.next(30) {
      let k = if rng.next(3) == 0 && count > 0 {
        keys[rng.next(count)]
      } else if rng.next(2) == 0 {
        rng.next(count + 5).to_string()
      } else {
        rng.pick(key_pool)
      }
      m[k] = 5.0 + rng.next(40).to_double()
    }
    let model : VirtualizerModel = {
      ..Virtualizer::init(props),
      sizes_map: m,
      lanes_val: rng.next(4),
      gap_val: rng.next(3).to_double(),
    }
    assert_layout_eq(v_layout_of(model, props), ref_v_layout_of(model, props)) catch {
      e => fail("iter \{iter}: \{e}")
    }
  }
}

///|
test "v_parse_index accepts exactly canonical in-range decimal indices" {
  for i in 0..<1200 {
    assert_eq(
      v_parse_index(i.to_string(), 1000),
      if i < 1000 {
        Some(i)
      } else {
        None
      },
    )
  }
  for
    s in [
      "", "00", "01", "-1", "+1", "1 ", "a", "1a", "99999999999", "2147483648",
    ] {
    assert_eq(v_parse_index(s, 2147483647), None)
  }
  assert_eq(v_parse_index("2147483646", 2147483647), Some(2147483646))
}

///|
fn gen_vnode(rng : PRng, depth : Int32) -> VNode[Int32] {
  let texts = ["", "a", "héllo", "😀", "<&>", " x "]
  match rng.next(if depth > 3 { 3 } else { 6 }) {
    0 => Empty
    1 => Text(rng.pick(texts))
    2 => {
      let t = rng.pick(texts)
      DynText(fn() { t + "!" })
    }
    3 =>
      Fragment(Array::makei(rng.next(4), fn(_) { gen_vnode(rng, depth + 1) }))
    4 =>
      BoundPlace(
        slot_name="s",
        item_key=None,
        fallback=if rng.next(2) == 0 {
          Some(gen_vnode(rng, depth + 1))
        } else {
          None
        },
      )
    _ => {
      let b : ViewBuilder[Int32, NoEnv] = ViewBuilder::make("div")
      b
      .on_click(depth)
      .children(
        Array::makei(rng.next(4), fn(_) {
          { raw: gen_vnode(rng, depth + 1), phantom: None, }
        }),
      ).raw
    }
  }
}

///|
test "ViewNode::text_of matches the map_vnode-copy reference" {
  let rng = { s: 11, }
  for _ in 0..<2000 {
    let v : ViewNode[Int32, NoEnv] = { raw: gen_vnode(rng, 0), phantom: None, }
    assert_eq(v.text_of(), ref_text_of(v))
  }
}

///|
test "ViewBuilder::bool_attr compacts in place like the copy-back reference" {
  let rng = { s: 3, }
  let names = ["a", "b", "c", "hidden", "disabled"]
  for _ in 0..<3000 {
    let x : ViewBuilder[Int32, NoEnv] = ViewBuilder::make("p")
    let y : ViewBuilder[Int32, NoEnv] = ViewBuilder::make("p")
    for _ in 0..<rng.next(12) {
      let name = rng.pick(names)
      match rng.next(3) {
        0 => {
          // duplicates on purpose: bool_attr(false) must drop every copy
          x.attrs.push((name, "v"))
          y.attrs.push((name, "v"))
        }
        1 => {
          ignore(x.attr(name, "w"))
          ignore(y.attr(name, "w"))
        }
        _ => {
          let present = rng.next(2) == 0
          let attrs_before = x.attrs
          let x2 = x.bool_attr(name, present)
          assert_true(physical_equal(x2.attrs, attrs_before))
          ignore(ref_bool_attr(y, name, present))
        }
      }
      assert_eq(x.attrs, y.attrs)
    }
  }
}

///|
test "eval_field_errors matches the trimmed-copy reference" {
  let rng = { s: 5, }
  let values = [
    "", " ", "\t\n", "ab", " abc ", "abcdef", "  x  ", "😀😀", "a@b.c",
  ]
  let rules = [
    FormRule::min_length(3),
    FormRule::max_length(4),
    FormRule::email(),
    FormRule::custom(fn(v) {
      if v.contains(" ") {
        Some("space")
      } else {
        None
      }
    }),
  ]
  for _ in 0..<2000 {
    let rs = Array::makei(rng.next(4), fn(_) { rules[rng.next(rules.length())] })
    let f = if rng.next(2) == 0 {
      form_field("f", required="req", rules=rs)
    } else {
      form_field("f", rules=rs)
    }
    let v = rng.pick(values)
    assert_eq(eval_field_errors(f, v), ref_eval_field_errors(f, v))
  }
}

///|
priv suberror PerfDepthErr

///|
test "sync_self_queries avoids quadratic query arg evaluations during render" {
  let arg_evals = Ref(0)
  let data_q : BoundQuery[Int32, Int32, PerfDepthErr] = BoundQuery::make_sync(
    "depth/q",
    fn(arg) { arg + 1 },
  )
  let q_slot = data_q.slot("depth-q", fn(_props : Int32, model : Int32) {
    arg_evals.val += 1
    Some(model)
  })
  let leaf : UiComp[Int32, Int32, Int32, NoEnv] = UiComp::make(
    "Leaf",
    init=fn(ctx) { ctx.set(ctx.props()) },
    update=fn(ctx, msg) { ctx.set(ctx.model() + msg) },
    queries=[q_slot.decl()],
    view=fn(h, _m) {
      let v = q_slot.read(h).value().unwrap_or(0)
      h.text("leaf:\{v}")
    },
  ).provide_query(data_q)
  let mid : UiComp[Int32, Int32, Int32, NoEnv] = UiComp::make(
    "Mid",
    init=fn(ctx) { ctx.set(ctx.props()) },
    update=fn(ctx, msg) { ctx.set(ctx.model() + msg) },
    view=fn(h, m) { h.child(leaf, m) },
  )
  let root : UiComp[Int32, Int32, Int32, NoEnv] = UiComp::make(
    "Root",
    init=fn(ctx) { ctx.set(ctx.props()) },
    update=fn(ctx, msg) { ctx.set(ctx.model() + msg) },
    view=fn(h, m) { h.child(mid, m) },
  )
  let tree = MountedTree::mount(root, 1, RuntimeContext::new())
  ignore(tree.render())
  let evals_before_render = arg_evals.val
  arg_evals.val = 0
  // Re-rendering from root must evaluate Leaf's query args once during its own render (O(N)),
  // not 3x across Root -> Mid -> Leaf under recursive sync_queries.
  ignore(tree.render())
  assert_true(evals_before_render > 0)
  assert_eq(arg_evals.val, 1)
  tree.dispose()
}
