///|
test "HostAppKit headless offscreen render + assert_ui_craft + layout cache parity + Handoff/HeroFlightBox + InputTape + WindowKey" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=480.0,
    height=340.0,
  )
  assert_true(surface.is_headless())
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    window_key=surface.window_key(),
  )

  let clicks : Array[String] = []
  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full p-3 gap-2 bg-white")

  // Tab bar with two sibling interactive buttons for Handoff ground
  let tab_bar = session.create_node(HStack)
  session.set_class(tab_bar, "flex flex-row gap-2 shrink-0")
  let tab_a = session.create_node(Button)
  session.set_prop(tab_a, Title("Overview"))
  session.set_prop(tab_a, TestId("ak-tab-a"))
  session.set_event_listener(
    tab_a,
    has_events=true,
    Some(fn(ev) { if ev is Press { clicks.push("tab-a") } }),
  )
  let tab_b = session.create_node(Button)
  session.set_prop(tab_b, Title("Timeline"))
  session.set_prop(tab_b, TestId("ak-tab-b"))
  session.set_event_listener(
    tab_b,
    has_events=true,
    Some(fn(ev) { if ev is Press { clicks.push("tab-b") } }),
  )

  // Scrollable content area with bounded flex ancestor (root_col has h-full)
  let scroll = session.create_node(Scroll)
  session.set_class(scroll, "flex-1")
  session.set_prop(scroll, TestId("ak-scroll"))

  let row_btn = session.create_node(RowButton)
  session.set_prop(row_btn, TestId("ak-row-btn"))
  session.set_class(
    row_btn, "flex flex-row items-center p-2 bg-slate-100 rounded-md",
  )
  let row_lbl = session.create_node(Label)
  session.set_prop(row_lbl, Text("Inspect Render Pipeline"))
  session.insert_before(row_btn, row_lbl)

  // Hero flight preview card driven by HeroFlightBox
  let hero_box_node = session.create_node(VStack)
  session.set_prop(hero_box_node, TestId("ak-hero-box"))
  session.set_class(
    hero_box_node, "w-[180px] h-[100px] bg-blue-600 rounded-lg shrink-0",
  )
  let hero_inner = session.create_node(Label)
  session.set_prop(hero_inner, Text("Hero Stage"))
  session.set_class(hero_inner, "text-white p-2")
  session.insert_before(hero_box_node, hero_inner)

  let tf = session.create_node(TextField)
  session.set_prop(tf, Value("AppKit Ready"))
  session.set_prop(tf, Placeholder("Search"))
  session.set_prop(tf, TestId("ak-tf"))

  session.insert_before(session.root_id(), root_col)
  session.insert_before(root_col, tab_bar)
  session.insert_before(tab_bar, tab_a)
  session.insert_before(tab_bar, tab_b)
  session.insert_before(root_col, scroll)
  session.insert_before(scroll, row_btn)
  session.insert_before(scroll, hero_box_node)
  session.insert_before(root_col, tf)
  session.end_batch()

  // 1) Automated UI craft audit + exact layout cache parity on real AppKit tree
  let craft_report = @HostTesting.assert_ui_craft(session)
  assert_false(craft_report.has_faults())
  @HostTesting.assert_layout_cache_parity(session)

  // 2) Handoff across real laid-out AppKit sibling button frames
  let rect_a = surface.frame_by_testid("ak-tab-a").unwrap()
  let rect_b = surface.frame_by_testid("ak-tab-b").unwrap()
  assert_true(rect_b.x > rect_a.x)
  let handoff = @HostMotionCommon.Handoff::new(within_ms=180.0)
  ignore(handoff.enter("a", rect_a, 0.0))
  ignore(handoff.enter("b", rect_b, 20.0))
  let (mid_r, mid_v) = handoff.sample(55.0).unwrap()
  assert_true(mid_r.x > rect_a.x && mid_r.x < rect_b.x)
  assert_true(mid_v.0 > 0.0)

  // 3) Closed-form HeroThumb -> HeroFlightBox evaluated on AppKit hero frame
  let hero_stage = surface.frame_by_testid("ak-hero-box").unwrap()
  let thumb = @HostMotionCommon.HeroThumb::make(
    rect=@Taffy.Rect::new(x=0.0, y=0.0, w=48.0, h=48.0),
    media_w=1600.0,
    media_h=900.0,
    corners=@HostMotionCommon.CornerRadii4::uniform(10.0),
    fit=Cover,
  )
  let flight_mid = thumb.fly_to(hero_stage, 0.5, stage_fit=Contain)
  assert_true(
    (flight_mid.picture.w / flight_mid.picture.h - 16.0 / 9.0).abs() < 1.0e-9,
  )

  // 4) InputTape replay against live AppKit UiHostSession
  let tape = @HostTesting.InputTape::new()
  tape.click("ak-tab-a")
  tape.click("ak-tab-b")
  tape.edit("ak-tf", "Verified")
  tape.scroll("ak-scroll", 0.0, 24.0)
  assert_eq(tape.replay(session), 4)
  assert_eq(clicks, ["tab-a", "tab-b"])

  // 5) Real offscreen AppKit render into Retina NSBitmapImageRep + RGBA pixel telemetry + PNG capture
  let rv = surface.root_nsview()
  rv.layout_subtree_if_needed()
  let bounds = rv.bounds()
  let rep = rv.bitmap_image_rep_for_caching_display_in_rect(bounds).unwrap()
  rv.cache_display_in_rect(bounds, to_bitmap_image_rep=rep)
  let (px_w, px_h, rgba) = rep.to_rgba_bytes().unwrap()
  assert_true(px_w >= 480 && px_h >= 340)
  assert_eq(rgba.length(), px_w * px_h * 4)
  // Verify non-blank rendering (multiple distinct colors present across pixels)
  let first_r = rgba[0].to_int()
  let first_g = rgba[1].to_int()
  let first_b = rgba[2].to_int()
  let mut non_uniform_pixels = 0
  let total_pixels = px_w * px_h
  let mut p = 0
  while p < total_pixels {
    let off = p * 4
    let a = rgba[off + 3].to_int()
    if a > 0 &&
      (
        rgba[off].to_int() != first_r ||
        rgba[off + 1].to_int() != first_g ||
        rgba[off + 2].to_int() != first_b
      ) {
      non_uniform_pixels += 1
    }
    p += 1
  }
  assert_true(non_uniform_pixels > 1000)

  let png_path = "/tmp/host_appkit_invar_audit.png"
  assert_true(surface.capture_window_png(png_path))

  // 6) Generational WindowKey stale-event rejection across AppKitSurface close + slot reuse
  let old_key = surface.window_key()
  assert_true(surface.dispatch_window_event(old_key, tab_a, Press))
  assert_eq(clicks, ["tab-a", "tab-b", "tab-a"])

  session.dispose()
  surface.close()

  // Allocate a second AppKitSurface which reuses the closed slot wid with incremented gen
  let surface2 = @HostAppKit.AppKitSurface::new_headless(
    width=320.0,
    height=200.0,
  )
  let new_key = surface2.window_key()
  assert_eq(new_key.wid(), old_key.wid())
  assert_true(new_key.gen() > old_key.gen())
  assert_false(surface2.dispatch_window_event(old_key, 0, Press))
  surface2.close()
}
