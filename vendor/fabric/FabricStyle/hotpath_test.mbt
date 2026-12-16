///|
test "hot path: diff_visuals None sets all, identical keeps all" {
  let engine = @FabricStyle.StyleEngine::new()
  let r = engine.resolve(
    class_str="bg-blue-500 border border-red-500 rounded-lg shadow-md text-sm font-bold italic underline cursor-pointer opacity-50",
  )
  let (p0, c0) = @FabricStyle.diff_visuals(None, r.visuals)
  assert_true(c0)
  assert_eq(p0.background, Set(r.visuals.view.background))
  assert_eq(p0.font_size, Set(r.visuals.text.font_size))
  assert_eq(p0.system, Set(r.visuals.system))
  assert_eq(p0.chrome_mode, Set(r.visuals.chrome_mode))
  let (p1, c1) = @FabricStyle.diff_visuals(Some(r.visuals), r.visuals)
  assert_false(c1)
  assert_eq(p1.background, Keep)
  assert_eq(p1.shadows, Keep)
  assert_eq(p1.italic, Keep)
  assert_eq(p1.system, Keep)
  let r2 = engine.resolve(class_str="bg-red-500 text-sm")
  let (p2, c2) = @FabricStyle.diff_visuals(Some(r.visuals), r2.visuals)
  assert_true(c2)
  assert_eq(p2.background, Set(r2.visuals.view.background))
  assert_eq(p2.font_size, Keep)
}

///|
test "hot path: resolve caches give identical results and count hits" {
  let engine = @FabricStyle.StyleEngine::new()
  let cls = "flex flex-row gap-2 p-4 bg-white hover:bg-gray-100 text-black"
  let a = engine.resolve(class_str=cls, states=0U)
  let misses = engine.cache_misses()
  let hits = engine.cache_hits()
  let b = engine.resolve(class_str=cls, states=0U)
  assert_eq(engine.cache_misses(), misses)
  assert_true(engine.cache_hits() > hits)
  assert_eq(a.visuals, b.visuals)
  assert_eq(a.tracked_states, b.tracked_states)
  // Static (dependency-free) path.
  let s1 = engine.resolve(class_str="p-2 bg-black")
  let s2 = engine.resolve(class_str="p-2 bg-black")
  assert_eq(s1.visuals, s2.visuals)
  // Uncached path (group states) still resolves the same visuals.
  let g = engine.resolve(class_str=cls, states=0U, group_states=Map([]))
  assert_eq(g.visuals, a.visuals)
  // CSS custom props propagate to children.
  let v = engine.resolve(class_str="[--brand:#ff0000] p-1")
  let v2 = engine.resolve(class_str="p-1")
  assert_eq(v2.child_inherited.custom_props.length(), 0)
  ignore(v)
}

///|
test "bench: resolve cached (state deps) x64" (b : @bench.T) {
  let engine = @FabricStyle.StyleEngine::new()
  let cls = "flex flex-row gap-2 p-4 bg-white hover:bg-gray-100 text-black rounded-md"
  b.bench(() => {
    for i = 0; i < 64; i = i + 1 {
      b.keep(
        engine.resolve(class_str=cls, states=(i % 2).reinterpret_as_uint()),
      )
    }
  })
}

///|
test "bench: resolve static-shareable x64" (b : @bench.T) {
  let engine = @FabricStyle.StyleEngine::new()
  b.bench(() => {
    for i = 0; i < 64; i = i + 1 {
      b.keep(engine.resolve(class_str="p-2 bg-black rounded"))
    }
  })
}

///|
test "bench: diff_visuals identical x64" (b : @bench.T) {
  let engine = @FabricStyle.StyleEngine::new()
  let r = engine.resolve(
    class_str="bg-blue-500 border border-red-500 rounded-lg shadow-md text-sm font-bold",
  )
  let v = Some(r.visuals)
  b.bench(() => {
    for i = 0; i < 64; i = i + 1 {
      b.keep(@FabricStyle.diff_visuals(v, r.visuals))
    }
  })
}

///|
test "bench: resolve tree classes, inherited context + position x64" (
  b : @bench.T,
) {
  let engine = @FabricStyle.StyleEngine::new()
  let inh = {
    ..@FabricStyle.InheritedContext::default(),
    viewport_w: 1280.0,
    viewport_h: 800.0,
    container_w: 1280.0,
  }
  let classes = [
    "flex flex-row items-center justify-between gap-3 px-4 py-2 bg-white hover:bg-gray-100 border-b border-gray-200 transition-colors duration-150",
    "text-sm font-medium text-gray-900 truncate", "text-xs text-gray-500 leading-tight",
    "px-3 py-1.5 rounded-md bg-blue-500 hover:bg-blue-600 active:bg-blue-700 text-white text-sm font-semibold cursor-pointer transition-all duration-200 ease-out",
  ]
  b.bench(() => {
    for i = 0; i < 64; i = i + 1 {
      b.keep(
        engine.resolve(
          class_str=classes[i % 4],
          inherited=inh,
          position=if i % 2 == 0 { 8U } else { 16U },
        ),
      )
    }
  })
}
