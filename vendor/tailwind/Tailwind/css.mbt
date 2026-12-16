/// - **Overlay**: builder-values — Standard Tailwind v4 CSS selector/at-rule emission (`to_css_rules`) and deduplicated `TailwindSheet` stylesheet collector.

///|
/// Bit `cu` (`cu < 64`) set when `cu` must be escaped in a CSS class selector.
const CSS_ESCAPE_MASK_LO : UInt64 = 0xFC00DFFF00000000UL

///|
/// Bit `cu - 64` (`64 <= cu < 128`) set when `cu` must be escaped.
const CSS_ESCAPE_MASK_HI : UInt64 = 0x6800000078000001UL

///|
/// `true` for the ASCII punctuation / whitespace units that need a backslash
/// escape in a CSS class selector:
/// `: / [ ] ( ) # % . ! @ , = \ space " ' + * & > < ~ $ ^ { } ; ?`.
/// One bitmask test instead of a 29-way comparison chain.
#inline
fn needs_css_escape(cu : UInt16) -> Bool {
  let c = cu.to_int()
  if c < 64 {
    ((CSS_ESCAPE_MASK_LO >> c) & 1UL) != 0UL
  } else if c < 128 {
    ((CSS_ESCAPE_MASK_HI >> (c - 64)) & 1UL) != 0UL
  } else {
    false
  }
}

///|
/// Escape a Tailwind utility token into a valid CSS class identifier (without leading `.`).
pub fn css_escape_class(token : StringView) -> String {
  let len = token.length()
  if len == 0 {
    return ""
  }
  let c0 = token.unsafe_get(0)
  let mut any_escape = c0 >= 48 && c0 <= 57
  if !any_escape {
    let mut i = 0
    while i < len {
      if needs_css_escape(token.unsafe_get(i)) {
        any_escape = true
        break
      }
      i = i + 1
    }
  }
  if !any_escape {
    return token.to_owned()
  }
  let buf = StringBuilder()
  let mut idx = 0
  for c in token {
    let cu = c.to_int().to_uint16()
    if idx == 0 && c >= '0' && c <= '9' {
      buf.write_string("\\3")
      buf.write_char(c)
      buf.write_char(' ')
    } else if needs_css_escape(cu) {
      buf.write_char('\\')
      buf.write_char(c)
    } else {
      buf.write_char(c)
    }
    idx = idx + 1
  }
  buf.to_string()
}

///|
fn write_state_pseudos(buf : StringBuilder, states : UInt32) -> Unit {
  if (states & TW_STATE_EMPTY) != 0U {
    buf.write_string(":empty")
  }
  if (states & TW_STATE_REQUIRED) != 0U {
    buf.write_string(":required")
  }
  if (states & TW_STATE_READ_ONLY) != 0U {
    buf.write_string(":read-only")
  }
  if (states & TW_STATE_PLACEHOLDER_SHOWN) != 0U {
    buf.write_string(":placeholder-shown")
  }
  if (states & TW_STATE_AUTOFILL) != 0U {
    buf.write_string(":autofill")
  }
  if (states & TW_STATE_CHECKED) != 0U {
    buf.write_string(":checked")
  }
  if (states & TW_STATE_INDETERMINATE) != 0U {
    buf.write_string(":indeterminate")
  }
  if (states & TW_STATE_SELECTED) != 0U {
    buf.write_string("[data-selected]")
  }
  if (states & TW_STATE_FOCUS_WITHIN) != 0U {
    buf.write_string(":focus-within")
  }
  if (states & TW_STATE_HOVERED) != 0U {
    buf.write_string(":hover")
  }
  if (states & TW_STATE_FOCUSED) != 0U {
    buf.write_string(":focus")
  }
  if (states & TW_STATE_FOCUS_VISIBLE) != 0U {
    buf.write_string(":focus-visible")
  }
  if (states & TW_STATE_PRESSED) != 0U {
    buf.write_string(":active")
  }
  if (states & TW_STATE_DISABLED) != 0U {
    buf.write_string(":disabled")
  }
  if (states & TW_STATE_INERT) != 0U {
    buf.write_string(":is([inert], [inert] *)")
  }
  if (states & TW_STATE_EXPANDED) != 0U {
    buf.write_string("[aria-expanded=\"true\"]")
  }
  if (states & TW_STATE_ARIA_PRESSED) != 0U {
    buf.write_string("[aria-pressed=\"true\"]")
  }
  if (states & TW_STATE_BUSY) != 0U {
    buf.write_string("[aria-busy=\"true\"]")
  }
  if (states & TW_STATE_INVALID) != 0U {
    buf.write_string(":invalid")
  }
  if (states & TW_STATE_OPEN) != 0U {
    buf.write_string(":is([open], :popover-open, [data-open])")
  }
  if (states & TW_STATE_WINDOW_INACTIVE) != 0U {
    buf.write_string("[data-window-inactive]")
  }
}

