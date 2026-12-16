///|
/// Unit tests for `TouchActionSpec`, `PointerEventsMode`, `CursorMode`, and `tab-index`
/// resolution through `FabricStyle::StyleEngine`, `StylePatch`, `diff_visuals`, and `can_elide_view`.

///|
test "TouchActionSpec resolves Tailwind touch-* utilities, composition, reset, and variants" {
  let engine = @FabricStyle.StyleEngine::new()
  let empty = engine.resolve_touch_action("")
  assert_false(empty.is_specified())
  assert_eq(empty.to_css(), "")
  assert_true(empty.allows_pan_x())
  assert_true(empty.allows_pan_y())
  assert_true(empty.allows_pinch())

  let unrelated = engine.resolve_touch_action("w-full overflow-y-auto")
  assert_false(unrelated.is_specified())
  assert_eq(unrelated.to_css(), "")

  let none_t = engine.resolve_touch_action("touch-none")
  assert_true(none_t.is_specified())
  assert_false(none_t.pan_x)
  assert_false(none_t.pan_y)
  assert_false(none_t.pinch)
  assert_false(none_t.allows_pinch())
  assert_eq(none_t.to_css(), "none")

  let pan_y = engine.resolve_touch_action("touch-pan-y")
  assert_true(pan_y.pan_y)
  assert_false(pan_y.pan_x)
  assert_false(pan_y.pinch)
  assert_eq(pan_y.to_css(), "pan-y")

  let pan_x = engine.resolve_touch_action("touch-pan-x")
  assert_true(pan_x.pan_x)
  assert_eq(pan_x.to_css(), "pan-x")

  let pinch = engine.resolve_touch_action("touch-pinch-zoom")
  assert_true(pinch.pinch)
  assert_eq(pinch.to_css(), "pinch-zoom")

  let combo = engine.resolve_touch_action("touch-pan-y touch-pinch-zoom")
  assert_true(combo.pan_y)
  assert_true(combo.pinch)
  assert_false(combo.pan_x)
  assert_eq(combo.to_css(), "pan-y pinch-zoom")

  let manip = engine.resolve_touch_action("touch-manipulation")
  assert_true(manip.pan_x)
  assert_true(manip.pan_y)
  assert_true(manip.pinch)
  assert_false(manip.is_auto)
  assert_eq(manip.to_css(), "manipulation")

  let auto_t = engine.resolve_touch_action("touch-auto")
  assert_true(auto_t.is_specified())
  assert_true(auto_t.is_auto)
  assert_true(auto_t.allows_pinch())
  assert_eq(auto_t.to_css(), "auto")

  // Later none resets earlier pan axes.
  let reset = engine.resolve_touch_action("touch-pan-y touch-none")
  assert_true(reset.is_specified())
  assert_false(reset.pan_y)
  assert_eq(reset.to_css(), "none")

  // One-way pans mark unmapped and do not claim bidirectional pan_x.
  let one_way = engine.resolve_touch_action("touch-pan-left")
  assert_true(one_way.is_specified())
  assert_true(one_way.unmapped)
  assert_false(one_way.pan_x)
  assert_eq(one_way.to_css(), "none")

  // Arbitrary bracketed touch-[...] syntax.
  let arb = engine.resolve_touch_action("touch-[pan-y_pinch-zoom]")
  assert_true(arb.pan_y)
  assert_true(arb.pinch)
  assert_eq(arb.to_css(), "pan-y pinch-zoom")

  // Hover variant is inactive in base context and activates when hovered.
  let hover_base = engine.resolve_touch_action("hover:touch-none")
  assert_false(hover_base.is_specified())
  let hover_on = engine.resolve_touch_action(
    "hover:touch-none",
    states=@Tailwind.TW_STATE_HOVERED,
  )
  assert_true(hover_on.is_specified())
  assert_eq(hover_on.to_css(), "none")

  // Inline StylePatch override and Unset.
  let ov : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    touch_action: Override(@FabricStyle.TouchActionSpec::none()),
  }
  let r_ov = engine.resolve(class_str="touch-pan-y", inline_patch=ov)
  assert_eq(r_ov.visuals.view.touch_action.to_css(), "none")
  let unset : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    touch_action: Unset,
  }
  let r_unset = engine.resolve(
    class_str="touch-pan-y",
    base_patch=ov,
    inline_patch=unset,
  )
  assert_eq(r_unset.visuals.view.touch_action.to_css(), "pan-y")
}

