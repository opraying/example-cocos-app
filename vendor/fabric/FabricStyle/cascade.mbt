///|
/// Unified Tailwind v4 cascade, `window-inactive:` + `appearance-*` extraction,
/// deps-masked two-level cache, and dual-mode (`Styled` vs `System`) chrome resolution.

///|
/// Tailwind evaluation context for one `resolve` call. Only built on a cache
/// miss / uncached path, so cache hits allocate no context or empty maps.
fn build_tw_context(
  inherited : InheritedContext,
  tw_states : UInt32,
  position : UInt32,
  group_states : Map[String, UInt32]?,
  peer_states : Map[String, UInt32]?,
  data_attrs : Map[String, String]?,
  aria_attrs : Map[String, String]?,
) -> @Tailwind.TwContext {
  let tw_default = get_default_tw_context()
  {
    ..tw_default,
    dark: inherited.dark,
    window_width: inherited.viewport_w,
    window_height: inherited.viewport_h,
    container_width: inherited.container_w,
    rtl: inherited.rtl,
    reduce_motion: inherited.reduce_motion,
    states: tw_states,
    position,
    group_states: group_states.unwrap_or(tw_default.group_states),
    peer_states: peer_states.unwrap_or(tw_default.peer_states),
    data_attrs: data_attrs.unwrap_or(tw_default.data_attrs),
    aria_attrs: aria_attrs.unwrap_or(tw_default.aria_attrs),
    current_color: inherited.text_color.to_u32(),
  }
}

