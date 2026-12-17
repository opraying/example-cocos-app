///|
test "Animation timing, spring, and repeated-knot safe interpolate" {
  // Repeated-knot step safety: no NaN/Inf at exact step or across repeated knots.
  let step_in = [0.0, 50.0, 50.0, 100.0]
  let step_out = [0.0, 10.0, 80.0, 100.0]
  let v_mid = @UiNative.interpolate(25.0, step_in, step_out, extrapolate=Clamp)
  assert_true((v_mid - 5.0).abs() < 1.0e-6)
  let v_knot = @UiNative.interpolate(50.0, step_in, step_out, extrapolate=Clamp)
  assert_true(!v_knot.is_nan() && (v_knot - 80.0).abs() < 1.0e-6)
  let v_after = @UiNative.interpolate(
    75.0,
    step_in,
    step_out,
    extrapolate=Clamp,
  )
  assert_true((v_after - 90.0).abs() < 1.0e-6)
  let v_clamp_lo = @UiNative.interpolate(
    -20.0,
    step_in,
    step_out,
    extrapolate=Clamp,
  )
  assert_true((v_clamp_lo - 0.0).abs() < 1.0e-6)
  let v_ext_hi = @UiNative.interpolate(
    120.0,
    step_in,
    step_out,
    extrapolate=Extend,
  )
  assert_true((v_ext_hi - 108.0).abs() < 1.0e-6)

  // All-identical knots never produce NaN.
  let flat = @UiNative.interpolate(
    10.0,
    [10.0, 10.0],
    [1.0, 2.0],
    extrapolate=Extend,
  )
  assert_true(!flat.is_nan() && (flat - 2.0).abs() < 1.0e-6)

  // Timing animation with delay and completion callback.
  let done_flag : Ref[Bool] = Ref(false)
  let av = @UiNative.AnimValue::new(0.0)
  av.timing(100.0, duration_ms=200.0, easing=Linear, delay_ms=50.0, on_complete=fn() {
    done_flag.val = true
  })
  assert_true(av.is_running())
  ignore(av.step(50.0))
  assert_true((av.peek() - 0.0).abs() < 1.0e-6)
  ignore(av.step(100.0))
  assert_true((av.peek() - 50.0).abs() < 1.0e-6)
  assert_true(!done_flag.val)
  let still = av.step(100.0)
  assert_true(!still)
  assert_true(done_flag.val)
  assert_true((av.peek() - 100.0).abs() < 1.0e-6)

  // Spring animation converges smoothly to target.
  let sp = @UiNative.AnimValue::new(0.0)
  sp.spring(1.0, stiffness=220.0, damping=24.0)
  let mut steps = 0
  while sp.is_running() && steps < 200 {
    ignore(sp.step(16.6667))
    steps += 1
  }
  assert_true(!sp.is_running())
  assert_true((sp.peek() - 1.0).abs() < 1.0e-3)
}

