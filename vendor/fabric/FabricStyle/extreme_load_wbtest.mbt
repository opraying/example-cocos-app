///|
test "extreme load: 12000 distinct dynamic classes stay cache-bounded" {
  let engine = StyleEngine::new()
  let inh = InheritedContext::default()
  for i = 0; i < 12000; i = i + 1 {
    let cls = "w-[\{i}px] h-[\{(i % 200) + 10}px] p-[\{i % 16}px]"
    let res = engine.resolve(class_str=cls, inherited=inh)
    assert_true(res.visuals.view.opacity >= 0.0)
    assert_true(engine.parsed_cache.length() <= 4096)
    assert_true(engine.resolved_cache.length() <= 2048)
    assert_true(engine.static_style_cache.length() <= 4096)
  }
}

///|
test "extreme load: 5000-node warm resolve" {
  let engine = StyleEngine::new()
  let inh = InheritedContext::default()
  let classes = [
    "flex-row items-center justify-between px-3 py-2 bg-surface rounded-md", "text-sm font-medium text-foreground",
    "text-xs text-muted", "px-2 py-1 rounded bg-primary text-primary-foreground",
    "w-4 h-4 rounded-full bg-accent",
  ]
  for i = 0; i < 5000; i = i + 1 {
    let cls = classes[i % 5]
    let res = engine.resolve(class_str=cls, inherited=inh)
    assert_true(res.visuals.view.opacity >= 0.0)
  }
}
