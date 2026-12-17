///|
#derive(Eq)
priv struct MemoChildProps {
  label : String
  ver : Int32
}

///|
#derive(Eq)
priv struct MemoRowItemProps {
  id : Int32
  ver : Int32
}

///|
test "whitebox: SpecMemo reuses SpecNode via physical_equal on memoized subtree and keyed reorder" {
  let child_comp : @Ui.UiComp[MemoChildProps, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "MemoSubtreeChild",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    props_eq=fn(a, b) { a == b },
    view=fn(h, _m) {
      let p = h.props()
      @UiNative.vstack(key="memo-box", [
        @UiNative.label("\{p.label}-\{p.ver}", key="l1"),
        @UiNative.label("static-tail", key="l2"),
      ])
    },
  )
  let root_comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "MemoRoot",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, m) { ctx.set(m) },
    view=fn(h, tick) {
      @UiNative.vstack([
        h
        .child(child_comp, { label: "fixed", ver: 1, }, key="fixed")
        .map(fn(_ : Unit) -> Int32 { 0 }),
        @UiNative.label("tick=\{tick}", key="hdr"),
      ])
    },
  )
  let rt = @Ui.RuntimeContext::new()
  let tree = @Ui.MountedTree::mount(root_comp, (), rt)
  let rn0 = tree.render()
  let (spec0, memo0) = flatten_root_spec_memo(rn0, (None : SpecMemo[Int32]?))
  tree.send(1)
  let rn1 = tree.render()
  let (spec1, _memo1) = flatten_root_spec_memo(rn1, Some(memo0))
  // Outer vstack children[0] is memoized child_comp whose props did not change:
  // lockstep flattening must return the exact same SpecNode reference (physical_equal).
  let root0 = spec0.children[0]
  let root1 = spec1.children[0]
  assert_true(!physical_equal(root0, root1))
  assert_true(physical_equal(root0.children[0], root1.children[0]))
  assert_true(!physical_equal(root0.children[1], root1.children[1]))
  tree.dispose()

  // Keyed reorder across 20 memoized rows preserves SpecNode identity for moved rows.
  let row_comp : @Ui.UiComp[MemoRowItemProps, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "MemoKeyedRowWb",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    props_eq=fn(a, b) { a == b },
    view=fn(h, _m) {
      let p = h.props()
      @UiNative.hstack(key="rk-\{p.id}", [@UiNative.label("row-\{p.id}")])
    },
  )
  let list_comp : @Ui.UiComp[Unit, Array[Int32], Array[Int32], @Ui.NoEnv] = @Ui.UiComp::make(
    "MemoKeyedListWb",
    init=fn(ctx) {
      let xs : Array[Int32] = []
      for i in 0..<20 {
        xs.push(i)
      }
      ctx.set(xs)
    },
    update=fn(ctx, xs) { ctx.set(xs) },
    view=fn(h, ids) {
      let kids : Array[@Ui.ViewNode[Array[Int32], @Ui.NoEnv]] = []
      for id in ids {
        kids.push(
          h
          .child(row_comp, { id, ver: 0, }, key="r-\{id}")
          .map(fn(_ : Unit) -> Array[Int32] { [] }),
        )
      }
      @UiNative.vstack(kids)
    },
  )
  let rt2 = @Ui.RuntimeContext::new()
  let ltree = @Ui.MountedTree::mount(list_comp, (), rt2)
  let lr0 = ltree.render()
  let (ls0, lm0) = flatten_root_spec_memo(lr0, (None : SpecMemo[Int32]?))
  let reversed : Array[Int32] = []
  for i = 19; i >= 0; i = i - 1 {
    reversed.push(i)
  }
  ltree.send(reversed)
  let lr1 = ltree.render()
  let (ls1, _lm1) = flatten_root_spec_memo(lr1, Some(lm0))
  for i in 0..<20 {
    assert_true(
      physical_equal(
        ls0.children[0].children[i],
        ls1.children[0].children[19 - i],
      ),
    )
  }
  ltree.dispose()
}

///|
#derive(Eq)
priv struct EmitCardProps {
  tag : String
  ver : Int32
}

