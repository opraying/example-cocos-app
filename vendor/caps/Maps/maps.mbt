///|
/// Cross-platform Maps capability: camera, markers with deterministic pixel-space
/// clustering, vector shapes, and CarPlay / Android Auto turn-by-turn navigation
/// (`MapKit` / `GoogleMaps` / `MapLibre`, `MemoryMapsDriver` for tests/headless).
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Map viewport. `zoom` follows the Web Mercator convention (world is `256 * 2^zoom` px wide).
#derive(Eq, Debug)
pub(all) struct MapCamera {
  lat : Double
  lng : Double
  zoom : Double
  bearing : Double
  pitch : Double
}

///|
/// A point-of-interest marker. Markers cluster only with markers of the same
/// `cluster_group` (`None` is the default group).
#derive(Eq, Debug)
pub(all) struct MapMarker {
  id : String
  lat : Double
  lng : Double
  title : String
  subtitle : String?
  cluster_group : String?
  draggable : Bool
}

///|
/// Vector overlay drawn on the map.
///
/// - `Polyline(id, points, color, width_px)` with `(lat, lng)` points
/// - `Polygon(id, points, stroke_color, fill_color)`
/// - `Circle(id, lat, lng, radius_m, stroke_color, fill_color)`
#derive(Eq, Debug)
pub(all) enum MapShape {
  Polyline(String, Array[(Double, Double)], String, Double)
  Polygon(String, Array[(Double, Double)], String, String)
  Circle(String, Double, Double, Double, String, String)
}

///|
/// A group of nearby markers collapsed for display at some zoom level.
#derive(Eq, Debug)
pub(all) struct MarkerCluster {
  center_lat : Double
  center_lng : Double
  marker_ids : Array[String]
  count : Int32
}

///|
/// Turn maneuver shown on a car head unit.
#derive(Eq, Debug)
pub(all) enum CarManeuver {
  Straight
  TurnLeft
  TurnRight
  SlightLeft
  SlightRight
  UTurn
  Roundabout
  Arrive
}

///|
/// One navigation instruction step.
#derive(Eq, Debug)
pub(all) struct CarNavStep {
  instruction : String
  road_name : String?
  maneuver : CarManeuver
  distance_m : Double
}

///|
/// Navigation session snapshot pushed to the car display.
#derive(Eq, Debug)
pub(all) struct CarNavState {
  active : Bool
  destination_title : String
  eta_seconds : Int64
  remaining_distance_m : Double
  current_step : CarNavStep?
  next_step : CarNavStep?
}

///|
/// Creates a `MapCamera` (north-up, flat by default).
pub fn MapCamera::new(
  lat : Double,
  lng : Double,
  zoom~ : Double = 12.0,
  bearing~ : Double = 0.0,
  pitch~ : Double = 0.0,
) -> MapCamera {
  { lat, lng, zoom, bearing, pitch, }
}

///|
/// Creates a `MapMarker` (not draggable, ungrouped by default).
pub fn MapMarker::new(
  id : String,
  lat : Double,
  lng : Double,
  title~ : String = "",
  subtitle~ : String? = None,
  cluster_group~ : String? = None,
  draggable~ : Bool = false,
) -> MapMarker {
  { id, lat, lng, title, subtitle, cluster_group, draggable, }
}

///|
/// An inactive navigation state used to end a session on the car display.
pub fn CarNavState::inactive() -> CarNavState {
  {
    active: false,
    destination_title: "",
    eta_seconds: 0L,
    remaining_distance_m: 0.0,
    current_step: None,
    next_step: None,
  }
}

///|
/// Returns the canonical wire name of a maneuver.
pub fn CarManeuver::code(self : CarManeuver) -> String {
  match self {
    Straight => "straight"
    TurnLeft => "turn_left"
    TurnRight => "turn_right"
    SlightLeft => "slight_left"
    SlightRight => "slight_right"
    UTurn => "u_turn"
    Roundabout => "roundabout"
    Arrive => "arrive"
  }
}

