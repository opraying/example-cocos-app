///| CSS Color 5 Relative Color Syntax (`<fn>(from <origin-color> c0 c1 c2 [/ alpha])`)
/// with `calc(...)` expression evaluation, channel variables, and `light-dark(a, b)`.

///|
/// Tokenize top-level whitespace/slash-separated arguments (keeping `(...)` balanced).
fn split_top_level_tokens(s : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  let mut depth = 0
  for ch in s {
    if ch == '(' {
      depth = depth + 1
      buf.write_char(ch)
    } else if ch == ')' {
      if depth > 0 {
        depth = depth - 1
      }
      buf.write_char(ch)
    } else if depth == 0 &&
      (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r') {
      let tok = buf.to_string()
      if tok.length() > 0 {
        out.push(tok)
        buf.reset()
      }
    } else if depth == 0 && ch == '/' {
      let tok = buf.to_string()
      if tok.length() > 0 {
        out.push(tok)
        buf.reset()
      }
      out.push("/")
    } else {
      buf.write_char(ch)
    }
  }
  let tail = buf.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
/// Recursive-descent parser for CSS `calc(...)` expressions with channel bindings.
priv struct CalcParser {
  chars : Array[Char]
  mut pos : Int32
  env : Map[String, Double]
  pct_scale : Double
}

///|
fn CalcParser::skip_ws(self : CalcParser) -> Unit {
  while self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      self.pos = self.pos + 1
    } else {
      break
    }
  }
}

///|
fn CalcParser::peek(self : CalcParser) -> Char? {
  self.skip_ws()
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn CalcParser::parse_expr(self : CalcParser) -> Double? {
  let mut lhs = match self.parse_term() {
    Some(v) => v
    None => return None
  }
  while true {
    match self.peek() {
      Some('+') => {
        self.pos = self.pos + 1
        match self.parse_term() {
          Some(rhs) => lhs = lhs + rhs
          None => return None
        }
      }
      Some('-') => {
        self.pos = self.pos + 1
        match self.parse_term() {
          Some(rhs) => lhs = lhs - rhs
          None => return None
        }
      }
      _ => break
    }
  }
  Some(lhs)
}

///|
fn CalcParser::parse_term(self : CalcParser) -> Double? {
  let mut lhs = match self.parse_unary() {
    Some(v) => v
    None => return None
  }
  while true {
    match self.peek() {
      Some('*') => {
        self.pos = self.pos + 1
        match self.parse_unary() {
          Some(rhs) => lhs = lhs * rhs
          None => return None
        }
      }
      Some('/') => {
        self.pos = self.pos + 1
        match self.parse_unary() {
          Some(rhs) => if rhs == 0.0 { return None } else { lhs = lhs / rhs }
          None => return None
        }
      }
      _ => break
    }
  }
  Some(lhs)
}

///|
fn CalcParser::parse_unary(self : CalcParser) -> Double? {
  match self.peek() {
    Some('+') => {
      self.pos = self.pos + 1
      self.parse_unary()
    }
    Some('-') => {
      self.pos = self.pos + 1
      self.parse_unary().map(fn(v) { -v })
    }
    _ => self.parse_primary()
  }
}

///|
fn is_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_' || ch == '-'
}

///|
fn is_num_char(ch : Char) -> Bool {
  (ch >= '0' && ch <= '9') || ch == '.'
}

