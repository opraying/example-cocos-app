///|
/// Whitebox parity tests for the parser / resolver / CSS hot paths: each
/// optimized helper is compared against a verbatim copy of its previous
/// implementation (`ref_*`) over table keys and a generated corpus.

///|
/// Deterministic token corpus built from every prefix / keyword table plus a
/// spread of values, signs, variants and important markers.
fn parity_corpus() -> Array[String] {
  let out : Array[String] = []
  let values = [
    "0", "1", "2.5", "4", "12", "px", "auto", "full", "1/2", "2/3", "screen", "[13px]",
    "[2rem]", "[50%]", "[calc(100%-2px)]", "safe", "safe-0", "none", "red-500", "blue-600/50",
    "[#123456]", "(--my-var)", "(length:--x)", "sm", "lg", "xl", "2xl", "100", "50",
    "fit", "min", "max", "dvh", "prose", "x-4", "y-2", "tight", "inherit", "current",
    "transparent", "white", "[1.5em]",
  ]
  let prefixes : Array[String] = []
  for i in 0..<length_prop_table.length() {
    prefixes.push(length_prop_table[i].0)
  }
  for i in 0..<size_prop_table.length() {
    prefixes.push(size_prop_table[i].0)
  }
  for i in 0..<grid_pos_table.length() {
    prefixes.push(grid_pos_table[i].0)
  }
  for i in 0..<pct_filter_table.length() {
    prefixes.push(pct_filter_table[i].0)
  }
  for i in 0..<translate_prefix_table.length() {
    prefixes.push(translate_prefix_table[i].0)
  }
  for i in 0..<border_prefix_table.length() {
    prefixes.push(border_prefix_table[i].0)
  }
  for i in 0..<rounded_prefix_table.length() {
    prefixes.push(rounded_prefix_table[i].0)
  }
  for i in 0..<scroll_spacing_prefixes.length() {
    prefixes.push(scroll_spacing_prefixes[i].0)
  }
  for
    p in [
      "bg-", "text-", "font-", "leading-", "tracking-", "shadow-", "ring-", "ring-offset-",
      "outline-", "outline-offset-", "opacity-", "z-", "order-", "rotate-", "scale-",
      "scale-x-", "skew-x-", "hue-rotate-", "underline-offset-", "decoration-", "from-",
      "via-", "to-", "fill-", "stroke-", "blur-", "backdrop-blur-", "duration-",
      "delay-", "ease-", "aspect-", "columns-", "line-clamp-", "grid-cols-", "grid-rows-",
      "divide-x-", "divide-y-", "border-", "rounded-", "inset-shadow-", "inset-ring-",
      "drop-shadow-", "accent-", "caret-", "basis-", "shrink-", "grow-", "flex-",
    ] {
    prefixes.push(p)
  }
  for p in prefixes {
    for v in values {
      out.push(p + v)
      out.push("-" + p + v)
    }
  }
  for i in 0..<keyword_utility_table.length() {
    out.push(keyword_utility_table[i].0)
  }
  for i in 0..<special_keyword_table.length() {
    out.push(special_keyword_table[i].0)
  }
  for i in 0..<keyword_multi_table.length() {
    out.push(keyword_multi_table[i].0)
  }
  for i in 0..<bare_utility_table.length() {
    out.push(bare_utility_table[i].0)
    out.push("-" + bare_utility_table[i].0)
    out.push(bare_utility_table[i].0 + "!")
  }
  let utils = [
    "bg-blue-500", "p-4", "text-sm", "font-mono", "font-[Inter,ui-sans-serif]", "ring-2",
    "opacity-50", "w-1/2", "translate-x-1/2", "@container/card", "group/card", "peer/input",
    "group", "peer", "[mask-type:luminance]", "[--brand:#ff0000]", "shadow-[4px_4px_0px_0px_#000000]",
  ]
  let variants = [
    "hover", "focus", "focus-visible", "active", "disabled", "dark", "sm", "md",
    "lg", "xl", "2xl", "max-md", "@md", "@max-lg/card", "group-hover", "group-hover/card",
    "peer-checked/input", "first", "last", "odd", "even", "rtl", "ltr", "motion-reduce",
    "print", "aria-expanded", "data-[state=open]", "[&>*]", "*", "not-first", "has-checked",
    "supports-grid", "starting", "landscape", "contrast-more", "forced-colors", "placeholder",
    "file", "open", "window-inactive",
  ]
  for v in variants {
    for u in utils {
      out.push(v + ":" + u)
    }
    out.push("dark:" + v + ":p-2!")
  }
  for i in 0..<simple_variant_table.length() {
    out.push(simple_variant_table[i].0 + ":bg-red-500")
  }
  out
}

