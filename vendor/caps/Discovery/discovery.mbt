///|
/// Portable DNS-SD / mDNS local network service discovery (`caps/discovery`).

///|
#derive(Eq, Debug)
pub(all) struct ServiceRecord {
  instance_name : String
  service_type : String
  domain : String
  host_name : String
  port : Int32
  txt : Map[String, String]
}

///|
pub fn ServiceRecord::new(
  instance_name : String,
  service_type : String,
  port : Int32,
  domain~ : String = "local.",
  host_name~ : String = "localhost.local.",
  txt~ : Map[String, String] = Map([]),
) -> ServiceRecord {
  { instance_name, service_type, domain, host_name, port, txt, }
}

///|
#derive(Eq, Debug)
pub(all) enum DiscoveryEvent {
  Found(ServiceRecord)
  Lost(String, String)
}

///|
pub(open) trait DiscoveryDriver {
  fn is_supported(Self) -> Bool
  fn publish(Self, ServiceRecord) -> Result[String, String]
  fn unpublish(Self, String) -> Bool
  fn start_browse(Self, String) -> Result[String, String]
  fn stop_browse(Self, String) -> Bool
  fn poll_events(Self) -> Array[DiscoveryEvent]
}

///|
pub struct MemoryDiscoveryDriver {
  priv published : Map[String, ServiceRecord]
  priv active_browsers : Map[String, String]
  priv events : Array[DiscoveryEvent]
  priv mut next_id : Int32
}

///|
pub fn MemoryDiscoveryDriver::new() -> MemoryDiscoveryDriver {
  { published: Map([]), active_browsers: Map([]), events: [], next_id: 1, }
}

///|
pub impl DiscoveryDriver for MemoryDiscoveryDriver with fn is_supported(_self) {
  true
}

///|
pub impl DiscoveryDriver for MemoryDiscoveryDriver with fn publish(self, rec) {
  if rec.instance_name == "" || rec.service_type == "" || rec.port <= 0 {
    return Err("invalid DNS-SD service record")
  }
  let reg_id = "reg-\{self.next_id}"
  self.next_id += 1
  self.published.set(reg_id, rec)
  self.active_browsers.each(fn(_bid, svc_ty) {
    if svc_ty == rec.service_type {
      self.events.push(Found(rec))
    }
  })
  Ok(reg_id)
}

///|
pub impl DiscoveryDriver for MemoryDiscoveryDriver with fn unpublish(
  self,
  reg_id,
) {
  match self.published.get(reg_id) {
    Some(rec) => {
      ignore(self.published.remove(reg_id))
      self.events.push(Lost(rec.instance_name, rec.service_type))
      true
    }
    None => false
  }
}

///|
pub impl DiscoveryDriver for MemoryDiscoveryDriver with fn start_browse(
  self,
  service_type,
) {
  if !service_type.has_prefix("_") {
    return Err("DNS-SD service_type must start with '_'")
  }
  let bid = "browse-\{self.next_id}"
  self.next_id += 1
  self.active_browsers.set(bid, service_type)
  self.published.each(fn(_rid, rec) {
    if rec.service_type == service_type {
      self.events.push(Found(rec))
    }
  })
  Ok(bid)
}

///|
pub impl DiscoveryDriver for MemoryDiscoveryDriver with fn stop_browse(
  self,
  bid,
) {
  let had = self.active_browsers.contains(bid)
  ignore(self.active_browsers.remove(bid))
  had
}

///|
pub impl DiscoveryDriver for MemoryDiscoveryDriver with fn poll_events(self) {
  let out = self.events.copy()
  self.events.clear()
  out
}

///|
pub struct DiscoveryHost(&DiscoveryDriver)

///|
pub fn[D : DiscoveryDriver] DiscoveryHost::new(driver : D) -> DiscoveryHost {
  DiscoveryHost(driver)
}

///|
pub fn DiscoveryHost::new_dyn(driver : &DiscoveryDriver) -> DiscoveryHost {
  DiscoveryHost(driver)
}

///|
pub fn DiscoveryHost::publish(
  self : DiscoveryHost,
  rec : ServiceRecord,
) -> Result[String, String] {
  self.0.publish(rec)
}

///|
pub fn DiscoveryHost::unpublish(self : DiscoveryHost, reg_id : String) -> Bool {
  self.0.unpublish(reg_id)
}

///|
pub fn DiscoveryHost::start_browse(
  self : DiscoveryHost,
  service_type : String,
) -> Result[String, String] {
  self.0.start_browse(service_type)
}

///|
pub fn DiscoveryHost::stop_browse(
  self : DiscoveryHost,
  browse_id : String,
) -> Bool {
  self.0.stop_browse(browse_id)
}

///|
pub fn DiscoveryHost::poll_events(
  self : DiscoveryHost,
) -> Array[DiscoveryEvent] {
  self.0.poll_events()
}
