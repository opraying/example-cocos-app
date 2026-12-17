///|
/// Pure-MoonBit `__host.db` host session engine over any `SqliteDriver`, usable on
/// both `native` (`HermesSession`) and `js` (`WebAdr5`). Zero C or POSIX glue.

///|
pub let db_memory_name : String = ":memory:"

///|
pub let db_max_open_databases : Int32 = 32

///|
pub let db_max_open_cursors : Int32 = 64

///|
let max_safe_db_int : Int64 = 9007199254740991L

///|
priv struct SessionDbSlot {
  name : String
  conn : &SqliteConn
  mut last_error : String
}

///|
priv struct SessionCursorSlot {
  db_handle : Int32
  stmt : &PreparedStmt
}

///|
pub struct DbSessionHost {
  driver : &SqliteDriver
  options : OpenOptions
  dir : String?
  ensure_dir : ((String) -> Unit)?
  priv mut key : String
  priv mut open_error : String
  priv mut next_handle : Int32
  priv mut next_cursor : Int32
  priv mut next_job : Int32
  priv dbs : Map[Int32, SessionDbSlot]
  priv cursors : Map[Int32, SessionCursorSlot]
  priv last_blobs : Array[Bytes]
  priv pending_packets : Array[Bytes]
}

///|
pub fn DbSessionHost::new(
  driver : &SqliteDriver,
  dir~ : String? = None,
  options~ : OpenOptions = OpenOptions::default(),
  ensure_dir~ : ((String) -> Unit)? = None,
) -> DbSessionHost {
  {
    driver,
    options,
    dir,
    ensure_dir,
    key: "",
    open_error: "",
    next_handle: 1,
    next_cursor: 1,
    next_job: 1,
    dbs: Map([]),
    cursors: Map([]),
    last_blobs: [],
    pending_packets: [],
  }
}

///|
fn json_quote(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ =>
        if ch.to_int() < 0x20 {
          sb.write_string("\\u00")
          let v = ch.to_int()
          let hex = "0123456789abcdef"
          sb.write_char(hex[(v >> 4) & 0xf].to_int().unsafe_to_char())
          sb.write_char(hex[v & 0xf].to_int().unsafe_to_char())
        } else {
          sb.write_char(ch)
        }
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn err_json(msg : String) -> String {
  "{\"error\":" + json_quote(msg) + "}"
}

///|
fn valid_db_name(name : String) -> Bool {
  if name == "" || name.length() > 64 {
    return false
  }
  if name.contains("..") || name.contains("/") || name.contains("\\") {
    return false
  }
  for c in name {
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_' ||
      c == '-' ||
      c == '.'
    if !ok {
      return false
    }
  }
  true
}

///|
fn unpack_blobs(pack : Bytes) -> Result[Array[Bytes], String] {
  let out : Array[Bytes] = []
  let len = pack.length()
  let mut off = 0
  while off < len {
    if off + 4 > len {
      return Err("malformed blob pack")
    }
    let n = pack[off].to_int() |
      (pack[off + 1].to_int() << 8) |
      (pack[off + 2].to_int() << 16) |
      (pack[off + 3].to_int() << 24)
    off = off + 4
    if n < 0 || off + n > len {
      return Err("malformed blob pack length")
    }
    out.push(pack[off:off + n].to_owned())
    off = off + n
  }
  Ok(out)
}

///|
fn json_to_sql_value(
  v : Json,
  blobs : Array[Bytes],
) -> Result[SqlValue, String] {
  match v {
    Null => Ok(SqlValue::Null)
    True => Ok(SqlValue::Int64(1L))
    False => Ok(SqlValue::Int64(0L))
    String(s) => Ok(SqlValue::Text(s))
    Number(n, ..) => {
      if n != n {
        return Err("cannot bind a non-finite number")
      }
      let as_i = n.to_int64()
      if as_i.to_double() == n {
        let mag = if as_i < 0L { -as_i } else { as_i }
        if mag > max_safe_db_int {
          return Err("integer exceeds DB_MAX_SAFE_INTEGER")
        }
        Ok(SqlValue::Int64(as_i))
      } else {
        Ok(SqlValue::Float64(n))
      }
    }
    Object(obj) =>
      match obj.get("$i") {
        Some(Number(idx_f, ..)) => {
          let idx = idx_f.to_int()
          if idx < 0 || idx >= blobs.length() {
            return Err("blob index out of range")
          }
          Ok(SqlValue::Blob(blobs[idx]))
        }
        _ => Err("bad bind value")
      }
    _ => Err("bad bind value")
  }
}

///|
fn rewrite_named_sql(
  sql : String,
  named : Map[String, SqlValue],
) -> Result[(String, Array[SqlValue]), String] {
  let sb = StringBuilder()
  let vals : Array[SqlValue] = []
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
      continue
    }
    if ch == 34 {
      in_double = true
      sb.write_char('"')
      i = i + 1
      continue
    }
    if (ch == 58 || ch == 36 || ch == 64) &&
      i + 1 < len &&
      is_ident_char(sql[i + 1].to_int()) {
      let mut j = i + 1
      while j < len && is_ident_char(sql[j].to_int()) {
        j = j + 1
      }
      let full_key = sql[i:j].to_owned()
      let bare_key = sql[i + 1:j].to_owned()
      let sv = match named.get(full_key) {
        Some(v) => v
        None =>
          match named.get(bare_key) {
            Some(v) => v
            None => return Err("missing named parameter: \{full_key}")
          }
      }
      sb.write_char('?')
      vals.push(sv)
      i = j
      continue
    }
    sb.write_char(Int32::unsafe_to_char(ch))
    i = i + 1
  }
  Ok((sb.to_string(), vals))
}

