///|
test "every builtin skin passes check_skin" {
  for e in @skins.builtin_skins() {
    let issues = @UiKitSkinTesting.check_skin(e.skin())
    if !issues.is_empty() {
      fail(
        e.name +
        ": " +
        issues.length().to_string() +
        " issues, first " +
        (match issues[0] {
          UnknownPartKey(k)
          | EmptyPart(k)
          | UncompiledPart(k)
          | UnitlessBracketLength(k, _) => k
        }),
      )
    }
  }
}

///|
test "check_skin flags unknown overlay keys and unitless bracket lengths" {
  let skin = @skin.Skin::new(
    "@acme/typo",
    base=@tw.default_design_system(),
    parts=Map([
      ("button.root.primry.md", "h-8"),
      ("card.root", "h-[32] rounded-md"),
    ]),
    palette=@skin.family_palette(@tw.SemanticFamily::Apple),
  )
  let issues = @UiKitSkinTesting.check_skin(skin)
  assert_true(issues.contains(UnknownPartKey("button.root.primry.md")))
  assert_true(
    issues.contains(UnitlessBracketLength("card.root", "h-[32] rounded-md")),
  )
}

///|
test "the SkinCore base table itself has no unitless bracket lengths" {
  for k, v in @skin.base_parts() {
    if @UiKitSkinTesting.has_unitless_bracket_length(v) {
      fail("unitless [digits] in base part " + k + ": " + v)
    }
  }
}

///|
test "all 8 builtin skins generate non-empty valid TailwindSheet CSS and variables" {
  let entries = @skins.builtin_skins()
  assert_eq(entries.length(), 8)
  for e in entries {
    let skin = e.skin()
    let design = skin.design()
    let sheet = @Tailwind.TailwindSheet::new(design~)
    assert_eq(@UiKitSkinTesting.check_skin(skin), [])
    for k in @skin.required_part_keys() {
      let cls = @skin.part_class(design, k)
      let compiled = sheet.compiler.compile(cls)
      if compiled.rules.is_empty() {
        fail(e.name + " part " + k + " compiled to 0 CSS rules: " + cls)
      }
      sheet.add_compiled(compiled)
    }
    let vars_css = design.to_css_variables_stylesheet()
    let sheet_css = sheet.to_css()
    assert_true(vars_css.contains(":root"))
    assert_true(vars_css.contains("--"))
    assert_true(sheet.rule_count() > 200)
    assert_true(sheet_css.length() > 1000)
    assert_true(sheet_css.contains("{"))
    assert_true(sheet_css.contains("}"))
  }
}