///|
/// Parses a maneuver wire name produced by `CarManeuver::code`.
pub fn CarManeuver::parse(code : String) -> CarManeuver? {
  match code {
    "straight" => Some(Straight)
    "turn_left" => Some(TurnLeft)
    "turn_right" => Some(TurnRight)
    "slight_left" => Some(SlightLeft)
    "slight_right" => Some(SlightRight)
    "u_turn" => Some(UTurn)
    "roundabout" => Some(Roundabout)
    "arrive" => Some(Arrive)
    _ => None
  }
}

///|
fn is_finite(v : Double) -> Bool {
  v == v && v - v == 0.0
}

///|
/// Projects `(lat, lng)` to Web Mercator world pixel coordinates at `zoom`
/// (origin top-left, world size `256 * 2^zoom`). Latitude is clamped to the
/// Mercator limit of `±85.0511` degrees.
pub fn lat_lng_to_world_px(
  lat : Double,
  lng : Double,
  zoom : Double,
) -> (Double, Double) {
  let size = 256.0 * @math.pow(2.0, zoom)
  let clamped = if lat > 85.0511 {
    85.0511
  } else if lat < -85.0511 {
    -85.0511
  } else {
    lat
  }
  let s = @math.sin(clamped * @math.PI / 180.0)
  let x = (lng + 180.0) / 360.0 * size
  let y = (0.5 - @math.ln((1.0 + s) / (1.0 - s)) / (4.0 * @math.PI)) * size
  (x, y)
}

///|
/// Great-circle distance in meters between two coordinates (haversine).
pub fn map_distance_m(
  lat1 : Double,
  lng1 : Double,
  lat2 : Double,
  lng2 : Double,
) -> Double {
  let rad = @math.PI / 180.0
  let dlat = (lat2 - lat1) * rad
  let dlng = (lng2 - lng1) * rad
  let a = @math.sin(dlat / 2.0) * @math.sin(dlat / 2.0) +
    @math.cos(lat1 * rad) *
    @math.cos(lat2 * rad) *
    @math.sin(dlng / 2.0) *
    @math.sin(dlng / 2.0)
  2.0 * 6371000.0 * @math.asin(a.sqrt())
}

///|
priv struct ClusterAcc {
  group : String?
  ids : Array[String]
  mut sum_x : Double
  mut sum_y : Double
  mut sum_lat : Double
  mut sum_lng : Double
}

///|
/// Deterministic greedy clustering in Web Mercator pixel space.
///
/// Markers are processed in input order; each joins the first existing cluster of
/// the same `cluster_group` whose pixel centroid is within `radius_px`, otherwise it
/// starts a new cluster. Cluster centers are the mean latitude/longitude of their
/// members. Low zoom collapses nearby markers; high zoom splits them. Markers with
/// non-finite coordinates are skipped; a non-positive radius disables clustering.
pub fn cluster_map_markers(
  markers : Array[MapMarker],
  zoom : Double,
  radius_px : Double,
) -> Array[MarkerCluster] {
  let clusters : Array[ClusterAcc] = []
  let r2 = if radius_px > 0.0 { radius_px * radius_px } else { -1.0 }
  for m in markers {
    if !is_finite(m.lat) || !is_finite(m.lng) {
      continue
    }
    let (x, y) = lat_lng_to_world_px(m.lat, m.lng, zoom)
    let mut target : ClusterAcc? = None
    if r2 > 0.0 {
      for c in clusters {
        if c.group == m.cluster_group {
          let n = c.ids.length().to_double()
          let dx = c.sum_x / n - x
          let dy = c.sum_y / n - y
          if dx * dx + dy * dy <= r2 {
            target = Some(c)
            break
          }
        }
      }
    }
    match target {
      Some(c) => {
        c.ids.push(m.id)
        c.sum_x += x
        c.sum_y += y
        c.sum_lat += m.lat
        c.sum_lng += m.lng
      }
      None =>
        clusters.push({
          group: m.cluster_group,
          ids: [m.id],
          sum_x: x,
          sum_y: y,
          sum_lat: m.lat,
          sum_lng: m.lng,
        })
    }
  }
  let out : Array[MarkerCluster] = []
  for c in clusters {
    let n = c.ids.length()
    let nf = n.to_double()
    out.push({
      center_lat: c.sum_lat / nf,
      center_lng: c.sum_lng / nf,
      marker_ids: c.ids,
      count: n,
    })
  }
  out
}

