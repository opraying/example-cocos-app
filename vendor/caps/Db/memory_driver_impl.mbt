///|
priv struct WherePred {
  kind : String
  col : String
  rhs : SqlValue
  rhs_list : Array[SqlValue]
}

///|
fn compile_where_clauses(
  where_sql : String,
  bindings : Array[SqlValue],
  bind_cursor : Ref[Int32],
) -> Array[Array[WherePred]] {
  // Returns DNF: OR of AND groups.
  let or_parts : Array[String] = []
  let mut rest = where_sql.trim().to_owned()
  while rest != "" {
    match find_keyword_ci(rest, "OR") {
      Some(idx) => {
        or_parts.push(rest[:idx].trim().to_owned())
        rest = rest[idx + 2:].trim().to_owned()
      }
      None => {
        or_parts.push(rest)
        rest = ""
      }
    }
  }
  let groups : Array[Array[WherePred]] = []
  for or_p in or_parts {
    let and_parts : Array[String] = []
    let mut r = or_p
    while r != "" {
      match find_keyword_ci(r, "AND") {
        Some(idx) => {
          and_parts.push(r[:idx].trim().to_owned())
          r = r[idx + 3:].trim().to_owned()
        }
        None => {
          and_parts.push(r)
          r = ""
        }
      }
    }
    let preds : Array[WherePred] = []
    for ap0 in and_parts {
      let mut ap = ap0.trim().to_owned()
      if ap.has_prefix("(") && ap.has_suffix(")") {
        ap = ap[1:ap.length() - 1].trim().to_owned()
      }
      let up = ap.to_upper()
      if up.has_suffix(" IS NOT NULL") {
        let col = unquote_ident(ap[:ap.length() - 12].to_owned()).to_lower()
        preds.push({ kind: "IS_NOT_NULL", col, rhs: Null, rhs_list: [], })
      } else if up.has_suffix(" IS NULL") {
        let col = unquote_ident(ap[:ap.length() - 8].to_owned()).to_lower()
        preds.push({ kind: "IS_NULL", col, rhs: Null, rhs_list: [], })
      } else if find_keyword_ci(ap, "IN") is Some(in_idx) {
        let col = unquote_ident(ap[:in_idx].to_owned()).to_lower()
        let rhs_s = ap[in_idx + 2:].trim().to_owned()
        let inner = if rhs_s.has_prefix("(") && rhs_s.has_suffix(")") {
          rhs_s[1:rhs_s.length() - 1].to_owned()
        } else {
          rhs_s
        }
        let list : Array[SqlValue] = []
        for item in split_top_level_commas(inner) {
          list.push(eval_sql_expr(item, bindings, bind_cursor, [], []))
        }
        preds.push({ kind: "IN", col, rhs: Null, rhs_list: list, })
      } else if find_keyword_ci(ap, "LIKE") is Some(lk_idx) {
        let col = unquote_ident(ap[:lk_idx].to_owned()).to_lower()
        let rhs = eval_sql_expr(
          ap[lk_idx + 4:].to_owned(),
          bindings,
          bind_cursor,
          [],
          [],
        )
        preds.push({ kind: "LIKE", col, rhs, rhs_list: [], })
      } else {
        let ops = ["!=", "<>", "<=", ">=", "=", "<", ">"]
        let mut matched = false
        for op in ops {
          match ap.find(op) {
            Some(oi) => {
              let col = unquote_ident(ap[:oi].to_owned()).to_lower()
              let dot_col = match col.rev_find(".") {
                Some(d) => col[d + 1:].to_owned()
                None => col
              }
              let rhs = eval_sql_expr(
                ap[oi + op.length():].to_owned(),
                bindings,
                bind_cursor,
                [],
                [],
              )
              preds.push({ kind: op, col: dot_col, rhs, rhs_list: [], })
              matched = true
              break
            }
            None => ()
          }
        }
        if !matched && (ap == "1 = 0" || ap == "0" || up == "FALSE") {
          preds.push({ kind: "FALSE", col: "", rhs: Null, rhs_list: [], })
        }
      }
    }
    groups.push(preds)
  }
  groups
}

