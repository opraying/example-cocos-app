///|
/// Portable process-exit and main-thread hang diagnostics capability
/// (`supported_targets = "native+js"`, 0 C stubs).
///
/// Maps onto Android 11+ `ActivityManager.getHistoricalProcessExitReasons`
/// (`ApplicationExitInfo`), Apple `MetricKit` (`MXCrashDiagnostic` / `MXHangDiagnostic`),
/// Windows WER / watchdog telemetry, and Linux signal/crash logs.

///|
/// Normalized classification of why a previous app process terminated.
#derive(Eq, Debug)
pub(all) enum ExitReasonKind {
  Normal
  Anr
  LowMemory
  NativeCrash
  JavaCrash
  ExcessiveResourceUsage
  UserRequested
  SystemUpdate
  Watchdog
  Other(String)
}

///|
/// Returns the canonical snake_case wire string for an `ExitReasonKind`.
pub fn ExitReasonKind::wire_name(self : ExitReasonKind) -> String {
  match self {
    Normal => "normal"
    Anr => "anr"
    LowMemory => "low_memory"
    NativeCrash => "native_crash"
    JavaCrash => "java_crash"
    ExcessiveResourceUsage => "excessive_resource_usage"
    UserRequested => "user_requested"
    SystemUpdate => "system_update"
    Watchdog => "watchdog"
    Other(detail) =>
      if detail.length() == 0 {
        "other"
      } else {
        "other:\{detail}"
      }
  }
}

///|
/// Parses a canonical wire string back into an `ExitReasonKind`.
pub fn ExitReasonKind::from_wire_name(raw : String) -> ExitReasonKind {
  match raw {
    "normal" => Normal
    "anr" => Anr
    "low_memory" => LowMemory
    "native_crash" => NativeCrash
    "java_crash" => JavaCrash
    "excessive_resource_usage" => ExcessiveResourceUsage
    "user_requested" => UserRequested
    "system_update" => SystemUpdate
    "watchdog" => Watchdog
    "other" => Other("")
    _ =>
      if raw.has_prefix("other:") {
        Other(raw[6:].to_owned())
      } else {
        Other(raw)
      }
  }
}

///|
/// Structured report of a historical process termination (e.g. ANR, OOM, crash).
#derive(Eq, Debug)
pub(all) struct ProcessExitReport {
  kind : ExitReasonKind
  timestamp_ms : Int64
  process_name : String
  importance : Int32
  pss_kb : Int64
  rss_kb : Int64
  description : String
  trace_excerpt : String?
}

///|
/// Constructs a `ProcessExitReport` with sensible defaults.
pub fn ProcessExitReport::new(
  kind~ : ExitReasonKind = Normal,
  timestamp_ms~ : Int64 = 0L,
  process_name~ : String = "",
  importance~ : Int32 = 0,
  pss_kb~ : Int64 = 0L,
  rss_kb~ : Int64 = 0L,
  description~ : String = "",
  trace_excerpt~ : String? = None,
) -> ProcessExitReport {
  {
    kind,
    timestamp_ms,
    process_name,
    importance,
    pss_kb,
    rss_kb,
    description,
    trace_excerpt,
  }
}

///|
/// Structured report of a UI / main-thread stall or hang event.
#derive(Eq, Debug)
pub(all) struct HangReport {
  duration_ms : Int64
  thread_name : String
  stack_summary : String
  timestamp_ms : Int64
}

///|
/// Constructs a `HangReport` with sensible defaults.
pub fn HangReport::new(
  duration_ms~ : Int64 = 0L,
  thread_name~ : String = "main",
  stack_summary~ : String = "",
  timestamp_ms~ : Int64 = 0L,
) -> HangReport {
  { duration_ms, thread_name, stack_summary, timestamp_ms, }
}

///|
/// Encodes a `ProcessExitReport` to `Json`.
pub fn ProcessExitReport::to_json(self : ProcessExitReport) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("kind", Json::string(self.kind.wire_name()))
  obj.set("timestamp_ms", Json::number(self.timestamp_ms.to_double()))
  obj.set("process_name", Json::string(self.process_name))
  obj.set("importance", Json::number(self.importance.to_double()))
  obj.set("pss_kb", Json::number(self.pss_kb.to_double()))
  obj.set("rss_kb", Json::number(self.rss_kb.to_double()))
  obj.set("description", Json::string(self.description))
  obj.set(
    "trace_excerpt",
    match self.trace_excerpt {
      Some(t) => Json::string(t)
      None => Json::null()
    },
  )
  Json::object(obj)
}

///|
/// Encodes a `ProcessExitReport` to a JSON string.
pub fn ProcessExitReport::to_json_string(self : ProcessExitReport) -> String {
  self.to_json().stringify()
}

///|
fn json_str_or(obj : Map[String, Json], key : String, def : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => def
  }
}

