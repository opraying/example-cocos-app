///|
test "FabricStyle Tailwind layout and visual cascade in UiNativeReconciler" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricCascade",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.box(
        class="p-4 gap-3 bg-blue-500 rounded-lg text-white",
        testid="card",
        [
          @UiNative.label("Hello Fabric", testid="title"),
          @UiNative.box(
            class="h-10 w-24 bg-slate-900 rounded-md",
            testid="badge",
            [],
          ),
        ],
      )
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  guard host.node_by_testid("card") is Some(card_id) else {
    abort("expected card node")
  }
  guard host.visuals_of(card_id) is Some(card_vis) else {
    abort("expected card visuals")
  }
  assert_eq(card_vis.chrome_mode, @FabricStyle.ChromeMode::Styled)
  assert_true(card_vis.view.background.b() > card_vis.view.background.r())
  assert_true(card_vis.view.background.a() == 255)
  match card_vis.view.corner_radii {
    Some(cr) => assert_true(cr.tl > 0.0)
    None => abort("expected rounded-lg corner radii")
  }
  guard host.node_by_testid("title") is Some(title_id) else {
    abort("expected title node")
  }
  guard host.visuals_of(title_id) is Some(title_vis) else {
    abort("expected inherited visuals on child label")
  }
  // Inherited text-white from parent container
  assert_eq(title_vis.text.color.r(), 255)
  assert_eq(title_vis.text.color.g(), 255)
  assert_eq(title_vis.text.color.b(), 255)
  guard host.node_by_testid("badge") is Some(badge_id) else {
    abort("expected badge node")
  }
  match root.frame_of(badge_id) {
    Some(f) => {
      assert_eq(f.w, 96.0)
      assert_eq(f.h, 40.0)
    }
    None => abort("expected badge frame")
  }
  root.dispose()
}

///|
test "FabricStyle DesignSystemSpec switching via DeviceHub and MountedNativeRoot" {
  let hub = @UiNative.DeviceHub::new()
  let design_hub = @UiNative.DesignHub::new()
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricDesign",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.box(class="bg-primary rounded-md p-2", testid="panel", [])
    },
  )
  let host = @UiNativeTesting.MockNativeHost::new()
  let root = @UiNativeReconciler.mount_root(
    host.host_ops(),
    comp,
    (),
    device=hub,
    design_hub~,
  )
  guard host.node_by_testid("panel") is Some(panel_id) else {
    abort("expected panel node")
  }
  let vis_default = host.visuals_of(panel_id).unwrap()
  // Switch to shadcn via DesignHub
  design_hub.set_design_system(@UiNative.shadcn_design_system())
  let vis_shadcn = host.visuals_of(panel_id).unwrap()
  assert_true(vis_shadcn.view.background != vis_default.view.background)
  // Switch to 8bit via MountedNativeRoot -> radius becomes 0.0
  root.set_design_system(@UiNative.eightbit_design_system())
  let vis_8bit = host.visuals_of(panel_id).unwrap()
  match vis_8bit.view.corner_radii {
    Some(cr) => assert_eq(cr.tl, 0.0)
    None => ()
  }
  root.dispose()
}

///|
test "FabricStyle hover restyle, exact reset, and window-inactive dimming" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricStates",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.box(
        class="bg-blue-500 text-white hover:bg-red-500 hover:text-yellow-300 window-inactive:opacity-50",
        testid="interactive",
        [],
      )
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  guard host.node_by_testid("interactive") is Some(id) else {
    abort("expected interactive node")
  }
  assert_true((host.tracked_states_of(id) & @Tailwind.TW_STATE_HOVERED) != 0U)
  let base_vis = host.visuals_of(id).unwrap()
  assert_true(base_vis.view.background.b() > base_vis.view.background.r())
  assert_eq(base_vis.text.color.r(), 255)
  assert_eq(base_vis.text.color.b(), 255)
  // Hover enters
  host.hover(id, true)
  let hover_vis = host.visuals_of(id).unwrap()
  assert_true(hover_vis.view.background.r() > hover_vis.view.background.b())
  assert_true(hover_vis.text.color.r() > 200 && hover_vis.text.color.b() < 150)
  // Hover leaves -> exact reset to base background and text color
  host.hover(id, false)
  let reset_vis = host.visuals_of(id).unwrap()
  assert_eq(reset_vis.view.background, base_vis.view.background)
  assert_eq(reset_vis.text.color, base_vis.text.color)
  // Window becomes inactive -> opacity 0.5
  root.set_window_active(false)
  let inactive_vis = host.visuals_of(id).unwrap()
  assert_true((inactive_vis.view.opacity - 0.5).abs() < 1.0e-6)
  // Window becomes active again -> opacity 1.0
  root.set_window_active(true)
  let active_vis = host.visuals_of(id).unwrap()
  assert_true((active_vis.view.opacity - 1.0).abs() < 1.0e-6)
  root.dispose()
}

