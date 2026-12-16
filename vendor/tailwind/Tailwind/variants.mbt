/// - **Overlay**: builder-values — Tailwind v4 compound variant parser (`hover:`, `dark:`, `@container`, `group-*`, `peer-*`, `*:`, `**:`, `not-*`, `has-*`, `in-*`, `nth-*`, `starting:`, `print:`, arbitrary `[&>*]:` / `[@supports(...)]:`).

///|
let rel_state_table : ReadOnlyArray[(String, UInt32, Int32)] = [
  ("active", TW_STATE_PRESSED, 37),
  ("autofill", TW_STATE_AUTOFILL, 29),
  ("checked", TW_STATE_CHECKED, 30),
  ("disabled", TW_STATE_DISABLED, 39),
  ("empty", TW_STATE_EMPTY, 25),
  ("expanded", TW_STATE_EXPANDED, 42),
  ("focus", TW_STATE_FOCUSED, 35),
  ("focus-visible", TW_STATE_FOCUS_VISIBLE, 36),
  ("focus-within", TW_STATE_FOCUS_WITHIN, 33),
  ("hover", TW_STATE_HOVERED, 34),
  ("indeterminate", TW_STATE_INDETERMINATE, 31),
  ("inert", TW_STATE_INERT, 40),
  ("invalid", TW_STATE_INVALID, 43),
  ("open", TW_STATE_OPEN, 46),
  ("placeholder-shown", TW_STATE_PLACEHOLDER_SHOWN, 28),
  ("read-only", TW_STATE_READ_ONLY, 27),
  ("required", TW_STATE_REQUIRED, 26),
  ("selected", TW_STATE_SELECTED, 32),
]

///|
fn parse_state_bit_for_rel(state_part : StringView) -> (UInt32, Int32)? {
  let idx = bsearch_sv_kv2_idx(rel_state_table, state_part)
  if idx >= 0 {
    let e = rel_state_table[idx]
    Some((e.1, e.2))
  } else {
    None
  }
}

///|
let simple_pseudo_table : ReadOnlyArray[(String, String)] = [
  ("active", ":active"),
  ("aria-busy", "[aria-busy=\"true\"]"),
  ("aria-checked", "[aria-checked=\"true\"]"),
  ("aria-expanded", "[aria-expanded=\"true\"]"),
  ("aria-invalid", "[aria-invalid=\"true\"]"),
  ("aria-pressed", "[aria-pressed=\"true\"]"),
  ("aria-selected", "[aria-selected=\"true\"]"),
  ("autofill", ":autofill"),
  ("busy", "[aria-busy=\"true\"]"),
  ("checked", ":checked"),
  ("default", ":default"),
  ("disabled", ":disabled"),
  ("empty", ":empty"),
  ("enabled", ":enabled"),
  ("even", ":nth-child(even)"),
  ("expanded", "[aria-expanded=\"true\"]"),
  ("first", ":first-child"),
  ("focus", ":focus"),
  ("focus-visible", ":focus-visible"),
  ("focus-within", ":focus-within"),
  ("hover", ":hover"),
  ("indeterminate", ":indeterminate"),
  ("inert", ":is([inert], [inert] *)"),
  ("invalid", ":invalid"),
  ("last", ":last-child"),
  ("odd", ":nth-child(odd)"),
  ("only", ":only-child"),
  ("open", ":is([open], :popover-open, [data-open])"),
  ("optional", ":optional"),
  ("placeholder-shown", ":placeholder-shown"),
  ("read-only", ":read-only"),
  ("required", ":required"),
  ("selected", "[aria-selected=\"true\"]"),
  ("target", ":target"),
  ("valid", ":valid"),
  ("visited", ":visited"),
  ("window-inactive", "[data-window-inactive]"),
]

///|
fn variant_pseudo_for_simple(name : StringView) -> String? {
  match bsearch_sv_kv(simple_pseudo_table, name) {
    Some(ps) => return Some(ps)
    None => ()
  }
  if starts_with(name, "data-[") && ends_with(name, "]") {
    return unwrap_bracket(name.clamped_view(start=5).to_owned()).map(fn(raw) {
      "[data-\{raw}]"
    })
  }
  if starts_with(name, "data-") && name.length() > 5 {
    let attr = name.clamped_view(start=5).to_owned()
    return Some("[data-\{attr}]")
  }
  if starts_with(name, "aria-[") && ends_with(name, "]") {
    return unwrap_bracket(name.clamped_view(start=5).to_owned()).map(fn(raw) {
      "[aria-\{raw}]"
    })
  }
  if starts_with(name, "[") && ends_with(name, "]") {
    return unwrap_bracket(name.to_owned())
  }
  None
}

