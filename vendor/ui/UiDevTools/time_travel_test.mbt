///|
#derive(Eq, Debug, ToJson, @json.FromJson)
struct CounterModel {
  count : Int32
}

///|
test "Inspector time-travel ring buffer, scrub_to, pause/resume, and Exclusion filters" {
  let noisy_child = @Ui.UiComp::make(
    "NoisyTick",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, d : Int32) { ctx.set(ctx.model() + d) },
    view=fn(h, m) { h.el("button").on_click(1).text_child(m.to_string()) },
  )
  let root_comp = @Ui.UiComp::make(
    "TimeTravelRoot",
    init=fn(ctx) { ctx.set({ count: 0, }) },
    update=fn(ctx, delta : Int32) {
      ctx.set({ count: ctx.model().count + delta, })
    },
    view=fn(h, m) {
      h
      .el("div")
      .children([
        h.text(m.count.to_string()),
        h.child(noisy_child, (), key="t1"),
      ])
    },
    model_codec=@Ui.Codec::json(),
  )

  let rt = @Ui.RuntimeContext::new()
  let tree = @Ui.MountedTree::mount(root_comp, (), rt)
  let rendered = tree.render()
  let insp = @UiDevTools.Inspector::attach(tree, capacity=4, exclusions=[
    @UiDevTools.Exclusion::component_name("NoisyTick"),
  ])
  // Index 0 = initial snapshot { count: 0 }
  assert_eq(insp.history_len(), 1)
  assert_eq(insp.history_index(), 0)

  tree.send(1) // count=1 -> index 1
  tree.send(2) // count=3 -> index 2
  assert_eq(tree.model().count, 3)
  assert_eq(insp.history_len(), 3)

  // Pause suppresses recording while tree still updates
  insp.pause()
  assert_true(insp.is_paused())
  tree.send(10) // count=13 (not recorded)
  assert_eq(tree.model().count, 13)
  assert_eq(insp.history_len(), 3)

  // Resume records again
  insp.resume_()
  assert_false(insp.is_paused())
  tree.send(1) // count=14 -> index 3
  assert_eq(insp.history_len(), 4)

  // Ring buffer capacity=4 caps length on next dispatch
  tree.send(1) // count=15 -> drops oldest (count=0), keeps [1, 3, 14, 15]
  assert_eq(insp.history_len(), 4)
  assert_eq(tree.model().count, 15)

  // Scrub back to index 0 (count=1) and forward to index 1 (count=3)
  assert_true(insp.scrub_to(0))
  assert_eq(tree.model().count, 1)
  assert_eq(insp.history_index(), 0)
  assert_true(insp.scrub_to(1))
  assert_eq(tree.model().count, 3)
  assert_eq(insp.history_index(), 1)
  // Out-of-bounds scrub returns false
  assert_false(insp.scrub_to(99))

  // Trigger excluded child component -> excluded from both history and filtered_log_entries
  let before_hist = insp.history_len()
  let before_filtered = insp.filtered_log_entries().length()
  match rendered {
    RElement(children~, ..) =>
      match children[1] {
        RElement(events~, ..) => (events[0].2)(@Ui.DomEventPayload::make())
        _ => abort("expected child button")
      }
    _ => abort("expected root div")
  }
  assert_eq(insp.history_len(), before_hist)
  assert_eq(insp.filtered_log_entries().length(), before_filtered)

  insp.detach()
  tree.dispose()
}
