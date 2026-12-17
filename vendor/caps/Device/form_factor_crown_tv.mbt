///|
/// Portable Device Form Factor, Round-Watch Safe Area Insets, Rotary Crown
/// Input, and Always-On Ambient Display / OLED Burn-In Protection capabilities
/// for `caps/device` (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Hardware form factor class of the host device.
#derive(Eq, Debug)
pub(all) enum DeviceFormFactor {
  Phone
  Tablet
  Desktop
  Watch
  Tv
  Car
  Headset
  Web
}

///|
/// Returns the stable wire string name for a `DeviceFormFactor`.
pub fn DeviceFormFactor::wire_name(self : DeviceFormFactor) -> String {
  match self {
    Phone => "phone"
    Tablet => "tablet"
    Desktop => "desktop"
    Watch => "watch"
    Tv => "tv"
    Car => "car"
    Headset => "headset"
    Web => "web"
  }
}

///|
/// Returns the lowercase wire string representation of a `DeviceFormFactor`.
pub fn DeviceFormFactor::to_string(self : DeviceFormFactor) -> String {
  self.wire_name()
}

///|
/// Parses a wire string name into a `DeviceFormFactor`.
pub fn DeviceFormFactor::from_wire_name(name : String) -> DeviceFormFactor? {
  match name {
    "phone" => Some(Phone)
    "tablet" => Some(Tablet)
    "desktop" => Some(Desktop)
    "watch" => Some(Watch)
    "tv" => Some(Tv)
    "car" => Some(Car)
    "headset" => Some(Headset)
    "web" => Some(Web)
    _ => None
  }
}

///|
/// Logical display safe area insets and round-screen geometry indicator.
#derive(Eq, Debug)
pub(all) struct SafeAreaInsets {
  top : Double
  right : Double
  bottom : Double
  left : Double
  is_round_display : Bool
}

///|
/// Creates a `SafeAreaInsets` value (defaults to all `0.0` and `is_round_display = false`).
pub fn SafeAreaInsets::new(
  top~ : Double = 0.0,
  right~ : Double = 0.0,
  bottom~ : Double = 0.0,
  left~ : Double = 0.0,
  is_round_display~ : Bool = false,
) -> SafeAreaInsets {
  { top, right, bottom, left, is_round_display, }
}

///|
/// Returns zero safe area insets on a rectangular display.
pub fn SafeAreaInsets::zero() -> SafeAreaInsets {
  SafeAreaInsets::new()
}

///|
/// Computes Wear OS / round-display inscribed-square safe area insets using the
/// exact `(1.0 - sqrt(0.5)) / 2.0` (~`14.64466%`) margin on each side.
/// Negative, zero, or NaN dimensions are clamped safely to `0.0`.
pub fn compute_round_watch_safe_insets(
  width : Double,
  height : Double,
) -> SafeAreaInsets {
  let safe_w = if width.is_nan() || width <= 0.0 { 0.0 } else { width }
  let safe_h = if height.is_nan() || height <= 0.0 { 0.0 } else { height }
  let factor = (1.0 - (0.5 : Double).sqrt()) / 2.0
  let horiz = safe_w * factor
  let vert = safe_h * factor
  {
    top: vert,
    right: horiz,
    bottom: vert,
    left: horiz,
    is_round_display: true,
  }
}

///|
/// Rotational input event from a watch Digital Crown or rotary bezel.
#derive(Eq, Debug)
pub(all) struct RotaryCrownEvent {
  delta : Double
  velocity : Double
  timestamp_ms : Int64
}

///|
/// Creates a `RotaryCrownEvent`.
pub fn RotaryCrownEvent::new(
  delta : Double,
  velocity~ : Double = 0.0,
  timestamp_ms~ : Int64 = 0L,
) -> RotaryCrownEvent {
  { delta, velocity, timestamp_ms, }
}