///|
test "Reactive AnimValue O(1) opacity/transform bindings & LayoutAnimation frame interpolation" {
  let av = @UiNative.AnimValue::new(0.0)
  let view_renders : Ref[Int32] = Ref(0)
  let comp : @Ui.UiComp[Unit, Bool, Bool, @Ui.NoEnv] = @Ui.UiComp::make(
    "AnimDemo",
    init=fn(ctx) { ctx.set(false) },
    update=fn(ctx, expanded) {
      ctx
      .set(expanded)
      .run_one(
        @UiNative.configure_next_layout_animation(
          @UiNative.LayoutAnimationConfig::linear(duration_ms=200.0),
        ),
      )
    },
    view=fn(_ctx, expanded) {
      view_renders.val += 1
      let box_h = if expanded { 200.0 } else { 80.0 }
      let card = @UiNative.vstack(
        width=240.0,
        height=box_h,
        testid="anim-card",
        [@UiNative.label("Card")],
      )
      let bound = @UiNative.bind_anim_style(
        card,
        opacity=fn() { av.get() },
        translate_x=av.interpolate([0.0, 1.0], [0.0, 60.0], extrapolate=Clamp),
        scale=av.interpolate([0.0, 1.0], [0.9, 1.0], extrapolate=Clamp),
      )
      @UiNative.vstack(testid="root-col", [bound])
    },
  )

  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  let card_id = host.node_by_testid("anim-card").unwrap()
  assert_eq(view_renders.val, 1)
  assert_true((host.opacity_of(card_id) - 0.0).abs() < 1.0e-6)
  assert_eq(host.frame_of(card_id).unwrap().h, 80.0)

  // Drive AnimValue via mounted.advance_frame_ms with ZERO VDOM re-renders!
  av.timing(1.0, duration_ms=100.0, easing=Linear)
  assert_true(root.has_active_animations())
  ignore(root.advance_frame_ms(50.0))
  assert_eq(view_renders.val, 1)
  assert_true((host.opacity_of(card_id) - 0.5).abs() < 1.0e-4)
  let (tx, _, sx, sy) = host.transform_of(card_id)
  assert_true((tx - 30.0).abs() < 1.0e-3)
  assert_true((sx - 0.95).abs() < 1.0e-3 && (sy - 0.95).abs() < 1.0e-3)
  ignore(root.advance_frame_ms(50.0))
  assert_true((host.opacity_of(card_id) - 1.0).abs() < 1.0e-4)

  // Trigger LayoutAnimation via update command and verify intermediate frame interpolation.
  root.send(true)
  assert_true(root.has_active_animations())
  // Immediately after layout pass, visual host frame stays at starting rect (80.0) before ticking.
  assert_eq(host.frame_of(card_id).unwrap().h, 80.0)
  // Halfway through 200ms linear animation -> 140.0
  ignore(root.advance_frame_ms(100.0))
  assert_eq(host.frame_of(card_id).unwrap().h, 140.0)
  // Complete animation -> settles at 200.0
  let running = root.advance_frame_ms(100.0)
  assert_true(!running)
  assert_eq(host.frame_of(card_id).unwrap().h, 200.0)
  root.dispose()
}

///|
priv struct GestureLog {
  events : Array[String]
  drawer_open : Bool
  refreshing : Bool
  kb_height : Double
}

///|
priv enum GestureMsg {
  Log(String)
  CloseDrawer
  StartRefresh
  KbChanged(@UiNative.KeyboardState)
}

