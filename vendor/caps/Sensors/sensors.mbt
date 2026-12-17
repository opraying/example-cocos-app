///|
/// Portable hardware sensor & motion capability contract (`supported_targets = "native+js"`):
/// Accelerometer, Gyroscope, Magnetometer, Barometer, AmbientLight, Orientation/Compass,
/// Proximity, and Pedometer/StepCount with sampling rate, batching, permission/availability
/// queries, lifecycle host, and deterministic simulated provider for dual-target tests.

///|
#derive(Eq, Debug)
pub(all) enum SensorKind {
  Accelerometer
  Gyroscope
  Magnetometer
  Barometer
  AmbientLight
  Orientation
  Proximity
  Pedometer
}

///|
pub fn SensorKind::wire_name(self : SensorKind) -> String {
  match self {
    Accelerometer => "accelerometer"
    Gyroscope => "gyroscope"
    Magnetometer => "magnetometer"
    Barometer => "barometer"
    AmbientLight => "ambient_light"
    Orientation => "orientation"
    Proximity => "proximity"
    Pedometer => "pedometer"
  }
}

///|
pub fn SensorKind::from_wire_name(raw : String) -> SensorKind? {
  match raw.trim().to_owned().to_lower() {
    "accelerometer" => Some(Accelerometer)
    "gyroscope" => Some(Gyroscope)
    "magnetometer" => Some(Magnetometer)
    "barometer" => Some(Barometer)
    "ambient_light" | "ambientlight" | "light" => Some(AmbientLight)
    "orientation" | "compass" => Some(Orientation)
    "proximity" => Some(Proximity)
    "pedometer" | "step_count" | "stepcount" => Some(Pedometer)
    _ => None
  }
}

///|
pub fn all_sensor_kinds() -> Array[SensorKind] {
  [
    Accelerometer,
    Gyroscope,
    Magnetometer,
    Barometer,
    AmbientLight,
    Orientation,
    Proximity,
    Pedometer,
  ]
}

///|
#derive(Eq, Debug)
pub(all) enum SensorPermissionStatus {
  Granted
  Denied
  NotDetermined
  Restricted
  Unavailable
}

///|
#derive(Eq, Debug)
pub(all) enum SensorReading {
  Vec3Sample(x~ : Double, y~ : Double, z~ : Double, timestamp_ms~ : Int64)
  ScalarSample(value~ : Double, unit~ : String, timestamp_ms~ : Int64)
  OrientationSample(
    heading_deg~ : Double,
    pitch_deg~ : Double,
    roll_deg~ : Double,
    accuracy_deg~ : Double,
    timestamp_ms~ : Int64,
  )
  PedometerSample(
    steps~ : Int64,
    distance_m~ : Double?,
    floors_ascended~ : Int32?,
    timestamp_ms~ : Int64,
  )
}