///|
fn parse_sql_and_binds(
  sql : String,
  args_json : String,
  blobs_pack : Bytes,
) -> Result[(String, Array[SqlValue]), String] {
  let trimmed = args_json.trim().to_owned()
  if trimmed == "" || trimmed == "[]" {
    return Ok((sql, []))
  }
  let blobs = match unpack_blobs(blobs_pack) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let parsed = @json.parse(trimmed) catch {
    _ => return Err("malformed args JSON")
  }
  match parsed {
    Array(items) => {
      let vals : Array[SqlValue] = []
      for item in items {
        match json_to_sql_value(item, blobs) {
          Ok(sv) => vals.push(sv)
          Err(e) => return Err(e)
        }
      }
      Ok((sql, vals))
    }
    Object(map) => {
      let named : Map[String, SqlValue] = Map([])
      let mut bad_err : String? = None
      map.each((k, v) => {
        match json_to_sql_value(v, blobs) {
          Ok(sv) => named.set(k, sv)
          Err(e) => bad_err = Some(e)
        }
      })
      match bad_err {
        Some(e) => return Err(e)
        None => ()
      }
      rewrite_named_sql(sql, named)
    }
    _ => Err("args must be a JSON array or object")
  }
}

///|
fn encode_sql_cell(
  out_blobs : Array[Bytes],
  val : SqlValue,
  raw_packet_blobs : Bool,
) -> Result[String, String] {
  match val {
    Null => Ok("null")
    Int64(v) => {
      let mag = if v < 0L { -v } else { v }
      if mag > max_safe_db_int {
        return Err("integer result exceeds DB_MAX_SAFE_INTEGER")
      }
      Ok(v.to_string())
    }
    Float64(v) =>
      if v != v {
        Err("non-finite REAL result")
      } else {
        Ok(v.to_string())
      }
    Text(s) => Ok(json_quote(s))
    Blob(b) => {
      let idx = out_blobs.length()
      out_blobs.push(b)
      if raw_packet_blobs {
        Ok("{\"$raw\":\{idx},\"$n\":\{b.length()}}")
      } else {
        Ok("{\"$i\":\{idx},\"$n\":\{b.length()}}")
      }
    }
  }
}

///|
fn encode_rows_json(
  out_blobs : Array[Bytes],
  rows : Array[SqlRow],
  changes : Int32,
  last_rowid : Int64,
  raw_packet_blobs : Bool,
) -> Result[String, String] {
  out_blobs.clear()
  let sb = StringBuilder()
  sb.write_string("{\"cols\":[")
  if rows.length() > 0 {
    let cols = rows[0].columns
    for i in 0..<cols.length() {
      if i > 0 {
        sb.write_char(',')
      }
      sb.write_string(json_quote(cols[i]))
    }
  }
  sb.write_string("],\"rows\":[")
  for r_idx in 0..<rows.length() {
    if r_idx > 0 {
      sb.write_char(',')
    }
    let row = rows[r_idx]
    sb.write_char('[')
    for c_idx in 0..<row.values.length() {
      if c_idx > 0 {
        sb.write_char(',')
      }
      match encode_sql_cell(out_blobs, row.values[c_idx], raw_packet_blobs) {
        Ok(cell) => sb.write_string(cell)
        Err(e) => return Err(e)
      }
    }
    sb.write_char(']')
  }
  sb.write_string("],\"changes\":\{changes},\"lastInsertRowid\":\{last_rowid}}")
  Ok(sb.to_string())
}

