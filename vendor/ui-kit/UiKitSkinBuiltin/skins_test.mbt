///|
test "listing builtin skins constructs none; lookup constructs only the one" {
  let before = @skin.skins_constructed_count()
  let all = @UiKitSkinBuiltin.builtin_skins()
  assert_eq(all.length(), 8)
  assert_eq(@skin.skins_constructed_count(), before)
  let w = @UiKitSkinBuiltin.find_skin("fluent").unwrap()
  assert_eq(w.name, "@ui-kit/winui3")
  let after_one = @skin.skins_constructed_count()
  assert_true(after_one <= before + 1)
  ignore(@UiKitSkinBuiltin.winui3())
  assert_eq(@skin.skins_constructed_count(), after_one)
}

///|
test "builtin names and aliases resolve" {
  assert_eq(
    @UiKitSkinBuiltin.find_skin("apple-hig").unwrap().name,
    "@ui-kit/apple-hig",
  )
  assert_eq(
    @UiKitSkinBuiltin.find_skin("Material3").unwrap().name,
    "@ui-kit/material3",
  )
  assert_eq(
    @UiKitSkinBuiltin.find_skin("cartridge").unwrap().name,
    "@ui-kit/cartridge",
  )
  assert_eq(
    @UiKitSkinBuiltin.find_skin("@ui-kit/8bit").unwrap().name,
    "@ui-kit/8bit",
  )
  assert_true(@UiKitSkinBuiltin.find_skin("@acme/neon") is None)
}

///|
test "all builtin skins resolve sample parts and compile" {
  let sample_parts = [
    "button.root.primary.md", "button.label.primary", "badge.root.info", "badge.label.info",
    "card.root", "card.description", "switch.track", "switch.thumb", "checkbox.indicator",
    "tabs.track", "tab.root",
  ]
  for e in @UiKitSkinBuiltin.builtin_skins() {
    let ds = e.skin().design()
    assert_eq(ds.name, e.name)
    for part in sample_parts {
      assert_true(!@skin.part_class(ds, part).is_empty())
      assert_true(@skin.compile_part(ds, part).rules.length() > 0)
    }
  }
}

///|
test "Shadcn and 8bit skins resolve geometry and font tokens" {
  let shadcn = @UiKitSkinBuiltin.shadcn().design()
  assert_true(@skin.part_class(shadcn, "card.root").contains("rounded-[6px]"))
  let sh_btn = @tw_compiler.ResolvedStyle::default()
  @skin.compile_part(shadcn, "button.root.secondary.md").apply_with_props(
    @tw_compiler.TwContext::default(),
    shadcn,
    sh_btn,
    @tw_compiler.ClassProps::default(),
  )
  assert_eq(sh_btn.height, Some(@tw.CssLength::Points(32.0)))
  assert_eq(sh_btn.border_radius, 6.0)
  assert_eq(sh_btn.border_width, 1.0)
  let eightbit = @UiKitSkinBuiltin.eightbit().design()
  let eb_card = @tw_compiler.ResolvedStyle::default()
  @skin.compile_part(eightbit, "card.root").apply_with_props(
    @tw_compiler.TwContext::default(),
    eightbit,
    eb_card,
    @tw_compiler.ClassProps::default(),
  )
  assert_eq(eb_card.border_radius, 0.0)
  assert_eq(eb_card.border_width, 2.0)
  assert_eq(eb_card.font_family, Some("mono"))
}
