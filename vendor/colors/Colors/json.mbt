///| JSON serialization (`ToJson` / `FromJson`) for `Color`, `Rgba`, and `WideColor`.

///|
pub impl ToJson for Color with fn to_json(self) {
  Json::string(self.to_hex())
}

///|
pub impl @json.FromJson for Color with fn from_json(json, path) {
  match json {
    String(s) =>
      match Color::parse(s) {
        Some(c) => c
        None => raise @json.JsonDecodeError((path, "invalid CSS color: \{s}"))
      }
    Number(n, ..) => Color::from_packed(n.to_int64().to_uint())
    _ =>
      raise @json.JsonDecodeError(
        (path, "expected CSS color string or packed number"),
      )
  }
}

///|
pub impl ToJson for Rgba with fn to_json(self) {
  Json::object({
    "r": Json::number(self.r),
    "g": Json::number(self.g),
    "b": Json::number(self.b),
    "a": Json::number(self.a),
  })
}

///|
pub impl @json.FromJson for Rgba with fn from_json(json, path) {
  match json {
    String(s) =>
      match Rgba::parse(s) {
        Some(c) => c
        None => raise @json.JsonDecodeError((path, "invalid CSS color: \{s}"))
      }
    Object(m) => {
      let r : Double = match m.get("r") {
        Some(v) => @json.from_json(v, path=path.add_key("r"))
        None => raise @json.JsonDecodeError((path, "missing field 'r'"))
      }
      let g : Double = match m.get("g") {
        Some(v) => @json.from_json(v, path=path.add_key("g"))
        None => raise @json.JsonDecodeError((path, "missing field 'g'"))
      }
      let b : Double = match m.get("b") {
        Some(v) => @json.from_json(v, path=path.add_key("b"))
        None => raise @json.JsonDecodeError((path, "missing field 'b'"))
      }
      let a : Double = match m.get("a") {
        Some(v) => @json.from_json(v, path=path.add_key("a"))
        None => 1.0
      }
      Rgba::new(r, g, b, a~)
    }
    _ =>
      raise @json.JsonDecodeError(
        (path, "expected Rgba object or CSS color string"),
      )
  }
}

///|
pub impl ToJson for WideColor with fn to_json(self) {
  Json::string(self.to_css())
}

///|
pub impl @json.FromJson for WideColor with fn from_json(json, path) {
  match json {
    String(s) =>
      match WideColor::parse(s) {
        Some(c) => c
        None =>
          raise @json.JsonDecodeError((path, "invalid wide CSS color: \{s}"))
      }
    _ =>
      raise @json.JsonDecodeError(
        (path, "expected CSS color string for WideColor"),
      )
  }
}
