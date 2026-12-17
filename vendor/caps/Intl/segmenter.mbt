///|
/// Pure-MoonBit UAX #29 Segmenter fallback (`Grapheme`, `Word`, `Sentence`)
/// producing UTF-16 code-unit offsets and `is_word_like` flags matching App's
/// `Segmenter` ABI without `libicucore` (`ubrk_*`).

///|
pub(all) struct UnicodeSegmenterFallback {
  _pad : Int32
}

///|
pub fn UnicodeSegmenterFallback::new() -> UnicodeSegmenterFallback {
  { _pad: 0, }
}

///|
priv struct CodePointSpan {
  cp : Int32
  ch : Char
  u16_start : Int32
  u16_end : Int32
}

///|
fn decode_codepoints(text : String) -> Array[CodePointSpan] {
  let out : Array[CodePointSpan] = []
  let mut pos = 0
  for ch in text {
    let cp = ch.to_int()
    let width = if cp >= 0x10000 { 2 } else { 1 }
    out.push({ cp, ch, u16_start: pos, u16_end: pos + width, })
    pos = pos + width
  }
  out
}

///|
fn join_codepoints(
  spans : Array[CodePointSpan],
  from : Int32,
  to : Int32,
) -> String {
  let sb = StringBuilder()
  for i in from..<to {
    sb.write_char(spans[i].ch)
  }
  sb.to_string()
}

///|
fn is_zwj(cp : Int32) -> Bool {
  cp == 0x200D
}

///|
fn is_regional_indicator(cp : Int32) -> Bool {
  cp >= 0x1F1E6 && cp <= 0x1F1FF
}

///|
fn is_extend(cp : Int32) -> Bool {
  (cp >= 0x0300 && cp <= 0x036F) || // Combining Diacritical Marks
  (cp >= 0x1AB0 && cp <= 0x1AFF) ||
  (cp >= 0x1DC0 && cp <= 0x1DFF) ||
  (cp >= 0x20D0 && cp <= 0x20FF) ||
  (cp >= 0xFE00 && cp <= 0xFE0F) || // Variation Selectors
  (cp >= 0xFE20 && cp <= 0xFE2F) ||
  (cp >= 0x1F3FB && cp <= 0x1F3FF) || // Emoji skin tones
  cp == 0x20E3 // Combining Enclosing Keycap
}

///|
fn is_extended_pictographic(cp : Int32) -> Bool {
  (cp >= 0x1F300 && cp <= 0x1FAFF) ||
  (cp >= 0x2600 && cp <= 0x27BF) ||
  cp == 0x231A ||
  cp == 0x231B ||
  cp == 0x23E9 ||
  cp == 0x23F0 ||
  cp == 0x23F3
}

///|
fn is_hangul_l(cp : Int32) -> Bool {
  cp >= 0x1100 && cp <= 0x115F
}

///|
fn is_hangul_v(cp : Int32) -> Bool {
  cp >= 0x1160 && cp <= 0x11A7
}

///|
fn is_hangul_t(cp : Int32) -> Bool {
  cp >= 0x11A8 && cp <= 0x11FF
}

///|
fn is_hangul_lv(cp : Int32) -> Bool {
  cp >= 0xAC00 && cp <= 0xD7A3 && (cp - 0xAC00) % 28 == 0
}

///|
fn is_hangul_lvt(cp : Int32) -> Bool {
  cp >= 0xAC00 && cp <= 0xD7A3 && (cp - 0xAC00) % 28 != 0
}

///|
fn is_control(cp : Int32) -> Bool {
  cp == 0x000D ||
  cp == 0x000A ||
  (cp >= 0x0000 && cp <= 0x001F) ||
  (cp >= 0x007F && cp <= 0x009F)
}