///|
fn build_selector(
  base : String,
  cond : VariantCondition,
  child_combinator : Bool,
  dark_strategy~ : DarkStrategy = DarkStrategy::ClassLegacy,
) -> String {
  let buf = StringBuilder()
  match dark_strategy {
    ClassLegacy =>
      if cond.dark is Some(true) {
        buf.write_string(".dark ")
      } else if cond.dark is Some(false) {
        buf.write_string(":root:not(.dark) ")
      }
    ClassWhere | Media => ()
  }
  match cond.rtl {
    Some(true) => buf.write_string("[dir=\"rtl\"] ")
    Some(false) => buf.write_string("[dir=\"ltr\"] ")
    None => ()
  }
  for anc in cond.ancestor_selectors {
    buf.write_string(":where(")
    buf.write_string(anc)
    buf.write_string(") ")
  }
  match cond.group {
    Some((gname, gstates)) => {
      let gsel = if gname.length() > 0 {
        ".group\\/" + css_escape_class(gname)
      } else {
        ".group"
      }
      buf.write_string(gsel)
      write_state_pseudos(buf, gstates)
      buf.write_string(" ")
    }
    None => ()
  }
  for pair in cond.group_selectors {
    let (gname, sel) = pair
    let gsel = if gname.length() > 0 {
      ".group\\/" + css_escape_class(gname)
    } else {
      ".group"
    }
    buf.write_string(gsel)
    buf.write_string(":is(")
    buf.write_string(sel)
    buf.write_string(") ")
  }
  match cond.peer {
    Some((pname, pstates)) => {
      let psel = if pname.length() > 0 {
        ".peer\\/" + css_escape_class(pname)
      } else {
        ".peer"
      }
      buf.write_string(psel)
      write_state_pseudos(buf, pstates)
      buf.write_string(" ~ ")
    }
    None => ()
  }
  for pair in cond.peer_selectors {
    let (pname, sel) = pair
    let psel = if pname.length() > 0 {
      ".peer\\/" + css_escape_class(pname)
    } else {
      ".peer"
    }
    buf.write_string(psel)
    buf.write_string(":is(")
    buf.write_string(sel)
    buf.write_string(") ~ ")
  }
  buf.write_string(base)
  write_state_pseudos(buf, cond.states)
  if (cond.not_states & TW_STATE_DISABLED) != 0U &&
    (cond.states & TW_STATE_INTERACTION) == 0U &&
    !cond.extra_pseudos.contains(":not(:disabled)") {
    buf.write_string(":enabled")
  }
  if (cond.position & TW_POS_FIRST) != 0U {
    buf.write_string(":first-child")
  }
  if (cond.position & TW_POS_LAST) != 0U {
    buf.write_string(":last-child")
  }
  if (cond.position & TW_POS_ONLY) != 0U {
    buf.write_string(":only-child")
  }
  if (cond.position & TW_POS_ODD) != 0U {
    buf.write_string(":nth-child(odd)")
  }
  if (cond.position & TW_POS_EVEN) != 0U {
    buf.write_string(":nth-child(even)")
  }
  for pair in cond.data_attrs {
    let (k, exp) = pair
    match exp {
      Some(v) => buf.write_string("[data-\{k}=\"\{v}\"]")
      None => buf.write_string("[data-\{k}]")
    }
  }
  for pair in cond.aria_attrs {
    let (k, exp) = pair
    match exp {
      Some(v) => buf.write_string("[aria-\{k}=\"\{v}\"]")
      None => buf.write_string("[aria-\{k}]")
    }
  }
  for ep in cond.extra_pseudos {
    buf.write_string(ep)
  }
  let mut sel = buf.to_string()
  for arb in cond.arbitrary_variants {
    if arb.contains("&") {
      sel = arb.replace(old="&", new=sel)
    } else {
      sel = "\{sel}\{arb}"
    }
  }
  match dark_strategy {
    ClassWhere =>
      if cond.dark is Some(true) {
        sel = "\{sel}:where(.dark, .dark *)"
      } else if cond.dark is Some(false) {
        sel = "\{sel}:where(:not(.dark, .dark *))"
      }
    ClassLegacy | Media => ()
  }
  if cond.child_scope == 1 {
    sel = "\{sel} > *"
  } else if cond.child_scope == 2 {
    sel = "\{sel} *"
  }
  if child_combinator {
    sel = ":where(\{sel} > :not(:last-child))"
  }
  sel
}

