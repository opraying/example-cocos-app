///|
/// `StyleEngine` struct, `ParsedClassEntry` / `CacheKey`, design system management,
/// and O(1) dependency / restyle query methods.

///|
priv struct ParsedClassEntry {
  /// Owned class string this entry was parsed from (the `parsed_cache` key).
  key : String
  /// `key.hash()`, computed once so `CacheKey` never rehashes the class string.
  key_hash : Int32
  compiled : @Tailwind.CompiledClassList
  appearance_hint : Int32 // 0 = none, 1 = appearance-none (Styled), 2 = appearance-auto (System)
  has_window_inactive : Bool
  has_transition_layout : Bool
  has_interactivity_decls : Bool
  tab_index : Int32?
  has_baked_parse_color : Bool
  /// Small round-robin memo of finished `resolve` outputs (see `FinalMemo`).
  final_memo : Array[FinalMemo]
  mut final_memo_next : Int32
}

///|
priv struct ResolvedCacheEntry {
  resolved : @Tailwind.ResolvedStyle
  class_props : @Tailwind.ClassProps
  interactivity : InteractivityResolved
}

///|
/// One memoized `finalize_resolved_style` output for the patch-free cached
/// `resolve` path. `src` is the resolved-cache `ResolvedStyle` object it was
/// computed from (compared by identity, so a cache clear or refill misses), and
/// the remaining fields are every other input `finalize_resolved_style` reads on
/// that path.
priv struct FinalMemo {
  design_version : Int64
  position : UInt32
  inherited : InheritedContext
  states : UInt32
  default_chrome : ChromeMode
  default_row : Bool
  default_align_center : Bool
  corner_curve : @TailwindTokens.CornerCurve
  out : ResolvedNodeStyle
}

///|
let final_memo_slots : Int32 = 4

///|
let parse_slot_count : Int32 = 256

///|
#derive(Eq)
priv struct CacheKey {
  class_str : String
  /// Precomputed `class_str.hash()` (from `ParsedClassEntry::key_hash`).
  class_hash : Int32
  /// Precomputed `design_key.hash()`.
  design_hash : Int32
  design_key : String
  dark : Bool
  window_active : Bool
  rtl : Bool
  reduce_motion : Bool
  states : UInt32
  position : UInt32
  current_color : UInt32
  // Exact widths (not rounded): the compiler evaluates breakpoints against
  // the exact `Double`, so rounding here would collide widths straddling a
  // breakpoint (e.g. `767.6` vs `768.4` around `md:`). The hash below may
  // collide freely; `Eq` on the exact fields decides.
  viewport_w : Double
  viewport_h : Double
  container_w : Double
}

///|
/// Hash from the precomputed class/design hashes plus the scalar fields: no
/// per-lookup walk over the class or design-key strings. Equality still
/// compares the strings, so collisions stay correct.
impl Hash for CacheKey with fn hash_combine(self, hasher) {
  hasher.combine_int(Hash::hash(self))
}

///|
impl Hash for CacheKey with fn hash(self) {
  let mut h = self.class_hash.reinterpret_as_uint()
  h = cache_key_mix(h, self.design_hash.reinterpret_as_uint())
  let flags = (if self.dark { 1U } else { 0U }) |
    (if self.window_active { 2U } else { 0U }) |
    (if self.rtl { 4U } else { 0U }) |
    (if self.reduce_motion { 8U } else { 0U })
  h = cache_key_mix(h, flags)
  h = cache_key_mix(h, self.states)
  h = cache_key_mix(h, self.position)
  h = cache_key_mix(h, self.current_color)
  h = cache_key_mix(h, self.viewport_w.round().to_int().reinterpret_as_uint())
  h = cache_key_mix(h, self.viewport_h.round().to_int().reinterpret_as_uint())
  h = cache_key_mix(h, self.container_w.round().to_int().reinterpret_as_uint())
  h = h ^ (h >> 16)
  h = h * 0x85EBCA6BU
  h = h ^ (h >> 13)
  h = h * 0xC2B2AE35U
  (h ^ (h >> 16)).reinterpret_as_int()
}

///|
fn cache_key_mix(h : UInt32, v : UInt32) -> UInt32 {
  let k = v * 0xCC9E2D51U
  let k = (k << 15) | (k >> 17)
  let h = h ^ (k * 0x1B873593U)
  let h = (h << 13) | (h >> 19)
  h * 5U + 0xE6546B64U
}

