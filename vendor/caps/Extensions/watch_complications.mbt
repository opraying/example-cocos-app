///|
/// Portable watchOS Complications (WidgetKit / ClockKit accessory families) and
/// Wear OS Tiles capability for `caps/extensions`
/// (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Layout family for a watch face complication.
#derive(Eq, Debug)
pub(all) enum WatchComplicationFamily {
  Corner
  Circular
  Rectangular
  Inline
  ExtraLarge
}

///|
/// Returns the stable wire string name for a `WatchComplicationFamily`.
pub fn WatchComplicationFamily::wire_name(
  self : WatchComplicationFamily,
) -> String {
  match self {
    Corner => "corner"
    Circular => "circular"
    Rectangular => "rectangular"
    Inline => "inline"
    ExtraLarge => "extra_large"
  }
}

///|
/// Parses a wire string name into a `WatchComplicationFamily`.
pub fn WatchComplicationFamily::from_wire_name(
  name : String,
) -> WatchComplicationFamily? {
  match name {
    "corner" => Some(Corner)
    "circular" => Some(Circular)
    "rectangular" => Some(Rectangular)
    "inline" => Some(Inline)
    "extra_large" | "extraLarge" => Some(ExtraLarge)
    _ => None
  }
}

///|
/// Data snapshot rendered by a watch face complication.
#derive(Eq, Debug)
pub(all) struct WatchComplicationEntry {
  id : String
  family : WatchComplicationFamily
  title : String
  value : String
  short_text : String?
  progress : Double?
  tint_hex : String?
  deep_link : String?
  updated_at_ms : Int64
}

///|
/// Creates a `WatchComplicationEntry`.
pub fn WatchComplicationEntry::new(
  id : String,
  family : WatchComplicationFamily,
  title : String,
  value : String,
  short_text~ : String? = None,
  progress~ : Double? = None,
  tint_hex~ : String? = None,
  deep_link~ : String? = None,
  updated_at_ms~ : Int64 = 0L,
) -> WatchComplicationEntry {
  {
    id,
    family,
    title,
    value,
    short_text,
    progress,
    tint_hex,
    deep_link,
    updated_at_ms,
  }
}

///|
/// Serializes a `WatchComplicationEntry` to JSON.
pub fn WatchComplicationEntry::to_json(self : WatchComplicationEntry) -> Json {
  let obj : Map[String, Json] = Map([
    ("id", Json::string(self.id)),
    ("family", Json::string(self.family.wire_name())),
    ("title", Json::string(self.title)),
    ("value", Json::string(self.value)),
    ("updated_at_ms", Json::number(self.updated_at_ms.to_double())),
  ])
  obj.set(
    "short_text",
    match self.short_text {
      Some(s) => Json::string(s)
      None => Json::null()
    },
  )
  obj.set(
    "progress",
    match self.progress {
      Some(p) => Json::number(p)
      None => Json::null()
    },
  )
  obj.set(
    "tint_hex",
    match self.tint_hex {
      Some(t) => Json::string(t)
      None => Json::null()
    },
  )
  obj.set(
    "deep_link",
    match self.deep_link {
      Some(d) => Json::string(d)
      None => Json::null()
    },
  )
  Json::object(obj)
}

///|
/// Descriptor for a Wear OS glanceable Tile surface.
#derive(Eq, Debug)
pub(all) struct WearTileSpec {
  id : String
  title : String
  body : String
  subtitle : String?
  deep_link : String?
  updated_at_ms : Int64
}

///|
/// Creates a `WearTileSpec`.
pub fn WearTileSpec::new(
  id : String,
  title : String,
  body : String,
  subtitle~ : String? = None,
  deep_link~ : String? = None,
  updated_at_ms~ : Int64 = 0L,
) -> WearTileSpec {
  { id, title, body, subtitle, deep_link, updated_at_ms, }
}

///|
/// Serializes a `WearTileSpec` to JSON.
pub fn WearTileSpec::to_json(self : WearTileSpec) -> Json {
  let obj : Map[String, Json] = Map([
    ("id", Json::string(self.id)),
    ("title", Json::string(self.title)),
    ("body", Json::string(self.body)),
    ("updated_at_ms", Json::number(self.updated_at_ms.to_double())),
  ])
  obj.set(
    "subtitle",
    match self.subtitle {
      Some(s) => Json::string(s)
      None => Json::null()
    },
  )
  obj.set(
    "deep_link",
    match self.deep_link {
      Some(d) => Json::string(d)
      None => Json::null()
    },
  )
  Json::object(obj)
}

