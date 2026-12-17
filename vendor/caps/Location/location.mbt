///|
/// Portable geolocation, continuous watch, geofencing, and reverse-geocoding
/// capability contract (`supported_targets = "native+js"`, zero C stubs).
///
/// Maps to `CLLocationManager` + `CLGeocoder` on Apple, `FusedLocationProviderClient`
/// + `GeofencingClient` on Android, `Windows.Devices.Geolocation` on Windows,
/// GeoClue2 on Linux, and `navigator.geolocation` on Web.

///|
const EARTH_MEAN_RADIUS_M : Double = 6371000.0

///|
#derive(Eq, Debug)
pub(all) struct Coordinates {
  lat : Double
  lon : Double
  altitude : Double
  accuracy_m : Double
  speed_mps : Double
  heading_deg : Double
  timestamp_ms : Int64
}

///|
pub fn Coordinates::new(
  lat : Double,
  lon : Double,
  altitude~ : Double = 0.0,
  accuracy_m~ : Double = 0.0,
  speed_mps~ : Double = 0.0,
  heading_deg~ : Double = 0.0,
  timestamp_ms~ : Int64 = 0L,
) -> Coordinates {
  { lat, lon, altitude, accuracy_m, speed_mps, heading_deg, timestamp_ms, }
}

///|
#derive(Eq, Debug)
pub(all) enum LocationPrecision {
  Approximate
  Precise
}

///|
#derive(Eq, Debug)
pub(all) struct LocationRequest {
  precision : LocationPrecision
  background : Bool
  distance_filter_m : Double
}

///|
pub fn LocationRequest::new(
  precision~ : LocationPrecision = Precise,
  background~ : Bool = false,
  distance_filter_m~ : Double = 0.0,
) -> LocationRequest {
  { precision, background, distance_filter_m, }
}

///|
#derive(Eq, Debug)
pub(all) struct GeofenceRegion {
  id : String
  lat : Double
  lon : Double
  radius_m : Double
}

///|
#derive(Eq, Debug)
pub(all) enum GeofenceEvent {
  Entered(String)
  Exited(String)
}

///|
#derive(Eq, Debug)
pub(all) struct ReverseGeocode {
  name : String
  locality : String
  region : String
  country : String
  postal_code : String
}

///|
/// Computes great-circle distance in meters between two WGS-84 coordinates
/// `(lat1, lon1)` and `(lat2, lon2)` in decimal degrees using the haversine formula.
pub fn haversine_distance_m(
  lat1 : Double,
  lon1 : Double,
  lat2 : Double,
  lon2 : Double,
) -> Double {
  let deg_to_rad = @math.PI / 180.0
  let dlat = (lat2 - lat1) * deg_to_rad
  let dlon = (lon2 - lon1) * deg_to_rad
  let rlat1 = lat1 * deg_to_rad
  let rlat2 = lat2 * deg_to_rad
  let s1 = @math.sin(dlat / 2.0)
  let s2 = @math.sin(dlon / 2.0)
  let raw_a = s1 * s1 + @math.cos(rlat1) * @math.cos(rlat2) * s2 * s2
  let a = if raw_a < 0.0 { 0.0 } else if raw_a > 1.0 { 1.0 } else { raw_a }
  let c = 2.0 * @math.atan2(a.sqrt(), (1.0 - a).sqrt())
  EARTH_MEAN_RADIUS_M * c
}

///|
pub(open) trait LocationDriver {
  fn is_supported(Self) -> Bool
  fn locate(Self, LocationRequest, (Result[Coordinates, String]) -> Unit) -> Unit
  fn start_watch(Self, LocationRequest, (Coordinates) -> Unit) -> Int32
  fn stop_watch(Self, Int32) -> Unit
  fn add_geofence(Self, GeofenceRegion) -> Bool
  fn remove_geofence(Self, String) -> Bool
  fn on_geofence(Self, (GeofenceEvent) -> Unit) -> Unit
  fn reverse_geocode(
    Self,
    Double,
    Double,
    (Result[ReverseGeocode, String]) -> Unit,
  ) -> Unit
}

///|
priv struct WatchEntry {
  request : LocationRequest
  callback : (Coordinates) -> Unit
  mut last_delivered : Coordinates?
}

