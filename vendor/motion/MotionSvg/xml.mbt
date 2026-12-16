///|
priv struct Element {
  name : String
  attrs : Map[String, String]
  children : Array[Element]
}

///|
priv suberror XmlError {
  Bad(String)
}

///|
priv struct Reader {
  src : String
  len : Int32
  mut pos : Int32
}

///|
#inline
fn Reader::done(self : Reader) -> Bool {
  self.pos >= self.len
}

///|
fn Reader::starts(self : Reader, lit : String) -> Bool {
  let n = lit.length()
  if self.pos + n > self.len {
    return false
  }
  for i in 0..<n {
    if self.src.unsafe_get(self.pos + i) != lit.unsafe_get(i) {
      return false
    }
  }
  true
}

///|
/// Moves past the next occurrence of `lit`.
fn Reader::skip_past(self : Reader, lit : String) -> Unit raise XmlError {
  while !self.done() {
    if self.starts(lit) {
      self.pos += lit.length()
      return
    }
    self.pos += 1
  }
  raise Bad("unterminated markup, expected \{lit}")
}

///|
fn Reader::skip_space(self : Reader) -> Unit {
  while !self.done() && is_space_u16(self.src.unsafe_get(self.pos).to_int()) {
    self.pos += 1
  }
}

///|
fn Reader::name(self : Reader) -> String {
  let start = self.pos
  while !self.done() {
    let cu = self.src.unsafe_get(self.pos).to_int()
    if is_space_u16(cu) || cu == 61 || cu == 62 || cu == 47 || cu == 60 {
      break
    }
    self.pos += 1
  }
  self.src[start:self.pos].to_owned()
}

///|
fn decode_entities(s : String) -> String {
  if !s.contains("&") {
    return s
  }
  s
  .replace(old="&lt;", new="<")
  .replace(old="&gt;", new=">")
  .replace(old="&quot;", new="\"")
  .replace(old="&apos;", new="'")
  .replace(old="&amp;", new="&")
}

///|
fn Reader::element(self : Reader) -> Element raise XmlError {
  self.pos += 1
  let raw = self.name()
  let name = match raw.strip_prefix("svg:") {
    Some(rest) => rest.to_owned()
    None => raw
  }
  let attrs : Map[String, String] = Map([])
  let children = []
  while true {
    self.skip_space()
    if self.done() {
      raise Bad("unterminated tag <\{name}>")
    }
    if self.starts("/>") {
      self.pos += 2
      return { name, attrs, children, }
    }
    if self.starts(">") {
      self.pos += 1
      break
    }
    let key = self.name()
    if key.is_empty() {
      raise Bad("bad attribute in <\{name}>")
    }
    self.skip_space()
    if self.starts("=") {
      self.pos += 1
      self.skip_space()
      if self.done() {
        raise Bad("unterminated tag <\{name}>")
      }
      let quote = self.src.unsafe_get(self.pos).to_int()
      if quote != 34 && quote != 39 {
        raise Bad("unquoted attribute \{key} in <\{name}>")
      }
      self.pos += 1
      let start = self.pos
      while !self.done() && self.src.unsafe_get(self.pos).to_int() != quote {
        self.pos += 1
      }
      if self.done() {
        raise Bad("unterminated attribute \{key} in <\{name}>")
      }
      attrs[key] = decode_entities(self.src[start:self.pos].to_owned())
      self.pos += 1
    } else {
      attrs[key] = ""
    }
  }
  while true {
    while !self.done() && self.src.unsafe_get(self.pos).to_int() != 60 {
      self.pos += 1
    }
    if self.done() {
      raise Bad("missing </\{name}>")
    }
    if self.starts("<!--") {
      self.skip_past("-->")
    } else if self.starts("<![CDATA[") {
      self.skip_past("]]>")
    } else if self.starts("<?") {
      self.skip_past("?>")
    } else if self.starts("</") {
      self.skip_past(">")
      return { name, attrs, children, }
    } else if self.starts("<!") {
      self.skip_past(">")
    } else {
      children.push(self.element())
    }
  }
  abort("unreachable")
}

///|
/// The root element of an XML document; prologs, comments and doctypes are
/// skipped.
fn parse_xml(source : String) -> Element raise XmlError {
  let r : Reader = { src: source, len: source.length(), pos: 0, }
  while !r.done() {
    if r.starts("<!--") {
      r.skip_past("-->")
    } else if r.starts("<?") {
      r.skip_past("?>")
    } else if r.starts("<!") {
      // A doctype may hold an internal subset in brackets.
      let mut depth = 0
      while !r.done() {
        let cu = r.src.unsafe_get(r.pos).to_int()
        r.pos += 1
        if cu == 91 {
          depth += 1
        } else if cu == 93 {
          depth -= 1
        } else if cu == 62 && depth <= 0 {
          break
        }
      }
    } else if r.starts("<") {
      return r.element()
    } else {
      r.pos += 1
    }
  }
  raise Bad("no root element")
}
