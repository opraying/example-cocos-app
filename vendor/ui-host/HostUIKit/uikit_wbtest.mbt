///|
test "UI-R2-3 & UI-R2-4 host-safe: logical point image sizing and corner mask resolution" {
  // Logical size preferred when positive
  let (w1, h1) = uikit_image_logical_size_from_metrics(
    30.0, 20.0, 60.0, 40.0, 2.0,
  )
  assert_eq(w1, 30.0)
  assert_eq(h1, 20.0)

  // Fallback to pixel_size / scale when CGSize is zero (@2x and @3x)
  let (w2, h2) = uikit_image_logical_size_from_metrics(
    0.0, 0.0, 60.0, 40.0, 2.0,
  )
  assert_eq(w2, 30.0)
  assert_eq(h2, 20.0)
  let (w3, h3) = uikit_image_logical_size_from_metrics(
    0.0, 0.0, 90.0, 60.0, 3.0,
  )
  assert_eq(w3, 30.0)
  assert_eq(h3, 20.0)

  // Non-positive scale falls back safely to 1.0
  let (w4, h4) = uikit_image_logical_size_from_metrics(
    0.0, 0.0, 48.0, 24.0, 0.0,
  )
  assert_eq(w4, 48.0)
  assert_eq(h4, 24.0)

  // Independent 4-corner radii -> maskedCorners in UIKit top-down coordinates
  let (r_top, m_top, c_top) = resolve_uikit_corner_radii_and_mask(
    Some(
      @TailwindTokens.CornerRadiiSpec::from_corners(
        tl=12.0,
        tr=12.0,
        br=0.0,
        bl=0.0,
      ),
    ),
  )
  assert_eq(r_top, 12.0)
  assert_eq(c_top, @TailwindTokens.CornerCurve::Circular)
  assert_eq(
    m_top,
    @QuartzCore.CACornerMask::layer_min_x_min_y_corner() |
    @QuartzCore.CACornerMask::layer_max_x_min_y_corner(),
  )

  let (r_bot, m_bot, _) = resolve_uikit_corner_radii_and_mask(
    Some(
      @TailwindTokens.CornerRadiiSpec::from_corners(
        tl=0.0,
        tr=0.0,
        br=8.0,
        bl=8.0,
      ),
    ),
  )
  assert_eq(r_bot, 8.0)
  assert_eq(
    m_bot,
    @QuartzCore.CACornerMask::layer_max_x_max_y_corner() |
    @QuartzCore.CACornerMask::layer_min_x_max_y_corner(),
  )

  let (r_sq, m_sq, c_sq) = resolve_uikit_corner_radii_and_mask(
    Some(@TailwindTokens.CornerRadiiSpec::all(10.0, curve=Square)),
  )
  assert_eq(r_sq, 0.0)
  assert_eq(c_sq, @TailwindTokens.CornerCurve::Square)
  assert_eq(m_sq, all_ca_corners())

  // Clamping radius to min(w/2, h/2)
  assert_eq(clamp_uikit_corner_radius(9999.0, 100.0, 32.0), 16.0)
  assert_eq(clamp_uikit_corner_radius(8.0, 100.0, 32.0), 8.0)
}

