///|
/// Token normalization, `tabindex-*` parsing, and `StyleEngine` query helpers for
/// `TouchActionSpec`, `PointerEventsMode`, `CursorMode`, and `tab_index`.

///|
priv struct InteractivityResolved {
  user_select : UserSelectMode
  scroll : ScrollStyleSpec
  touch_action : TouchActionSpec
  pointer_events : PointerEventsMode?
  cursor : CursorMode?
  tab_index : Int32?
}

///|
fn find_last_top_level_colon(tok : StringView) -> Int32 {
  let len = tok.length()
  let mut depth = 0
  let mut last = -1
  let mut i = 0
  while i < len {
    let cu = tok.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 58 && depth == 0 {
      last = i
    }
    i = i + 1
  }
  last
}

///|
fn parse_ascii_int32(s : StringView, allow_neg : Bool) -> Int32? {
  let len = s.length()
  if len == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if s.unsafe_get(0) == 45 {
    if !allow_neg || len == 1 {
      return None
    }
    neg = true
    i = 1
  }
  let mut acc : Int64 = 0L
  while i < len {
    let cu = s.unsafe_get(i)
    if cu < 48 || cu > 57 {
      return None
    }
    acc = acc * 10L + (cu - 48).to_int64()
    if acc > 2147483648L {
      return None
    }
    i = i + 1
  }
  if neg {
    Some((-acc).to_int())
  } else if acc > 2147483647L {
    None
  } else {
    Some(acc.to_int())
  }
}

///|
/// Parse an unprefixed `tabindex-*` / `tab-index-*` utility token (`tabindex-0`,
/// `tab-index-1`, `tabindex-[2]`, `tabindex-[-1]`). Prefixed variants (e.g.
/// `hover:tabindex-0`) and non-numeric tokens (`tabindex-auto`, `tabindex--1`)
/// return `None`.
fn parse_tab_index_utility(tok : StringView) -> Int32? {
  if find_last_top_level_colon(tok) >= 0 {
    return None
  }
  let rest = match tok.strip_prefix("tabindex-") {
    Some(r) => r
    None =>
      match tok.strip_prefix("tab-index-") {
        Some(r) => r
        None => return None
      }
  }
  match rest.strip_prefix("[") {
    Some(after_l) =>
      match after_l.strip_suffix("]") {
        Some(inner) => parse_ascii_int32(inner.trim(), true)
        None => None
      }
    None => parse_ascii_int32(rest, false)
  }
}

