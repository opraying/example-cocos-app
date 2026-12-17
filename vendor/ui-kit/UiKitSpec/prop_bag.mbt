///|
/// A component prop value on the uniform (registry) component path shared by
/// the MoonBit-native thin functions and the guest host (§4, P4c). Structured
/// values travel as `Json` (or as a JSON-encoded `Str`, as guests send them).
#derive(Eq, Debug)
pub(all) enum PropValue {
  Str(String)
  Num(Double)
  Bool(Bool)
  Json(Json)
}

///|
/// Prop value as JSON (agent snapshots, codegen).
pub fn PropValue::to_json(self : PropValue) -> Json {
  match self {
    Str(s) => Json::string(s)
    Num(n) => Json::number(n)
    Bool(b) => Json::boolean(b)
    Json(j) => j
  }
}

///|
/// An immutable-by-convention bag of component props, compared by value.
/// `set` returns a new bag; hosts build a fresh bag per render so props
/// equality reflects real changes.
pub struct PropBag {
  priv map : Map[String, PropValue]
}

///|
pub impl Eq for PropBag with fn equal(self, other) {
  self.map == other.map
}

///|
/// An empty bag.
pub fn PropBag::new() -> PropBag {
  { map: Map([]), }
}

///|
/// A bag from key/value pairs (later pairs win).
pub fn PropBag::of(pairs : Array[(String, PropValue)]) -> PropBag {
  let map : Map[String, PropValue] = Map([])
  for kv in pairs {
    map[kv.0] = kv.1
  }
  { map, }
}

///|
/// A bag copied from a map.
pub fn PropBag::from_map(map : Map[String, PropValue]) -> PropBag {
  { map: map.copy(), }
}

///|
/// A copy of the underlying map.
pub fn PropBag::to_map(self : PropBag) -> Map[String, PropValue] {
  self.map.copy()
}

///|
/// A new bag with `key` set to `value`.
pub fn PropBag::set(self : PropBag, key : String, value : PropValue) -> PropBag {
  let map = self.map.copy()
  map[key] = value
  { map, }
}

///|
/// A new bag without `key`.
pub fn PropBag::without(self : PropBag, key : String) -> PropBag {
  let map = self.map.copy()
  map.remove(key)
  { map, }
}

///|
pub fn PropBag::get(self : PropBag, key : String) -> PropValue? {
  self.map.get(key)
}

///|
pub fn PropBag::has(self : PropBag, key : String) -> Bool {
  self.map.contains(key)
}

///|
/// Keys in insertion order.
pub fn PropBag::keys(self : PropBag) -> Array[String] {
  let out : Array[String] = []
  self.map.each(fn(k, _) { out.push(k) })
  out
}

///|
/// String prop (numbers/bools stringified), or `default`.
pub fn PropBag::str(
  self : PropBag,
  key : String,
  default~ : String = "",
) -> String {
  match self.map.get(key) {
    Some(Str(s)) => s
    Some(Num(n)) => n.to_string()
    Some(Bool(b)) => b.to_string()
    Some(Json(String(s))) => s
    _ => default
  }
}

///|
/// String prop if present.
pub fn PropBag::str_opt(self : PropBag, key : String) -> String? {
  match self.map.get(key) {
    Some(Str(s)) => Some(s)
    Some(Num(n)) => Some(n.to_string())
    Some(Bool(b)) => Some(b.to_string())
    Some(Json(String(s))) => Some(s)
    _ => None
  }
}

///|
/// Boolean prop (`"true"`/`"1"` strings and non-zero numbers accepted).
pub fn PropBag::bool(
  self : PropBag,
  key : String,
  default~ : Bool = false,
) -> Bool {
  match self.map.get(key) {
    Some(Bool(b)) => b
    Some(Num(n)) => n != 0.0
    Some(Str(s)) =>
      match s {
        "true" | "1" => true
        "false" | "0" | "" => false
        _ => default
      }
    Some(Json(True)) => true
    Some(Json(False)) => false
    _ => default
  }
}

///|
/// Numeric prop (numeric strings accepted), or `default`.
pub fn PropBag::num(
  self : PropBag,
  key : String,
  default~ : Double = 0.0,
) -> Double {
  self.num_opt(key).unwrap_or(default)
}

///|
/// Numeric prop if present and numeric.
pub fn PropBag::num_opt(self : PropBag, key : String) -> Double? {
  match self.map.get(key) {
    Some(Num(n)) => Some(n)
    Some(Json(Number(n, ..))) => Some(n)
    Some(Str(s)) =>
      match parse_json_opt(s) {
        Some(Number(n, ..)) => Some(n)
        _ => None
      }
    _ => None
  }
}

///|
/// Structured prop: a `Json` value, or a `Str` holding JSON text.
pub fn PropBag::json(self : PropBag, key : String) -> Json? {
  match self.map.get(key) {
    Some(Json(j)) => Some(j)
    Some(Str(s)) => parse_json_opt(s)
    Some(Num(n)) => Some(Json::number(n))
    Some(Bool(b)) => Some(Json::boolean(b))
    None => None
  }
}

///|
/// The bag as a JSON object (agent state snapshots).
pub fn PropBag::to_json(self : PropBag) -> Json {
  let obj : Map[String, Json] = Map([])
  self.map.each(fn(k, v) { obj[k] = v.to_json() })
  Json::object(obj)
}

///|
/// Parse JSON text, `None` on malformed input.
pub fn parse_json_opt(s : String) -> Json? {
  try @json.parse(s) catch {
    _ => None
  } noraise {
    j => Some(j)
  }
}