///|
fn split_rel_name(rest : String) -> (String, String) {
  let len = rest.length()
  let mut depth = 0
  let mut slash = -1
  let mut i = 0
  while i < len {
    let cu = rest.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 47 && depth == 0 {
      slash = i
    }
    i = i + 1
  }
  if slash < 0 {
    (rest, "")
  } else {
    (
      rest.clamped_view(end=slash).to_owned(),
      rest.clamped_view(start=slash + 1).to_owned(),
    )
  }
}

///|
priv enum VariantFlag {
  ForcedColors
  PrintMedia
  StartingStyle
}

///|
priv enum VariantAction {
  ChildScope(Int32)
  State(UInt32)
  NotState(UInt32)
  Pos(UInt32)
  Pseudo(String)
  AtRule(String)
  Dark(Bool)
  Rtl(Bool)
  ReduceMotion(Bool)
  ContrastMore(Bool)
  Landscape(Bool)
  Flag(VariantFlag)
}

///|
let simple_variant_table : ReadOnlyArray[(String, VariantAction, Int32)] = [
  ("*", ChildScope(1), 5),
  ("**", ChildScope(2), 6),
  ("active", State(TW_STATE_PRESSED), 37),
  ("after", Pseudo("::after"), 13),
  ("any-pointer-coarse", AtRule("@media (any-pointer: coarse)"), 57),
  ("any-pointer-fine", AtRule("@media (any-pointer: fine)"), 57),
  ("aria-busy", State(TW_STATE_BUSY), 40),
  ("aria-checked", State(TW_STATE_CHECKED), 41),
  ("aria-expanded", State(TW_STATE_EXPANDED), 42),
  ("aria-invalid", State(TW_STATE_INVALID), 43),
  ("aria-pressed", State(TW_STATE_ARIA_PRESSED), 44),
  ("aria-selected", State(TW_STATE_SELECTED), 45),
  ("autofill", State(TW_STATE_AUTOFILL), 29),
  ("backdrop", Pseudo("::backdrop"), 16),
  ("before", Pseudo("::before"), 12),
  ("busy", State(TW_STATE_BUSY), 40),
  ("checked", State(TW_STATE_CHECKED), 30),
  ("contrast-less", ContrastMore(false), 56),
  ("contrast-more", ContrastMore(true), 55),
  ("dark", Dark(true), 64),
  ("default", Pseudo(":default"), 26),
  ("details-content", Pseudo("::details-content"), 16),
  ("disabled", State(TW_STATE_DISABLED), 39),
  ("empty", State(TW_STATE_EMPTY), 25),
  ("enabled", NotState(TW_STATE_DISABLED), 38),
  ("even", Pos(TW_POS_EVEN), 24),
  ("expanded", State(TW_STATE_EXPANDED), 42),
  ("file", Pseudo("::file-selector-button"), 16),
  ("first", Pos(TW_POS_FIRST), 20),
  ("first-letter", Pseudo("::first-letter"), 16),
  ("first-line", Pseudo("::first-line"), 16),
  ("focus", State(TW_STATE_FOCUSED), 35),
  ("focus-visible", State(TW_STATE_FOCUS_VISIBLE), 36),
  ("focus-within", State(TW_STATE_FOCUS_WITHIN), 33),
  ("forced-colors", Flag(ForcedColors), 57),
  ("hover", State(TW_STATE_HOVERED), 34),
  ("in-range", Pseudo(":in-range"), 26),
  ("indeterminate", State(TW_STATE_INDETERMINATE), 31),
  ("inert", State(TW_STATE_INERT), 40),
  ("invalid", State(TW_STATE_INVALID), 43),
  ("inverted-colors", AtRule("@media (inverted-colors: inverted)"), 57),
  ("landscape", Landscape(true), 61),
  ("last", Pos(TW_POS_LAST), 21),
  ("light", Dark(false), 64),
  ("ltr", Rtl(false), 62),
  ("marker", Pseudo("::marker"), 16),
  ("motion-reduce", ReduceMotion(true), 48),
  ("motion-safe", ReduceMotion(false), 47),
  ("noscript", AtRule("@media (scripting: none)"), 57),
  ("odd", Pos(TW_POS_ODD), 23),
  ("only", Pos(TW_POS_ONLY), 22),
  ("open", State(TW_STATE_OPEN), 46),
  ("optional", Pseudo(":optional"), 26),
  ("out-of-range", Pseudo(":out-of-range"), 26),
  ("placeholder", Pseudo("::placeholder"), 14),
  ("placeholder-shown", State(TW_STATE_PLACEHOLDER_SHOWN), 28),
  ("pointer-coarse", AtRule("@media (pointer: coarse)"), 57),
  ("pointer-fine", AtRule("@media (pointer: fine)"), 57),
  ("popover-open", Pseudo(":popover-open"), 46),
  ("portrait", Landscape(false), 60),
  ("print", Flag(PrintMedia), 59),
  ("read-only", State(TW_STATE_READ_ONLY), 27),
  ("required", State(TW_STATE_REQUIRED), 26),
  ("rtl", Rtl(true), 63),
  ("selected", State(TW_STATE_SELECTED), 32),
  ("selection", Pseudo("::selection"), 15),
  ("starting", Flag(StartingStyle), 58),
  ("target", Pseudo(":target"), 26),
  ("user-invalid", Pseudo(":user-invalid"), 26),
  ("user-valid", Pseudo(":user-valid"), 26),
  ("valid", Pseudo(":valid"), 26),
  ("visited", Pseudo(":visited"), 26),
  ("window-inactive", State(TW_STATE_WINDOW_INACTIVE), 66),
]