///|
fn encode_step_row_json(
  out_blobs : Array[Bytes],
  row : SqlRow,
  raw_packet_blobs : Bool,
) -> Result[String, String] {
  out_blobs.clear()
  let sb = StringBuilder()
  sb.write_string("{\"cols\":[")
  for i in 0..<row.columns.length() {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_quote(row.columns[i]))
  }
  sb.write_string("],\"row\":[")
  for i in 0..<row.values.length() {
    if i > 0 {
      sb.write_char(',')
    }
    match encode_sql_cell(out_blobs, row.values[i], raw_packet_blobs) {
      Ok(cell) => sb.write_string(cell)
      Err(e) => return Err(e)
    }
  }
  sb.write_string("]}")
  Ok(sb.to_string())
}

///|
pub fn DbSessionHost::set_key(self : DbSessionHost, key : String) -> Unit {
  self.key = key
}

///|
pub fn DbSessionHost::open(self : DbSessionHost, name : String) -> Int32 {
  self.open_error = ""
  if self.key != "" {
    self.open_error = "encryption unavailable"
    return -1
  }
  if name != db_memory_name {
    if !valid_db_name(name) {
      self.open_error = "invalid database name"
      return -1
    }
    let mut existing : Int32? = None
    self.dbs.each((h, slot) => if slot.name == name { existing = Some(h) })
    match existing {
      Some(h) => return h
      None => ()
    }
  }
  if self.dbs.length() >= db_max_open_databases {
    self.open_error = "too many databases"
    return -1
  }
  let target_path = if name == db_memory_name {
    db_memory_name
  } else {
    match self.dir {
      Some(d) =>
        match self.options.target {
          WebOpfsWasmSqlite(_) => name
          NativeAmalgamation(_) => {
            match self.ensure_dir {
              Some(mk) => mk(d)
              None => ()
            }
            "\{d}/\{name}.sqlite"
          }
        }
      None =>
        match self.options.target {
          WebOpfsWasmSqlite(_) => name
          NativeAmalgamation(_) => db_memory_name
        }
    }
  }
  let conn = self.driver.open(target_path, options=self.options) catch {
    e => {
      self.open_error = "\{e}"
      return -1
    }
  }
  let handle = self.next_handle
  self.next_handle = handle + 1
  self.dbs.set(handle, { name, conn, last_error: "", })
  handle
}

///|
pub fn DbSessionHost::close(self : DbSessionHost, handle : Int32) -> Unit {
  let drop_cursors : Array[Int32] = []
  self.cursors.each((cid, c) => {
    if c.db_handle == handle {
      c.stmt.finalize()
      drop_cursors.push(cid)
    }
  })
  for cid in drop_cursors {
    self.cursors.remove(cid)
  }
  match self.dbs.get(handle) {
    Some(slot) => {
      slot.conn.close()
      self.dbs.remove(handle)
    }
    None => ()
  }
}

///|
pub fn DbSessionHost::close_all(self : DbSessionHost) -> Unit {
  let handles : Array[Int32] = []
  self.dbs.each((h, _) => handles.push(h))
  for h in handles {
    self.close(h)
  }
}

///|
pub fn DbSessionHost::exec(
  self : DbSessionHost,
  handle : Int32,
  sql : String,
) -> Int32 {
  let slot = match self.dbs.get(handle) {
    Some(s) => s
    None => return 1
  }
  try {
    slot.conn.exec(sql)
    slot.last_error = ""
    0
  } catch {
    e => {
      slot.last_error = "\{e}"
      1
    }
  }
}