///|
#derive(Eq, Debug)
pub(all) struct SensorSample {
  kind : SensorKind
  reading : SensorReading
  accuracy : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct SamplingConfig {
  rate_hz : Double
  max_batch_delay_ms : Int32
  batch_size : Int32
}

///|
pub fn SamplingConfig::new(
  rate_hz~ : Double = 60.0,
  max_batch_delay_ms~ : Int32 = 0,
  batch_size~ : Int32 = 1,
) -> SamplingConfig {
  { rate_hz, max_batch_delay_ms, batch_size, }
}

///|
#derive(Eq, Debug)
pub(all) struct SensorAvailability {
  kind : SensorKind
  supported : Bool
  permission : SensorPermissionStatus
  min_delay_ms : Int32
  max_rate_hz : Double
  vendor : String
}

///|
pub fn SensorAvailability::unsupported(kind : SensorKind) -> SensorAvailability {
  {
    kind,
    supported: false,
    permission: Unavailable,
    min_delay_ms: 0,
    max_rate_hz: 0.0,
    vendor: "none",
  }
}

///|
#derive(Eq, Debug)
pub(all) suberror SensorError {
  Unsupported(SensorKind)
  PermissionDenied(SensorKind)
  InvalidConfig(String)
  AlreadyActive(SensorKind)
  DriverError(String)
}

///|
pub impl Show for SensorError with fn output(self, logger) {
  let msg = match self {
    Unsupported(k) => "Unsupported(\{k.wire_name()})"
    PermissionDenied(k) => "PermissionDenied(\{k.wire_name()})"
    InvalidConfig(s) => "InvalidConfig(\{s})"
    AlreadyActive(k) => "AlreadyActive(\{k.wire_name()})"
    DriverError(s) => "DriverError(\{s})"
  }
  logger.write_string(msg)
}

///|
pub fn validate_sampling_config(cfg : SamplingConfig) -> Unit raise SensorError {
  if cfg.rate_hz.is_nan() || cfg.rate_hz.is_inf() || cfg.rate_hz <= 0.0 {
    raise InvalidConfig("rate_hz must be finite and > 0")
  }
  if cfg.max_batch_delay_ms < 0 {
    raise InvalidConfig("max_batch_delay_ms must be >= 0")
  }
  if cfg.batch_size < 1 {
    raise InvalidConfig("batch_size must be >= 1")
  }
}

///|
pub(open) trait SensorDriver {
  fn availability(Self, SensorKind) -> SensorAvailability
  fn request_permission(Self, SensorKind) -> SensorPermissionStatus
  fn start(Self, SensorKind, SamplingConfig) -> Unit raise SensorError
  fn stop(Self, SensorKind) -> Unit
  fn poll_batch(Self, SensorKind) -> Array[SensorSample]
}

///|
pub struct NoopSensorDriver(Unit)

///|
pub fn NoopSensorDriver::new() -> NoopSensorDriver {
  NoopSensorDriver(())
}

///|
pub extend NoopSensorDriver with SensorDriver::{
  availability,
  request_permission,
  start,
  stop,
  poll_batch,
}

///|
pub impl SensorDriver for NoopSensorDriver with fn availability(_self, kind) {
  SensorAvailability::unsupported(kind)
}

///|
pub impl SensorDriver for NoopSensorDriver with fn request_permission(
  _self,
  _kind,
) {
  Unavailable
}

///|
pub impl SensorDriver for NoopSensorDriver with fn start(_self, kind, _cfg) {
  raise Unsupported(kind)
}

///|
pub impl SensorDriver for NoopSensorDriver with fn stop(_self, _kind) {
  ()
}

///|
pub impl SensorDriver for NoopSensorDriver with fn poll_batch(_self, _kind) {
  []
}

///|
/// Simulated sensor provider for dual-target tests and headless hosts.
pub struct MemorySensorDriver {
  priv supported : Map[String, SensorAvailability]
  priv active : Map[String, SamplingConfig]
  priv queues : Map[String, Array[SensorSample]]
}

///|
pub fn MemorySensorDriver::new(enable_all~ : Bool = true) -> MemorySensorDriver {
  let supported : Map[String, SensorAvailability] = Map([])
  if enable_all {
    for k in all_sensor_kinds() {
      supported.set(k.wire_name(), {
        kind: k,
        supported: true,
        permission: Granted,
        min_delay_ms: 5,
        max_rate_hz: 200.0,
        vendor: "app-sim",
      })
    }
  }
  { supported, active: Map([]), queues: Map([]), }
}

///|
pub fn MemorySensorDriver::configure(
  self : MemorySensorDriver,
  avail : SensorAvailability,
) -> Unit {
  self.supported.set(avail.kind.wire_name(), avail)
}

///|
pub fn MemorySensorDriver::push_sample(
  self : MemorySensorDriver,
  sample : SensorSample,
) -> Unit {
  let k = sample.kind.wire_name()
  let q = self.queues.get(k).unwrap_or([])
  q.push(sample)
  self.queues.set(k, q)
}

///|
pub fn MemorySensorDriver::is_active(
  self : MemorySensorDriver,
  kind : SensorKind,
) -> Bool {
  self.active.contains(kind.wire_name())
}

///|
pub fn MemorySensorDriver::active_config(
  self : MemorySensorDriver,
  kind : SensorKind,
) -> SamplingConfig? {
  self.active.get(kind.wire_name())
}

///|
pub fn MemorySensorDriver::active_count(self : MemorySensorDriver) -> Int32 {
  self.active.length()
}

///|
/// Synthesize one deterministic simulated sample for `kind` at `timestamp_ms`.
pub fn default_simulated_sample(
  kind : SensorKind,
  timestamp_ms~ : Int64 = 1000L,
) -> SensorSample {
  let reading = match kind {
    Accelerometer => Vec3Sample(x=0.0, y=0.0, z=-9.81, timestamp_ms~)
    Gyroscope => Vec3Sample(x=0.01, y=-0.02, z=0.0, timestamp_ms~)
    Magnetometer => Vec3Sample(x=24.5, y=-12.0, z=41.2, timestamp_ms~)
    Barometer => ScalarSample(value=1013.25, unit="hPa", timestamp_ms~)
    AmbientLight => ScalarSample(value=350.0, unit="lux", timestamp_ms~)
    Orientation =>
      OrientationSample(
        heading_deg=90.0,
        pitch_deg=0.0,
        roll_deg=0.0,
        accuracy_deg=5.0,
        timestamp_ms~,
      )
    Proximity => ScalarSample(value=5.0, unit="cm", timestamp_ms~)
    Pedometer =>
      PedometerSample(
        steps=100L,
        distance_m=Some(75.0),
        floors_ascended=Some(1),
        timestamp_ms~,
      )
  }
  { kind, reading, accuracy: 3, }
}

///|
pub extend MemorySensorDriver with SensorDriver::{
  availability,
  request_permission,
  start,
  stop,
  poll_batch,
}

///|
pub impl SensorDriver for MemorySensorDriver with fn availability(self, kind) {
  self.supported
  .get(kind.wire_name())
  .unwrap_or(SensorAvailability::unsupported(kind))
}

///|
pub impl SensorDriver for MemorySensorDriver with fn request_permission(
  self,
  kind,
) {
  let key = kind.wire_name()
  match self.supported.get(key) {
    Some(avail) =>
      if !avail.supported {
        Unavailable
      } else if avail.permission == NotDetermined {
        self.supported.set(key, { ..avail, permission: Granted, })
        Granted
      } else {
        avail.permission
      }
    None => Unavailable
  }
}

///|
pub impl SensorDriver for MemorySensorDriver with fn start(self, kind, cfg) {
  validate_sampling_config(cfg)
  let key = kind.wire_name()
  let avail = SensorDriver::availability(self, kind)
  if !avail.supported {
    raise Unsupported(kind)
  }
  if avail.permission != Granted {
    raise PermissionDenied(kind)
  }
  if self.active.contains(key) {
    raise AlreadyActive(kind)
  }
  if avail.max_rate_hz > 0.0 && cfg.rate_hz > avail.max_rate_hz {
    raise InvalidConfig(
      "requested rate_hz \{cfg.rate_hz} exceeds max_rate_hz \{avail.max_rate_hz}",
    )
  }
  self.active.set(key, cfg)
}

///|
pub impl SensorDriver for MemorySensorDriver with fn stop(self, kind) {
  self.active.remove(kind.wire_name())
}

///|
pub impl SensorDriver for MemorySensorDriver with fn poll_batch(self, kind) {
  let key = kind.wire_name()
  match self.active.get(key) {
    None => []
    Some(cfg) => {
      let q = self.queues.get(key).unwrap_or([])
      if q.length() == 0 {
        return []
      }
      let take = if q.length() < cfg.batch_size {
        q.length()
      } else {
        cfg.batch_size
      }
      let out : Array[SensorSample] = []
      for _ in 0..<take {
        out.push(q.remove(0))
      }
      self.queues.set(key, q)
      out
    }
  }
}

///|
priv struct SensorListener {
  id : Int32
  kind : SensorKind
  cb : (Array[SensorSample]) -> Unit
}

///|
/// Validated sensor registry & lifecycle host coordinating subscriptions and batch polling.
pub struct SensorHost {
  priv driver : &SensorDriver
  priv active : Map[String, SensorKind]
  priv latest_samples : Map[String, SensorSample]
  priv listeners : Array[SensorListener]
  priv mut next_listener_id : Int32
}

///|
pub fn[D : SensorDriver] SensorHost::new(driver : D) -> SensorHost {
  {
    driver,
    active: Map([]),
    latest_samples: Map([]),
    listeners: [],
    next_listener_id: 1,
  }
}

///|
pub fn SensorHost::new_dyn(driver : &SensorDriver) -> SensorHost {
  {
    driver,
    active: Map([]),
    latest_samples: Map([]),
    listeners: [],
    next_listener_id: 1,
  }
}

///|
pub fn SensorHost::availability(
  self : SensorHost,
  kind : SensorKind,
) -> SensorAvailability {
  self.driver.availability(kind)
}

///|
pub fn SensorHost::is_supported(self : SensorHost, kind : SensorKind) -> Bool {
  self.driver.availability(kind).supported
}

///|
pub fn SensorHost::request_permission(
  self : SensorHost,
  kind : SensorKind,
) -> SensorPermissionStatus {
  self.driver.request_permission(kind)
}

///|
pub fn SensorHost::start(
  self : SensorHost,
  kind : SensorKind,
  config~ : SamplingConfig = SamplingConfig::new(),
) -> Unit raise SensorError {
  validate_sampling_config(config)
  let key = kind.wire_name()
  if self.active.contains(key) {
    raise AlreadyActive(kind)
  }
  self.driver.start(kind, config)
  self.active.set(key, kind)
}

///|
pub fn SensorHost::stop(self : SensorHost, kind : SensorKind) -> Unit {
  let key = kind.wire_name()
  if self.active.contains(key) {
    self.active.remove(key)
    self.driver.stop(kind)
  }
}

///|
pub fn SensorHost::stop_all(self : SensorHost) -> Int32 {
  let keys : Array[SensorKind] = []
  self.active.each(fn(_k, kind) { keys.push(kind) })
  let n = keys.length()
  for kind in keys {
    self.stop(kind)
  }
  n
}

///|
pub fn SensorHost::active_kinds(self : SensorHost) -> Array[SensorKind] {
  let out : Array[SensorKind] = []
  self.active.each(fn(_k, kind) { out.push(kind) })
  out
}

///|
pub fn SensorHost::subscribe(
  self : SensorHost,
  kind : SensorKind,
  cb : (Array[SensorSample]) -> Unit,
) -> Int32 {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.listeners.push({ id, kind, cb, })
  id
}

///|
pub fn SensorHost::unsubscribe(self : SensorHost, sub_id : Int32) -> Bool {
  let before = self.listeners.length()
  self.listeners.retain(fn(l) { l.id != sub_id })
  self.listeners.length() < before
}

///|
pub fn SensorHost::poll_kind(
  self : SensorHost,
  kind : SensorKind,
) -> Array[SensorSample] {
  let key = kind.wire_name()
  if !self.active.contains(key) {
    return []
  }
  let batch = self.driver.poll_batch(kind)
  if batch.length() > 0 {
    self.latest_samples.set(key, batch[batch.length() - 1])
    let snap = self.listeners.copy()
    for l in snap {
      if l.kind == kind {
        (l.cb)(batch)
      }
    }
  }
  batch
}

///|
pub fn SensorHost::poll_all(self : SensorHost) -> Array[SensorSample] {
  let kinds = self.active_kinds()
  let all : Array[SensorSample] = []
  for kind in kinds {
    let batch = self.poll_kind(kind)
    for s in batch {
      all.push(s)
    }
  }
  all
}

///|
pub fn SensorHost::latest(
  self : SensorHost,
  kind : SensorKind,
) -> SensorSample? {
  self.latest_samples.get(kind.wire_name())
}

///|
pub fn SensorSample::to_json(self : SensorSample) -> Json {
  let kind_s = Json::string(self.kind.wire_name())
  let reading_obj : Map[String, Json] = match self.reading {
    Vec3Sample(x~, y~, z~, timestamp_ms~) =>
      Map([
        ("type", Json::string("vec3")),
        ("x", Json::number(x)),
        ("y", Json::number(y)),
        ("z", Json::number(z)),
        ("timestampMs", Json::number(timestamp_ms.to_double())),
      ])
    ScalarSample(value~, unit~, timestamp_ms~) =>
      Map([
        ("type", Json::string("scalar")),
        ("value", Json::number(value)),
        ("unit", Json::string(unit)),
        ("timestampMs", Json::number(timestamp_ms.to_double())),
      ])
    OrientationSample(
      heading_deg~,
      pitch_deg~,
      roll_deg~,
      accuracy_deg~,
      timestamp_ms~,
    ) =>
      Map([
        ("type", Json::string("orientation")),
        ("headingDeg", Json::number(heading_deg)),
        ("pitchDeg", Json::number(pitch_deg)),
        ("rollDeg", Json::number(roll_deg)),
        ("accuracyDeg", Json::number(accuracy_deg)),
        ("timestampMs", Json::number(timestamp_ms.to_double())),
      ])
    PedometerSample(steps~, distance_m~, floors_ascended~, timestamp_ms~) => {
      let m : Map[String, Json] = Map([
        ("type", Json::string("pedometer")),
        ("steps", Json::number(steps.to_double())),
        ("timestampMs", Json::number(timestamp_ms.to_double())),
      ])
      match distance_m {
        Some(d) => m.set("distanceM", Json::number(d))
        None => ()
      }
      match floors_ascended {
        Some(f) => m.set("floorsAscended", Json::number(f.to_double()))
        None => ()
      }
      m
    }
  }
  Json::object(
    Map([
      ("kind", kind_s),
      ("accuracy", Json::number(self.accuracy.to_double())),
      ("reading", Json::object(reading_obj)),
    ]),
  )
}
