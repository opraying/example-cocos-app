///|
test "P4c catalog: core + widget entries cover exactly the ComponentSpec catalog" {
  let reg = @UiKitComponents.catalog_registry()
  @UiKitComponents.add_all(reg, @widgets.widget_bag_defs())
  let names = reg.names()
  let spec_names = @spec.all_component_specs().map(fn(s) { s.js_name })
  names.sort()
  spec_names.sort()
  assert_eq(names, spec_names)
  assert_eq(names.length(), 69)
}

///|
test "P5: required part list is registry-derived — every registered slot part key is required and compiles" {
  let reg = @UiKitComponents.catalog_registry()
  @UiKitComponents.add_all(reg, @widgets.widget_bag_defs())
  let slot_keys : Array[String] = []
  for s in reg.specs() {
    for sl in s.slots {
      if !slot_keys.contains(sl.part_key) {
        slot_keys.push(sl.part_key)
      }
    }
  }
  for k in slot_keys {
    assert_true(@skin.is_required_part_key(k))
  }
  // The env built over the full registry validates its parts for every builtin skin.
  for e in @skins.builtin_skins() {
    let env = @UiKitAuthoring.KitEnv::new(
      e.skin(),
      reg,
      @spec.AgentRegistry::new(),
    )
    assert_true(env.validate_parts() is Ok(_))
  }
  // The required list = SkinCore base (tailwind defaults ∪ base table), which
  // now contains every registry slot key.
  assert_true(@skin.required_part_keys().length() >= slot_keys.length())
}