///|
priv struct GeocodeEntry {
  lat : Double
  lon : Double
  max_distance_m : Double
  place : ReverseGeocode
}

///|
pub struct MemoryLocationDriver {
  priv supported : Bool
  priv mut current : Coordinates?
  priv mut next_watch_id : Int32
  priv watches : Map[Int32, WatchEntry]
  priv geofences : Map[String, GeofenceRegion]
  priv geofence_order : Array[String]
  priv inside_geofences : Map[String, Bool]
  priv geofence_listeners : Array[(GeofenceEvent) -> Unit]
  priv geocodes : Array[GeocodeEntry]
  priv mut default_geocode : ReverseGeocode?
}

///|
pub fn MemoryLocationDriver::new(
  supported~ : Bool = true,
  initial~ : Coordinates? = None,
) -> MemoryLocationDriver {
  {
    supported,
    current: initial,
    next_watch_id: 1,
    watches: Map([]),
    geofences: Map([]),
    geofence_order: [],
    inside_geofences: Map([]),
    geofence_listeners: [],
    geocodes: [],
    default_geocode: None,
  }
}

///|
pub fn MemoryLocationDriver::register_geocode(
  self : MemoryLocationDriver,
  lat : Double,
  lon : Double,
  place : ReverseGeocode,
  max_distance_m~ : Double = 5000.0,
) -> Unit {
  self.geocodes.push({ lat, lon, max_distance_m, place, })
}

///|
pub fn MemoryLocationDriver::set_default_geocode(
  self : MemoryLocationDriver,
  place : ReverseGeocode?,
) -> Unit {
  self.default_geocode = place
}

///|
pub fn MemoryLocationDriver::active_watch_count(
  self : MemoryLocationDriver,
) -> Int32 {
  self.watches.length()
}

///|
pub fn MemoryLocationDriver::geofence_count(
  self : MemoryLocationDriver,
) -> Int32 {
  self.geofences.length()
}

///|
pub fn MemoryLocationDriver::current_location(
  self : MemoryLocationDriver,
) -> Coordinates? {
  self.current
}

///|
/// Updates the simulated location, dispatches to active watches (respecting
/// each watch's `distance_filter_m`), and evaluates all registered geofences
/// using `haversine_distance_m` to emit `Entered` / `Exited` transitions.
pub fn MemoryLocationDriver::push_location(
  self : MemoryLocationDriver,
  coords : Coordinates,
) -> Unit {
  self.current = Some(coords)
  self.watches.each(fn(_id, entry) {
    let should_emit = match entry.last_delivered {
      None => true
      Some(prev) =>
        if entry.request.distance_filter_m <= 0.0 {
          true
        } else {
          haversine_distance_m(prev.lat, prev.lon, coords.lat, coords.lon) >=
          entry.request.distance_filter_m
        }
    }
    if should_emit {
      entry.last_delivered = Some(coords)
      (entry.callback)(coords)
    }
  })
  for id in self.geofence_order {
    match self.geofences.get(id) {
      Some(region) => {
        let dist = haversine_distance_m(
          coords.lat,
          coords.lon,
          region.lat,
          region.lon,
        )
        let now_inside = dist <= region.radius_m
        let was_inside = self.inside_geofences.get(id).unwrap_or(false)
        if !was_inside && now_inside {
          self.inside_geofences.set(id, true)
          let ev = GeofenceEvent::Entered(id)
          for cb in self.geofence_listeners {
            cb(ev)
          }
        } else if was_inside && !now_inside {
          self.inside_geofences.set(id, false)
          let ev = GeofenceEvent::Exited(id)
          for cb in self.geofence_listeners {
            cb(ev)
          }
        }
      }
      None => ()
    }
  }
}

///|
pub impl LocationDriver for MemoryLocationDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl LocationDriver for MemoryLocationDriver with fn locate(
  self,
  _request,
  on_result,
) {
  if !self.supported {
    on_result(Err("location unsupported"))
    return
  }
  match self.current {
    Some(coords) => on_result(Ok(coords))
    None => on_result(Err("location unavailable"))
  }
}

