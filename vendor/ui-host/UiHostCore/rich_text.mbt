///|
/// Styled span run inside `@UiHostCore.rich_text`.
#derive(Eq, Debug)
pub(all) struct TextRun {
  text : String
  class : String
}

///|
/// Construct a `TextRun` with optional Tailwind classes overriding the parent
/// `rich_text` paragraph style (for example `"font-mono text-xs text-foreground"`).
pub fn text_run(text : String, class~ : String = "") -> TextRun {
  { text, class, }
}

///|
/// Resolved per-run visual styling transmitted from `UiHost` to native
/// backends (`AppKit`) via `CustomProp("__rich_resolved", Str(...))`.
#derive(Eq, Debug)
pub(all) struct ResolvedRichRun {
  text : String
  font_size : Double
  font_weight : Int32
  italic : Bool
  font_family : String
  fg_r : Int32
  fg_g : Int32
  fg_b : Int32
  fg_a : Int32
  bg_r : Int32
  bg_g : Int32
  bg_b : Int32
  bg_a : Int32
  decoration : Int32
  letter_spacing : Double
  text_transform : Int32
}

///|
fn write_lp_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_string(s.length().to_string())
  buf.write_char(':')
  buf.write_string(s)
}

///|
fn read_lp_int(raw : String, start : Int32, delim : Int32) -> (Int32, Int32)? {
  let len = raw.length()
  let mut i = start
  let mut sign = 1
  if i < len && raw.unsafe_get(i) == 45 {
    sign = -1
    i += 1
  }
  let mut val = 0
  let mut digits = 0
  while i < len {
    let cu = raw.unsafe_get(i).to_int()
    if cu >= 48 && cu <= 57 {
      val = val * 10 + (cu - 48)
      digits += 1
      i += 1
    } else if cu == delim && digits > 0 {
      return Some((sign * val, i + 1))
    } else {
      return None
    }
  }
  None
}

///|
fn read_lp_str(raw : String, start : Int32) -> (String, Int32)? {
  match read_lp_int(raw, start, 58) {
    Some((n, pos)) if n >= 0 && pos + n <= raw.length() => {
      let buf = StringBuilder()
      let mut i = pos
      let end = pos + n
      while i < end {
        let cu = raw.unsafe_get(i)
        if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < end {
          let lo = raw.unsafe_get(i + 1)
          if lo >= 0xDC00 && lo <= 0xDFFF {
            let full = 0x10000 +
              ((cu.to_int() - 0xD800) << 10) +
              (lo.to_int() - 0xDC00)
            buf.write_char(full.unsafe_to_char())
            i += 2
            continue
          }
        }
        buf.write_char(cu.to_int().unsafe_to_char())
        i += 1
      }
      Some((buf.to_string(), end))
    }
    _ => None
  }
}

///|
fn read_lp_token(
  raw : String,
  start : Int32,
  delim : Int32,
) -> (String, Int32)? {
  let len = raw.length()
  let mut i = start
  let buf = StringBuilder()
  while i < len {
    let cu = raw.unsafe_get(i).to_int()
    if cu == delim {
      return Some((buf.to_string(), i + 1))
    }
    buf.write_char(cu.unsafe_to_char())
    i += 1
  }
  None
}

///|
/// Losslessly encode `TextRun` array using length-prefixed UTF-16 code-unit tokens.
pub fn encode_rich_runs(runs : ArrayView[TextRun]) -> String {
  let buf = StringBuilder()
  buf.write_string(runs.length().to_string())
  buf.write_char('\n')
  for r in runs {
    write_lp_str(buf, r.text)
    write_lp_str(buf, r.class)
  }
  buf.to_string()
}

///|
/// Decode length-prefixed `TextRun` payload emitted by `encode_rich_runs`.
pub fn decode_rich_runs(raw : String) -> Array[TextRun] {
  match read_lp_int(raw, 0, 10) {
    Some((count, pos0)) if count >= 0 => {
      let mut pos = pos0
      let out : Array[TextRun] = []
      for _ in 0..<count {
        match read_lp_str(raw, pos) {
          Some((text, p1)) =>
            match read_lp_str(raw, p1) {
              Some((cls, p2)) => {
                out.push({ text, class: cls, })
                pos = p2
              }
              None => return []
            }
          None => return []
        }
      }
      if pos == raw.length() {
        out
      } else {
        []
      }
    }
    _ => []
  }
}

