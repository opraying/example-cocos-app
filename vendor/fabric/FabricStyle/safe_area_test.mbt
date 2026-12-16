///|
test "FabricStyle safe-area padding utilities combine additively with p-*/px-*/py-*/pt-*, base_class, and base_patch" {
  let engine = @FabricStyle.StyleEngine::new()
  let portrait : @FabricStyle.StyleContext = @FabricStyle.InheritedContext::default().with_safe_area(
    59.0, 0.0, 34.0, 0.0,
  )
  let landscape_left = portrait.with_safe_area(0.0, 0.0, 21.0, 59.0)
  let landscape_right = portrait.with_safe_area(0.0, 59.0, 21.0, 0.0)

  // Header bar: px-4 py-3 pt-safe (order-independent with pt-safe px-4 py-3)
  let hdr_a = engine.resolve(class_str="px-4 py-3 pt-safe", inherited=portrait)
  let hdr_b = engine.resolve(class_str="pt-safe px-4 py-3", inherited=portrait)
  assert_eq(hdr_a.layout.padding.top, 71.0)
  assert_eq(hdr_a.layout.padding.right, 16.0)
  assert_eq(hdr_a.layout.padding.bottom, 12.0)
  assert_eq(hdr_a.layout.padding.left, 16.0)
  assert_eq(hdr_b.layout.padding, hdr_a.layout.padding)
  assert_true((hdr_a.deps & @FabricStyle.TW_DEP_SAFE_AREA) != 0U)

  // All-sides p-safe + p-4
  let full = engine.resolve(class_str="p-4 p-safe", inherited=portrait)
  assert_eq(full.layout.padding.top, 75.0)
  assert_eq(full.layout.padding.right, 16.0)
  assert_eq(full.layout.padding.bottom, 50.0)
  assert_eq(full.layout.padding.left, 16.0)

  // Landscape Dynamic Island left <-> right swap with px-safe, pl-safe, pr-safe, pb-safe, py-safe
  let px_left = engine.resolve(
    class_str="px-2 px-safe",
    inherited=landscape_left,
  )
  assert_eq(px_left.layout.padding.left, 67.0)
  assert_eq(px_left.layout.padding.right, 8.0)

  let px_right = engine.resolve(
    class_str="px-2 px-safe",
    inherited=landscape_right,
  )
  assert_eq(px_right.layout.padding.left, 8.0)
  assert_eq(px_right.layout.padding.right, 67.0)

  let py_only = engine.resolve(class_str="py-safe", inherited=portrait)
  assert_eq(py_only.layout.padding.top, 59.0)
  assert_eq(py_only.layout.padding.bottom, 34.0)

  let pl_only = engine.resolve(
    class_str="pl-3 pl-safe",
    inherited=landscape_left,
  )
  assert_eq(pl_only.layout.padding.left, 71.0)

  let pr_only = engine.resolve(
    class_str="pr-3 pr-safe",
    inherited=landscape_right,
  )
  assert_eq(pr_only.layout.padding.right, 71.0)

  // Multi-pass base_class + class_str does not clobber or double-add safe area
  let multi = engine.resolve(
    base_class="pt-safe",
    class_str="p-4",
    inherited=portrait,
  )
  assert_eq(multi.layout.padding.top, 75.0)
  assert_eq(multi.layout.padding.bottom, 16.0)

  // base_patch padding + pt-safe adds safe-area on top of base_patch
  let base_p : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    padding: Override(@Taffy.Edges::all(10.0)),
  }
  let patched = engine.resolve(
    class_str="pt-safe",
    base_patch=base_p,
    inherited=portrait,
  )
  assert_eq(patched.layout.padding.top, 69.0)
  assert_eq(patched.layout.padding.left, 10.0)

  // Explicit inline_patch padding still has highest priority
  let inline_p : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    padding: Override(@Taffy.Edges::all(4.0)),
  }
  let overridden = engine.resolve(
    class_str="p-4 pt-safe",
    inline_patch=inline_p,
    inherited=portrait,
  )
  assert_eq(overridden.layout.padding.top, 4.0)
}

///|
test "FabricStyle safe-area dependency mask, selective should_restyle_context, and cache stability" {
  let engine = @FabricStyle.StyleEngine::new()
  assert_true(engine.has_dynamic_deps("px-4 pt-safe"))
  assert_eq(
    engine.class_deps("px-4 pt-safe") & @FabricStyle.TW_DEP_SAFE_AREA,
    @FabricStyle.TW_DEP_SAFE_AREA,
  )
  assert_false(engine.has_dynamic_deps("px-4 py-3 bg-white"))
  assert_eq(
    engine.class_deps("px-4 py-3 bg-white") & @FabricStyle.TW_DEP_SAFE_AREA,
    0U,
  )

  let portrait = @FabricStyle.InheritedContext::default().with_safe_area(
    59.0, 0.0, 34.0, 0.0,
  )
  let keyboard_up = portrait.with_safe_area(59.0, 0.0, 336.0, 0.0)
  let island_right = portrait.with_safe_area(0.0, 59.0, 21.0, 0.0)

  // Only classes with *-safe report dirty when safe_area changes
  assert_true(
    engine.should_restyle_context("px-4 py-3 pb-safe", portrait, keyboard_up),
  )
  assert_true(
    engine.should_restyle_context("px-4 py-3 px-safe", portrait, island_right),
  )
  assert_false(
    engine.should_restyle_context("px-4 py-3 bg-white", portrait, keyboard_up),
  )
  assert_false(
    engine.should_restyle_context(
      "dark:bg-slate-900 hover:bg-blue-500", portrait, island_right,
    ),
  )

  // Re-resolving across 60fps keyboard safe-area frames hits resolved_cache (0 extra misses)
  let r0 = engine.resolve(class_str="px-4 py-3 pb-safe", inherited=portrait)
  assert_eq(r0.layout.padding.bottom, 46.0)
  let misses_before = engine.cache_misses()
  let hits_before = engine.cache_hits()
  let r1 = engine.resolve(class_str="px-4 py-3 pb-safe", inherited=keyboard_up)
  assert_eq(r1.layout.padding.bottom, 348.0)
  assert_eq(engine.cache_misses(), misses_before)
  assert_eq(engine.cache_hits(), hits_before + 1L)
}
