///|
fn seeded() -> @app.TasksApp {
  @app.TasksApp::new(
    @app.TaskStore::new(["Buy milk", "Ship release", "Call Ada"]),
  )
}

///|
test "routes round-trip and reject malformed ids" {
  let app = seeded()
  assert_eq(app.route_of("/"), @app.List(@app.All))
  assert_eq(app.route_of("/done"), @app.List(@app.Completed))
  assert_eq(app.route_of("/tasks/42"), @app.Detail(42))
  assert_eq(app.route_of("/tasks/abc"), @app.List(@app.All))
  assert_eq(app.route_of("/tasks/0"), @app.List(@app.All))
  assert_eq(app.route_of("/nowhere"), @app.List(@app.All))
  assert_eq(app.href(@app.Detail(7)), "/tasks/7")
  assert_eq(app.href(@app.List(@app.Active)), "/active")
}

///|
async test "SSR renders the list from one query fetch and dehydrates JSON state" {
  let app = seeded()
  let ssr = @UiHtml.render_to_html(app.component(), app.route_of("/"))
  let html = ssr.html()
  assert_true(html.contains("Buy milk"))
  assert_true(html.contains("Call Ada"))
  assert_true(html.contains("3 left"))
  assert_true(html.contains("role=\"tablist\""))
  assert_eq(app.store.fetches(), 1)
  let state = ssr.serialize_state()
  assert_true(state.contains("Ship release"))
  assert_true(state.contains("\"route\""))
  // Hydrating a fresh TestRoot with the dehydrated state performs 0 additional fetches!
  let parsed = @UiHtml.parse_hydration_state(state)
  let hydrated = @UiTesting.mount_test_root(
    app.component(),
    app.route_of("/"),
    hydrated_state=parsed,
  )
  hydrated.settle()
  assert_eq(app.store.fetches(), 1)
  assert_true(hydrated.text().contains("Ship release"))
  hydrated.dispose()
}

///|
async test "SSR of a missing task renders the typed API error" {
  let app = seeded()
  let ssr = @UiHtml.render_to_html(app.component(), app.route_of("/tasks/99"))
  assert_true(ssr.html().contains("Task #99 no longer exists"))
}

///|
async test "create, validate, toggle, filter, open, and delete in TestHost (native + js)" {
  let app = seeded()
  let tid = @UiTesting.Locator::test_id
  let root = @UiTesting.mount_test_root(app.component(), app.route_of("/"))
  root.settle()
  assert_true(root.text().contains("Buy milk"))
  // Empty submit triggers client validation without hitting store.
  root.fire(tid("new-task"), "submit")
  root.settle()
  assert_true(root.text().contains("Give the task a title"))
  // Short title triggers min_length on blur.
  root.fire_value(tid("title"), "input", "ab")
  root.fire(tid("title"), "blur")
  root.settle()
  assert_true(root.text().contains("Use at least 3 characters"))
  // Valid submit creates task, bumps PubSub push counter, and invalidates list query.
  root.fire_value(tid("title"), "input", "Write docs")
  root.fire(tid("new-task"), "submit")
  root.settle()
  assert_true(root.text().contains("Write docs"))
  assert_eq(root.model().flash, Some("Added \"Write docs\""))
  assert_eq(root.model().pushes, 1)
  assert_eq(root.model().draft, "")
  // Duplicate title surfaces typed ApiError.
  root.fire_value(tid("title"), "input", "write DOCS")
  root.fire(tid("new-task"), "submit")
  root.settle()
  assert_eq(
    root.model().flash,
    Some("A task named \"write DOCS\" already exists"),
  )
  // Toggle checkbox via child UiEmitComp.
  root.fire(
    @UiTesting.Locator::attr("aria-label", value="Mark Buy milk done"),
    "click",
  )
  root.settle()
  assert_true(root.text().contains("3 left"))
  // Filter to Done tab.
  root.fire(@UiTesting.Locator::text("Done", exact=true), "click")
  root.settle()
  assert_true(root.text().contains("Buy milk"))
  assert_false(root.text().contains("Call Ada"))
  // Back to All and delete task #2 via confirm dialog.
  root.fire(@UiTesting.Locator::text("All", exact=true), "click")
  root.settle()
  root.fire(tid("delete-2"), "click")
  root.settle()
  assert_eq(root.model().confirm, Some(2))
  root.fire(tid("confirm-delete"), "click")
  root.settle()
  assert_false(root.text().contains("Ship release"))
  assert_eq(root.model().flash, Some("Deleted task #2"))
  // Navigate to detail page and back.
  root.fire(tid("open-3"), "click")
  root.settle()
  assert_true(root.text().contains("Status: to do"))
  assert_eq(root.model().route, @app.Detail(3))
  root.fire(tid("back"), "click")
  root.settle()
  assert_eq(root.model().route, @app.List(@app.All))
  root.dispose()
}