///|
fn json_opt_str(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn json_i64_or(obj : Map[String, Json], key : String, def : Int64) -> Int64 {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int64()
    _ => def
  }
}

///|
fn json_i32_or(obj : Map[String, Json], key : String, def : Int32) -> Int32 {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => def
  }
}

///|
/// Decodes a `ProcessExitReport` from a `Json` object.
pub fn ProcessExitReport::from_json(
  raw : Json,
) -> Result[ProcessExitReport, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("ProcessExitReport must be a JSON object")
  }
  let kind_str = match obj.get("kind") {
    Some(String(s)) => s
    _ => return Err("ProcessExitReport missing string field 'kind'")
  }
  Ok({
    kind: ExitReasonKind::from_wire_name(kind_str),
    timestamp_ms: json_i64_or(obj, "timestamp_ms", 0L),
    process_name: json_str_or(obj, "process_name", ""),
    importance: json_i32_or(obj, "importance", 0),
    pss_kb: json_i64_or(obj, "pss_kb", 0L),
    rss_kb: json_i64_or(obj, "rss_kb", 0L),
    description: json_str_or(obj, "description", ""),
    trace_excerpt: json_opt_str(obj, "trace_excerpt"),
  })
}

///|
/// Encodes a `HangReport` to `Json`.
pub fn HangReport::to_json(self : HangReport) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("duration_ms", Json::number(self.duration_ms.to_double()))
  obj.set("thread_name", Json::string(self.thread_name))
  obj.set("stack_summary", Json::string(self.stack_summary))
  obj.set("timestamp_ms", Json::number(self.timestamp_ms.to_double()))
  Json::object(obj)
}

///|
/// Encodes a `HangReport` to a JSON string.
pub fn HangReport::to_json_string(self : HangReport) -> String {
  self.to_json().stringify()
}

///|
/// Decodes a `HangReport` from a `Json` object.
pub fn HangReport::from_json(raw : Json) -> Result[HangReport, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("HangReport must be a JSON object")
  }
  Ok({
    duration_ms: json_i64_or(obj, "duration_ms", 0L),
    thread_name: json_str_or(obj, "thread_name", "main"),
    stack_summary: json_str_or(obj, "stack_summary", ""),
    timestamp_ms: json_i64_or(obj, "timestamp_ms", 0L),
  })
}

///|
/// Platform driver contract for harvesting historical process exits and hang reports.
pub(open) trait DiagnosticsDriver {
  fn last_exit_report(Self) -> ProcessExitReport?
  fn recent_exit_reports(Self, Int32) -> Array[ProcessExitReport]
  fn recent_hang_reports(Self, Int32) -> Array[HangReport]
  fn clear_reports(Self) -> Unit
}

///|
/// Deterministic in-memory `DiagnosticsDriver` for tests and headless environments.
pub struct MemoryDiagnosticsDriver {
  priv exit_reports : Array[ProcessExitReport]
  priv hang_reports : Array[HangReport]
}

///|
/// Constructs a `MemoryDiagnosticsDriver` with optional initial reports
/// (oldest-to-newest order; the last pushed report is treated as most recent).
pub fn MemoryDiagnosticsDriver::new(
  exit_reports~ : Array[ProcessExitReport] = [],
  hang_reports~ : Array[HangReport] = [],
) -> MemoryDiagnosticsDriver {
  { exit_reports: exit_reports.copy(), hang_reports: hang_reports.copy(), }
}

///|
/// Appends a simulated `ProcessExitReport` as the latest report.
pub fn MemoryDiagnosticsDriver::record_exit_report(
  self : MemoryDiagnosticsDriver,
  report : ProcessExitReport,
) -> Unit {
  self.exit_reports.push(report)
}

///|
/// Appends a simulated `HangReport` as the latest hang report.
pub fn MemoryDiagnosticsDriver::record_hang_report(
  self : MemoryDiagnosticsDriver,
  report : HangReport,
) -> Unit {
  self.hang_reports.push(report)
}

///|
/// Returns the number of stored process exit reports.
pub fn MemoryDiagnosticsDriver::exit_report_count(
  self : MemoryDiagnosticsDriver,
) -> Int32 {
  self.exit_reports.length()
}

///|
/// Returns the number of stored hang reports.
pub fn MemoryDiagnosticsDriver::hang_report_count(
  self : MemoryDiagnosticsDriver,
) -> Int32 {
  self.hang_reports.length()
}

///|
pub impl DiagnosticsDriver for MemoryDiagnosticsDriver with fn last_exit_report(
  self,
) {
  let n = self.exit_reports.length()
  if n == 0 {
    None
  } else {
    Some(self.exit_reports[n - 1])
  }
}

///|
pub impl DiagnosticsDriver for MemoryDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  if limit <= 0 {
    return []
  }
  let n = self.exit_reports.length()
  let take = if limit < n { limit } else { n }
  let out : Array[ProcessExitReport] = Array(capacity=take)
  for i = 0; i < take; i = i + 1 {
    out.push(self.exit_reports[n - 1 - i])
  }
  out
}

