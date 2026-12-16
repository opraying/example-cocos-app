/// - **Overlay**: builder-values — JSON serialization and deserialization for `DesignSystemSpec`.

///|
fn parse_design_color_json(j : Json) -> UInt32? {
  match j {
    String(s) => parse_css_color(s)
    Number(n, ..) => Some(n.to_int64().to_uint())
    _ => None
  }
}

///|
fn parse_u32_map_json(j : Json) -> Map[String, UInt32] {
  let out : Map[String, UInt32] = Map([])
  match j {
    Object(obj) =>
      obj.each(fn(k, v) {
        match parse_design_color_json(v) {
          Some(c) => out[k] = c
          None => ()
        }
      })
    _ => ()
  }
  out
}

///|
fn parse_f64_map_json(j : Json) -> Map[String, Double] {
  let out : Map[String, Double] = Map([])
  match j {
    Object(obj) =>
      obj.each(fn(k, v) {
        match v {
          Number(n, ..) => out[k] = n
          _ => ()
        }
      })
    _ => ()
  }
  out
}

///|
fn parse_str_map_json(j : Json) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  match j {
    Object(obj) =>
      obj.each(fn(k, v) {
        match v {
          String(s) => out[k] = s
          _ => ()
        }
      })
    _ => ()
  }
  out
}

///|
fn parse_shadows_map_json(j : Json) -> Map[String, Array[BoxShadowSpec]]? {
  match j {
    Object(obj) => {
      let out : Map[String, Array[BoxShadowSpec]] = Map([])
      obj.each(fn(k, v) {
        match v {
          String(raw) =>
            match parse_box_shadows(raw) {
              Some(layers) => out[k] = layers
              None => if raw.trim().to_owned() == "none" { out[k] = [] }
            }
          Array(arr) => {
            let layers : Array[BoxShadowSpec] = []
            for item in arr {
              match item {
                Object(so) => {
                  let dx = match so.get("dx") {
                    Some(Number(n, ..)) => n
                    _ => 0.0
                  }
                  let dy = match so.get("dy") {
                    Some(Number(n, ..)) => n
                    _ => 0.0
                  }
                  let blur = match so.get("blur") {
                    Some(Number(n, ..)) => n
                    _ => 0.0
                  }
                  let spread = match so.get("spread") {
                    Some(Number(n, ..)) => n
                    _ => 0.0
                  }
                  let color = match so.get("color") {
                    Some(cj) =>
                      parse_design_color_json(cj).unwrap_or(0x00000040U)
                    None => 0x00000040U
                  }
                  let inset = match so.get("inset") {
                    Some(True) => true
                    _ => false
                  }
                  let token = match so.get("token") {
                    Some(String(s)) => s
                    _ => ""
                  }
                  layers.push(
                    BoxShadowSpec::new(
                      dx~,
                      dy~,
                      blur~,
                      spread~,
                      color~,
                      inset~,
                      token~,
                    ),
                  )
                }
                _ => ()
              }
            }
            out[k] = layers
          }
          _ => ()
        }
      })
      Some(out)
    }
    _ => None
  }
}

///|
fn parse_text_scale_json(j : Json) -> Map[String, TextScaleEntry]? {
  match j {
    Object(obj) => {
      let out : Map[String, TextScaleEntry] = Map([])
      obj.each(fn(k, v) {
        match v {
          Object(eo) => {
            let fs = match eo.get("font_size") {
              Some(Number(n, ..)) => n
              _ =>
                match eo.get("fontSize") {
                  Some(Number(n, ..)) => n
                  _ => 0.0
                }
            }
            let lh = match eo.get("line_height") {
              Some(Number(n, ..)) => n
              _ =>
                match eo.get("lineHeight") {
                  Some(Number(n, ..)) => n
                  _ => fs * 1.35
                }
            }
            if fs > 0.0 {
              out[k] = TextScaleEntry::new(fs, lh)
            }
          }
          Array(arr) if arr.length() >= 2 =>
            match (arr[0], arr[1]) {
              (Number(fs, ..), Number(lh, ..)) if fs > 0.0 =>
                out[k] = TextScaleEntry::new(fs, lh)
              _ => ()
            }
          _ => ()
        }
      })
      Some(out)
    }
    _ => None
  }
}