///|
test "SpecMemo preserves 0 set_prop on unchanged memoized subtree and keeps RDynText, dyn_attrs, on_emit, keep_alive live" {
  let g = @Reactive.Graph::new()
  let dyn_sig = g.signal("live-0")
  let dyn_attr_sig = g.signal("0.5")
  let mut set_props_total = 0
  let props_by_id : Map[Int32, Map[String, NativeProp]] = Map([(0, Map([]))])
  let children_map : Map[Int32, Array[Int32]] = Map([(0, [])])
  let parent_map : Map[Int32, Int32] = Map([])
  let listeners : Map[Int32, (@UiHostCore.HostEvent) -> Unit] = Map([])
  let mut next_id : Int32 = 1
  fn unlink(id : Int32) -> Unit {
    match parent_map.get(id) {
      Some(pid) => {
        match children_map.get(pid) {
          Some(arr) =>
            for i in 0..<arr.length() {
              if arr[i] == id {
                ignore(arr.remove(i))
                break
              }
            }
          None => ()
        }
        parent_map.remove(id)
      }
      None => ()
    }
  }
  let host : HostOps[Int32] = HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_k) {
      let id = next_id
      next_id += 1
      children_map[id] = []
      props_by_id[id] = Map([])
      id
    },
    insert_before=fn(p, c, b) {
      unlink(c)
      let arr = children_map.get(p).unwrap()
      let mut idx = arr.length()
      match b {
        Some(a) =>
          for i in 0..<arr.length() {
            if arr[i] == a {
              idx = i
              break
            }
          }
        None => ()
      }
      arr.insert(idx, c)
      parent_map[c] = p
    },
    detach_node=fn(c) { unlink(c) },
    destroy_node=fn(c) {
      unlink(c)
      children_map.remove(c)
      props_by_id.remove(c)
      listeners.remove(c)
    },
    set_prop=fn(id, prop) {
      set_props_total += 1
      match props_by_id.get(id) {
        Some(m) => m[prop.key()] = prop
        None => ()
      }
    },
    set_listener=fn(id, cb) {
      match cb {
        Some(f) => listeners[id] = f
        None => listeners.remove(id)
      }
    },
  )

  let emitted : Array[String] = []
  let memo_card : @Ui.UiEmitComp[EmitCardProps, Unit, Int32, String, @Ui.NoEnv] = @Ui.UiEmitComp::make(
    "MemoLiveCard",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _m) { ctx.emit("clicked:\{ctx.props().tag}") },
    props_eq=fn(a, b) { a == b },
    view=fn(_h, _m) {
      @UiNative.vstack(key="card-box", [
        @UiNative.dyn_label(fn() { dyn_sig.get() }),
        @UiNative.bind_opacity(
          @UiNative.button("Tap", on_press=1, testid="card-btn"),
          fn() { if dyn_attr_sig.get() == "0.5" { 0.5 } else { 0.8 } },
        ),
        @Ui.ViewBuilder::make("ui:vstack")
        .prop_bool("keep_alive", true)
        .prop_str("testid", "ka-box")
        .to_node(),
      ])
    },
  )

  let root_comp : @Ui.UiComp[
    Unit,
    (Int32, Bool),
    (Int32, Bool, String),
    @Ui.NoEnv,
  ] = @Ui.UiComp::make(
    "MemoHostRoot",
    init=fn(ctx) { ctx.set((0, true)) },
    update=fn(ctx, msg) {
      match msg {
        (tick, show_ka, note) => {
          if !note.is_empty() {
            emitted.push(note)
          }
          ctx.set((tick, show_ka))
        }
      }
    },
    view=fn(h, st) {
      let (tick, show_card) = st
      @UiNative.vstack([
        @UiNative.label("hdr-\{tick}", testid="hdr-lbl"),
        if show_card {
          h.child_on(
            memo_card,
            { tag: "t-\{tick % 2 == 0}", ver: 1, },
            on_emit=fn(ev) { Some((tick, show_card, "r\{tick}:" + ev)) },
            key="card",
          )
        } else {
          @Ui.ViewNode::empty()
        },
      ])
    },
  )

  let root = mount_root_host(host, root_comp, (), graph=g, auto_flush=true)
  root.flush()
  assert_eq(emitted, [])

  // Update tick 0 -> 2 (tag stays "t-true"): memoized card SpecNode is reused,
  // ONLY hdr-lbl receives set_prop (exactly 1 set_prop!).
  set_props_total = 0
  root.send((2, true, ""))
  assert_eq(set_props_total, 1)

  // Live RDynText and dyn_attrs inside memoized card continue reacting to signal changes.
  set_props_total = 0
  ignore(dyn_sig.set("live-1"))
  ignore(dyn_attr_sig.set("0.8"))
  assert_true(set_props_total >= 2)

  // Verify on_emit closure sees updated tick=2 when button is pressed.
  let mut btn_id : Int32 = -1
  for id, pm in props_by_id {
    if pm.get("testid") == Some(TestId("card-btn")) {
      btn_id = id
      break
    }
  }
  assert_true(btn_id > 0)
  listeners.get(btn_id).unwrap()(@UiHostCore.HostEvent::Press)
  root.flush()
  assert_eq(emitted, ["r2:clicked:t-true"])

  // Toggle keep_alive subtree off and back on, then dispose + reload cleanly.
  root.send((3, false, ""))
  root.send((4, true, ""))
  let snap = root.export_state_json()
  root.reload_state_json(snap)
  root.dispose()
}
