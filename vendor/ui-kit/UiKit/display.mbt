///|
/// Tier 1 Display & Feedback Primitives (`separator`, `callout`, `skeleton`, `avatar`, `kbd`).

///|
/// Horizontal or vertical hairline separator.
pub fn[Msg, R] separator(
  vertical~ : Bool = false,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let part = if vertical { "separator.vertical" } else { "separator.root" }
  let cls = part_class(design, part, extra=extra_class)
  styled_el(tag_divider, "separator-root", cls, role="separator", testid?, key?)
  .attr("aria-orientation", if vertical { "vertical" } else { "horizontal" })
  .to_node()
}

///|
/// Semantic Callout banner (`tone`: `"neutral"|"info"|"success"|"warning"|"danger"`).
pub fn[Msg, R] callout(
  children : ArrayView[@ui.ViewNode[Msg, R]],
  title~ : String = "",
  tone~ : String = "neutral",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "callout.\{tone}", extra=extra_class)
  let items : Array[@ui.ViewNode[Msg, R]] = []
  if !title.is_empty() {
    let title_cls = part_class(design, "callout.title.\{tone}")
    items.push(styled_text("callout-title", title_cls, title))
  }
  for child in children {
    items.push(child)
  }
  styled_el(tag_vstack, "callout-root", root_cls, role="note", testid?, key?).children(
    items,
  )
}

///|
/// Loading Skeleton placeholder (`variant`: `"text"|"block"|"circle"`).
pub fn[Msg, R] skeleton(
  variant~ : String = "block",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let cls = part_class(design, "skeleton.\{variant}", extra=extra_class)
  styled_el(
    tag_vstack,
    "skeleton-root",
    cls,
    role="presentation",
    testid?,
    key?,
  )
  .attr("aria-hidden", "true")
  .to_node()
}

///|
/// Avatar badge (`size`: `"sm"|"md"|"lg"`, `tone`: `"accent"|"neutral"|"success"|"warning"|"danger"`).
pub fn[Msg, R] avatar(
  initials : String,
  size~ : String = "md",
  tone~ : String = "accent",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(
    design,
    "avatar.root.\{size}.\{tone}",
    extra=extra_class,
  )
  let text_cls = part_class(design, "avatar.initials")
  styled_el(tag_hstack, "avatar-root", root_cls, role="img", testid?, key?)
  .attr("aria-label", initials)
  .children([styled_text("avatar-initials", text_cls, initials)])
}

///|
/// Keyboard shortcut keycap (`kbd`).
pub fn[Msg, R] kbd(
  text : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  label_class~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "kbd.root", extra=extra_class)
  let lbl_cls = part_class(design, "kbd.label", extra=label_class)
  styled_el(tag_hstack, "kbd-root", root_cls, testid?, key?).children([
    styled_text("kbd-label", lbl_cls, text),
  ])
}