///|
/// Pre-optimization keyword lookup (four binary searches).
fn ref_parse_keyword_utility(u : StringView) -> Array[TwDecl]? {
  match bsearch_sv_kv(keyword_utility_table, u) {
    Some(decl) => return Some([decl])
    None => ()
  }
  match bsearch_sv_kv(special_keyword_table, u) {
    Some(sp) =>
      return Some([
        match sp {
          AspectAuto => SetAspectRatio(None)
          BgConic => SetGradientKind(Some(GradientKindSpec::Conic))
          BgNone => SetGradientKind(None)
          BgRadial => SetGradientKind(Some(GradientKindSpec::Radial))
          GridColsNone => SetGridCols(None)
          GridColsSubgrid => SetGridColsSubgrid
          GridRowsNone => SetGridRows(None)
          GridRowsSubgrid => SetGridRowsSubgrid
          InsetShadowNone => SetInsetShadow([])
          ShadowNone => SetShadow([])
          TransformNone => SetTransformNone
        },
      ])
    None => ()
  }
  match bsearch_sv_kv(keyword_multi_table, u) {
    Some(mk) =>
      return Some(
        match mk {
          BreakNormal => [SetOverflowWrap("normal"), SetWordBreak("normal")]
          Flex1 =>
            [
              SetFlexGrow(1.0),
              SetFlexShrink(1.0),
              SetFlexBasis(CssLength::Percent(0.0)),
            ]
          FlexAuto =>
            [
              SetFlexGrow(1.0),
              SetFlexShrink(1.0),
              SetFlexBasis(CssLength::Auto),
            ]
          FlexInitial =>
            [
              SetFlexGrow(0.0),
              SetFlexShrink(1.0),
              SetFlexBasis(CssLength::Auto),
            ]
          FlexNone =>
            [
              SetFlexGrow(0.0),
              SetFlexShrink(0.0),
              SetFlexBasis(CssLength::Auto),
            ]
          TransitionNone =>
            [SetTransitionProperty("none"), SetTransition(0.0, 0.0, None)]
          Truncate =>
            [
              SetTruncate(true),
              SetNumberOfLines(1),
              SetEllipsize(EllipsizeMode::Tail),
              SetWhiteSpace(WhiteSpace::Nowrap),
              SetOverflow(OverflowMode::Hidden),
            ]
        },
      )
    None => ()
  }
  match u.strip_prefix("@container/") {
    Some(cname) if cname.length() > 0 => Some([SetContainer(cname.to_owned())])
    _ => None
  }
}

///|
/// Pre-optimization bare-utility lookup (binary search).
fn ref_parse_bare_utility(
  design : DesignSystemSpec,
  u : StringView,
) -> Array[TwDecl]? {
  match bsearch_sv_kv(bare_utility_table, u) {
    None => None
    Some(Fixed(decl)) => Some([decl])
    Some(Default(Outline)) => Some([SetOutlineWidth(1.0)])
    Some(Default(Shadow)) =>
      Some([SetShadow(design.resolve_shadow("").unwrap_or([]))])
    Some(BorderWidth(mask)) => {
      let def_bw = design.tokens.border_widths.get("default").unwrap_or(1.0)
      Some([SetBorderWidth(mask, def_bw)])
    }
    Some(CornerRadius(mask)) => {
      let def_r = design.tokens.radii.get("sm").unwrap_or(4.0)
      Some([SetCornerRadius(mask, def_r)])
    }
    Some(Transition(prop)) => {
      let def_dur = design.tokens.durations.get("normal").unwrap_or(150.0)
      Some([SetTransitionProperty(prop), SetTransition(def_dur, 0.0, None)])
    }
  }
}

