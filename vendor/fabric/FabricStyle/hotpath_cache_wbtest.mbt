///|
/// Whitebox parity tests for the `StyleEngine::resolve` hot path: the
/// direct-mapped `parse_slots` front cache, precomputed `CacheKey` hashing,
/// and the per-entry finalize memo. Every warm (memoized) result is compared
/// against a reference engine replaying the same calls with the memo dropped.

///|
/// Resolve on `reference` with every finalize memo dropped first, i.e. the
/// pre-memo code path with the same resolved-cache history as the warm engine.
fn unmemoized(
  reference : StyleEngine,
  cls : StringView,
  inherited : InheritedContext,
  states : UInt32,
  position : UInt32,
  default_chrome : ChromeMode,
  default_row : Bool,
) -> ResolvedNodeStyle {
  for _, entry in reference.parsed_cache {
    entry.final_memo.clear()
    entry.final_memo_next = 0
  }
  reference.resolve(
    class_str=cls,
    inherited~,
    states~,
    position~,
    default_chrome~,
    default_row~,
  )
}

///|
let memo_classes : Array[String] = [
  "flex flex-col gap-2 p-4 bg-white dark:bg-gray-900 rounded-lg shadow-md border border-gray-200",
  "text-lg font-semibold text-gray-900 tracking-tight", "flex flex-row items-center justify-between gap-3 px-4 py-2 bg-white hover:bg-gray-100 border-b border-gray-200 transition-colors duration-150",
  "text-sm font-medium text-gray-900 truncate first:font-bold last:italic", "text-xs text-gray-500 leading-tight odd:bg-gray-50 even:bg-white",
  "px-3 py-1.5 rounded-md bg-blue-500 hover:bg-blue-600 active:bg-blue-700 text-white text-sm font-semibold cursor-pointer transition-all duration-200 ease-out",
  "p-2 bg-black", "appearance-auto bg-blue-500 text-white", "window-inactive:opacity-50 bg-red-500 md:p-8 lg:flex-row",
  "text-[currentColor] border-current [--brand:#ff0000]", "disabled:opacity-40 focus:ring-2 ring-blue-500",
  "",
]

///|
fn memo_contexts() -> Array[InheritedContext] {
  let d = InheritedContext::default()
  [
    d,
    { ..d, viewport_w: 1280.0, viewport_h: 800.0, container_w: 1280.0, },
    { ..d, dark: true, },
    { ..d, text_color: @TailwindTokens.RgbaColor::from_u32(0xFF0000FFU), },
    { ..d, font_size: 18.0, line_height_ratio: 1.5, },
    { ..d, window_active: false, },
    { ..d, rtl: true, viewport_w: 500.0, container_w: 500.0, },
    { ..d, custom_props: Map([("--brand", "#00ff00")]), },
  ]
}

///|
test "parity: memoized resolve equals the unmemoized path over a 13k-call sequence" {
  let warm = StyleEngine::new()
  let cold = StyleEngine::new()
  let ctxs = memo_contexts()
  let chromes : Array[ChromeMode] = [
    Styled,
    System(SystemChromeSpec::new(Switch)),
  ]
  let mut checked = 0
  // Three passes: the first fills the caches, later passes hit the memo and
  // cycle more variants per class than the memo has slots.
  for _pass in 0..<3 {
    for cls in memo_classes {
      for inh in ctxs {
        for states in [0U, 2U, 4U, @Tailwind.TW_STATE_DISABLED] {
          for pos in [0U, 1U, 10U] {
            for chrome in chromes {
              for row in [false, true] {
                let got = warm.resolve(
                  class_str=cls,
                  inherited=inh,
                  states~,
                  position=pos,
                  default_chrome=chrome,
                  default_row=row,
                )
                let want = unmemoized(cold, cls, inh, states, pos, chrome, row)
                assert_eq(got, want)
                checked += 1
              }
            }
          }
        }
      }
    }
  }
  assert_true(checked > 10000)
}