///|
fn parse_springs_json(j : Json) -> Map[String, (Double, Double, Double)]? {
  let num = fn(o : Map[String, Json], k : String, d : Double) -> Double {
    match o.get(k) {
      Some(Number(n, ..)) => n
      _ => d
    }
  }
  match j {
    Object(obj) => {
      let out : Map[String, (Double, Double, Double)] = Map([])
      obj.each(fn(k, v) {
        match v {
          Object(so) => {
            let stiffness = num(so, "stiffness", 0.0)
            if stiffness > 0.0 {
              out[k] = (
                stiffness,
                num(so, "damping", 0.0).max(0.0),
                num(so, "mass", 1.0).max(1.0e-6),
              )
            }
          }
          Array(arr) if arr.length() >= 2 =>
            match (arr[0], arr[1]) {
              (Number(stiffness, ..), Number(damping, ..)) if stiffness > 0.0 => {
                let mass = if arr.length() >= 3 {
                  match arr[2] {
                    Number(m, ..) => m
                    _ => 1.0
                  }
                } else {
                  1.0
                }
                out[k] = (stiffness, damping.max(0.0), mass.max(1.0e-6))
              }
              _ => ()
            }
          _ => ()
        }
      })
      Some(out)
    }
    _ => None
  }
}

///|
/// Parse a `DesignSystemSpec` from a JSON object, merging overrides on top of `base`.
pub fn DesignSystemSpec::from_json(
  json : Json,
  base~ : DesignSystemSpec = default_design_system(),
) -> DesignSystemSpec {
  let obj = match json {
    Object(m) => m
    _ => return base
  }
  let name = match obj.get("name") {
    Some(String(s)) => s
    _ =>
      match obj.get("package") {
        Some(String(s)) => s
        _ => base.name
      }
  }
  let parts_patch = match obj.get("parts") {
    Some(p) => parse_str_map_json(p)
    None => Map([])
  }
  let mut patch = DesignTokensPatch::empty()
  match obj.get("tokens") {
    Some(Object(toks)) => {
      let light = toks.get("light").map(parse_u32_map_json)
      let dark = toks.get("dark").map(parse_u32_map_json)
      let spacing_unit = match toks.get("spacing_unit") {
        Some(Number(n, ..)) => Some(n)
        _ =>
          match toks.get("spacingUnit") {
            Some(Number(n, ..)) => Some(n)
            _ => None
          }
      }
      let numbers = toks.get("numbers").map(parse_f64_map_json)
      let radii = toks.get("radii").map(parse_f64_map_json)
      let corner_curve = match toks.get("corner_curve") {
        Some(String(s)) => CornerCurve::parse(s)
        _ =>
          match toks.get("cornerCurve") {
            Some(String(s)) => CornerCurve::parse(s)
            _ => None
          }
      }
      let border_widths = match toks.get("border_widths") {
        Some(b) => Some(parse_f64_map_json(b))
        None => toks.get("borderWidths").map(parse_f64_map_json)
      }
      let fonts = toks.get("fonts").map(parse_str_map_json)
      let durations = toks.get("durations").map(parse_f64_map_json)
      let shadows = match toks.get("shadows") {
        Some(sj) => parse_shadows_map_json(sj)
        None => None
      }
      let text_scale = match toks.get("text_scale") {
        Some(tj) => parse_text_scale_json(tj)
        None =>
          match toks.get("textScale") {
            Some(tj) => parse_text_scale_json(tj)
            None => None
          }
      }
      let springs = match toks.get("springs") {
        Some(sj) => parse_springs_json(sj)
        None => None
      }
      let vars = toks.get("vars").map(parse_str_map_json)
      patch = {
        vars,
        springs,
        light,
        dark,
        spacing_unit,
        numbers,
        radii,
        corner_curve,
        border_widths,
        fonts,
        text_scale,
        shadows,
        durations,
      }
    }
    _ => ()
  }
  base.extend_spec(name~, tokens_patch=patch, parts_patch~)
}

