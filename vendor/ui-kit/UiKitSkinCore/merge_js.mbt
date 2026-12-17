///|
/// Lightweight CSS-Native Tailwind conflict-group merger for JS targets.
/// Keeps `moonc` from bundling the full 911 KB `TailwindMerge` v4 rule tables
/// into client web bundles while resolving all common UI component overrides.
fn js_split_variant_and_body(tok : String) -> (String, String) {
  let len = tok.length()
  let mut depth = 0
  let mut last_colon = -1
  for i = 0; i < len; i = i + 1 {
    let c = tok.code_unit_at(i)
    if c == '[' || c == '(' {
      depth += 1
    } else if c == ']' || c == ')' {
      if depth > 0 {
        depth -= 1
      }
    } else if c == ':' && depth == 0 {
      last_colon = i
    }
  }
  if last_colon < 0 {
    ("", tok)
  } else {
    (
      tok.unsafe_substring(start=0, end=last_colon + 1),
      tok.unsafe_substring(start=last_colon + 1, end=len),
    )
  }
}

///|
fn js_is_text_size(rest : String) -> Bool {
  rest == "xs" ||
  rest == "sm" ||
  rest == "base" ||
  rest == "lg" ||
  rest == "xl" ||
  rest == "2xl" ||
  rest == "3xl" ||
  rest == "4xl" ||
  rest == "5xl" ||
  rest == "6xl" ||
  rest == "7xl" ||
  rest == "8xl" ||
  rest == "9xl" ||
  (
    rest.has_prefix("[") &&
    (rest.contains("px") || rest.contains("rem") || rest.contains("em"))
  )
}

///|
fn js_is_font_weight(rest : String) -> Bool {
  rest == "thin" ||
  rest == "extralight" ||
  rest == "light" ||
  rest == "normal" ||
  rest == "medium" ||
  rest == "semibold" ||
  rest == "bold" ||
  rest == "extrabold" ||
  rest == "black"
}

///|
fn js_is_border_width(rest : String) -> Bool {
  rest == "0" ||
  rest == "2" ||
  rest == "4" ||
  rest == "8" ||
  (rest.has_prefix("[") && rest.contains("px"))
}

