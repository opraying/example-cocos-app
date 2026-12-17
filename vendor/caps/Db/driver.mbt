///|
/// Typed SQLite / CapsDb capability contracts, transaction savepoints,
/// schema migration runner, C11 amalgamation build plans, and OPFS path policy.

///|
#derive(Eq, Debug)
pub(all) enum SqlValue {
  Null
  Int64(Int64)
  Float64(Double)
  Text(String)
  Blob(Bytes)
}

///|
#derive(Eq, Debug)
pub(all) struct SqlRow {
  columns : Array[String]
  values : Array[SqlValue]
}

///|
pub fn SqlRow::col_index(self : SqlRow, name : String) -> Int32? {
  for i in 0..<self.columns.length() {
    if self.columns[i] == name {
      return Some(i)
    }
  }
  None
}

///|
pub fn SqlRow::value(self : SqlRow, index : Int32) -> SqlValue? {
  if index < 0 || index >= self.values.length() {
    None
  } else {
    Some(self.values[index])
  }
}

///|
pub fn SqlRow::get_int64(self : SqlRow, index : Int32) -> Int64? {
  match self.value(index) {
    Some(Int64(v)) => Some(v)
    _ => None
  }
}

///|
pub fn SqlRow::get_float64(self : SqlRow, index : Int32) -> Double? {
  match self.value(index) {
    Some(Float64(v)) => Some(v)
    Some(Int64(v)) => Some(v.to_double())
    _ => None
  }
}

///|
pub fn SqlRow::get_text(self : SqlRow, index : Int32) -> String? {
  match self.value(index) {
    Some(Text(v)) => Some(v)
    _ => None
  }
}

///|
pub fn SqlRow::get_blob(self : SqlRow, index : Int32) -> Bytes? {
  match self.value(index) {
    Some(Blob(v)) => Some(v)
    _ => None
  }
}