///|
fn DbSessionHost::query_internal(
  self : DbSessionHost,
  handle : Int32,
  sql : String,
  args : String,
  blobs : Bytes,
  raw_packet_blobs : Bool,
  out_blobs : Array[Bytes],
) -> Result[String, String] {
  let slot = match self.dbs.get(handle) {
    Some(s) => s
    None => return Err("database is closed")
  }
  let (resolved_sql, vals) = match parse_sql_and_binds(sql, args, blobs) {
    Ok(p) => p
    Err(e) => {
      slot.last_error = e
      return Err(e)
    }
  }
  let stmt = slot.conn.prepare(resolved_sql) catch {
    e => {
      slot.last_error = "\{e}"
      return Err(slot.last_error)
    }
  }
  defer stmt.finalize()
  try {
    stmt.bind_all(vals)
    let rows = stmt.rows()
    let chg = slot.conn.changes()
    let rid = slot.conn.last_insert_rowid()
    match encode_rows_json(out_blobs, rows, chg, rid, raw_packet_blobs) {
      Ok(json) => {
        slot.last_error = ""
        Ok(json)
      }
      Err(e) => {
        slot.last_error = e
        Err(e)
      }
    }
  } catch {
    e => {
      slot.last_error = "\{e}"
      Err(slot.last_error)
    }
  }
}

///|
pub fn DbSessionHost::query_with_blobs(
  self : DbSessionHost,
  handle : Int32,
  sql : String,
  args : String,
  blobs : Bytes,
) -> String {
  match self.query_internal(handle, sql, args, blobs, false, self.last_blobs) {
    Ok(json) => json
    Err(e) => err_json(e)
  }
}

///|
pub fn DbSessionHost::last_error(
  self : DbSessionHost,
  handle : Int32,
) -> String {
  if handle <= 0 {
    return self.open_error
  }
  match self.dbs.get(handle) {
    Some(s) => s.last_error
    None =>
      if self.open_error != "" {
        self.open_error
      } else {
        "database is closed"
      }
  }
}

///|
pub fn DbSessionHost::bridge_last_error(self : DbSessionHost) -> String {
  self.open_error
}

///|
pub fn DbSessionHost::cursor_open_with_blobs(
  self : DbSessionHost,
  handle : Int32,
  sql : String,
  args : String,
  blobs : Bytes,
) -> Int32 {
  let slot = match self.dbs.get(handle) {
    Some(s) => s
    None => return -1
  }
  if self.cursors.length() >= db_max_open_cursors {
    slot.last_error = "too many cursors"
    return -1
  }
  let (resolved_sql, vals) = match parse_sql_and_binds(sql, args, blobs) {
    Ok(p) => p
    Err(e) => {
      slot.last_error = e
      return -1
    }
  }
  let stmt = slot.conn.prepare(resolved_sql) catch {
    e => {
      slot.last_error = "\{e}"
      return -1
    }
  }
  stmt.bind_all(vals) catch {
    e => {
      stmt.finalize()
      slot.last_error = "\{e}"
      return -1
    }
  }
  let cid = self.next_cursor
  self.next_cursor = cid + 1
  self.cursors.set(cid, { db_handle: handle, stmt, })
  slot.last_error = ""
  cid
}

///|
fn DbSessionHost::cursor_next_internal(
  self : DbSessionHost,
  cid : Int32,
  raw_packet_blobs : Bool,
  out_blobs : Array[Bytes],
) -> Result[String, String] {
  let c = match self.cursors.get(cid) {
    Some(cur) => cur
    None => return Err("cursor is closed")
  }
  let step_res = c.stmt.step() catch {
    e => {
      let msg = "\{e}"
      match self.dbs.get(c.db_handle) {
        Some(slot) => slot.last_error = msg
        None => ()
      }
      c.stmt.finalize()
      self.cursors.remove(cid)
      return Err(msg)
    }
  }
  match step_res {
    Done => {
      c.stmt.finalize()
      self.cursors.remove(cid)
      out_blobs.clear()
      Ok("{\"eof\":true}")
    }
    Row(row) =>
      match encode_step_row_json(out_blobs, row, raw_packet_blobs) {
        Ok(json) => Ok(json)
        Err(e) => {
          c.stmt.finalize()
          self.cursors.remove(cid)
          Err(e)
        }
      }
  }
}

///|
pub fn DbSessionHost::cursor_next(self : DbSessionHost, cid : Int32) -> String {
  match self.cursor_next_internal(cid, false, self.last_blobs) {
    Ok(json) => json
    Err(e) => err_json(e)
  }
}

///|
pub fn DbSessionHost::cursor_close(self : DbSessionHost, cid : Int32) -> Unit {
  match self.cursors.get(cid) {
    Some(c) => {
      c.stmt.finalize()
      self.cursors.remove(cid)
    }
    None => ()
  }
}

