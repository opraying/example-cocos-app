///|
test "pure MoonBit SQLite engine migrations, savepoints, blobs, authorizer, and DbSessionHost" {
  let driver : &@db.SqliteDriver = @db.MemorySqliteDriver::new()
  let conn = driver.open(":memory:", options=@db.OpenOptions::default())

  // 1. Migrations: v1 -> v2, idempotent re-run, and rollback on failing v3
  let migs : Array[@db.SqlMigration] = [
    {
      version: 1,
      name: "create_items",
      up_sql: [
        "CREATE TABLE items (id INTEGER PRIMARY KEY, count INTEGER, ratio REAL, label TEXT, raw BLOB, note TEXT);",
      ],
    },
    {
      version: 2,
      name: "create_kv",
      up_sql: ["CREATE TABLE kv (k TEXT PRIMARY KEY, v TEXT NOT NULL);"],
    },
  ]
  assert_eq(@db.run_migrations(conn, migs), 2)
  assert_eq(conn.user_version(), 2)
  assert_eq(@db.run_migrations(conn, migs), 2)

  let bad_migs : Array[@db.SqlMigration] = [
    migs[0],
    migs[1],
    {
      version: 3,
      name: "bad_v3",
      up_sql: [
        "CREATE TABLE partial_should_rollback (x INT);", "SYNTAX ERROR ???;",
      ],
    },
  ]
  let bad_res : Result[Int32, @db.DbError] = Ok(
    @db.run_migrations(conn, bad_migs),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_res is Err(@db.DbError::MigrationFailed(3, _)))
  assert_eq(conn.user_version(), 2)

  // 2. Typed SqlValue bindings
  let payload = b"\x00\x01\xfe\xffcaps"
  let ins = conn.prepare(
    "INSERT INTO items (id, count, ratio, label, raw, note) VALUES (?, ?, ?, ?, ?, ?);",
  )
  ins.bind_all([
    @db.SqlValue::Int64(1L),
    @db.SqlValue::Int64(9007199254740993L),
    @db.SqlValue::Float64(3.25),
    @db.SqlValue::Text("hello 'sqlite'"),
    @db.SqlValue::Blob(payload),
    @db.SqlValue::Null,
  ])
  assert_eq(ins.step(), @db.StepResult::Done)
  assert_eq(conn.changes(), 1)
  ins.finalize()

  // 3. Nested savepoints
  let inner_res : Result[Unit, @db.DbError] = @db.with_savepoint(
    conn,
    "outer_tx",
    () => {
      conn.exec("INSERT INTO kv (k, v) VALUES ('kept', 'yes');")
      Ok(
        @db.with_savepoint(conn, "inner_tx", () => {
          conn.exec("INSERT INTO kv (k, v) VALUES ('dropped', 'no');")
          raise @db.DbError::StepFailed("abort inner")
        }),
      ) catch {
        e => Err(e)
      }
    },
  )
  assert_true(inner_res is Err(_))

  // 4. Query & ORDER BY
  let sel = conn.prepare(
    "SELECT id, count, ratio, label, raw, note FROM items WHERE id = ?;",
  )
  sel.bind(1, @db.SqlValue::Int64(1L))
  let rows = sel.rows()
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].get_int64(1), Some(9007199254740993L))
  assert_eq(rows[0].get_float64(2), Some(3.25))
  assert_eq(rows[0].get_text(3), Some("hello 'sqlite'"))
  assert_eq(rows[0].get_blob(4), Some(payload))
  assert_true(rows[0].is_null(5))
  sel.finalize()

  let kv_sel = conn.prepare("SELECT k, v FROM kv ORDER BY k;")
  let kv_rows = kv_sel.rows()
  kv_sel.finalize()
  assert_eq(kv_rows.length(), 1)
  assert_eq(kv_rows[0].get_text(0), Some("kept"))

  // 5. Authorizer blocks ATTACH
  let attach_res : Result[Unit, @db.DbError] = Ok(
    conn.exec("ATTACH DATABASE ':memory:' AS evil;"),
  ) catch {
    e => Err(e)
  }
  assert_true(attach_res is Err(@db.DbError::AuthorizerDenied(_)))
  conn.close()
}

///|
test "Web OPFS persistence snapshot + DbSessionHost submit/poll and cursors" {
  let saved : Map[String, String] = Map([])
  let web_driver : &@db.SqliteDriver = @db.WebOpfsMockDriver::new(
    "app.app",
    on_mutate=Some(fn(name, snap) { saved.set(name, snap) }),
    initial_snapshots=saved,
  )
  let session = @db.DbSessionHost::new(
    web_driver,
    options=@db.OpenOptions::web_opfs("app.app"),
  )
  let h = session.open("lorca")
  assert_true(h > 0)
  assert_eq(
    session.exec(
      h, "CREATE TABLE IF NOT EXISTS t (id INTEGER PRIMARY KEY, v TEXT, raw BLOB);",
    ),
    0,
  )
  assert_eq(
    session.exec(
      h, "INSERT INTO t (id, v, raw) VALUES (1, 'one', x'63617073');",
    ),
    0,
  )
  let q = session.query_with_blobs(
    h, "SELECT id, v, raw FROM t WHERE id = :id", "{\"id\":1}", b"",
  )
  assert_true(q.contains("\"cols\""))
  assert_true(q.contains("one"))
  assert_true(q.contains("\"$i\":0"))
  assert_eq(session.take_blob_bytes(0, 4), Some(b"caps"))

  // Background submit / poll produces HLT1 packet
  let job = session.submit(4, h, 0, "SELECT v, raw FROM t", "[]")
  assert_true(job > 0)
  assert_true(session.ready())
  match session.poll() {
    Some(pkt) => {
      assert_true(pkt.length() > 12)
      assert_eq(pkt[0], b'H')
      assert_eq(pkt[1], b'L')
      assert_eq(pkt[2], b'T')
      assert_eq(pkt[3], b'1')
    }
    None => fail("expected HLT1 completion packet")
  }
  session.close_all()

  // Reopen with persisted snapshot proves durability across restarts
  let session2 = @db.DbSessionHost::new(
    web_driver,
    options=@db.OpenOptions::web_opfs("app.app"),
  )
  let h2 = session2.open("lorca")
  let q2 = session2.query_with_blobs(
    h2, "SELECT v FROM t WHERE id = ?", "[1]", b"",
  )
  assert_true(q2.contains("one"))
  session2.close_all()
}
