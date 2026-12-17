///|
/// Portable Health & Fitness capability covering HealthKit / Health Connect
/// sample stores, permission requests, and live pedometer, motion-activity,
/// and barometer streams.
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Health & fitness metric category.
#derive(Eq, Debug)
pub(all) enum HealthMetricKind {
  Steps
  DistanceMeters
  ActiveCaloriesKcal
  HeartRateBpm
  SleepMinutes
  FloorsClimbed
  BodyMassKg
  BloodOxygenPct
  Workout
}

///|
/// Returns the canonical snake_case wire name for a `HealthMetricKind`.
pub fn HealthMetricKind::wire_name(self : HealthMetricKind) -> String {
  match self {
    Steps => "steps"
    DistanceMeters => "distance_meters"
    ActiveCaloriesKcal => "active_calories_kcal"
    HeartRateBpm => "heart_rate_bpm"
    SleepMinutes => "sleep_minutes"
    FloorsClimbed => "floors_climbed"
    BodyMassKg => "body_mass_kg"
    BloodOxygenPct => "blood_oxygen_pct"
    Workout => "workout"
  }
}

///|
/// Parses a wire string into a `HealthMetricKind`.
pub fn HealthMetricKind::from_wire_name(raw : String) -> HealthMetricKind? {
  match raw.trim().to_owned().to_lower() {
    "steps" => Some(Steps)
    "distance_meters" | "distancemeters" | "distance" => Some(DistanceMeters)
    "active_calories_kcal" | "activecalorieskcal" | "calories" =>
      Some(ActiveCaloriesKcal)
    "heart_rate_bpm" | "heartratebpm" | "heart_rate" => Some(HeartRateBpm)
    "sleep_minutes" | "sleepminutes" | "sleep" => Some(SleepMinutes)
    "floors_climbed" | "floorsclimbed" | "floors" => Some(FloorsClimbed)
    "body_mass_kg" | "bodymasskg" | "body_mass" => Some(BodyMassKg)
    "blood_oxygen_pct" | "bloodoxygenpct" | "spo2" => Some(BloodOxygenPct)
    "workout" => Some(Workout)
    _ => None
  }
}

///|
/// Returns the canonical default measurement unit for a `HealthMetricKind`.
pub fn HealthMetricKind::default_unit(self : HealthMetricKind) -> String {
  match self {
    Steps => "count"
    DistanceMeters => "m"
    ActiveCaloriesKcal => "kcal"
    HeartRateBpm => "bpm"
    SleepMinutes => "min"
    FloorsClimbed => "floors"
    BodyMassKg => "kg"
    BloodOxygenPct => "%"
    Workout => "min"
  }
}

///|
/// Access scope requested for health metric permissions.
#derive(Eq, Debug)
pub(all) enum HealthPermissionMode {
  Read
  Write
  ReadWrite
}

///|
/// Returns the canonical wire name for a `HealthPermissionMode`.
pub fn HealthPermissionMode::wire_name(self : HealthPermissionMode) -> String {
  match self {
    Read => "read"
    Write => "write"
    ReadWrite => "read_write"
  }
}

///|
/// Parses a wire string into a `HealthPermissionMode`.
pub fn HealthPermissionMode::from_wire_name(
  raw : String,
) -> HealthPermissionMode? {
  match raw.trim().to_owned().to_lower() {
    "read" => Some(Read)
    "write" => Some(Write)
    "read_write" | "readwrite" => Some(ReadWrite)
    _ => None
  }
}

///|
/// Returns `true` if the permission mode includes read access.
pub fn HealthPermissionMode::allows_read(self : HealthPermissionMode) -> Bool {
  match self {
    Read | ReadWrite => true
    Write => false
  }
}

///|
/// Returns `true` if the permission mode includes write access.
pub fn HealthPermissionMode::allows_write(self : HealthPermissionMode) -> Bool {
  match self {
    Write | ReadWrite => true
    Read => false
  }
}

///|
/// High-level physical motion activity classification (`CMMotionActivity` /
/// Android Activity Recognition).
#derive(Eq, Debug)
pub(all) enum MotionActivityKind {
  Stationary
  Walking
  Running
  Automotive
  Cycling
  Unknown
}

///|
/// Returns the canonical wire name for a `MotionActivityKind`.
pub fn MotionActivityKind::wire_name(self : MotionActivityKind) -> String {
  match self {
    Stationary => "stationary"
    Walking => "walking"
    Running => "running"
    Automotive => "automotive"
    Cycling => "cycling"
    Unknown => "unknown"
  }
}