///|
#inline(never)
fn parse_supports_variant(
  is_not : Bool,
  bracket : String,
  cond : VariantCondition,
) -> RankKey? {
  match unwrap_bracket(bracket) {
    Some(raw) => {
      let expr = if raw.contains(":") { raw } else { "\{raw}: var(--tw)" }
      if is_not {
        cond.at_rules.push("@supports not (\{expr})")
        Some({ order: 65, unit: 1, value: 0L, name: "not-supports:" + expr, })
      } else {
        cond.at_rules.push("@supports (\{expr})")
        Some({ order: 65, unit: 0, value: 0L, name: "supports:" + expr, })
      }
    }
    None => None
  }
}

///|
#inline(never)
fn parse_nth_variant(
  is_last : Bool,
  rest : String,
  cond : VariantCondition,
) -> RankKey? {
  let expr = if starts_with(rest, "[") && ends_with(rest, "]") {
    match unwrap_bracket(rest) {
      Some(raw) => raw
      None => return None
    }
  } else if rest == "odd" ||
    rest == "even" ||
    parse_bare_nonneg_int(rest) is Some(_) {
    rest
  } else {
    return None
  }
  if is_last {
    cond.extra_pseudos.push(":nth-last-child(\{expr})")
    Some({ order: 24, unit: 2, value: 0L, name: expr, })
  } else {
    cond.extra_pseudos.push(":nth-child(\{expr})")
    Some({ order: 24, unit: 1, value: 0L, name: expr, })
  }
}

///|
#inline(never)
fn parse_attr_variant(
  is_aria : Bool,
  bracket : String,
  cond : VariantCondition,
) -> RankKey? {
  match unwrap_bracket(bracket) {
    Some(raw) => {
      let (k, exp) = match raw.split_once("=") {
        Some((kk, vv)) => (kk.trim().to_owned(), Some(vv.trim().to_owned()))
        None => (raw.trim().to_owned(), None)
      }
      if is_aria {
        cond.aria_attrs.push((k, exp))
        Some({ order: 45, unit: 0, value: 0L, name: k, })
      } else {
        cond.data_attrs.push((k, exp))
        Some({ order: 46, unit: 0, value: 0L, name: k, })
      }
    }
    None => None
  }
}

