///|
/// Login item (launch at login) contract (`SMAppService` / Win32 Run key / XDG autostart).

///|
pub(open) trait LoginItemDriver {
  fn is_enabled(Self, String) -> Bool
  fn set_enabled(Self, String, Bool) -> Result[Unit, String]
}

///|
pub struct MemoryLoginItemDriver(Map[String, Bool])

///|
pub fn MemoryLoginItemDriver::new() -> MemoryLoginItemDriver {
  MemoryLoginItemDriver(Map([]))
}

///|
pub impl LoginItemDriver for MemoryLoginItemDriver with fn is_enabled(
  self,
  app_id,
) {
  self.0.get(app_id).unwrap_or(false)
}

///|
pub impl LoginItemDriver for MemoryLoginItemDriver with fn set_enabled(
  self,
  app_id,
  enabled,
) {
  self.0.set(app_id, enabled)
  Ok(())
}

///|
pub struct LoginItemHost {
  app_id : String
  priv driver : &LoginItemDriver
}

///|
pub fn[D : LoginItemDriver] LoginItemHost::new(
  app_id : String,
  driver : D,
) -> LoginItemHost {
  { app_id, driver, }
}

///|
pub fn LoginItemHost::is_enabled(self : LoginItemHost) -> Bool {
  self.driver.is_enabled(self.app_id)
}

///|
pub fn LoginItemHost::set_enabled(
  self : LoginItemHost,
  enabled : Bool,
) -> Result[Unit, String] {
  self.driver.set_enabled(self.app_id, enabled)
}