///|
pub impl DiagnosticsDriver for MemoryDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  if limit <= 0 {
    return []
  }
  let n = self.hang_reports.length()
  let take = if limit < n { limit } else { n }
  let out : Array[HangReport] = Array(capacity=take)
  for i = 0; i < take; i = i + 1 {
    out.push(self.hang_reports[n - 1 - i])
  }
  out
}

///|
pub impl DiagnosticsDriver for MemoryDiagnosticsDriver with fn clear_reports(
  self,
) {
  self.exit_reports.clear()
  self.hang_reports.clear()
}

///|
/// High-level portable host facade and JSON op dispatcher over any `DiagnosticsDriver`.
pub struct DiagnosticsHost(&DiagnosticsDriver)

///|
/// Wraps a concrete `DiagnosticsDriver` implementation in a `DiagnosticsHost`.
pub fn[D : DiagnosticsDriver] DiagnosticsHost::new(
  driver : D,
) -> DiagnosticsHost {
  DiagnosticsHost(driver)
}

///|
/// Wraps a trait object `&DiagnosticsDriver` in a `DiagnosticsHost`.
pub fn DiagnosticsHost::new_dyn(driver : &DiagnosticsDriver) -> DiagnosticsHost {
  DiagnosticsHost(driver)
}

///|
/// Returns the most recent process exit report, if any.
pub fn DiagnosticsHost::last_exit_report(
  self : DiagnosticsHost,
) -> ProcessExitReport? {
  self.0.last_exit_report()
}

///|
/// Returns up to `limit` recent process exit reports (newest first).
pub fn DiagnosticsHost::recent_exit_reports(
  self : DiagnosticsHost,
  limit~ : Int32 = 10,
) -> Array[ProcessExitReport] {
  self.0.recent_exit_reports(limit)
}

///|
/// Returns up to `limit` recent hang reports (newest first).
pub fn DiagnosticsHost::recent_hang_reports(
  self : DiagnosticsHost,
  limit~ : Int32 = 10,
) -> Array[HangReport] {
  self.0.recent_hang_reports(limit)
}

///|
/// Clears stored exit and hang diagnostic reports.
pub fn DiagnosticsHost::clear_reports(self : DiagnosticsHost) -> Unit {
  self.0.clear_reports()
}

///|
fn diag_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn diag_err_json(code : String, message : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(code))
  obj.set("message", Json::string(message))
  Json::object(obj).stringify()
}

///|
/// Dispatches a JSON-encoded diagnostics RPC command (`last_exit_report`,
/// `recent_exit_reports`, `recent_hang_reports`, `clear_reports`) and returns
/// a structured JSON response (`{"ok": true, ...}` or `{"ok": false, ...}`).
pub fn DiagnosticsHost::dispatch_op(
  self : DiagnosticsHost,
  op_json : String,
) -> String {
  let parsed = @json.parse(op_json) catch {
    err => return diag_err_json("InvalidJson", "invalid JSON: \{err}")
  }
  let obj = match parsed {
    Object(m) => m
    _ => return diag_err_json("InvalidJson", "request must be a JSON object")
  }
  let op = match obj.get("op") {
    Some(String(s)) => s
    _ => return diag_err_json("InvalidJson", "missing string field 'op'")
  }
  match op {
    "last_exit_report" | "lastExitReport" => {
      let report_json = match self.last_exit_report() {
        Some(r) => r.to_json()
        None => Json::null()
      }
      diag_ok_json([("report", report_json)])
    }
    "recent_exit_reports" | "recentExitReports" => {
      let limit = match obj.get("limit") {
        None | Some(Null) => 10
        Some(Number(n, ..)) => n.to_int()
        _ =>
          return diag_err_json(
            "InvalidJson", "field 'limit' must be an integer",
          )
      }
      let reports = self.recent_exit_reports(limit~)
      let arr : Array[Json] = Array(capacity=reports.length())
      for r in reports {
        arr.push(r.to_json())
      }
      diag_ok_json([("reports", Json::array(arr))])
    }
    "recent_hang_reports" | "recentHangReports" => {
      let limit = match obj.get("limit") {
        None | Some(Null) => 10
        Some(Number(n, ..)) => n.to_int()
        _ =>
          return diag_err_json(
            "InvalidJson", "field 'limit' must be an integer",
          )
      }
      let reports = self.recent_hang_reports(limit~)
      let arr : Array[Json] = Array(capacity=reports.length())
      for r in reports {
        arr.push(r.to_json())
      }
      diag_ok_json([("reports", Json::array(arr))])
    }
    "clear_reports" | "clearReports" => {
      self.clear_reports()
      diag_ok_json([])
    }
    _ => diag_err_json("UnknownOp", "unknown diagnostics op: \{op}")
  }
}
