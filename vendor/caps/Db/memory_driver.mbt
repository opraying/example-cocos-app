///|
/// Pure-MoonBit SQLite-compatible in-memory SQL engine (`MemorySqliteDriver`
/// and `WebOpfsMockDriver`) supporting DDL, DML, transactions, savepoints,
/// `PRAGMA user_version`, typed `SqlValue` rows/bindings, and JSON state
/// snapshots for Web IndexedDB persistence — zero C or POSIX dependencies.

///|
priv struct MemTable {
  name : String
  columns : Array[String]
  pk_cols : Array[Int32]
  auto_inc : Bool
  mut next_rowid : Int64
  rows : Array[Array[SqlValue]]
}

///|
fn MemTable::clone_table(self : MemTable) -> MemTable {
  let rows_copy : Array[Array[SqlValue]] = []
  for r in self.rows {
    rows_copy.push(r.copy())
  }
  {
    name: self.name,
    columns: self.columns.copy(),
    pk_cols: self.pk_cols.copy(),
    auto_inc: self.auto_inc,
    next_rowid: self.next_rowid,
    rows: rows_copy,
  }
}

///|
priv struct WebSnapshot {
  name : String
  user_version : Int32
  tables : Map[String, MemTable]
}

///|
pub(all) struct WebOpfsMockDriver {
  origin_scope : String
  on_mutate : ((String, String) -> Unit)?
  initial_snapshots : Map[String, String]
}

///|
pub fn WebOpfsMockDriver::new(
  origin_scope : String,
  on_mutate~ : ((String, String) -> Unit)? = None,
  initial_snapshots~ : Map[String, String] = Map([]),
) -> WebOpfsMockDriver {
  { origin_scope, on_mutate, initial_snapshots, }
}

///|
pub(all) struct MemorySqliteDriver {
  _pad : Int32
}

///|
pub fn MemorySqliteDriver::new() -> MemorySqliteDriver {
  { _pad: 0, }
}

///|
pub struct WebOpfsMockConn {
  resolved_path : String
  db_name : String
  on_mutate : ((String, String) -> Unit)?
  priv mut closed : Bool
  priv mut user_ver : Int32
  priv mut changes_count : Int32
  priv mut last_rowid : Int64
  priv mut tx_depth : Int32
  priv mut tables : Map[String, MemTable]
  priv savepoints : Array[WebSnapshot]
}

///|
pub struct WebOpfsMockStmt {
  conn : WebOpfsMockConn
  sql : String
  bindings : Array[SqlValue]
  mut cursor : Int32
  mut cached_rows : Array[SqlRow]?
  mut finalized : Bool
}

///|
fn clone_tables(src : Map[String, MemTable]) -> Map[String, MemTable] {
  let out : Map[String, MemTable] = Map([])
  src.each((k, tbl) => out.set(k, tbl.clone_table()))
  out
}

///|
fn sql_val_to_json(v : SqlValue) -> Json {
  match v {
    Null => Json::null()
    Int64(n) => Json::object({ "$i64": Json::string(n.to_string()) })
    Float64(f) => Json::number(f)
    Text(s) => Json::string(s)
    Blob(b) => {
      let arr : Array[Json] = []
      for i in 0..<b.length() {
        arr.push(Json::number(b[i].to_int().to_double()))
      }
      Json::object({ "$blob": Json::array(arr) })
    }
  }
}