///|
fn spaces_to_underscores(s : StringView) -> String {
  let buf = StringBuilder()
  for c in s {
    if c == ' ' {
      buf.write_char('_')
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Normalize extended interactivity utilities (`pointer-events-box-only/box-none/
/// bounding-box`, `pointer-events-[...]`, extended `cursor-*` / `cursor-[...]`,
/// `touch-[...]`) into arbitrary `[prop:val]` syntax so `TailwindCompiler` tracks
/// all variant conditions (`hover:`, `focus:`, `md:`, `!`) and cascade rank natively.
fn normalize_interactivity_token_opt(tok : StringView) -> String? {
  if !tok.contains("pointer-events-") &&
    !tok.contains("cursor-") &&
    !tok.contains("touch-[") {
    return None
  }
  let last_colon = find_last_top_level_colon(tok)
  let (variant_prefix, bare_with_imp) = if last_colon >= 0 {
    (tok[:last_colon + 1], tok[last_colon + 1:])
  } else {
    (tok[:0], tok)
  }
  let mut bare = bare_with_imp
  let mut imp_pre = ""
  let mut imp_post = ""
  match bare.strip_prefix("!") {
    Some(r) if !r.is_empty() => {
      bare = r
      imp_pre = "!"
    }
    _ =>
      match bare.strip_suffix("!") {
        Some(r) if !r.is_empty() => {
          bare = r
          imp_post = "!"
        }
        _ => ()
      }
  }
  match bare.strip_prefix("pointer-events-") {
    Some(rest) => {
      if rest == "box-only" || rest == "box-none" || rest == "bounding-box" {
        return Some(
          "\{variant_prefix}\{imp_pre}[pointer-events:\{rest}]\{imp_post}",
        )
      }
      match rest.strip_prefix("[") {
        Some(after_l) =>
          match after_l.strip_suffix("]") {
            Some(inner) =>
              if PointerEventsMode::parse(inner) is Some(_) {
                let clean = inner.trim()
                return Some(
                  "\{variant_prefix}\{imp_pre}[pointer-events:\{clean}]\{imp_post}",
                )
              }
            None => ()
          }
        None => ()
      }
      return None
    }
    None => ()
  }
  match bare.strip_prefix("cursor-") {
    Some(rest) => {
      if rest == "wait" ||
        rest == "progress" ||
        rest == "help" ||
        rest == "ew-resize" ||
        rest == "ns-resize" ||
        rest == "nesw-resize" ||
        rest == "nwse-resize" {
        return Some("\{variant_prefix}\{imp_pre}[cursor:\{rest}]\{imp_post}")
      }
      match rest.strip_prefix("[") {
        Some(after_l) =>
          match after_l.strip_suffix("]") {
            Some(inner) =>
              match CursorMode::parse(inner) {
                Some(cm) =>
                  return Some(
                    "\{variant_prefix}\{imp_pre}[cursor:\{cm.to_css()}]\{imp_post}",
                  )
                None => ()
              }
            None => ()
          }
        None => ()
      }
      return None
    }
    None => ()
  }
  match bare.strip_prefix("touch-[") {
    Some(after_l) =>
      match after_l.strip_suffix("]") {
        Some(inner) =>
          match TouchActionSpec::parse(inner) {
            Some(ta) if ta.is_specified() => {
              let encoded = spaces_to_underscores(ta.to_css())
              return Some(
                "\{variant_prefix}\{imp_pre}[touch-action:\{encoded}]\{imp_post}",
              )
            }
            _ => ()
          }
        None => ()
      }
    None => ()
  }
  None
}

///|
fn apply_interactivity_into_view(
  out : ViewVisualsBuf,
  inter : InteractivityResolved,
) -> Unit {
  if inter.cursor is Some(c) {
    out.cursor = Some(c)
  }
  if inter.pointer_events is Some(pe) {
    out.pointer_events = Some(pe)
  }
  if inter.user_select != Default {
    out.user_select = inter.user_select
  }
  if inter.scroll.is_specified() {
    out.scroll = inter.scroll
  }
  if inter.touch_action.is_specified() {
    out.touch_action = inter.touch_action
  }
  if inter.tab_index is Some(ti) {
    out.tab_index = Some(ti)
  }
}

///|
fn base_query_inherited(inherited : InheritedContext?) -> InheritedContext {
  match inherited {
    Some(v) => v
    None =>
      {
        ..get_default_inherited_context(),
        viewport_w: 0.0,
        viewport_h: 0.0,
        container_w: 0.0,
      }
  }
}

///|
/// Resolve `TouchActionSpec` for `class_str` through the single-track `StyleEngine` cascade.
/// When `inherited` is omitted, evaluates against a mobile-first `0x0` base context (`states = 0`).
pub fn StyleEngine::resolve_touch_action(
  self : StyleEngine,
  class_str : StringView,
  inherited? : InheritedContext,
  states~ : UInt32 = 0U,
) -> TouchActionSpec {
  self.resolve(class_str~, inherited=base_query_inherited(inherited), states~).visuals.view.touch_action
}

///|
/// Resolve `PointerEventsMode?` for `class_str` through the single-track `StyleEngine` cascade.
/// Returns `None` when no active `pointer-events-*` utility applies.
pub fn StyleEngine::resolve_pointer_events(
  self : StyleEngine,
  class_str : StringView,
  inherited? : InheritedContext,
  states~ : UInt32 = 0U,
) -> PointerEventsMode? {
  self.resolve(class_str~, inherited=base_query_inherited(inherited), states~).visuals.view.pointer_events
}

///|
/// Resolve `tab_index : Int32?` for `class_str` through the single-track `StyleEngine` cascade.
/// Only unprefixed `tabindex-*` / `tab-index-*` utilities participate.
pub fn StyleEngine::resolve_tab_index(
  self : StyleEngine,
  class_str : StringView,
  inherited? : InheritedContext,
  states~ : UInt32 = 0U,
) -> Int32? {
  self.resolve(class_str~, inherited=base_query_inherited(inherited), states~).visuals.view.tab_index
}

///|
/// Resolve `CursorMode?` for `class_str` through the single-track `StyleEngine` cascade.
/// Returns `None` when no active `cursor-*` utility applies.
pub fn StyleEngine::resolve_cursor(
  self : StyleEngine,
  class_str : StringView,
  inherited? : InheritedContext,
  states~ : UInt32 = 0U,
) -> CursorMode? {
  self.resolve(class_str~, inherited=base_query_inherited(inherited), states~).visuals.view.cursor
}