///|
/// Complete output of `StyleEngine::resolve` for a node.
#derive(Eq, @debug.Debug)
pub(all) struct ResolvedNodeStyle {
  layout : @Taffy.LayoutStyle
  visuals : NodeVisuals
  child_inherited : InheritedContext
  class_props : @Tailwind.ClassProps
  tracked_states : UInt32
  deps : UInt32
  has_window_inactive : Bool
  own_text_mask : Int32
}

///|
/// Reusable dual-mode styling engine owning a cached `@Tailwind.TailwindCompiler`,
/// `DesignSystemSpec`, parsed `window-inactive:`/`appearance-*` metadata, and a bounded
/// deps-masked resolution cache.
pub struct StyleEngine {
  priv compiler : @Tailwind.TailwindCompiler
  priv mut design : @TailwindTokens.DesignSystemSpec
  priv mut parsed_cache : Map[String, ParsedClassEntry]
  priv mut parsed_cache_old : Map[String, ParsedClassEntry]?
  priv mut resolved_cache : Map[CacheKey, ResolvedCacheEntry]
  priv mut resolved_cache_old : Map[CacheKey, ResolvedCacheEntry]?
  priv mut static_style_cache : Map[String, ResolvedNodeStyle]
  priv mut static_style_cache_old : Map[String, ResolvedNodeStyle]?
  /// Direct-mapped front cache over `parsed_cache` indexed by an O(1) sample of
  /// the class string, so repeated `resolve` calls skip the full-string hash and
  /// `to_owned` copy. Entries are verified by content before use and the table
  /// is cleared together with `parsed_cache`.
  priv parse_slots : FixedArray[ParsedClassEntry?]
  priv empty_entry : ParsedClassEntry
  priv mut design_version : Int64
  /// Cached structural fingerprint for preserving `parsed_cache` / `static_style_cache`
  /// across color-only theme updates.
  priv mut design_structure_fp : String
  /// Memoized `design.cache_key()` string (by identity) and its hash.
  priv mut design_key_str : String
  priv mut design_key_hash : Int32
  priv mut cache_hits : Int64
  priv mut cache_misses : Int64
}

///|
fn make_empty_parsed_entry() -> ParsedClassEntry {
  {
    key: "",
    key_hash: "".hash(),
    compiled: @Tailwind.CompiledClassList::empty(),
    appearance_hint: 0,
    has_window_inactive: false,
    has_transition_layout: false,
    has_interactivity_decls: false,
    tab_index: None,
    has_baked_parse_color: false,
    final_memo: [],
    final_memo_next: 0,
  }
}

///|
/// Create a new `StyleEngine` initialized with `design` (defaults to `@TailwindTokens.default_design_system()`).
pub fn StyleEngine::new(
  design? : @TailwindTokens.DesignSystemSpec,
) -> StyleEngine {
  let ds = design.unwrap_or(@TailwindTokens.default_design_system())
  let empty_entry = make_empty_parsed_entry()
  let parsed_cache : Map[String, ParsedClassEntry] = Map([])
  parsed_cache[""] = empty_entry
  {
    compiler: @Tailwind.TailwindCompiler::new(design=ds),
    design: ds,
    parsed_cache,
    parsed_cache_old: None,
    resolved_cache: Map([]),
    resolved_cache_old: None,
    static_style_cache: Map([]),
    static_style_cache_old: None,
    parse_slots: FixedArray::make(parse_slot_count, None),
    empty_entry,
    design_version: 0L,
    design_structure_fp: ds.structure_fingerprint(),
    design_key_str: "",
    design_key_hash: 0,
    cache_hits: 0L,
    cache_misses: 0L,
  }
}

///|
/// Return the active `DesignSystemSpec`.
pub fn StyleEngine::design(
  self : StyleEngine,
) -> @TailwindTokens.DesignSystemSpec {
  self.design
}