///|
test "UIKit pan gesture transition state machine: ignores Possible->Failed, preserves coords and zeroes velocity on Cancelled" {
  // 1. Possible -> Failed (ordinary tap) must NOT emit a spurious Pan(Cancel)
  let (a0, l0, ev0) = resolve_uikit_pan_transition(
    @UIKit.UIGestureRecognizerState::failed(),
    Horizontal,
    false,
    (0.0, 0.0),
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0,
  )
  assert_false(a0)
  assert_eq(l0, (0.0, 0.0))
  assert_true(ev0 is None)

  // 2. Began -> Changed -> Cancelled (touches=0 at cancel) preserves last_loc and zeroes velocity
  let (a1, l1, ev1) = resolve_uikit_pan_transition(
    @UIKit.UIGestureRecognizerState::began(),
    Horizontal,
    false,
    (0.0, 0.0),
    100.0,
    200.0,
    0.0,
    0.0,
    10.0,
    5.0,
    1,
  )
  assert_true(a1)
  assert_eq(l1, (100.0, 200.0))
  assert_true(ev1 is Some((Start, _)))

  let (a2, l2, ev2) = resolve_uikit_pan_transition(
    @UIKit.UIGestureRecognizerState::changed(),
    Horizontal,
    a1,
    l1,
    145.0,
    210.0,
    45.0,
    10.0,
    800.0,
    20.0,
    1,
  )
  assert_true(a2)
  assert_eq(l2, (145.0, 210.0))
  match ev2 {
    Some((Move, g)) => {
      assert_eq(g.dx, 45.0)
      assert_eq(g.dy, 0.0)
    }
    _ => fail("expected Pan(Move)")
  }

  let (a3, _l3, ev3) = resolve_uikit_pan_transition(
    @UIKit.UIGestureRecognizerState::cancelled(),
    Horizontal,
    a2,
    l2,
    0.0,
    0.0,
    45.0,
    10.0,
    800.0,
    20.0,
    0,
  )
  assert_false(a3)
  match ev3 {
    Some((Cancel, g)) => {
      assert_eq(g.move_x, 145.0)
      assert_eq(g.move_y, 210.0)
      assert_eq(g.x0, 100.0)
      assert_eq(g.vx, 0.0)
      assert_eq(g.vy, 0.0)
      assert_eq(g.active_touches, 0)
    }
    _ => fail("expected Pan(Cancel)")
  }

  // 3. Subsequent Ended after Cancelled is ignored (no double terminal event)
  let (a4, _, ev4) = resolve_uikit_pan_transition(
    @UIKit.UIGestureRecognizerState::ended(),
    Horizontal,
    a3,
    l2,
    0.0,
    0.0,
    45.0,
    10.0,
    0.0,
    0.0,
    0,
  )
  assert_false(a4)
  assert_true(ev4 is None)
}

///|
test "HostUIKit interactive descendant classification, pan local coords, and PanThreshold state" {
  assert_false(is_uikit_interactive_kind(Label))
  assert_false(is_uikit_interactive_kind(Paragraph))
  assert_false(is_uikit_interactive_kind(Divider))
  assert_false(is_uikit_interactive_kind(Icon))
  assert_false(is_uikit_interactive_kind(Image))
  assert_false(is_uikit_interactive_kind(HStack))
  assert_false(is_uikit_interactive_kind(VStack))
  assert_true(is_uikit_interactive_kind(Button))
  assert_true(is_uikit_interactive_kind(RowButton))
  assert_true(is_uikit_interactive_kind(TextField))

  // View-local pan transition preserves local anchor without root offset
  let (pa, pl, pev) = resolve_uikit_pan_transition(
    @UIKit.UIGestureRecognizerState::began(),
    Any,
    false,
    (0.0, 0.0),
    42.0,
    68.0,
    4.0,
    6.0,
    0.0,
    0.0,
    1,
  )
  assert_true(pa)
  assert_eq(pl, (42.0, 68.0))
  match pev {
    Some((Start, g)) => {
      assert_eq(g.x0, 38.0)
      assert_eq(g.y0, 62.0)
      assert_eq(g.move_x, 42.0)
      assert_eq(g.move_y, 68.0)
    }
    _ => fail("expected Pan(Start)")
  }

  if is_uikit_available() {
    let win = make_uikit_window(width=320.0, height=240.0)
    let surf = UIKitSurface::new(win)
    let row_id = surf.create_node(RowButton)
    let hstack_id = surf.create_node(HStack)
    let lbl_id = surf.create_node(Label)
    surf.insert_before(0, row_id, None)
    surf.insert_before(row_id, hstack_id, None)
    surf.insert_before(hstack_id, lbl_id, None)
    assert_false(surf.has_interactive_descendant(hstack_id))

    let btn_id = surf.create_node(Button)
    surf.insert_before(hstack_id, btn_id, None)
    assert_true(surf.has_interactive_descendant(hstack_id))

    surf.set_prop(hstack_id, PanThreshold(0.0))
    surf.set_prop(hstack_id, PanEnabled(true))
    match surf.nodes.get(hstack_id) {
      Some(n) => {
        assert_eq(n.pan_threshold, 0.0)
        assert_true(n.pan_enabled)
      }
      None => fail("missing hstack node")
    }
    surf.close()
  }
}