///|
/// Parses a wire string into a `MotionActivityKind`.
pub fn MotionActivityKind::from_wire_name(raw : String) -> MotionActivityKind? {
  match raw.trim().to_owned().to_lower() {
    "stationary" => Some(Stationary)
    "walking" => Some(Walking)
    "running" => Some(Running)
    "automotive" => Some(Automotive)
    "cycling" => Some(Cycling)
    "unknown" => Some(Unknown)
    _ => None
  }
}

///|
/// Recorded health measurement over `[start_ms, end_ms]`.
#derive(Eq, Debug)
pub(all) struct HealthSample {
  id : String
  kind : HealthMetricKind
  value : Double
  unit : String
  start_ms : Int64
  end_ms : Int64
  source_name : String?
}

///|
/// Constructs a `HealthSample`, defaulting `unit` from `kind.default_unit()`.
pub fn HealthSample::new(
  id~ : String = "",
  kind : HealthMetricKind,
  value : Double,
  unit~ : String = "",
  start_ms : Int64,
  end_ms : Int64,
  source_name~ : String? = None,
) -> HealthSample {
  let resolved_unit = if unit.trim().to_owned() == "" {
    kind.default_unit()
  } else {
    unit
  }
  { id, kind, value, unit: resolved_unit, start_ms, end_ms, source_name, }
}

///|
/// Live pedometer step-counter window emitted by `watch_steps`.
#derive(Eq, Debug)
pub(all) struct StepWindowSample {
  steps : Int64
  distance_m : Double?
  floors_ascended : Int32?
  since_ms : Int64
  timestamp_ms : Int64
  gap : Bool
}

///|
/// Constructs a `StepWindowSample`.
pub fn StepWindowSample::new(
  steps : Int64,
  distance_m~ : Double? = None,
  floors_ascended~ : Int32? = None,
  since_ms : Int64,
  timestamp_ms : Int64,
  gap~ : Bool = false,
) -> StepWindowSample {
  { steps, distance_m, floors_ascended, since_ms, timestamp_ms, gap, }
}

///|
/// Live barometric pressure and relative altitude reading emitted by `watch_pressure`.
#derive(Eq, Debug)
pub(all) struct BarometerSample {
  pressure_pa : Double
  relative_altitude_m : Double?
  timestamp_ms : Int64
}

///|
/// Constructs a `BarometerSample`.
pub fn BarometerSample::new(
  pressure_pa : Double,
  relative_altitude_m~ : Double? = None,
  timestamp_ms : Int64,
) -> BarometerSample {
  { pressure_pa, relative_altitude_m, timestamp_ms, }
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
fn json_bool_or(obj : Map[String, Json], key : String, def : Bool) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => def
  }
}

///|
fn json_opt_f64(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn json_opt_i32(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
/// Encodes a `HealthSample` to `Json`.
pub fn HealthSample::to_json(self : HealthSample) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("id", Json::string(self.id))
  obj.set("kind", Json::string(self.kind.wire_name()))
  obj.set("value", Json::number(self.value))
  obj.set("unit", Json::string(self.unit))
  obj.set("start_ms", Json::number(self.start_ms.to_double()))
  obj.set("end_ms", Json::number(self.end_ms.to_double()))
  obj.set(
    "source_name",
    match self.source_name {
      Some(s) => Json::string(s)
      None => Json::null()
    },
  )
  Json::object(obj)
}

///|
/// Decodes a `HealthSample` from `Json`.
pub fn HealthSample::from_json(raw : Json) -> Result[HealthSample, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("HealthSample must be a JSON object")
  }
  let kind_str = match obj.get("kind") {
    Some(String(s)) => s
    _ => return Err("HealthSample missing string field 'kind'")
  }
  let kind = match HealthMetricKind::from_wire_name(kind_str) {
    Some(k) => k
    None => return Err("unknown HealthMetricKind: \{kind_str}")
  }
  let value = match obj.get("value") {
    Some(Number(n, ..)) => n
    _ => return Err("HealthSample missing numeric field 'value'")
  }
  let start_ms = match obj.get("start_ms") {
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("HealthSample missing numeric field 'start_ms'")
  }
  let end_ms = match obj.get("end_ms") {
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("HealthSample missing numeric field 'end_ms'")
  }
  let raw_unit = json_str_or(obj, "unit", "")
  let unit = if raw_unit.trim().to_owned() == "" {
    kind.default_unit()
  } else {
    raw_unit
  }
  Ok({
    id: json_str_or(obj, "id", ""),
    kind,
    value,
    unit,
    start_ms,
    end_ms,
    source_name: json_opt_str(obj, "source_name"),
  })
}