///|
/// Switch the active `DesignSystemSpec` (O(1) no-op when `cache_key` matches).
/// Color-only changes that preserve `structure_fingerprint()` retain `parsed_cache`,
/// `parse_slots`, and static non-theme styles in O(1) while clearing `resolved_cache` and
/// bumping `design_version`.
pub fn StyleEngine::set_design(
  self : StyleEngine,
  design : @TailwindTokens.DesignSystemSpec,
) -> Unit {
  if physical_equal(self.design, design) ||
    self.design.cache_key() == design.cache_key() {
    return
  }
  let next_struct = design.structure_fingerprint()
  self.design = design
  self.design_version += 1L
  self.design_key_cached_reset()
  self.compiler.set_design(design)
  self.resolved_cache.clear()
  self.resolved_cache_old = None
  if next_struct != self.design_structure_fp {
    self.design_structure_fp = next_struct
    self.parsed_cache.clear()
    self.parsed_cache_old = None
    self.empty_entry.final_memo.clear()
    self.empty_entry.final_memo_next = 0
    self.parsed_cache[""] = self.empty_entry
    self.parse_slots.fill(None)
    self.static_style_cache.clear()
    self.static_style_cache_old = None
  }
}

///|
fn StyleEngine::design_key_cached_reset(self : StyleEngine) -> Unit {
  self.design_key_str = ""
  self.design_key_hash = 0
}

///|
/// Return resolved style cache hits count (for diagnostics & tests).
pub fn StyleEngine::cache_hits(self : StyleEngine) -> Int64 {
  self.cache_hits
}

///|
/// Return resolved style cache misses count (for diagnostics & tests).
pub fn StyleEngine::cache_misses(self : StyleEngine) -> Int64 {
  self.cache_misses
}

///|
fn StyleEngine::parse_entry(
  self : StyleEngine,
  class_str : StringView,
) -> ParsedClassEntry {
  if class_str.is_empty() {
    return self.empty_entry
  }
  let slot = parse_slot_index(class_str)
  match self.parse_slots[slot] {
    Some(e) if view_equals_key(class_str, e.key) => return e
    _ => ()
  }
  let e = self.parse_entry_owned(class_str.to_owned())
  self.parse_slots[slot] = Some(e)
  e
}

///|
/// O(1) slot index for the `parse_slots` front cache: length plus three sampled
/// UTF-16 units (first, middle, last).
#inline
fn parse_slot_index(s : StringView) -> Int32 {
  let n = s.length()
  if n == 0 {
    return 0
  }
  let a = s.unsafe_get(0).to_int()
  let b = s.unsafe_get(n / 2).to_int()
  let c = s.unsafe_get(n - 1).to_int()
  let h = n * 31 + a * 7 + b * 131 + c * 1031
  h & (parse_slot_count - 1)
}

///|
/// Content equality of `view` and `key` (identity short-cut when `view`
/// spans the whole of `key`).
#inline
fn view_equals_key(view : StringView, key : String) -> Bool {
  let n = view.length()
  if n != key.length() {
    return false
  }
  if view.start_offset() == 0 && physical_equal(view.data(), key) {
    return true
  }
  for i in 0..<n {
    if view.unsafe_get(i) != key.unsafe_get(i) {
      return false
    }
  }
  true
}

///|
/// `design.cache_key()` (memoized by the design) with its hash, recomputed only
/// when the design hands back a different key string.
fn StyleEngine::design_key(self : StyleEngine) -> String {
  let k = self.design.cache_key()
  if !physical_equal(k, self.design_key_str) {
    self.design_key_str = k
    self.design_key_hash = k.hash()
  }
  k
}

