///|
/// Reactive SQL table invalidation watch tracker + `ATTACH` blocker policy (`caps/db`).

///|
#derive(Eq, Debug)
pub(all) enum SqlAuthorizerPolicy {
  StrictSandbox
  AllowAll
}

///|
/// Enforce the SQL authorizer policy (denies `ATTACH`, `DETACH`, `LOAD_EXTENSION`).
pub fn enforce_sql_policy(
  sql : String,
  policy~ : SqlAuthorizerPolicy = StrictSandbox,
) -> Unit raise DbError {
  match policy {
    AllowAll => ()
    StrictSandbox =>
      match check_sql_authorizer(sql) {
        Ok(_) => ()
        Err(msg) => raise DbError::AuthorizerDenied(msg)
      }
  }
}

///|
fn tokenize_sql_idents(sql : String) -> Array[String] {
  let tokens : Array[String] = []
  let len = sql.length()
  let mut i = 0
  let mut in_single = false
  let cur = StringBuilder()
  while i < len {
    let ch = sql[i].to_int()
    if in_single {
      if ch == 39 {
        if i + 1 < len && sql[i + 1].to_int() == 39 {
          i = i + 2
          continue
        }
        in_single = false
      }
      i = i + 1
      continue
    }
    if ch == 39 {
      if cur.to_string() != "" {
        tokens.push(cur.to_string())
        cur.reset()
      }
      in_single = true
      i = i + 1
      continue
    }
    if ch == 45 && i + 1 < len && sql[i + 1].to_int() == 45 {
      if cur.to_string() != "" {
        tokens.push(cur.to_string())
        cur.reset()
      }
      while i < len && sql[i].to_int() != 10 {
        i = i + 1
      }
      continue
    }
    let is_id = (ch >= 97 && ch <= 122) ||
      (ch >= 65 && ch <= 90) ||
      (ch >= 48 && ch <= 57) ||
      ch == 95
    if is_id {
      cur.write_char(Int32::unsafe_to_char(ch))
    } else {
      if cur.to_string() != "" {
        tokens.push(cur.to_string())
        cur.reset()
      }
      if ch == 59 {
        tokens.push(";")
      }
    }
    i = i + 1
  }
  if cur.to_string() != "" {
    tokens.push(cur.to_string())
  }
  tokens
}

///|
fn strip_sql_ident(tok : String) -> String {
  tok.trim().to_owned().to_lower()
}

///|
/// Extract table names mutated by a SQL DML/DDL statement (`INSERT`, `UPDATE`, `DELETE`, `REPLACE`, `CREATE TABLE`, `DROP TABLE`, `ALTER TABLE`).
pub fn extract_mutated_tables(sql : String) -> Array[String] {
  let toks = tokenize_sql_idents(sql)
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let add_tbl = fn(name : String) {
    let norm = strip_sql_ident(name)
    if norm != "" && !seen.contains(norm) {
      seen.set(norm, true)
      out.push(norm)
    }
  }
  let n = toks.length()
  let mut i = 0
  while i < n {
    let up = toks[i].to_upper()
    if (up == "INSERT" || up == "REPLACE") &&
      i + 2 < n &&
      toks[i + 1].to_upper() == "INTO" {
      add_tbl(toks[i + 2])
      i = i + 3
      continue
    }
    if up == "UPDATE" && i + 1 < n {
      let next = toks[i + 1].to_upper()
      if next == "OR" && i + 3 < n {
        add_tbl(toks[i + 3])
        i = i + 4
      } else {
        add_tbl(toks[i + 1])
        i = i + 2
      }
      continue
    }
    if up == "DELETE" && i + 2 < n && toks[i + 1].to_upper() == "FROM" {
      add_tbl(toks[i + 2])
      i = i + 3
      continue
    }
    if (up == "CREATE" || up == "DROP" || up == "ALTER") &&
      i + 2 < n &&
      toks[i + 1].to_upper() == "TABLE" {
      if up == "CREATE" && i + 5 < n && toks[i + 2].to_upper() == "IF" {
        add_tbl(toks[i + 5])
        i = i + 6
      } else if up == "DROP" && i + 4 < n && toks[i + 2].to_upper() == "IF" {
        add_tbl(toks[i + 4])
        i = i + 5
      } else {
        add_tbl(toks[i + 2])
        i = i + 3
      }
      continue
    }
    i = i + 1
  }
  out
}