///|
/// Encodes a `StepWindowSample` to `Json`.
pub fn StepWindowSample::to_json(self : StepWindowSample) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("steps", Json::number(self.steps.to_double()))
  obj.set(
    "distance_m",
    match self.distance_m {
      Some(d) => Json::number(d)
      None => Json::null()
    },
  )
  obj.set(
    "floors_ascended",
    match self.floors_ascended {
      Some(f) => Json::number(f.to_double())
      None => Json::null()
    },
  )
  obj.set("since_ms", Json::number(self.since_ms.to_double()))
  obj.set("timestamp_ms", Json::number(self.timestamp_ms.to_double()))
  obj.set("gap", Json::boolean(self.gap))
  Json::object(obj)
}

///|
/// Decodes a `StepWindowSample` from `Json`.
pub fn StepWindowSample::from_json(
  raw : Json,
) -> Result[StepWindowSample, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("StepWindowSample must be a JSON object")
  }
  let steps = match obj.get("steps") {
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("StepWindowSample missing numeric field 'steps'")
  }
  let since_ms = match obj.get("since_ms") {
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("StepWindowSample missing numeric field 'since_ms'")
  }
  let timestamp_ms = match obj.get("timestamp_ms") {
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("StepWindowSample missing numeric field 'timestamp_ms'")
  }
  Ok({
    steps,
    distance_m: json_opt_f64(obj, "distance_m"),
    floors_ascended: json_opt_i32(obj, "floors_ascended"),
    since_ms,
    timestamp_ms,
    gap: json_bool_or(obj, "gap", false),
  })
}

///|
/// Encodes a `BarometerSample` to `Json`.
pub fn BarometerSample::to_json(self : BarometerSample) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("pressure_pa", Json::number(self.pressure_pa))
  obj.set(
    "relative_altitude_m",
    match self.relative_altitude_m {
      Some(a) => Json::number(a)
      None => Json::null()
    },
  )
  obj.set("timestamp_ms", Json::number(self.timestamp_ms.to_double()))
  Json::object(obj)
}

///|
/// Decodes a `BarometerSample` from `Json`.
pub fn BarometerSample::from_json(
  raw : Json,
) -> Result[BarometerSample, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("BarometerSample must be a JSON object")
  }
  let pressure_pa = match obj.get("pressure_pa") {
    Some(Number(n, ..)) => n
    _ => return Err("BarometerSample missing numeric field 'pressure_pa'")
  }
  let timestamp_ms = match obj.get("timestamp_ms") {
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("BarometerSample missing numeric field 'timestamp_ms'")
  }
  Ok({
    pressure_pa,
    relative_altitude_m: json_opt_f64(obj, "relative_altitude_m"),
    timestamp_ms,
  })
}

///|
/// Platform driver contract for HealthKit / Health Connect stores and live
/// pedometer, motion activity, and barometer sensor streams.
pub(open) trait HealthDriver {
  fn is_available(Self) -> Bool = _
  fn request_permissions(Self, Array[HealthMetricKind], HealthPermissionMode) -> Result[
    Bool,
    String,
  ] = _
  fn query_samples(Self, HealthMetricKind, Int64, Int64) -> Result[
    Array[HealthSample],
    String,
  ] = _
  fn write_sample(Self, HealthSample) -> Result[HealthSample, String] = _
  fn watch_steps(Self, (StepWindowSample) -> Unit) -> Result[Int64, String] = _
  fn watch_activity(Self, (MotionActivityKind) -> Unit) -> Result[Int64, String] = _
  fn watch_pressure(Self, (BarometerSample) -> Unit) -> Result[Int64, String] = _
  fn stop_watch(Self, Int64) -> Bool = _
}

///|
impl HealthDriver with fn is_available(_self) {
  false
}

///|
impl HealthDriver with fn request_permissions(_self, _kinds, _mode) {
  Err("health permissions unavailable")
}

///|
impl HealthDriver with fn query_samples(_self, _kind, _start_ms, _end_ms) {
  Err("health store unavailable")
}