///|
test "PointerEventsMode resolves auto/none/box-only/box-none/bounding-box and ignores SVG keywords" {
  let engine = @FabricStyle.StyleEngine::new()
  assert_eq(engine.resolve_pointer_events(""), None)
  assert_eq(engine.resolve_pointer_events("w-full overflow-y-auto"), None)
  assert_eq(
    engine.resolve_pointer_events("pointer-events-auto"),
    Some(@FabricStyle.PointerEventsMode::Auto),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-none"),
    Some(@FabricStyle.PointerEventsMode::None_),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-box-only"),
    Some(@FabricStyle.PointerEventsMode::BoxOnly),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-box-none"),
    Some(@FabricStyle.PointerEventsMode::BoxNone),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-bounding-box"),
    Some(@FabricStyle.PointerEventsMode::Auto),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-none pointer-events-box-only"),
    Some(@FabricStyle.PointerEventsMode::BoxOnly),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-box-only pointer-events-none"),
    Some(@FabricStyle.PointerEventsMode::None_),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-[box-only]"),
    Some(@FabricStyle.PointerEventsMode::BoxOnly),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-[box-none]"),
    Some(@FabricStyle.PointerEventsMode::BoxNone),
  )
  assert_eq(
    engine.resolve_pointer_events("pointer-events-[bounding-box]"),
    Some(@FabricStyle.PointerEventsMode::Auto),
  )

  // Unmapped SVG keywords stay None and do not wipe a prior mapped value.
  assert_eq(
    engine.resolve_pointer_events("pointer-events-[visiblePainted]"),
    None,
  )
  assert_eq(engine.resolve_pointer_events("pointer-events-fill"), None)
  assert_eq(
    engine.resolve_pointer_events(
      "pointer-events-none pointer-events-[visiblePainted]",
    ),
    Some(@FabricStyle.PointerEventsMode::None_),
  )

  // Hover cascade works for both standard and extended box-only/box-none modes.
  assert_eq(engine.resolve_pointer_events("hover:pointer-events-none"), None)
  assert_eq(
    engine.resolve_pointer_events(
      "hover:pointer-events-none",
      states=@Tailwind.TW_STATE_HOVERED,
    ),
    Some(@FabricStyle.PointerEventsMode::None_),
  )
  assert_eq(
    engine.resolve_pointer_events(
      "hover:pointer-events-box-only",
      states=@Tailwind.TW_STATE_HOVERED,
    ),
    Some(@FabricStyle.PointerEventsMode::BoxOnly),
  )
  assert_true(@FabricStyle.PointerEventsMode::BoxOnly.allows_self_hit())
  assert_false(@FabricStyle.PointerEventsMode::BoxOnly.allows_children_hit())
  assert_false(@FabricStyle.PointerEventsMode::BoxNone.allows_self_hit())
  assert_true(@FabricStyle.PointerEventsMode::BoxNone.allows_children_hit())
  assert_eq(@FabricStyle.PointerEventsMode::BoxOnly.to_web_css(), "auto")
  assert_eq(@FabricStyle.PointerEventsMode::BoxNone.to_web_css(), "none")
}