///|
test "FabricStyle dual-mode UiNativeSystem button vs UiNative styled button" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricDualChrome",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.vstack([
        @UiKitSystem.button(
          "System Save",
          on_press=(),
          bezel=Glass,
          tint=Accent,
          testid="sys_btn",
        ),
        @UiNative.button(
          "Styled Save",
          on_press=(),
          class="bg-blue-600 rounded-md px-3 py-1 text-white",
          testid="styled_btn",
        ),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  guard host.node_by_testid("sys_btn") is Some(sys_id) else {
    abort("expected sys_btn")
  }
  guard host.node_by_testid("styled_btn") is Some(styled_id) else {
    abort("expected styled_btn")
  }
  let sys_vis = host.visuals_of(sys_id).unwrap()
  match sys_vis.chrome_mode {
    System(spec) =>
      assert_eq(spec.kind, @FabricStyle.SystemWidgetKind::Button(Glass))
    Styled => abort("UiNativeSystem button should always use System chrome")
  }
  // No double bezel: outer view background alpha is cleared for System controls
  assert_eq(sys_vis.view.background.a(), 0)
  assert_true(sys_vis.uses_intrinsic_measure)
  match sys_vis.system {
    Some(_) => ()
    None => abort("expected SystemWidgetVisuals on system button")
  }
  let styled_vis = host.visuals_of(styled_id).unwrap()
  assert_eq(styled_vis.chrome_mode, @FabricStyle.ChromeMode::Styled)
  assert_true(styled_vis.view.background.a() == 255)
  assert_true(!styled_vis.uses_intrinsic_measure)
  assert_true(styled_vis.system is None)
  root.dispose()
}