///|
/// Always-on ambient display state (watchOS Always-On / Wear OS Ambient Mode)
/// including OLED burn-in protection flags and active pixel shift offset.
#derive(Eq, Debug)
pub(all) struct AmbientDisplayState {
  active : Bool
  low_bit_ambient : Bool
  burn_in_protection : Bool
  burn_in_offset_x : Double
  burn_in_offset_y : Double
}

///|
/// Creates an `AmbientDisplayState` value (defaults to inactive with zero offset).
pub fn AmbientDisplayState::new(
  active~ : Bool = false,
  low_bit_ambient~ : Bool = false,
  burn_in_protection~ : Bool = false,
  burn_in_offset_x~ : Double = 0.0,
  burn_in_offset_y~ : Double = 0.0,
) -> AmbientDisplayState {
  {
    active,
    low_bit_ambient,
    burn_in_protection,
    burn_in_offset_x,
    burn_in_offset_y,
  }
}

///|
/// Returns the default inactive `AmbientDisplayState`.
pub fn AmbientDisplayState::inactive() -> AmbientDisplayState {
  AmbientDisplayState::new()
}

///|
/// Computes a deterministic, bounded `(dx, dy)` pixel shift within
/// `[-max_px, max_px]` for OLED always-on burn-in protection given the current
/// `minute_tick`. Returns `(0.0, 0.0)` when `max_px <= 0.0` or `NaN`.
pub fn compute_burn_in_pixel_offset(
  minute_tick : Int32,
  max_px : Double,
) -> (Double, Double) {
  if max_px.is_nan() || max_px <= 0.0 {
    return (0.0, 0.0)
  }
  // 25-point deterministic spiral pattern normalized in [-1.0, 1.0]^2.
  let pattern : Array[(Double, Double)] = [
    (0.0, 0.0),
    (0.5, 0.0),
    (0.5, 0.5),
    (0.0, 0.5),
    (-0.5, 0.5),
    (-0.5, 0.0),
    (-0.5, -0.5),
    (0.0, -0.5),
    (0.5, -0.5),
    (1.0, -0.5),
    (1.0, 0.0),
    (1.0, 0.5),
    (1.0, 1.0),
    (0.5, 1.0),
    (0.0, 1.0),
    (-0.5, 1.0),
    (-1.0, 1.0),
    (-1.0, 0.5),
    (-1.0, 0.0),
    (-1.0, -0.5),
    (-1.0, -1.0),
    (-0.5, -1.0),
    (0.0, -1.0),
    (0.5, -1.0),
    (1.0, -1.0),
  ]
  let n = pattern.length()
  let rem = minute_tick % n
  let idx = if rem < 0 { rem + n } else { rem }
  let (nx, ny) = pattern[idx]
  (nx * max_px, ny * max_px)
}

// ============================================================================
// Defaulted DeviceDriver implementations (honest Desktop / zero / inactive / -1)
// ============================================================================

///|
impl DeviceDriver with fn form_factor(_self) {
  DeviceFormFactor::Desktop
}

///|
impl DeviceDriver with fn safe_area_insets(_self) {
  SafeAreaInsets::zero()
}

///|
impl DeviceDriver with fn ambient_state(_self) {
  AmbientDisplayState::inactive()
}

///|
impl DeviceDriver with fn on_rotary_crown(_self, _cb) {
  -1
}

///|
impl DeviceDriver with fn off_rotary_crown(_self, _id) {
  ()
}

///|
impl DeviceDriver with fn on_ambient_change(_self, _cb) {
  -1
}

///|
impl DeviceDriver with fn off_ambient_change(_self, _id) {
  ()
}

// ============================================================================
// MemoryDeviceDriver state & implementation
// ============================================================================

///|
priv struct MemoryFormFactorCrownTvState {
  mut form_factor : DeviceFormFactor
  mut safe_area_insets : SafeAreaInsets
  mut ambient_state : AmbientDisplayState
  mut next_crown_id : Int32
  crown_listeners : Array[(Int32, (RotaryCrownEvent) -> Unit)]
  mut next_ambient_id : Int32
  ambient_listeners : Array[(Int32, (AmbientDisplayState) -> Unit)]
}