///|
/// Encode resolved `ResolvedRichRun` array for native host consumption.
pub fn encode_resolved_rich_runs(runs : ArrayView[ResolvedRichRun]) -> String {
  let buf = StringBuilder()
  buf.write_string(runs.length().to_string())
  buf.write_char('\n')
  for r in runs {
    buf.write_string(r.font_size.to_string())
    buf.write_char(',')
    buf.write_string(r.font_weight.to_string())
    buf.write_char(',')
    buf.write_char(if r.italic { '1' } else { '0' })
    buf.write_char(',')
    buf.write_string(r.fg_r.to_string())
    buf.write_char(',')
    buf.write_string(r.fg_g.to_string())
    buf.write_char(',')
    buf.write_string(r.fg_b.to_string())
    buf.write_char(',')
    buf.write_string(r.fg_a.to_string())
    buf.write_char(',')
    buf.write_string(r.bg_r.to_string())
    buf.write_char(',')
    buf.write_string(r.bg_g.to_string())
    buf.write_char(',')
    buf.write_string(r.bg_b.to_string())
    buf.write_char(',')
    buf.write_string(r.bg_a.to_string())
    buf.write_char(',')
    buf.write_string(r.decoration.to_string())
    buf.write_char(',')
    buf.write_string(r.letter_spacing.to_string())
    buf.write_char(',')
    buf.write_string(r.text_transform.to_string())
    buf.write_char('|')
    write_lp_str(buf, r.font_family)
    write_lp_str(buf, r.text)
  }
  buf.to_string()
}

///|
/// Decode resolved `ResolvedRichRun` payload emitted by `encode_resolved_rich_runs`.
pub fn decode_resolved_rich_runs(raw : String) -> Array[ResolvedRichRun] {
  match read_lp_int(raw, 0, 10) {
    Some((count, pos0)) if count >= 0 => {
      let mut pos = pos0
      let out : Array[ResolvedRichRun] = []
      for _ in 0..<count {
        guard read_lp_token(raw, pos, 44) is Some((fs_s, p1)) else { return [] }
        guard parse_double_wire(fs_s[:]) is Some(font_size) else { return [] }
        guard read_lp_int(raw, p1, 44) is Some((font_weight, p2)) else {
          return []
        }
        guard read_lp_int(raw, p2, 44) is Some((it_i, p3)) else { return [] }
        guard read_lp_int(raw, p3, 44) is Some((fg_r, p4)) else { return [] }
        guard read_lp_int(raw, p4, 44) is Some((fg_g, p5)) else { return [] }
        guard read_lp_int(raw, p5, 44) is Some((fg_b, p6)) else { return [] }
        guard read_lp_int(raw, p6, 44) is Some((fg_a, p7)) else { return [] }
        guard read_lp_int(raw, p7, 44) is Some((bg_r, p8)) else { return [] }
        guard read_lp_int(raw, p8, 44) is Some((bg_g, p9)) else { return [] }
        guard read_lp_int(raw, p9, 44) is Some((bg_b, p10)) else { return [] }
        guard read_lp_int(raw, p10, 44) is Some((bg_a, p11)) else { return [] }
        guard read_lp_int(raw, p11, 44) is Some((decoration, p12)) else {
          return []
        }
        guard read_lp_token(raw, p12, 44) is Some((ls_s, p13)) else {
          return []
        }
        guard parse_double_wire(ls_s[:]) is Some(letter_spacing) else {
          return []
        }
        guard read_lp_int(raw, p13, 124) is Some((text_transform, p14)) else {
          return []
        }
        guard read_lp_str(raw, p14) is Some((font_family, p15)) else {
          return []
        }
        guard read_lp_str(raw, p15) is Some((text, p16)) else { return [] }
        out.push({
          text,
          font_size,
          font_weight,
          italic: it_i != 0,
          font_family,
          fg_r,
          fg_g,
          fg_b,
          fg_a,
          bg_r,
          bg_g,
          bg_b,
          bg_a,
          decoration,
          letter_spacing,
          text_transform,
        })
        pos = p16
      }
      if pos == raw.length() {
        out
      } else {
        []
      }
    }
    _ => []
  }
}