// ============================================================================
// Defaulted ExtensionsDriver implementations (honest unsupported defaults)
// ============================================================================

///|
impl ExtensionsDriver with fn is_watch_complications_supported(_self) {
  false
}

///|
impl ExtensionsDriver with fn is_wear_tiles_supported(_self) {
  false
}

///|
impl ExtensionsDriver with fn is_watch_extensions_supported(self) {
  self.is_watch_complications_supported() || self.is_wear_tiles_supported()
}

///|
impl ExtensionsDriver with fn set_watch_complications(_self, _entries) {
  Err("watch complications unsupported on this platform")
}

///|
impl ExtensionsDriver with fn clear_watch_complications(_self) {
  Err("watch complications unsupported on this platform")
}

///|
impl ExtensionsDriver with fn set_wear_tile(_self, _tile) {
  Err("wear tiles unsupported on this platform")
}

// ============================================================================
// MemoryExtensionsDriver state & implementation
// ============================================================================

///|
priv struct MemoryWatchExtensionsState {
  mut complications_supported : Bool
  mut wear_tiles_supported : Bool
  complications : Array[WatchComplicationEntry]
  wear_tiles : Map[String, WearTileSpec]
  mut latest_tile : WearTileSpec?
}

///|
fn MemoryWatchExtensionsState::new() -> MemoryWatchExtensionsState {
  {
    complications_supported: true,
    wear_tiles_supported: true,
    complications: [],
    wear_tiles: Map([]),
    latest_tile: None,
  }
}

///|
/// Toggles whether watch complications and Wear OS tiles are supported in tests.
pub fn MemoryExtensionsDriver::set_watch_extensions_supported(
  self : MemoryExtensionsDriver,
  supported : Bool,
) -> Unit {
  self.watch_ext.complications_supported = supported
  self.watch_ext.wear_tiles_supported = supported
}

///|
/// Toggles whether watch complications are supported in tests.
pub fn MemoryExtensionsDriver::set_watch_complications_supported(
  self : MemoryExtensionsDriver,
  supported : Bool,
) -> Unit {
  self.watch_ext.complications_supported = supported
}

///|
/// Toggles whether Wear OS tiles are supported in tests.
pub fn MemoryExtensionsDriver::set_wear_tiles_supported(
  self : MemoryExtensionsDriver,
  supported : Bool,
) -> Unit {
  self.watch_ext.wear_tiles_supported = supported
}

///|
/// Inspects the currently published watch complication entries.
pub fn MemoryExtensionsDriver::watch_complications(
  self : MemoryExtensionsDriver,
) -> Array[WatchComplicationEntry] {
  self.watch_ext.complications.copy()
}

///|
/// Inspects a published Wear OS tile by `id`.
pub fn MemoryExtensionsDriver::wear_tile(
  self : MemoryExtensionsDriver,
  id : String,
) -> WearTileSpec? {
  self.watch_ext.wear_tiles.get(id)
}

