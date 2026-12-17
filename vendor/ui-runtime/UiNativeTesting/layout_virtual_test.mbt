///|
test "flex_grow 1:2 proportional split and max_width=680 centered inside 1280 container" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "FlexSplitAndCentered",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.vstack(grow=true, testid="root-v", [
        @UiNative.hstack(height=100.0, testid="split-row", [
          @UiNative.vstack(flex_grow=1.0, testid="col-1", [
            @UiNative.label("Short"),
          ]),
          @UiNative.vstack(flex_grow=2.0, testid="col-2", [
            @UiNative.label("A much longer label inside the 2x flex column"),
          ]),
        ]),
        @UiNative.vstack(align=Center, grow=true, testid="center-band", [
          @UiNative.vstack(
            max_width=680.0,
            padding=@UiNative.Insets::all(16.0),
            testid="centered-card",
            [@UiNative.label("Centered reader column", testid="card-label")],
          ),
        ]),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=1280.0,
    viewport_h=820.0,
  )
  let split_id = host.node_by_testid("split-row").unwrap()
  let col1_id = host.node_by_testid("col-1").unwrap()
  let col2_id = host.node_by_testid("col-2").unwrap()
  let card_id = host.node_by_testid("centered-card").unwrap()

  // Split row spans 1280px; wait: 1280 / 3 = 426.666... -> cumulative snap:
  // col1 = [0, 427] (w=427), col2 = [427, 1280] (w=853), sum = 1280 with 0 seam!
  let split_f = host.frame_of(split_id).unwrap()
  assert_eq(split_f.w, 1280.0)
  assert_eq(split_f.h, 100.0)

  let c1 = host.frame_of(col1_id).unwrap()
  let c2 = host.frame_of(col2_id).unwrap()
  assert_eq(c1.x, 0.0)
  assert_eq(c2.x, c1.w)
  assert_eq(c1.w + c2.w, 1280.0)
  assert_eq(c1.w, 427.0)
  assert_eq(c2.w, 853.0)
  assert_eq(c1.h, 100.0)
  assert_eq(c2.h, 100.0)

  // Verify exact 1:2 at divisible width (900px -> 300px and 600px)
  host.set_viewport(900.0, 600.0)
  root.relayout()
  let c1_900 = host.frame_of(col1_id).unwrap()
  let c2_900 = host.frame_of(col2_id).unwrap()
  assert_eq(c1_900.w, 300.0)
  assert_eq(c2_900.x, 300.0)
  assert_eq(c2_900.w, 600.0)

  // Restore 1280px and verify max_width=680 centered -> x = (1280 - 680)/2 = 300, w = 680!
  host.set_viewport(1280.0, 820.0)
  root.relayout()
  let card_f = host.frame_of(card_id).unwrap()
  assert_eq(card_f.w, 680.0)
  assert_eq(card_f.x, 300.0)
  assert_eq(root.frame_of(card_id), Some(card_f))
  root.dispose()
}