///|
impl HealthDriver with fn write_sample(_self, _sample) {
  Err("health store unavailable")
}

///|
impl HealthDriver with fn watch_steps(_self, _cb) {
  Err("step watch unavailable")
}

///|
impl HealthDriver with fn watch_activity(_self, _cb) {
  Err("activity watch unavailable")
}

///|
impl HealthDriver with fn watch_pressure(_self, _cb) {
  Err("barometer watch unavailable")
}

///|
impl HealthDriver with fn stop_watch(_self, _watch_id) {
  false
}

///|
/// Deterministic in-memory `HealthDriver` for tests and headless environments.
pub struct MemoryHealthDriver {
  priv mut available : Bool
  priv mut auto_grant_permissions : Bool
  priv mut enforce_permissions : Bool
  priv read_grants : Map[String, Bool]
  priv write_grants : Map[String, Bool]
  priv samples : Map[String, HealthSample]
  priv mut next_sample_id : Int64
  priv mut next_watch_id : Int64
  priv step_watchers : Map[Int64, (StepWindowSample) -> Unit]
  priv activity_watchers : Map[Int64, (MotionActivityKind) -> Unit]
  priv pressure_watchers : Map[Int64, (BarometerSample) -> Unit]
  priv mut last_steps : StepWindowSample?
  priv mut last_activity : MotionActivityKind?
  priv mut last_pressure : BarometerSample?
}

///|
/// Creates a `MemoryHealthDriver` with configurable availability and permission policies.
pub fn MemoryHealthDriver::new(
  available~ : Bool = true,
  auto_grant_permissions~ : Bool = true,
  enforce_permissions~ : Bool = false,
) -> MemoryHealthDriver {
  {
    available,
    auto_grant_permissions,
    enforce_permissions,
    read_grants: Map([]),
    write_grants: Map([]),
    samples: Map([]),
    next_sample_id: 1L,
    next_watch_id: 1L,
    step_watchers: Map([]),
    activity_watchers: Map([]),
    pressure_watchers: Map([]),
    last_steps: None,
    last_activity: None,
    last_pressure: None,
  }
}