///|
test "FabricStyle transition-opacity interpolates smoothly across advance_frame_ms" {
  let comp : @Ui.UiComp[Unit, Bool, Bool, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricTransition",
    init=fn(ctx) { ctx.set(false) },
    update=fn(ctx, next) { ctx.set(next) },
    view=fn(_ctx, dimmed) {
      let cls = if dimmed {
        "bg-blue-500 opacity-20 transition-opacity duration-200"
      } else {
        "bg-blue-500 opacity-100 transition-opacity duration-200"
      }
      @UiNative.box(class=cls, testid="fade", [])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  guard host.node_by_testid("fade") is Some(id) else {
    abort("expected fade node")
  }
  assert_true((host.visuals_of(id).unwrap().view.opacity - 1.0).abs() < 1.0e-6)
  // Trigger transition from 1.0 -> 0.2 over 200ms
  root.send(true)
  assert_true(root.has_active_animations())
  // Halfway step (100ms): opacity should be strictly between 0.2 and 1.0
  let running_mid = root.advance_frame_ms(100.0)
  assert_true(running_mid)
  let mid_op = host.visuals_of(id).unwrap().view.opacity
  assert_true(mid_op > 0.2 && mid_op < 1.0)
  // Complete transition (+150ms)
  let running_end = root.advance_frame_ms(150.0)
  assert_true(!running_end)
  let end_op = host.visuals_of(id).unwrap().view.opacity
  assert_true((end_op - 0.2).abs() < 1.0e-6)
  root.dispose()
}

///|
test "auto_flush=false coalesces signal writes and keep_alive preserves physical node" {
  let graph = @Reactive.Graph::new()
  let sig_cls = graph.signal("bg-blue-500")
  let pending : Array[() -> Unit] = []
  let host = @UiNativeTesting.MockNativeHost::new()
  let comp : @Ui.UiComp[Unit, Bool, Bool, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricCoalesceKeepAlive",
    init=fn(ctx) { ctx.set(true) },
    update=fn(ctx, show) { ctx.set(show) },
    view=fn(_ctx, show) {
      let children : Array[@Ui.ViewNode[Bool, @Ui.NoEnv]] = []
      if show {
        children.push(
          @UiNative.with_keep_alive(
            @UiNative.bind_class(@UiNative.box(key="kept", testid="kept", []), fn() {
              sig_cls.get()
            }),
          ),
        )
      }
      @UiNative.vstack(children)
    },
  )
  let root = @UiNativeReconciler.mount_root(
    host.host_ops_with(schedule_flush=fn(cb) { pending.push(cb) }),
    comp,
    (),
    graph~,
    auto_flush=false,
  )
  guard host.node_by_testid("kept") is Some(first_id) else {
    abort("expected kept node")
  }
  let patches_before = host.visual_patch_count()
  // Multiple signal writes coalesce into a single scheduled flush
  ignore(sig_cls.set("bg-red-500"))
  ignore(sig_cls.set("bg-green-500"))
  assert_eq(pending.length(), 1)
  assert_eq(host.visual_patch_count(), patches_before)
  // Drain scheduled flush -> single visual update to bg-green-500
  let cb = pending.pop().unwrap()
  cb()
  assert_eq(host.visual_patch_count(), patches_before + 1)
  let green_vis = host.visuals_of(first_id).unwrap()
  assert_true(green_vis.view.background.g() > green_vis.view.background.r())
  // Hide and re-show keep_alive node -> physical node ID is preserved!
  root.send(false)
  for f in pending {
    f()
  }
  pending.clear()
  root.send(true)
  for f in pending {
    f()
  }
  pending.clear()
  guard host.node_by_testid("kept") is Some(second_id) else {
    abort("expected kept node after remount")
  }
  assert_eq(first_id, second_id)
  root.dispose()
}

///|
test "FabricStyle focus, focus-visible, and focus-within restyle dynamically and reset cleanly" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricFocusStates",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.box(
        class="bg-slate-100 focus-within:bg-amber-100 p-2",
        testid="group",
        [
          @UiNative.text_field(
            value="",
            on_edit=fn(_) { () },
            class="bg-white border border-slate-300 focus:border-blue-500 focus-visible:bg-blue-50",
            testid="input_a",
          ),
          @UiNative.text_field(
            value="",
            on_edit=fn(_) { () },
            class="bg-white focus:bg-green-500",
            testid="input_b",
          ),
        ],
      )
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  guard host.node_by_testid("group") is Some(group_id) else {
    abort("expected group node")
  }
  guard host.node_by_testid("input_a") is Some(a_id) else {
    abort("expected input_a node")
  }
  guard host.node_by_testid("input_b") is Some(b_id) else {
    abort("expected input_b node")
  }
  // Tracked states include focus / focus-visible / focus-within
  assert_true(
    (host.tracked_states_of(a_id) & @Tailwind.TW_STATE_FOCUSED) != 0U &&
    (host.tracked_states_of(a_id) & @Tailwind.TW_STATE_FOCUS_VISIBLE) != 0U,
  )
  assert_true(
    (host.tracked_states_of(group_id) & @Tailwind.TW_STATE_FOCUS_WITHIN) != 0U,
  )
  let base_group = host.visuals_of(group_id).unwrap()
  let base_a = host.visuals_of(a_id).unwrap()
  let base_b = host.visuals_of(b_id).unwrap()

  // Focus input_a -> focus:, focus-visible:, and ancestor focus-within: activate
  host.focus(a_id, true)
  let focused_a = host.visuals_of(a_id).unwrap()
  let focused_group = host.visuals_of(group_id).unwrap()
  assert_true(focused_a.view.background != base_a.view.background)
  assert_true(focused_a.view.border_sides != base_a.view.border_sides)
  assert_true(focused_group.view.background != base_group.view.background)

  // Move focus to input_b -> input_a resets cleanly, input_b activates focus:bg-green-500
  host.focus(b_id, true)
  let reset_a = host.visuals_of(a_id).unwrap()
  let focused_b = host.visuals_of(b_id).unwrap()
  assert_eq(reset_a.view.background, base_a.view.background)
  assert_eq(reset_a.view.border_sides, base_a.view.border_sides)
  assert_true(focused_b.view.background.g() > focused_b.view.background.r())
  // Group still has focus-within because input_b is inside it
  assert_true(
    host.visuals_of(group_id).unwrap().view.background !=
    base_group.view.background,
  )

  // Blur input_b -> both input_b and group reset cleanly
  host.focus(b_id, false)
  assert_eq(
    host.visuals_of(b_id).unwrap().view.background,
    base_b.view.background,
  )
  assert_eq(
    host.visuals_of(group_id).unwrap().view.background,
    base_group.view.background,
  )
  root.dispose()
}

