///|
enum ExploreMsg {
  Fetch
  Done(Int32)
  Failed
}

///|
suberror ExploreErr {
  Boom
}

///|
test "StoryCursor::explore verifies interleavings and catches invariant violations" {
  let svc : @Ui.CmdService[Unit, Int32, ExploreErr, @Ui.NoEnv] = @Ui.CmdService::make(
    "counter/fetch",
  )
  let comp = @Ui.UiComp::make(
    "BoundedCounter",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg : ExploreMsg) {
      let cur = ctx.model()
      match msg {
        Fetch =>
          if cur < 2 {
            ctx.run_one(
              svc.issue_match((), on_success=fn(v) { Done(v) }, on_failure=fn(
                _,
              ) {
                Failed
              }),
            )
          } else {
            ctx.set(cur)
          }
        Done(delta) => {
          let next = cur + delta
          ctx.set(if next > 2 { 2 } else { next })
        }
        Failed => ctx.set(cur)
      }
    },
    view=fn(h, m) { h.text(m.to_string()) },
  )

  let cursor = @UiTesting.story_open(comp, ())
  cursor.check(fn(m) { m == 0 })
  let report = cursor.explore(
    messages=fn(m) { if m < 2 { [("fetch", Fetch)] } else { [] } },
    state_key=fn(m) { m.to_string() },
    invariant=fn(m, _pending) { m >= 0 && m <= 2 },
    service_outcomes=[
      @UiTesting.ExploreServiceOutcome::ok(svc, 1, label="plus1"),
      @UiTesting.ExploreServiceOutcome::err(svc, Boom, label="boom"),
    ],
    max_states=64,
    max_depth=6,
  )
  report.assert_ok()
  assert_true(report.states_visited >= 3)
  assert_true(report.violation is None)

  // Now check an invariant that fails when state reaches 2 -> produces shortest trace!
  let bad = cursor.explore(
    messages=fn(m) { if m < 2 { [("fetch", Fetch)] } else { [] } },
    state_key=fn(m) { m.to_string() },
    invariant=fn(m, _pending) { m < 2 },
    service_outcomes=[
      @UiTesting.ExploreServiceOutcome::ok(svc, 1, label="plus1"),
    ],
    max_states=64,
    max_depth=6,
  )
  match bad.violation {
    Some(v) => {
      assert_eq(v.state_key, "2")
      assert_true(v.trace.length() >= 4)
    }
    None => abort("expected invariant violation at state 2")
  }
}

///|
async test "PlaySteps fluent runner and Locator::inside" {
  let comp = @Ui.UiComp::make(
    "RowList",
    init=fn(ctx) { ctx.set("none") },
    update=fn(ctx, msg : String) { ctx.set(msg) },
    view=fn(h, selected) {
      h
      .el("div")
      .children([
        h
        .el("div")
        .attr("data-testid", "row-1")
        .children([h.el("button").on_click("row-1").text_child("Save")]),
        h
        .el("div")
        .attr("data-testid", "row-2")
        .children([h.el("button").on_click("row-2").text_child("Save")]),
        h.el("span").attr("data-testid", "selected").text_child(selected),
      ])
    },
  )

  let play = @UiTesting.play_open(comp, ())
  let row2_save = @UiTesting.Locator::inside(
    @UiTesting.Locator::test_id("row-2"),
    @UiTesting.Locator::text("Save"),
  )
  let _ = play
    .expect_match(row2_save, count=1)
    .expect_absent(@UiTesting.Locator::test_id("missing"))
    .click(row2_save)
    .expect_text("row-2")
    .expect_model(fn(m) { m == "row-2" })
  assert_eq(play.model(), "row-2")
  play.dispose()
}
