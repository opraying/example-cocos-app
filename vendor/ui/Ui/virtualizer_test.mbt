///|
test "Virtualizer initial_count and fixed-size window planning" {
  let props = @Ui.VirtualizerProps::make(
    count=100,
    item_size=40.0,
    overscan=2,
    initial_count=5,
  )
  let model = @Ui.Virtualizer::init(props)
  let p0 = @Ui.Virtualizer::plan(model, props)
  assert_eq(p0.count, 100)
  assert_eq(p0.total, 4000.0)
  assert_eq(p0.items, [0, 1, 2, 3, 4])
  assert_eq(p0.before, 0.0)
  assert_eq(p0.after, 3800.0)

  let upd = @Ui.Virtualizer::update(
    model,
    props,
    @Ui.MovedViewport(
      start=400.0,
      height=200.0,
      anchor=None,
      at_start=false,
      at_end=false,
      overflowing=true,
      length=4000.0,
      scrolled=None,
    ),
  )
  assert_eq(upd.events.length(), 1)
  assert_eq(upd.events[0].first, 10)
  assert_eq(upd.events[0].last, 14)

  let p1 = @Ui.Virtualizer::plan(upd.model, props)
  assert_eq(p1.window, { start: 8, end: 17, })
  assert_eq(p1.before, 320.0)
  assert_eq(p1.after, 4000.0 - 17.0 * 40.0)
  assert_eq(p1.offset_of(10), 400.0)
}

///|
test "Virtualizer sticky pins previous header and approaching header (#11189 #11191 #11192)" {
  let sizes : Array[Double] = Array::make(30, 50.0)
  sizes[0] = 300.0
  let props = @Ui.VirtualizerProps::make(
    count=30,
    item_size=50.0,
    sizes=sizes[:],
    measure=false,
    overscan=1,
    sticky=[0, 12],
  )
  let m0 = @Ui.Virtualizer::init(props)
  let upd = @Ui.Virtualizer::update(
    m0,
    props,
    @Ui.MovedViewport(
      start=550.0,
      height=100.0,
      anchor=None,
      at_start=false,
      at_end=false,
      overflowing=true,
      length=1750.0,
      scrolled=None,
    ),
  )
  let p = @Ui.Virtualizer::plan(upd.model, props)
  assert_eq(p.pinned_sticky, Some(0))
  assert_eq(p.approaching_sticky, Some(12))
  assert_true(p.items.contains(0))
  assert_true(p.items.contains(12))
  assert_eq(p.ranges.length(), 3)
  assert_eq(p.ranges[0], { start: 0, end: 1, })
  assert_eq(p.ranges[1], { start: 5, end: 9, })
  assert_eq(p.ranges[2], { start: 12, end: 13, })
  assert_eq(p.gap_before(5), Some(200.0))
  assert_eq(p.gap_before(12), Some(150.0))
}

///|
test "Virtualizer ScrollTo targets, alignment, and dynamic measurement reconciliation" {
  let keys = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"]
  let req = @Ui.ScrollTo::make(@Ui.Key("g"), align=@Ui.Center, id="jump-1")
  let props = @Ui.VirtualizerProps::make(
    item_size=50.0,
    keys=keys[:],
    overscan=1,
    scroll_to=req,
    reserve_start=24.0,
  )
  let m0 = @Ui.Virtualizer::init(props)
  let m1 = @Ui.Virtualizer::update(
      m0,
      props,
      @Ui.MovedViewport(
        start=0.0,
        height=100.0,
        anchor=None,
        at_start=true,
        at_end=false,
        overflowing=true,
        length=500.0,
        scrolled=None,
      ),
    ).model
  assert_eq(@Ui.Virtualizer::target_of(m1, props, req), Some(275.0))
  let p1 = @Ui.Virtualizer::plan(m1, props)
  assert_true(p1.waiting)
  assert_eq(p1.target_offset, Some(275.0))
  assert_true(p1.items.contains(6))
  assert_eq(p1.leading_spacer(), 24.0 + p1.before)

  let m2 = @Ui.Virtualizer::update(
      m1,
      props,
      @Ui.MeasuredItemSize(index=6, key=Some("g"), size=100.0),
    ).model
  assert_eq(m2.measured_size("g"), Some(100.0))
  let p2 = @Ui.Virtualizer::plan(m2, props)
  assert_eq(p2.total, 1000.0)

  let m3 = @Ui.Virtualizer::update(
      m2,
      props,
      @Ui.MovedViewport(
        start=600.0,
        height=100.0,
        anchor=None,
        at_start=false,
        at_end=false,
        overflowing=true,
        length=1000.0,
        scrolled=Some(req),
      ),
    ).model
  let p3 = @Ui.Virtualizer::plan(m3, props)
  assert_false(p3.waiting)

  let m4 = @Ui.Virtualizer::update(
      m3,
      props,
      @Ui.ScrolledViewport(
        offset=600.0,
        height=100.0,
        length=1000.0,
        scrolling=true,
      ),
    ).model
  assert_true(m4.scrolling())
  let u5 = @Ui.Virtualizer::update(m4, props, @Ui.ScrollEnded)
  assert_false(u5.model.scrolling())
  assert_eq(u5.events.length(), 1)
  assert_false(u5.events[0].scrolling)
}

