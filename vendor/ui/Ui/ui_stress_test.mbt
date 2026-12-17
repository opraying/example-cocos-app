///|
test "stress: RuntimeContext::log stays bounded at 512 under 10000 sends" {
  let rt = @Ui.RuntimeContext::new()
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "LogBound",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) { ctx.set(msg) },
    view=fn(_ctx, m) { @Ui.ViewNode::text("\{m}") },
  )
  let tree = @Ui.MountedTree::mount(comp, (), rt)
  for i = 1; i <= 10000; i = i + 1 {
    tree.send(i)
  }
  assert_eq(rt.log_count(), 512)
  let entries = rt.log_entries()
  assert_eq(entries.length(), 512)
  assert_eq(rt.log_count(), entries.length())
  tree.dispose()
}

///|
test "stress: 5000-node mount, render, and 10000 updates" {
  let rt = @Ui.RuntimeContext::new()
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "Stress5000",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) { ctx.set(msg) },
    view=fn(_ctx, m) {
      let rows : Array[@Ui.ViewNode[Int32, @Ui.NoEnv]] = Array(capacity=1000)
      for i = 0; i < 1000; i = i + 1 {
        let lbl = if i == 0 { "hdr-\{m}" } else { "row-\{i}" }
        rows.push(
          @Ui.ViewBuilder::make("div")
          .key("r-\{i}")
          .children([
            @Ui.ViewNode::text(lbl),
            @Ui.ViewNode::text("sub-\{i}"),
            @Ui.ViewBuilder::make("span").children([]),
            @Ui.ViewBuilder::make("span").children([]),
          ]),
        )
      }
      @Ui.ViewBuilder::make("div").children(rows)
    },
  )
  let t0 = @async.now()
  let tree = @Ui.MountedTree::mount(comp, (), rt)
  ignore(tree.render())
  let t1 = @async.now()

  // 10,000 updates
  let t2 = @async.now()
  for i = 1; i <= 10000; i = i + 1 {
    tree.send(i)
  }
  let t3 = @async.now()

  // 50 full 5,000-node renders
  let t4 = @async.now()
  for i = 1; i <= 50; i = i + 1 {
    tree.send(i)
    ignore(tree.render())
  }
  let t5 = @async.now()

  println(
    "UI_STRESS_5K: mount+render=\{t1 - t0}ms, 10000x send=\{t3 - t2}ms, 50x send+render=\{t5 - t4}ms",
  )
  tree.dispose()
}
