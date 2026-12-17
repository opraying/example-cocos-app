///|
/// Single-instance application lock & second-instance argv handoff (`caps/app_links`).

///|
#derive(Eq, Debug)
pub(all) struct SecondInstancePayload {
  args : Array[String]
  cwd : String
  activation_token : String?
}

///|
pub(open) trait SingleInstanceDriver {
  fn try_acquire_lock(Self, String) -> Bool
  fn send_to_primary(Self, String, SecondInstancePayload) -> Result[
    Unit,
    String,
  ]
  fn release_lock(Self, String) -> Unit
}

///|
pub struct MemorySingleInstanceDriver {
  priv held_locks : Map[String, Bool]
  priv forwarded : Array[(String, SecondInstancePayload)]
}

///|
pub fn MemorySingleInstanceDriver::new() -> MemorySingleInstanceDriver {
  { held_locks: Map([]), forwarded: [], }
}

///|
pub fn MemorySingleInstanceDriver::forwarded_count(
  self : MemorySingleInstanceDriver,
) -> Int32 {
  self.forwarded.length()
}

///|
pub impl SingleInstanceDriver for MemorySingleInstanceDriver with fn try_acquire_lock(
  self,
  app_id,
) {
  if self.held_locks.get(app_id).unwrap_or(false) {
    false
  } else {
    self.held_locks.set(app_id, true)
    true
  }
}

///|
pub impl SingleInstanceDriver for MemorySingleInstanceDriver with fn send_to_primary(
  self,
  app_id,
  payload,
) {
  if !self.held_locks.get(app_id).unwrap_or(false) {
    return Err("no primary instance lock held for \{app_id}")
  }
  self.forwarded.push((app_id, payload))
  Ok(())
}

///|
pub impl SingleInstanceDriver for MemorySingleInstanceDriver with fn release_lock(
  self,
  app_id,
) {
  ignore(self.held_locks.remove(app_id))
}

///|
pub struct SingleInstanceHost {
  app_id : String
  priv driver : &SingleInstanceDriver
  priv listeners : Array[(SecondInstancePayload) -> Unit]
  priv mut is_primary : Bool
}

///|
pub fn[D : SingleInstanceDriver] SingleInstanceHost::new(
  app_id : String,
  driver : D,
) -> SingleInstanceHost {
  { app_id, driver, listeners: [], is_primary: false, }
}

///|
pub fn SingleInstanceHost::new_dyn(
  app_id : String,
  driver : &SingleInstanceDriver,
) -> SingleInstanceHost {
  { app_id, driver, listeners: [], is_primary: false, }
}

///|
pub fn SingleInstanceHost::acquire_or_forward(
  self : SingleInstanceHost,
  args : Array[String],
  cwd~ : String = "",
  activation_token~ : String? = None,
) -> Result[Bool, String] {
  if self.driver.try_acquire_lock(self.app_id) {
    self.is_primary = true
    Ok(true)
  } else {
    match
      self.driver.send_to_primary(self.app_id, { args, cwd, activation_token, }) {
      Ok(_) => Ok(false)
      Err(e) => Err(e)
    }
  }
}

///|
pub fn SingleInstanceHost::on_second_instance(
  self : SingleInstanceHost,
  cb : (SecondInstancePayload) -> Unit,
) -> Unit {
  self.listeners.push(cb)
}

///|
pub fn SingleInstanceHost::deliver_second_instance(
  self : SingleInstanceHost,
  payload : SecondInstancePayload,
) -> Unit {
  for cb in self.listeners {
    cb(payload)
  }
}

///|
pub fn SingleInstanceHost::release(self : SingleInstanceHost) -> Unit {
  if self.is_primary {
    self.driver.release_lock(self.app_id)
    self.is_primary = false
  }
}
