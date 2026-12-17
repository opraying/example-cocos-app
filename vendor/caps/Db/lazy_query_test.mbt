///|
/// Integration tests for `caps/db` demand-driven `ReactiveTableSignals` + `watch_lazy`.

///|
test "ReactiveTableSignals::watch_lazy skips unobserved queries and batches table invalidation" {
  let g = @reactive.Graph::new()
  let base_slots = g.topology().slots().0
  let active_users = Ref(2)
  let hidden_runs = Ref(0)
  let visible_runs = Ref(0)
  let ui_renders = Ref(0)
  let (page_owner, (tables, hidden_query, visible_query)) = g.root(() => {
    let tables = @db.ReactiveTableSignals::new(g)
    let hidden_query = tables.watch_lazy(["orders"], () => {
      hidden_runs.val += 1
      99
    })
    let visible_query = tables.watch_lazy(["users"], () => {
      visible_runs.val += 1
      active_users.val
    })

    // Neither query ran on registration!
    assert_eq(hidden_runs.val, 0)
    assert_eq(visible_runs.val, 0)

    // Mount UI effect watching only `visible_query`.
    ignore(
      g.render_effect(() => {
        ignore(visible_query.get())
        ui_renders.val += 1
      }),
    )
    (tables, hidden_query, visible_query)
  })
  assert_eq(visible_runs.val, 1)
  assert_eq(ui_renders.val, 1)

  // Mutate `orders` 10 times: `hidden_query` is unobserved -> 0 executions!
  // `visible_query` doesn't depend on `orders` -> 0 executions!
  for _ in 0..<10 {
    ignore(tables.invalidate_sql("INSERT INTO orders (id) VALUES (1)"))
  }
  assert_eq(hidden_runs.val, 0)
  assert_eq(visible_runs.val, 1)
  assert_eq(ui_renders.val, 1)

  // Mutate `users` with NO change to query result (`active_users` stays 2):
  // `visible_query` re-queries once, returns equal value -> early cutoff, UI does NOT re-render!
  ignore(tables.invalidate_sql("UPDATE users SET last_seen = 123"))
  assert_eq(visible_runs.val, 2)
  assert_eq(ui_renders.val, 1)

  // Mutate `users` with real result change (`active_users` becomes 3):
  // UI re-renders once!
  active_users.val = 3
  ignore(tables.invalidate_sql("INSERT INTO users (active) VALUES (1)"))
  assert_eq(visible_runs.val, 3)
  assert_eq(ui_renders.val, 2)
  assert_eq(visible_query.get(), 3)

  // Demand `hidden_query` now -> executes once!
  assert_eq(hidden_query.get(), 99)
  assert_eq(hidden_runs.val, 1)

  // Disposing enclosing owner automatically cleans up all table version signals & lazy queries!
  page_owner.dispose()
  assert_eq(g.topology().slots().0, base_slots)
}