///|
fn write_rule_css(
  out : StringBuilder,
  rule : CompiledRule,
  sel_base : String,
  design : DesignSystemSpec,
  dark_strategy~ : DarkStrategy = DarkStrategy::ClassLegacy,
  hover_media~ : Bool = false,
) -> Bool {
  let imp = if rule.important { " !important" } else { "" }
  let mut has_child_comb = false
  let mut has_props = false
  for d in rule.decls {
    if is_child_combinator_decl(d) {
      has_child_comb = true
    }
    if decl_emits_css(d) {
      has_props = true
    }
  }
  if !has_props {
    return false
  }
  let cond = rule.cond
  let mut closers = 0
  // Stream wrapper at-rules from outermost to innermost into `out`
  if cond.print_media {
    out.write_string("@media print { ")
    closers = closers + 1
  }
  if cond.forced_colors {
    out.write_string("@media (forced-colors: active) { ")
    closers = closers + 1
  }
  match cond.contrast_more {
    Some(true) => {
      out.write_string("@media (prefers-contrast: more) { ")
      closers = closers + 1
    }
    Some(false) => {
      out.write_string("@media (prefers-contrast: less) { ")
      closers = closers + 1
    }
    None => ()
  }
  match cond.reduce_motion {
    Some(true) => {
      out.write_string("@media (prefers-reduced-motion: reduce) { ")
      closers = closers + 1
    }
    Some(false) => {
      out.write_string("@media (prefers-reduced-motion: no-preference) { ")
      closers = closers + 1
    }
    None => ()
  }
  match cond.landscape {
    Some(true) => {
      out.write_string("@media (orientation: landscape) { ")
      closers = closers + 1
    }
    Some(false) => {
      out.write_string("@media (orientation: portrait) { ")
      closers = closers + 1
    }
    None => ()
  }
  match cond.max_width {
    Some(w) => {
      out.write_string("@media (max-width: ")
      out.write_string(w.to_string())
      out.write_string("px) { ")
      closers = closers + 1
    }
    None => ()
  }
  match cond.min_width {
    Some(w) => {
      out.write_string("@media (min-width: ")
      out.write_string(w.to_string())
      out.write_string("px) { ")
      closers = closers + 1
    }
    None => ()
  }
  match cond.container_max_width {
    Some(w) => {
      out.write_string("@container (max-width: ")
      out.write_string(w.to_string())
      out.write_string("px) { ")
      closers = closers + 1
    }
    None => ()
  }
  match cond.container_min_width {
    Some(w) => {
      out.write_string("@container (min-width: ")
      out.write_string(w.to_string())
      out.write_string("px) { ")
      closers = closers + 1
    }
    None => ()
  }
  let mut ci = cond.container_queries.length() - 1
  while ci >= 0 {
    let cq = cond.container_queries[ci]
    match cq.max_width {
      Some(w) => {
        out.write_string("@container ")
        if cq.name.length() > 0 {
          out.write_string(cq.name)
          out.write_char(' ')
        }
        out.write_string("(max-width: ")
        out.write_string(w.to_string())
        out.write_string("px) { ")
        closers = closers + 1
      }
      None => ()
    }
    match cq.min_width {
      Some(w) => {
        out.write_string("@container ")
        if cq.name.length() > 0 {
          out.write_string(cq.name)
          out.write_char(' ')
        }
        out.write_string("(min-width: ")
        out.write_string(w.to_string())
        out.write_string("px) { ")
        closers = closers + 1
      }
      None => ()
    }
    ci = ci - 1
  }
  match dark_strategy {
    Media =>
      if cond.dark is Some(true) {
        out.write_string("@media (prefers-color-scheme: dark) { ")
        closers = closers + 1
      } else if cond.dark is Some(false) {
        out.write_string("@media (prefers-color-scheme: light) { ")
        closers = closers + 1
      }
    ClassLegacy | ClassWhere => ()
  }
  if cond.starting_style {
    out.write_string("@starting-style { ")
    closers = closers + 1
  }
  let mut ai = cond.at_rules.length() - 1
  while ai >= 0 {
    out.write_string(cond.at_rules[ai])
    out.write_string(" { ")
    closers = closers + 1
    ai = ai - 1
  }
  if hover_media && (cond.states & TW_STATE_HOVERED) != 0U {
    out.write_string("@media (hover: hover) { ")
    closers = closers + 1
  }
  let selector = build_selector(sel_base, cond, has_child_comb, dark_strategy~)
  out.write_string(selector)
  out.write_string(" { ")
  let mut wrote = false
  for d in rule.decls {
    wrote = write_css_decl(out, d, design, imp, wrote)
  }
  out.write_string(" }")
  for _c = 0; _c < closers; _c = _c + 1 {
    out.write_string(" }")
  }
  true
}

