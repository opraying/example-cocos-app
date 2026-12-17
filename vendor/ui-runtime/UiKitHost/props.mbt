///|
/// Guest prop readers and the guest-prop <-> component `PropBag` bridge.

///|
fn prop_str(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
  default~ : String = "",
) -> String {
  match props.get(key) {
    Some(Str(s)) => s
    Some(Num(n)) => n.to_string()
    Some(Bool(b)) => b.to_string()
    Some(Bytes(_)) | None => default
  }
}

///|
fn prop_str_opt(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
) -> String? {
  match props.get(key) {
    Some(Str(s)) if !s.is_empty() => Some(s)
    _ => None
  }
}

///|
fn prop_bool(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
  default~ : Bool = false,
) -> Bool {
  match props.get(key) {
    Some(Bool(b)) => b
    Some(Num(n)) => n != 0.0
    Some(Str(s)) => s == "true" || s == "1"
    Some(Bytes(_)) | None => default
  }
}

///|
fn prop_num(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
  default~ : Double = 0.0,
) -> Double {
  match props.get(key) {
    Some(Num(n)) => n
    Some(Str(s)) => @UiHostCore.parse_double_wire(s[:]).unwrap_or(default)
    _ => default
  }
}

///|
fn parse_json_safe(raw : String) -> Json? {
  if raw.is_empty() {
    return None
  }
  Some(@json.parse(raw)) catch {
    _ => None
  }
}

///|
fn prop_json_pairs(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  guard prop_str_opt(props, key) is Some(raw) else { return out }
  guard parse_json_safe(raw) is Some(Array(arr)) else { return out }
  for item in arr {
    match item {
      String(s) => out.push((s, s))
      Array([String(id), String(lbl), ..]) => out.push((id, lbl))
      Object(obj) => {
        let id = match obj.get("id") {
          Some(String(s)) => s
          _ =>
            match obj.get("value") {
              Some(String(s)) => s
              _ => ""
            }
        }
        let lbl = match obj.get("label") {
          Some(String(s)) => s
          _ =>
            match obj.get("title") {
              Some(String(s)) => s
              _ => id
            }
        }
        if !id.is_empty() || !lbl.is_empty() {
          out.push((id, lbl))
        }
      }
      _ => ()
    }
  }
  out
}

///|
fn host_to_prop(v : @UiHostCore.HostPropValue) -> @UiKitSpec.PropValue? {
  match v {
    Str(s) => Some(Str(s))
    Num(n) => Some(Num(n))
    Bool(b) => Some(Bool(b))
    Bytes(_) => None
  }
}

///|
fn prop_to_host(v : @UiKitSpec.PropValue) -> @UiHostCore.HostPropValue {
  match v {
    Str(s) => Str(s)
    Num(n) => Num(n)
    Bool(b) => Bool(b)
    Json(j) => Str(j.stringify())
  }
}

///|
/// The instance's guest props as a component `PropBag` (bytes props are
/// host-only and skipped).
fn props_to_bag(
  props : Map[String, @UiHostCore.HostPropValue],
) -> @UiKitSpec.PropBag {
  let m : Map[String, @UiKitSpec.PropValue] = Map([])
  for k, v in props {
    match host_to_prop(v) {
      Some(p) => m[k] = p
      None => ()
    }
  }
  @UiKitSpec.PropBag::from_map(m)
}