///|
/// `parse_entry` for a caller that already owns the key string.
fn StyleEngine::parse_entry_owned(
  self : StyleEngine,
  key : String,
) -> ParsedClassEntry {
  let class_str = key[:]
  match self.parsed_cache.get(key) {
    Some(e) => return e
    None =>
      match self.parsed_cache_old {
        Some(old) =>
          match old.get(key) {
            Some(e) => {
              self.store_parsed_cache(key, e)
              return e
            }
            None => ()
          }
        None => ()
      }
  }
  let mut has_transition_layout = false
  let mut appearance_hint = 0
  let mut tab_index : Int32? = None
  let needs_norm = key.contains("appearance-") ||
    key.contains("transition-layout") ||
    key.contains("tabindex-") ||
    key.contains("tab-index-") ||
    key.contains("pointer-events-") ||
    key.contains("cursor-") ||
    key.contains("touch-[")
  let compiled = if !needs_norm {
    if key.trim().is_empty() {
      @Tailwind.CompiledClassList::empty()
    } else {
      self.compiler.compile(key)
    }
  } else {
    let norm_buf = StringBuilder()
    let mut has_tok = false
    for raw_tok in class_str.split(" ") {
      let tok = raw_tok.trim()
      if tok.is_empty() {
        continue
      }
      if tok == "appearance-none" {
        appearance_hint = 1
      } else if tok == "appearance-auto" {
        appearance_hint = 2
      } else if tok == "transition-layout" {
        has_transition_layout = true
        continue
      }
      match parse_tab_index_utility(tok) {
        Some(ti) => {
          tab_index = Some(ti)
          continue
        }
        None => ()
      }
      if has_tok {
        norm_buf.write_char(' ')
      }
      match normalize_interactivity_token_opt(tok) {
        Some(norm) => norm_buf.write_string(norm)
        None => norm_buf.write_stringview(tok)
      }
      has_tok = true
    }
    if has_tok {
      self.compiler.compile(norm_buf.to_string())
    } else {
      @Tailwind.CompiledClassList::empty()
    }
  }
  let has_window_inactive = (compiled.deps & @Tailwind.TW_DEP_WINDOW_ACTIVE) !=
    0U
  let has_interactivity_decls = compiled_has_interactivity_decls(compiled)
  let has_baked_parse_color = compiled.has_baked_parse_color()
  let entry : ParsedClassEntry = {
    key,
    key_hash: key.hash(),
    compiled,
    appearance_hint,
    has_window_inactive,
    has_transition_layout,
    has_interactivity_decls,
    tab_index,
    has_baked_parse_color,
    final_memo: [],
    final_memo_next: 0,
  }
  self.store_parsed_cache(key, entry)
  entry
}

///|
fn StyleEngine::store_parsed_cache(
  self : StyleEngine,
  key : String,
  entry : ParsedClassEntry,
) -> Unit {
  if self.parsed_cache.length() >= 2048 {
    let recycled = match self.parsed_cache_old {
      Some(m) => {
        m.clear()
        m
      }
      None => Map([])
    }
    self.parsed_cache_old = Some(self.parsed_cache)
    self.parsed_cache = recycled
    self.parsed_cache[""] = self.empty_entry
    self.parse_slots.fill(None)
  }
  self.parsed_cache[key] = entry
}

///|
fn StyleEngine::get_static_style_cached(
  self : StyleEngine,
  key : String,
) -> ResolvedNodeStyle? {
  match self.static_style_cache.get(key) {
    Some(v) => Some(v)
    None =>
      match self.static_style_cache_old {
        Some(old) =>
          match old.get(key) {
            Some(v) => {
              self.put_static_style_cached(key, v)
              Some(v)
            }
            None => None
          }
        None => None
      }
  }
}

///|
fn StyleEngine::put_static_style_cached(
  self : StyleEngine,
  key : String,
  v : ResolvedNodeStyle,
) -> Unit {
  if self.static_style_cache.length() >= 2048 {
    let recycled = match self.static_style_cache_old {
      Some(m) => {
        m.clear()
        m
      }
      None => Map([])
    }
    self.static_style_cache_old = Some(self.static_style_cache)
    self.static_style_cache = recycled
  }
  self.static_style_cache[key] = v
}

///|
fn StyleEngine::get_resolved_cached(
  self : StyleEngine,
  key : CacheKey,
) -> ResolvedCacheEntry? {
  match self.resolved_cache.get(key) {
    Some(v) => Some(v)
    None =>
      match self.resolved_cache_old {
        Some(old) =>
          match old.get(key) {
            Some(v) => {
              self.put_resolved_cached(key, v)
              Some(v)
            }
            None => None
          }
        None => None
      }
  }
}

///|
fn StyleEngine::put_resolved_cached(
  self : StyleEngine,
  key : CacheKey,
  v : ResolvedCacheEntry,
) -> Unit {
  if self.resolved_cache.length() >= 1024 {
    let recycled = match self.resolved_cache_old {
      Some(m) => {
        m.clear()
        m
      }
      None => Map([])
    }
    self.resolved_cache_old = Some(self.resolved_cache)
    self.resolved_cache = recycled
  }
  self.resolved_cache[key] = v
}

