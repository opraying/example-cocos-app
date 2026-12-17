///|
test "extreme load: 5000-node mount + 1000-signal fanout + incremental update" {
  let g = @Reactive.Graph::new()
  let sigs = Array::makei(1000, fn(i) { g.signal("v-\{i}") })
  let pending : Array[() -> Unit] = []
  let mut next_id : Int32 = 1
  let mut creates : Int32 = 0
  let mut destroys : Int32 = 0
  let mut prop_writes : Int32 = 0
  let mut renders : Int32 = 0

  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_k) {
      let id = next_id
      next_id += 1
      creates += 1
      id
    },
    insert_before=fn(_p, _c, _a) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { destroys += 1 },
    set_prop=fn(_n, _p) { prop_writes += 1 },
    set_listener=fn(_n, _l) { () },
    schedule_flush=fn(cb) { pending.push(cb) },
    commit=fn() { () },
  )

  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "Extreme5000",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) { ctx.set(msg) },
    view=fn(_ctx, m) {
      renders += 1
      // 1,000 rows * 5 nodes = 5,000 nodes (+ root VStack = 5,001)
      let rows : Array[@Ui.ViewNode[Int32, @Ui.NoEnv]] = Array(capacity=1000)
      for i = 0; i < 1000; i = i + 1 {
        let sg = sigs[i]
        let title = if i == 0 { "hdr-\{m}" } else { "row-\{i}" }
        rows.push(
          @UiNative.hstack(key="r-\{i}", [
            @UiNative.label(title),
            @UiNative.dyn_label(fn() { sg.get() }),
            @UiNative.label("sub-\{i}"),
            @UiNative.vstack([]),
          ]),
        )
      }
      @UiNative.vstack(rows)
    },
  )

  let root = @UiNativeReconciler.mount_root(
    host,
    comp,
    (),
    graph=g,
    auto_flush=false,
  )
  assert_eq(creates, 5001)
  assert_eq(renders, 1)

  // 1,000-signal fanout coalesces into a single scheduled flush & updates without VDOM re-render
  prop_writes = 0
  for i = 0; i < 1000; i = i + 1 {
    ignore(sigs[i].set("u-\{i}"))
  }
  assert_true(root.needs_flush())
  assert_eq(pending.length(), 1)
  pending[0]()
  pending.clear()
  assert_false(root.needs_flush())
  assert_eq(prop_writes, 1000)
  assert_eq(renders, 1)

  // Incremental VDOM update
  prop_writes = 0
  root.send(1)
  assert_true(root.needs_flush())
  root.flush()
  pending.clear()
  assert_false(root.needs_flush())
  assert_eq(prop_writes, 1)
  assert_eq(renders, 2)

  root.dispose()
  assert_eq(creates, destroys)
}
