///|
test "DbWatchTracker invalidates matching table watchers and blocks ATTACH" {
  let driver : &@db.SqliteDriver = @db.MemorySqliteDriver::new()
  let conn = driver.open(":memory:", options=@db.OpenOptions::default())
  let rconn = @db.ReactiveDbConn::new(conn)
  rconn.exec("CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT);")
  rconn.exec("CREATE TABLE logs (msg TEXT);")

  let item_hits = Ref(0)
  let log_hits = Ref(0)
  let w_items = rconn.watch(["items"], fn() { item_hits.val += 1 })
  let _w_logs = rconn.watch(["logs"], fn() { log_hits.val += 1 })

  rconn.exec("INSERT INTO items (id, name) VALUES (1, 'alpha');")
  assert_eq(item_hits.val, 1)
  assert_eq(log_hits.val, 0)

  rconn.exec("UPDATE items SET name = 'beta' WHERE id = 1;")
  assert_eq(item_hits.val, 2)
  assert_eq(log_hits.val, 0)

  rconn.exec("INSERT INTO logs (msg) VALUES ('ok');")
  assert_eq(item_hits.val, 2)
  assert_eq(log_hits.val, 1)

  assert_eq(rconn.unwatch(w_items), true)
  rconn.exec("DELETE FROM items WHERE id = 1;")
  assert_eq(item_hits.val, 2)

  // ATTACH must be denied by StrictSandbox authorizer policy
  let attach_res : Result[Unit, @db.DbError] = Ok(
    rconn.exec("ATTACH DATABASE ':memory:' AS escape_db;"),
  ) catch {
    e => Err(e)
  }
  assert_true(attach_res is Err(@db.DbError::AuthorizerDenied(_)))
  rconn.close()
}