///|
/// Return the combined `@Tailwind.TW_DEP_*` dependency bitmask of `class_str`.
pub fn StyleEngine::class_deps(
  self : StyleEngine,
  class_str : StringView,
) -> UInt32 {
  if class_str.is_empty() {
    return 0U
  }
  self.parse_entry(class_str).compiled.deps
}

///|
/// Return the `@Tailwind.TW_STATE_*` interactive state bits that `class_str` tracks (for demand-driven OS listeners).
pub fn StyleEngine::tracked_states(
  self : StyleEngine,
  class_str : StringView,
) -> UInt32 {
  if class_str.is_empty() {
    return 0U
  }
  self.parse_entry(class_str).compiled.tracked_states
}

///|
#inline
fn dep_mask_intersects(deps : UInt32, other : UInt32) -> Bool {
  (deps & other & DYNAMIC_DEPS_MASK) != 0U
}

///|
/// Return `true` when `class_str` depends on any dynamic runtime context (pseudo-states, dark mode,
/// viewport/container breakpoints, sibling position, group/peer, theme tokens, or `window-inactive:`).
/// Static utility strings like `"flex items-center p-4"` return `false`.
pub fn StyleEngine::has_dynamic_deps(
  self : StyleEngine,
  class_str : StringView,
) -> Bool {
  if class_str.is_empty() {
    return false
  }
  let entry = self.parse_entry(class_str)
  entry.has_window_inactive ||
  dep_mask_intersects(entry.compiled.deps, DYNAMIC_DEPS_MASK)
}

///|
/// Fast O(1) filter determining whether `class_str` needs re-evaluation when moving from
/// `prev_ctx` to `next_ctx` (or when `window_active_changed` is true).
pub fn StyleEngine::should_restyle(
  self : StyleEngine,
  class_str : StringView,
  prev_ctx : @Tailwind.TwContext,
  next_ctx : @Tailwind.TwContext,
  window_active_changed~ : Bool = false,
) -> Bool {
  if class_str.is_empty() {
    return false
  }
  let entry = self.parse_entry(class_str)
  if window_active_changed && entry.has_window_inactive {
    return true
  }
  let diff = prev_ctx.diff_deps(next_ctx)
  dep_mask_intersects(entry.compiled.deps, diff)
}

///|
fn inherited_diff_deps(
  prev : InheritedContext,
  next : InheritedContext,
) -> UInt32 {
  if physical_equal(prev, next) {
    return 0U
  }
  let mut dirty = 0U
  if prev.dark != next.dark {
    dirty = dirty | @Tailwind.TW_DEP_DARK
  }
  if prev.viewport_w != next.viewport_w {
    dirty = dirty | @Tailwind.TW_DEP_WIDTH
  }
  if prev.viewport_h != next.viewport_h {
    dirty = dirty | @Tailwind.TW_DEP_HEIGHT
  }
  if prev.container_w != next.container_w {
    dirty = dirty | @Tailwind.TW_DEP_CONTAINER
  }
  if prev.rtl != next.rtl {
    dirty = dirty | @Tailwind.TW_DEP_RTL
  }
  if prev.reduce_motion != next.reduce_motion {
    dirty = dirty | @Tailwind.TW_DEP_MOTION
  }
  if prev.text_color.to_u32() != next.text_color.to_u32() {
    dirty = dirty | @Tailwind.TW_DEP_CURRENT_COLOR
  }
  if prev.safe_area != next.safe_area {
    dirty = dirty | @Tailwind.TW_DEP_SAFE_AREA
  }
  dirty
}

///|
/// Fast O(1) filter determining whether `class_str` needs re-evaluation when
/// transitioning from `prev` to `next` `InheritedContext` / `StyleContext`
/// (including `safe_area`, dark mode, viewport/container breakpoints, RTL,
/// reduce-motion, `currentColor`, and `window_active`).
pub fn StyleEngine::should_restyle_context(
  self : StyleEngine,
  class_str : StringView,
  prev : InheritedContext,
  next : InheritedContext,
  states~ : UInt32 = 0U,
  position~ : UInt32 = 0U,
) -> Bool {
  ignore(states)
  ignore(position)
  if class_str.is_empty() {
    return false
  }
  let entry = self.parse_entry(class_str)
  if prev.window_active != next.window_active && entry.has_window_inactive {
    return true
  }
  let diff = inherited_diff_deps(prev, next)
  dep_mask_intersects(entry.compiled.deps, diff)
}