///|
/// Normalizes a camera: longitude wraps into `[-180, 180)`, latitude clamps to
/// `±90`, zoom clamps to `0..=22`, bearing wraps into `[0, 360)`, pitch clamps to
/// `0..=85`. Returns an error for non-finite components.
pub fn MapCamera::normalize(self : MapCamera) -> Result[MapCamera, String] {
  if !is_finite(self.lat) ||
    !is_finite(self.lng) ||
    !is_finite(self.zoom) ||
    !is_finite(self.bearing) ||
    !is_finite(self.pitch) {
    return Err("camera components must be finite")
  }
  let lat = if self.lat > 90.0 {
    90.0
  } else if self.lat < -90.0 {
    -90.0
  } else {
    self.lat
  }
  let mut lng = self.lng
  while lng >= 180.0 {
    lng -= 360.0
  }
  while lng < -180.0 {
    lng += 360.0
  }
  let zoom = if self.zoom < 0.0 {
    0.0
  } else if self.zoom > 22.0 {
    22.0
  } else {
    self.zoom
  }
  let mut bearing = self.bearing
  while bearing >= 360.0 {
    bearing -= 360.0
  }
  while bearing < 0.0 {
    bearing += 360.0
  }
  let pitch = if self.pitch < 0.0 {
    0.0
  } else if self.pitch > 85.0 {
    85.0
  } else {
    self.pitch
  }
  Ok({ lat, lng, zoom, bearing, pitch, })
}

///|
fn valid_coord(lat : Double, lng : Double) -> Bool {
  is_finite(lat) &&
  is_finite(lng) &&
  lat >= -90.0 &&
  lat <= 90.0 &&
  lng >= -180.0 &&
  lng <= 180.0
}

///|
/// Validates a marker batch: non-empty unique ids and in-range coordinates.
pub fn validate_map_markers(markers : Array[MapMarker]) -> Result[Unit, String] {
  let seen : Map[String, Bool] = Map([])
  for m in markers {
    if m.id.trim().to_owned() == "" {
      return Err("marker id must not be empty")
    }
    if seen.contains(m.id) {
      return Err("duplicate marker id: \{m.id}")
    }
    seen.set(m.id, true)
    if !valid_coord(m.lat, m.lng) {
      return Err("marker coordinates out of range: \{m.id}")
    }
  }
  Ok(())
}

///|
fn validate_points(
  id : String,
  pts : Array[(Double, Double)],
  min : Int32,
) -> Result[Unit, String] {
  if pts.length() < min {
    return Err("shape \{id} needs at least \{min} points")
  }
  for p in pts {
    if !valid_coord(p.0, p.1) {
      return Err("shape \{id} has out-of-range coordinates")
    }
  }
  Ok(())
}

