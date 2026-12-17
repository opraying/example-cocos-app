///|
/// Portable biometrics authentication contract (TouchID / FaceID / BiometricPrompt / Windows Hello).

///|
#derive(Eq, Debug)
pub(all) enum BiometricKind {
  None
  TouchId
  FaceId
  OpticId
  Fingerprint
  WindowsHello
}

///|
#derive(Eq, Debug)
pub(all) enum BiometricStatus {
  Available(BiometricKind)
  NotEnrolled
  Unavailable(String)
}

///|
#derive(Eq, Debug)
pub(all) enum BiometricAuthResult {
  Authenticated
  Cancelled
  Failed(String)
}

///|
pub(open) trait BiometricDriver {
  fn availability(Self) -> BiometricStatus
  fn authenticate(Self, String) -> BiometricAuthResult
  fn put_protected_secret(Self, String, String, BiometricSecretPolicy) -> Result[
    Unit,
    String,
  ] = _
  fn get_protected_secret(Self, String, String) -> ProtectedSecretResult = _
  fn delete_protected_secret(Self, String) -> Bool = _
}

///|
pub struct MemoryBiometricsDriver {
  priv mut status : BiometricStatus
  priv mut next_result : BiometricAuthResult
  priv prompts : Array[String]
  priv protected_secrets : Map[String, (String, BiometricSecretPolicy)]
}

///|
pub fn MemoryBiometricsDriver::new(
  status~ : BiometricStatus = Available(TouchId),
  next_result~ : BiometricAuthResult = Authenticated,
) -> MemoryBiometricsDriver {
  { status, next_result, prompts: [], protected_secrets: Map([]), }
}

///|
pub fn MemoryBiometricsDriver::set_next_result(
  self : MemoryBiometricsDriver,
  res : BiometricAuthResult,
) -> Unit {
  self.next_result = res
}

///|
pub fn MemoryBiometricsDriver::prompt_count(
  self : MemoryBiometricsDriver,
) -> Int32 {
  self.prompts.length()
}

///|
pub impl BiometricDriver for MemoryBiometricsDriver with fn availability(self) {
  self.status
}

///|
pub impl BiometricDriver for MemoryBiometricsDriver with fn authenticate(
  self,
  reason,
) {
  self.prompts.push(reason)
  match self.status {
    Available(_) => self.next_result
    NotEnrolled => Failed("biometrics not enrolled")
    Unavailable(msg) => Failed(msg)
  }
}

///|
pub struct BiometricsHost(&BiometricDriver)

///|
pub fn[D : BiometricDriver] BiometricsHost::new(driver : D) -> BiometricsHost {
  BiometricsHost(driver)
}

///|
pub fn BiometricsHost::new_dyn(driver : &BiometricDriver) -> BiometricsHost {
  BiometricsHost(driver)
}

///|
pub fn BiometricsHost::availability(self : BiometricsHost) -> BiometricStatus {
  self.0.availability()
}

///|
pub fn BiometricsHost::authenticate(
  self : BiometricsHost,
  reason : String,
) -> BiometricAuthResult {
  if reason.trim().to_owned() == "" {
    return Failed("authentication reason must not be empty")
  }
  self.0.authenticate(reason)
}