///|
/// Inspects the most recently published Wear OS tile, if any.
pub fn MemoryExtensionsDriver::latest_wear_tile(
  self : MemoryExtensionsDriver,
) -> WearTileSpec? {
  self.watch_ext.latest_tile
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn is_watch_complications_supported(
  self,
) {
  self.available && self.watch_ext.complications_supported
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn is_wear_tiles_supported(
  self,
) {
  self.available && self.watch_ext.wear_tiles_supported
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn is_watch_extensions_supported(
  self,
) {
  self.available &&
  (
    self.watch_ext.complications_supported ||
    self.watch_ext.wear_tiles_supported
  )
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn set_watch_complications(
  self,
  entries,
) {
  if !self.available || !self.watch_ext.complications_supported {
    return Err("watch complications unsupported on this platform")
  }
  self.watch_ext.complications.clear()
  for entry in entries {
    self.watch_ext.complications.push(entry)
  }
  Ok(())
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn clear_watch_complications(
  self,
) {
  if !self.available || !self.watch_ext.complications_supported {
    return Err("watch complications unsupported on this platform")
  }
  self.watch_ext.complications.clear()
  Ok(())
}

///|
pub impl ExtensionsDriver for MemoryExtensionsDriver with fn set_wear_tile(
  self,
  tile,
) {
  if !self.available || !self.watch_ext.wear_tiles_supported {
    return Err("wear tiles unsupported on this platform")
  }
  self.watch_ext.wear_tiles.set(tile.id, tile)
  self.watch_ext.latest_tile = Some(tile)
  Ok(())
}

// ============================================================================
// ExtensionsHost facade methods & JSON dispatch
// ============================================================================

///|
/// Returns whether watch complications OR Wear OS tiles are supported on the
/// current platform.
pub fn ExtensionsHost::is_watch_extensions_supported(
  self : ExtensionsHost,
) -> Bool {
  self.0.is_watch_extensions_supported()
}

///|
/// Returns whether watch complications (WidgetKit / Wear OS complications) are
/// supported on the current platform.
pub fn ExtensionsHost::is_watch_complications_supported(
  self : ExtensionsHost,
) -> Bool {
  self.0.is_watch_complications_supported()
}

///|
/// Returns whether Wear OS tiles are supported on the current platform.
pub fn ExtensionsHost::is_wear_tiles_supported(self : ExtensionsHost) -> Bool {
  self.0.is_wear_tiles_supported()
}

///|
/// Validates and publishes watch complication entries.
pub fn ExtensionsHost::set_watch_complications(
  self : ExtensionsHost,
  entries : Array[WatchComplicationEntry],
) -> Result[Unit, String] {
  for entry in entries {
    if entry.id.trim().to_owned() == "" {
      return Err("complication id must not be empty")
    }
    if entry.title.trim().to_owned() == "" {
      return Err("complication title must not be empty")
    }
    match entry.progress {
      Some(p) =>
        if p.is_nan() || p < 0.0 || p > 1.0 {
          return Err("complication progress must be between 0.0 and 1.0")
        }
      None => ()
    }
  }
  self.0.set_watch_complications(entries)
}

///|
/// Clears all published watch complication entries.
pub fn ExtensionsHost::clear_watch_complications(
  self : ExtensionsHost,
) -> Result[Unit, String] {
  self.0.clear_watch_complications()
}

///|
/// Validates and publishes a Wear OS tile specification.
pub fn ExtensionsHost::set_wear_tile(
  self : ExtensionsHost,
  tile : WearTileSpec,
) -> Result[Unit, String] {
  if tile.id.trim().to_owned() == "" {
    return Err("wear tile id must not be empty")
  }
  if tile.title.trim().to_owned() == "" {
    return Err("wear tile title must not be empty")
  }
  self.0.set_wear_tile(tile)
}

///|
fn watch_opt_str_field(
  m : Map[String, Json],
  key : String,
) -> Result[String?, String] {
  match m.get(key) {
    None | Some(Null) => Ok(None)
    Some(String(s)) => Ok(Some(s))
    _ => Err("field '\{key}' must be a string or null")
  }
}

///|
fn watch_opt_double_field(
  m : Map[String, Json],
  key : String,
) -> Result[Double?, String] {
  match m.get(key) {
    None | Some(Null) => Ok(None)
    Some(Number(n, ..)) => Ok(Some(n))
    _ => Err("field '\{key}' must be a number or null")
  }
}

///|
fn parse_watch_complication_entry(
  m : Map[String, Json],
) -> Result[WatchComplicationEntry, String] {
  let id = match opt_json_string(m, "id") {
    Some(s) => s
    None => return Err("complication entry missing string field 'id'")
  }
  let family = match opt_json_string(m, "family") {
    Some(s) =>
      match WatchComplicationFamily::from_wire_name(s) {
        Some(f) => f
        None => return Err("unknown watch complication family: \{s}")
      }
    None => return Err("complication entry missing string field 'family'")
  }
  let title = match opt_json_string(m, "title") {
    Some(s) => s
    None => return Err("complication entry missing string field 'title'")
  }
  let value = match opt_json_string(m, "value") {
    Some(s) => s
    None => return Err("complication entry missing string field 'value'")
  }
  let short_text = match watch_opt_str_field(m, "short_text") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let progress = match watch_opt_double_field(m, "progress") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tint_hex = match watch_opt_str_field(m, "tint_hex") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let deep_link = match watch_opt_str_field(m, "deep_link") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let updated_at_ms = match m.get("updated_at_ms") {
    None | Some(Null) => 0L
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("field 'updated_at_ms' must be a number")
  }
  Ok(
    WatchComplicationEntry::new(
      id,
      family,
      title,
      value,
      short_text~,
      progress~,
      tint_hex~,
      deep_link~,
      updated_at_ms~,
    ),
  )
}

///|
fn parse_wear_tile_spec(m : Map[String, Json]) -> Result[WearTileSpec, String] {
  let id = match opt_json_string(m, "id") {
    Some(s) => s
    None => return Err("wear tile missing string field 'id'")
  }
  let title = match opt_json_string(m, "title") {
    Some(s) => s
    None => return Err("wear tile missing string field 'title'")
  }
  let body = match opt_json_string(m, "body") {
    Some(s) => s
    None => return Err("wear tile missing string field 'body'")
  }
  let subtitle = match watch_opt_str_field(m, "subtitle") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let deep_link = match watch_opt_str_field(m, "deep_link") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let updated_at_ms = match m.get("updated_at_ms") {
    None | Some(Null) => 0L
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("field 'updated_at_ms' must be a number")
  }
  Ok(WearTileSpec::new(id, title, body, subtitle~, deep_link~, updated_at_ms~))
}

///|
fn ExtensionsHost::dispatch_watch_complications_op(
  self : ExtensionsHost,
  op : String,
  obj : Map[String, Json],
) -> String {
  match op {
    "is_watch_extensions_supported" | "isWatchExtensionsSupported" => {
      let res : Map[String, Json] = Map([])
      res.set("ok", Json::boolean(true))
      res.set("supported", Json::boolean(self.is_watch_extensions_supported()))
      Json::object(res).stringify()
    }
    "is_watch_complications_supported" | "isWatchComplicationsSupported" => {
      let res : Map[String, Json] = Map([])
      res.set("ok", Json::boolean(true))
      res.set(
        "supported",
        Json::boolean(self.is_watch_complications_supported()),
      )
      Json::object(res).stringify()
    }
    "is_wear_tiles_supported" | "isWearTilesSupported" => {
      let res : Map[String, Json] = Map([])
      res.set("ok", Json::boolean(true))
      res.set("supported", Json::boolean(self.is_wear_tiles_supported()))
      Json::object(res).stringify()
    }
    "set_watch_complications" | "setWatchComplications" => {
      let entries : Array[WatchComplicationEntry] = []
      match obj.get("entries") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              Object(em) =>
                match parse_watch_complication_entry(em) {
                  Ok(entry) => entries.push(entry)
                  Err(msg) => return ext_err_json(msg)
                }
              _ =>
                return ext_err_json("complication entry must be a JSON object")
            }
          }
        _ => return ext_err_json("missing array field 'entries'")
      }
      match self.set_watch_complications(entries) {
        Ok(_) => {
          let res : Map[String, Json] = Map([])
          res.set("ok", Json::boolean(true))
          res.set("count", Json::number(entries.length().to_double()))
          Json::object(res).stringify()
        }
        Err(msg) => ext_err_json(msg)
      }
    }
    "clear_watch_complications" | "clearWatchComplications" =>
      match self.clear_watch_complications() {
        Ok(_) => "{\"ok\":true}"
        Err(msg) => ext_err_json(msg)
      }
    "set_wear_tile" | "setWearTile" => {
      let tile_obj = match obj.get("tile") {
        Some(Object(tm)) => tm
        _ => obj
      }
      let spec = match parse_wear_tile_spec(tile_obj) {
        Ok(s) => s
        Err(msg) => return ext_err_json(msg)
      }
      match self.set_wear_tile(spec) {
        Ok(_) => {
          let res : Map[String, Json] = Map([])
          res.set("ok", Json::boolean(true))
          res.set("id", Json::string(spec.id))
          Json::object(res).stringify()
        }
        Err(msg) => ext_err_json(msg)
      }
    }
    other => ext_err_json("unknown extensions op: \{other}")
  }
}
