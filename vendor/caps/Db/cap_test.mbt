///|
test "db_cap_mount serves open, exec, variadic blob query, cursors, and async submit/poll" {
  let mount = @db.db_cap_mount()
  let inst = mount.instance()
  let h = match inst.dispatch("open", [Str(":memory:")]) {
    Ok(Int(id)) => {
      assert_true(id > 0)
      id
    }
    _ => fail("expected db handle")
  }
  assert_eq(
    inst.dispatch("exec", [
      Number(h.to_double()),
      Str("CREATE TABLE kv (k TEXT PRIMARY KEY, v BLOB);"),
    ]),
    Ok(Int(0)),
  )
  assert_eq(
    inst.dispatch("query", [
      Number(h.to_double()),
      Str("INSERT INTO kv VALUES (?, ?);"),
      Str("[\"k1\",{\"$i\":0}]"),
      Bytes(b"\xde\xad\xbe\xef"),
    ]),
    Ok(Str("{\"cols\":[],\"rows\":[],\"changes\":1,\"lastInsertRowid\":1}")),
  )
  match
    inst.dispatch("query", [
      Number(h.to_double()),
      Str("SELECT k, v FROM kv WHERE k = ?"),
      Str("[\"k1\"]"),
    ]) {
    Ok(Str(json)) => {
      assert_true(json.contains("\"k1\"") && json.contains("\"$n\":4"))
      assert_eq(
        inst.dispatch("takeBlobBytes", [Number(0.0), Number(4.0)]),
        Ok(ExternalBytes(b"\xde\xad\xbe\xef")),
      )
    }
    _ => fail("expected query json")
  }
  assert_eq(
    inst.dispatch("submit", [
      Number(4.0),
      Number(h.to_double()),
      Number(0.0),
      Str("SELECT k FROM kv"),
      Str("[]"),
    ]),
    Ok(Int(1)),
  )
  assert_true(inst.has_pending())
  assert_true(inst.dispatch("poll", []) is Ok(ExternalBytes(_)))
  assert_false(inst.has_pending())
  assert_eq(inst.dispatch("poll", []), Ok(Undef))
  assert_eq(inst.dispatch("close", [Number(h.to_double())]), Ok(Void))
  inst.close()
}