///|
fn grapheme_segments(spans : Array[CodePointSpan]) -> Array[SegmentBoundary] {
  let n = spans.length()
  if n == 0 {
    return []
  }
  let out : Array[SegmentBoundary] = []
  let mut start = 0
  let mut ri_run = if is_regional_indicator(spans[0].cp) { 1 } else { 0 }
  let mut saw_extpic_before_zwj = is_extended_pictographic(spans[0].cp)
  let mut i = 1
  while i < n {
    let prev = spans[i - 1].cp
    let curr = spans[i].cp
    let mut keep = false
    // GB3: CR x LF
    if prev == 0x000D && curr == 0x000A {
      keep = true
    } else if is_control(prev) || is_control(curr) {
      // GB4 / GB5: break around controls/CR/LF
      keep = false
    } else if (
        is_hangul_l(prev) &&
        (
          is_hangul_l(curr) ||
          is_hangul_v(curr) ||
          is_hangul_lv(curr) ||
          is_hangul_lvt(curr)
        )
      ) ||
      (
        (is_hangul_lv(prev) || is_hangul_v(prev)) &&
        (is_hangul_v(curr) || is_hangul_t(curr))
      ) ||
      ((is_hangul_lvt(prev) || is_hangul_t(prev)) && is_hangul_t(curr)) {
      // GB6, GB7, GB8: Hangul syllable composition
      keep = true
    } else if is_extend(curr) || is_zwj(curr) {
      // GB9: x (Extend | ZWJ)
      keep = true
    } else if is_zwj(prev) &&
      saw_extpic_before_zwj &&
      is_extended_pictographic(curr) {
      // GB11: ExtPic Extend* ZWJ x ExtPic
      keep = true
    } else if is_regional_indicator(prev) &&
      is_regional_indicator(curr) &&
      ri_run % 2 == 1 {
      // GB12 / GB13: odd RI pairs stay together
      keep = true
    }

    if !keep {
      out.push({
        start_utf16: spans[start].u16_start,
        end_utf16: spans[i - 1].u16_end,
        segment: join_codepoints(spans, start, i),
        is_word_like: false,
      })
      start = i
      ri_run = if is_regional_indicator(curr) { 1 } else { 0 }
      saw_extpic_before_zwj = is_extended_pictographic(curr)
    } else {
      if is_regional_indicator(curr) {
        ri_run = ri_run + 1
      } else {
        ri_run = 0
      }
      if is_extended_pictographic(curr) {
        saw_extpic_before_zwj = true
      } else if !is_extend(curr) && !is_zwj(curr) {
        saw_extpic_before_zwj = false
      }
    }
    i = i + 1
  }
  out.push({
    start_utf16: spans[start].u16_start,
    end_utf16: spans[n - 1].u16_end,
    segment: join_codepoints(spans, start, n),
    is_word_like: false,
  })
  out
}

///|
#derive(Eq)
priv enum WordClass {
  WNewline
  WSpace
  WALetter
  WNumeric
  WKanaOrIdeo
  WMidLetter
  WMidNum
  WMidNumLet
  WRI
  WOther
}

///|
fn classify_word_cp(cp : Int32) -> WordClass {
  if cp == 0x000D || cp == 0x000A {
    return WNewline
  }
  if cp == 0x0020 || cp == 0x0009 || cp == 0x00A0 || cp == 0x3000 {
    return WSpace
  }
  if cp >= '0'.to_int() && cp <= '9'.to_int() {
    return WNumeric
  }
  if (cp >= 'a'.to_int() && cp <= 'z'.to_int()) ||
    (cp >= 'A'.to_int() && cp <= 'Z'.to_int()) ||
    (cp >= 0x00C0 && cp <= 0x024F) ||
    cp == '_'.to_int() {
    return WALetter
  }
  if (cp >= 0x3040 && cp <= 0x30FF) ||
    (cp >= 0x4E00 && cp <= 0x9FFF) ||
    (cp >= 0xAC00 && cp <= 0xD7AF) {
    return WKanaOrIdeo
  }
  if cp == '\''.to_int() || cp == 0x2019 || cp == '.'.to_int() {
    return WMidNumLet
  }
  if cp == ':'.to_int() {
    return WMidLetter
  }
  if cp == ','.to_int() {
    return WMidNum
  }
  if is_regional_indicator(cp) {
    return WRI
  }
  WOther
}

///|
fn is_word_like_class(c : WordClass) -> Bool {
  c == WALetter || c == WNumeric || c == WKanaOrIdeo
}

///|
fn word_segments(spans : Array[CodePointSpan]) -> Array[SegmentBoundary] {
  let n = spans.length()
  if n == 0 {
    return []
  }
  let cls : Array[WordClass] = []
  for s in spans {
    cls.push(classify_word_cp(s.cp))
  }
  let out : Array[SegmentBoundary] = []
  let mut start = 0
  let mut ri_run = if cls[0] == WRI { 1 } else { 0 }
  let mut i = 1
  while i < n {
    let prev = cls[i - 1]
    let curr = cls[i]
    let mut keep = false
    if spans[i - 1].cp == 0x000D && spans[i].cp == 0x000A {
      keep = true
    } else if prev == WSpace && curr == WSpace {
      // WB3d: WSegSpace x WSegSpace
      keep = true
    } else if prev == WALetter && curr == WALetter {
      keep = true
    } else if prev == WNumeric && curr == WNumeric {
      keep = true
    } else if (prev == WALetter && curr == WNumeric) ||
      (prev == WNumeric && curr == WALetter) {
      // WB8/WB9/WB10
      keep = true
    } else if i + 1 < n &&
      prev == WALetter &&
      (curr == WMidLetter || curr == WMidNumLet) &&
      cls[i + 1] == WALetter {
      // WB6/WB7: ALetter (MidLetter | MidNumLet) ALetter (e.g. "don't")
      keep = true
    } else if i >= 2 &&
      (prev == WMidLetter || prev == WMidNumLet) &&
      cls[i - 2] == WALetter &&
      curr == WALetter {
      keep = true
    } else if i + 1 < n &&
      prev == WNumeric &&
      (curr == WMidNum || curr == WMidNumLet) &&
      cls[i + 1] == WNumeric {
      // WB11/WB12: Numeric (MidNum | MidNumLet) Numeric (e.g. "3.14", "1,000")
      keep = true
    } else if i >= 2 &&
      (prev == WMidNum || prev == WMidNumLet) &&
      cls[i - 2] == WNumeric &&
      curr == WNumeric {
      keep = true
    } else if prev == WRI && curr == WRI && ri_run % 2 == 1 {
      keep = true
    } else if is_extend(spans[i].cp) || is_zwj(spans[i].cp) {
      keep = true
    }

    if !keep {
      let mut word_like = false
      for k in start..<i {
        if is_word_like_class(cls[k]) {
          word_like = true
          break
        }
      }
      out.push({
        start_utf16: spans[start].u16_start,
        end_utf16: spans[i - 1].u16_end,
        segment: join_codepoints(spans, start, i),
        is_word_like: word_like,
      })
      start = i
      ri_run = if curr == WRI { 1 } else { 0 }
    } else if curr == WRI {
      ri_run = ri_run + 1
    } else {
      ri_run = 0
    }
    i = i + 1
  }
  let mut word_like = false
  for k in start..<n {
    if is_word_like_class(cls[k]) {
      word_like = true
      break
    }
  }
  out.push({
    start_utf16: spans[start].u16_start,
    end_utf16: spans[n - 1].u16_end,
    segment: join_codepoints(spans, start, n),
    is_word_like: word_like,
  })
  out
}