///|
fn js_conflict_group(body0 : String) -> String {
  let body = if body0.has_prefix("!") {
    body0.unsafe_substring(start=1, end=body0.length())
  } else if body0.has_suffix("!") {
    body0.unsafe_substring(start=0, end=body0.length() - 1)
  } else {
    body0
  }
  if body == "block" ||
    body == "inline-block" ||
    body == "inline" ||
    body == "flex" ||
    body == "inline-flex" ||
    body == "grid" ||
    body == "inline-grid" ||
    body == "hidden" {
    return "display"
  }
  if body == "flex-row" ||
    body == "flex-col" ||
    body == "flex-row-reverse" ||
    body == "flex-col-reverse" {
    return "flex-dir"
  }
  if body == "relative" ||
    body == "absolute" ||
    body == "fixed" ||
    body == "sticky" ||
    body == "static" {
    return "position"
  }
  if body == "border" {
    return "border-w"
  }
  if body == "rounded" {
    return "rounded"
  }
  if body == "shadow" {
    return "shadow"
  }
  if body == "ring" {
    return "ring-w"
  }
  if body.has_prefix("p-") {
    return "p"
  }
  if body.has_prefix("px-") {
    return "px"
  }
  if body.has_prefix("py-") {
    return "py"
  }
  if body.has_prefix("pt-") {
    return "pt"
  }
  if body.has_prefix("pr-") {
    return "pr"
  }
  if body.has_prefix("pb-") {
    return "pb"
  }
  if body.has_prefix("pl-") {
    return "pl"
  }
  if body.has_prefix("m-") || body.has_prefix("-m-") {
    return "m"
  }
  if body.has_prefix("mx-") || body.has_prefix("-mx-") {
    return "mx"
  }
  if body.has_prefix("my-") || body.has_prefix("-my-") {
    return "my"
  }
  if body.has_prefix("mt-") || body.has_prefix("-mt-") {
    return "mt"
  }
  if body.has_prefix("mr-") || body.has_prefix("-mr-") {
    return "mr"
  }
  if body.has_prefix("mb-") || body.has_prefix("-mb-") {
    return "mb"
  }
  if body.has_prefix("ml-") || body.has_prefix("-ml-") {
    return "ml"
  }
  if body.has_prefix("w-") {
    return "w"
  }
  if body.has_prefix("h-") {
    return "h"
  }
  if body.has_prefix("size-") {
    return "size"
  }
  if body.has_prefix("min-w-") {
    return "min-w"
  }
  if body.has_prefix("max-w-") {
    return "max-w"
  }
  if body.has_prefix("min-h-") {
    return "min-h"
  }
  if body.has_prefix("max-h-") {
    return "max-h"
  }
  if body.has_prefix("gap-x-") {
    return "gap-x"
  }
  if body.has_prefix("gap-y-") {
    return "gap-y"
  }
  if body.has_prefix("gap-") {
    return "gap"
  }
  if body.has_prefix("bg-") {
    return "bg"
  }
  if body.has_prefix("text-") {
    let rest = body.unsafe_substring(start=5, end=body.length())
    if rest == "left" ||
      rest == "center" ||
      rest == "right" ||
      rest == "justify" {
      return "text-align"
    }
    if js_is_text_size(rest) {
      return "text-size"
    }
    return "text-color"
  }
  if body.has_prefix("font-") {
    let rest = body.unsafe_substring(start=5, end=body.length())
    if js_is_font_weight(rest) {
      return "font-weight"
    }
    return "font-family"
  }
  if body.has_prefix("border-") {
    let rest = body.unsafe_substring(start=7, end=body.length())
    if js_is_border_width(rest) {
      return "border-w"
    }
    if rest == "solid" || rest == "dashed" || rest == "dotted" || rest == "none" {
      return "border-style"
    }
    if rest.has_prefix("t-") ||
      rest.has_prefix("r-") ||
      rest.has_prefix("b-") ||
      rest.has_prefix("l-") ||
      rest.has_prefix("x-") ||
      rest.has_prefix("y-") {
      return "border-" + rest.unsafe_substring(start=0, end=1)
    }
    return "border-color"
  }
  if body.has_prefix("rounded-") {
    return "rounded"
  }
  if body.has_prefix("shadow-") {
    return "shadow"
  }
  if body.has_prefix("items-") {
    return "items"
  }
  if body.has_prefix("justify-") {
    return "justify"
  }
  if body.has_prefix("self-") {
    return "self"
  }
  if body.has_prefix("leading-") {
    return "leading"
  }
  if body.has_prefix("tracking-") {
    return "tracking"
  }
  if body.has_prefix("opacity-") {
    return "opacity"
  }
  if body.has_prefix("z-") {
    return "z"
  }
  if body.has_prefix("col-span-") {
    return "col-span"
  }
  if body.has_prefix("grid-cols-") {
    return "grid-cols"
  }
  body
}

///|
fn merge_part_classes(base : String, extra : String) -> String {
  let toks : Array[String] = []
  let keys : Array[String] = []
  let last_idx : Map[String, Int32] = Map([], capacity=32)
  fn push_chunk(chunk : String) -> Unit {
    for part in chunk.split(" ") {
      let s = part.to_owned()
      if s.is_empty() {
        continue
      }
      let (variant, body) = js_split_variant_and_body(s)
      let g = js_conflict_group(body)
      let k = if variant.is_empty() { g } else { variant + g }
      let idx = toks.length()
      toks.push(s)
      keys.push(k)
      last_idx[k] = idx
      // Shorthand overrides axis/side tokens (e.g. p-* overrides px/py/pt/pr/pb/pl)
      if g == "p" {
        for sub in ["px", "py", "pt", "pr", "pb", "pl"] {
          let sk = if variant.is_empty() { sub } else { variant + sub }
          if last_idx.contains(sk) {
            last_idx[sk] = -1
          }
        }
      } else if g == "px" {
        for sub in ["pl", "pr"] {
          let sk = if variant.is_empty() { sub } else { variant + sub }
          if last_idx.contains(sk) {
            last_idx[sk] = -1
          }
        }
      } else if g == "py" {
        for sub in ["pt", "pb"] {
          let sk = if variant.is_empty() { sub } else { variant + sub }
          if last_idx.contains(sk) {
            last_idx[sk] = -1
          }
        }
      }
    }
  }
  push_chunk(base)
  push_chunk(extra)
  let sb = StringBuilder(capacity=base.length() + extra.length() + 1)
  let mut first = true
  for i = 0; i < toks.length(); i = i + 1 {
    if last_idx.get(keys[i]) == Some(i) {
      if !first {
        sb.write_char(' ')
      }
      first = false
      sb.write_string(toks[i])
    }
  }
  sb.to_string()
}