///|
test "Virtualizer multi-lane flow measurement, dataset reset, and follow_end" {
  let props = @Ui.VirtualizerProps::make(
    count=20,
    item_size=40.0,
    dataset="v1",
    follow_end=@Ui.Auto,
    overscan=1,
  )
  let m0 = @Ui.Virtualizer::init(props)
  let m1 = @Ui.Virtualizer::update(
      m0,
      props,
      @Ui.MeasuredItems(epoch=0, width=400.0, items=[
        @Ui.MeasuredItem::make(0, 50.0, top=0.0, left=0.0),
        @Ui.MeasuredItem::make(1, 50.0, top=0.0, left=200.0),
        @Ui.MeasuredItem::make(2, 60.0, top=60.0, left=0.0),
        @Ui.MeasuredItem::make(3, 60.0, top=60.0, left=200.0),
      ]),
    ).model
  assert_eq(m1.lanes(), 2)
  assert_eq(m1.epoch(), 1)
  let m2 = @Ui.Virtualizer::update(
      m1,
      props,
      @Ui.MeasuredItems(epoch=1, width=400.0, items=[
        @Ui.MeasuredItem::make(0, 50.0, top=0.0, left=0.0),
        @Ui.MeasuredItem::make(1, 50.0, top=0.0, left=200.0),
        @Ui.MeasuredItem::make(2, 60.0, top=60.0, left=0.0),
      ]),
    ).model
  assert_eq(m2.gap(), 10.0)

  let props_v2 = @Ui.VirtualizerProps::make(
    count=20,
    item_size=40.0,
    dataset="v2",
    follow_end=@Ui.Auto,
    overscan=1,
  )
  let p_v2 = @Ui.Virtualizer::plan(m2, props_v2)
  assert_eq(p_v2.epoch, 2)
}

///|
test "Virtualizer #11213 uses viewport scroll limit for End and is_at_end" {
  // List total is 10 * 50 = 500px, but viewport scrollHeight includes 120px trailing footer -> 620px
  let props = @Ui.VirtualizerProps::make(
    count=10,
    item_size=50.0,
    follow_end=@Ui.Auto,
    scroll_to=@Ui.ScrollTo::make(@Ui.End),
  )
  let m0 = @Ui.Virtualizer::init(props)
  let m1 = @Ui.Virtualizer::update(
      m0,
      props,
      @Ui.MovedViewport(
        start=0.0,
        height=200.0,
        anchor=None,
        at_start=true,
        at_end=false,
        overflowing=true,
        length=620.0,
        scrolled=None,
      ),
    ).model
  let p = @Ui.Virtualizer::plan(m1, props)
  // ScrollTarget::End targets 620 - 200 = 420 (not 500 - 200 = 300)!
  assert_eq(p.target_offset, Some(420.0))
  assert_false(
    @Ui.Virtualizer::is_at_end(offset=300.0, height=200.0, scroll_limit=620.0),
  )
  assert_true(
    @Ui.Virtualizer::is_at_end(offset=419.5, height=200.0, scroll_limit=620.0),
  )
  assert_true(
    @Ui.Virtualizer::is_at_end(offset=450.0, height=200.0, scroll_limit=620.0),
  )
}