///|
/// Validates a shape batch: non-empty unique ids, enough points, sane coordinates,
/// and positive circle radii / line widths.
pub fn validate_map_shapes(shapes : Array[MapShape]) -> Result[Unit, String] {
  let seen : Map[String, Bool] = Map([])
  for s in shapes {
    let id = match s {
      Polyline(id, _, _, _) => id
      Polygon(id, _, _, _) => id
      Circle(id, _, _, _, _, _) => id
    }
    if id.trim().to_owned() == "" {
      return Err("shape id must not be empty")
    }
    if seen.contains(id) {
      return Err("duplicate shape id: \{id}")
    }
    seen.set(id, true)
    match s {
      Polyline(_, pts, _, width) => {
        match validate_points(id, pts, 2) {
          Err(msg) => return Err(msg)
          Ok(_) => ()
        }
        if !is_finite(width) || width <= 0.0 {
          return Err("polyline \{id} width must be positive")
        }
      }
      Polygon(_, pts, _, _) =>
        match validate_points(id, pts, 3) {
          Err(msg) => return Err(msg)
          Ok(_) => ()
        }
      Circle(_, lat, lng, radius, _, _) => {
        if !valid_coord(lat, lng) {
          return Err("circle \{id} has out-of-range coordinates")
        }
        if !is_finite(radius) || radius <= 0.0 {
          return Err("circle \{id} radius must be positive")
        }
      }
    }
  }
  Ok(())
}

///|
/// Validates a car navigation snapshot. Inactive states are always valid.
pub fn CarNavState::validate(self : CarNavState) -> Result[Unit, String] {
  if !self.active {
    return Ok(())
  }
  if self.destination_title.trim().to_owned() == "" {
    return Err("destination_title must not be empty")
  }
  if self.eta_seconds < 0L {
    return Err("eta_seconds must not be negative")
  }
  if !is_finite(self.remaining_distance_m) || self.remaining_distance_m < 0.0 {
    return Err("remaining_distance_m must be finite and non-negative")
  }
  for step in [self.current_step, self.next_step] {
    match step {
      Some(s) =>
        if !is_finite(s.distance_m) || s.distance_m < 0.0 {
          return Err("step distance_m must be finite and non-negative")
        }
      None => ()
    }
  }
  if self.current_step is None && self.next_step is Some(_) {
    return Err("next_step requires current_step")
  }
  Ok(())
}

///|
const MAPS_UNAVAILABLE : String = "maps unavailable"

///|
/// Platform driver contract for maps and car navigation. Every method has a safe
/// default so drivers only implement what the platform supports.
pub(open) trait MapsDriver {
  fn is_available(Self) -> Bool = _
  fn set_camera(Self, MapCamera) -> Result[Unit, String] = _
  fn get_camera(Self) -> MapCamera? = _
  fn set_markers(Self, Array[MapMarker]) -> Result[Unit, String] = _
  fn get_markers(Self) -> Array[MapMarker] = _
  fn set_shapes(Self, Array[MapShape]) -> Result[Unit, String] = _
  fn is_car_connected(Self) -> Bool = _
  fn update_car_navigation(Self, CarNavState) -> Result[Unit, String] = _
}

///|
impl MapsDriver with fn is_available(_self) {
  false
}

///|
impl MapsDriver with fn set_camera(_self, _camera) {
  Err(MAPS_UNAVAILABLE)
}

///|
impl MapsDriver with fn get_camera(_self) {
  None
}

///|
impl MapsDriver with fn set_markers(_self, _markers) {
  Err(MAPS_UNAVAILABLE)
}

///|
impl MapsDriver with fn get_markers(_self) {
  []
}

///|
impl MapsDriver with fn set_shapes(_self, _shapes) {
  Err(MAPS_UNAVAILABLE)
}

///|
impl MapsDriver with fn is_car_connected(_self) {
  false
}

///|
impl MapsDriver with fn update_car_navigation(_self, _state) {
  Err("car display unavailable")
}

///|
/// Deterministic in-memory `MapsDriver` for tests and headless environments.
pub struct MemoryMapsDriver {
  priv mut available : Bool
  priv mut car_connected : Bool
  priv mut camera : MapCamera?
  priv markers : Array[MapMarker]
  priv shapes : Array[MapShape]
  priv mut car_state : CarNavState?
  priv mut car_updates : Int32
}

///|
/// Creates a `MemoryMapsDriver`.
pub fn MemoryMapsDriver::new(
  available~ : Bool = true,
  car_connected~ : Bool = false,
) -> MemoryMapsDriver {
  {
    available,
    car_connected,
    camera: None,
    markers: [],
    shapes: [],
    car_state: None,
    car_updates: 0,
  }
}