///|
fn parse_i64_opt(s : String) -> Int64? {
  let t = s.trim().to_owned()
  if t == "" {
    return None
  }
  let mut i = 0
  let mut neg = false
  if t[0] == '-' {
    neg = true
    i = 1
  } else if t[0] == '+' {
    i = 1
  }
  if i >= t.length() {
    return None
  }
  let mut acc = 0L
  while i < t.length() {
    let ch = t[i].to_int()
    if ch < 48 || ch > 57 {
      return None
    }
    acc = acc * 10L + (ch - 48).to_int64()
    i = i + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn parse_f64_opt(s : String) -> Double? {
  let t = s.trim().to_owned()
  if t == "" {
    return None
  }
  match (Some(@json.parse(t)) catch { _ => None }) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn json_to_mem_val(j : Json) -> SqlValue {
  match j {
    Null => Null
    Number(n, ..) => Float64(n)
    String(s) => Text(s)
    True => Int64(1L)
    False => Int64(0L)
    Object(m) =>
      match m.get("$i64") {
        Some(String(s)) =>
          match parse_i64_opt(s) {
            Some(v) => Int64(v)
            None => Null
          }
        _ =>
          match m.get("$blob") {
            Some(Array(items)) => {
              let out : Array[Byte] = []
              for it in items {
                match it {
                  Number(n, ..) => out.push(n.to_int().to_byte())
                  _ => ()
                }
              }
              Blob(Bytes::from_array(out[:]))
            }
            _ => Null
          }
      }
    _ => Null
  }
}

///|
pub fn WebOpfsMockConn::export_json(self : WebOpfsMockConn) -> String {
  let tbls : Map[String, Json] = Map([])
  self.tables.each((name, tbl) => {
    let pk_arr : Array[Json] = []
    for p in tbl.pk_cols {
      pk_arr.push(Json::number(p.to_double()))
    }
    let cols_arr : Array[Json] = []
    for c in tbl.columns {
      cols_arr.push(Json::string(c))
    }
    let rows_arr : Array[Json] = []
    for r in tbl.rows {
      let cells : Array[Json] = []
      for cell in r {
        cells.push(sql_val_to_json(cell))
      }
      rows_arr.push(Json::array(cells))
    }
    tbls.set(
      name,
      Json::object({
        "columns": Json::array(cols_arr),
        "pk_cols": Json::array(pk_arr),
        "auto_inc": Json::boolean(tbl.auto_inc),
        "next_rowid": Json::string(tbl.next_rowid.to_string()),
        "rows": Json::array(rows_arr),
      }),
    )
  })
  Json::object({
    "user_version": Json::number(self.user_ver.to_double()),
    "tables": Json::object(tbls),
  }).stringify()
}

///|
pub fn WebOpfsMockConn::import_json(
  self : WebOpfsMockConn,
  raw : String,
) -> Unit {
  if raw == "" {
    return
  }
  let parsed = @json.parse(raw) catch { _ => return }
  match parsed {
    Object(root) => {
      match root.get("user_version") {
        Some(Number(n, ..)) => self.user_ver = n.to_int()
        _ => ()
      }
      match root.get("tables") {
        Some(Object(tbls)) => {
          let loaded : Map[String, MemTable] = Map([])
          tbls.each((tname, tj) => {
            match tj {
              Object(tm) => {
                let columns : Array[String] = []
                match tm.get("columns") {
                  Some(Array(cs)) =>
                    for c in cs {
                      match c {
                        String(s) => columns.push(s)
                        _ => ()
                      }
                    }
                  _ => ()
                }
                let pk_cols : Array[Int32] = []
                match tm.get("pk_cols") {
                  Some(Array(ps)) =>
                    for p in ps {
                      match p {
                        Number(n, ..) => pk_cols.push(n.to_int())
                        _ => ()
                      }
                    }
                  _ => ()
                }
                let auto_inc = match tm.get("auto_inc") {
                  Some(True) => true
                  _ => false
                }
                let next_rowid = match tm.get("next_rowid") {
                  Some(String(s)) => parse_i64_opt(s).unwrap_or(1L)
                  _ => 1L
                }
                let rows : Array[Array[SqlValue]] = []
                match tm.get("rows") {
                  Some(Array(rs)) =>
                    for rj in rs {
                      match rj {
                        Array(cells) => {
                          let row : Array[SqlValue] = []
                          for cell in cells {
                            row.push(json_to_mem_val(cell))
                          }
                          rows.push(row)
                        }
                        _ => ()
                      }
                    }
                  _ => ()
                }
                loaded.set(tname.to_lower(), {
                  name: tname,
                  columns,
                  pk_cols,
                  auto_inc,
                  next_rowid,
                  rows,
                })
              }
              _ => ()
            }
          })
          self.tables = loaded
        }
        _ => ()
      }
    }
    _ => ()
  }
}

///|
fn WebOpfsMockConn::notify_mutate(self : WebOpfsMockConn) -> Unit {
  if self.tx_depth > 0 {
    return
  }
  match self.on_mutate {
    Some(cb) =>
      if self.db_name != ":memory:" && self.db_name != "" {
        cb(self.db_name, self.export_json())
      }
    None => ()
  }
}

///|
fn split_sql_statements(sql : String) -> Array[String] {
  let out : Array[String] = []
  let len = sql.length()
  let mut i = 0
  let mut start = 0
  let mut in_single = false
  let mut in_double = false
  let mut paren = 0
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
    if in_double {
      if ch == 34 {
        in_double = false
      }
      i = i + 1
      continue
    }
    if ch == 39 {
      in_single = true
    } else if ch == 34 {
      in_double = true
    } else if ch == 40 {
      paren = paren + 1
    } else if ch == 41 && paren > 0 {
      paren = paren - 1
    } else if ch == 59 && paren == 0 {
      let piece = sql[start:i].trim().to_owned()
      if piece != "" {
        out.push(piece)
      }
      start = i + 1
    }
    i = i + 1
  }
  let tail = sql[start:].trim().to_owned()
  if tail != "" {
    out.push(tail)
  }
  out
}

///|
fn strip_sql_comments(sql : String) -> String {
  let sb = StringBuilder()
  let len = sql.length()
  let mut i = 0
  let mut in_single = false
  let mut in_double = false
  while i < len {
    let ch = sql[i].to_int()
    if in_single {
      sb.write_char(Int32::unsafe_to_char(ch))
      if ch == 39 {
        if i + 1 < len && sql[i + 1].to_int() == 39 {
          sb.write_char('\'')
          i = i + 2
          continue
        }
        in_single = false
      }
      i = i + 1
      continue
    }
    if in_double {
      sb.write_char(Int32::unsafe_to_char(ch))
      if ch == 34 {
        in_double = false
      }
      i = i + 1
      continue
    }
    if ch == 39 {
      in_single = true
      sb.write_char('\'')
      i = i + 1
    } else if ch == 34 {
      in_double = true
      sb.write_char('"')
      i = i + 1
    } else if ch == 45 && i + 1 < len && sql[i + 1].to_int() == 45 {
      while i < len && sql[i].to_int() != 10 {
        i = i + 1
      }
    } else if ch == 47 && i + 1 < len && sql[i + 1].to_int() == 42 {
      i = i + 2
      while i + 1 < len && !(sql[i].to_int() == 42 && sql[i + 1].to_int() == 47) {
        i = i + 1
      }
      i = i + 2
    } else {
      sb.write_char(Int32::unsafe_to_char(ch))
      i = i + 1
    }
  }
  sb.to_string().trim().to_owned()
}

///|
fn unquote_ident(raw : String) -> String {
  let s = raw.trim().to_owned()
  if s.length() >= 2 {
    let a = s[0].to_int()
    let b = s[s.length() - 1].to_int()
    if (a == 34 && b == 34) || (a == 96 && b == 96) || (a == 91 && b == 93) {
      return s[1:s.length() - 1].to_owned()
    }
  }
  s
}

///|
fn split_top_level_commas(s : String) -> Array[String] {
  let out : Array[String] = []
  let len = s.length()
  let mut i = 0
  let mut start = 0
  let mut depth = 0
  let mut in_single = false
  let mut in_double = false
  while i < len {
    let ch = s[i].to_int()
    if in_single {
      if ch == 39 {
        if i + 1 < len && s[i + 1].to_int() == 39 {
          i = i + 2
          continue
        }
        in_single = false
      }
      i = i + 1
      continue
    }
    if in_double {
      if ch == 34 {
        in_double = false
      }
      i = i + 1
      continue
    }
    if ch == 39 {
      in_single = true
    } else if ch == 34 {
      in_double = true
    } else if ch == 40 {
      depth = depth + 1
    } else if ch == 41 && depth > 0 {
      depth = depth - 1
    } else if ch == 44 && depth == 0 {
      out.push(s[start:i].trim().to_owned())
      start = i + 1
    }
    i = i + 1
  }
  let tail = s[start:].trim().to_owned()
  if tail != "" {
    out.push(tail)
  }
  out
}

///|
fn find_matching_paren(s : String, open_idx : Int32) -> Int32? {
  let len = s.length()
  let mut i = open_idx
  let mut depth = 0
  let mut in_single = false
  let mut in_double = false
  while i < len {
    let ch = s[i].to_int()
    if in_single {
      if ch == 39 {
        if i + 1 < len && s[i + 1].to_int() == 39 {
          i = i + 2
          continue
        }
        in_single = false
      }
      i = i + 1
      continue
    }
    if in_double {
      if ch == 34 {
        in_double = false
      }
      i = i + 1
      continue
    }
    if ch == 39 {
      in_single = true
    } else if ch == 34 {
      in_double = true
    } else if ch == 40 {
      depth = depth + 1
    } else if ch == 41 {
      depth = depth - 1
      if depth == 0 {
        return Some(i)
      }
    }
    i = i + 1
  }
  None
}

///|
fn find_keyword_ci(hay : String, kw : String, start~ : Int32 = 0) -> Int32? {
  let h_up = hay.to_upper()
  let k_up = kw.to_upper()
  let hlen = h_up.length()
  let klen = k_up.length()
  let mut i = start
  let mut in_single = false
  let mut in_double = false
  let mut depth = 0
  while i + klen <= hlen {
    let ch = hay[i].to_int()
    if in_single {
      if ch == 39 {
        if i + 1 < hlen && hay[i + 1].to_int() == 39 {
          i = i + 2
          continue
        }
        in_single = false
      }
      i = i + 1
      continue
    }
    if in_double {
      if ch == 34 {
        in_double = false
      }
      i = i + 1
      continue
    }
    if ch == 39 {
      in_single = true
      i = i + 1
      continue
    }
    if ch == 34 {
      in_double = true
      i = i + 1
      continue
    }
    if ch == 40 {
      depth = depth + 1
      i = i + 1
      continue
    }
    if ch == 41 {
      if depth > 0 {
        depth = depth - 1
      }
      i = i + 1
      continue
    }
    if depth == 0 {
      let prev_ok = i == 0 || !is_ident_char(hay[i - 1].to_int())
      let next_ok = i + klen == hlen || !is_ident_char(hay[i + klen].to_int())
      if prev_ok && next_ok && h_up[i:i + klen].to_owned() == k_up {
        return Some(i)
      }
    }
    i = i + 1
  }
  None
}

///|
fn is_ident_char(c : Int32) -> Bool {
  (c >= 97 && c <= 122) ||
  (c >= 65 && c <= 90) ||
  (c >= 48 && c <= 57) ||
  c == 95
}

///|
fn hex_nibble(ch : Int32) -> Int32? {
  if ch >= 48 && ch <= 57 {
    Some(ch - 48)
  } else if ch >= 97 && ch <= 102 {
    Some(10 + ch - 97)
  } else if ch >= 65 && ch <= 70 {
    Some(10 + ch - 65)
  } else {
    None
  }
}

///|
fn decode_hex_blob(hex : String) -> Bytes {
  let out : Array[Byte] = []
  let len = hex.length()
  let mut i = 0
  while i + 1 < len {
    match (hex_nibble(hex[i].to_int()), hex_nibble(hex[i + 1].to_int())) {
      (Some(hi), Some(lo)) => out.push(((hi << 4) | lo).to_byte())
      _ => ()
    }
    i = i + 2
  }
  Bytes::from_array(out[:])
}

///|
fn unescape_sql_string(raw : String) -> String {
  let inner = raw[1:raw.length() - 1]
  let sb = StringBuilder()
  let len = inner.length()
  let mut i = 0
  while i < len {
    let ch = inner[i].to_int()
    if ch == 39 && i + 1 < len && inner[i + 1].to_int() == 39 {
      sb.write_char('\'')
      i = i + 2
    } else {
      sb.write_char(Int32::unsafe_to_char(ch))
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn eval_sql_expr(
  expr_raw : String,
  bindings : Array[SqlValue],
  bind_cursor : Ref[Int32],
  row_cols : Array[String],
  row_vals : Array[SqlValue],
) -> SqlValue {
  let s = expr_raw.trim().to_owned()
  if s == "" {
    return Null
  }
  let up = s.to_upper()
  if s == "?" {
    let idx = bind_cursor.val
    bind_cursor.val = idx + 1
    if idx < bindings.length() {
      return bindings[idx]
    } else {
      return Null
    }
  }
  if s.has_prefix("?") && s.length() > 1 {
    match parse_i64_opt(s[1:].to_owned()) {
      Some(n64) => {
        let n = n64.to_int()
        if n >= 1 && n <= bindings.length() {
          return bindings[n - 1]
        }
      }
      None => ()
    }
  }
  if up == "NULL" {
    return Null
  }
  if up == "TRUE" {
    return Int64(1L)
  }
  if up == "FALSE" {
    return Int64(0L)
  }
  if s.length() >= 2 && s[0] == '\'' && s[s.length() - 1] == '\'' {
    return Text(unescape_sql_string(s))
  }
  if (s.has_prefix("x'") || s.has_prefix("X'")) && s.has_suffix("'") {
    return Blob(decode_hex_blob(s[2:s.length() - 1].to_owned()))
  }
  if up == "CURRENT_TIMESTAMP" || up.has_prefix("DATETIME(") {
    return Text("2026-01-01 00:00:00")
  }
  // Numeric literal
  match parse_i64_opt(s) {
    Some(v) => return Int64(v)
    None => ()
  }
  match parse_f64_opt(s) {
    Some(v) => return Float64(v)
    None => ()
  }
  // Column reference in row
  let target = unquote_ident(s).to_lower()
  let dot_target = match target.rev_find(".") {
    Some(d) => target[d + 1:].to_owned()
    None => target
  }
  for i in 0..<row_cols.length() {
    if row_cols[i].to_lower() == dot_target {
      if i < row_vals.length() {
        return row_vals[i]
      }
    }
  }
  Null
}

///|
fn sql_val_cmp(a : SqlValue, b : SqlValue) -> Int32 {
  match (a, b) {
    (Null, Null) => 0
    (Null, _) => -1
    (_, Null) => 1
    (Int64(x), Int64(y)) => if x < y { -1 } else if x > y { 1 } else { 0 }
    (Int64(x), Float64(y)) => {
      let fx = x.to_double()
      if fx < y {
        -1
      } else if fx > y {
        1
      } else {
        0
      }
    }
    (Float64(x), Int64(y)) => {
      let fy = y.to_double()
      if x < fy {
        -1
      } else if x > fy {
        1
      } else {
        0
      }
    }
    (Float64(x), Float64(y)) => if x < y { -1 } else if x > y { 1 } else { 0 }
    (Text(x), Text(y)) => x.compare(y)
    (Blob(x), Blob(y)) => {
      let m = if x.length() < y.length() { x.length() } else { y.length() }
      for i in 0..<m {
        if x[i] < y[i] {
          return -1
        }
        if x[i] > y[i] {
          return 1
        }
      }
      x.length().compare(y.length())
    }
    (Text(x), Int64(y)) => x.compare(y.to_string())
    (Int64(x), Text(y)) => x.to_string().compare(y)
    _ => 0
  }
}

///|
fn sql_like_match(text : String, pattern : String) -> Bool {
  let t = text.to_lower()
  let p = pattern.to_lower()
  if p == "%" {
    return true
  }
  if p.has_prefix("%") && p.has_suffix("%") && p.length() >= 2 {
    return t.contains(p[1:p.length() - 1].to_owned())
  }
  if p.has_prefix("%") {
    return t.has_suffix(p[1:].to_owned())
  }
  if p.has_suffix("%") {
    return t.has_prefix(p[:p.length() - 1].to_owned())
  }
  t == p
}