///|
/// Pre-optimization prefix scan (`for entry in table`).
#inline(never)
fn[V] ref_match_prefix_table(
  table : ReadOnlyArray[(String, V)],
  u : String,
) -> (V, String)? {
  if u.length() == 0 {
    return None
  }
  let c0 = u.unsafe_get(0)
  for entry in table {
    let pre = entry.0
    if pre.unsafe_get(0) == c0 && u.has_prefix(pre) {
      return Some((entry.1, u.clamped_view(start=pre.length()).to_owned()))
    }
  }
  None
}

///|
fn ref_needs_css_escape(cu : UInt16) -> Bool {
  cu == 58 || // ':'
  cu == 47 || // '/'
  cu == 91 || // '['
  cu == 93 || // ']'
  cu == 40 || // '('
  cu == 41 || // ')'
  cu == 35 || // '#'
  cu == 37 || // '%'
  cu == 46 || // '.'
  cu == 33 || // '!'
  cu == 64 || // '@'
  cu == 44 || // ','
  cu == 61 || // '='
  cu == 92 || // '\\'
  cu == 32 || // ' '
  cu == 34 || // '"'
  cu == 39 || // '\''
  cu == 43 || // '+'
  cu == 42 || // '*'
  cu == 38 || // '&'
  cu == 62 || // '>'
  cu == 60 || // '<'
  cu == 126 || // '~'
  cu == 36 || // '$'
  cu == 94 || // '^'
  cu == 123 || // '{'
  cu == 125 || // '}'
  cu == 59 || // ';'
  cu == 63 // '?'
}

///|
fn wb_parse_keyword_utility(u : StringView, head : Int32) -> Array[TwDecl]? {
  let out : Array[TwDecl] = []
  if parse_keyword_utility_into(u, head, out) {
    Some(out)
  } else {
    None
  }
}

///|
fn wb_parse_bare_utility(
  design : DesignSystemSpec,
  head : Int32,
) -> Array[TwDecl]? {
  let out : Array[TwDecl] = []
  if parse_bare_utility_into(design, head, out) {
    Some(out)
  } else {
    None
  }
}

///|
fn[V] wb_match_prefix_table(
  table : ReadOnlyArray[(String, V)],
  u : String,
) -> (V, String)? {
  let idx = match_prefix_table_idx(table, u)
  if idx >= 0 {
    let entry = table[idx]
    Some((entry.1, u.clamped_view(start=entry.0.length()).to_owned()))
  } else {
    None
  }
}

///|
test "parity: hashed keyword/bare index matches the binary-search lookups" {
  let design = @tokens.default_design_system()
  let mut hits = 0
  for tok in parity_corpus() {
    let u = tok[:]
    let head = utility_head_index.get(u).unwrap_or(-1)
    let got_kw = wb_parse_keyword_utility(u, head)
    let want_kw = ref_parse_keyword_utility(u)
    assert_eq(@debug.to_string(got_kw), @debug.to_string(want_kw))
    let got_bare = wb_parse_bare_utility(design, head)
    let want_bare = ref_parse_bare_utility(design, u)
    assert_eq(@debug.to_string(got_bare), @debug.to_string(want_bare))
    if got_kw is Some(_) || got_bare is Some(_) {
      hits += 1
    }
  }
  assert_true(hits > 300)
  // Every table key is indexed, and indexes its own (highest-priority) table.
  let total = keyword_utility_table.length() +
    special_keyword_table.length() +
    keyword_multi_table.length() +
    bare_utility_table.length()
  assert_true(utility_head_index.length() <= total)
  for i in 0..<keyword_utility_table.length() {
    assert_eq(
      utility_head_index.get(keyword_utility_table[i].0),
      Some((HEAD_KEYWORD << 16) | i),
    )
  }
  for i in 0..<bare_utility_table.length() {
    let k = bare_utility_table[i].0
    assert_true(utility_head_index.get(k) is Some(_))
  }
  // Substring views (non-zero offset) hash and compare like owned keys.
  let s = "xx truncate yy"
  assert_eq(utility_head_index.get(s[3:11]), utility_head_index.get("truncate"))
  assert_eq(utility_head_index.get("truncat"), None)
}