///|
test "memo: identical calls share the output; any input change recomputes" {
  let e = StyleEngine::new()
  let inh = {
    ..InheritedContext::default(),
    viewport_w: 1280.0,
    container_w: 1280.0,
  }
  let cls = "flex gap-2 p-4 bg-white hover:bg-gray-100 text-sm"
  let a = e.resolve(class_str=cls, inherited=inh)
  let b = e.resolve(class_str=cls, inherited={ ..inh, })
  assert_true(physical_equal(a, b))
  // states / default_row / inherited text change: recomputed, still correct.
  let c = e.resolve(class_str=cls, inherited=inh, states=2U)
  assert_false(physical_equal(a, c))
  assert_eq(c, unmemoized(StyleEngine::new(), cls, inh, 2U, 0U, Styled, false))
  let d = e.resolve(class_str=cls, inherited=inh, default_row=true)
  assert_false(physical_equal(a, d))
  let inh2 = {
    ..inh,
    text_color: @TailwindTokens.RgbaColor::from_u32(0x00FF00FFU),
  }
  let f = e.resolve(class_str=cls, inherited=inh2)
  assert_false(physical_equal(a, f))
  assert_eq(f.child_inherited.text_color, inh2.text_color)
  // Patches and custom props bypass the memo but give the same answer.
  let g = e.resolve(
    class_str=cls,
    inherited=inh,
    inline_patch=StylePatch::empty(),
  )
  assert_false(physical_equal(a, g))
  assert_eq(g, a)
  let with_vars = { ..inh, custom_props: Map([("--x", "1")]), }
  let h1 = e.resolve(class_str=cls, inherited=with_vars)
  let h2 = e.resolve(class_str=cls, inherited=with_vars)
  assert_false(physical_equal(h1, h2))
  assert_eq(h1, h2)
  // Cache counters keep their pre-memo meaning: a memo hit is still a
  // resolved-cache hit.
  let e2 = StyleEngine::new()
  ignore(e2.resolve(class_str=cls, inherited=inh))
  ignore(e2.resolve(class_str=cls, inherited=inh))
  ignore(e2.resolve(class_str="p-1 hover:p-2", inherited=inh))
  ignore(e2.resolve(class_str=cls, inherited=inh))
  assert_eq(e2.cache_misses(), 2L)
  assert_eq(e2.cache_hits(), 2L)
}

///|
test "memo: set_design invalidates parse slots, resolved cache and memo" {
  let e = StyleEngine::new()
  let cls = "rounded-lg bg-primary text-foreground p-4"
  let inh = { ..InheritedContext::default(), viewport_w: 900.0, }
  let before = e.resolve(class_str=cls, inherited=inh)
  let ds = @TailwindTokens.default_design_system()
  let ds2 = @TailwindTokens.cupertino_glass_design_system()
  e.set_design(ds2)
  let after = e.resolve(class_str=cls, inherited=inh)
  let fresh = StyleEngine::new(design=ds2)
  assert_eq(after, fresh.resolve(class_str=cls, inherited=inh))
  if ds.cache_key() != ds2.cache_key() {
    assert_false(physical_equal(before, after))
  }
}

///|
test "parse slots: colliding strings, substring views and cache overflow stay correct" {
  // Same length and same first/middle/last units -> same slot.
  let a = "bg-red-500"
  let b = "bg-red-400"
  assert_eq(parse_slot_index(a), parse_slot_index(b))
  let e = StyleEngine::new()
  for _ in 0..<3 {
    let ra = e.resolve(class_str=a)
    let rb = e.resolve(class_str=b)
    assert_eq(
      ra.visuals.view.background,
      @TailwindTokens.RgbaColor::from_u32(
        StyleEngine::new().resolve(class_str="bg-red-500").visuals.view.background.to_u32(),
      ),
    )
    assert_true(ra.visuals.view.background != rb.visuals.view.background)
  }
  // Views into larger strings (non-zero start offset) hit the same entries.
  let big = "xx bg-red-500 yy"
  let v = big[3:13]
  assert_eq(v.to_owned(), a)
  assert_true(view_equals_key(v, a))
  assert_false(view_equals_key(v, b))
  assert_false(view_equals_key(a[:], "bg-red-50"))
  assert_true(view_equals_key(a[:], a))
  assert_eq(e.resolve(class_str=v), e.resolve(class_str=a))
  assert_eq(e.class_deps(v), e.class_deps(a))
  assert_eq(
    e.tracked_states("hover:bg-red-500"),
    StyleEngine::new().tracked_states("hover:bg-red-500"),
  )
  // Overflow the parsed (4096) and resolved (2048) caches, then re-resolve.
  let first = e.resolve(class_str="p-[1px] hover:p-[2px]", states=2U)
  for i in 0..<4200 {
    ignore(e.resolve(class_str="p-[\{i}px] m-[\{i % 7}px]"))
  }
  let again = e.resolve(class_str="p-[1px] hover:p-[2px]", states=2U)
  assert_eq(again, first)
  assert_eq(
    again,
    unmemoized(
      StyleEngine::new(),
      "p-[1px] hover:p-[2px]",
      InheritedContext::default(),
      2U,
      0U,
      Styled,
      false,
    ),
  )
}