///|
test "Pan threshold, rest velocity reset, pressable/scroll takeover, hover, drawer, refresh, and keyboard avoiding" {
  let dev = @UiNativeTesting.TestDevice::new()
  let comp : @Ui.UiComp[Unit, GestureLog, GestureMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "GestureDemo",
    init=fn(ctx) {
      ctx.set({
        events: [],
        drawer_open: true,
        refreshing: false,
        kb_height: 0.0,
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        Log(s) => {
          let next = m.events.copy()
          next.push(s)
          ctx.set({ ..m, events: next, })
        }
        CloseDrawer => {
          let next = m.events.copy()
          next.push("drawer_closed")
          ctx.set({ ..m, events: next, drawer_open: false, })
        }
        StartRefresh => {
          let next = m.events.copy()
          next.push("refresh")
          ctx.set({ ..m, events: next, refreshing: true, })
        }
        KbChanged(kb) =>
          ctx.set({ ..m, kb_height: if kb.visible { kb.height } else { 0.0 }, })
      }
    },
    subscriptions=fn(_m, _p) {
      [@UiNative.keyboard_sub(dev.hub(), fn(kb) { KbChanged(kb) })]
    },
    view=fn(_ctx, m) {
      let press_node = @UiNative.pressable(
        on_press=Log("press"),
        on_press_in=Log("press_in"),
        on_press_out=Log("press_out"),
        on_hover=fn(h) { Log("hover:\{h}") },
        pressed_surface=SelectedRow,
        hover_surface=SubtleCard,
        pressed_opacity=0.8,
        testid="press-target",
        [@UiNative.label("Tap me")],
      )
      let pan_box = @UiNative.pan(
        @UiNative.vstack(width=200.0, height=60.0, testid="pan-target", [
          @UiNative.label("Drag me"),
        ]),
        threshold=10.0,
        axis=Horizontal,
        on_start=fn(g) { Some(Log("pan_start:\{g.dx.to_int()}")) },
        on_move=fn(g) { Log("pan_move:\{g.dx.to_int()}") },
        on_end=fn(g) { Log("pan_end:\{g.dx.to_int()}:vx=\{g.vx.to_int()}") },
        on_cancel=fn(_) { Log("pan_cancel") },
      )
      let scroller = @UiNative.scroll(
        height=160.0,
        on_scroll=fn(_, _) { Log("scrolled") },
        testid="refresh-scroll",
        [
          @UiNative.refresh_control(
            refreshing=m.refreshing,
            on_refresh=StartRefresh,
            title="Pull to reload",
            testid="pull-refresh",
          ),
          press_node,
          pan_box,
        ],
      )
      let avoided = @UiNative.keyboard_avoiding_view(
        keyboard={
          visible: m.kb_height > 0.0,
          height: m.kb_height,
          animation_duration_ms: 200.0,
        },
        behavior=Padding,
        testid="kb-avoid",
        [scroller],
      )
      @UiNative.drawer(
        open=m.drawer_open,
        on_dismiss=CloseDrawer,
        drawer_width=240.0,
        drawer_content=@UiNative.label("Menu"),
        testid="main-drawer",
        [avoided],
      )
    },
  )

  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  let press_id = host.node_by_testid("press-target").unwrap()
  let pan_id = host.node_by_testid("pan-target").unwrap()
  let scroll_id = host.node_by_testid("refresh-scroll").unwrap()
  let kb_id = host.node_by_testid("kb-avoid").unwrap()
  let backdrop_id = host.node_by_testid("drawer-backdrop").unwrap()

  // Hover event
  host.hover(press_id, true)
  host.hover(press_id, false)

  // Pressable takeover: press_in on pressable, then pan claims touch -> press_out fires!
  host.press_in(press_id)
  host.pointer_down(pan_id, 0.0, 0.0, time_ms=0.0)
  // Below threshold (dx=5 < 10) -> does NOT start yet
  host.pointer_move(pan_id, 5.0, 0.0, time_ms=10.0)
  assert_true(!root.model().events.contains("press_out"))
  // Cross threshold (dx=15 >= 10) -> claims pan & cancels active pressable!
  host.pointer_move(pan_id, 15.0, 0.0, time_ms=20.0)
  assert_true(root.model().events.contains("press_out"))
  assert_true(root.model().events.contains("pan_start:15"))
  // Move fast, then rest 150ms (> 100ms) before pointer_up -> velocity resets to 0!
  host.pointer_move(pan_id, 55.0, 0.0, time_ms=40.0)
  host.pointer_up(pan_id, 55.0, 0.0, time_ms=200.0)
  assert_true(root.model().events.contains("pan_end:55:vx=0"))

  // Scroll takeover cancels active cancelable pan + pull-to-refresh at y <= -40 triggers refresh!
  host.pointer_down(pan_id, 0.0, 0.0, time_ms=300.0)
  host.pointer_move(pan_id, 20.0, 0.0, time_ms=310.0)
  host.scroll_to(scroll_id, 0.0, -48.0)
  assert_true(root.model().events.contains("pan_cancel"))
  assert_true(root.model().refreshing)

  // KeyboardAvoidingView reacts to TestDevice keyboard height
  dev.set_keyboard(visible=true, height=320.0)
  root.flush()
  assert_eq(
    host.prop_of(kb_id, "padding"),
    Some(Padding(@UiNative.Insets::make(bottom=320.0))),
  )

  // Drawer backdrop click dismisses drawer
  host.click(backdrop_id)
  assert_true(!root.model().drawer_open)
  assert_true(host.node_by_testid("drawer-panel") is None)
  root.dispose()
}

///|
priv enum InputCmdMsg {
  FocusInput
  SelectRange
  ClearInput
  HideInput
  Edited(String)
}

///|
test "set_selection, clear_text, blur-on-unmount for focused text fields, and define_view custom widget" {
  let input_ref : @Ui.ElemRef[Unit] = @Ui.elem_ref("main-input")
  let custom_events : Array[String] = []
  let host = @UiNativeTesting.MockNativeHost::new()
  host.define_view(
    "sparkline",
    @UiNativeReconciler.CustomViewSpec::make(
      create=fn() {
        custom_events.push("create")
        host.alloc_custom_node("sparkline")
      },
      set_prop=fn(_node, prop) {
        match prop {
          CustomProp(k, Str(v)) => custom_events.push("prop:\{k}=\{v}")
          _ => ()
        }
      },
      measure_leaf=fn(_node, _aw, _ah) { (160.0, 48.0) },
      destroy=fn(_node) { custom_events.push("destroy") },
    ),
  )

  let comp : @Ui.UiComp[Unit, (Bool, String), InputCmdMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "InputAndCustom",
    init=fn(ctx) { ctx.set((true, "hello world")) },
    update=fn(ctx, msg) {
      let (visible, text) = ctx.model()
      match msg {
        FocusInput =>
          ctx.set((visible, text)).run_one(@UiNative.focus(input_ref))
        SelectRange =>
          ctx
          .set((visible, text))
          .run_one(@UiNative.set_selection(input_ref, start=0, end=5))
        ClearInput =>
          ctx.set((visible, text)).run_one(@UiNative.clear_text(input_ref))
        HideInput => ctx.set((false, text))
        Edited(s) => ctx.set((visible, s))
      }
    },
    view=fn(_ctx, state) {
      let (visible, text) = state
      let kids : Array[@Ui.ViewNode[InputCmdMsg, @Ui.NoEnv]] = []
      if visible {
        kids.push(
          @UiNative.text_field(
            value=text,
            on_edit=fn(s) { Edited(s) },
            ref_=input_ref,
            testid="tf",
          ),
        )
        kids.push(
          @UiNative.custom_view(
            "sparkline",
            props=[("points", Str("1,4,2,8"))],
            testid="custom-chart",
          ),
        )
      }
      @UiNative.vstack(kids)
    },
  )

  let root = @UiNativeReconciler.mount_root(host.host_ops(), comp, ())
  let tf_id = host.node_by_testid("tf").unwrap()
  let custom_id = host.node_by_testid("custom-chart").unwrap()

  // Custom view created, received CustomProp, and measured by custom measure_leaf!
  assert_true(custom_events.contains("create"))
  assert_true(custom_events.contains("prop:points=1,4,2,8"))
  assert_eq(host.frame_of(custom_id).unwrap().h, 48.0)

  // Focus -> set_selection -> clear_text -> unmount blurs focused field!
  root.send(FocusInput)
  assert_eq(host.focused_node(), Some(tf_id))
  root.send(SelectRange)
  assert_eq(host.selection_of(tf_id), Some((0, 5)))
  root.send(ClearInput)
  assert_eq(root.model().1, "")
  root.send(HideInput)
  // Blur-on-unmount cleared focused_node and custom view destroy ran!
  assert_eq(host.focused_node(), None)
  assert_true(custom_events.contains("destroy"))
  root.dispose()
}

///|
test "Image and ImageBackground support FilePath, RawBytes, Symbol, ImageFit, corner_radius, and tint" {
  let png_stub : Bytes = b"\x89PNG\r\n\x1a\n"
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "ImageDemo",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_ctx, _) {
      @UiNative.vstack(spacing=8.0, [
        @UiNative.image(
          FilePath("/tmp/photo.png"),
          fit=Cover,
          corner_radius=12.0,
          width=120.0,
          height=80.0,
          testid="img-file",
        ),
        @UiNative.image(
          RawBytes(png_stub),
          fit=Contain,
          width=48.0,
          height=48.0,
          testid="img-bytes",
        ),
        @UiNative.image(
          Symbol("map.fill"),
          fit=Center,
          tint=Teal,
          width=24.0,
          height=24.0,
          testid="img-sym",
        ),
        @UiNative.image_background(
          FilePath("/tmp/hero.jpg"),
          fit=Cover,
          corner_radius=10.0,
          width=200.0,
          height=100.0,
          testid="img-bg",
          [@UiNative.label("Overlay Title", testid="img-bg-label")],
        ),
      ])
    },
  )

  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  let f_id = host.node_by_testid("img-file").unwrap()
  let b_id = host.node_by_testid("img-bytes").unwrap()
  let s_id = host.node_by_testid("img-sym").unwrap()
  let bg_id = host.node_by_testid("img-bg").unwrap()
  assert_eq(host.kind_of(f_id), Some(@UiNative.NativeKind::Image))
  assert_eq(
    host.prop_of(f_id, "image_source"),
    Some(ImageSource(FilePath("/tmp/photo.png"))),
  )
  assert_eq(host.prop_of(f_id, "image_fit"), Some(ImageFit(Cover)))
  assert_eq(host.prop_of(f_id, "corner_radius"), Some(CornerRadius(12.0)))
  assert_eq(
    host.prop_of(b_id, "image_source"),
    Some(ImageSource(RawBytes(png_stub))),
  )
  assert_eq(
    host.prop_of(s_id, "image_source"),
    Some(ImageSource(Symbol("map.fill"))),
  )
  assert_eq(host.prop_of(s_id, "color"), Some(Color(Teal)))
  assert_eq(host.frame_of(bg_id).unwrap().w, 200.0)
  assert_true(host.node_by_testid("img-bg-label") is Some(_))
  root.dispose()
}