///|
fn render_rule_css(
  rule : CompiledRule,
  sel_base : String,
  design : DesignSystemSpec,
  dark_strategy~ : DarkStrategy = DarkStrategy::ClassLegacy,
  hover_media~ : Bool = false,
) -> String? {
  let buf = StringBuilder()
  if write_rule_css(buf, rule, sel_base, design, dark_strategy~, hover_media~) {
    Some(buf.to_string())
  } else {
    None
  }
}

///|
/// Emit standard Tailwind v4 CSS rules (with escaped utility class selectors) for all rules in `self`.
pub fn CompiledClassList::to_css_rules(
  self : CompiledClassList,
  design~ : DesignSystemSpec = default_design_system(),
) -> Array[String] {
  let out : Array[String] = []
  for rule in self.rules {
    let sel_base = "." + css_escape_class(rule.raw_token)
    match render_rule_css(rule, sel_base, design) {
      Some(block) => out.push(block)
      None => ()
    }
  }
  out
}

///|
/// Emit a CSS stylesheet targeting a custom `selector_class` for all rules in `self`.
pub fn CompiledClassList::to_css_for_selector(
  self : CompiledClassList,
  selector_class : StringView,
  design~ : DesignSystemSpec = default_design_system(),
) -> String {
  let sel_base = if selector_class.has_prefix(".") {
    selector_class.to_owned()
  } else {
    "." + selector_class.to_owned()
  }
  let out = StringBuilder()
  for rule in self.rules {
    if write_rule_css(out, rule, sel_base, design) {
      out.write_char('\n')
    }
  }
  out.to_string()
}

///|
/// Deduplicated Tailwind v4 stylesheet collector emitting deterministic cascade-ordered CSS rules.
pub struct TailwindSheet {
  compiler : TailwindCompiler
  seen : Map[String, CompiledRule]
  tokens : Array[String]
}

///|
/// Construct an empty `TailwindSheet` configured with `design`.
pub fn TailwindSheet::new(
  design~ : DesignSystemSpec = default_design_system(),
) -> TailwindSheet {
  { compiler: TailwindCompiler::new(design~), seen: Map([]), tokens: [], }
}

///|
/// Add all rules from a `CompiledClassList` into this sheet, deduplicating by raw utility token.
pub fn TailwindSheet::add_compiled(
  self : TailwindSheet,
  compiled : CompiledClassList,
) -> Unit {
  for rule in compiled.rules {
    if !self.seen.contains(rule.raw_token) {
      self.seen[rule.raw_token] = rule
      self.tokens.push(rule.raw_token)
    }
  }
}

///|
/// Compile and add all utility tokens from `classes` into this sheet, deduplicating by raw utility token.
pub fn TailwindSheet::add_classes(
  self : TailwindSheet,
  classes : StringView,
) -> Unit {
  let compiled = self.compiler.compile(classes)
  self.add_compiled(compiled)
}

///|
/// Return the number of unique compiled utility rules currently collected in this sheet.
pub fn TailwindSheet::rule_count(self : TailwindSheet) -> Int32 {
  self.seen.length()
}

///|
/// Remove all collected rules from this sheet.
pub fn TailwindSheet::clear(self : TailwindSheet) -> Unit {
  self.seen.clear()
  self.tokens.clear()
}

///|
#valtype
priv struct SheetEntry {
  rule : CompiledRule
  layer : Int32
}