///|
/// Parse a `DesignSystemSpec` from a JSON string. Returns `None` on empty or invalid JSON.
pub fn DesignSystemSpec::from_json_str(
  json_str : StringView,
  base~ : DesignSystemSpec = default_design_system(),
) -> DesignSystemSpec? {
  let trimmed = json_str.to_owned().trim().to_owned()
  if trimmed.length() == 0 {
    return None
  }
  Some(DesignSystemSpec::from_json(@json.parse(trimmed), base~)) catch {
    _ => None
  }
}

///|
/// Serialize this `DesignSystemSpec` into a canonical JSON value.
pub fn DesignSystemSpec::to_json(self : DesignSystemSpec) -> Json {
  let light_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.light) {
    light_obj[k] = Json::string(rgba_u32_to_hex(self.tokens.light[k]))
  }
  let dark_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.dark) {
    dark_obj[k] = Json::string(rgba_u32_to_hex(self.tokens.dark[k]))
  }
  let radii_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.radii) {
    radii_obj[k] = Json::number(self.tokens.radii[k])
  }
  let bw_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.border_widths) {
    bw_obj[k] = Json::number(self.tokens.border_widths[k])
  }
  let num_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.numbers) {
    num_obj[k] = Json::number(self.tokens.numbers[k])
  }
  let fonts_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.fonts) {
    fonts_obj[k] = Json::string(self.tokens.fonts[k])
  }
  let dur_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.durations) {
    dur_obj[k] = Json::number(self.tokens.durations[k])
  }
  let text_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.text_scale) {
    let e = self.tokens.text_scale[k]
    text_obj[k] = Json::object({
      "fontSize": Json::number(e.font_size),
      "lineHeight": Json::number(e.line_height),
    })
  }
  let sh_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.shadows) {
    let arr : Array[Json] = []
    for l in self.tokens.shadows[k] {
      let layer : Map[String, Json] = {
        "dx": Json::number(l.dx),
        "dy": Json::number(l.dy),
        "blur": Json::number(l.blur),
        "spread": Json::number(l.spread),
        "color": Json::string(rgba_u32_to_hex(l.color)),
        "inset": Json::boolean(l.inset),
      }
      if l.token.length() > 0 {
        layer["token"] = Json::string(l.token)
      }
      arr.push(Json::object(layer))
    }
    sh_obj[k] = Json::array(arr)
  }
  let spring_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.springs) {
    let (stiffness, damping, mass) = self.tokens.springs[k]
    spring_obj[k] = Json::object({
      "stiffness": Json::number(stiffness),
      "damping": Json::number(damping),
      "mass": Json::number(mass),
    })
  }
  let vars_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.tokens.vars) {
    vars_obj[k] = Json::string(self.tokens.vars[k])
  }
  let parts_obj : Map[String, Json] = Map([])
  for k in sorted_map_keys(self.parts) {
    parts_obj[k] = Json::string(self.parts[k])
  }
  let tokens_obj : Map[String, Json] = {
    "light": Json::object(light_obj),
    "dark": Json::object(dark_obj),
    "spacingUnit": Json::number(self.tokens.spacing_unit),
    "cornerCurve": Json::string(self.tokens.corner_curve.name()),
    "radii": Json::object(radii_obj),
    "borderWidths": Json::object(bw_obj),
    "numbers": Json::object(num_obj),
    "fonts": Json::object(fonts_obj),
    "durations": Json::object(dur_obj),
    "springs": Json::object(spring_obj),
    "textScale": Json::object(text_obj),
    "shadows": Json::object(sh_obj),
    "vars": Json::object(vars_obj),
  }
  Json::object({
    "name": Json::string(self.name),
    "tokens": Json::object(tokens_obj),
    "parts": Json::object(parts_obj),
  })
}

///|
/// Serialize this `DesignSystemSpec` to a compact JSON string.
pub fn DesignSystemSpec::to_json_str(self : DesignSystemSpec) -> String {
  self.to_json().stringify()
}