///|
#derive(Eq, Debug)
priv enum AppRoute {
  Home
  Detail(String)
}

///|
priv struct RouterModel {
  stack : @UiNative.RouteStack[AppRoute]
  modal_open : Bool
  drag_x : Double
}

///|
priv enum RouterMsg {
  Push(AppRoute)
  Pop
  CloseModal
  SwipeDrag(Double)
  SwipeCancel
}

///|
test "NativeRouter deep links, LIFO BackHandler priority, StackTransition, and StackSwipe" {
  // Prefix boundary safety
  assert_eq(
    @UiNative.path_of(["https://example.com", "myapp://"], "myapp://items/42"),
    Some("/items/42"),
  )
  assert_eq(
    @UiNative.path_of(["https://example.com"], "https://example.community/a"),
    None,
  )

  let routes : @Ui.TypedRoutes[AppRoute] = @Ui.TypedRoutes::make(
    [
      ("home", @Ui.UiRoute::make("/")),
      ("detail", @Ui.UiRoute::make("/items/:id", param_names=["id"])),
    ],
    decode=fn(m) {
      match m.tag() {
        "home" => Some(Home)
        "detail" =>
          match m.param("id") {
            Some(id) => Some(Detail(id))
            None => None
          }
        _ => None
      }
    },
    encode=fn(r) {
      match r {
        Home => @Ui.MatchedRoute::make("home")
        Detail(id) => @Ui.MatchedRoute::make("detail", params=[("id", id)])
      }
    },
  )
  let router = @UiNative.NativeRouter::new(routes, default_route=Home, prefixes=[
    "myapp://", "https://kestrel.app",
  ])
  let dev = @UiNativeTesting.TestDevice::new()

  let comp : @Ui.UiComp[Unit, RouterModel, RouterMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "NavApp",
    init=fn(ctx) {
      ctx.set({ stack: router.initial_stack(), modal_open: false, drag_x: 0.0, })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        Push(r) =>
          ctx.set({ ..m, stack: router.push_route(m.stack, r), drag_x: 0.0, })
        Pop =>
          match router.go_back(m.stack) {
            Some(next) => ctx.set({ ..m, stack: next, drag_x: 0.0, })
            None => ctx.set(m)
          }
        CloseModal => ctx.set({ ..m, modal_open: false, })
        SwipeDrag(dx) => ctx.set({ ..m, drag_x: dx, })
        SwipeCancel => ctx.set({ ..m, drag_x: 0.0, })
      }
    },
    subscriptions=fn(m, _p) {
      let subs : Array[@Ui.SubItem[RouterMsg, @Ui.NoEnv]] = [
        router.deep_link_sub(dev.hub(), fn(r) { Push(r) }),
        router.back_sub(
          dev.hub(),
          can_go_back=m.stack.can_go_back(),
          on_pop=Pop,
        ),
      ]
      if m.modal_open {
        subs.push(
          @UiNative.back_handler_sub(
            dev.hub(),
            fn() { Some(CloseModal) },
            key="modal-back",
          ),
        )
      }
      subs
    },
    view=fn(_ctx, m) {
      let screens : Array[(String, @Ui.ViewNode[RouterMsg, @Ui.NoEnv])] = []
      for entry in m.stack.entries() {
        let title = match entry.route {
          Home => "Home"
          Detail(id) => "Detail:\{id}"
        }
        screens.push(
          ("scr-\{entry.id}", @UiNative.label(title, testid="screen-\{title}")),
        )
      }
      @UiNative.stack(
        screens,
        transition=@UiNative.stack_transition_slide(),
        stack_width=360.0,
        drag_x=m.drag_x,
        swipe_back=@UiNative.StackSwipeConfig::make(),
        on_drag=fn(dx) { SwipeDrag(dx) },
        on_back=Pop,
        on_swipe_cancel=SwipeCancel,
        testid="nav-stack",
      )
    },
  )

  let (_host, root) = @UiNativeTesting.mount_root(comp, ())
  assert_eq(root.model().stack.length(), 1)

  // Deep link pushes Detail("99") onto the stack
  dev.open_deep_link("myapp://items/99")
  root.flush()
  assert_eq(root.model().stack.length(), 2)
  assert_eq(root.model().stack.current().unwrap().route, Detail("99"))

  // Unrecognized prefix is ignored
  dev.open_deep_link("https://other.app/items/7")
  root.flush()
  assert_eq(root.model().stack.length(), 2)

  // Back press pops Detail("99") back to Home (consumed -> true)
  assert_true(dev.press_back())
  root.flush()
  assert_eq(root.model().stack.length(), 1)
  assert_eq(root.model().stack.current().unwrap().route, Home)

  // Back press on root screen is unhandled -> false (allows app exit)
  assert_true(!dev.press_back())

  // StackSwipeConfig commit evaluation
  let swipe_cfg = @UiNative.StackSwipeConfig::make()
  assert_true(
    swipe_cfg.should_commit(
      {
        x0: 20.0,
        y0: 100.0,
        move_x: 220.0,
        move_y: 100.0,
        dx: 200.0,
        dy: 0.0,
        vx: 0.2,
        vy: 0.0,
        active_touches: 0,
      },
      360.0,
    ),
  )
  assert_true(
    !swipe_cfg.should_commit(
      {
        x0: 120.0,
        y0: 100.0,
        move_x: 340.0,
        move_y: 100.0,
        dx: 220.0,
        dy: 0.0,
        vx: 0.5,
        vy: 0.0,
        active_touches: 0,
      },
      360.0,
    ),
  )
  root.dispose()
}