///|
fn MemoryFormFactorCrownTvState::new() -> MemoryFormFactorCrownTvState {
  {
    form_factor: DeviceFormFactor::Desktop,
    safe_area_insets: SafeAreaInsets::zero(),
    ambient_state: AmbientDisplayState::inactive(),
    next_crown_id: 1,
    crown_listeners: [],
    next_ambient_id: 1,
    ambient_listeners: [],
  }
}

///|
/// Configures the simulated `DeviceFormFactor` on `MemoryDeviceDriver`.
pub fn MemoryDeviceDriver::set_form_factor(
  self : MemoryDeviceDriver,
  form_factor : DeviceFormFactor,
) -> Unit {
  self.ffct.form_factor = form_factor
}

///|
/// Configures the simulated `SafeAreaInsets` on `MemoryDeviceDriver`.
pub fn MemoryDeviceDriver::set_safe_area_insets(
  self : MemoryDeviceDriver,
  insets : SafeAreaInsets,
) -> Unit {
  self.ffct.safe_area_insets = insets
}

///|
/// Updates the simulated `AmbientDisplayState` on `MemoryDeviceDriver` and
/// notifies all registered `on_ambient_change` listeners.
pub fn MemoryDeviceDriver::set_ambient_state(
  self : MemoryDeviceDriver,
  state : AmbientDisplayState,
) -> Unit {
  self.ffct.ambient_state = state
  let snapshot = self.ffct.ambient_listeners.copy()
  for entry in snapshot {
    (entry.1)(state)
  }
}

///|
/// Emits a simulated `RotaryCrownEvent` on `MemoryDeviceDriver`, notifying all
/// registered `on_rotary_crown` listeners.
pub fn MemoryDeviceDriver::emit_rotary_crown(
  self : MemoryDeviceDriver,
  event : RotaryCrownEvent,
) -> Unit {
  let snapshot = self.ffct.crown_listeners.copy()
  for entry in snapshot {
    (entry.1)(event)
  }
}

///|
/// Returns the number of active rotary crown listeners on `MemoryDeviceDriver`.
pub fn MemoryDeviceDriver::rotary_crown_listener_count(
  self : MemoryDeviceDriver,
) -> Int32 {
  self.ffct.crown_listeners.length()
}

