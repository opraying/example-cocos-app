///|
test "measurement_valid rejects NaN" {
  assert_eq(measurement_valid(Rect::new(x=0.0, y=0.0, w=1.0, h=1.0)), true)
  assert_eq(
    measurement_valid(Rect::new(x=@double.not_a_number, y=0.0, w=1.0, h=1.0)),
    false,
  )
}

///|
test "Measurement to_report and answer None" {
  let m = Measurement::new(
    frame=Rect::new(x=1.0, y=2.0, w=3.0, h=4.0),
    page=Point::new(x=8.0, y=9.0),
  )
  let r = m.to_report()
  assert_eq(r.origin_x, 1.0)
  assert_eq(r.page_y, 9.0)
  assert_eq(measurement_answer(None), None)
}

///|
test "locate_caret adds pageBounds" {
  let got = locate_caret(
    Point::new(x=10.0, y=20.0),
    Some(Rect::new(x=2.0, y=3.0, w=4.0, h=5.0)),
  )
  assert_eq(got.page_x, 12.0)
  assert_eq(got.page_y, 23.0)
  assert_eq(got.page_w, 4.0)
  let empty = locate_caret(Point::new(x=10.0, y=20.0), None)
  assert_eq(empty.bounds_w, 0.0)
  assert_eq(empty.page_x, 10.0)
}

///|
test "measure_page_walk applies scroll zoom and offset" {
  let page = measure_page_walk([
    {
      origin_x: 3.0,
      origin_y: 4.0,
      valid: true,
      breaks_page: false,
      scroll_zoom: Some(2.0),
      scroll_ox: 1.0,
      scroll_oy: 2.0,
    },
    {
      origin_x: 10.0,
      origin_y: 20.0,
      valid: true,
      breaks_page: false,
      scroll_zoom: None,
      scroll_ox: 0.0,
      scroll_oy: 0.0,
    },
  ])
  assert_eq(page.x, 15.0)
  assert_eq(page.y, 26.0)
}

///|
test "measure_page_walk breaks on modal" {
  let page = measure_page_walk([
    {
      origin_x: 3.0,
      origin_y: 4.0,
      valid: true,
      breaks_page: true,
      scroll_zoom: Some(2.0),
      scroll_ox: 1.0,
      scroll_oy: 2.0,
    },
    {
      origin_x: 100.0,
      origin_y: 100.0,
      valid: true,
      breaks_page: false,
      scroll_zoom: None,
      scroll_ox: 0.0,
      scroll_oy: 0.0,
    },
  ])
  assert_eq(page.x, 3.0)
  assert_eq(page.y, 4.0)
}

///|
test "LayoutTree measure breaks at Modal" {
  let tree = LayoutTree::new()
  let child = tree.new_leaf(
    LayoutStyle::default().with_size(width=10.0, height=10.0),
  )
  let modal = tree.new_with_children(
    LayoutStyle::default().with_size(width=50.0, height=50.0),
    [child],
  )
  let root = tree.new_with_children(
    LayoutStyle::default().with_size(width=100.0, height=100.0),
    [modal],
  )
  tree.set_flags(modal, NodeFlags::page_boundary())
  tree.set_unrounded_layout(root, {
    ..LayoutBox::new(),
    x: 5.0,
    y: 7.0,
    width: 100.0,
    height: 100.0,
  })
  tree.set_unrounded_layout(modal, {
    ..LayoutBox::new(),
    x: 1.0,
    y: 2.0,
    width: 50.0,
    height: 50.0,
  })
  tree.set_unrounded_layout(child, {
    ..LayoutBox::new(),
    x: 3.0,
    y: 4.0,
    width: 10.0,
    height: 10.0,
  })
  match tree.measure(child, root~) {
    None => abort("expected measure")
    Some(got) => {
      assert_eq(got.page.x, 4.0)
      assert_eq(got.page.y, 6.0)
    }
  }
}
