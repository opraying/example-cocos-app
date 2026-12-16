///|
/// Pure MoonBit Unicode width-class intrinsic text box estimator & prewarm policy (`native+js`).

///|
/// Broad advance-width classes calibrated across proportional Latin, CJK, and
/// supplementary emoji runs.
#derive(Eq, Debug)
pub(all) enum UnicodeWidthClass {
  ZeroWidth
  Space
  NarrowAscii
  NormalAscii
  WideAscii
  CjkFullwidth
  EmojiSupplementary
}

///|
/// Classifies a Unicode scalar value into an intrinsic width bucket.
pub fn classify_codepoint(c : Char) -> UnicodeWidthClass {
  let cp = c.to_int()
  if cp == 0x20 || cp == 0x09 || cp == 0x00A0 {
    return Space
  }
  if cp < 0x20 ||
    cp == 0x00AD ||
    (cp >= 0x0300 && cp <= 0x036F) ||
    (cp >= 0x1AB0 && cp <= 0x1AFF) ||
    (cp >= 0x1DC0 && cp <= 0x1DFF) ||
    (cp >= 0x200B && cp <= 0x200F) ||
    (cp >= 0x202A && cp <= 0x202E) ||
    (cp >= 0x2060 && cp <= 0x206F) ||
    (cp >= 0x20D0 && cp <= 0x20FF) ||
    (cp >= 0xFE00 && cp <= 0xFE0F) ||
    (cp >= 0xFE20 && cp <= 0xFE2F) ||
    (cp >= 0x1F3FB && cp <= 0x1F3FF) {
    return ZeroWidth
  }
  if (cp >= 0x2E80 && cp <= 0x9FFF) ||
    (cp >= 0xAC00 && cp <= 0xD7AF) ||
    (cp >= 0xF900 && cp <= 0xFAFF) ||
    (cp >= 0xFE30 && cp <= 0xFE6F) ||
    (cp >= 0xFF00 && cp <= 0xFFEF) ||
    (cp >= 0x20000 && cp <= 0x2FA1F) {
    return CjkFullwidth
  }
  if cp > 0xFFFF ||
    (cp >= 0x231A && cp <= 0x23FA) ||
    (cp >= 0x2600 && cp <= 0x27BF) ||
    (cp >= 0x2B50 && cp <= 0x2B55) {
    return EmojiSupplementary
  }
  match c {
    'i'
    | 'l'
    | 'I'
    | 'j'
    | 't'
    | 'f'
    | 'r'
    | '!'
    | '.'
    | ','
    | ':'
    | ';'
    | '|'
    | '\''
    | '`'
    | '('
    | ')'
    | '['
    | ']'
    | '1' => NarrowAscii
    'm' | 'w' | 'M' | 'W' | '@' | '%' | '#' | '&' => WideAscii
    _ => NormalAscii
  }
}

///|
/// Estimates horizontal advance width (px) for a single codepoint at
/// `font_size` and `font_weight`.
pub fn estimate_char_advance(
  c : Char,
  font_size : Double,
  font_weight : Int32,
) -> Double {
  if font_size <= 0.0 {
    return 0.0
  }
  let cls = classify_codepoint(c)
  let base_em = match cls {
    ZeroWidth => 0.0
    Space => 0.28
    NarrowAscii => 0.34
    NormalAscii => 0.56
    WideAscii => 0.82
    CjkFullwidth => 1.00
    EmojiSupplementary => 1.15
  }
  let weight_scale = match cls {
    ZeroWidth | CjkFullwidth | EmojiSupplementary => 1.0
    _ =>
      if font_weight >= 700 {
        1.06
      } else if font_weight >= 600 {
        1.03
      } else if font_weight <= 300 {
        0.96
      } else {
        1.0
      }
  }
  font_size * base_em * weight_scale
}

///|
fn is_breakable_symbol_cluster(cls : UnicodeWidthClass) -> Bool {
  cls == CjkFullwidth || cls == EmojiSupplementary
}