///|
test "CacheKey: equal keys hash equally, field changes change the hash" {
  let k : CacheKey = {
    class_str: "p-4",
    class_hash: "p-4".hash(),
    design_key: "d",
    design_hash: "d".hash(),
    dark: false,
    window_active: true,
    rtl: false,
    reduce_motion: false,
    states: 2U,
    position: 1U,
    current_color: 0xFFU,
    viewport_w: 1024,
    viewport_h: 768,
    container_w: 1024,
  }
  let k2 = { ..k, class_str: "p-" + "4", }
  assert_true(k == k2)
  assert_eq(Hash::hash(k), Hash::hash(k2))
  let variants = [
    { ..k, dark: true, },
    { ..k, window_active: false, },
    { ..k, rtl: true, },
    { ..k, reduce_motion: true, },
    { ..k, states: 0U, },
    { ..k, position: 2U, },
    { ..k, current_color: 0U, },
    { ..k, viewport_w: 1, },
    { ..k, viewport_h: 1, },
    { ..k, container_w: 1, },
    { ..k, class_str: "p-5", class_hash: "p-5".hash(), },
  ]
  for v in variants {
    assert_true(v != k)
    assert_true(Hash::hash(v) != Hash::hash(k))
  }
  // Map lookups through the custom hash behave like before.
  let m : Map[CacheKey, Int32] = Map([])
  m[k] = 1
  assert_eq(m.get(k2), Some(1))
  assert_eq(m.get(variants[0]), None)
}

///|
test "TransitionTracker::step keeps insertion order and drops finished tracks" {
  let tt = TransitionTracker::new()
  let e = StyleEngine::new()
  let a0 = e.resolve(class_str="bg-white transition-colors duration-100").visuals
  let a1 = e.resolve(class_str="bg-black transition-colors duration-100").visuals
  let b0 = e.resolve(class_str="bg-white transition-colors duration-300").visuals
  let b1 = e.resolve(class_str="bg-red-500 transition-colors duration-300").visuals
  ignore(tt.sync_target(7, Some(a0), a1))
  ignore(tt.sync_target(3, Some(b0), b1))
  assert_eq(tt.active_count(), 2)
  let s1 = tt.step(50.0)
  assert_eq(s1.map(p => p.0), [7, 3])
  let s2 = tt.step(60.0)
  assert_eq(s2.map(p => p.0), [7, 3])
  assert_eq(s2[0].1, a1)
  assert_eq(tt.active_count(), 1)
  let s3 = tt.step(500.0)
  assert_eq(s3.map(p => p.0), [3])
  assert_eq(s3[0].1, b1)
  assert_false(tt.has_active())
  assert_eq(tt.step(16.0).length(), 0)
}

///|
test "color-only set_design preserves parsed_cache and static_style_cache safely" {
  let base = @TailwindTokens.default_design_system()
  let ds1 = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0x112233FFU)])),
  })
  let ds2 = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0xAA5511FFU)])),
  })
  let e = StyleEngine::new(design=ds1)
  let s_static1 = e.resolve(class_str="flex p-4 bg-white")
  let s_theme1 = e.resolve(class_str="bg-primary text-foreground")
  let s_baked1 = e.resolve(class_str="shadow-primary")
  assert_true(
    physical_equal(s_static1, e.resolve(class_str="flex p-4 bg-white")),
  )
  let parsed_before = e.parsed_cache.length()
  assert_true(parsed_before >= 4)
  e.set_design(ds2)
  // Zero-bake Wave 6A: static AND all deferred *Theme entries stay in parsed_cache (0 evictions).
  assert_eq(e.parsed_cache.length(), parsed_before)
  let s_static2 = e.resolve(class_str="flex p-4 bg-white")
  assert_true(physical_equal(s_static1, s_static2))
  let s_theme2 = e.resolve(class_str="bg-primary text-foreground")
  assert_eq(
    s_theme2.visuals.view.background,
    @TailwindTokens.RgbaColor::from_u32(0xAA5511FFU),
  )
  assert_false(physical_equal(s_theme1, s_theme2))
  let s_baked2 = e.resolve(class_str="shadow-primary")
  assert_false(physical_equal(s_baked1, s_baked2))
  assert_eq(
    s_baked2,
    StyleEngine::new(design=ds2).resolve(class_str="shadow-primary"),
  )
  // Structural change clears parsed_cache back to empty sentinel.
  let ds3 = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    radii: Some(Map([("lg", 20.0)])),
  })
  e.set_design(ds3)
  assert_eq(e.parsed_cache.length(), 1)
}