///|
/// Toggles whether simulated health services and streams are available.
pub fn MemoryHealthDriver::set_available(
  self : MemoryHealthDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Configures whether `request_permissions` grants (`true`) or denies (`false`) requests.
pub fn MemoryHealthDriver::set_auto_grant_permissions(
  self : MemoryHealthDriver,
  grant : Bool,
) -> Unit {
  self.auto_grant_permissions = grant
}

///|
/// Toggles whether `query_samples` and `write_sample` require prior granted permissions.
pub fn MemoryHealthDriver::set_enforce_permissions(
  self : MemoryHealthDriver,
  enforce : Bool,
) -> Unit {
  self.enforce_permissions = enforce
}

///|
/// Revokes all previously granted read and write permissions.
pub fn MemoryHealthDriver::revoke_permissions(
  self : MemoryHealthDriver,
) -> Unit {
  self.read_grants.clear()
  self.write_grants.clear()
}

///|
/// Checks whether `kind` has been granted for `mode`.
pub fn MemoryHealthDriver::has_permission(
  self : MemoryHealthDriver,
  kind : HealthMetricKind,
  mode : HealthPermissionMode,
) -> Bool {
  let key = kind.wire_name()
  let has_read = match self.read_grants.get(key) {
    Some(true) => true
    _ => false
  }
  let has_write = match self.write_grants.get(key) {
    Some(true) => true
    _ => false
  }
  match mode {
    Read => has_read
    Write => has_write
    ReadWrite => has_read && has_write
  }
}

///|
/// Returns the total number of stored health samples.
pub fn MemoryHealthDriver::sample_count(self : MemoryHealthDriver) -> Int32 {
  self.samples.length()
}

///|
/// Returns the total number of active stream watches across steps, activity, and barometer.
pub fn MemoryHealthDriver::active_watch_count(
  self : MemoryHealthDriver,
) -> Int32 {
  self.step_watchers.length() +
  self.activity_watchers.length() +
  self.pressure_watchers.length()
}

///|
/// Emits a simulated `StepWindowSample` to all active step watchers.
/// Returns the number of watchers notified.
pub fn MemoryHealthDriver::emit_steps(
  self : MemoryHealthDriver,
  sample : StepWindowSample,
) -> Int32 {
  self.last_steps = Some(sample)
  let mut delivered = 0
  for _, cb in self.step_watchers {
    cb(sample)
    delivered += 1
  }
  delivered
}

///|
/// Emits a simulated `MotionActivityKind` transition to all active activity watchers.
/// Returns the number of watchers notified.
pub fn MemoryHealthDriver::emit_activity(
  self : MemoryHealthDriver,
  activity : MotionActivityKind,
) -> Int32 {
  self.last_activity = Some(activity)
  let mut delivered = 0
  for _, cb in self.activity_watchers {
    cb(activity)
    delivered += 1
  }
  delivered
}

///|
/// Emits a simulated `BarometerSample` to all active barometer watchers.
/// Returns the number of watchers notified.
pub fn MemoryHealthDriver::emit_pressure(
  self : MemoryHealthDriver,
  sample : BarometerSample,
) -> Int32 {
  self.last_pressure = Some(sample)
  let mut delivered = 0
  for _, cb in self.pressure_watchers {
    cb(sample)
    delivered += 1
  }
  delivered
}

///|
/// Returns the most recently emitted step window sample, if any.
pub fn MemoryHealthDriver::latest_steps(
  self : MemoryHealthDriver,
) -> StepWindowSample? {
  self.last_steps
}

///|
/// Returns the most recently emitted motion activity classification, if any.
pub fn MemoryHealthDriver::latest_activity(
  self : MemoryHealthDriver,
) -> MotionActivityKind? {
  self.last_activity
}

///|
/// Returns the most recently emitted barometer sample, if any.
pub fn MemoryHealthDriver::latest_pressure(
  self : MemoryHealthDriver,
) -> BarometerSample? {
  self.last_pressure
}

///|
pub impl HealthDriver for MemoryHealthDriver with fn is_available(self) {
  self.available
}

///|
pub impl HealthDriver for MemoryHealthDriver with fn request_permissions(
  self,
  kinds,
  mode,
) {
  if !self.available {
    return Err("health store unavailable")
  }
  if kinds.is_empty() {
    return Err("metric kinds must not be empty")
  }
  if !self.auto_grant_permissions {
    return Ok(false)
  }
  for kind in kinds {
    let key = kind.wire_name()
    if mode.allows_read() {
      self.read_grants.set(key, true)
    }
    if mode.allows_write() {
      self.write_grants.set(key, true)
    }
  }
  Ok(true)
}

///|
pub impl HealthDriver for MemoryHealthDriver with fn query_samples(
  self,
  kind,
  start_ms,
  end_ms,
) {
  if !self.available {
    return Err("health store unavailable")
  }
  if end_ms < start_ms {
    return Err("end_ms must be >= start_ms")
  }
  if self.enforce_permissions && !self.has_permission(kind, Read) {
    return Err("read permission not granted for \{kind.wire_name()}")
  }
  let out : Array[HealthSample] = []
  for _, s in self.samples {
    if s.kind == kind && s.end_ms >= start_ms && s.start_ms <= end_ms {
      out.push(s)
    }
  }
  out.sort_by(fn(a, b) {
    if a.start_ms < b.start_ms {
      -1
    } else if a.start_ms > b.start_ms {
      1
    } else if a.end_ms < b.end_ms {
      -1
    } else if a.end_ms > b.end_ms {
      1
    } else {
      a.id.compare(b.id)
    }
  })
  Ok(out)
}

///|
pub impl HealthDriver for MemoryHealthDriver with fn write_sample(self, sample) {
  if !self.available {
    return Err("health store unavailable")
  }
  if sample.value.is_nan() || sample.value.is_inf() {
    return Err("sample value must be finite")
  }
  if sample.end_ms < sample.start_ms {
    return Err("sample end_ms must be >= start_ms")
  }
  if self.enforce_permissions && !self.has_permission(sample.kind, Write) {
    return Err("write permission not granted for \{sample.kind.wire_name()}")
  }
  let assigned_id = if sample.id.trim().to_owned() == "" {
    let seq = self.next_sample_id
    self.next_sample_id += 1L
    "sample-\{seq}"
  } else {
    sample.id.trim().to_owned()
  }
  let unit = if sample.unit.trim().to_owned() == "" {
    sample.kind.default_unit()
  } else {
    sample.unit
  }
  let saved : HealthSample = { ..sample, id: assigned_id, unit, }
  self.samples.set(assigned_id, saved)
  Ok(saved)
}

///|
pub impl HealthDriver for MemoryHealthDriver with fn watch_steps(self, cb) {
  if !self.available {
    return Err("step watch unavailable")
  }
  let id = self.next_watch_id
  self.next_watch_id += 1L
  self.step_watchers.set(id, cb)
  Ok(id)
}

///|
pub impl HealthDriver for MemoryHealthDriver with fn watch_activity(self, cb) {
  if !self.available {
    return Err("activity watch unavailable")
  }
  let id = self.next_watch_id
  self.next_watch_id += 1L
  self.activity_watchers.set(id, cb)
  Ok(id)
}

///|
pub impl HealthDriver for MemoryHealthDriver with fn watch_pressure(self, cb) {
  if !self.available {
    return Err("barometer watch unavailable")
  }
  let id = self.next_watch_id
  self.next_watch_id += 1L
  self.pressure_watchers.set(id, cb)
  Ok(id)
}

///|
pub impl HealthDriver for MemoryHealthDriver with fn stop_watch(self, watch_id) {
  if self.step_watchers.contains(watch_id) {
    self.step_watchers.remove(watch_id)
    return true
  }
  if self.activity_watchers.contains(watch_id) {
    self.activity_watchers.remove(watch_id)
    return true
  }
  if self.pressure_watchers.contains(watch_id) {
    self.pressure_watchers.remove(watch_id)
    return true
  }
  false
}

///|
/// High-level portable host facade and JSON op dispatcher over any `HealthDriver`.
pub struct HealthHost(&HealthDriver)

///|
/// Wraps a concrete `HealthDriver` implementation in a `HealthHost`.
pub fn[D : HealthDriver] HealthHost::new(driver : D) -> HealthHost {
  HealthHost(driver)
}

///|
/// Wraps a trait object `&HealthDriver` in a `HealthHost`.
pub fn HealthHost::new_dyn(driver : &HealthDriver) -> HealthHost {
  HealthHost(driver)
}

///|
/// Returns `true` when the underlying health store/sensors are available.
pub fn HealthHost::is_available(self : HealthHost) -> Bool {
  self.0.is_available()
}

///|
/// Requests read/write permissions for the specified `kinds`.
pub fn HealthHost::request_permissions(
  self : HealthHost,
  kinds : Array[HealthMetricKind],
  mode : HealthPermissionMode,
) -> Result[Bool, String] {
  if kinds.is_empty() {
    return Err("metric kinds must not be empty")
  }
  self.0.request_permissions(kinds, mode)
}

///|
/// Queries health samples of `kind` overlapping `[start_ms, end_ms]`.
pub fn HealthHost::query_samples(
  self : HealthHost,
  kind : HealthMetricKind,
  start_ms : Int64,
  end_ms : Int64,
) -> Result[Array[HealthSample], String] {
  if end_ms < start_ms {
    return Err("end_ms must be >= start_ms")
  }
  self.0.query_samples(kind, start_ms, end_ms)
}

///|
/// Writes a validated `HealthSample` to the health store.
pub fn HealthHost::write_sample(
  self : HealthHost,
  sample : HealthSample,
) -> Result[HealthSample, String] {
  if sample.value.is_nan() || sample.value.is_inf() {
    return Err("sample value must be finite")
  }
  if sample.end_ms < sample.start_ms {
    return Err("sample end_ms must be >= start_ms")
  }
  self.0.write_sample(sample)
}

///|
/// Starts watching live pedometer step windows and returns a watch identifier.
pub fn HealthHost::watch_steps(
  self : HealthHost,
  cb : (StepWindowSample) -> Unit,
) -> Result[Int64, String] {
  self.0.watch_steps(cb)
}

///|
/// Starts watching live motion activity transitions and returns a watch identifier.
pub fn HealthHost::watch_activity(
  self : HealthHost,
  cb : (MotionActivityKind) -> Unit,
) -> Result[Int64, String] {
  self.0.watch_activity(cb)
}

///|
/// Starts watching live barometric pressure samples and returns a watch identifier.
pub fn HealthHost::watch_pressure(
  self : HealthHost,
  cb : (BarometerSample) -> Unit,
) -> Result[Int64, String] {
  self.0.watch_pressure(cb)
}

///|
/// Stops an active step, activity, or barometer watch by identifier.
pub fn HealthHost::stop_watch(self : HealthHost, watch_id : Int64) -> Bool {
  self.0.stop_watch(watch_id)
}

///|
fn health_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn health_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn parse_payload_object(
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
/// Dispatches a Health RPC operation `(op, payload_json)` and returns a JSON response.
///
/// Supported ops (snake_case and camelCase aliases):
/// `is_available`, `request_permissions`, `query_samples`, `write_sample`,
/// `watch_steps`, `watch_activity`, `watch_pressure`, `stop_watch`.
pub fn HealthHost::dispatch_op(
  self : HealthHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match parse_payload_object(payload_json) {
    Ok(m) => m
    Err(msg) => return health_err_json(msg)
  }
  match op {
    "is_available" | "isAvailable" =>
      health_ok_json([("available", Json::boolean(self.is_available()))])
    "request_permissions" | "requestPermissions" => {
      let kinds_arr = match obj.get("kinds") {
        Some(Array(items)) => items
        _ => return health_err_json("missing array field 'kinds'")
      }
      let kinds : Array[HealthMetricKind] = []
      for item in kinds_arr {
        match item {
          String(s) =>
            match HealthMetricKind::from_wire_name(s) {
              Some(k) => kinds.push(k)
              None => return health_err_json("unknown HealthMetricKind: \{s}")
            }
          _ => return health_err_json("field 'kinds' elements must be strings")
        }
      }
      let mode_str = json_str_or(obj, "mode", "read")
      let mode = match HealthPermissionMode::from_wire_name(mode_str) {
        Some(m) => m
        None =>
          return health_err_json("unknown HealthPermissionMode: \{mode_str}")
      }
      match self.request_permissions(kinds, mode) {
        Ok(granted) => health_ok_json([("granted", Json::boolean(granted))])
        Err(msg) => health_err_json(msg)
      }
    }
    "query_samples" | "querySamples" => {
      let kind_str = match obj.get("kind") {
        Some(String(s)) => s
        _ => return health_err_json("missing string field 'kind'")
      }
      let kind = match HealthMetricKind::from_wire_name(kind_str) {
        Some(k) => k
        None => return health_err_json("unknown HealthMetricKind: \{kind_str}")
      }
      let start_ms = match obj.get("start_ms") {
        Some(Number(n, ..)) => n.to_int64()
        _ => return health_err_json("missing numeric field 'start_ms'")
      }
      let end_ms = match obj.get("end_ms") {
        Some(Number(n, ..)) => n.to_int64()
        _ => return health_err_json("missing numeric field 'end_ms'")
      }
      match self.query_samples(kind, start_ms, end_ms) {
        Ok(samples) => {
          let arr : Array[Json] = Array(capacity=samples.length())
          for s in samples {
            arr.push(s.to_json())
          }
          health_ok_json([("samples", Json::array(arr))])
        }
        Err(msg) => health_err_json(msg)
      }
    }
    "write_sample" | "writeSample" => {
      let sample_json = match obj.get("sample") {
        Some(v) => v
        None => Json::object(obj)
      }
      let sample = match HealthSample::from_json(sample_json) {
        Ok(s) => s
        Err(msg) => return health_err_json(msg)
      }
      match self.write_sample(sample) {
        Ok(saved) => health_ok_json([("sample", saved.to_json())])
        Err(msg) => health_err_json(msg)
      }
    }
    "watch_steps" | "watchSteps" =>
      match self.watch_steps(fn(_s) { () }) {
        Ok(id) => health_ok_json([("watch_id", Json::number(id.to_double()))])
        Err(msg) => health_err_json(msg)
      }
    "watch_activity" | "watchActivity" =>
      match self.watch_activity(fn(_a) { () }) {
        Ok(id) => health_ok_json([("watch_id", Json::number(id.to_double()))])
        Err(msg) => health_err_json(msg)
      }
    "watch_pressure" | "watchPressure" =>
      match self.watch_pressure(fn(_p) { () }) {
        Ok(id) => health_ok_json([("watch_id", Json::number(id.to_double()))])
        Err(msg) => health_err_json(msg)
      }
    "stop_watch" | "stopWatch" => {
      let watch_id = match obj.get("watch_id") {
        Some(Number(n, ..)) => n.to_int64()
        _ => return health_err_json("missing numeric field 'watch_id'")
      }
      health_ok_json([("stopped", Json::boolean(self.stop_watch(watch_id)))])
    }
    _ => health_err_json("unknown health op: \{op}")
  }
}
