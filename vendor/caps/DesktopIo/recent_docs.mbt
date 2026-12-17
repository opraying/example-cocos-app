///|
/// Portable OS Recent Documents capability (`RecentDocumentEntry`,
/// `RecentDocsDriver`, `NoopRecentDocsDriver`, `MemoryRecentDocsDriver`,
/// `RecentDocsHost`) for `caps/desktop_io` (`supported_targets = "native+js"`,
/// zero C stubs).

///|
fn recent_doc_basename(path : String) -> String {
  let mut last_sep = -1
  let chars : Array[Char] = []
  for c in path {
    if c == '/' || c == '\\' {
      last_sep = chars.length()
    }
    chars.push(c)
  }
  if last_sep < 0 || last_sep + 1 >= chars.length() {
    path
  } else {
    let sb = StringBuilder()
    for i = last_sep + 1; i < chars.length(); i = i + 1 {
      sb.write_char(chars[i])
    }
    sb.to_string()
  }
}

///|
/// Metadata describing a recently opened or saved document.
#derive(Eq, Debug)
pub(all) struct RecentDocumentEntry {
  path : String
  display_name : String
  mime_type : String?
  last_opened_ms : Int64
}

///|
/// Creates a `RecentDocumentEntry`. If `display_name` is empty, it defaults to
/// the basename extracted from `path`.
pub fn RecentDocumentEntry::new(
  path : String,
  display_name~ : String = "",
  mime_type~ : String? = None,
  last_opened_ms~ : Int64 = 0L,
) -> RecentDocumentEntry {
  let resolved_name = if display_name == "" {
    recent_doc_basename(path)
  } else {
    display_name
  }
  { path, display_name: resolved_name, mime_type, last_opened_ms, }
}

///|
/// Serializes a `RecentDocumentEntry` to JSON.
pub fn RecentDocumentEntry::to_json(self : RecentDocumentEntry) -> Json {
  let obj : Map[String, Json] = Map([
    ("path", Json::string(self.path)),
    ("display_name", Json::string(self.display_name)),
    ("last_opened_ms", Json::number(self.last_opened_ms.to_double())),
  ])
  match self.mime_type {
    Some(m) => obj.set("mime_type", Json::string(m))
    None => obj.set("mime_type", Json::null())
  }
  Json::object(obj)
}

///|
/// Platform backend trait for OS recent-documents lists (macOS
/// `NSDocumentController`, Windows `SHAddToRecentDocs`, Linux
/// `recently-used.xbel`).
pub(open) trait RecentDocsDriver {
  fn is_supported(Self) -> Bool
  fn add_recent(Self, RecentDocumentEntry) -> Bool
  fn list_recent(Self, Int32) -> Array[RecentDocumentEntry]
  fn clear_recent(Self) -> Bool
}

///|
/// Honest no-op `RecentDocsDriver` for mobile OSes and unsupported platforms
/// (`is_supported() == false`, returns `false` / `[]`).
pub struct NoopRecentDocsDriver(Unit)

///|
/// Creates a `NoopRecentDocsDriver`.
pub fn NoopRecentDocsDriver::new() -> NoopRecentDocsDriver {
  NoopRecentDocsDriver(())
}

///|
pub impl RecentDocsDriver for NoopRecentDocsDriver with fn is_supported(_self) {
  false
}

///|
pub impl RecentDocsDriver for NoopRecentDocsDriver with fn add_recent(
  _self,
  _entry,
) {
  false
}

///|
pub impl RecentDocsDriver for NoopRecentDocsDriver with fn list_recent(
  _self,
  _limit,
) {
  []
}

///|
pub impl RecentDocsDriver for NoopRecentDocsDriver with fn clear_recent(_self) {
  false
}

///|
/// Deterministic in-memory `RecentDocsDriver` with path deduplication,
/// most-recently-used (MRU) ordering, and configurable maximum capacity.
pub struct MemoryRecentDocsDriver {
  priv supported : Bool
  priv max_capacity : Int32
  priv entries : Array[RecentDocumentEntry]
}

///|
/// Creates a `MemoryRecentDocsDriver` with configurable `max_entries` (default
/// `20`) and `supported` flag (default `true`).
pub fn MemoryRecentDocsDriver::new(
  max_entries~ : Int32 = 20,
  supported~ : Bool = true,
) -> MemoryRecentDocsDriver {
  let cap = if max_entries < 0 { 0 } else { max_entries }
  { supported, max_capacity: cap, entries: [], }
}

///|
/// Returns the configured maximum number of retained recent documents.
pub fn MemoryRecentDocsDriver::max_entries(
  self : MemoryRecentDocsDriver,
) -> Int32 {
  self.max_capacity
}

///|
/// Returns the current number of stored recent document entries.
pub fn MemoryRecentDocsDriver::len(self : MemoryRecentDocsDriver) -> Int32 {
  self.entries.length()
}

///|
pub impl RecentDocsDriver for MemoryRecentDocsDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl RecentDocsDriver for MemoryRecentDocsDriver with fn add_recent(
  self,
  entry,
) {
  if !self.supported {
    return false
  }
  if entry.path.trim().to_owned() == "" {
    return false
  }
  if self.max_capacity == 0 {
    return true
  }
  // Deduplicate by path and place the new entry at index 0 (MRU order).
  let next : Array[RecentDocumentEntry] = [entry]
  for existing in self.entries {
    if existing.path != entry.path && next.length() < self.max_capacity {
      next.push(existing)
    }
  }
  self.entries.clear()
  for item in next {
    self.entries.push(item)
  }
  true
}