///|
pub impl LocationDriver for MemoryLocationDriver with fn start_watch(
  self,
  request,
  on_update,
) {
  if !self.supported {
    return -1
  }
  let id = self.next_watch_id
  self.next_watch_id += 1
  let entry : WatchEntry = {
    request,
    callback: on_update,
    last_delivered: None,
  }
  self.watches.set(id, entry)
  match self.current {
    Some(coords) => {
      entry.last_delivered = Some(coords)
      on_update(coords)
    }
    None => ()
  }
  id
}

///|
pub impl LocationDriver for MemoryLocationDriver with fn stop_watch(
  self,
  watch_id,
) {
  self.watches.remove(watch_id)
}

///|
pub impl LocationDriver for MemoryLocationDriver with fn add_geofence(
  self,
  region,
) {
  if !self.supported || region.id == "" || region.radius_m <= 0.0 {
    return false
  }
  if !self.geofences.contains(region.id) {
    self.geofence_order.push(region.id)
  }
  self.geofences.set(region.id, region)
  self.inside_geofences.set(region.id, false)
  true
}

///|
pub impl LocationDriver for MemoryLocationDriver with fn remove_geofence(
  self,
  region_id,
) {
  if !self.geofences.contains(region_id) {
    return false
  }
  self.geofences.remove(region_id)
  self.inside_geofences.remove(region_id)
  true
}

///|
pub impl LocationDriver for MemoryLocationDriver with fn on_geofence(self, cb) {
  self.geofence_listeners.push(cb)
}

///|
pub impl LocationDriver for MemoryLocationDriver with fn reverse_geocode(
  self,
  lat,
  lon,
  on_result,
) {
  if !self.supported {
    on_result(Err("location unsupported"))
    return
  }
  let mut best_place : ReverseGeocode? = None
  let mut best_dist = 0.0
  for entry in self.geocodes {
    let dist = haversine_distance_m(lat, lon, entry.lat, entry.lon)
    if dist <= entry.max_distance_m {
      match best_place {
        None => {
          best_place = Some(entry.place)
          best_dist = dist
        }
        Some(_) =>
          if dist < best_dist {
            best_place = Some(entry.place)
            best_dist = dist
          }
      }
    }
  }
  match best_place {
    Some(place) => on_result(Ok(place))
    None =>
      match self.default_geocode {
        Some(place) => on_result(Ok(place))
        None => on_result(Err("no reverse geocode match"))
      }
  }
}

///|
pub struct LocationHost {
  priv driver : &LocationDriver
}

///|
pub fn[D : LocationDriver] LocationHost::new(driver : D) -> LocationHost {
  { driver, }
}

///|
pub fn LocationHost::new_dyn(driver : &LocationDriver) -> LocationHost {
  { driver, }
}

///|
pub fn LocationHost::is_supported(self : LocationHost) -> Bool {
  self.driver.is_supported()
}

///|
pub fn LocationHost::locate(
  self : LocationHost,
  request : LocationRequest,
  on_result : (Result[Coordinates, String]) -> Unit,
) -> Unit {
  self.driver.locate(request, on_result)
}

///|
pub fn LocationHost::start_watch(
  self : LocationHost,
  request : LocationRequest,
  on_update : (Coordinates) -> Unit,
) -> Int32 {
  self.driver.start_watch(request, on_update)
}

///|
pub fn LocationHost::stop_watch(self : LocationHost, watch_id : Int32) -> Unit {
  self.driver.stop_watch(watch_id)
}

///|
pub fn LocationHost::add_geofence(
  self : LocationHost,
  region : GeofenceRegion,
) -> Bool {
  self.driver.add_geofence(region)
}

///|
pub fn LocationHost::remove_geofence(
  self : LocationHost,
  region_id : String,
) -> Bool {
  self.driver.remove_geofence(region_id)
}

///|
pub fn LocationHost::on_geofence(
  self : LocationHost,
  cb : (GeofenceEvent) -> Unit,
) -> Unit {
  self.driver.on_geofence(cb)
}

///|
pub fn LocationHost::reverse_geocode(
  self : LocationHost,
  lat : Double,
  lon : Double,
  on_result : (Result[ReverseGeocode, String]) -> Unit,
) -> Unit {
  self.driver.reverse_geocode(lat, lon, on_result)
}
