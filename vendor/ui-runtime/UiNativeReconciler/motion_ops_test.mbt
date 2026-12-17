///|
priv struct MotionSpecModel {
  tab : Int32
  badge : Bool
  shifted : Bool
}

///|
test "MotionOps delegation: visual, frame, matched_geometry & retire bypass main-thread advance_frame" {
  let mut next_id : Int32 = 1
  let mut destroys : Int32 = 0
  let anim_frames : Ref[Int32] = { val: 0, }
  let anim_visuals : Ref[Int32] = { val: 0, }
  let enters : Ref[Int32] = { val: 0, }
  let retires : Ref[Int32] = { val: 0, }
  let retire_cbs : Array[() -> Unit] = []
  let frames_map : Map[Int32, @Taffy.Rect] = Map([])

  let motion : @UiNativeReconciler.MotionOps[Int32] = @UiNativeReconciler.MotionOps::make(
    animate_frame=fn(id, _from, to, _tr) {
      anim_frames.val += 1
      frames_map[id] = to
    },
    animate_visuals=fn(_id, _prev, _next, _patch, _tr) { anim_visuals.val += 1 },
    animate_presence_enter=fn(_id, _fx, _tr) { enters.val += 1 },
    retire_node=fn(_id, _fx, _tr, done) {
      retires.val += 1
      retire_cbs.push(done)
      true
    },
    presentation_frame=fn(id) { frames_map.get(id) },
  )

  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      id
    },
    insert_before=fn(_parent, _child, _before) { () },
    detach_node=fn(_id) { () },
    destroy_node=fn(_id) { destroys += 1 },
    set_prop=fn(_id, _prop) { () },
    set_listener=fn(_id, _cb) { () },
    engine_layout=true,
    set_frame=fn(id, x, y, w, h) {
      frames_map[id] = @Taffy.Rect::new(x~, y~, w~, h~)
    },
    motion~,
  )

  let comp : @Ui.UiComp[Unit, MotionSpecModel, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "MotionDelegationSpec",
    init=fn(ctx) { ctx.set({ tab: 0, badge: true, shifted: false, }) },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        "tab1" => ctx.set({ ..m, tab: 1, })
        "hide" => ctx.set({ ..m, badge: false, })
        "shift" => ctx.set({ ..m, shifted: !m.shifted, })
        _ => ctx.set(m)
      }
    },
    view=fn(_ctx, m) {
      let card = @UiNative.box(
        class=if m.shifted {
          "w-[160px] h-[40px] bg-blue-500 transition-colors duration-200"
        } else {
          "w-[100px] h-[40px] bg-slate-500 transition-colors duration-200"
        },
        testid="card",
        [],
      )
      let tab0_kids : Array[@Ui.ViewNode[String, @Ui.NoEnv]] = if m.tab == 0 {
        [
          @UiNative.with_matched_geometry(
            @UiNative.box(class="w-[60px] h-[24px]", key="p0", testid="pill0", []),
            "tab-pill",
          ),
        ]
      } else {
        []
      }
      let tab1_kids : Array[@Ui.ViewNode[String, @Ui.NoEnv]] = if m.tab == 1 {
        [
          @UiNative.with_matched_geometry(
            @UiNative.box(class="w-[60px] h-[24px]", key="p1", testid="pill1", []),
            "tab-pill",
          ),
        ]
      } else {
        []
      }
      let root_kids : Array[@Ui.ViewNode[String, @Ui.NoEnv]] = [
        card,
        @UiNative.hstack(spacing=40.0, [
          @UiNative.vstack(width=80.0, tab0_kids),
          @UiNative.vstack(width=80.0, tab1_kids),
        ]),
      ]
      if m.badge {
        root_kids.push(
          @UiNative.with_presence(
            @UiNative.box(
              class="w-[32px] h-[20px]",
              key="badge",
              testid="badge",
              [],
            ),
            enter=Pop(scale=0.8),
            exit=Fade,
          ),
        )
      }
      @UiNative.vstack(spacing=12.0, root_kids)
    },
  )

  let root = @UiNativeReconciler.mount_root(host, comp, ())
  // Initial mount triggers badge presence enter, zero active main-thread animations
  assert_eq(enters.val, 1)
  assert_false(root.has_active_animations())

  // Transaction animation + Tailwind transition-colors: delegated to MotionOps, 0 main-thread anims
  @UiNative.with_animation(
    @UiNative.anim_timing(duration_ms=200.0, easing=EaseOut),
    fn() {
      root.send("shift")
      root.flush()
    },
  )
  assert_true(anim_visuals.val >= 1)
  assert_true(anim_frames.val >= 1)
  assert_false(root.has_active_animations())

  // Shared element matched_geometry: pill1 slides from pill0's presentation frame
  let frames_before_tab = anim_frames.val
  root.send("tab1")
  root.flush()
  assert_true(anim_frames.val > frames_before_tab)
  assert_false(root.has_active_animations())

  // Retire exit: logical node unmounts, physical destroy_node waits until completion callback fires
  let destroys_before_hide = destroys
  root.send("hide")
  root.flush()
  assert_eq(retires.val, 1)
  assert_eq(retire_cbs.length(), 1)
  assert_eq(destroys, destroys_before_hide)
  for cb in retire_cbs {
    cb()
  }
  assert_true(destroys > destroys_before_hide)
  root.dispose()
}