///|
priv enum DevCmdMsg {
  AccChanged(@UiNative.AccessibilityState)
  DirChanged(@UiNative.LayoutDirection)
  RunAllCmds
}

///|
test "Complete DeviceHub, PlatformColor, and host commands (share, vibrate, dismiss_keyboard, status_bar, accessibility)" {
  let dev = @UiNativeTesting.TestDevice::new()
  // PlatformColor resolution across Light and Dark
  let adaptive = @UiNative.PlatformColor::Adaptive(light=Blue, dark=Teal)
  assert_eq(dev.hub().resolve_color(adaptive), Blue)
  dev.set_color_scheme(Dark)
  assert_eq(dev.hub().resolve_color(adaptive), Teal)
  assert_eq(
    @UiNative.resolve_platform_color(Semantic("systemRed"), Light),
    Danger,
  )

  let comp : @Ui.UiComp[Unit, (Bool, Bool), DevCmdMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "DeviceServices",
    init=fn(ctx) { ctx.set((false, false)) },
    update=fn(ctx, msg) {
      let (reduce_m, is_rtl) = ctx.model()
      match msg {
        AccChanged(a) => ctx.set((a.reduce_motion, is_rtl))
        DirChanged(d) => ctx.set((reduce_m, d == Rtl))
        RunAllCmds =>
          ctx
          .set((reduce_m, is_rtl))
          .run([
            @UiNative.dismiss_keyboard(),
            @UiNative.set_status_bar_style(DarkContent),
            @UiNative.share("Trip notes", title="Kestrel"),
            @UiNative.vibrate(style=Generic),
            @UiNative.announce_accessibility("Saved"),
            @UiNative.back_exit(),
          ])
      }
    },
    subscriptions=fn(_m, _p) {
      [
        @UiNative.accessibility_sub(dev.hub(), fn(a) { AccChanged(a) }),
        @UiNative.direction_sub(dev.hub(), fn(d) { DirChanged(d) }),
      ]
    },
    view=fn(_ctx, _) { @UiNative.label("Device") },
  )

  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  dev.set_accessibility(reduce_motion=true, screen_reader=true)
  dev.set_layout_direction(Rtl)
  root.flush()
  assert_eq(root.model(), (true, true))
  assert_true(dev.hub().is_rtl())

  root.send(RunAllCmds)
  assert_eq(host.last_status_bar(), "dark_content")
  assert_true(host.last_shared().contains("Trip notes"))
  assert_eq(host.vibrate_count(), 1)
  assert_eq(host.last_announcement(), "Saved")
  assert_eq(host.back_exit_count(), 1)
  root.dispose()
}