///|
test "grid columns [Fr(1), Fr(2), Px(100)] compute exact column widths and device-pixel rounding" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "GridLayoutTest",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.grid(
        columns=[Fr(1.0), Fr(2.0), Px(100.0)],
        rows=[Px(60.0), Px(80.0)],
        column_gap=10.0,
        row_gap=8.0,
        width=420.0,
        testid="grid",
        [
          @UiNative.vstack(testid="cell-0-0", [@UiNative.label("C00")]),
          @UiNative.vstack(testid="cell-0-1", [@UiNative.label("C01")]),
          @UiNative.vstack(testid="cell-0-2", [@UiNative.label("C02")]),
          @UiNative.vstack(testid="cell-1-0", [@UiNative.label("C10")]),
          @UiNative.vstack(testid="cell-1-1", [@UiNative.label("C11")]),
          @UiNative.vstack(testid="cell-1-2", [@UiNative.label("C12")]),
        ],
      )
    },
  )
  // width=420, column_gap=10 (2 gaps = 20), fixed Px(100) => free = 420 - 20 - 100 = 300
  // Fr(1) = 100, Fr(2) = 200, Px(100) = 100
  // Offsets: col0 x=0 w=100, col1 x=110 w=200, col2 x=320 w=100
  // Rows: row0 y=0 h=60, row1 y=68 h=80
  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=1280.0,
    viewport_h=820.0,
    scale=2.0,
  )
  let c00 = host.frame_of(host.node_by_testid("cell-0-0").unwrap()).unwrap()
  let c01 = host.frame_of(host.node_by_testid("cell-0-1").unwrap()).unwrap()
  let c02 = host.frame_of(host.node_by_testid("cell-0-2").unwrap()).unwrap()
  let c10 = host.frame_of(host.node_by_testid("cell-1-0").unwrap()).unwrap()
  let c11 = host.frame_of(host.node_by_testid("cell-1-1").unwrap()).unwrap()
  let c12 = host.frame_of(host.node_by_testid("cell-1-2").unwrap()).unwrap()

  assert_eq(c00, @Taffy.Rect::new(x=0.0, y=0.0, w=100.0, h=60.0))
  assert_eq(c01, @Taffy.Rect::new(x=110.0, y=0.0, w=200.0, h=60.0))
  assert_eq(c02, @Taffy.Rect::new(x=320.0, y=0.0, w=100.0, h=60.0))
  assert_eq(c10, @Taffy.Rect::new(x=0.0, y=68.0, w=100.0, h=80.0))
  assert_eq(c11, @Taffy.Rect::new(x=110.0, y=68.0, w=200.0, h=80.0))
  assert_eq(c12, @Taffy.Rect::new(x=320.0, y=68.0, w=100.0, h=80.0))

  // Also verify cumulative pixel rounding on fractional 1:2 grid width at scale=2.0:
  // width=400, no gap, Px(100) => free=300 => exact 100/200/100; try width=401 => free=301 => 100.333 / 200.666
  let frac_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "FracGrid",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.grid(
        columns=[Fr(1.0), Fr(2.0), Px(100.0)],
        rows=[Px(40.0)],
        width=401.0,
        [
          @UiNative.vstack(testid="f0", []),
          @UiNative.vstack(testid="f1", []),
          @UiNative.vstack(testid="f2", []),
        ],
      )
    },
  )
  let (fhost, froot) = @UiNativeTesting.mount_root(frac_comp, (), scale=2.0)
  let f0 = fhost.frame_of(fhost.node_by_testid("f0").unwrap()).unwrap()
  let f1 = fhost.frame_of(fhost.node_by_testid("f1").unwrap()).unwrap()
  let f2 = fhost.frame_of(fhost.node_by_testid("f2").unwrap()).unwrap()
  // Zero seam between adjacent cells and exact total width = 401.0, aligned to 0.5pt grid!
  assert_eq(f0.x, 0.0)
  assert_eq(f1.x, f0.w)
  assert_eq(f2.x, f1.x + f1.w)
  assert_eq(f0.w + f1.w + f2.w, 401.0)
  assert_eq((f0.w * 2.0).round(), f0.w * 2.0)
  assert_eq((f1.w * 2.0).round(), f1.w * 2.0)
  assert_eq(f2.w, 100.0)
  froot.dispose()
  root.dispose()
}

///|
priv struct ScrollPopModel {
  pop_open : Bool
  tall_pop : Bool
}

///|
priv enum ScrollPopMsg {
  SetPop(Bool, Bool)
}