///|
fn append_used_keyframes(
  out : StringBuilder,
  entries : Array[SheetEntry],
) -> Unit {
  let mut has_spin = false
  let mut has_ping = false
  let mut has_pulse = false
  let mut has_bounce = false
  for entry in entries {
    let r = entry.rule
    for d in r.decls {
      match d {
        SetAnimation(a) =>
          if a.has_prefix("spin ") {
            has_spin = true
          } else if a.has_prefix("ping ") {
            has_ping = true
          } else if a.has_prefix("pulse ") {
            has_pulse = true
          } else if a.has_prefix("bounce ") {
            has_bounce = true
          }
        _ => ()
      }
    }
  }
  if has_spin {
    out.write_string("@keyframes spin { to { transform: rotate(360deg); } }\n")
  }
  if has_ping {
    out.write_string(
      "@keyframes ping { 75%, 100% { transform: scale(2); opacity: 0; } }\n",
    )
  }
  if has_pulse {
    out.write_string("@keyframes pulse { 50% { opacity: 0.5; } }\n")
  }
  if has_bounce {
    out.write_string(
      "@keyframes bounce { 0%, 100% { transform: translateY(-25%); animation-timing-function: cubic-bezier(0.8, 0, 1, 1); } 50% { transform: none; animation-timing-function: cubic-bezier(0, 0, 0.2, 1); } }\n",
    )
  }
}

///|
/// Emit a deterministic, cascade-sorted CSS stylesheet for all collected utility classes.
/// When `include_theme_vars` is `true`, prepends the design system's CSS custom-properties block.
pub fn TailwindSheet::to_css(
  self : TailwindSheet,
  include_theme_vars~ : Bool = false,
) -> String {
  self.to_css_with_options({
    ..TailwindSheetOptions::default(),
    include_theme_vars,
  })
}

///|
/// Emit a deterministic, cascade-sorted CSS stylesheet configured by `options`
/// (`@layer`, `@property`, dark strategy, hover media, and shorthand-before-longhand ordering).
pub fn TailwindSheet::to_css_with_options(
  self : TailwindSheet,
  options : TailwindSheetOptions,
) -> String {
  let entries : Array[SheetEntry] = Array(capacity=self.tokens.length())
  for tok in self.tokens {
    match self.seen.get(tok) {
      Some(r) => entries.push({ rule: r, layer: rule_property_layer(r), })
      None => ()
    }
  }
  // Tailwind v4 cascade sort: non-important before important, VariantRank, shorthand-before-longhand layer, then token lexicographic
  entries.sort_by(fn(ea, eb) {
    let a = ea.rule
    let b = eb.rule
    if a.important != b.important {
      if a.important {
        1
      } else {
        -1
      }
    } else {
      let rc = a.rank.compare(b.rank)
      if rc != 0 {
        rc
      } else {
        let lc = ea.layer.compare(eb.layer)
        if lc != 0 {
          lc
        } else {
          a.raw_token.compare(b.raw_token)
        }
      }
    }
  })
  let design = self.compiler.design()
  // Pre-size for the typical ~100 bytes per emitted rule (fewer grow + copy
  // rounds on large sheets; the output is unchanged).
  let out = StringBuilder(capacity=entries.length() * 128)
  if options.use_layers {
    out.write_string("@layer theme, base, components, utilities;\n")
  }
  if options.include_theme_vars {
    let vars = design.to_css_variables_stylesheet()
    if options.use_layers {
      out.write_string("@layer theme {\n")
      out.write_string(vars)
      out.write_string("}\n")
    } else {
      out.write_string(vars)
      out.write_string("\n")
    }
  }
  if options.include_preflight {
    if options.use_layers {
      out.write_string("@layer base {\n")
      out.write_string(TW_PREFLIGHT_CSS)
      out.write_string("\n}\n")
    } else {
      out.write_string(TW_PREFLIGHT_CSS)
      out.write_string("\n")
    }
  }
  if options.use_layers {
    out.write_string("@layer utilities {\n")
  }
  for entry in entries {
    let rule = entry.rule
    let sel_base = "." + css_escape_class(rule.raw_token)
    if write_rule_css(
        out,
        rule,
        sel_base,
        design,
        dark_strategy=options.dark_strategy,
        hover_media=options.hover_media,
      ) {
      out.write_char('\n')
    }
  }
  if options.use_layers {
    out.write_string("}\n")
  }
  if options.include_properties {
    out.write_string(TW_AT_PROPERTIES)
  }
  append_used_keyframes(out, entries)
  out.to_string()
}