///|
test "AnimTransition and PresenceEffect wire codecs round-trip" {
  let t1 = @UiNative.anim_timing(
    duration_ms=220.0,
    easing=CubicBezier(0.2, 0.8, 0.2, 1.0),
    delay_ms=15.0,
  )
  assert_eq(@UiNative.AnimTransition::decode(t1.encode()), Some(t1))
  let t2 = @UiNative.anim_spring(
    stiffness=438.6,
    damping=35.6,
    mass=1.0,
    velocity=2.5,
  )
  assert_eq(@UiNative.AnimTransition::decode(t2.encode()), Some(t2))
  assert_eq(
    @UiNative.AnimTransition::decode(@UiNative.anim_immediate().encode()),
    Some(Immediate),
  )
  for
    fx in [
      @UiNative.PresenceEffect::None,
      Fade,
      Grow(scale=0.9),
      Pop(scale=0.85),
      Slide(dx=0.0, dy=12.0),
    ] {
    assert_eq(@UiNative.PresenceEffect::decode(fx.encode()), Some(fx))
  }
}

///|
test "Host-layout (engine_layout=false) FLIP and matched_geometry delegate to MotionOps with zero ticks" {
  let mut next_id : Int32 = 1
  let mut destroys : Int32 = 0
  let testids : Map[Int32, String] = Map([])
  let simulated_rects : Map[Int32, @Taffy.Rect] = Map([])
  let frame_calls : Array[(Int32, @Taffy.Rect, @Taffy.Rect)] = []
  let enters : Ref[Int32] = { val: 0, }
  let retires : Ref[Int32] = { val: 0, }
  let retire_cbs : Array[() -> Unit] = []
  let pill0_rect = @Taffy.Rect::new(x=10.0, y=60.0, w=60.0, h=24.0)
  let pill1_rect = @Taffy.Rect::new(x=130.0, y=60.0, w=60.0, h=24.0)

  let motion : @UiNativeReconciler.MotionOps[Int32] = @UiNativeReconciler.MotionOps::make(
    animate_frame=fn(id, from, to, _tr) { frame_calls.push((id, from, to)) },
    animate_visuals=fn(_id, _prev, _next, _patch, _tr) { () },
    animate_presence_enter=fn(_id, _fx, _tr) { enters.val += 1 },
    retire_node=fn(_id, _fx, _tr, done) {
      retires.val += 1
      retire_cbs.push(done)
      true
    },
    presentation_frame=fn(id) { simulated_rects.get(id) },
  )

  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      id
    },
    insert_before=fn(_parent, _child, _before) { () },
    detach_node=fn(_id) { () },
    destroy_node=fn(id) {
      destroys += 1
      testids.remove(id)
      simulated_rects.remove(id)
    },
    set_prop=fn(id, prop) {
      match prop {
        TestId(tid) => {
          testids[id] = tid
          if tid == "pill0" {
            simulated_rects[id] = pill0_rect
          } else if tid == "pill1" {
            simulated_rects[id] = pill1_rect
          }
        }
        _ => ()
      }
    },
    set_listener=fn(_id, _cb) { () },
    apply_layout=fn(id, layout_opt) {
      match (testids.get(id), layout_opt) {
        (Some("card"), Some(st)) => {
          let w = match st.width {
            Length(v) => v
            _ => 100.0
          }
          let h = match st.height {
            Length(v) => v
            _ => 40.0
          }
          simulated_rects[id] = @Taffy.Rect::new(x=0.0, y=0.0, w~, h~)
        }
        _ => ()
      }
    },
    engine_layout=false,
    motion~,
  )

  let comp : @Ui.UiComp[Unit, MotionSpecModel, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "HostFlipSpec",
    init=fn(ctx) { ctx.set({ tab: 0, badge: true, shifted: false, }) },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        "tab1" => ctx.set({ ..m, tab: 1, })
        "hide" => ctx.set({ ..m, badge: false, })
        "shift" => ctx.set({ ..m, shifted: !m.shifted, })
        _ => ctx.set(m)
      }
    },
    view=fn(_ctx, m) {
      let card = @UiNative.with_motion(
        @UiNative.box(
          class=if m.shifted {
            "w-[160px] h-[40px]"
          } else {
            "w-[100px] h-[40px]"
          },
          testid="card",
          [],
        ),
        @UiNative.anim_timing(duration_ms=200.0, easing=EaseOut),
        layout=true,
      )
      let tab0_kids : Array[@Ui.ViewNode[String, @Ui.NoEnv]] = if m.tab == 0 {
        [
          @UiNative.with_matched_geometry(
            @UiNative.box(class="w-[60px] h-[24px]", key="p0", testid="pill0", []),
            "tab-pill",
          ),
        ]
      } else {
        []
      }
      let tab1_kids : Array[@Ui.ViewNode[String, @Ui.NoEnv]] = if m.tab == 1 {
        [
          @UiNative.with_matched_geometry(
            @UiNative.box(class="w-[60px] h-[24px]", key="p1", testid="pill1", []),
            "tab-pill",
          ),
        ]
      } else {
        []
      }
      let root_kids : Array[@Ui.ViewNode[String, @Ui.NoEnv]] = [
        card,
        @UiNative.hstack(spacing=40.0, [
          @UiNative.vstack(width=80.0, tab0_kids),
          @UiNative.vstack(width=80.0, tab1_kids),
        ]),
      ]
      if m.badge {
        root_kids.push(
          @UiNative.with_presence(
            @UiNative.box(
              class="w-[32px] h-[20px]",
              key="badge",
              testid="badge",
              [],
            ),
            enter=Pop(scale=0.9),
            exit=Fade,
          ),
        )
      }
      @UiNative.vstack(spacing=12.0, root_kids)
    },
  )

  let root = @UiNativeReconciler.mount_root(host, comp, ())
  assert_eq(root.layout_pass_count(), 0)
  assert_eq(frame_calls.length(), 0)
  assert_eq(enters.val, 1)
  assert_false(root.has_active_animations())

  // Subsequent no-op flush does not re-trigger presence enter
  root.flush()
  assert_eq(enters.val, 1)
  assert_false(root.has_active_animations())

  // 1. Host-layout FLIP: card width changes from 100 -> 160 across flush
  root.send("shift")
  root.flush()
  assert_eq(enters.val, 1)
  assert_eq(frame_calls.length(), 1)
  let (card_id, card_from, card_to) = frame_calls[0]
  assert_eq(testids.get(card_id), Some("card"))
  assert_eq(card_from, @Taffy.Rect::new(x=0.0, y=0.0, w=100.0, h=40.0))
  assert_eq(card_to, @Taffy.Rect::new(x=0.0, y=0.0, w=160.0, h=40.0))
  assert_false(root.has_active_animations())

  // 2. Host-layout matched_geometry: pill1 slides from pill0's screen rect to pill1's screen rect
  let calls_before_tab = frame_calls.length()
  root.send("tab1")
  root.flush()
  assert_eq(enters.val, 1)
  assert_eq(frame_calls.length(), calls_before_tab + 1)
  let (pill_id, pill_from, pill_to) = frame_calls[calls_before_tab]
  assert_eq(testids.get(pill_id), Some("pill1"))
  assert_eq(pill_from, pill0_rect)
  assert_eq(pill_to, pill1_rect)
  assert_eq(root.layout_pass_count(), 0)
  assert_false(root.has_active_animations())

  // 3. Host-layout presence exit: badge retires and defers destroy_node until completion
  let destroys_before_hide = destroys
  root.send("hide")
  root.flush()
  assert_eq(retires.val, 1)
  assert_eq(retire_cbs.length(), 1)
  assert_eq(destroys, destroys_before_hide)
  assert_false(root.has_active_animations())
  for cb in retire_cbs {
    cb()
  }
  assert_true(destroys > destroys_before_hide)
  assert_false(root.has_active_animations())

  root.dispose()
}