///|
test "FabricStyle programmatic native_focus and native_blur host effects update focus visuals" {
  let field_ref : @Ui.ElemRef[Unit] = @Ui.elem_ref("prog_input")
  let comp : @Ui.UiComp[Unit, Unit, Bool, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricProgrammaticFocus",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, want_focus) {
      if want_focus {
        ctx.run_one(@UiNative.focus(field_ref))
      } else {
        ctx.run_one(@UiNative.blur(field_ref))
      }
    },
    view=fn(_ctx, _m) {
      @UiNative.text_field(
        value="",
        on_edit=fn(_) { false },
        ref_=field_ref,
        class="bg-white focus:bg-blue-500 focus-visible:opacity-75",
        testid="prog",
      )
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  guard host.node_by_testid("prog") is Some(id) else {
    abort("expected prog node")
  }
  let base_vis = host.visuals_of(id).unwrap()
  assert_true((base_vis.view.opacity - 1.0).abs() < 1.0e-6)
  // Programmatic focus via @UiNative.focus(ref)
  root.send(true)
  let foc_vis = host.visuals_of(id).unwrap()
  assert_true(foc_vis.view.background.b() > foc_vis.view.background.r())
  assert_true((foc_vis.view.opacity - 0.75).abs() < 1.0e-6)
  // Programmatic blur via @UiNative.blur(ref)
  root.send(false)
  let blur_vis = host.visuals_of(id).unwrap()
  assert_eq(blur_vis.view.background, base_vis.view.background)
  assert_true((blur_vis.view.opacity - 1.0).abs() < 1.0e-6)
  root.dispose()
}

///|
test "UI-P0-1: variable dt_ms frame pacing handles 120Hz ProMotion, clamping, and burst reset" {
  let scheduled : Array[(Double) -> Unit] = []
  let av = @UiNative.AnimValue::new(0.0)
  let host = @UiNativeTesting.MockNativeHost::new()
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "VariableDtAnim",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.bind_anim_style(@UiNative.box(testid="dt-box", []), translate_x=fn() {
        av.get()
      })
    },
  )
  let root = @UiNativeReconciler.mount_root(
    host.host_ops_with(schedule_frame=fn(cb) { scheduled.push(cb) }),
    comp,
    (),
  )
  assert_eq(scheduled.length(), 0)

  // Start linear 0.0 -> 200.0 over 200ms (1.0 unit per ms)
  av.timing(200.0, duration_ms=200.0, easing=Linear)
  assert_eq(scheduled.length(), 1)

  // Frame 1 (t = 1000.0ms): first frame uses default 16.6666667ms
  let cb1 = scheduled.pop().unwrap()
  cb1(1000.0)
  let v1 = av.get()
  assert_true((v1 - 16.6666667).abs() < 1.0e-3)
  assert_eq(scheduled.length(), 1)

  // Frame 2 (t = 1008.3333ms): 120Hz ProMotion step (~8.3333ms, NOT doubled to 16.67ms!)
  let cb2 = scheduled.pop().unwrap()
  cb2(1008.3333)
  let v2 = av.get()
  assert_true((v2 - v1 - 8.3333).abs() < 1.0e-3)
  assert_eq(scheduled.length(), 1)

  // Frame 3 (t = 1008.5ms): sub-ms jitter (0.1667ms) clamped to 1.0ms
  let cb3 = scheduled.pop().unwrap()
  cb3(1008.5)
  let v3 = av.get()
  assert_true((v3 - v2 - 1.0).abs() < 1.0e-3)
  assert_eq(scheduled.length(), 1)

  // Frame 4 (t = 1500.0ms): huge 491.5ms hitch clamped to 50.0ms
  let cb4 = scheduled.pop().unwrap()
  cb4(1500.0)
  let v4 = av.get()
  assert_true((v4 - v3 - 50.0).abs() < 1.0e-3)
  assert_eq(scheduled.length(), 1)

  // Finish burst 1 at +50ms steps
  let mut t = 1500.0
  while !scheduled.is_empty() {
    t = t + 50.0
    let cb = scheduled.pop().unwrap()
    cb(t)
  }
  assert_true((av.get() - 200.0).abs() < 1.0e-3)
  assert_false(root.has_active_animations())

  // Burst 2 starts much later (t = 5000.0ms): prev_frame_ts must have reset to None
  // so first frame uses 16.6666667ms, NOT clamped 50.0ms!
  av.timing(0.0, duration_ms=200.0, easing=Linear)
  assert_eq(scheduled.length(), 1)
  let cb_b2 = scheduled.pop().unwrap()
  cb_b2(5000.0)
  assert_true((200.0 - av.get() - 16.6666667).abs() < 1.0e-3)
  av.stop()
  root.dispose()
}