///|
priv struct VListDemoModel {
  keys : Array[String]
  vstate : @UiNative.VirtualListState
  scroll_events : Int32
  last_measured : Array[(Int32, Double)]
}

///|
priv enum VListDemoMsg {
  Scrolled(Double, Double)
  ItemMeasured(Int32, Double)
  ViewportResized(Double)
  JumpTo(@Ui.ScrollTo)
  PrependItems(Array[String])
  AppendItems(Array[String])
}

///|
test "VirtualList backed by @Ui.Virtualizer: dynamic measure, ScrollTo, maintainVisibleContentPosition, follow_end, horizontal, and pinned sticky headers" {
  // 1. Native pixel-rounded landing comparison (2x Retina scale)
  assert_true(@UiNative.native_scroll_landed(100.2, 100.0, scale=2.0))
  assert_true(!@UiNative.native_scroll_landed(100.6, 100.0, scale=2.0))

  // 2. Build a 200-row virtual list with sticky section headers at indices 0, 20, 40...
  let init_keys : Array[String] = []
  let sticky_indices : Array[Int32] = []
  for i in 0..<200 {
    init_keys.push("row-\{i}")
    if i % 20 == 0 {
      sticky_indices.push(i)
    }
  }
  fn make_vprops(keys : Array[String]) -> @Ui.VirtualizerProps {
    @Ui.VirtualizerProps::make(
      count=keys.length(),
      item_size=40.0,
      keys~,
      measure=true,
      overscan=2,
      follow_end=Auto,
      sticky=sticky_indices,
      horizontal=false,
    )
  }

  let comp : @Ui.UiComp[Unit, VListDemoModel, VListDemoMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "VListDemo",
    init=fn(ctx) {
      let vp = make_vprops(init_keys)
      ctx.set({
        keys: init_keys,
        vstate: @UiNative.VirtualListState::init(
          vp,
          viewport_size=240.0,
          scale=2.0,
        ),
        scroll_events: 0,
        last_measured: [],
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      let vp = make_vprops(m.keys)
      match msg {
        Scrolled(x, y) => {
          let (next_vs, evs) = m.vstate.on_scroll(vp, x, y)
          ctx.set({
            ..m,
            vstate: next_vs,
            scroll_events: m.scroll_events + evs.length(),
          })
        }
        ItemMeasured(idx, h) => {
          let (next_vs, _) = m.vstate.on_measure(vp, idx, h)
          let log = m.last_measured.copy()
          log.push((idx, h))
          ctx.set({ ..m, vstate: next_vs, last_measured: log, })
        }
        ViewportResized(vh) =>
          ctx.set({ ..m, vstate: m.vstate.on_viewport_resize(vp, vh), })
        JumpTo(st) => {
          let (next_vs, _) = m.vstate.request_scroll(vp, st)
          ctx.set({ ..m, vstate: next_vs, })
        }
        PrependItems(extra) => {
          let next_keys : Array[String] = []
          for k in extra {
            next_keys.push(k)
          }
          for k in m.keys {
            next_keys.push(k)
          }
          let next_vp = make_vprops(next_keys)
          ctx.set({
            ..m,
            keys: next_keys,
            vstate: m.vstate.sync_props(next_vp),
          })
        }
        AppendItems(extra) => {
          let next_keys = m.keys.copy()
          for k in extra {
            next_keys.push(k)
          }
          let next_vp = make_vprops(next_keys)
          ctx.set({
            ..m,
            keys: next_keys,
            vstate: m.vstate.sync_props(next_vp),
          })
        }
      }
    },
    view=fn(_ctx, m) {
      let vp = make_vprops(m.keys)
      @UiNative.virtual_list_view(
        m.vstate,
        vp,
        on_scroll=fn(x, y) { Scrolled(x, y) },
        on_item_measure=fn(idx, sz) { ItemMeasured(idx, sz) },
        on_viewport_measure=fn(vh) { ViewportResized(vh) },
        height=240.0,
        testid="vlist-scroll",
        render_item=fn(idx) {
          let key = m.keys[idx]
          let is_hdr = idx % 20 == 0
          // Variable height rows (headers 32px, odd rows 56px, even rows 40px)
          let h = if is_hdr { 32.0 } else if idx % 2 == 1 { 56.0 } else { 40.0 }
          @UiNative.vstack(
            height=h,
            surface=if is_hdr { Toolbar } else { Card },
            key~,
            testid="vl-item-\{idx}",
            [@UiNative.label(if is_hdr { "Section \{idx}" } else { key })],
          )
        },
      )
    },
  )

  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=400.0,
    viewport_h=240.0,
    scale=2.0,
  )
  let scroll_id = host.node_by_testid("vlist-scroll").unwrap()
  // Bounded live DOM: 200 items, only visible window + overscan mounted!
  assert_true(host.live_node_count() < 50)
  // Dynamic measurement callback reported real LayoutTree heights back to Virtualizer!
  assert_true(!root.model().last_measured.is_empty())

  // Scroll to y=200.0: sticky header 0 (natural y=0, h=32) pins at y=200.0 and is brought to front!
  host.scroll_to(scroll_id, 0.0, 200.0)
  let hdr0_id = host.node_by_testid("vl-item-0").unwrap()
  let hdr0_frame = host.frame_of(hdr0_id).unwrap()
  assert_eq(hdr0_frame.y, 200.0)
  assert_eq(hdr0_frame.h, 32.0)
  assert_eq(host.front_child_of(scroll_id), Some(hdr0_id))

  // ScrollTo Key("row-50") with Start align jumps cleanly to item 50!
  root.send(JumpTo(@Ui.ScrollTo::make(Key("row-50"), align=Start)))
  assert_true(host.node_by_testid("vl-item-50") is Some(_))
  assert_true(host.scroll_offset_of(scroll_id).1 > 1000.0)

  // maintainVisibleContentPosition: prepending 3 items shifts scroll offset forward by ~120px!
  let before_prepend_y = root.model().vstate.scroll_offset()
  root.send(PrependItems(["pre-1", "pre-2", "pre-3"]))
  assert_true(root.model().vstate.scroll_offset() > before_prepend_y)

  // ScrollTo End + follow_end: appending new items advances scroll offset to the new end!
  root.send(JumpTo(@Ui.ScrollTo::make(End)))
  let end_y_before = root.model().vstate.scroll_offset()
  root.send(AppendItems(["tail-1", "tail-2", "tail-3"]))
  assert_true(root.model().vstate.scroll_offset() > end_y_before)
  root.dispose()

  // 3. Horizontal VirtualList axis check
  let h_props = @Ui.VirtualizerProps::make(
    count=50,
    item_size=100.0,
    horizontal=true,
    overscan=1,
  )
  let h_state0 = @UiNative.VirtualListState::init(h_props, viewport_size=300.0)
  let (h_state1, resolved_x) = h_state0.request_scroll(
    h_props,
    @Ui.ScrollTo::make(Index(25), align=Start),
  )
  assert_eq(resolved_x, Some(2500.0))
  assert_true(h_state1.plan(h_props).items.contains(25))
}

///|
test "Sticky section header smooth push-off when approaching next sticky header in Scroll" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "StickyPushOff",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_ctx, _) {
      @UiNative.scroll(height=200.0, testid="sticky-scroll", [
        @UiNative.with_sticky(
          @UiNative.vstack(height=40.0, testid="hdr-a", [
            @UiNative.label("Section A"),
          ]),
        ),
        @UiNative.vstack(height=160.0, testid="body-a", [
          @UiNative.label("Body A"),
        ]),
        @UiNative.with_sticky(
          @UiNative.vstack(height=40.0, testid="hdr-b", [
            @UiNative.label("Section B"),
          ]),
        ),
        @UiNative.vstack(height=300.0, testid="body-b", [
          @UiNative.label("Body B"),
        ]),
      ])
    },
  )

  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=320.0,
    viewport_h=200.0,
  )
  let scroll_id = host.node_by_testid("sticky-scroll").unwrap()
  let hdr_a = host.node_by_testid("hdr-a").unwrap()
  let hdr_b = host.node_by_testid("hdr-b").unwrap()

  // Initially at y=0: hdr-a at y=0, hdr-b at y=200
  assert_eq(host.frame_of(hdr_a).unwrap().y, 0.0)
  assert_eq(host.frame_of(hdr_b).unwrap().y, 200.0)

  // Scroll to y=100: hdr-a pins flush at y=100
  host.scroll_to(scroll_id, 0.0, 100.0)
  assert_eq(host.frame_of(hdr_a).unwrap().y, 100.0)
  assert_eq(host.front_child_of(scroll_id), Some(hdr_a))

  // Scroll to y=180: hdr-b starts at 200, so hdr-a (height 40) is pushed up to 200 - 40 = 160!
  host.scroll_to(scroll_id, 0.0, 180.0)
  assert_eq(host.frame_of(hdr_a).unwrap().y, 160.0)

  // Scroll to y=250: hdr-b is now pinned at y=250 and brought to front!
  host.scroll_to(scroll_id, 0.0, 250.0)
  assert_eq(host.frame_of(hdr_b).unwrap().y, 250.0)
  assert_eq(host.front_child_of(scroll_id), Some(hdr_b))
  root.dispose()
}