///|
test "Tailwind ease-* timing functions and transition-layout delegate to MotionOps" {
  let mut next_id : Int32 = 1
  let visual_trs : Array[@UiNative.AnimTransition] = []
  let frame_trs : Array[@UiNative.AnimTransition] = []

  let motion : @UiNativeReconciler.MotionOps[Int32] = @UiNativeReconciler.MotionOps::make(
    animate_frame=fn(_id, _from, _to, tr) { frame_trs.push(tr) },
    animate_visuals=fn(_id, _prev, _next, _patch, tr) { visual_trs.push(tr) },
  )

  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      id
    },
    insert_before=fn(_parent, _child, _before) { () },
    detach_node=fn(_id) { () },
    destroy_node=fn(_id) { () },
    set_prop=fn(_id, _prop) { () },
    set_listener=fn(_id, _cb) { () },
    engine_layout=true,
    viewport_size=fn() { (400.0, 300.0, 1.0) },
    motion~,
  )

  let comp : @Ui.UiComp[Unit, Bool, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "TwEaseLayoutSpec",
    init=fn(ctx) { ctx.set(false) },
    update=fn(ctx, _msg) { ctx.set(!ctx.model()) },
    view=fn(_ctx, active) {
      @UiNative.vstack([
        @UiNative.box(
          class=if active {
            "w-[120px] h-[32px] bg-blue-500 transition-colors duration-200 ease-linear"
          } else {
            "w-[120px] h-[32px] bg-slate-200 transition-colors duration-200 ease-linear"
          },
          [],
        ),
        @UiNative.box(
          class=if active {
            "w-[180px] h-[32px] bg-emerald-500 transition-layout duration-300 ease-in-out"
          } else {
            "w-[80px] h-[32px] bg-emerald-500 transition-layout duration-300 ease-in-out"
          },
          [],
        ),
      ])
    },
  )

  let root = @UiNativeReconciler.mount_root(host, comp, ())
  assert_eq(visual_trs.length(), 0)
  assert_eq(frame_trs.length(), 0)

  root.send(())
  root.flush()

  assert_eq(visual_trs.length(), 1)
  match visual_trs[0] {
    Timing(duration_ms~, easing=Linear, ..) => assert_eq(duration_ms, 200.0)
    other => fail("expected Timing(200, Linear), got \{other}")
  }
  assert_eq(frame_trs.length(), 1)
  match frame_trs[0] {
    Timing(duration_ms~, easing=CubicBezier(x1, y1, x2, y2), ..) => {
      assert_eq(duration_ms, 300.0)
      assert_true((x1 - 0.4).abs() < 0.05 && y1.abs() < 0.01)
      assert_true((x2 - 0.2).abs() < 0.05 && (y2 - 1.0).abs() < 0.01)
    }
    other => fail("expected Timing(300, ease-in-out bezier), got \{other}")
  }
  root.dispose()
}