///|
pub fn SqlRow::is_null(self : SqlRow, index : Int32) -> Bool {
  match self.value(index) {
    Some(Null) => true
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) enum StepResult {
  Row(SqlRow)
  Done
}

///|
#derive(Eq, Debug)
pub(all) enum DbTarget {
  NativeAmalgamation(Array[String])
  WebOpfsWasmSqlite(String)
}

///|
#derive(Eq, Debug)
pub(all) struct OpenOptions {
  read_only : Bool
  create_if_missing : Bool
  wal_mode : Bool
  busy_timeout_ms : Int32
  target : DbTarget
}

///|
pub fn OpenOptions::default() -> OpenOptions {
  {
    read_only: false,
    create_if_missing: true,
    wal_mode: true,
    busy_timeout_ms: 500,
    target: NativeAmalgamation(amalgamation_c_flags()),
  }
}

///|
pub fn OpenOptions::web_opfs(origin_scope : String) -> OpenOptions {
  {
    read_only: false,
    create_if_missing: true,
    wal_mode: false,
    busy_timeout_ms: 500,
    target: WebOpfsWasmSqlite(origin_scope),
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SqlMigration {
  version : Int32
  name : String
  up_sql : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct AmalgamationPlan {
  target_triple : String
  c_sources : Array[String]
  cflags : Array[String]
  system_libs : Array[String]
  uses_external_sqlite_dylib : Bool
  notes : String
}

///|
#derive(Eq, Debug)
pub(all) suberror DbError {
  OpenFailed(String)
  PrepareFailed(String)
  BindFailed(String)
  StepFailed(String)
  ConstraintViolation(String)
  AuthorizerDenied(String)
  Busy(String)
  Closed(String)
  MigrationFailed(Int32, String)
}

///|
pub impl Show for DbError with fn output(self, logger) {
  let msg = match self {
    OpenFailed(s) => "OpenFailed(\{s})"
    PrepareFailed(s) => "PrepareFailed(\{s})"
    BindFailed(s) => "BindFailed(\{s})"
    StepFailed(s) => "StepFailed(\{s})"
    ConstraintViolation(s) => "ConstraintViolation(\{s})"
    AuthorizerDenied(s) => "AuthorizerDenied(\{s})"
    Busy(s) => "Busy(\{s})"
    Closed(s) => "Closed(\{s})"
    MigrationFailed(v, s) => "MigrationFailed(\{v}, \{s})"
  }
  logger.write_string(msg)
}

///|
pub(open) trait PreparedStmt {
  fn bind(Self, index : Int32, val : SqlValue) -> Unit raise DbError
  fn bind_all(Self, values : Array[SqlValue]) -> Unit raise DbError
  fn step(Self) -> StepResult raise DbError
  fn rows(Self) -> Array[SqlRow] raise DbError
  fn reset(Self) -> Unit raise DbError
  fn finalize(Self) -> Unit
}

///|
pub(open) trait SqliteConn {
  fn prepare(Self, sql : String) -> &PreparedStmt raise DbError
  fn exec(Self, sql : String) -> Unit raise DbError
  fn changes(Self) -> Int32
  fn last_insert_rowid(Self) -> Int64
  fn begin_savepoint(Self, name : String) -> Unit raise DbError
  fn release_savepoint(Self, name : String) -> Unit raise DbError
  fn rollback_to_savepoint(Self, name : String) -> Unit raise DbError
  fn user_version(Self) -> Int32 raise DbError
  fn set_user_version(Self, version : Int32) -> Unit raise DbError
  fn close(Self) -> Unit
}

///|
/// Shared SQL authorizer policy: rejects ATTACH/DETACH and load_extension outside
/// string literals so app sandboxes cannot escape `<app_data>/<name>.sqlite`.
pub fn check_sql_authorizer(sql : String) -> Result[Unit, String] {
  let len = sql.length()
  let mut i = 0
  let mut in_single = false
  let mut in_double = false
  let cur = StringBuilder()
  let tokens : Array[String] = []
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
        if i + 1 < len && sql[i + 1].to_int() == 34 {
          i = i + 2
          continue
        }
        in_double = false
      }
      i = i + 1
      continue
    }
    if ch == 39 {
      if cur.to_string() != "" {
        tokens.push(cur.to_string().to_upper())
        cur.reset()
      }
      in_single = true
      i = i + 1
      continue
    }
    if ch == 34 {
      if cur.to_string() != "" {
        tokens.push(cur.to_string().to_upper())
        cur.reset()
      }
      in_double = true
      i = i + 1
      continue
    }
    if ch == 45 && i + 1 < len && sql[i + 1].to_int() == 45 {
      if cur.to_string() != "" {
        tokens.push(cur.to_string().to_upper())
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
    } else if cur.to_string() != "" {
      tokens.push(cur.to_string().to_upper())
      cur.reset()
    }
    i = i + 1
  }
  if cur.to_string() != "" {
    tokens.push(cur.to_string().to_upper())
  }
  for tok in tokens {
    if tok == "ATTACH" || tok == "DETACH" || tok == "LOAD_EXTENSION" {
      return Err("authorizer denied \{tok} outside sandbox")
    }
  }
  Ok(())
}

///|
pub(open) trait SqliteDriver {
  fn open(Self, path : String, options~ : OpenOptions) -> &SqliteConn raise DbError
  fn driver_name(Self) -> String
}

///|
fn valid_savepoint_name(name : String) -> Bool {
  if name == "" || name.length() > 64 {
    return false
  }
  for c in name {
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Execute `body` inside a named SQLite SAVEPOINT, automatically releasing on
/// success or rolling back (and releasing) on error.
pub fn[T] with_savepoint(
  conn : &SqliteConn,
  name : String,
  body : () -> T raise DbError,
) -> T raise DbError {
  if !valid_savepoint_name(name) {
    raise DbError::PrepareFailed("invalid savepoint name: \{name}")
  }
  conn.begin_savepoint(name)
  errdefer (try {
    conn.rollback_to_savepoint(name)
    conn.release_savepoint(name)
  } catch {
    _ => ()
  })
  let result = body()
  conn.release_savepoint(name)
  result
}

///|
/// Run ordered, idempotent schema migrations using PRAGMA user_version and
/// transactional SAVEPOINT isolation. Returns the final schema version.
pub fn run_migrations(
  conn : &SqliteConn,
  migrations : Array[SqlMigration],
) -> Int32 raise DbError {
  let mut expected_prev = 0
  for m in migrations {
    if m.version <= expected_prev {
      raise DbError::MigrationFailed(
        m.version,
        "migration versions must strictly increase",
      )
    }
    expected_prev = m.version
  }
  let mut current = conn.user_version()
  for m in migrations {
    if m.version <= current {
      continue
    }
    let sp_name = "caps_mig_v\{m.version}"
    try {
      with_savepoint(conn, sp_name, () => {
        for stmt in m.up_sql {
          conn.exec(stmt)
        }
        conn.set_user_version(m.version)
      })
      current = m.version
    } catch {
      err =>
        raise DbError::MigrationFailed(
          m.version,
          "migration \{m.name} failed: \{err}",
        )
    }
  }
  current
}

///|
/// Standard C11 amalgamation flags used identically across macOS, iOS,
/// Android NDK, Linux (zig cc), and Windows (zig cc / MSVC).
pub fn amalgamation_c_flags() -> Array[String] {
  [
    "-std=c11", "-DSQLITE_THREADSAFE=1", "-DSQLITE_DQS=0", "-DSQLITE_DEFAULT_MEMSTATUS=0",
    "-DSQLITE_OMIT_LOAD_EXTENSION=1", "-DSQLITE_OMIT_DEPRECATED=1", "-DSQLITE_ENABLE_FTS5=1",
    "-DSQLITE_ENABLE_JSON1=1", "-DSQLITE_TEMP_STORE=2",
  ]
}

///|
/// Zero-system-libsqlite3 amalgamation build plan for all 6 targets.
pub fn amalgamation_c_build_plan(target_triple : String) -> AmalgamationPlan {
  if target_triple == "js" || target_triple == "web" {
    return {
      target_triple,
      c_sources: [],
      cflags: [],
      system_libs: [],
      uses_external_sqlite_dylib: false,
      notes: "Web uses OPFS-backed sqlite-wasm worker (no C amalgamation or POSIX FS).",
    }
  }
  let cflags = amalgamation_c_flags()
  let system_libs = if target_triple.has_prefix("windows") {
    []
  } else if target_triple.has_prefix("android") {
    ["-ldl", "-lm"]
  } else if target_triple.has_prefix("linux") {
    ["-lpthread", "-ldl", "-lm"]
  } else {
    // macOS / iOS: libc already includes pthread and math.
    []
  }
  {
    target_triple,
    c_sources: ["vendor/sqlite/sqlite3.c", "sqlite_amalgamation_bridge.c"],
    cflags,
    system_libs,
    uses_external_sqlite_dylib: false,
    notes: "Compiles SQLite amalgamation directly into app-db-sqlite3 static archive; zero system libsqlite3.so/sqlite3.dll dependency.",
  }
}

///|
/// Validate Web OPFS database path policy (rejects traversal and host paths).
pub fn validate_opfs_db_path(
  origin_scope : String,
  name : String,
) -> Result[String, String] {
  if origin_scope == "" ||
    origin_scope.contains("..") ||
    origin_scope.contains("/") ||
    origin_scope.contains("\\") {
    return Err("invalid OPFS origin scope")
  }
  if name == ":memory:" {
    return Ok(":memory:")
  }
  if name == "" ||
    name.contains("..") ||
    name.contains("/") ||
    name.contains("\\") ||
    name.contains("Library/Application Support") {
    return Err("invalid OPFS database name")
  }
  Ok("opfs://\{origin_scope}/db/\{name}")
}
