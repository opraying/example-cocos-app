///|
#derive(Eq, Debug)
suberror SaveErr {
  Rejected(String)
}

///|
test "StoryCursor drives synchronous update and resolves CmdService with invalidation" {
  let q : @Ui.QueryKey[Unit, Int32, SaveErr] = @Ui.QueryKey::make("count")
  let svc : @Ui.CmdService[Int32, Int32, SaveErr, @Ui.Provided[Unit]] = @Ui.CmdService::make(
    "save",
    invalidates=fn(_) { [q.target()] },
  )
  let comp : @Ui.UiComp[Int32, Int32, String, @Ui.Provided[Unit]] = @UiHtml.component(
    "Counter",
    init=fn(ctx) { ctx.set(ctx.props()) },
    update=fn(ctx, msg) {
      match msg {
        "inc" =>
          ctx.run_one(
            svc.issue_match(
              ctx.model() + 1,
              on_success=fn(n) { "saved:\{n}" },
              on_failure=fn(_) { "err" },
            ),
          )
        "saved:2" => ctx.set(2)
        _ => ctx.set(-1)
      }
    },
    view=fn(h, m) { @UiHtml.p(h).text_child("\{m}") },
  )
  let story = @UiTesting.story_open(comp, 1)
  assert_eq(story.model(), 1)
  story.send("inc")
  story.resolve_service(svc, 2)
  assert_eq(story.model(), 2)
  assert_true(story.was_invalidated(q.target()))
  story.send("inc")
  story.fail_service(svc, Rejected("denied"))
  assert_eq(story.model(), -1)
  story.expect_none()
}

///|
async test "TestRoot mounts, fires locator events, and settles cleanly on native and js" {
  let comp : @Ui.UiComp[Unit, Int32, Unit, @Ui.NoEnv] = @UiHtml.component(
    "ClickCounter",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _) { ctx.set(ctx.model() + 1) },
    view=fn(h, count) {
      @UiHtml.div(h).children([
        @UiHtml.span(h).attr("data-testid", "val").text_child("count=\{count}"),
        @UiHtml.button(h)
        .attr("data-testid", "btn")
        .on_click(())
        .text_child("Increment"),
      ])
    },
  )
  let root = @UiTesting.mount_test_root(comp, ())
  root.settle()
  assert_true(root.text().contains("count=0"))
  root.fire(@UiTesting.Locator::test_id("btn"), "click")
  root.settle()
  assert_eq(root.model(), 1)
  assert_true(root.text().contains("count=1"))
  root.click_text("Increment")
  root.settle()
  assert_eq(root.model(), 2)
  assert_true(root.log_count() >= 2)
  root.dispose()
}

///|
test "mount_scene tests SharedSlot readers and press_key drives keyboard handlers" {
  let theme_slot : @Ui.SharedSlot[String, String] = @Ui.SharedSlot::make(
    "scene/theme",
    default="light",
  )
  let comp : @Ui.UiComp[Unit, String, String, @Ui.NoEnv] = @UiHtml.component(
    "SceneCard",
    init=fn(ctx) { ctx.set("all") },
    update=fn(ctx, msg) {
      if msg == "toggle" {
        ctx.set(ctx.model()).run_one(@Ui.send_shared(theme_slot, "flip"))
      } else {
        ctx.set(msg)
      }
    },
    view=fn(h, active) {
      let theme = h.read_shared(theme_slot)
      @UiHtml.div(h).children([
        @UiHtml.span(h).text_child("theme=\{theme}|tab=\{active}"),
        @UiHtml.button(h)
        .attr("data-testid", "flip")
        .on_click("toggle")
        .text_child("Flip"),
        @UiHtml.button(h)
        .attr("data-testid", "keybox")
        .on_key_down(
          fn(k) { if k == "ArrowRight" { Some("done") } else { None } },
          prevent_default=true,
        )
        .text_child("Tab"),
      ])
    },
  )
  let (root, sig, sent) = @UiTesting.mount_scene(comp, (), theme_slot, "solar")
  assert_true(root.text().contains("theme=solar|tab=all"))
  ignore(sig.set("midnight"))
  assert_true(root.text().contains("theme=midnight|tab=all"))
  root.fire(@UiTesting.Locator::test_id("flip"), "click")
  assert_eq(sent, ["flip"])
  root.press_key(@UiTesting.Locator::test_id("keybox"), "ArrowRight")
  assert_eq(root.model(), "done")
  assert_true(root.text().contains("theme=midnight|tab=done"))
  root.dispose()
}

///|
test "Locator class_name/and/not, ViewBuilder::props_str/attrs, and SsrResult::failures" {
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @UiHtml.component(
    "LocSuite",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) { ctx.set(ctx.model() + msg) },
    view=fn(h, m) {
      @UiHtml.div(h).children([
        @UiHtml.button(h)
        .class_name("btn primary")
        .attrs([("data-kind", "ok")])
        .props_str([("title", "Go")])
        .on_click(1)
        .text_child("Primary:\{m}"),
        @UiHtml.button(h)
        .class_name("btn danger")
        .on_click(10)
        .text_child("Danger"),
      ])
    },
  )
  let ssr = @UiHtml.render_to_html_sync(comp, ())
  assert_false(ssr.has_failures())
  assert_eq(ssr.failures().length(), 0)

  let root = @UiTesting.mount_test_root(comp, ())
  let loc = @UiTesting.Locator::class_name("btn").and_(
    @UiTesting.Locator::class_name("danger").not_(),
  )
  root.fire(loc, "click")
  assert_eq(root.model(), 1)
  root.dispose()
}