///|
test "FabricStyle safe-area padding utilities (p-safe/pt-safe/pb-safe/px-safe/ps-safe/pe-safe) sync via DeviceHub and MountedNativeRoot" {
  let init_safe = @UiNative.Insets::make(
    top=59.0,
    right=0.0,
    bottom=34.0,
    left=0.0,
  )
  let hub = @UiNative.DeviceHub::new(initial={
    ..@UiNative.DeviceState::default(),
    safe_area: init_safe,
  })
  let observed_safe : Array[@UiNative.Insets] = []
  let comp : @Ui.UiComp[Unit, Unit, @UiNative.Insets, @Ui.NoEnv] = @Ui.UiComp::make(
    "FabricSafeArea",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, ins) {
      observed_safe.push(ins)
      ctx.set(())
    },
    subscriptions=fn(_m, _p) { [@UiNative.safe_area_sub(hub, fn(ins) { ins })] },
    view=fn(_ctx, _m) {
      @UiNative.vstack(class="items-start", [
        @UiNative.box(class="px-4 py-3 pt-safe", testid="sa-hdr", [
          @UiNative.box(class="h-6 w-20", testid="sa-hdr-child", []),
        ]),
        @UiNative.box(class="p-2 p-safe", testid="sa-all", [
          @UiNative.box(class="h-6 w-20", testid="sa-all-child", []),
        ]),
        @UiNative.box(class="ps-safe", testid="sa-start", [
          @UiNative.box(class="h-6 w-20", testid="sa-start-child", []),
        ]),
        @UiNative.box(class="pe-safe", testid="sa-end", [
          @UiNative.box(class="h-6 w-20", testid="sa-end-child", []),
        ]),
      ])
    },
  )
  let host = @UiNativeTesting.MockNativeHost::new()
  let root = @UiNativeReconciler.mount_root(
    host.host_ops(),
    comp,
    (),
    device=hub,
  )
  let hdr_id = host.node_by_testid("sa-hdr").unwrap()
  let hdr_child_id = host.node_by_testid("sa-hdr-child").unwrap()
  let all_id = host.node_by_testid("sa-all").unwrap()
  let all_child_id = host.node_by_testid("sa-all-child").unwrap()
  let start_id = host.node_by_testid("sa-start").unwrap()
  let start_child_id = host.node_by_testid("sa-start-child").unwrap()
  let end_id = host.node_by_testid("sa-end").unwrap()
  let end_child_id = host.node_by_testid("sa-end-child").unwrap()

  // Initial portrait safe area (top=59, bottom=34)
  let hdr_f0 = root.frame_of(hdr_id).unwrap()
  let hdr_c0 = root.frame_of(hdr_child_id).unwrap()
  assert_eq(hdr_c0.x, 16.0)
  assert_eq(hdr_c0.y, 71.0)
  assert_eq(hdr_f0.h, 107.0)
  let all_f0 = root.frame_of(all_id).unwrap()
  let all_c0 = root.frame_of(all_child_id).unwrap()
  assert_eq(all_c0.x, 8.0)
  assert_eq(all_c0.y, 67.0)
  assert_eq(all_f0.h, 133.0)

  // Rotate to landscape Dynamic Island on left (top=0, right=12, bottom=21, left=59)
  let landscape = @UiNative.Insets::make(
    top=0.0,
    right=12.0,
    bottom=21.0,
    left=59.0,
  )
  hub.set_safe_area(landscape)
  assert_eq(observed_safe.length(), 1)
  assert_eq(observed_safe[0], landscape)
  let hdr_c1 = root.frame_of(hdr_child_id).unwrap()
  assert_eq(hdr_c1.y, 12.0)
  let all_c1 = root.frame_of(all_child_id).unwrap()
  assert_eq(all_c1.x, 67.0)
  assert_eq(all_c1.y, 8.0)
  assert_eq(root.frame_of(start_id).unwrap().w, 139.0)
  assert_eq(root.frame_of(start_child_id).unwrap().x, 59.0)
  assert_eq(root.frame_of(end_id).unwrap().w, 92.0)
  assert_eq(root.frame_of(end_child_id).unwrap().x, 0.0)

  // Switch to RTL: ps-safe moves to right (12pt), pe-safe moves to left (59pt)
  hub.set_layout_direction(Rtl)
  assert_eq(root.frame_of(start_id).unwrap().w, 92.0)
  assert_eq(root.frame_of(end_id).unwrap().w, 139.0)

  // Direct MountedNativeRoot::set_safe_area override (negative values clamped to 0)
  root.set_safe_area(
    @UiNative.Insets::make(top=24.0, right=-5.0, bottom=10.0, left=0.0),
  )
  assert_eq(root.frame_of(hdr_child_id).unwrap().y, 36.0)
  assert_eq(root.frame_of(all_child_id).unwrap().x, 8.0)
  assert_eq(root.frame_of(all_child_id).unwrap().y, 32.0)

  root.dispose()
}