///|
test "HostUIKit apply_layout insets, backdrop blur px, and pending_scrolls flush" {
  assert_eq(uikit_backdrop_blur_px(None), None)
  let fs = @TailwindTokens.FilterSpec::{
    ..@TailwindTokens.FilterSpec::default(),
    blur_px: Some(12.0),
  }
  assert_eq(uikit_backdrop_blur_px(Some(fs)), Some(12.0))
  let style = {
    ..@Taffy.LayoutStyle::default(),
    padding: @Taffy.Edges::all(6.0),
    border: @Taffy.Edges::all(1.0),
  }
  assert_eq(style.padding.top + style.border.top, 7.0)
  assert_eq(style.padding.left + style.border.left, 7.0)
  if is_uikit_available() {
    let win = make_uikit_window(width=320.0, height=240.0)
    let surf = UIKitSurface::new(win)
    let lbl_id = surf.create_node(Label)
    surf.insert_before(0, lbl_id, None)
    surf.apply_layout(lbl_id, Some(style))
    match surf.nodes.get(lbl_id) {
      Some(n) => {
        assert_eq(n.insets.top, 7.0)
        assert_eq(n.insets.left, 7.0)
      }
      None => fail("missing label node")
    }
    let sc_id = surf.create_node(Scroll)
    surf.insert_before(0, sc_id, None)
    surf.set_scroll_offset(sc_id, 0.0, 40.0)
    assert_eq(surf.pending_scrolls.length(), 1)
    surf.commit()
    assert_eq(surf.pending_scrolls.length(), 0)
    surf.set_scroll_offset(sc_id, 0.0, 10.0)
    surf.close()
    assert_eq(surf.pending_scrolls.length(), 0)
  }
}

///|
test "Wave6A [HostUIKit]: UIKitNodeTable dense/sparse storage, removal shrink, and each" {
  let table = UIKitNodeTable::new()
  assert_eq(table.length(), 0)
  let dummy = @UIKit.UIView::from_object(
    @Foundation.NSObject::new().as_object(),
  )
  let n0 = make_base_node(0, Root, dummy)
  let n5 = make_base_node(5, Label, dummy)
  let sparse_id = UIKIT_NODE_TABLE_DENSE_CAP + 42
  let n_sparse = make_base_node(sparse_id, VStack, dummy)
  table.set(0, n0)
  table.set(5, n5)
  table.set(sparse_id, n_sparse)
  assert_eq(table.length(), 3)
  assert_eq(table.dense.length(), 6)
  assert_true(table.get(5) is Some(_))
  assert_true(table.get(sparse_id) is Some(_))
  let mut visited = 0
  table.each(fn(_id, _node) { visited += 1 })
  assert_eq(visited, 3)
  table.remove(5)
  assert_eq(table.length(), 2)
  assert_eq(table.dense.length(), 1)
  table.remove(sparse_id)
  assert_eq(table.length(), 1)
  assert_true(table.get(sparse_id) is None)
}