///|
priv struct DbWatchEntry {
  id : Int32
  tables : Array[String]
  on_invalidate : () -> Unit
}

///|
/// Tracks reactive table watches and fires invalidation callbacks on matching mutations.
pub struct DbWatchTracker {
  priv mut next_id : Int32
  priv watchers : Array[DbWatchEntry]
  priv mut version : Int32
}

///|
pub fn DbWatchTracker::new() -> DbWatchTracker {
  { next_id: 1, watchers: [], version: 0, }
}

///|
pub fn DbWatchTracker::version(self : DbWatchTracker) -> Int32 {
  self.version
}

///|
pub fn DbWatchTracker::watcher_count(self : DbWatchTracker) -> Int32 {
  self.watchers.length()
}

///|
/// Subscribe to mutations on `tables` (empty array watches all table mutations).
pub fn DbWatchTracker::subscribe(
  self : DbWatchTracker,
  tables : Array[String],
  on_invalidate : () -> Unit,
) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  let norm : Array[String] = []
  for t in tables {
    let s = strip_sql_ident(t)
    if s != "" {
      norm.push(s)
    }
  }
  self.watchers.push({ id, tables: norm, on_invalidate, })
  id
}

///|
pub fn DbWatchTracker::unsubscribe(self : DbWatchTracker, id : Int32) -> Bool {
  for i = 0; i < self.watchers.length(); i = i + 1 {
    if self.watchers[i].id == id {
      ignore(self.watchers.remove(i))
      return true
    }
  }
  false
}

///|
pub fn DbWatchTracker::notify_tables(
  self : DbWatchTracker,
  mutated_tables : Array[String],
) -> Int32 {
  if mutated_tables.length() == 0 {
    return 0
  }
  self.version += 1
  let mut fired = 0
  let snapshot = self.watchers.copy()
  for w in snapshot {
    let mut matches = w.tables.length() == 0
    if !matches {
      for wt in w.tables {
        for mt in mutated_tables {
          if wt == strip_sql_ident(mt) {
            matches = true
            break
          }
        }
        if matches {
          break
        }
      }
    }
    if matches {
      (w.on_invalidate)()
      fired += 1
    }
  }
  fired
}

///|
pub fn DbWatchTracker::notify_sql(self : DbWatchTracker, sql : String) -> Int32 {
  self.notify_tables(extract_mutated_tables(sql))
}

///|
pub fn DbWatchTracker::invalidate_all(self : DbWatchTracker) -> Int32 {
  self.version += 1
  let snapshot = self.watchers.copy()
  for w in snapshot {
    (w.on_invalidate)()
  }
  snapshot.length()
}

///|
/// Policy-enforced, watch-notifying wrapper around any `&SqliteConn`.
pub struct ReactiveDbConn {
  conn : &SqliteConn
  tracker : DbWatchTracker
  policy : SqlAuthorizerPolicy
}

///|
pub fn ReactiveDbConn::new(
  conn : &SqliteConn,
  tracker~ : DbWatchTracker = DbWatchTracker::new(),
  policy~ : SqlAuthorizerPolicy = StrictSandbox,
) -> ReactiveDbConn {
  { conn, tracker, policy, }
}

///|
pub fn ReactiveDbConn::exec(
  self : ReactiveDbConn,
  sql : String,
) -> Unit raise DbError {
  enforce_sql_policy(sql, policy=self.policy)
  self.conn.exec(sql)
  ignore(self.tracker.notify_sql(sql))
}

///|
pub fn ReactiveDbConn::query(
  self : ReactiveDbConn,
  sql : String,
  params~ : Array[SqlValue] = [],
) -> Array[SqlRow] raise DbError {
  enforce_sql_policy(sql, policy=self.policy)
  let stmt = self.conn.prepare(sql)
  defer stmt.finalize()
  if params.length() > 0 {
    stmt.bind_all(params)
  }
  let rows = stmt.rows()
  ignore(self.tracker.notify_sql(sql))
  rows
}

///|
pub fn ReactiveDbConn::watch(
  self : ReactiveDbConn,
  tables : Array[String],
  on_invalidate : () -> Unit,
) -> Int32 {
  self.tracker.subscribe(tables, on_invalidate)
}

///|
pub fn ReactiveDbConn::unwatch(self : ReactiveDbConn, id : Int32) -> Bool {
  self.tracker.unsubscribe(id)
}

///|
pub fn ReactiveDbConn::close(self : ReactiveDbConn) -> Unit {
  self.conn.close()
}