///|
test "Wave3E P1-4: baked-color static classes never stick in static_style_cache after parsed_cache rotation" {
  let base = @TailwindTokens.default_design_system()
  let ds1 = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0x112233FFU)])),
  })
  let ds2 = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0xDD4422FFU)])),
  })
  let e = StyleEngine::new(design=ds1)
  let d1 = e.resolve(class_str="shadow-sm shadow-primary")
  let ts1 = e.resolve(class_str="text-shadow-primary")
  assert_eq(d1.visuals.view.shadows[0].color, 0x112233FFU)
  assert_eq(
    ts1.child_inherited.custom_props.get("--tw-text-shadow-color"),
    Some("rgb(17, 34, 51)"),
  )
  assert_eq(e.static_style_cache.contains("shadow-sm shadow-primary"), false)
  assert_eq(e.static_style_cache.contains("text-shadow-primary"), false)
  // Overflow parsed_cache (> 2 generations of 2048 entries) so old parsed entries rotate out.
  for i in 0..<4200 {
    ignore(e.resolve(class_str="w-[\{i}px] text-primary"))
  }
  e.set_design(ds2)
  let d2 = e.resolve(class_str="shadow-sm shadow-primary")
  let ts2 = e.resolve(class_str="text-shadow-primary")
  assert_eq(d2.visuals.view.shadows[0].color, 0xDD4422FFU)
  assert_eq(
    ts2.child_inherited.custom_props.get("--tw-text-shadow-color"),
    Some("rgb(221, 68, 34)"),
  )
}