///|
#inline(never)
fn parse_rel_variant(
  is_peer : Bool,
  rest : String,
  cond : VariantCondition,
) -> RankKey? {
  let order : Int32 = if is_peer { 2 } else { 1 }
  let (state_part, rel_name) = split_rel_name(rest)
  if state_part.strip_prefix("has-") is Some(inner_v) && inner_v.length() > 0 {
    let inner = inner_v.to_owned()
    let sel_opt = if starts_with(inner, "[") && ends_with(inner, "]") {
      unwrap_bracket(inner)
    } else {
      variant_pseudo_for_simple(inner)
    }
    return match sel_opt {
      Some(sel) => {
        let hsel = ":has(\{sel})"
        if is_peer {
          cond.peer_selectors.push((rel_name, hsel))
        } else {
          cond.group_selectors.push((rel_name, hsel))
        }
        Some({ order, unit: 2, value: 0L, name: rel_name + ":" + hsel, })
      }
      None => None
    }
  }
  if starts_with(state_part, "[") && ends_with(state_part, "]") {
    return match unwrap_bracket(state_part) {
      Some(sel) => {
        if is_peer {
          cond.peer_selectors.push((rel_name, sel))
        } else {
          cond.group_selectors.push((rel_name, sel))
        }
        Some({ order, unit: 1, value: 0L, name: rel_name + ":" + sel, })
      }
      None => None
    }
  }
  match parse_state_bit_for_rel(state_part) {
    Some((bit, inner_order)) => {
      let current = if is_peer { cond.peer } else { cond.group }
      let next = match current {
        Some((existing_name, existing_bits)) => {
          if existing_name != rel_name {
            return None
          }
          Some((rel_name, existing_bits | bit))
        }
        None => Some((rel_name, bit))
      }
      if is_peer {
        cond.peer = next
      } else {
        cond.group = next
      }
      Some({ order, unit: 0, value: inner_order.to_int64(), name: rel_name, })
    }
    None => None
  }
}

///|
fn parse_bracket_len_px(name : String) -> Double? {
  match unwrap_bracket(name) {
    Some(raw) => {
      let px = parse_css_length_px(raw)
      if !px.is_nan() {
        Some(px)
      } else {
        None
      }
    }
    None => None
  }
}

