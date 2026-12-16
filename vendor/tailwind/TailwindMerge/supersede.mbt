/// - **Overlay**: builder-values — Tailwind v4 conflict-group family classification and shorthand-vs-longhand superseding tables using zero-alloc `StringView` dispatch.

///|
fn find_char_cu(s : StringView, target : UInt16) -> Int32 {
  let len = s.length()
  let mut i = 0
  while i < len {
    if s.unsafe_get(i) == target {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn is_ascii_digit_cu(cu : UInt16) -> Bool {
  cu >= 48 && cu <= 57
}

///|
fn is_nonneg_num_view(s : StringView) -> Bool {
  let len = s.length()
  if len == 0 {
    return false
  }
  let mut seen_digit = false
  let mut seen_dot = false
  let mut i = 0
  while i < len {
    let cu = s.unsafe_get(i)
    if is_ascii_digit_cu(cu) {
      seen_digit = true
    } else if cu == 46 && !seen_dot {
      seen_dot = true
    } else {
      return false
    }
    i = i + 1
  }
  seen_digit
}

///|
fn find_top_level_slash_cu(s : StringView) -> Int32 {
  let len = s.length()
  let mut depth = 0
  let mut i = 0
  while i < len {
    let cu = s.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 47 && depth == 0 {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn is_length_unit_view(u : StringView) -> Bool {
  match u {
    ""
    | "px"
    | "rem"
    | "em"
    | "pt"
    | "pc"
    | "in"
    | "cm"
    | "mm"
    | "q"
    | "ch"
    | "ex"
    | "cap"
    | "ic"
    | "lh"
    | "rlh"
    | "vw"
    | "vh"
    | "vi"
    | "vb"
    | "vmin"
    | "vmax"
    | "svw"
    | "svh"
    | "svi"
    | "svb"
    | "svmin"
    | "svmax"
    | "lvw"
    | "lvh"
    | "lvi"
    | "lvb"
    | "lvmin"
    | "lvmax"
    | "dvw"
    | "dvh"
    | "dvi"
    | "dvb"
    | "dvmin"
    | "dvmax"
    | "cqw"
    | "cqh"
    | "cqi"
    | "cqb"
    | "cqmin"
    | "cqmax"
    | "%" => true
    _ => false
  }
}

///|
fn is_arbitrary_length_view(s : StringView) -> Bool {
  let len = s.length()
  if len < 3 {
    return false
  }
  if s.has_prefix("(length:") && s.unsafe_get(len - 1) == 41 {
    return true
  }
  if s.unsafe_get(0) != 91 || s.unsafe_get(len - 1) != 93 {
    return false
  }
  let inner = s.clamped_view(start=1, end=len - 1)
  if inner.has_prefix("length:") ||
    inner.has_prefix("calc(") ||
    inner.has_prefix("min(") ||
    inner.has_prefix("max(") ||
    inner.has_prefix("clamp(") {
    return true
  }
  let ilen = inner.length()
  let mut i = 0
  if i < ilen && (inner.unsafe_get(i) == 45 || inner.unsafe_get(i) == 43) {
    i = i + 1
  }
  let mut seen_digit = false
  let mut seen_dot = false
  while i < ilen {
    let cu = inner.unsafe_get(i)
    if is_ascii_digit_cu(cu) {
      seen_digit = true
      i = i + 1
    } else if cu == 46 && !seen_dot {
      seen_dot = true
      i = i + 1
    } else {
      break
    }
  }
  if !seen_digit {
    return false
  }
  is_length_unit_view(inner.clamped_view(start=i))
}

///|
fn is_text_size_base(base : StringView) -> Bool {
  match base {
    "xs"
    | "sm"
    | "base"
    | "lg"
    | "xl"
    | "2xl"
    | "3xl"
    | "4xl"
    | "5xl"
    | "6xl"
    | "7xl"
    | "8xl"
    | "9xl" => true
    _ => is_arbitrary_length_view(base)
  }
}

///|
/// Conflict family of a `text-*` body (`rest` excludes `text-`).
fn classify_text_body(rest : StringView) -> String {
  match rest {
    "left" | "center" | "right" | "start" | "end" | "justify" =>
      return "text-align"
    "wrap" | "nowrap" | "balance" | "pretty" => return "text-wrap"
    "ellipsis" | "clip" => return "truncate"
    _ => ()
  }
  let slash = find_top_level_slash_cu(rest)
  if slash >= 0 {
    let base = rest.clamped_view(end=slash)
    if is_text_size_base(base) {
      return "text-size"
    }
    return "text-color"
  }
  if is_text_size_base(rest) {
    "text-size"
  } else {
    "text-color"
  }
}

///|
/// Families a utility of `family` supersedes (shorthand-before-longhand), as
/// shared static tables so the hot merge loop allocates nothing here.
fn supersede(family : String, has_text_lh : Bool) -> ReadOnlyArray[String] {
  if has_text_lh && family == "text-size" {
    return sup_text_size_lh
  }
  match family {
    "size" => sup_size
    "p" => sup_p
    "px" => sup_px
    "py" => sup_py
    "p-safe" => sup_p_safe
    "px-safe" => sup_px_safe
    "py-safe" => sup_py_safe
    "m" => sup_m
    "mx" => sup_mx
    "my" => sup_my
    "gap" => sup_gap
    "overflow" => sup_overflow
    "inset" => sup_inset
    "inset-x" => sup_inset_x
    "inset-y" => sup_inset_y
    "border" => sup_border
    "border-x" => sup_border_x
    "border-y" => sup_border_y
    "border-color" => sup_border_color
    "border-x-color" => sup_border_x_color
    "border-y-color" => sup_border_y_color
    "rounded" => sup_rounded
    "rounded-t" => sup_rounded_t
    "rounded-r" => sup_rounded_r
    "rounded-b" => sup_rounded_b
    "rounded-l" => sup_rounded_l
    "rounded-s" => sup_rounded_s
    "rounded-e" => sup_rounded_e
    "break-normal" => sup_break_normal
    "fvn-normal" => sup_fvn_normal
    "scroll-m" => sup_scroll_m
    "scroll-mx" => sup_scroll_mx
    "scroll-my" => sup_scroll_my
    "scroll-p" => sup_scroll_p
    "scroll-px" => sup_scroll_px
    "scroll-py" => sup_scroll_py
    "overscroll" => sup_overscroll
    "border-spacing" => sup_border_spacing
    _ => sup_none
  }
}

///|
let sup_size : ReadOnlyArray[String] = ["w", "h"]

///|
let sup_p : ReadOnlyArray[String] = [
  "px", "py", "pt", "pr", "pb", "pl", "ps", "pe",
]

///|
let sup_px : ReadOnlyArray[String] = ["pr", "pl"]

///|
let sup_py : ReadOnlyArray[String] = ["pt", "pb"]

///|
let sup_p_safe : ReadOnlyArray[String] = [
  "px-safe", "py-safe", "pt-safe", "pr-safe", "pb-safe", "pl-safe", "ps-safe", "pe-safe",
]

///|
let sup_px_safe : ReadOnlyArray[String] = ["pr-safe", "pl-safe"]

///|
let sup_py_safe : ReadOnlyArray[String] = ["pt-safe", "pb-safe"]

///|
let sup_m : ReadOnlyArray[String] = [
  "mx", "my", "mt", "mr", "mb", "ml", "ms", "me",
]

///|
let sup_mx : ReadOnlyArray[String] = ["mr", "ml"]

///|
let sup_my : ReadOnlyArray[String] = ["mt", "mb"]

///|
let sup_gap : ReadOnlyArray[String] = ["gap-x", "gap-y"]

///|
let sup_overflow : ReadOnlyArray[String] = ["overflow-x", "overflow-y"]

///|
let sup_inset : ReadOnlyArray[String] = [
  "inset-x", "inset-y", "top", "right", "bottom", "left", "start", "end",
]

///|
let sup_inset_x : ReadOnlyArray[String] = ["right", "left"]

///|
let sup_inset_y : ReadOnlyArray[String] = ["top", "bottom"]

///|
let sup_border : ReadOnlyArray[String] = [
  "border-x", "border-y", "border-t", "border-r", "border-b", "border-l", "border-s",
  "border-e",
]

///|
let sup_border_x : ReadOnlyArray[String] = ["border-r", "border-l"]

///|
let sup_border_y : ReadOnlyArray[String] = ["border-t", "border-b"]

///|
let sup_border_color : ReadOnlyArray[String] = [
  "border-x-color", "border-y-color", "border-t-color", "border-r-color", "border-b-color",
  "border-l-color", "border-s-color", "border-e-color",
]

///|
let sup_border_x_color : ReadOnlyArray[String] = [
  "border-r-color", "border-l-color",
]

///|
let sup_border_y_color : ReadOnlyArray[String] = [
  "border-t-color", "border-b-color",
]

///|
let sup_rounded : ReadOnlyArray[String] = [
  "rounded-t", "rounded-r", "rounded-b", "rounded-l", "rounded-tl", "rounded-tr",
  "rounded-br", "rounded-bl", "rounded-s", "rounded-e", "rounded-ss", "rounded-se",
  "rounded-es", "rounded-ee",
]

///|
let sup_rounded_t : ReadOnlyArray[String] = ["rounded-tl", "rounded-tr"]

///|
let sup_rounded_r : ReadOnlyArray[String] = ["rounded-tr", "rounded-br"]

///|
let sup_rounded_b : ReadOnlyArray[String] = ["rounded-br", "rounded-bl"]

///|
let sup_rounded_l : ReadOnlyArray[String] = ["rounded-tl", "rounded-bl"]

///|
let sup_rounded_s : ReadOnlyArray[String] = ["rounded-ss", "rounded-es"]

///|
let sup_rounded_e : ReadOnlyArray[String] = ["rounded-se", "rounded-ee"]

///|
let sup_break_normal : ReadOnlyArray[String] = ["overflow-wrap", "word-break"]

///|
let sup_fvn_normal : ReadOnlyArray[String] = [
  "fvn-ordinal", "fvn-slashed", "fvn-figure", "fvn-spacing", "fvn-fraction",
]

///|
let sup_scroll_m : ReadOnlyArray[String] = [
  "scroll-mx", "scroll-my", "scroll-mt", "scroll-mr", "scroll-mb", "scroll-ml", "scroll-ms",
  "scroll-me",
]

///|
let sup_scroll_mx : ReadOnlyArray[String] = ["scroll-mr", "scroll-ml"]

///|
let sup_scroll_my : ReadOnlyArray[String] = ["scroll-mt", "scroll-mb"]

///|
let sup_scroll_p : ReadOnlyArray[String] = [
  "scroll-px", "scroll-py", "scroll-pt", "scroll-pr", "scroll-pb", "scroll-pl", "scroll-ps",
  "scroll-pe",
]

///|
let sup_scroll_px : ReadOnlyArray[String] = ["scroll-pr", "scroll-pl"]

///|
let sup_scroll_py : ReadOnlyArray[String] = ["scroll-pt", "scroll-pb"]

///|
let sup_overscroll : ReadOnlyArray[String] = ["overscroll-x", "overscroll-y"]

///|
let sup_border_spacing : ReadOnlyArray[String] = [
  "border-spacing-x", "border-spacing-y",
]

///|
let sup_text_size_lh : ReadOnlyArray[String] = ["leading"]

///|
let sup_none : ReadOnlyArray[String] = []

///|
fn is_ring_width_rest(rest : StringView) -> Bool {
  rest.length() == 0 ||
  is_nonneg_num_view(rest) ||
  is_arbitrary_length_view(rest)
}

///|
fn is_border_width_part(part : StringView) -> Bool {
  part.length() == 0 ||
  is_nonneg_num_view(part) ||
  is_arbitrary_length_view(part)
}

///|
fn rounded_family_view(bare : StringView) -> String {
  if bare.length() <= 8 {
    return "rounded"
  }
  let rest = bare.clamped_view(start=8)
  let rlen = rest.length()
  if rlen >= 2 {
    let c0 = rest.unsafe_get(0)
    let c1 = rest.unsafe_get(1)
    if rlen == 2 || rest.unsafe_get(2) == 45 {
      if c0 == 116 && c1 == 108 {
        return "rounded-tl"
      }
      if c0 == 116 && c1 == 114 {
        return "rounded-tr"
      }
      if c0 == 98 && c1 == 114 {
        return "rounded-br"
      }
      if c0 == 98 && c1 == 108 {
        return "rounded-bl"
      }
      if c0 == 115 && c1 == 115 {
        return "rounded-ss"
      }
      if c0 == 115 && c1 == 101 {
        return "rounded-se"
      }
      if c0 == 101 && c1 == 115 {
        return "rounded-es"
      }
      if c0 == 101 && c1 == 101 {
        return "rounded-ee"
      }
    }
  }
  if rlen >= 1 && (rlen == 1 || rest.unsafe_get(1) == 45) {
    match rest.unsafe_get(0) {
      116 => return "rounded-t"
      114 => return "rounded-r"
      98 => return "rounded-b"
      108 => return "rounded-l"
      115 => return "rounded-s"
      101 => return "rounded-e"
      _ => ()
    }
  }
  "rounded"
}

///|
fn is_shadow_size_rest(rest : StringView) -> Bool {
  match rest {
    "" | "2xs" | "xs" | "sm" | "md" | "lg" | "xl" | "2xl" | "none" | "inner" =>
      true
    _ =>
      rest.has_prefix("(") ||
      (rest.has_prefix("[") && !is_arbitrary_color_view(rest))
  }
}

///|
fn is_inset_shadow_size_rest(rest : StringView) -> Bool {
  match rest {
    "2xs" | "xs" | "sm" | "none" => true
    _ =>
      rest.has_prefix("(") ||
      (rest.has_prefix("[") && !is_arbitrary_color_view(rest))
  }
}

///|
/// `body` without its leading or trailing `!` important marker (if any).
fn unmark_important_view(body : StringView) -> StringView {
  let len = body.length()
  if len > 1 && body.unsafe_get(0) == 33 {
    body.clamped_view(start=1)
  } else if len > 1 && body.unsafe_get(len - 1) == 33 {
    body.clamped_view(end=len - 1)
  } else {
    body
  }
}

///|
/// `true` when `body` carries a leading or trailing `!` important marker.
fn is_important_view(body : StringView) -> Bool {
  let len = body.length()
  len > 1 && (body.unsafe_get(0) == 33 || body.unsafe_get(len - 1) == 33)
}
