///|
/// Boundary tests for Visual-Only zero-layout classification in `FabricStyle`:
/// `VisualPatch::{is_empty, affects_layout, is_visual_only, affects_layout_from, is_visual_only_from}`,
/// `StylePatch::{is_empty, affects_layout, is_visual_only}`,
/// `layout_geometry_equal`, and `ResolvedNodeStyle::is_visual_only_update`.

///|
test "VisualPatch classifies pure compositor and paint properties as visual-only" {
  let engine = @FabricStyle.StyleEngine::new()
  let r1 = engine.resolve(
    class_str="p-4 bg-blue-500 opacity-100 rounded-md text-white cursor-default",
  )
  let (same_patch, same_changed) = @FabricStyle.diff_visuals(
    Some(r1.visuals),
    r1.visuals,
  )
  assert_false(same_changed)
  assert_true(same_patch.is_empty())
  assert_false(same_patch.affects_layout())
  assert_true(same_patch.is_visual_only())
  assert_false(same_patch.affects_layout_from(Some(r1.visuals)))
  assert_true(same_patch.is_visual_only_from(Some(r1.visuals)))
  assert_true(@FabricStyle.ResolvedNodeStyle::is_visual_only_update(r1, r1))

  // Change opacity, transform, bg, gradient, shadow, outline, backdrop-blur, cursor, text-color, decoration
  let r2 = engine.resolve(
    class_str="p-4 bg-gradient-to-r from-blue-600 to-indigo-600 opacity-80 translate-x-2 scale-105 shadow-lg ring-2 ring-blue-400 backdrop-blur-md rounded-xl text-amber-200 underline cursor-pointer pointer-events-none select-none",
  )
  let (vpatch, changed) = @FabricStyle.diff_visuals(
    Some(r1.visuals),
    r2.visuals,
  )
  assert_true(changed)
  assert_false(vpatch.is_empty())
  assert_false(vpatch.affects_layout())
  assert_true(vpatch.is_visual_only())
  assert_false(vpatch.affects_layout_from(Some(r1.visuals)))
  assert_true(vpatch.is_visual_only_from(Some(r1.visuals)))
  // Even though Taffy LayoutStyle records opacity/has_transform/has_filter,
  // layout_geometry_equal and is_visual_only_update must classify this as zero-layout.
  assert_true(@FabricStyle.layout_geometry_equal(r1.layout, r2.layout))
  assert_true(@FabricStyle.ResolvedNodeStyle::is_visual_only_update(r1, r2))
}

///|
test "VisualPatch distinguishes border_color/border_style from border_width with prev" {
  let engine = @FabricStyle.StyleEngine::new()
  let base = engine.resolve(
    class_str="p-3 border-2 border-solid border-gray-300 bg-white",
  )
  let color_and_style_only = engine.resolve(
    class_str="p-3 border-2 border-dashed border-blue-500 bg-white",
  )
  let (p_col, ch_col) = @FabricStyle.diff_visuals(
    Some(base.visuals),
    color_and_style_only.visuals,
  )
  assert_true(ch_col)
  // Without prev, border_sides is conservatively layout-affecting.
  assert_true(p_col.affects_layout())
  assert_false(p_col.is_visual_only())
  // With prev, identical 4-side widths stay on the visual-only zero-layout fast path.
  assert_false(p_col.affects_layout_from(Some(base.visuals)))
  assert_true(p_col.is_visual_only_from(Some(base.visuals)))
  assert_true(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(
      base, color_and_style_only,
    ),
  )

  // Changing border width MUST trigger layout.
  let wider_border = engine.resolve(
    class_str="p-3 border-4 border-solid border-gray-300 bg-white",
  )
  let (p_w, ch_w) = @FabricStyle.diff_visuals(
    Some(base.visuals),
    wider_border.visuals,
  )
  assert_true(ch_w)
  assert_true(p_w.affects_layout())
  assert_true(p_w.affects_layout_from(Some(base.visuals)))
  assert_false(p_w.is_visual_only_from(Some(base.visuals)))
  assert_false(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(base, wider_border),
  )

  // Removing border completely (2px -> 0px) MUST trigger layout.
  let no_border = engine.resolve(class_str="p-3 bg-white")
  let (p_rm, _) = @FabricStyle.diff_visuals(
    Some(base.visuals),
    no_border.visuals,
  )
  assert_true(p_rm.affects_layout_from(Some(base.visuals)))
  assert_false(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(base, no_border),
  )
}