///|
/// Returns the number of active ambient display listeners on `MemoryDeviceDriver`.
pub fn MemoryDeviceDriver::ambient_listener_count(
  self : MemoryDeviceDriver,
) -> Int32 {
  self.ffct.ambient_listeners.length()
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn form_factor(self) {
  self.ffct.form_factor
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn safe_area_insets(self) {
  self.ffct.safe_area_insets
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn ambient_state(self) {
  self.ffct.ambient_state
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn on_rotary_crown(self, cb) {
  let id = self.ffct.next_crown_id
  self.ffct.next_crown_id += 1
  self.ffct.crown_listeners.push((id, cb))
  id
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn off_rotary_crown(self, id) {
  let kept : Array[(Int32, (RotaryCrownEvent) -> Unit)] = []
  let mut removed = false
  for entry in self.ffct.crown_listeners {
    if entry.0 == id {
      removed = true
    } else {
      kept.push(entry)
    }
  }
  if removed {
    self.ffct.crown_listeners.clear()
    for entry in kept {
      self.ffct.crown_listeners.push(entry)
    }
  }
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn on_ambient_change(self, cb) {
  let id = self.ffct.next_ambient_id
  self.ffct.next_ambient_id += 1
  self.ffct.ambient_listeners.push((id, cb))
  id
}

///|
pub impl DeviceDriver for MemoryDeviceDriver with fn off_ambient_change(
  self,
  id,
) {
  let kept : Array[(Int32, (AmbientDisplayState) -> Unit)] = []
  let mut removed = false
  for entry in self.ffct.ambient_listeners {
    if entry.0 == id {
      removed = true
    } else {
      kept.push(entry)
    }
  }
  if removed {
    self.ffct.ambient_listeners.clear()
    for entry in kept {
      self.ffct.ambient_listeners.push(entry)
    }
  }
}

// ============================================================================
// DeviceHost facade methods & JSON dispatch
// ============================================================================

///|
/// Returns the host device form factor class.
pub fn DeviceHost::form_factor(self : DeviceHost) -> DeviceFormFactor {
  self.0.form_factor()
}

///|
/// Returns the display safe area insets and round-screen indicator.
pub fn DeviceHost::safe_area_insets(self : DeviceHost) -> SafeAreaInsets {
  self.0.safe_area_insets()
}

///|
/// Returns the current always-on ambient display state.
pub fn DeviceHost::ambient_state(self : DeviceHost) -> AmbientDisplayState {
  self.0.ambient_state()
}

///|
/// Registers a callback for Digital Crown / rotary bezel input events.
/// Returns a positive listener ID, or `-1` if unsupported.
pub fn DeviceHost::on_rotary_crown(
  self : DeviceHost,
  cb : (RotaryCrownEvent) -> Unit,
) -> Int32 {
  self.0.on_rotary_crown(cb)
}

///|
/// Unregisters a previously registered rotary crown callback.
pub fn DeviceHost::off_rotary_crown(self : DeviceHost, id : Int32) -> Unit {
  if id <= 0 {
    return
  }
  self.0.off_rotary_crown(id)
}

///|
/// Registers a callback for always-on ambient display state transitions.
/// Returns a positive listener ID, or `-1` if unsupported.
pub fn DeviceHost::on_ambient_change(
  self : DeviceHost,
  cb : (AmbientDisplayState) -> Unit,
) -> Int32 {
  self.0.on_ambient_change(cb)
}

///|
/// Unregisters a previously registered ambient display change callback.
pub fn DeviceHost::off_ambient_change(self : DeviceHost, id : Int32) -> Unit {
  if id <= 0 {
    return
  }
  self.0.off_ambient_change(id)
}

///|
fn safe_area_insets_to_json(insets : SafeAreaInsets) -> Json {
  Json::object(
    Map([
      ("top", Json::number(insets.top)),
      ("right", Json::number(insets.right)),
      ("bottom", Json::number(insets.bottom)),
      ("left", Json::number(insets.left)),
      ("is_round_display", Json::boolean(insets.is_round_display)),
    ]),
  )
}

///|
fn ambient_state_to_json(state : AmbientDisplayState) -> Json {
  Json::object(
    Map([
      ("active", Json::boolean(state.active)),
      ("low_bit_ambient", Json::boolean(state.low_bit_ambient)),
      ("burn_in_protection", Json::boolean(state.burn_in_protection)),
      ("burn_in_offset_x", Json::number(state.burn_in_offset_x)),
      ("burn_in_offset_y", Json::number(state.burn_in_offset_y)),
    ]),
  )
}

///|
fn DeviceHost::dispatch_form_factor_crown_tv_op(
  self : DeviceHost,
  op : String,
  _obj : Map[String, Json],
) -> String {
  match op {
    "form_factor" | "formFactor" =>
      dev_ok_json([
        ("form_factor", Json::string(self.form_factor().wire_name())),
      ])
    "safe_area_insets" | "safeAreaInsets" =>
      dev_ok_json([
        ("safe_area_insets", safe_area_insets_to_json(self.safe_area_insets())),
      ])
    "ambient_state" | "ambientState" =>
      dev_ok_json([
        ("ambient_state", ambient_state_to_json(self.ambient_state())),
      ])
    other => dev_err_json("unknown device op: \{other}")
  }
}