///|
/// Toggles whether maps are available.
pub fn MemoryMapsDriver::set_available(
  self : MemoryMapsDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Simulates plugging / unplugging a CarPlay or Android Auto head unit.
pub fn MemoryMapsDriver::set_car_connected(
  self : MemoryMapsDriver,
  connected : Bool,
) -> Unit {
  self.car_connected = connected
  if !connected {
    self.car_state = None
  }
}

///|
/// Returns the shapes currently displayed.
pub fn MemoryMapsDriver::shapes(self : MemoryMapsDriver) -> Array[MapShape] {
  self.shapes.copy()
}

///|
/// Returns the navigation state last shown on the car display, if any.
pub fn MemoryMapsDriver::car_navigation(
  self : MemoryMapsDriver,
) -> CarNavState? {
  self.car_state
}

///|
/// Returns how many car navigation updates were accepted.
pub fn MemoryMapsDriver::car_update_count(self : MemoryMapsDriver) -> Int32 {
  self.car_updates
}

///|
pub impl MapsDriver for MemoryMapsDriver with fn is_available(self) {
  self.available
}

///|
pub impl MapsDriver for MemoryMapsDriver with fn set_camera(self, camera) {
  if !self.available {
    return Err(MAPS_UNAVAILABLE)
  }
  match camera.normalize() {
    Ok(c) => {
      self.camera = Some(c)
      Ok(())
    }
    Err(msg) => Err(msg)
  }
}

///|
pub impl MapsDriver for MemoryMapsDriver with fn get_camera(self) {
  self.camera
}

///|
pub impl MapsDriver for MemoryMapsDriver with fn set_markers(self, markers) {
  if !self.available {
    return Err(MAPS_UNAVAILABLE)
  }
  match validate_map_markers(markers) {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  self.markers.clear()
  for m in markers {
    self.markers.push(m)
  }
  Ok(())
}

///|
pub impl MapsDriver for MemoryMapsDriver with fn get_markers(self) {
  self.markers.copy()
}

///|
pub impl MapsDriver for MemoryMapsDriver with fn set_shapes(self, shapes) {
  if !self.available {
    return Err(MAPS_UNAVAILABLE)
  }
  match validate_map_shapes(shapes) {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  self.shapes.clear()
  for s in shapes {
    self.shapes.push(s)
  }
  Ok(())
}

///|
pub impl MapsDriver for MemoryMapsDriver with fn is_car_connected(self) {
  self.car_connected
}

///|
pub impl MapsDriver for MemoryMapsDriver with fn update_car_navigation(
  self,
  state,
) {
  if !self.car_connected {
    return Err("car not connected")
  }
  match state.validate() {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  self.car_state = if state.active { Some(state) } else { None }
  self.car_updates += 1
  Ok(())
}

///|
/// High-level portable host facade over any `MapsDriver`.
pub struct MapsHost(&MapsDriver)

///|
/// Wraps a concrete `MapsDriver` in a `MapsHost`.
pub fn[D : MapsDriver] MapsHost::new(driver : D) -> MapsHost {
  MapsHost(driver)
}

///|
/// Wraps a trait object `&MapsDriver` in a `MapsHost`.
pub fn MapsHost::new_dyn(driver : &MapsDriver) -> MapsHost {
  MapsHost(driver)
}

///|
/// Returns whether maps are available on this host.
pub fn MapsHost::is_available(self : MapsHost) -> Bool {
  self.0.is_available()
}

///|
/// Moves the map camera.
pub fn MapsHost::set_camera(
  self : MapsHost,
  camera : MapCamera,
) -> Result[Unit, String] {
  self.0.set_camera(camera)
}

///|
/// Returns the current camera, if known.
pub fn MapsHost::get_camera(self : MapsHost) -> MapCamera? {
  self.0.get_camera()
}

///|
/// Replaces the displayed markers.
pub fn MapsHost::set_markers(
  self : MapsHost,
  markers : Array[MapMarker],
) -> Result[Unit, String] {
  self.0.set_markers(markers)
}

///|
/// Returns the displayed markers.
pub fn MapsHost::get_markers(self : MapsHost) -> Array[MapMarker] {
  self.0.get_markers()
}

///|
/// Replaces the displayed shapes.
pub fn MapsHost::set_shapes(
  self : MapsHost,
  shapes : Array[MapShape],
) -> Result[Unit, String] {
  self.0.set_shapes(shapes)
}

///|
/// Returns whether a CarPlay / Android Auto head unit is connected.
pub fn MapsHost::is_car_connected(self : MapsHost) -> Bool {
  self.0.is_car_connected()
}

///|
/// Pushes a navigation snapshot to the car display.
pub fn MapsHost::update_car_navigation(
  self : MapsHost,
  state : CarNavState,
) -> Result[Unit, String] {
  self.0.update_car_navigation(state)
}

///|
/// Clusters the driver's current markers at `zoom` (defaults to the camera zoom,
/// then `12.0`) with the given pixel radius.
pub fn MapsHost::clusters(
  self : MapsHost,
  radius_px~ : Double = 60.0,
  zoom? : Double,
) -> Array[MarkerCluster] {
  let z = match zoom {
    Some(z) => z
    None =>
      match self.0.get_camera() {
        Some(c) => c.zoom
        None => 12.0
      }
  }
  cluster_map_markers(self.0.get_markers(), z, radius_px)
}

///|
fn err_json(msg : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("error", Json::string(msg))
  Json::object(m).stringify()
}

///|
fn ok_json(fields : Map[String, Json]) -> String {
  fields.set("ok", Json::boolean(true))
  Json::object(fields).stringify()
}

///|
fn unit_result_json(r : Result[Unit, String]) -> String {
  match r {
    Ok(_) => ok_json(Map([]))
    Err(msg) => err_json(msg)
  }
}

///|
fn num_of(o : Map[String, Json], key : String) -> Double? {
  match o.get(key) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn str_of(o : Map[String, Json], key : String) -> String? {
  match o.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn opt_str_json(v : String?) -> Json {
  match v {
    Some(s) => Json::string(s)
    None => Json::null()
  }
}

///|
fn camera_json(c : MapCamera) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("lat", Json::number(c.lat))
  m.set("lng", Json::number(c.lng))
  m.set("zoom", Json::number(c.zoom))
  m.set("bearing", Json::number(c.bearing))
  m.set("pitch", Json::number(c.pitch))
  Json::object(m)
}

///|
fn parse_markers(v : Json?) -> Result[Array[MapMarker], String] {
  let out : Array[MapMarker] = []
  match v {
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(o) => {
            let id = match str_of(o, "id") {
              Some(s) => s
              None => return Err("marker missing 'id'")
            }
            let lat = match num_of(o, "lat") {
              Some(n) => n
              None => return Err("marker \{id} missing 'lat'")
            }
            let lng = match num_of(o, "lng") {
              Some(n) => n
              None => return Err("marker \{id} missing 'lng'")
            }
            out.push({
              id,
              lat,
              lng,
              title: str_of(o, "title").unwrap_or(""),
              subtitle: str_of(o, "subtitle"),
              cluster_group: str_of(o, "clusterGroup"),
              draggable: match o.get("draggable") {
                Some(True) => true
                _ => false
              },
            })
          }
          _ => return Err("marker must be an object")
        }
      }
    _ => return Err("'markers' must be an array")
  }
  Ok(out)
}

///|
fn parse_points(v : Json?) -> Result[Array[(Double, Double)], String] {
  let out : Array[(Double, Double)] = []
  match v {
    Some(Array(items)) =>
      for item in items {
        match item {
          Array([Number(lat, ..), Number(lng, ..)]) => out.push((lat, lng))
          _ => return Err("points must be [lat, lng] pairs")
        }
      }
    _ => return Err("shape missing 'points'")
  }
  Ok(out)
}

///|
fn parse_shapes(v : Json?) -> Result[Array[MapShape], String] {
  let out : Array[MapShape] = []
  match v {
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(o) => {
            let id = str_of(o, "id").unwrap_or("")
            match str_of(o, "type") {
              Some("polyline") => {
                let pts = match parse_points(o.get("points")) {
                  Ok(p) => p
                  Err(msg) => return Err(msg)
                }
                out.push(
                  Polyline(
                    id,
                    pts,
                    str_of(o, "color").unwrap_or("#000000"),
                    num_of(o, "width").unwrap_or(2.0),
                  ),
                )
              }
              Some("polygon") => {
                let pts = match parse_points(o.get("points")) {
                  Ok(p) => p
                  Err(msg) => return Err(msg)
                }
                out.push(
                  Polygon(
                    id,
                    pts,
                    str_of(o, "stroke").unwrap_or("#000000"),
                    str_of(o, "fill").unwrap_or("#00000000"),
                  ),
                )
              }
              Some("circle") => {
                let lat = match num_of(o, "lat") {
                  Some(n) => n
                  None => return Err("circle missing 'lat'")
                }
                let lng = match num_of(o, "lng") {
                  Some(n) => n
                  None => return Err("circle missing 'lng'")
                }
                let radius = match num_of(o, "radiusM") {
                  Some(n) => n
                  None => return Err("circle missing 'radiusM'")
                }
                out.push(
                  Circle(
                    id,
                    lat,
                    lng,
                    radius,
                    str_of(o, "stroke").unwrap_or("#000000"),
                    str_of(o, "fill").unwrap_or("#00000000"),
                  ),
                )
              }
              _ => return Err("shape 'type' must be polyline|polygon|circle")
            }
          }
          _ => return Err("shape must be an object")
        }
      }
    _ => return Err("'shapes' must be an array")
  }
  Ok(out)
}

///|
fn parse_step(v : Json?) -> Result[CarNavStep?, String] {
  match v {
    None | Some(Null) => Ok(None)
    Some(Object(o)) => {
      let instruction = match str_of(o, "instruction") {
        Some(s) => s
        None => return Err("step missing 'instruction'")
      }
      let maneuver = match str_of(o, "maneuver") {
        Some(code) =>
          match CarManeuver::parse(code) {
            Some(m) => m
            None => return Err("unknown maneuver: \{code}")
          }
        None => Straight
      }
      Ok(
        Some({
          instruction,
          road_name: str_of(o, "roadName"),
          maneuver,
          distance_m: num_of(o, "distanceM").unwrap_or(0.0),
        }),
      )
    }
    _ => Err("step must be an object")
  }
}

///|
fn step_json(s : CarNavStep?) -> Json {
  match s {
    None => Json::null()
    Some(st) => {
      let m : Map[String, Json] = Map([])
      m.set("instruction", Json::string(st.instruction))
      m.set("roadName", opt_str_json(st.road_name))
      m.set("maneuver", Json::string(st.maneuver.code()))
      m.set("distanceM", Json::number(st.distance_m))
      Json::object(m)
    }
  }
}

///|
/// Dispatches a JSON maps operation against this host.
///
/// Supported ops: `"isAvailable"`, `"setCamera"` (`lat`, `lng`, optional `zoom`,
/// `bearing`, `pitch`), `"getCamera"`, `"setMarkers"` (`markers` with `id`, `lat`,
/// `lng`, `title`, `subtitle`, `clusterGroup`, `draggable`), `"setShapes"` (`shapes`
/// with `type` = `polyline|polygon|circle`), `"clusters"` (optional `zoom`,
/// `radiusPx`), `"isCarConnected"`, and `"updateCarNavigation"` (`active`,
/// `destination`, `etaSeconds`, `remainingM`, `current`, `next`).
pub fn MapsHost::dispatch_op(self : MapsHost, req_json : String) -> String {
  let parsed = @json.parse(req_json) catch {
    err => return err_json("invalid json: \{err}")
  }
  let obj = match parsed {
    Object(m) => m
    _ => return err_json("request must be a JSON object")
  }
  let op = match str_of(obj, "op") {
    Some(s) => s
    None => return err_json("missing string field 'op'")
  }
  match op {
    "isAvailable" => {
      let res : Map[String, Json] = Map([])
      res.set("available", Json::boolean(self.is_available()))
      ok_json(res)
    }
    "setCamera" => {
      let lat = match num_of(obj, "lat") {
        Some(n) => n
        None => return err_json("missing number field 'lat'")
      }
      let lng = match num_of(obj, "lng") {
        Some(n) => n
        None => return err_json("missing number field 'lng'")
      }
      unit_result_json(
        self.set_camera({
          lat,
          lng,
          zoom: num_of(obj, "zoom").unwrap_or(12.0),
          bearing: num_of(obj, "bearing").unwrap_or(0.0),
          pitch: num_of(obj, "pitch").unwrap_or(0.0),
        }),
      )
    }
    "getCamera" =>
      match self.get_camera() {
        Some(c) => {
          let res : Map[String, Json] = Map([])
          res.set("camera", camera_json(c))
          ok_json(res)
        }
        None => err_json("camera not set")
      }
    "setMarkers" =>
      match parse_markers(obj.get("markers")) {
        Ok(ms) => unit_result_json(self.set_markers(ms))
        Err(msg) => err_json(msg)
      }
    "setShapes" =>
      match parse_shapes(obj.get("shapes")) {
        Ok(ss) => unit_result_json(self.set_shapes(ss))
        Err(msg) => err_json(msg)
      }
    "clusters" => {
      let radius = num_of(obj, "radiusPx").unwrap_or(60.0)
      let cs = match num_of(obj, "zoom") {
        Some(z) => self.clusters(radius_px=radius, zoom=z)
        None => self.clusters(radius_px=radius)
      }
      let arr : Array[Json] = []
      for c in cs {
        let m : Map[String, Json] = Map([])
        m.set("centerLat", Json::number(c.center_lat))
        m.set("centerLng", Json::number(c.center_lng))
        m.set("count", Json::number(c.count.to_double()))
        m.set(
          "markerIds",
          Json::array(c.marker_ids.map(fn(id) { Json::string(id) })),
        )
        arr.push(Json::object(m))
      }
      let res : Map[String, Json] = Map([])
      res.set("clusters", Json::array(arr))
      ok_json(res)
    }
    "isCarConnected" => {
      let res : Map[String, Json] = Map([])
      res.set("connected", Json::boolean(self.is_car_connected()))
      ok_json(res)
    }
    "updateCarNavigation" => {
      let active = match obj.get("active") {
        Some(True) => true
        Some(False) => false
        _ => return err_json("missing boolean field 'active'")
      }
      let current = match parse_step(obj.get("current")) {
        Ok(s) => s
        Err(msg) => return err_json(msg)
      }
      let next = match parse_step(obj.get("next")) {
        Ok(s) => s
        Err(msg) => return err_json(msg)
      }
      let state : CarNavState = {
        active,
        destination_title: str_of(obj, "destination").unwrap_or(""),
        eta_seconds: num_of(obj, "etaSeconds").unwrap_or(0.0).to_int64(),
        remaining_distance_m: num_of(obj, "remainingM").unwrap_or(0.0),
        current_step: current,
        next_step: next,
      }
      match self.update_car_navigation(state) {
        Ok(_) => {
          let res : Map[String, Json] = Map([])
          res.set("current", step_json(current))
          ok_json(res)
        }
        Err(msg) => err_json(msg)
      }
    }
    other => err_json("unknown maps op: \{other}")
  }
}