///|
pub fn DbSessionHost::take_blob_bytes(
  self : DbSessionHost,
  index : Int32,
  length : Int32,
) -> Bytes? {
  if index < 0 || index >= self.last_blobs.length() || length < 0 {
    return None
  }
  let src = self.last_blobs[index]
  if src.length() < length {
    return None
  }
  Some(src[:length].to_owned())
}

///|
pub fn DbSessionHost::submit(
  self : DbSessionHost,
  op : Int32,
  handle : Int32,
  cursor : Int32,
  sql : String,
  args : String,
  blobs~ : Bytes = b"",
) -> Int32 {
  let id = self.next_job
  self.next_job = id + 1
  let pkt = if op == 1 {
    let h = self.open(sql)
    if h > 0 {
      @result_packet.capability_result_pack(
        "{\"id\":\{id},\"ok\":true,\"value\":\{h}}",
        [],
      )
    } else {
      @result_packet.capability_result_pack(
        "{\"id\":\{id},\"ok\":false,\"value\":{\"error\":" +
        json_quote(self.open_error) +
        "}}",
        [],
      )
    }
  } else if op == 2 {
    self.close(handle)
    @result_packet.capability_result_pack(
      "{\"id\":\{id},\"ok\":true,\"value\":null}",
      [],
    )
  } else if op == 3 {
    let rc = self.exec(handle, sql)
    if rc == 0 {
      @result_packet.capability_result_pack(
        "{\"id\":\{id},\"ok\":true,\"value\":0}",
        [],
      )
    } else {
      @result_packet.capability_result_pack(
        "{\"id\":\{id},\"ok\":false,\"value\":{\"error\":" +
        json_quote(self.last_error(handle)) +
        "}}",
        [],
      )
    }
  } else if op == 4 {
    let row_blobs : Array[Bytes] = []
    match self.query_internal(handle, sql, args, blobs, true, row_blobs) {
      Ok(q) =>
        @result_packet.capability_result_pack(
          "{\"id\":\{id},\"ok\":true,\"value\":\{q}}",
          row_blobs,
        )
      Err(e) =>
        @result_packet.capability_result_pack(
          "{\"id\":\{id},\"ok\":false,\"value\":{\"error\":" +
          json_quote(e) +
          "}}",
          [],
        )
    }
  } else if op == 6 {
    let cid = self.cursor_open_with_blobs(handle, sql, args, blobs)
    if cid > 0 {
      @result_packet.capability_result_pack(
        "{\"id\":\{id},\"ok\":true,\"value\":\{cid}}",
        [],
      )
    } else {
      @result_packet.capability_result_pack(
        "{\"id\":\{id},\"ok\":false,\"value\":{\"error\":" +
        json_quote(self.last_error(handle)) +
        "}}",
        [],
      )
    }
  } else if op == 7 {
    let row_blobs : Array[Bytes] = []
    match self.cursor_next_internal(cursor, true, row_blobs) {
      Ok(r) =>
        @result_packet.capability_result_pack(
          "{\"id\":\{id},\"ok\":true,\"value\":\{r}}",
          row_blobs,
        )
      Err(e) =>
        @result_packet.capability_result_pack(
          "{\"id\":\{id},\"ok\":false,\"value\":{\"error\":" +
          json_quote(e) +
          "}}",
          [],
        )
    }
  } else if op == 8 {
    self.cursor_close(cursor)
    @result_packet.capability_result_pack(
      "{\"id\":\{id},\"ok\":true,\"value\":null}",
      [],
    )
  } else {
    @result_packet.capability_result_pack(
      "{\"id\":\{id},\"ok\":false,\"value\":{\"error\":\"unsupported db op\"}}",
      [],
    )
  }
  self.pending_packets.push(pkt)
  id
}

///|
pub fn DbSessionHost::poll(self : DbSessionHost) -> Bytes? {
  if self.pending_packets.length() > 0 {
    Some(self.pending_packets.remove(0))
  } else {
    None
  }
}

///|
pub fn DbSessionHost::ready(self : DbSessionHost) -> Bool {
  self.pending_packets.length() > 0
}

///|
pub fn DbSessionHost::pending(self : DbSessionHost) -> Int32 {
  self.pending_packets.length()
}

///|
pub fn DbSessionHost::cancel(self : DbSessionHost, id : Int32) -> Bool {
  ignore(self)
  ignore(id)
  false
}

///|
pub fn DbSessionHost::completion_driven(self : DbSessionHost) -> Bool {
  ignore(self)
  true
}