///|
test "CursorMode covers all 21 CSS cursors and hover:cursor-wait cascade" {
  let engine = @FabricStyle.StyleEngine::new()
  let pairs : Array[(String, Int32, String)] = [
    ("cursor-auto", 0, "auto"),
    ("cursor-default", 1, "default"),
    ("cursor-pointer", 2, "pointer"),
    ("cursor-text", 3, "text"),
    ("cursor-not-allowed", 4, "not-allowed"),
    ("cursor-grab", 5, "grab"),
    ("cursor-grabbing", 6, "grabbing"),
    ("cursor-ew-resize", 7, "ew-resize"),
    ("cursor-ns-resize", 8, "ns-resize"),
    ("cursor-nesw-resize", 9, "nesw-resize"),
    ("cursor-nwse-resize", 10, "nwse-resize"),
    ("cursor-col-resize", 11, "col-resize"),
    ("cursor-row-resize", 12, "row-resize"),
    ("cursor-move", 13, "move"),
    ("cursor-crosshair", 14, "crosshair"),
    ("cursor-wait", 15, "wait"),
    ("cursor-progress", 16, "progress"),
    ("cursor-zoom-in", 17, "zoom-in"),
    ("cursor-zoom-out", 18, "zoom-out"),
    ("cursor-none", 19, "none"),
    ("cursor-help", 20, "help"),
  ]
  for item in pairs {
    let (cls, code, css) = item
    match engine.resolve_cursor(cls) {
      Some(cm) => {
        assert_eq(cm.to_code(), code)
        assert_eq(cm.to_css(), css)
        assert_eq(@FabricStyle.CursorMode::from_code(code), cm)
      }
      None => fail("expected CursorMode for " + cls)
    }
  }
  assert_eq(engine.resolve_cursor("hover:cursor-wait"), None)
  assert_eq(
    engine.resolve_cursor(
      "hover:cursor-wait",
      states=@Tailwind.TW_STATE_HOVERED,
    ),
    Some(@FabricStyle.CursorMode::Wait),
  )
}

///|
test "tab-index resolves unprefixed tabindex-* / tab-index-* and disables view elision" {
  let engine = @FabricStyle.StyleEngine::new()
  assert_eq(engine.resolve_tab_index(""), None)
  assert_eq(engine.resolve_tab_index("w-[40] h-[24]"), None)
  assert_eq(engine.resolve_tab_index("tabindex-0"), Some(0))
  assert_eq(engine.resolve_tab_index("tab-index-0"), Some(0))
  assert_eq(engine.resolve_tab_index("tabindex-1"), Some(1))
  assert_eq(engine.resolve_tab_index("tabindex-[2]"), Some(2))
  assert_eq(engine.resolve_tab_index("tabindex-[-1]"), Some(-1))
  assert_eq(engine.resolve_tab_index("tab-index-[-1]"), Some(-1))
  assert_eq(engine.resolve_tab_index("tabindex-0 tabindex-[2]"), Some(2))
  assert_eq(engine.resolve_tab_index("tabindex-[2] tabindex-0"), Some(0))
  assert_eq(engine.resolve_tab_index("hover:tabindex-0"), None)
  assert_eq(engine.resolve_tab_index("focus:tabindex-[-1]"), None)
  assert_eq(
    engine.resolve_tab_index(
      "hover:tabindex-[2] tabindex-0",
      states=@Tailwind.TW_STATE_HOVERED,
    ),
    Some(0),
  )
  assert_eq(engine.resolve_tab_index("tabindex-auto"), None)
  assert_eq(engine.resolve_tab_index("tabindex--1"), None)

  // Nodes carrying interactivity utilities must not be elided.
  assert_false(
    @FabricStyle.can_elide_view(engine.resolve(class_str="touch-none").visuals),
  )
  assert_false(
    @FabricStyle.can_elide_view(
      engine.resolve(class_str="pointer-events-box-only").visuals,
    ),
  )
  assert_false(
    @FabricStyle.can_elide_view(engine.resolve(class_str="tabindex-0").visuals),
  )
  assert_false(
    @FabricStyle.can_elide_view(engine.resolve(class_str="cursor-wait").visuals),
  )
}