///|
test "Wave6A: StyleEngine resolves all 10 deferred *Theme utilities dynamically across set_design & dark with 0 parsed evictions" {
  let base = @TailwindTokens.default_design_system()
  let ds1 = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0x112233FFU)])),
    dark: Some(Map([("primary", 0x334455FFU)])),
  })
  let ds2 = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0xDD4422FFU)])),
    dark: Some(Map([("primary", 0x2299EEFFU)])),
  })
  let e = StyleEngine::new(design=ds1)
  let cls = "shadow-sm shadow-primary inset-shadow-sm inset-shadow-primary ring-2 ring-offset-2 ring-offset-primary fill-primary stroke-primary"
  let d1 = e.resolve(class_str=cls)
  let ts1 = e.resolve(
    class_str="text-shadow-primary drop-shadow-primary divide-primary caret-primary accent-primary",
  )
  assert_eq(d1.visuals.view.shadows[0].color, 0x112233FFU)
  assert_eq(
    ts1.child_inherited.custom_props.get("--tw-text-shadow-color"),
    Some("rgb(17, 34, 51)"),
  )
  let before_len = e.parsed_cache.length()
  assert_eq(e.static_style_cache.contains(cls), false)
  e.set_design(ds2)
  assert_eq(e.parsed_cache.length(), before_len)
  let d2 = e.resolve(class_str=cls)
  let ts2 = e.resolve(
    class_str="text-shadow-primary drop-shadow-primary divide-primary caret-primary accent-primary fill-primary stroke-primary",
  )
  let outer2 = d2.visuals.view.shadows.filter(fn(s) { !s.inset && s.blur > 0.0 })
  assert_true(outer2.length() >= 1)
  assert_eq(outer2[0].color, 0xDD4422FFU)
  let inset2 = d2.visuals.view.shadows.filter(fn(s) { s.inset })
  assert_true(inset2.length() >= 1)
  assert_eq(inset2[0].color, 0xDD4422FFU)
  let offset2 = d2.visuals.view.shadows.filter(fn(s) {
    !s.inset && s.blur == 0.0 && s.spread == 2.0
  })
  assert_true(offset2.length() >= 1)
  assert_eq(offset2[0].color, 0xDD4422FFU)
  assert_eq(ts2.class_props.divide_color, Some(0xDD4422FFU))
  let ts2_chk = e.resolve(
    class_str="accent-primary",
    default_chrome=System(SystemChromeSpec::new(Checkbox)),
  )
  assert_eq(
    ts2_chk.visuals.system.unwrap().tint_color,
    Some(@TailwindTokens.RgbaColor::from_u32(0xDD4422FFU)),
  )
  let tw_light = e.compiler.resolve(
    "fill-primary stroke-primary caret-primary accent-primary",
    @Tailwind.TwContext::default(),
  )
  assert_eq(tw_light.fill, Some("rgb(221, 68, 34)"))
  assert_eq(tw_light.stroke, Some("rgb(221, 68, 34)"))
  assert_eq(tw_light.caret_color, Some("rgb(221, 68, 34)"))
  assert_eq(tw_light.accent_color, Some("rgb(221, 68, 34)"))
  assert_eq(
    ts2.child_inherited.custom_props.get("--tw-text-shadow-color"),
    Some("rgb(221, 68, 34)"),
  )
  assert_eq(
    ts2.child_inherited.custom_props.get("--tw-drop-shadow-color"),
    Some("rgb(221, 68, 34)"),
  )
  let dark_inh = { ..InheritedContext::default(), dark: true, }
  let d2_dark = e.resolve(class_str=cls, inherited=dark_inh)
  let outer_dark = d2_dark.visuals.view.shadows.filter(fn(s) {
    !s.inset && s.blur > 0.0
  })
  assert_true(outer_dark.length() >= 1)
  assert_eq(outer_dark[0].color, 0x2299EEFFU)
  let inset_dark = d2_dark.visuals.view.shadows.filter(fn(s) { s.inset })
  assert_true(inset_dark.length() >= 1)
  assert_eq(inset_dark[0].color, 0x2299EEFFU)
  let offset_dark = d2_dark.visuals.view.shadows.filter(fn(s) {
    !s.inset && s.blur == 0.0 && s.spread == 2.0
  })
  assert_true(offset_dark.length() >= 1)
  assert_eq(offset_dark[0].color, 0x2299EEFFU)
  let tw_dark = e.compiler.resolve(
    "fill-primary stroke-primary caret-primary accent-primary",
    { ..@Tailwind.TwContext::default(), dark: true, },
  )
  assert_eq(tw_dark.fill, Some("rgb(34, 153, 238)"))
  assert_eq(tw_dark.stroke, Some("rgb(34, 153, 238)"))
  assert_eq(tw_dark.caret_color, Some("rgb(34, 153, 238)"))
  assert_eq(tw_dark.accent_color, Some("rgb(34, 153, 238)"))
}

///|
test "Wave8C default_align_center matches align_items Override(Center) and hits final_memo" {
  let e1 = StyleEngine::new()
  let e2 = StyleEngine::new()
  let center_patch = { ..StylePatch::empty(), align_items: Override(Center), }

  let r_fast = e1.resolve(class_str="flex flex-row", default_align_center=true)
  let r_patch = e2.resolve(class_str="flex flex-row", base_patch=center_patch)
  assert_eq(r_fast.layout, r_patch.layout)
  assert_eq(r_fast.visuals, r_patch.visuals)
  assert_eq(r_fast.layout.align_items, @Taffy.AlignItems::Center)

  // Calling twice with default_align_center=true hits final_memo (shared output + cache_hits)
  let hits_before = e1.cache_hits()
  let r_fast2 = e1.resolve(class_str="flex flex-row", default_align_center=true)
  assert_true(physical_equal(r_fast, r_fast2))
  assert_eq(e1.cache_hits(), hits_before + 1L)

  // Tailwind items-start still overrides default_align_center
  let r_start = e1.resolve(
    class_str="flex flex-row items-start",
    default_align_center=true,
  )
  assert_eq(r_start.layout.align_items, @Taffy.AlignItems::FlexStart)

  // Inline Unset resets align_items to Stretch identically to masked base_patch
  let unset_patch = { ..StylePatch::empty(), align_items: Unset, }
  let r_unset_fast = e1.resolve(
    class_str="flex flex-row",
    inline_patch=unset_patch,
    default_align_center=true,
  )
  let r_unset_patch = e2.resolve(
    class_str="flex flex-row",
    base_patch=center_patch,
    inline_patch=unset_patch,
  )
  assert_eq(r_unset_fast.layout.align_items, @Taffy.AlignItems::Stretch)
  assert_eq(r_unset_fast.layout, r_unset_patch.layout)
}
