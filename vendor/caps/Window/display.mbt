///|
/// Multi-display & secondary window specifications for `Window` (`native+js`, zero FFI).

///|
/// Structured errors raised by display geometry validation or JSON codecs.
#derive(Eq, Debug)
pub(all) suberror WindowDisplayError {
  InvalidJson(String)
  InvalidDisplay(String)
}

///|
pub extend WindowDisplayError with Eq::{equal, not_equal}

///|
pub extend WindowDisplayError with @debug.Debug::{to_repr}

///|
pub extend WindowDisplayError with Show::{to_string, output}

///|
pub impl Show for WindowDisplayError with fn output(self, logger) {
  let msg = match self {
    InvalidJson(s) => "InvalidJson(\{s})"
    InvalidDisplay(s) => "InvalidDisplay(\{s})"
  }
  logger.write_string(msg)
}

///|
/// Logical display rectangle in DIP / virtual screen coordinates.
#derive(Eq, Debug)
pub(all) struct DisplayRect {
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
pub extend DisplayRect with Eq::{equal, not_equal}

///|
pub extend DisplayRect with @debug.Debug::{to_repr}

///|
/// Normalized multi-display descriptor returned by `Window.listDisplays`.
#derive(Eq, Debug)
pub(all) struct DisplayInfo {
  id : String
  name : String
  bounds : DisplayRect
  work_area : DisplayRect
  scale_factor : Double
  primary : Bool
  rotation_deg : Int32
}

///|
pub extend DisplayInfo with Eq::{equal, not_equal}

///|
pub extend DisplayInfo with @debug.Debug::{to_repr}

///|
fn is_ascii_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn trim_ascii(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut start = 0
  while start < chars.length() && is_ascii_ws(chars[start]) {
    start += 1
  }
  let mut end = chars.length()
  while end > start && is_ascii_ws(chars[end - 1]) {
    end -= 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn parse_json_root(json_str : String) -> Json raise WindowDisplayError {
  @json.parse(json_str) catch {
    err => raise InvalidJson("JSON parse error: \{err}")
  }
}

///|
fn req_string_field(
  obj : Map[String, Json],
  key : String,
) -> String raise WindowDisplayError {
  match obj.get(key) {
    Some(String(s)) => s
    _ => raise InvalidJson("Missing or non-string field '\{key}'")
  }
}

///|
fn opt_bool_field(
  obj : Map[String, Json],
  key : String,
  default : Bool,
) -> Bool raise WindowDisplayError {
  match obj.get(key) {
    None | Some(Null) => default
    Some(True) => true
    Some(False) => false
    _ => raise InvalidJson("Expected boolean for field '\{key}'")
  }
}

///|
fn req_number_field(
  obj : Map[String, Json],
  key : String,
) -> Double raise WindowDisplayError {
  match obj.get(key) {
    Some(Number(n, ..)) => n
    _ => raise InvalidJson("Missing or non-number field '\{key}'")
  }
}

///|
fn opt_int_field(
  obj : Map[String, Json],
  key : String,
  default : Int32,
) -> Int32 raise WindowDisplayError {
  match obj.get(key) {
    None | Some(Null) => default
    Some(Number(n, ..)) => {
      let i = n.to_int()
      if i.to_double() != n {
        raise InvalidJson("Expected integer for field '\{key}'")
      }
      i
    }
    _ => raise InvalidJson("Expected integer for field '\{key}'")
  }
}

// ============================================================================
// Multi-Display Helpers (`Window.listDisplays`)
// ============================================================================

///|
/// Validates display geometry, scale factor, and rotation angle.
pub fn validate_display_info(d : DisplayInfo) -> Unit raise WindowDisplayError {
  if trim_ascii(d.id) == "" {
    raise InvalidDisplay("Display id must be non-empty")
  }
  if d.bounds.width <= 0.0 || d.bounds.height <= 0.0 {
    raise InvalidDisplay("Display bounds dimensions must be > 0")
  }
  if d.work_area.width <= 0.0 || d.work_area.height <= 0.0 {
    raise InvalidDisplay("Display work_area dimensions must be > 0")
  }
  if d.scale_factor <= 0.0 || d.scale_factor.is_nan() || d.scale_factor.is_inf() {
    raise InvalidDisplay("Display scale_factor must be finite and > 0")
  }
  if d.rotation_deg != 0 &&
    d.rotation_deg != 90 &&
    d.rotation_deg != 180 &&
    d.rotation_deg != 270 {
    raise InvalidDisplay("Display rotation_deg must be 0, 90, 180, or 270")
  }
}

///|
/// Returns the primary display, or falls back to the first display when present.
pub fn find_primary_display(displays : Array[DisplayInfo]) -> DisplayInfo? {
  for d in displays {
    if d.primary {
      return Some(d)
    }
  }
  if displays.length() > 0 {
    Some(displays[0])
  } else {
    None
  }
}

///|
/// Hit-tests `(x, y)` against `DisplayInfo.bounds` (`[x, x+width) x [y, y+height)`).
pub fn display_containing_point(
  displays : Array[DisplayInfo],
  x : Double,
  y : Double,
) -> DisplayInfo? {
  for d in displays {
    let b = d.bounds
    if x >= b.x && x < b.x + b.width && y >= b.y && y < b.y + b.height {
      return Some(d)
    }
  }
  None
}

///|
fn encode_rect_json(r : DisplayRect) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("x", Json::number(r.x))
  obj.set("y", Json::number(r.y))
  obj.set("width", Json::number(r.width))
  obj.set("height", Json::number(r.height))
  Json::object(obj)
}

///|
fn decode_rect_json(j : Json?) -> DisplayRect raise WindowDisplayError {
  let obj = match j {
    Some(Object(m)) => m
    _ => raise InvalidJson("DisplayRect must be an object")
  }
  {
    x: req_number_field(obj, "x"),
    y: req_number_field(obj, "y"),
    width: req_number_field(obj, "width"),
    height: req_number_field(obj, "height"),
  }
}

///|
/// Serializes an array of `DisplayInfo` records into wire JSON.
pub fn serialize_displays_json(displays : Array[DisplayInfo]) -> String {
  let arr : Array[Json] = []
  for d in displays {
    let obj : Map[String, Json] = Map([])
    obj.set("id", Json::string(d.id))
    obj.set("name", Json::string(d.name))
    obj.set("bounds", encode_rect_json(d.bounds))
    obj.set("workArea", encode_rect_json(d.work_area))
    obj.set("scaleFactor", Json::number(d.scale_factor))
    obj.set("primary", Json::boolean(d.primary))
    obj.set("rotationDeg", Json::number(d.rotation_deg.to_double()))
    arr.push(Json::object(obj))
  }
  Json::array(arr).stringify()
}

///|
/// Parses a wire JSON array of `DisplayInfo` records and validates each display.
pub fn parse_displays_json(
  json_str : String,
) -> Array[DisplayInfo] raise WindowDisplayError {
  let arr = match parse_json_root(json_str) {
    Array(xs) => xs
    _ => raise InvalidJson("Displays JSON must be an array")
  }
  let out : Array[DisplayInfo] = []
  for elem in arr {
    let obj = match elem {
      Object(m) => m
      _ => raise InvalidJson("DisplayInfo must be an object")
    }
    let info : DisplayInfo = {
      id: req_string_field(obj, "id"),
      name: req_string_field(obj, "name"),
      bounds: decode_rect_json(obj.get("bounds")),
      work_area: decode_rect_json(obj.get("workArea")),
      scale_factor: req_number_field(obj, "scaleFactor"),
      primary: opt_bool_field(obj, "primary", false),
      rotation_deg: opt_int_field(obj, "rotationDeg", 0),
    }
    validate_display_info(info)
    out.push(info)
  }
  out
}