///|
test "VisualPatch and ResolvedNodeStyle detect typography, clips, hidden, padding, and space layout triggers" {
  let engine = @FabricStyle.StyleEngine::new()
  let base = engine.resolve(class_str="p-2 text-sm font-normal bg-white")

  // Typography metrics: font_size, font_weight, italic, line_height, letter_spacing, max_lines
  let cases = [
    "p-2 text-lg font-normal bg-white", "p-2 text-sm font-bold bg-white", "p-2 text-sm font-normal italic bg-white",
    "p-2 text-sm font-normal leading-8 bg-white", "p-2 text-sm font-normal tracking-widest bg-white",
    "p-2 text-sm font-normal truncate bg-white",
    // Overflow clipping & visibility hidden (`invisible`)
     "p-2 text-sm font-normal bg-white overflow-hidden", "p-2 text-sm font-normal bg-white invisible",
    // Scroll snap/padding
     "p-2 text-sm font-normal bg-white scroll-p-4",
  ]
  for cls in cases {
    let next = engine.resolve(class_str=cls)
    let (vp, changed) = @FabricStyle.diff_visuals(
      Some(base.visuals),
      next.visuals,
    )
    assert_true(changed)
    assert_true(vp.affects_layout())
    assert_false(vp.is_visual_only())
    assert_true(vp.affects_layout_from(Some(base.visuals)))
    assert_false(
      @FabricStyle.ResolvedNodeStyle::is_visual_only_update(base, next),
    )
  }

  // `hidden` (`display: none`), padding, and child space-x/y live on LayoutStyle / ClassProps
  let hidden_next = engine.resolve(
    class_str="p-2 text-sm font-normal bg-white hidden",
  )
  assert_false(
    @FabricStyle.layout_geometry_equal(base.layout, hidden_next.layout),
  )
  assert_false(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(base, hidden_next),
  )

  let pad_next = engine.resolve(class_str="p-4 text-sm font-normal bg-white")
  assert_false(@FabricStyle.layout_geometry_equal(base.layout, pad_next.layout))
  assert_false(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(base, pad_next),
  )

  let space_a = engine.resolve(class_str="flex space-x-2")
  let space_b = engine.resolve(class_str="flex space-x-4")
  assert_false(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(space_a, space_b),
  )
}

///|
test "VisualPatch distinguishes System chrome visual repaint vs control_size/kind/mode layout changes" {
  let engine = @FabricStyle.StyleEngine::new()
  let sys_btn = @FabricStyle.ChromeMode::System(
    @FabricStyle.SystemChromeSpec::new(Button(Push)),
  )
  let inh_active = @FabricStyle.InheritedContext::default()
  let inh_inactive : @FabricStyle.InheritedContext = {
    ..inh_active,
    window_active: false,
  }
  let r_active = engine.resolve(
    class_str="accent-blue-500",
    default_chrome=sys_btn,
    inherited=inh_active,
  )
  let r_inactive = engine.resolve(
    class_str="accent-blue-500",
    default_chrome=sys_btn,
    inherited=inh_inactive,
  )
  let (p_win, ch_win) = @FabricStyle.diff_visuals(
    Some(r_active.visuals),
    r_inactive.visuals,
  )
  assert_true(ch_win)
  // Without prev, system is conservatively layout-affecting.
  assert_true(p_win.affects_layout())
  // With prev, window_active/tint-only repaint stays visual-only!
  assert_false(p_win.affects_layout_from(Some(r_active.visuals)))
  assert_true(p_win.is_visual_only_from(Some(r_active.visuals)))
  assert_true(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(r_active, r_inactive),
  )

  // Changing control_size MUST affect layout.
  let r_small = engine.resolve(
    class_str="accent-blue-500",
    default_chrome=@FabricStyle.ChromeMode::System(
      @FabricStyle.SystemChromeSpec::new(Button(Push), control_size=Small),
    ),
    inherited=inh_active,
  )
  let (p_sz, _) = @FabricStyle.diff_visuals(
    Some(r_active.visuals),
    r_small.visuals,
  )
  assert_true(p_sz.affects_layout_from(Some(r_active.visuals)))
  assert_false(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(r_active, r_small),
  )

  // Switching Styled <-> System MUST affect layout.
  let r_styled = engine.resolve(class_str="bg-blue-500")
  let (p_mode, _) = @FabricStyle.diff_visuals(
    Some(r_active.visuals),
    r_styled.visuals,
  )
  assert_true(p_mode.affects_layout_from(Some(r_active.visuals)))
  assert_false(
    @FabricStyle.ResolvedNodeStyle::is_visual_only_update(r_active, r_styled),
  )
}

///|
test "StylePatch classifies visual-only overrides vs padding/width/border_width/typography" {
  let empty = @FabricStyle.StylePatch::empty()
  assert_true(empty.is_empty())
  assert_false(empty.affects_layout())
  assert_true(empty.is_visual_only())

  let visual_only : @FabricStyle.StylePatch = {
    ..empty,
    background: Override(@TailwindTokens.RgbaColor::rgba(20, 30, 40)),
    text_color: Override(@TailwindTokens.RgbaColor::white()),
    border_color: Override(@TailwindTokens.RgbaColor::rgba(59, 130, 246)),
    corner_radius: Override(12.0),
    opacity: Override(0.75),
    transform: Override({
      tx: 10.0,
      ty: -4.0,
      sx: 1.05,
      sy: 1.05,
      rotate_deg: 0.0,
    }),
    cursor: Override(Pointer),
  }
  assert_false(visual_only.is_empty())
  assert_false(visual_only.affects_layout())
  assert_true(visual_only.is_visual_only())

  let pad_patch : @FabricStyle.StylePatch = {
    ..visual_only,
    padding: Override(@Taffy.Edges::all(16.0)),
  }
  assert_true(pad_patch.affects_layout())
  assert_false(pad_patch.is_visual_only())

  let bw_patch : @FabricStyle.StylePatch = {
    ..empty,
    border_width: Override(2.0),
  }
  assert_true(bw_patch.affects_layout())
  assert_false(bw_patch.is_visual_only())

  let font_patch : @FabricStyle.StylePatch = { ..empty, font_size: Unset, }
  assert_true(font_patch.affects_layout())
  assert_false(font_patch.is_visual_only())

  let ctrl_patch : @FabricStyle.StylePatch = {
    ..empty,
    control_size: Override(Small),
  }
  assert_true(ctrl_patch.affects_layout())
  assert_false(ctrl_patch.is_visual_only())
}