///|
test "bind_theme: reactive design system and dark mode sync to UiHostSession (no ambient theme)" {
  let design_sig = @Reactive.Signal::new(@UiKitSkinBuiltin.cartridge().design())
  let dark_sig = @Reactive.Signal::new(true)
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "BoundThemeSync",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.box(class="bg-canvas p-4", testid="canvas", [
        @UiNative.box(
          class="bg-primary rounded-(--radius-card) p-2",
          testid="primary",
          [],
        ),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  root.bind_theme(design=fn() { design_sig.get() }, dark=fn() { dark_sig.get() })
  let canvas_id = host.node_by_testid("canvas").unwrap()
  let primary_id = host.node_by_testid("primary").unwrap()
  // Cartridge dark surface (#0E1A2B) and signal red accent (#E60012)
  let vis_canvas_dark = host.visuals_of(canvas_id).unwrap()
  let vis_primary_dark = host.visuals_of(primary_id).unwrap()
  assert_true(
    vis_canvas_dark.view.background.b() > vis_canvas_dark.view.background.r(),
  )
  assert_true(vis_canvas_dark.view.background.r() < 40)
  assert_true(vis_primary_dark.view.background.r() > 200)
  // Simulate app_runner OS initial light-mode reset AND viewDidChangeEffectiveAppearance(false):
  // repeated identical host false notifications must NOT clobber the bound dark mode
  root.set_dark_mode(false)
  root.set_dark_mode(false)
  let vis_canvas_after_repeat = host.visuals_of(canvas_id).unwrap()
  assert_eq(
    vis_canvas_after_repeat.view.background,
    vis_canvas_dark.view.background,
  )
  // An actual OS transition (false -> true -> false) updates the live appearance
  root.set_dark_mode(true)
  root.set_dark_mode(false)
  let vis_canvas_light = host.visuals_of(canvas_id).unwrap()
  assert_true(vis_canvas_light.view.background.r() > 230)
  assert_true(
    vis_canvas_light.view.background != vis_canvas_dark.view.background,
  )
  // Runtime signal updates immediately re-style the live UiHostSession
  ignore(design_sig.set(@UiKitSkinBuiltin.tokyo90s().design()))
  ignore(dark_sig.set(false))
  let vis_tokyo_light = host.visuals_of(primary_id).unwrap()
  assert_true(
    vis_tokyo_light.view.background != vis_primary_dark.view.background,
  )
  root.dispose()
  // After dispose the binding is released: further changes are ignored.
  ignore(design_sig.set(@UiKitSkinBuiltin.cartridge().design()))
}