///|
pub impl RecentDocsDriver for MemoryRecentDocsDriver with fn list_recent(
  self,
  limit,
) {
  if !self.supported || limit <= 0 {
    return []
  }
  let count = if limit < self.entries.length() {
    limit
  } else {
    self.entries.length()
  }
  let out : Array[RecentDocumentEntry] = []
  for i = 0; i < count; i = i + 1 {
    out.push(self.entries[i])
  }
  out
}

///|
pub impl RecentDocsDriver for MemoryRecentDocsDriver with fn clear_recent(self) {
  if !self.supported {
    return false
  }
  self.entries.clear()
  true
}

///|
/// Validating host facade and JSON op dispatcher over any `&RecentDocsDriver`.
pub struct RecentDocsHost(&RecentDocsDriver)

///|
/// Wraps a concrete `RecentDocsDriver` implementation in a `RecentDocsHost`.
pub fn[D : RecentDocsDriver] RecentDocsHost::new(driver : D) -> RecentDocsHost {
  RecentDocsHost(driver)
}

///|
/// Wraps a trait object `&RecentDocsDriver` in a `RecentDocsHost`.
pub fn RecentDocsHost::new_dyn(driver : &RecentDocsDriver) -> RecentDocsHost {
  RecentDocsHost(driver)
}

///|
/// Returns whether the platform supports an OS recent-documents list.
pub fn RecentDocsHost::is_supported(self : RecentDocsHost) -> Bool {
  self.0.is_supported()
}

///|
/// Registers a document in the OS recent-documents list. Rejects empty or
/// NUL-containing paths.
pub fn RecentDocsHost::add_recent(
  self : RecentDocsHost,
  entry : RecentDocumentEntry,
) -> Bool {
  if entry.path.trim().to_owned() == "" || entry.path.contains("\u0000") {
    return false
  }
  self.0.add_recent(entry)
}

///|
/// Lists up to `limit` recent documents in most-recently-used order.
pub fn RecentDocsHost::list_recent(
  self : RecentDocsHost,
  limit : Int32,
) -> Array[RecentDocumentEntry] {
  if limit <= 0 {
    return []
  }
  self.0.list_recent(limit)
}

///|
/// Clears all entries from the OS recent-documents list.
pub fn RecentDocsHost::clear_recent(self : RecentDocsHost) -> Bool {
  self.0.clear_recent()
}

///|
fn recent_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn recent_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn parse_recent_payload_obj(
  payload_json : String,
) -> Result[Map[String, Json], String] {
  if payload_json.trim().to_owned() == "" {
    return Ok(Map([]))
  }
  let parsed = @json.parse(payload_json) catch {
    err => return Err("invalid json: \{err}")
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("payload must be a JSON object")
  }
}

///|
/// Dispatches a JSON recent-documents RPC operation `(op, payload_json)` and
/// returns a structured JSON response (`{"ok": true, ...}` or
/// `{"ok": false, "error": ...}`).
pub fn RecentDocsHost::dispatch_op(
  self : RecentDocsHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match parse_recent_payload_obj(payload_json) {
    Ok(m) => m
    Err(msg) => return recent_err_json(msg)
  }
  match op {
    "is_supported" | "isSupported" =>
      recent_ok_json([("supported", Json::boolean(self.is_supported()))])
    "add" | "add_recent" | "addRecent" => {
      let path = match obj.get("path") {
        Some(String(s)) => s
        _ => return recent_err_json("missing string field 'path'")
      }
      if path.trim().to_owned() == "" || path.contains("\u0000") {
        return recent_err_json("field 'path' must be a valid non-empty path")
      }
      let display_name = match obj.get("display_name") {
        None | Some(Null) => ""
        Some(String(s)) => s
        _ => return recent_err_json("field 'display_name' must be a string")
      }
      let mime_type : String? = match obj.get("mime_type") {
        None | Some(Null) => None
        Some(String(s)) => Some(s)
        _ =>
          return recent_err_json("field 'mime_type' must be a string or null")
      }
      let last_opened_ms : Int64 = match obj.get("last_opened_ms") {
        None | Some(Null) => 0L
        Some(Number(n, ..)) => n.to_int64()
        _ => return recent_err_json("field 'last_opened_ms' must be a number")
      }
      let entry = RecentDocumentEntry::new(
        path,
        display_name~,
        mime_type~,
        last_opened_ms~,
      )
      let added = self.add_recent(entry)
      recent_ok_json([("added", Json::boolean(added))])
    }
    "list" | "list_recent" | "listRecent" => {
      let limit : Int32 = match obj.get("limit") {
        None | Some(Null) => 1000
        Some(Number(n, ..)) => n.to_int()
        _ => return recent_err_json("field 'limit' must be a number")
      }
      let entries = self.list_recent(limit)
      let items : Array[Json] = []
      for e in entries {
        items.push(e.to_json())
      }
      recent_ok_json([("entries", Json::array(items))])
    }
    "clear" | "clear_recent" | "clearRecent" =>
      recent_ok_json([("cleared", Json::boolean(self.clear_recent()))])
    other => recent_err_json("unknown recent docs op: \{other}")
  }
}