///|
fn CalcParser::parse_primary(self : CalcParser) -> Double? {
  match self.peek() {
    Some('(') => {
      self.pos = self.pos + 1
      let v = self.parse_expr()
      match self.peek() {
        Some(')') => {
          self.pos = self.pos + 1
          v
        }
        _ => None
      }
    }
    Some(ch) =>
      if is_num_char(ch) {
        let num_buf = StringBuilder()
        while self.pos < self.chars.length() &&
              is_num_char(self.chars[self.pos]) {
          num_buf.write_char(self.chars[self.pos])
          self.pos = self.pos + 1
        }
        if self.pos < self.chars.length() &&
          (self.chars[self.pos] == 'e' || self.chars[self.pos] == 'E') {
          num_buf.write_char(self.chars[self.pos])
          self.pos = self.pos + 1
          if self.pos < self.chars.length() &&
            (self.chars[self.pos] == '+' || self.chars[self.pos] == '-') {
            num_buf.write_char(self.chars[self.pos])
            self.pos = self.pos + 1
          }
          while self.pos < self.chars.length() &&
                self.chars[self.pos] >= '0' &&
                self.chars[self.pos] <= '9' {
            num_buf.write_char(self.chars[self.pos])
            self.pos = self.pos + 1
          }
        }
        let val = match parse_double_opt_c(num_buf.to_string()) {
          Some(v) => v
          None => return None
        }
        if self.pos < self.chars.length() && self.chars[self.pos] == '%' {
          self.pos = self.pos + 1
          return Some(val / 100.0 * self.pct_scale)
        }
        let unit_buf = StringBuilder()
        while self.pos < self.chars.length() &&
              is_ident_char(self.chars[self.pos]) {
          unit_buf.write_char(self.chars[self.pos])
          self.pos = self.pos + 1
        }
        match unit_buf.to_string() {
          "" | "deg" => Some(val)
          "rad" => Some(val * 180.0 / @math.PI)
          "turn" => Some(val * 360.0)
          "grad" => Some(val * 0.9)
          _ => None
        }
      } else if is_ident_char(ch) {
        let id_buf = StringBuilder()
        while self.pos < self.chars.length() &&
              is_ident_char(self.chars[self.pos]) {
          id_buf.write_char(self.chars[self.pos])
          self.pos = self.pos + 1
        }
        let name = id_buf.to_string()
        if name == "calc" {
          match self.peek() {
            Some('(') => {
              self.pos = self.pos + 1
              let v = self.parse_expr()
              match self.peek() {
                Some(')') => {
                  self.pos = self.pos + 1
                  v
                }
                _ => None
              }
            }
            _ => None
          }
        } else if name == "none" {
          Some(0.0)
        } else if name == "pi" {
          Some(@math.PI)
        } else {
          self.env.get(name)
        }
      } else {
        None
      }
    None => None
  }
}

///|
fn eval_channel_expr(
  tok : String,
  env : Map[String, Double],
  pct_scale : Double,
) -> Double? {
  let t = tok.trim().to_owned()
  if t == "none" {
    return Some(0.0)
  }
  let p : CalcParser = { chars: t.to_array(), pos: 0, env, pct_scale, }
  let val = p.parse_expr()
  p.skip_ws()
  if p.pos != p.chars.length() {
    return None
  }
  val
}

///|
/// Split `[origin, c0, c1, c2, optional_alpha]` from `from <origin> c0 c1 c2 [/ alpha]`.
fn split_relative_args(
  inner : String,
) -> (String, String, String, String, String?)? {
  let toks = split_top_level_tokens(inner)
  if toks.length() < 5 || toks[0] != "from" {
    return None
  }
  let origin = toks[1]
  if toks.length() == 5 {
    return Some((origin, toks[2], toks[3], toks[4], None))
  }
  if toks.length() == 7 && toks[5] == "/" {
    return Some((origin, toks[2], toks[3], toks[4], Some(toks[6])))
  }
  None
}