///|
fn eval_where_row(
  groups : Array[Array[WherePred]],
  cols : Array[String],
  row : Array[SqlValue],
) -> Bool {
  if groups.is_empty() {
    return true
  }
  for g in groups {
    let mut all_ok = true
    for p in g {
      if p.kind == "FALSE" {
        all_ok = false
        break
      }
      let mut col_val : SqlValue = Null
      for i in 0..<cols.length() {
        if cols[i].to_lower() == p.col && i < row.length() {
          col_val = row[i]
          break
        }
      }
      let ok = match p.kind {
        "IS_NULL" => col_val is Null
        "IS_NOT_NULL" => !(col_val is Null)
        "=" =>
          !(col_val is Null) &&
          !(p.rhs is Null) &&
          sql_val_cmp(col_val, p.rhs) == 0
        "!=" | "<>" =>
          !(col_val is Null) &&
          !(p.rhs is Null) &&
          sql_val_cmp(col_val, p.rhs) != 0
        "<" =>
          !(col_val is Null) &&
          !(p.rhs is Null) &&
          sql_val_cmp(col_val, p.rhs) < 0
        "<=" =>
          !(col_val is Null) &&
          !(p.rhs is Null) &&
          sql_val_cmp(col_val, p.rhs) <= 0
        ">" =>
          !(col_val is Null) &&
          !(p.rhs is Null) &&
          sql_val_cmp(col_val, p.rhs) > 0
        ">=" =>
          !(col_val is Null) &&
          !(p.rhs is Null) &&
          sql_val_cmp(col_val, p.rhs) >= 0
        "LIKE" =>
          match (col_val, p.rhs) {
            (Text(s), Text(pat)) => sql_like_match(s, pat)
            _ => false
          }
        "IN" => {
          let mut found = false
          for item in p.rhs_list {
            if sql_val_cmp(col_val, item) == 0 {
              found = true
              break
            }
          }
          found
        }
        _ => true
      }
      if !ok {
        all_ok = false
        break
      }
    }
    if all_ok {
      return true
    }
  }
  false
}

///|
fn parse_create_table_stmt(conn : WebOpfsMockConn, stmt_sql : String) -> Unit {
  let after = stmt_sql[12:].trim().to_owned()
  let mut rest = after
  if rest.to_upper().has_prefix("IF NOT EXISTS ") {
    rest = rest[14:].trim().to_owned()
  }
  let (tname, body) = match rest.find("(") {
    Some(idx) => {
      let n = unquote_ident(rest[:idx].to_owned())
      let end_idx = match find_matching_paren(rest, idx) {
        Some(e) => e
        None => rest.length()
      }
      (n, rest[idx + 1:end_idx].to_owned())
    }
    None => (unquote_ident(rest), "")
  }
  let key = tname.to_lower()
  if conn.tables.contains(key) {
    return
  }
  let cols : Array[String] = []
  let pks : Array[Int32] = []
  let mut auto_inc = false
  if body != "" {
    for part in split_top_level_commas(body) {
      let up = part.to_upper()
      if up.has_prefix("PRIMARY KEY") {
        match part.find("(") {
          Some(p0) => {
            let p1 = find_matching_paren(part, p0).unwrap_or(part.length())
            for pkc in split_top_level_commas(part[p0 + 1:p1].to_owned()) {
              let target = unquote_ident(pkc).to_lower()
              for ci in 0..<cols.length() {
                if cols[ci].to_lower() == target {
                  pks.push(ci)
                }
              }
            }
          }
          None => ()
        }
        continue
      }
      if up.has_prefix("UNIQUE") ||
        up.has_prefix("CHECK") ||
        up.has_prefix("FOREIGN KEY") ||
        up.has_prefix("CONSTRAINT ") {
        continue
      }
      let col_name = match part.find(" ") {
        Some(sp) => unquote_ident(part[:sp].to_owned())
        None => unquote_ident(part)
      }
      let idx = cols.length()
      cols.push(col_name)
      if up.contains("PRIMARY KEY") {
        pks.push(idx)
        if up.contains("INTEGER PRIMARY KEY") || up.contains("AUTOINCREMENT") {
          auto_inc = true
        }
      }
    }
  }
  conn.tables.set(key, {
    name: tname,
    columns: cols,
    pk_cols: pks,
    auto_inc,
    next_rowid: 1L,
    rows: [],
  })
  conn.notify_mutate()
}

///|
pub impl SqliteDriver for WebOpfsMockDriver with fn driver_name(_) {
  "web-opfs-wasm-sqlite"
}

///|
pub impl SqliteDriver for WebOpfsMockDriver with fn open(self, path, options~) {
  let scope = match options.target {
    WebOpfsWasmSqlite(s) => s
    NativeAmalgamation(_) => self.origin_scope
  }
  let resolved = match validate_opfs_db_path(scope, path) {
    Ok(p) => p
    Err(e) => raise DbError::OpenFailed(e)
  }
  let conn : WebOpfsMockConn = {
    resolved_path: resolved,
    db_name: path,
    on_mutate: self.on_mutate,
    closed: false,
    user_ver: 0,
    changes_count: 0,
    last_rowid: 0L,
    tx_depth: 0,
    tables: Map([]),
    savepoints: [],
  }
  match self.initial_snapshots.get(path) {
    Some(raw) if raw != "" => conn.import_json(raw)
    _ => ()
  }
  conn
}