///|
/// Resolve a node's full layout, visuals, dual-mode chrome, and child inherited context
/// with strict deterministic cascade order:
/// 1. `inherited` context -> 2. `base_patch` / `base_class` -> 3. `parent_space` ->
/// 4. `class_str` + `state_patches` + `window-inactive:` -> 5. `inline_patch` -> 6. `ChromeMode` projection.
pub fn StyleEngine::resolve(
  self : StyleEngine,
  class_str~ : StringView = "",
  base_class~ : StringView = "",
  base_patch? : StylePatch,
  inline_patch? : StylePatch,
  state_patches~ : ArrayView[(UInt32, StylePatch)] = [],
  inherited~ : InheritedContext = get_default_inherited_context(),
  states~ : UInt32 = 0U,
  position~ : UInt32 = 0U,
  group_states? : Map[String, UInt32],
  peer_states? : Map[String, UInt32],
  data_attrs? : Map[String, String],
  aria_attrs? : Map[String, String],
  default_chrome~ : ChromeMode = Styled,
  chrome_override? : ChromeMode,
  default_row~ : Bool = false,
  default_align_center~ : Bool = false,
  parent_space_x? : Double,
  parent_space_y? : Double,
) -> ResolvedNodeStyle {
  let effective_states = mask_states_for_disabled(states)
  let disabled = (states & @Tailwind.TW_STATE_DISABLED) != 0U
  let effective_window_active = inherited.window_active &&
    (states & STATE_WINDOW_INACTIVE) == 0U
  let tw_states = (effective_states & STATE_WINDOW_INACTIVE.lnot()) |
    (if effective_window_active { 0U } else { STATE_WINDOW_INACTIVE })
  let base_entry = if !base_class.is_empty() {
    Some(self.parse_entry(base_class))
  } else {
    None
  }
  // The entry owns the class string; reused for the static and resolved cache
  // keys (no per-call `to_owned` copy or rehash on a front-cache hit).
  let user_entry = self.parse_entry(class_str)
  let class_key = user_entry.key
  let can_use_cache = base_entry is None &&
    group_states is None &&
    peer_states is None &&
    data_attrs is None &&
    aria_attrs is None
  let mut deps = user_entry.compiled.deps
  match base_entry {
    Some(be) => deps = deps | be.compiled.deps
    None => ()
  }
  let is_static_shareable = can_use_cache &&
    deps == 0U &&
    !user_entry.has_window_inactive &&
    !user_entry.has_baked_parse_color &&
    base_patch is None &&
    inline_patch is None &&
    state_patches.is_empty() &&
    chrome_override is None &&
    default_chrome == Styled &&
    !default_row &&
    !default_align_center &&
    parent_space_x is None &&
    parent_space_y is None &&
    is_default_inherited(inherited)
  if is_static_shareable {
    match self.get_static_style_cached(class_key) {
      Some(shared) => {
        self.cache_hits += 1L
        return shared
      }
      None => ()
    }
  }
  let corner_curve = self.design.tokens.corner_curve
  let eff_pos = if (deps & @Tailwind.TW_DEP_POSITION) != 0U {
    position
  } else {
    0U
  }
  // Patch-free cached path: check `final_memo` BEFORE `CacheKey` / `resolved_cache.get`
  // so warm non-default-context resolves skip CacheKey construction and hashing entirely.
  let memo_ok = can_use_cache &&
    base_patch is None &&
    inline_patch is None &&
    state_patches.is_empty() &&
    chrome_override is None &&
    parent_space_x is None &&
    parent_space_y is None &&
    inherited.custom_props.is_empty()
  if memo_ok {
    let dv = self.design_version
    for m in user_entry.final_memo {
      if m.design_version == dv &&
        m.states == states &&
        m.position == eff_pos &&
        m.default_row == default_row &&
        m.default_align_center == default_align_center &&
        m.default_chrome == default_chrome &&
        m.corner_curve == corner_curve &&
        inherited_equal(m.inherited, inherited) {
        self.cache_hits += 1L
        let out = m.out
        if is_static_shareable {
          self.put_static_style_cached(class_key, out)
        }
        return out
      }
    }
  }
  let cache_entry : ResolvedCacheEntry = if can_use_cache {
    let design_key = self.design_key()
    let ck : CacheKey = {
      class_str: class_key,
      class_hash: user_entry.key_hash,
      design_hash: self.design_key_hash,
      design_key,
      dark: (deps & (@Tailwind.TW_DEP_DARK | @Tailwind.TW_DEP_THEME)) != 0U &&
      inherited.dark,
      window_active: !user_entry.has_window_inactive || effective_window_active,
      rtl: inherited.rtl,
      reduce_motion: (deps & @Tailwind.TW_DEP_MOTION) != 0U &&
      inherited.reduce_motion,
      states: if (deps & @Tailwind.TW_DEP_STATE) != 0U {
        effective_states & STATE_WINDOW_INACTIVE.lnot()
      } else {
        0U
      },
      position: eff_pos,
      current_color: if (deps & @Tailwind.TW_DEP_CURRENT_COLOR) != 0U {
        inherited.text_color.to_u32()
      } else {
        0U
      },
      viewport_w: if (deps & @Tailwind.TW_DEP_WIDTH) != 0U {
        inherited.viewport_w
      } else {
        0.0
      },
      viewport_h: if (deps & @Tailwind.TW_DEP_HEIGHT) != 0U {
        inherited.viewport_h
      } else {
        0.0
      },
      container_w: if (deps & @Tailwind.TW_DEP_CONTAINER) != 0U {
        inherited.container_w
      } else {
        0.0
      },
    }
    match self.get_resolved_cached(ck) {
      Some(hit) => {
        self.cache_hits += 1L
        hit
      }
      None => {
        self.cache_misses += 1L
        let tw_ctx = build_tw_context(
          inherited, tw_states, position, group_states, peer_states, data_attrs,
          aria_attrs,
        )
        let rs = @Tailwind.ResolvedStyle::default()
        let cp = @Tailwind.ClassProps::default()
        user_entry.compiled.apply_with_props_typed(tw_ctx, self.design, rs, cp)
        let inter = resolve_interactivity_entries(
          None,
          user_entry,
          tw_ctx,
          inherited.rtl,
        )
        let entry : ResolvedCacheEntry = {
          resolved: rs,
          class_props: cp,
          interactivity: inter,
        }
        self.put_resolved_cached(ck, entry)
        entry
      }
    }
  } else {
    let tw_ctx = build_tw_context(
      inherited, tw_states, position, group_states, peer_states, data_attrs, aria_attrs,
    )
    let rs = @Tailwind.ResolvedStyle::default()
    let cp = @Tailwind.ClassProps::default()
    match base_entry {
      Some(be) =>
        be.compiled.apply_with_props_typed(tw_ctx, self.design, rs, cp)
      None => ()
    }
    user_entry.compiled.apply_with_props_typed(tw_ctx, self.design, rs, cp)
    let inter = resolve_interactivity_entries(
      base_entry,
      user_entry,
      tw_ctx,
      inherited.rtl,
    )
    { resolved: rs, class_props: cp, interactivity: inter, }
  }
  let resolved = cache_entry.resolved
  let class_props = cache_entry.class_props
  let interactivity = cache_entry.interactivity
  let effective_base_patch = mask_base_patch_by_inline(base_patch, inline_patch)
  let out = finalize_resolved_style(
    self.design,
    corner_curve,
    resolved,
    class_props,
    interactivity,
    user_entry,
    base_entry,
    effective_base_patch,
    inline_patch,
    state_patches,
    inherited,
    effective_states,
    disabled,
    default_chrome,
    chrome_override,
    default_row,
    default_align_center,
    parent_space_x,
    parent_space_y,
    deps,
  )
  if memo_ok {
    let m : FinalMemo = {
      design_version: self.design_version,
      position: eff_pos,
      inherited,
      states,
      default_chrome,
      default_row,
      default_align_center,
      corner_curve,
      out,
    }
    let memo = user_entry.final_memo
    if memo.length() < final_memo_slots {
      memo.push(m)
    } else {
      memo[user_entry.final_memo_next] = m
      user_entry.final_memo_next = (user_entry.final_memo_next + 1) %
        final_memo_slots
    }
  }
  if is_static_shareable {
    self.put_static_style_cached(class_key, out)
  }
  out
}

