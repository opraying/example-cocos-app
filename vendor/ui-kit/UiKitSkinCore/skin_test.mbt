///|
test "Skin::design composes base parts, overlay, name; cached" {
  let before = @UiKitSkinCore.designs_composed_count()
  let skin = @UiKitSkinCore.Skin::new(
    "@acme/neon",
    base=@tw.default_design_system(),
    parts=Map([("card.root", "rounded-[6px] bg-card")]),
    palette=@UiKitSkinCore.family_palette(@tw.SemanticFamily::Synth),
  )
  let d = skin.design()
  assert_eq(d.name, "@acme/neon")
  // extend_spec merges the overlay into the base class list.
  assert_true(
    @UiKitSkinCore.part_class(d, "card.root").contains("rounded-[6px]"),
  )
  assert_true(
    @UiKitSkinCore.part_class(d, "button.root.primary.md").contains(
      "--color-primary-edge",
    ),
  )
  ignore(skin.design())
  assert_eq(@UiKitSkinCore.designs_composed_count(), before + 1)
}

///|
test "palette is the skin's own, never inferred from its name" {
  // A community skin whose name contains every old heuristic keyword.
  let synth = @UiKitSkinCore.family_palette(@tw.SemanticFamily::Synth)
  let skin = @UiKitSkinCore.Skin::new(
    "@acme/neon-shadcn-terminal",
    base=@tw.default_design_system(),
    palette=synth,
  )
  assert_eq(skin.palette_for(false), synth.light)
  assert_eq(skin.palette_for(true), synth.dark)
  let neutral = @UiKitSkinCore.family_palette(@tw.SemanticFamily::Neutral)
  assert_true(skin.palette_for(false) != neutral.light)
}

///|
test "palette_from_tokens follows the design's color tokens" {
  let spec = @tw.default_design_system()
  let p = @UiKitSkinCore.palette_from_tokens(spec)
  let bg = spec.resolve_color("background").unwrap()
  assert_eq(p.light.canvas, (bg >> 8) & 0xFFFFFFU)
  let dark_bg = spec.resolve_color("background", dark=true).unwrap()
  assert_eq(p.dark.canvas, (dark_bg >> 8) & 0xFFFFFFU)
}

///|
test "part_class conflict-merges extra overrides; base fallback for bare specs" {
  let d = @UiKitSkinCore.default_design()
  let merged = @UiKitSkinCore.part_class(
    d,
    "button.root.primary.md",
    extra="px-8",
  )
  assert_true(merged.contains("px-8"))
  // A spec without kit parts still resolves through the base table.
  assert_true(
    !@UiKitSkinCore.part_class(@tw.default_design_system(), "switch.track").is_empty(),
  )
  let upgraded = @UiKitSkinCore.with_base_parts(@tw.default_design_system())
  assert_true(
    @UiKitSkinCore.part_class(upgraded, "card.root").contains(
      "[backdrop-filter:var(--surface-backdrop)]",
    ),
  )
}

///|
test "required part keys are the sorted base table keys" {
  let keys = @UiKitSkinCore.required_part_keys()
  assert_true(keys.length() >= @UiKitSkinCore.base_parts().length())
  assert_true(keys.contains("card.title"))
  assert_true(keys.contains("table.root"))
  assert_true(@UiKitSkinCore.is_required_part_key("switch.thumb"))
  assert_true(!@UiKitSkinCore.is_required_part_key("switch.thumbb"))
}