///|
pub impl SqliteDriver for MemorySqliteDriver with fn driver_name(_) {
  "memory-sqlite"
}

///|
pub impl SqliteDriver for MemorySqliteDriver with fn open(_, path, options~) {
  ignore(options)
  {
    resolved_path: path,
    db_name: path,
    on_mutate: None,
    closed: false,
    user_ver: 0,
    changes_count: 0,
    last_rowid: 0L,
    tx_depth: 0,
    tables: Map([]),
    savepoints: [],
  }
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn prepare(self, sql) {
  if self.closed {
    raise DbError::Closed("web opfs connection closed")
  }
  match check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise DbError::AuthorizerDenied(e)
  }
  WebOpfsMockStmt::{
    conn: self,
    sql,
    bindings: [],
    cursor: 0,
    cached_rows: None,
    finalized: false,
  }
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn exec(self, sql) {
  if self.closed {
    raise DbError::Closed("web opfs connection closed")
  }
  for stmt in split_sql_statements(sql) {
    ignore(execute_single_sql(self, stmt, []))
  }
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn changes(self) {
  self.changes_count
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn last_insert_rowid(self) {
  self.last_rowid
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn begin_savepoint(self, name) {
  self.savepoints.push({
    name,
    user_version: self.user_ver,
    tables: clone_tables(self.tables),
  })
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn release_savepoint(self, name) {
  let mut idx = self.savepoints.length() - 1
  while idx >= 0 {
    if self.savepoints[idx].name == name {
      ignore(self.savepoints.remove(idx))
      return
    }
    idx = idx - 1
  }
  raise DbError::StepFailed("no such savepoint: \{name}")
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn rollback_to_savepoint(
  self,
  name,
) {
  let mut idx = self.savepoints.length() - 1
  while idx >= 0 {
    if self.savepoints[idx].name == name {
      let snap = self.savepoints[idx]
      self.user_ver = snap.user_version
      self.tables = clone_tables(snap.tables)
      while self.savepoints.length() > idx + 1 {
        ignore(self.savepoints.pop())
      }
      return
    }
    idx = idx - 1
  }
  raise DbError::StepFailed("no such savepoint: \{name}")
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn user_version(self) {
  self.user_ver
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn set_user_version(self, version) {
  self.user_ver = version
  self.notify_mutate()
}

///|
pub impl SqliteConn for WebOpfsMockConn with fn close(self) {
  self.notify_mutate()
  self.closed = true
}

///|
pub impl PreparedStmt for WebOpfsMockStmt with fn bind(self, index, val) {
  if self.finalized {
    raise DbError::Closed("statement finalized")
  }
  if index <= 0 {
    raise DbError::BindFailed("1-based SQLite parameter index required")
  }
  while self.bindings.length() < index {
    self.bindings.push(SqlValue::Null)
  }
  self.bindings[index - 1] = val
}

///|
pub impl PreparedStmt for WebOpfsMockStmt with fn bind_all(self, values) {
  for i in 0..<values.length() {
    self.bind(i + 1, values[i])
  }
}

///|
pub impl PreparedStmt for WebOpfsMockStmt with fn step(self) {
  if self.finalized {
    raise DbError::Closed("statement finalized")
  }
  if self.cached_rows is None {
    let rows = execute_single_sql(self.conn, self.sql, self.bindings)
    self.cached_rows = Some(rows)
  }
  match self.cached_rows {
    Some(rows) =>
      if self.cursor < rows.length() {
        let row = rows[self.cursor]
        self.cursor = self.cursor + 1
        Row(row)
      } else {
        Done
      }
    None => Done
  }
}

///|
pub impl PreparedStmt for WebOpfsMockStmt with fn rows(self) {
  let out : Array[SqlRow] = []
  while true {
    match self.step() {
      Row(r) => out.push(r)
      Done => break
    }
  }
  out
}

///|
pub impl PreparedStmt for WebOpfsMockStmt with fn reset(self) {
  self.cursor = 0
  self.cached_rows = None
}

///|
pub impl PreparedStmt for WebOpfsMockStmt with fn finalize(self) {
  self.finalized = true
}

///|
pub extend WebOpfsMockDriver with SqliteDriver::{driver_name, open}

///|
pub extend MemorySqliteDriver with SqliteDriver::{driver_name, open}

///|
pub extend WebOpfsMockConn with SqliteConn::{
  prepare,
  exec,
  changes,
  last_insert_rowid,
  begin_savepoint,
  release_savepoint,
  rollback_to_savepoint,
  user_version,
  set_user_version,
  close,
}

///|
pub extend WebOpfsMockStmt with PreparedStmt::{
  bind,
  bind_all,
  step,
  rows,
  reset,
  finalize,
}