///|
test "Scroll unbounded document height and Popover auto-sized + viewport-clamped height" {
  let comp : @Ui.UiComp[Unit, ScrollPopModel, ScrollPopMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "ScrollAndPopoverLayout",
    init=fn(ctx) { ctx.set({ pop_open: true, tall_pop: false, }) },
    update=fn(ctx, msg) {
      match msg {
        SetPop(open, tall) => ctx.set({ pop_open: open, tall_pop: tall, })
      }
    },
    view=fn(_ctx, m) {
      let scroll_rows : Array[@Ui.ViewNode[ScrollPopMsg, @Ui.NoEnv]] = []
      for i in 0..<40 {
        scroll_rows.push(
          @UiNative.vstack(height=50.0, testid="srow-\{i}", [
            @UiNative.label("Row \{i}"),
          ]),
        )
      }
      let pop_count = if m.tall_pop { 20 } else { 3 }
      let pop_children : Array[@Ui.ViewNode[ScrollPopMsg, @Ui.NoEnv]] = []
      for i in 0..<pop_count {
        pop_children.push(
          @UiNative.vstack(height=40.0, testid="prow-\{i}", [
            @UiNative.label("Option \{i}"),
          ]),
        )
      }
      @UiNative.vstack(grow=true, [
        @UiNative.hstack(height=36.0, [
          @UiNative.popover(
            open=m.pop_open,
            on_toggle=SetPop(!m.pop_open, m.tall_pop),
            on_dismiss=SetPop(false, m.tall_pop),
            title="Actions",
            width=260.0,
            testid="pop",
            pop_children,
          ),
        ]),
        @UiNative.scroll(
          grow=true,
          padding=@UiNative.Insets::all(10.0),
          testid="scroller",
          scroll_rows,
        ),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=800.0,
    viewport_h=300.0,
  )
  let scroller_id = host.node_by_testid("scroller").unwrap()
  let pop_id = host.node_by_testid("pop").unwrap()

  // Outer scroll fits remaining viewport height: 300 - 36 = 264!
  let scroll_frame = host.frame_of(scroller_id).unwrap()
  assert_eq(scroll_frame.w, 800.0)
  assert_eq(scroll_frame.h, 264.0)
  // Document height is unbounded: 40 * 50 + 20 padding = 2020.0!
  let (doc_w, doc_h) = host.scroll_content_size_of(scroller_id).unwrap()
  assert_eq(doc_w, 800.0)
  assert_eq(doc_h, 2020.0)
  let last_row_frame = host
    .frame_of(host.node_by_testid("srow-39").unwrap())
    .unwrap()
  assert_eq(last_row_frame.y, 10.0 + 39.0 * 50.0)
  assert_eq(last_row_frame.w, 780.0)
  assert_eq(last_row_frame.h, 50.0)

  // Popover auto-sized when content fits: 3 * 40 = 120px height (< room below = 300 - 28 - 4 = 268)
  let (pop_w1, pop_h1) = host.popover_size_of(pop_id).unwrap()
  assert_eq(pop_w1, 260.0)
  assert_eq(pop_h1, 120.0)

  // Tall popover (20 * 40 = 800px) is clamped against 300px viewport via overlay_place_fitted!
  root.send(SetPop(true, true))
  let (pop_w2, pop_h2) = host.popover_size_of(pop_id).unwrap()
  assert_eq(pop_w2, 260.0)
  assert_true(pop_h2 < 300.0)
  assert_true(pop_h2 > 200.0)
  root.dispose()
}

///|
test "set_viewport + mounted.relayout updates frames with 0 extra view() calls and applies titlebar_safe_area" {
  let view_calls : Ref[Int32] = Ref(0)
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "RelayoutZeroRender",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      view_calls.val += 1
      @UiNative.vstack(grow=true, testid="shell", [
        @UiNative.hstack(
          height=44.0,
          padding=@UiNative.Insets::xy(12.0, 0.0),
          titlebar_safe_area=true,
          testid="toolbar",
          [@UiNative.label("Title", testid="tb-title")],
        ),
        @UiNative.hstack(grow=true, [
          @UiNative.vstack(width=240.0, testid="sidebar", []),
          @UiNative.vstack(grow=true, testid="detail", []),
        ]),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=1280.0,
    viewport_h=820.0,
    titlebar_safe_left=78.0,
  )
  assert_eq(view_calls.val, 1)
  let tb_title = host.node_by_testid("tb-title").unwrap()
  let detail = host.node_by_testid("detail").unwrap()

  // Titlebar safe area (left=78) merges onto padding (left=12) => x = 90.0!
  assert_eq(host.frame_of(tb_title).unwrap().x, 90.0)
  assert_eq(host.frame_of(detail).unwrap().w, 1280.0 - 240.0)
  assert_eq(host.frame_of(detail).unwrap().h, 820.0 - 44.0)

  // Resize viewport and call relayout() -> 0 extra view() calls, frames update!
  host.set_viewport(960.0, 640.0)
  root.relayout()
  assert_eq(view_calls.val, 1)
  assert_eq(host.frame_of(detail).unwrap().w, 960.0 - 240.0)
  assert_eq(host.frame_of(detail).unwrap().h, 640.0 - 44.0)
  assert_eq(root.frame_of(detail).unwrap().w, 720.0)
  root.dispose()
}

///|
priv struct VListModel {
  scroll_y : Double
}

///|
priv enum VListMsg {
  Scrolled(Double, Double)
}

///|
test "10,000-row virtual_scroll mounts < 40 live native nodes and updates window on scroll_to" {
  let rows : Array[Int32] = Array(capacity=10000)
  for i in 0..<10000 {
    rows.push(i)
  }
  let comp : @Ui.UiComp[Unit, VListModel, VListMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "VirtualList10k",
    init=fn(ctx) { ctx.set({ scroll_y: 0.0, }) },
    update=fn(ctx, msg) {
      match msg {
        Scrolled(_x, y) => ctx.set({ scroll_y: y, })
      }
    },
    view=fn(_ctx, m) {
      @UiNative.virtual_scroll(
        items=rows,
        item_height=fn(_i, _v) { 40.0 },
        scroll_y=m.scroll_y,
        viewport_height=600.0,
        overscan=200.0,
        on_scroll=fn(x, y) { Scrolled(x, y) },
        grow=true,
        testid="vlist",
        render_item=fn(i, _v) {
          @UiNative.label("Row #\{i}", key="row-\{i}", testid="vrow-\{i}")
        },
      )
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=800.0,
    viewport_h=600.0,
  )
  let vlist_id = host.node_by_testid("vlist").unwrap()
  // Initially at scroll_y=0: visible [0..20) => 20 labels + 1 bottom spacer + 1 scroll = 22 live nodes (< 40)!
  assert_true(host.live_node_count() < 40)
  assert_true(host.node_by_testid("vrow-0") is Some(_))
  assert_true(host.node_by_testid("vrow-19") is Some(_))
  assert_eq(host.node_by_testid("vrow-500"), None)

  // Scroll to y = 20,000 (row 500 = 20000 / 40)
  host.scroll_to(vlist_id, 0.0, 20000.0)
  assert_eq(root.model().scroll_y, 20000.0)
  // Window [495..520) => 25 labels + 2 spacers + 1 scroll = 28 live nodes (< 40)!
  assert_true(host.live_node_count() < 40)
  assert_eq(host.node_by_testid("vrow-0"), None)
  assert_true(host.node_by_testid("vrow-495") is Some(_))
  assert_true(host.node_by_testid("vrow-500") is Some(_))
  assert_true(host.node_by_testid("vrow-519") is Some(_))
  assert_eq(host.node_by_testid("vrow-525"), None)

  // Verify top spacer pushes row 495 to exact y = 495 * 40 = 19,800.0!
  let row495_frame = host
    .frame_of(host.node_by_testid("vrow-495").unwrap())
    .unwrap()
  assert_eq(row495_frame.y, 19800.0)
  root.dispose()
}

///|
test "ZStack alignment, Spacer push, Divider thickness, and horizontal Scroll sub-layout" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "MiscLayoutWidgets",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.vstack(grow=true, [
        @UiNative.hstack(height=40.0, testid="bar", [
          @UiNative.vstack(width=60.0, height=40.0, testid="left-btn", []),
          @UiNative.spacer(),
          @UiNative.divider(vertical=true, testid="vdiv"),
          @UiNative.vstack(width=80.0, height=40.0, testid="right-btn", []),
        ]),
        @UiNative.divider(testid="hdiv"),
        @UiNative.zstack(
          width=400.0,
          height=200.0,
          padding=@UiNative.Insets::all(20.0),
          align=Center,
          testid="zbox",
          [@UiNative.vstack(width=100.0, height=60.0, testid="zchild", [])],
        ),
        @UiNative.scroll(
          horizontal=true,
          width=300.0,
          height=80.0,
          testid="hscroll",
          [
            @UiNative.vstack(width=250.0, height=80.0, testid="hcard-0", []),
            @UiNative.vstack(width=250.0, height=80.0, testid="hcard-1", []),
          ],
        ),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=1000.0,
    viewport_h=600.0,
  )
  // Spacer pushes right-btn to right edge of 1000px bar; vertical divider is 1px wide!
  let left_f = host.frame_of(host.node_by_testid("left-btn").unwrap()).unwrap()
  let vdiv_f = host.frame_of(host.node_by_testid("vdiv").unwrap()).unwrap()
  let right_f = host
    .frame_of(host.node_by_testid("right-btn").unwrap())
    .unwrap()
  let hdiv_f = host.frame_of(host.node_by_testid("hdiv").unwrap()).unwrap()
  assert_eq(left_f.x, 0.0)
  assert_eq(vdiv_f.w, 1.0)
  assert_eq(vdiv_f.h, 40.0)
  assert_eq(right_f.x, 1000.0 - 80.0)
  assert_eq(hdiv_f.w, 1000.0)
  assert_eq(hdiv_f.h, 1.0)

  // ZStack(400x200, pad=20, align=Center) inner box = [20..380] x [20..180] (360x160)
  // Centered 100x60 child => x = 20 + (360-100)/2 = 150, y = 20 + (160-60)/2 = 70!
  let zchild_f = host.frame_of(host.node_by_testid("zchild").unwrap()).unwrap()
  assert_eq(zchild_f, @Taffy.Rect::new(x=150.0, y=70.0, w=100.0, h=60.0))

  // Horizontal scroll viewport is 300x80, document content width is 500x80!
  let hscroll_id = host.node_by_testid("hscroll").unwrap()
  assert_eq(host.frame_of(hscroll_id).unwrap().w, 300.0)
  assert_eq(host.scroll_content_size_of(hscroll_id), Some((500.0, 80.0)))
  root.dispose()
}