///|
test "Wave6A [HostUIKit]: inline label measure lookup, store, and 2-gen corner/text caches" {
  let dummy = @UIKit.UIView::from_object(
    @Foundation.NSObject::new().as_object(),
  )
  let node = make_base_node(1, Label, dummy)
  assert_true(uikit_label_measures_lookup(node, -1.0) is None)
  uikit_label_measures_store(node, -1.0, 80.0, 20.0)
  assert_eq(uikit_label_measures_lookup(node, -1.0), Some((80.0, 20.0)))
  // Constrained width wider than unwrapped fits without extra measurement
  assert_eq(uikit_label_measures_lookup(node, 120.0), Some((80.0, 20.0)))
  // Narrower width misses, stores wrapped result, then hits
  assert_true(uikit_label_measures_lookup(node, 50.0) is None)
  uikit_label_measures_store(node, 50.0, 48.0, 40.0)
  assert_eq(uikit_label_measures_lookup(node, 50.0), Some((48.0, 40.0)))
  uikit_clear_label_measures(node)
  assert_true(uikit_label_measures_lookup(node, 50.0) is None)
  assert_true(uikit_label_measures_lookup(node, -1.0) is None)
}

///|
test "Wave6B [HostUIKit]: UIKitTextMeasureKey distinguishes Styled->System, Styled->prop FontSize, and Wrap->max_lines" {
  let dummy = @UIKit.UIView::from_object(
    @Foundation.NSObject::new().as_object(),
  )
  let lbl = make_base_node(1, Label, dummy)
  assert_eq(lbl.label_lines, 1)
  let para = make_base_node(2, Paragraph, dummy)
  assert_eq(para.label_lines, 0)

  // 1. Styled font vs System font vs refresh_text_style(has_visual_font=false)
  lbl.label_text = "Sample"
  lbl.has_visual_font = true
  lbl.visual_font_size = 24.0
  lbl.visual_font_weight = 700
  lbl.visual_font_family = Some("Inter")
  let k_styled = uikit_make_text_measure_key(lbl, 4096L, 0.0, 0.0, 2.0)

  // System(_)` font path overwrites visual_* and clears stale measure
  lbl.visual_font_size = 13.0
  lbl.visual_font_weight = 500
  lbl.visual_font_family = None
  let k_system = uikit_make_text_measure_key(lbl, 4096L, 0.0, 0.0, 2.0)
  assert_true(k_styled != k_system)

  // refresh_text_style sets has_visual_font = false
  lbl.has_visual_font = false
  lbl.font_size = 13.0
  lbl.font_weight = Some(Medium)
  let k_prop = uikit_make_text_measure_key(lbl, 4096L, 0.0, 0.0, 2.0)
  assert_true(k_system != k_prop)
  assert_true(k_styled != k_prop)

  // 2. Wrap(Wrap) -> label_lines=0 vs apply_visuals(max_lines=0) on Label -> label_lines=1
  lbl.label_lines = 0
  let k_wrapped = uikit_make_text_measure_key(lbl, 4096L, 0.0, 0.0, 2.0)
  lbl.label_lines = 1
  let k_single = uikit_make_text_measure_key(lbl, 4096L, 0.0, 0.0, 2.0)
  assert_true(k_wrapped != k_single)
}

///|
test "Wave6B [HostUIKit]: open_popovers keeps open popovers tracked across commits and clears on dismiss" {
  if is_uikit_available() {
    let win = make_uikit_window(width=320.0, height=240.0)
    let surf = UIKitSurface::new(win)
    let p1 = surf.create_node(Popover)
    let p2 = surf.create_node(Popover)
    surf.insert_before(0, p1, None)
    surf.insert_before(0, p2, None)
    surf.set_prop(p1, Open(true))
    assert_eq(surf.open_popovers.length(), 1)
    surf.commit()
    // Remains tracked across commits while want_open is true (reposition on relayout)
    assert_eq(surf.open_popovers.length(), 1)
    // Dismissing p1 clears both tracking and want_open
    surf.set_prop(p1, Open(false))
    assert_eq(surf.open_popovers.length(), 0)
    assert_false(surf.nodes.get(p1).unwrap().want_open)
    // Opening p2 later cannot reopen dismissed p1
    surf.set_prop(p2, Open(true))
    surf.commit()
    assert_false(surf.nodes.get(p1).unwrap().popover_shown)
    assert_true(surf.nodes.get(p2).unwrap().popover_shown)
    surf.close()
    assert_eq(surf.open_popovers.length(), 0)
  }
}