///|
test "parity: indexed prefix scans match the iterator scans" {
  for tok in parity_corpus() {
    let u = if tok.has_prefix("-") { tok[1:].to_owned() } else { tok }
    // Remainders identify the matched entry (two prefixes of one length cannot both match).
    assert_eq(
      wb_match_prefix_table(size_prop_table, u).map(p => p.1),
      ref_match_prefix_table(size_prop_table, u).map(p => p.1),
    )
    assert_eq(
      wb_match_prefix_table(grid_pos_table, u).map(p => p.1),
      ref_match_prefix_table(grid_pos_table, u).map(p => p.1),
    )
    assert_eq(
      wb_match_prefix_table(translate_prefix_table, u).map(p => p.1),
      ref_match_prefix_table(translate_prefix_table, u).map(p => p.1),
    )
    assert_eq(
      wb_match_prefix_table(border_prefix_table, u).map(p => p.1),
      ref_match_prefix_table(border_prefix_table, u).map(p => p.1),
    )
    assert_eq(
      wb_match_prefix_table(rounded_prefix_table, u).map(p => p.1),
      ref_match_prefix_table(rounded_prefix_table, u).map(p => p.1),
    )
  }
  assert_true(wb_match_prefix_table(size_prop_table, "") is None)
}

///|
test "parity: needs_css_escape bitmask equals the comparison chain for every UTF-16 unit" {
  for c in 0..<65536 {
    let cu = c.to_uint16()
    assert_eq(needs_css_escape(cu), ref_needs_css_escape(cu))
  }
  assert_eq(css_escape_class("md:w-1/2"), "md\\:w-1\\/2")
  assert_eq(css_escape_class("2xl:p-4"), "\\32 xl\\:p-4")
  assert_eq(css_escape_class("bg-[#fff]"), "bg-\\[\\#fff\\]")
  assert_eq(css_escape_class("p-4"), "p-4")
  assert_eq(css_escape_class(""), "")
}

///|
test "parity: font stack memo returns normalize_font_family_stack results" {
  let memo = FontStackMemo::new()
  let stacks = [
    "ui-sans-serif, system-ui, sans-serif, 'Apple Color Emoji'", "\"Inter\", ui-sans-serif",
    "mono", "  serif ", "Menlo", "", "Custom Font", "'SF Pro Rounded', ui-rounded",
  ]
  for _ in 0..<3 {
    for s in stacks {
      assert_eq(memo.normalize(s), @tokens.normalize_font_family_stack(s))
      // Same content in a fresh string object still hits correctly.
      let copy = s[:].to_owned()
      assert_eq(memo.normalize(copy), @tokens.normalize_font_family_stack(s))
    }
  }
  // Resolving against designs with different default stacks keeps each
  // design's own normalized family (the shared memo is re-keyed by content).
  let designs = [
    @tokens.default_design_system(),
    @tokens.eightbit_design_system(),
    @tokens.cupertino_glass_design_system(),
    @tokens.default_design_system(),
  ]
  for d in designs {
    let want = match d.tokens.fonts.get("sans") {
      Some(f) => {
        let n = @tokens.normalize_font_family_stack(f)
        if n != "" && n != "sans" {
          Some(n)
        } else {
          None
        }
      }
      None => None
    }
    let c = parse_tw_classes("p-4 text-sm", design=d)
    assert_eq(c.resolve(TwContext::default(), design=d).font_family, want)
    let f = parse_tw_classes("font-[Inter,ui-sans-serif]", design=d)
    assert_eq(
      f.resolve(TwContext::default(), design=d).font_family,
      Some(@tokens.normalize_font_family_stack("Inter,ui-sans-serif")),
    )
  }
}

///|
test "parity: compiler cache and direct parse agree over the corpus" {
  let corpus = parity_corpus()
  let compiler = TailwindCompiler::new()
  let design = @tokens.default_design_system()
  let mut i = 0
  while i < corpus.length() {
    let end = if i + 5 < corpus.length() { i + 5 } else { corpus.length() }
    let s = corpus[i:end].to_owned().join(" ")
    let a = compiler.compile(s)
    let b = parse_tw_classes(s, design~)
    assert_eq(@debug.to_string(a), @debug.to_string(b))
    i = end
  }
}