///|
/// Parse CSS Color 5 Relative Color Syntax into a `WideColor`.
fn parse_relative_color(lower : String) -> WideColor? {
  let (fn_name, inner) = match lower.find("(") {
    Some(idx) =>
      match lower.strip_suffix(")") {
        Some(rest) => {
          let name = lower.clamped_view(end=idx).to_owned()
          let body = rest.to_owned().clamped_view(start=idx + 1).to_owned()
          (name, body)
        }
        None => return None
      }
    None => return None
  }
  let trimmed_body = inner.trim().to_owned()
  if !trimmed_body.has_prefix("from ") && !trimmed_body.has_prefix("from\t") {
    return None
  }
  if fn_name == "color" {
    let toks = split_top_level_tokens(trimmed_body)
    if toks.length() != 6 && !(toks.length() == 8 && toks[6] == "/") {
      return None
    }
    let origin = match WideColor::parse(toks[1]) {
      Some(w) => w
      None => return None
    }
    let space : ColorSpace = match toks[2] {
      "srgb" => Srgb
      "srgb-linear" => LinearSrgb
      "display-p3" => DisplayP3
      "display-p3-linear" => LinearDisplayP3
      "a98-rgb" => A98Rgb
      "prophoto-rgb" => ProPhotoRgb
      "rec2020" => Rec2020
      "xyz" | "xyz-d65" => XyzD65
      "xyz-d50" => XyzD50
      _ => return None
    }
    let src = origin.to_space(space)
    let env : Map[String, Double] = Map([])
    match space {
      XyzD65 | XyzD50 => {
        env["x"] = src.c0
        env["y"] = src.c1
        env["z"] = src.c2
      }
      _ => {
        env["r"] = src.c0
        env["g"] = src.c1
        env["b"] = src.c2
      }
    }
    env["alpha"] = src.alpha
    let c0 = match eval_channel_expr(toks[3], env, 1.0) {
      Some(v) => v
      None => return None
    }
    let c1 = match eval_channel_expr(toks[4], env, 1.0) {
      Some(v) => v
      None => return None
    }
    let c2 = match eval_channel_expr(toks[5], env, 1.0) {
      Some(v) => v
      None => return None
    }
    let alpha = if toks.length() == 8 {
      match eval_channel_expr(toks[7], env, 1.0) {
        Some(v) => clamp01(v)
        None => return None
      }
    } else {
      src.alpha
    }
    return Some(WideColor::new(space, c0, c1, c2, alpha~))
  }
  let (origin_str, p0, p1, p2, pa_opt) = match
    split_relative_args(trimmed_body) {
    Some(v) => v
    None => return None
  }
  let origin = match WideColor::parse(origin_str) {
    Some(w) => w
    None => return None
  }
  let eval_alpha = fn(env : Map[String, Double], fallback : Double) -> Double? {
    match pa_opt {
      Some(tok) => eval_channel_expr(tok, env, 1.0).map(clamp01)
      None => Some(fallback)
    }
  }
  match fn_name {
    "rgb" | "rgba" => {
      let s = origin.to_space(Srgb)
      let env : Map[String, Double] = Map([])
      env["r"] = s.c0 * 255.0
      env["g"] = s.c1 * 255.0
      env["b"] = s.c2 * 255.0
      env["alpha"] = s.alpha
      match
        (
          eval_channel_expr(p0, env, 255.0),
          eval_channel_expr(p1, env, 255.0),
          eval_channel_expr(p2, env, 255.0),
          eval_alpha(env, s.alpha),
        ) {
        (Some(r), Some(g), Some(b), Some(alpha)) =>
          Some(WideColor::new(Srgb, r / 255.0, g / 255.0, b / 255.0, alpha~))
        _ => None
      }
    }
    "hsl" | "hsla" => {
      let h0 = origin.to_rgba_clipped().to_hsl()
      let env : Map[String, Double] = Map([])
      env["h"] = h0.h
      env["s"] = h0.s
      env["l"] = h0.l
      env["alpha"] = h0.a
      match
        (
          eval_channel_expr(p0, env, 360.0),
          eval_channel_expr(p1, env, 100.0),
          eval_channel_expr(p2, env, 100.0),
          eval_alpha(env, h0.a),
        ) {
        (Some(h), Some(s), Some(l), Some(alpha)) =>
          Some(WideColor::from_rgba(hsl_to_rgba({ h, s, l, a: alpha, })))
        _ => None
      }
    }
    "hwb" => {
      let h0 = origin.to_rgba_clipped().to_hwb()
      let env : Map[String, Double] = Map([])
      env["h"] = h0.h
      env["w"] = h0.w
      env["b"] = h0.b
      env["alpha"] = h0.a
      match
        (
          eval_channel_expr(p0, env, 360.0),
          eval_channel_expr(p1, env, 100.0),
          eval_channel_expr(p2, env, 100.0),
          eval_alpha(env, h0.a),
        ) {
        (Some(h), Some(w), Some(b), Some(alpha)) =>
          Some(WideColor::from_rgba(hwb_to_rgba({ h, w, b, a: alpha, })))
        _ => None
      }
    }
    "oklch" => {
      let ok = origin.to_oklch()
      let env : Map[String, Double] = Map([])
      env["l"] = ok.l / 100.0
      env["c"] = ok.c
      env["h"] = ok.h
      env["alpha"] = ok.a
      match
        (
          eval_channel_expr(p0, env, 1.0),
          eval_channel_expr(p1, env, 0.4),
          eval_channel_expr(p2, env, 360.0),
          eval_alpha(env, ok.a),
        ) {
        (Some(l), Some(c), Some(h), Some(alpha)) =>
          Some(
            WideColor::from_oklch(
              { l: l * 100.0, c, h, a: alpha, },
              target=ExtendedSrgb,
            ),
          )
        _ => None
      }
    }
    "oklab" => {
      let ok = origin.to_oklab()
      let env : Map[String, Double] = Map([])
      env["l"] = ok.l
      env["a"] = ok.a
      env["b"] = ok.b
      env["alpha"] = ok.alpha
      match
        (
          eval_channel_expr(p0, env, 1.0),
          eval_channel_expr(p1, env, 0.4),
          eval_channel_expr(p2, env, 0.4),
          eval_alpha(env, ok.alpha),
        ) {
        (Some(l), Some(a), Some(b), Some(alpha)) =>
          Some(WideColor::from_oklab({ l, a, b, alpha, }, target=ExtendedSrgb))
        _ => None
      }
    }
    "lab" => {
      let l0 = origin.to_rgba_clipped().to_lab()
      let env : Map[String, Double] = Map([])
      env["l"] = l0.l
      env["a"] = l0.a
      env["b"] = l0.b
      env["alpha"] = l0.alpha
      match
        (
          eval_channel_expr(p0, env, 100.0),
          eval_channel_expr(p1, env, 125.0),
          eval_channel_expr(p2, env, 125.0),
          eval_alpha(env, l0.alpha),
        ) {
        (Some(l), Some(a), Some(b), Some(alpha)) =>
          Some(cielab_to_wide(l, a, b, alpha))
        _ => None
      }
    }
    "lch" => {
      let l0 = origin.to_rgba_clipped().to_lch()
      let env : Map[String, Double] = Map([])
      env["l"] = l0.l
      env["c"] = l0.c
      env["h"] = l0.h
      env["alpha"] = l0.alpha
      match
        (
          eval_channel_expr(p0, env, 100.0),
          eval_channel_expr(p1, env, 150.0),
          eval_channel_expr(p2, env, 360.0),
          eval_alpha(env, l0.alpha),
        ) {
        (Some(l), Some(c), Some(h), Some(alpha)) => {
          let rad = wrap_deg(h) * @math.PI / 180.0
          Some(cielab_to_wide(l, c * @math.cos(rad), c * @math.sin(rad), alpha))
        }
        _ => None
      }
    }
    _ => None
  }
}

///|
/// Parse CSS Color 5 `light-dark(<light-color>, <dark-color>)` and resolve by `is_dark`.
pub fn parse_light_dark(s : StringView, is_dark~ : Bool = false) -> WideColor? {
  let t = s.to_owned().trim().to_owned().to_lower()
  let inner = match t.strip_prefix("light-dark(") {
    Some(r) =>
      match r.strip_suffix(")") {
        Some(x) => x.to_owned()
        None => return None
      }
    None => return None
  }
  let args = split_top_level_commas(inner)
  if args.length() != 2 {
    return None
  }
  if is_dark {
    WideColor::parse(args[1])
  } else {
    WideColor::parse(args[0])
  }
}
