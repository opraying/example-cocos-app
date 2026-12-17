///|
test "expand covers macos, opaque, and glass family" {
  let macos = expand_window_chrome("macos")
  assert_eq(macos.titlebar_style, Some("transparent"))
  assert_eq(macos.window_material, None)
  let opaque = expand_window_chrome("opaque")
  assert_eq(opaque.titlebar_style, Some("default"))
  assert_eq(opaque.window_material, None)
  let glass = expand_window_chrome("glass")
  assert_eq(glass.titlebar_style, Some("transparent"))
  assert_eq(glass.window_material, Some("under-window"))
  assert_eq(expand_window_chrome("glass-hud").window_material, Some("hud"))
  assert_eq(expand_window_chrome("nope"), empty_fields)
}

///|
test "resolve lets explicit win and does not invent slot materials" {
  let hidden = resolve_window_chrome({
    window_chrome: Some("glass"),
    titlebar_style: Some("hidden"),
    window_material: None,
    sidebar_material: None,
    content_material: None,
    trailing_material: None,
    transparent: None,
  })
  assert_eq(hidden.titlebar_style, Some("hidden"))
  assert_eq(hidden.window_material, Some("under-window"))
  let slots = resolve_window_chrome({
    window_chrome: Some("glass"),
    titlebar_style: None,
    window_material: None,
    sidebar_material: Some("header-view"),
    content_material: Some("under-window"),
    trailing_material: Some("popover"),
    transparent: None,
  })
  assert_eq(slots.titlebar_style, Some("transparent"))
  assert_eq(slots.window_material, Some("under-window"))
  assert_eq(slots.sidebar_material, Some("header-view"))
  assert_eq(slots.content_material, Some("under-window"))
  assert_eq(slots.trailing_material, Some("popover"))
  let macos = resolve_window_chrome({
    window_chrome: Some("macos"),
    titlebar_style: None,
    window_material: None,
    sidebar_material: None,
    content_material: None,
    trailing_material: None,
    transparent: None,
  })
  assert_eq(macos.sidebar_material, None)
}

///|
test "resolve forwards transparent false" {
  let restored = resolve_window_chrome({
    window_chrome: Some("glass"),
    titlebar_style: None,
    window_material: None,
    sidebar_material: None,
    content_material: None,
    trailing_material: None,
    transparent: Some(false),
  })
  assert_eq(restored.transparent, Some(false))
  assert_eq(restored.window_material, Some("under-window"))
}

///|
test "material / toolbar / separator / preset guards" {
  assert_eq(is_window_material_name("titlebar"), true)
  assert_eq(is_window_material_name("header-view"), true)
  assert_eq(is_window_material_name("not-a-material"), false)
  assert_eq(is_toolbar_style_name("unifiedCompact"), true)
  assert_eq(is_toolbar_style_name("preference"), false)
  assert_eq(is_titlebar_separator_style_name("shadow"), true)
  assert_eq(is_titlebar_separator_style_name("thick"), false)
  assert_eq(is_window_chrome_preset("glass-sheet"), true)
  assert_eq(is_window_chrome_preset("panel"), false)
  assert_eq(material_names.length(), 14)
  assert_eq(preset_names.length(), 7)
}