///|
/// Computes an intrinsic `(width, height)` estimate supporting ASCII
/// proportional widths, CJK fullwidth ideographs/Hangul, supplementary Emoji
/// & ZWJ clusters, explicit newlines, bold scaling, `max_w` wrapping, and
/// `max_lines` clamping.
pub fn estimate_text_box(
  text : String,
  font_size : Double,
  font_weight : Int32,
  max_w : Double,
  line_height : Double,
  max_lines : Int32,
) -> (Double, Double) {
  if text == "" || font_size <= 0.0 {
    return (0.0, 0.0)
  }
  let lh = if line_height > 0.0 { line_height } else { font_size * 1.2 }
  let wrap = max_w > 0.0 && !max_w.is_nan() && !max_w.is_inf()
  let eps = 0.0001
  let mut line_count = 1
  let mut line_w = 0.0
  let mut max_line_w = 0.0
  let mut word_w = 0.0
  let mut pending_space_w = 0.0
  let mut zwj_active = false
  let mut prev_was_cr = false

  for c in text {
    let cp = c.to_int()
    if c == '\r' {
      if word_w > 0.0 {
        let prefix = if line_w > 0.0 { pending_space_w } else { 0.0 }
        if wrap && line_w > 0.0 && line_w + prefix + word_w > max_w + eps {
          if line_w > max_line_w {
            max_line_w = line_w
          }
          line_count += 1
          line_w = word_w
        } else {
          line_w += prefix + word_w
        }
        pending_space_w = 0.0
        word_w = 0.0
      }
      if line_w > max_line_w {
        max_line_w = line_w
      }
      line_count += 1
      line_w = 0.0
      pending_space_w = 0.0
      zwj_active = false
      prev_was_cr = true
      continue
    }
    if c == '\n' {
      if prev_was_cr {
        prev_was_cr = false
        continue
      }
      if word_w > 0.0 {
        let prefix = if line_w > 0.0 { pending_space_w } else { 0.0 }
        if wrap && line_w > 0.0 && line_w + prefix + word_w > max_w + eps {
          if line_w > max_line_w {
            max_line_w = line_w
          }
          line_count += 1
          line_w = word_w
        } else {
          line_w += prefix + word_w
        }
        pending_space_w = 0.0
        word_w = 0.0
      }
      if line_w > max_line_w {
        max_line_w = line_w
      }
      line_count += 1
      line_w = 0.0
      pending_space_w = 0.0
      zwj_active = false
      continue
    }
    prev_was_cr = false
    if cp == 0x200D {
      zwj_active = true
      continue
    }
    let cls = classify_codepoint(c)
    if cls == ZeroWidth {
      continue
    }
    if zwj_active {
      zwj_active = false
      if cls == EmojiSupplementary {
        continue
      }
    }
    let adv = estimate_char_advance(c, font_size, font_weight)
    if cls == Space {
      if word_w > 0.0 {
        let prefix = if line_w > 0.0 { pending_space_w } else { 0.0 }
        if wrap && line_w > 0.0 && line_w + prefix + word_w > max_w + eps {
          if line_w > max_line_w {
            max_line_w = line_w
          }
          line_count += 1
          line_w = word_w
        } else {
          line_w += prefix + word_w
        }
        pending_space_w = 0.0
        word_w = 0.0
      }
      if line_w > 0.0 {
        pending_space_w += adv
      }
    } else if is_breakable_symbol_cluster(cls) {
      if word_w > 0.0 {
        let prefix = if line_w > 0.0 { pending_space_w } else { 0.0 }
        if wrap && line_w > 0.0 && line_w + prefix + word_w > max_w + eps {
          if line_w > max_line_w {
            max_line_w = line_w
          }
          line_count += 1
          line_w = word_w
        } else {
          line_w += prefix + word_w
        }
        pending_space_w = 0.0
        word_w = 0.0
      }
      let prefix = if line_w > 0.0 { pending_space_w } else { 0.0 }
      if wrap && line_w > 0.0 && line_w + prefix + adv > max_w + eps {
        if line_w > max_line_w {
          max_line_w = line_w
        }
        line_count += 1
        line_w = adv
        pending_space_w = 0.0
      } else {
        line_w += prefix + adv
        pending_space_w = 0.0
      }
    } else if wrap &&
      word_w > 0.0 &&
      line_w == 0.0 &&
      word_w + adv > max_w + eps {
      if word_w > max_line_w {
        max_line_w = word_w
      }
      line_count += 1
      word_w = adv
    } else {
      word_w += adv
    }
  }
  if word_w > 0.0 {
    let prefix = if line_w > 0.0 { pending_space_w } else { 0.0 }
    if wrap && line_w > 0.0 && line_w + prefix + word_w > max_w + eps {
      if line_w > max_line_w {
        max_line_w = line_w
      }
      line_count += 1
      line_w = word_w
    } else {
      line_w += prefix + word_w
    }
  }
  if line_w > max_line_w {
    max_line_w = line_w
  }
  let clamped_lines = if max_lines > 0 && line_count > max_lines {
    max_lines
  } else {
    line_count
  }
  let final_w = if wrap && max_line_w > max_w { max_w } else { max_line_w }
  (final_w, clamped_lines.to_double() * lh)
}