///|
fn is_default_inherited(a : InheritedContext) -> Bool {
  match style_singletons.default_inherited {
    Some(d) => if physical_equal(a, d) { return true }
    None => ()
  }
  a.text_color == @TailwindTokens.RgbaColor::black() &&
  a.font_size == 14.0 &&
  a.font_weight == 400 &&
  a.font_family is None &&
  !a.italic &&
  a.line_height == 0.0 &&
  a.line_height_ratio == 0.0 &&
  a.letter_spacing == 0.0 &&
  a.text_align == 0 &&
  a.text_transform == 0 &&
  !a.dark &&
  a.window_active &&
  !a.reduce_motion &&
  !a.rtl &&
  a.viewport_w == 1024.0 &&
  a.viewport_h == 768.0 &&
  a.container_w == 1024.0 &&
  a.safe_area == (0.0, 0.0, 0.0, 0.0) &&
  a.custom_props.is_empty()
}

///|
/// Field-wise `InheritedContext` equality (identity short-cut first). Only used
/// by the finalize memo, which requires both `custom_props` maps to be empty.
fn inherited_equal(a : InheritedContext, b : InheritedContext) -> Bool {
  if physical_equal(a, b) {
    return true
  }
  a.text_color == b.text_color &&
  a.font_size == b.font_size &&
  a.font_weight == b.font_weight &&
  a.font_family == b.font_family &&
  a.italic == b.italic &&
  a.line_height == b.line_height &&
  a.line_height_ratio == b.line_height_ratio &&
  a.letter_spacing == b.letter_spacing &&
  a.text_align == b.text_align &&
  a.text_transform == b.text_transform &&
  a.dark == b.dark &&
  a.window_active == b.window_active &&
  a.reduce_motion == b.reduce_motion &&
  a.rtl == b.rtl &&
  a.viewport_w == b.viewport_w &&
  a.viewport_h == b.viewport_h &&
  a.container_w == b.container_w &&
  a.safe_area == b.safe_area &&
  a.custom_props.is_empty() &&
  b.custom_props.is_empty()
}
