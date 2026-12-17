///|
/// Eyedropper / screen color sampler capability (`supported_targets = "native+js"`):
/// `EyedropperProvider` / `EyedropperDriver`, `ScreenColorSample`, `EyedropperHost`,
/// and sRGB hex / RGBA conversion helpers.

///|
#derive(Eq, Debug)
pub(all) enum EyedropperColorSpace {
  SRGB
  DisplayP3
}

///|
pub fn EyedropperColorSpace::wire_name(self : EyedropperColorSpace) -> String {
  match self {
    SRGB => "srgb"
    DisplayP3 => "display-p3"
  }
}

///|
fn clamp01(v : Double) -> Double {
  if v.is_nan() {
    0.0
  } else if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn channel_to_u8(v : Double) -> Int32 {
  (clamp01(v) * 255.0).round().to_int().max(0).min(255)
}

///|
fn byte_to_hex2(v : Int32) -> String {
  let hex = "0123456789abcdef"
  let clamped = v.max(0).min(255)
  let hi = (clamped >> 4) & 0xF
  let lo = clamped & 0xF
  hex[hi:hi + 1].to_owned() + hex[lo:lo + 1].to_owned()
}

///|
#derive(Eq, Debug)
pub(all) struct ScreenColorSample {
  r : Double
  g : Double
  b : Double
  a : Double
  x : Double
  y : Double
  color_space : EyedropperColorSpace
}

///|
pub fn ScreenColorSample::new(
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
  x~ : Double = 0.0,
  y~ : Double = 0.0,
  color_space~ : EyedropperColorSpace = SRGB,
) -> ScreenColorSample {
  {
    r: clamp01(r),
    g: clamp01(g),
    b: clamp01(b),
    a: clamp01(a),
    x,
    y,
    color_space,
  }
}

///|
pub fn ScreenColorSample::to_rgba_u8(
  self : ScreenColorSample,
) -> (Int32, Int32, Int32, Int32) {
  (
    channel_to_u8(self.r),
    channel_to_u8(self.g),
    channel_to_u8(self.b),
    channel_to_u8(self.a),
  )
}

///|
pub fn ScreenColorSample::to_argb_u32(self : ScreenColorSample) -> UInt32 {
  let (r, g, b, a) = self.to_rgba_u8()
  (a.reinterpret_as_uint() << 24) |
  (r.reinterpret_as_uint() << 16) |
  (g.reinterpret_as_uint() << 8) |
  b.reinterpret_as_uint()
}

///|
/// Format as `#rrggbb` (or `#rrggbbaa` when `include_alpha=true`).
pub fn ScreenColorSample::to_srgb_hex(
  self : ScreenColorSample,
  include_alpha~ : Bool = false,
) -> String {
  let (r, g, b, a) = self.to_rgba_u8()
  let base = "#" + byte_to_hex2(r) + byte_to_hex2(g) + byte_to_hex2(b)
  if include_alpha {
    base + byte_to_hex2(a)
  } else {
    base
  }
}

///|
pub fn ScreenColorSample::to_json(self : ScreenColorSample) -> Json {
  Json::object(
    Map([
      ("r", Json::number(self.r)),
      ("g", Json::number(self.g)),
      ("b", Json::number(self.b)),
      ("a", Json::number(self.a)),
      ("x", Json::number(self.x)),
      ("y", Json::number(self.y)),
      ("colorSpace", Json::string(self.color_space.wire_name())),
      ("hex", Json::string(self.to_srgb_hex())),
    ]),
  )
}

///|
#derive(Eq, Debug)
pub(all) enum EyedropperResult {
  Picked(ScreenColorSample)
  Cancelled
  Unavailable(String)
}

///|
pub(open) trait EyedropperProvider {
  fn is_supported(Self) -> Bool
  fn pick_color(Self) -> EyedropperResult
  fn cancel(Self) -> Unit
}

///|
pub struct NoopEyedropperProvider(String)

///|
pub fn NoopEyedropperProvider::new(
  reason~ : String = "eyedropper unavailable",
) -> NoopEyedropperProvider {
  NoopEyedropperProvider(reason)
}

///|
pub extend NoopEyedropperProvider with EyedropperProvider::{
  is_supported,
  pick_color,
  cancel,
}

///|
pub impl EyedropperProvider for NoopEyedropperProvider with fn is_supported(
  _self,
) {
  false
}

///|
pub impl EyedropperProvider for NoopEyedropperProvider with fn pick_color(self) {
  Unavailable(self.0)
}

///|
pub impl EyedropperProvider for NoopEyedropperProvider with fn cancel(_self) {
  ()
}

///|
/// Deterministic queued eyedropper provider for unit tests and headless hosts.
pub struct MemoryEyedropperProvider {
  priv supported : Bool
  priv queue : Array[EyedropperResult]
  priv mut cancel_count : Int32
  priv mut pick_count : Int32
}

///|
pub fn MemoryEyedropperProvider::new(
  supported~ : Bool = true,
) -> MemoryEyedropperProvider {
  { supported, queue: [], cancel_count: 0, pick_count: 0, }
}

///|
pub fn MemoryEyedropperProvider::push_result(
  self : MemoryEyedropperProvider,
  res : EyedropperResult,
) -> Unit {
  self.queue.push(res)
}

///|
pub fn MemoryEyedropperProvider::pick_count(
  self : MemoryEyedropperProvider,
) -> Int32 {
  self.pick_count
}

///|
pub fn MemoryEyedropperProvider::cancel_count(
  self : MemoryEyedropperProvider,
) -> Int32 {
  self.cancel_count
}

///|
pub extend MemoryEyedropperProvider with EyedropperProvider::{
  is_supported,
  pick_color,
  cancel,
}

///|
pub impl EyedropperProvider for MemoryEyedropperProvider with fn is_supported(
  self,
) {
  self.supported
}

///|
pub impl EyedropperProvider for MemoryEyedropperProvider with fn pick_color(
  self,
) {
  self.pick_count += 1
  if !self.supported {
    return Unavailable("eyedropper disabled")
  }
  if self.queue.length() > 0 {
    self.queue.remove(0)
  } else {
    Cancelled
  }
}

///|
pub impl EyedropperProvider for MemoryEyedropperProvider with fn cancel(self) {
  self.cancel_count += 1
}

///|
/// Host coordinator managing eyedropper sampling lifecycle and last picked sample.
pub struct EyedropperHost {
  priv provider : &EyedropperProvider
  priv mut active : Bool
  priv mut last_sample : ScreenColorSample?
}

///|
pub fn[P : EyedropperProvider] EyedropperHost::new(
  provider : P,
) -> EyedropperHost {
  { provider, active: false, last_sample: None, }
}

///|
pub fn EyedropperHost::new_dyn(
  provider : &EyedropperProvider,
) -> EyedropperHost {
  { provider, active: false, last_sample: None, }
}

///|
pub fn EyedropperHost::is_supported(self : EyedropperHost) -> Bool {
  self.provider.is_supported()
}

///|
pub fn EyedropperHost::is_active(self : EyedropperHost) -> Bool {
  self.active
}

///|
pub fn EyedropperHost::last_sample(self : EyedropperHost) -> ScreenColorSample? {
  self.last_sample
}

///|
pub fn EyedropperHost::pick_color(self : EyedropperHost) -> EyedropperResult {
  self.active = true
  let res = self.provider.pick_color()
  self.active = false
  match res {
    Picked(s) => self.last_sample = Some(s)
    _ => ()
  }
  res
}

///|
pub fn EyedropperHost::cancel(self : EyedropperHost) -> Unit {
  self.active = false
  self.provider.cancel()
}