///|
fn is_sterm(cp : Int32) -> Bool {
  cp == '!'.to_int() ||
  cp == '?'.to_int() ||
  cp == 0x3002 || // '。'
  cp == 0xFF01 || // '！'
  cp == 0xFF1F // '？'
}

///|
fn is_aterm(cp : Int32) -> Bool {
  cp == '.'.to_int()
}

///|
fn is_close_quote(cp : Int32) -> Bool {
  cp == '"'.to_int() ||
  cp == '\''.to_int() ||
  cp == ')'.to_int() ||
  cp == ']'.to_int() ||
  cp == 0x201D ||
  cp == 0x300D
}

///|
fn is_sent_space(cp : Int32) -> Bool {
  cp == ' '.to_int() || cp == '\t'.to_int() || cp == 0x3000
}

///|
fn is_para_sep(cp : Int32) -> Bool {
  cp == 0x000A || cp == 0x000D
}

///|
fn sentence_segments(spans : Array[CodePointSpan]) -> Array[SegmentBoundary] {
  let n = spans.length()
  if n == 0 {
    return []
  }
  let out : Array[SegmentBoundary] = []
  let mut start = 0
  let mut i = 0
  while i < n {
    let cp = spans[i].cp
    if is_para_sep(cp) {
      if cp == 0x000D && i + 1 < n && spans[i + 1].cp == 0x000A {
        i = i + 1
      }
      out.push({
        start_utf16: spans[start].u16_start,
        end_utf16: spans[i].u16_end,
        segment: join_codepoints(spans, start, i + 1),
        is_word_like: false,
      })
      start = i + 1
    } else if is_sterm(cp) || is_aterm(cp) {
      // Avoid breaking inside decimals like 3.14
      if is_aterm(cp) &&
        i + 1 < n &&
        spans[i + 1].cp >= '0'.to_int() &&
        spans[i + 1].cp <= '9'.to_int() {
        i = i + 1
        continue
      }
      let mut j = i + 1
      while j < n && is_close_quote(spans[j].cp) {
        j = j + 1
      }
      while j < n && is_sent_space(spans[j].cp) {
        j = j + 1
      }
      // If sentence ended with '.' and next token starts lowercase, keep together (e.g. "e.g. foo")
      let next_lower = j < n &&
        spans[j].cp >= 'a'.to_int() &&
        spans[j].cp <= 'z'.to_int()
      if is_aterm(cp) && next_lower {
        i = j
        continue
      }
      if j < n && is_para_sep(spans[j].cp) {
        if spans[j].cp == 0x000D && j + 1 < n && spans[j + 1].cp == 0x000A {
          j = j + 2
        } else {
          j = j + 1
        }
      }
      out.push({
        start_utf16: spans[start].u16_start,
        end_utf16: spans[j - 1].u16_end,
        segment: join_codepoints(spans, start, j),
        is_word_like: false,
      })
      start = j
      i = j
      continue
    }
    i = i + 1
  }
  if start < n {
    out.push({
      start_utf16: spans[start].u16_start,
      end_utf16: spans[n - 1].u16_end,
      segment: join_codepoints(spans, start, n),
      is_word_like: false,
    })
  }
  out
}

///|
pub impl SegmenterDriver for UnicodeSegmenterFallback with fn boundaries(
  _,
  granularity,
  locale,
  text,
) {
  let _ = locale
  let spans = decode_codepoints(text)
  match granularity {
    Grapheme => grapheme_segments(spans)
    Word => word_segments(spans)
    Sentence => sentence_segments(spans)
  }
}

///|
pub extend UnicodeSegmenterFallback with SegmenterDriver::{boundaries}