///|
/// Parse one variant token into `cond` and return its Tailwind v4 `RankKey`.
fn parse_variant(v_view : StringView, cond : VariantCondition) -> RankKey? {
  let vidx = bsearch_sv_kv2_idx(simple_variant_table, v_view)
  if vidx >= 0 {
    let (_, action, rank) = simple_variant_table[vidx]
    match action {
      ChildScope(s) => cond.child_scope = s
      State(bit) => cond.states = cond.states | bit
      NotState(bit) => cond.not_states = cond.not_states | bit
      Pos(bit) => cond.position = cond.position | bit
      Pseudo(ps) => cond.extra_pseudos.push(ps)
      AtRule(r) => cond.at_rules.push(r)
      Dark(b) => cond.dark = Some(b)
      Rtl(b) => cond.rtl = Some(b)
      ReduceMotion(b) => cond.reduce_motion = Some(b)
      ContrastMore(b) => cond.contrast_more = Some(b)
      Landscape(b) => cond.landscape = Some(b)
      Flag(ForcedColors) => cond.forced_colors = true
      Flag(PrintMedia) => cond.print_media = true
      Flag(StartingStyle) => cond.starting_style = true
    }
    return Some(RankKey::simple(rank))
  }
  let v = v_view.to_owned()
  if starts_with(v, "[") && ends_with(v, "]") {
    return match unwrap_bracket(v) {
      Some(raw) => {
        let trimmed = raw.trim().to_owned()
        if starts_with(trimmed, "@") {
          cond.at_rules.push(trimmed)
          Some({ order: 66, unit: 0, value: 0L, name: trimmed, })
        } else {
          cond.arbitrary_variants.push(trimmed)
          Some({ order: 65, unit: 0, value: 0L, name: trimmed, })
        }
      }
      None => None
    }
  }
  if starts_with(v, "supports-[") && ends_with(v, "]") {
    return parse_supports_variant(false, slice_after(v, "supports-"), cond)
  }
  if starts_with(v, "not-supports-[") && ends_with(v, "]") {
    return parse_supports_variant(true, slice_after(v, "not-supports-"), cond)
  }
  if starts_with(v, "not-") && v.length() > 4 {
    let rest = v_view.clamped_view(start=4)
    match parse_state_bit_for_rel(rest) {
      Some((bit, _)) => cond.not_states = cond.not_states | bit
      None => ()
    }
    return match variant_pseudo_for_simple(rest) {
      Some(ps) => {
        cond.extra_pseudos.push(":not(\{ps})")
        Some({ order: 18, unit: 0, value: 0L, name: ps, })
      }
      None => None
    }
  }
  if starts_with(v, "has-") && v.length() > 4 {
    let rest = v_view.clamped_view(start=4)
    return match variant_pseudo_for_simple(rest) {
      Some(ps) => {
        cond.extra_pseudos.push(":has(\{ps})")
        Some({ order: 19, unit: 0, value: 0L, name: ps, })
      }
      None => None
    }
  }
  if starts_with(v, "in-data-[") && ends_with(v, "]") {
    return match unwrap_bracket(slice_after(v, "in-data-")) {
      Some(raw) => {
        let sel = match raw.split_once("=") {
          Some((kk, vv)) =>
            "[data-\{kk.trim().to_owned()}=\"\{vv.trim().to_owned()}\"]"
          None => "[data-\{raw.trim().to_owned()}]"
        }
        cond.ancestor_selectors.push(sel)
        Some({ order: 3, unit: 1, value: 0L, name: sel, })
      }
      None => None
    }
  }
  if strip_prefix_str(v, "in-data-") is Some(name) && name.length() > 0 {
    let sel = "[data-\{name}]"
    cond.ancestor_selectors.push(sel)
    return Some({ order: 3, unit: 1, value: 0L, name: sel, })
  }
  if starts_with(v, "in-") && v.length() > 3 {
    let rest = v_view.clamped_view(start=3)
    return match variant_pseudo_for_simple(rest) {
      Some(ps) => {
        cond.ancestor_selectors.push(ps)
        Some({ order: 3, unit: 0, value: 0L, name: ps, })
      }
      None => None
    }
  }
  if strip_prefix_str(v, "nth-last-") is Some(rest) && rest.length() > 0 {
    return parse_nth_variant(true, rest, cond)
  }
  if strip_prefix_str(v, "nth-") is Some(rest) && rest.length() > 0 {
    return parse_nth_variant(false, rest, cond)
  }
  if starts_with(v, "aria-[") && ends_with(v, "]") {
    return parse_attr_variant(true, slice_after(v, "aria-"), cond)
  }
  if starts_with(v, "data-[") && ends_with(v, "]") {
    return parse_attr_variant(false, slice_after(v, "data-"), cond)
  }
  if strip_prefix_str(v, "data-") is Some(name) && name.length() > 0 {
    cond.data_attrs.push((name, None))
    return Some({ order: 46, unit: 0, value: 0L, name, })
  }
  if strip_prefix_str(v, "group-") is Some(rest) && rest.length() > 0 {
    return parse_rel_variant(false, rest, cond)
  }
  if strip_prefix_str(v, "peer-") is Some(rest) && rest.length() > 0 {
    return parse_rel_variant(true, rest, cond)
  }
  if strip_prefix_str(v, "@") is Some(rest) && rest.length() > 0 {
    let (size_part, container_name) = split_rel_name(rest)
    let (is_max, cname) = match strip_prefix_str(size_part, "max-") {
      Some(n) => (true, n)
      None => (false, size_part)
    }
    let cw = match @tokens.container_px(cname) {
      Some(w) => w
      None =>
        match parse_bracket_len_px(cname) {
          Some(w) => w
          None => return None
        }
    }
    let thou = (cw * 1000.0).round().to_int64()
    if container_name.length() > 0 {
      cond.container_queries.push({
        name: container_name,
        min_width: if is_max {
          None
        } else {
          Some(cw)
        },
        max_width: if is_max {
          Some(cw)
        } else {
          None
        },
      })
      return Some({
        order: 49,
        unit: if is_max {
          0
        } else {
          1
        },
        value: if is_max {
          -thou
        } else {
          thou
        },
        name: container_name,
      })
    } else if is_max {
      cond.container_max_width = Some(
        match cond.container_max_width {
          Some(cur) => cur.min(cw)
          None => cw
        },
      )
      return Some({ order: 49, unit: 0, value: -thou, name: "", })
    } else {
      cond.container_min_width = Some(
        match cond.container_min_width {
          Some(cur) => cur.max(cw)
          None => cw
        },
      )
      return Some({ order: 49, unit: 1, value: thou, name: "", })
    }
  }
  let (is_max, bname) = match strip_prefix_str(v, "max-") {
    Some(n) => (true, n)
    None =>
      match strip_prefix_str(v, "min-") {
        Some(n) => (false, n)
        None => (false, v)
      }
  }
  let bw = match @tokens.breakpoint_px(bname) {
    Some(w) => w
    None =>
      match parse_bracket_len_px(bname) {
        Some(w) => w
        None => return None
      }
  }
  let thou = (bw * 1000.0).round().to_int64()
  if is_max {
    cond.max_width = Some(
      match cond.max_width {
        Some(cur) => cur.min(bw)
        None => bw
      },
    )
    Some({ order: 50, unit: 2, value: -thou, name: "", })
  } else {
    cond.min_width = Some(
      match cond.min_width {
        Some(cur) => cur.max(bw)
        None => bw
      },
    )
    Some({ order: 51, unit: 2, value: thou, name: "", })
  }
}
