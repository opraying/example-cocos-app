///|
test "icons table has 80+ icons with unique names and SF symbols" {
  let ids = @icons.all_icon_ids()
  assert_true(ids.length() >= 80)
  let seen : Map[String, Bool] = Map([])
  for id in ids {
    let name = id.name()
    assert_false(seen.contains(name))
    seen.set(name, true)
    assert_eq(@icons.IconId::from_name(name), Some(id))
    assert_true(id.sf_symbol() is Some(_))
    let spec = @icons.lucide_spec(id)
    assert_eq(spec.view_box, 24.0)
    assert_true(spec.cmds.length() > 0)
  }
}

///|
test "icon HDB1 renderer produces valid batch and caches hits" {
  let cache = @icons.IconDrawingCache::new()
  let d1 = cache.get_or_render(
    @icons.IconId::Search,
    size=16.0,
    color=@color.Color::rgb(r=20, g=40, b=60),
  )
  let d2 = cache.get_or_render(
    @icons.IconId::Search,
    size=16.0,
    color=@color.Color::rgb(r=20, g=40, b=60),
  )
  assert_eq(cache.len(), 1)
  assert_true(@UiCanvas.draw_batch_is_hdb1(d1))
  assert_eq(d1.length(), d2.length())
  assert_true(@UiCanvas.draw_batch_decode(d1).unwrap().length() >= 3)

  let view_spec = @icons.icon_view_spec(
    @icons.IconId::GitBranch,
    size=20.0,
    cache~,
  )
  assert_eq(cache.len(), 2)
  assert_eq(view_spec.sf_symbol, Some("arrow.triangle.branch"))
  assert_true(@UiCanvas.draw_batch_is_hdb1(view_spec.batch))
  assert_true(
    @UiCanvas.draw_batch_decode(view_spec.batch).unwrap().length() >= 5,
  )
}

///|
test "render_icon_batch handles rounded rects, cubics, and arcs" {
  for
    id in [
      @icons.IconId::Copy,
      @icons.IconId::Eye,
      @icons.IconId::Moon,
      @icons.IconId::Trash,
      @icons.IconId::Pipette,
    ] {
    let batch = @icons.render_icon_batch(id, size=24.0)
    assert_true(@UiCanvas.draw_batch_is_hdb1(batch))
    assert_true(@UiCanvas.draw_batch_decode(batch).unwrap().length() >= 3)
  }
}