///|
pub const DEFAULT_SYNC_BATCH_CAP : Int32 = 64

///|
pub const DEFAULT_SYNC_BUDGET_MS : Double = 1.5

///|
pub const DEFAULT_ASYNC_CHUNK_SIZE : Int32 = 128

///|
pub const DEFAULT_RELAYOUT_EPSILON : Double = 0.5

///|
pub const DEFAULT_EST_COST_PER_ITEM_MS : Double = 0.015

///|
pub const DEFAULT_EST_COST_PER_CHAR_MS : Double = 0.0001

///|
/// Controls Frame-1 synchronous measurement budgets, async batch chunk size,
/// and relayout diff hysteresis.
#derive(Eq, Debug)
pub(all) struct TextPrewarmPolicy {
  sync_batch_cap : Int32
  sync_budget_ms : Double
  async_chunk_size : Int32
  relayout_epsilon : Double
  est_cost_per_item_ms : Double
  est_cost_per_char_ms : Double
}

///|
/// Returns the calibrated default `TextPrewarmPolicy`.
pub fn TextPrewarmPolicy::default() -> TextPrewarmPolicy {
  {
    sync_batch_cap: DEFAULT_SYNC_BATCH_CAP,
    sync_budget_ms: DEFAULT_SYNC_BUDGET_MS,
    async_chunk_size: DEFAULT_ASYNC_CHUNK_SIZE,
    relayout_epsilon: DEFAULT_RELAYOUT_EPSILON,
    est_cost_per_item_ms: DEFAULT_EST_COST_PER_ITEM_MS,
    est_cost_per_char_ms: DEFAULT_EST_COST_PER_CHAR_MS,
  }
}

///|
/// Constructs a customized `TextPrewarmPolicy` with clean lower bounds.
pub fn TextPrewarmPolicy::new(
  sync_batch_cap~ : Int32 = DEFAULT_SYNC_BATCH_CAP,
  sync_budget_ms~ : Double = DEFAULT_SYNC_BUDGET_MS,
  async_chunk_size~ : Int32 = DEFAULT_ASYNC_CHUNK_SIZE,
  relayout_epsilon~ : Double = DEFAULT_RELAYOUT_EPSILON,
  est_cost_per_item_ms~ : Double = DEFAULT_EST_COST_PER_ITEM_MS,
  est_cost_per_char_ms~ : Double = DEFAULT_EST_COST_PER_CHAR_MS,
) -> TextPrewarmPolicy {
  {
    sync_batch_cap: if sync_batch_cap < 0 {
      0
    } else {
      sync_batch_cap
    },
    sync_budget_ms: if sync_budget_ms < 0.0 {
      0.0
    } else {
      sync_budget_ms
    },
    async_chunk_size: if async_chunk_size < 1 {
      1
    } else {
      async_chunk_size
    },
    relayout_epsilon: if relayout_epsilon < 0.0 {
      0.0
    } else {
      relayout_epsilon
    },
    est_cost_per_item_ms: if est_cost_per_item_ms < 0.0 {
      0.0
    } else {
      est_cost_per_item_ms
    },
    est_cost_per_char_ms: if est_cost_per_char_ms < 0.0 {
      0.0
    } else {
      est_cost_per_char_ms
    },
  }
}

///|
/// Estimates synchronous shaping cost in milliseconds for one text item.
pub fn TextPrewarmPolicy::estimate_item_ms(
  self : TextPrewarmPolicy,
  char_count : Int32,
) -> Double {
  let n = if char_count < 0 { 0 } else { char_count }
  self.est_cost_per_item_ms + n.to_double() * self.est_cost_per_char_ms
}
