///|
/// Wave 3.2 regression tests (`B-P1-NATIVE-01`, `B-P1-NATIVE-02`):
/// 1. Zero-string-boxing typed numeric `AnimValue` bindings (`bind_opacity`,
///    `bind_translate_x`, `bind_translate_y`, `bind_scale`, `bind_anim_style`,
///    `bind_num_value`, `dyn_progress`).
/// 2. `VirtualList` `sync_props` persistence across pure `view` renders,
///    `FocusedItem`/`BlurredItems` cell retention, and `ScrollEnded` from
///    `HostEvent::Custom("scroll_end", [])`.
/// 3. `UiNativeReconciler` `role` and `aria-*` attribute forwarding.
/// 4. `keyboard_avoiding_view` `on_layout` frame-relative overlap and `Height`
///    mode container shrinking with zero dummy spacer.

///|
test "B-P1-NATIVE-01: bind_opacity/translate/scale/anim_style avoid Double->String boxing and drive direct props" {
  let g = @Reactive.Graph::new()
  let av = @UiNative.AnimValue::new(0.5, graph=g)

  // 1. Inspect VNode dyn_attrs: numeric animation channels must NOT box Double to String!
  let sample_vn : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiNative.box(
      class="w-40 h-20 bg-white",
      [],
    )
    |> @UiNative.bind_opacity(fn() { av.get() })
    |> @UiNative.bind_translate_x(fn() { av.get() * 100.0 })
    |> @UiNative.bind_translate_y(fn() { av.get() * -40.0 })
    |> @UiNative.bind_scale(fn() { 0.8 + av.get() * 0.4 })
  match sample_vn.to_vnode() {
    Element(dyn_attrs~, ..) => {
      assert_eq(dyn_attrs.length(), 5)
      let mut saw_opacity = false
      let mut saw_tx = false
      let mut saw_ty = false
      let mut saw_sx = false
      let mut saw_sy = false
      for pair in dyn_attrs {
        // Must use zero-boxing `ui_num:` prefix and return empty static string literal
        assert_true(pair.0.has_prefix(@UiNative.DYN_NUM_ATTR_PREFIX))
        assert_eq((pair.1)(), "")
        let val = @UiNative.eval_dyn_num(pair.1)
        match pair.0 {
          "ui_num:opacity" => {
            assert_eq(val, 0.5)
            saw_opacity = true
          }
          "ui_num:translate_x" => {
            assert_eq(val, 50.0)
            saw_tx = true
          }
          "ui_num:translate_y" => {
            assert_eq(val, -20.0)
            saw_ty = true
          }
          "ui_num:scale_x" => {
            assert_eq(val, 1.0)
            saw_sx = true
          }
          "ui_num:scale_y" => {
            assert_eq(val, 1.0)
            saw_sy = true
          }
          other => fail("unexpected dyn_attr key: \{other}")
        }
      }
      assert_true(saw_opacity && saw_tx && saw_ty && saw_sx && saw_sy)
      // Fallback safety: hand-written string-returning thunk must not read stale channel
      assert_eq(
        @UiNative.eval_dyn_num(@UiNative.make_dyn_num_thunk(fn() { 0.99 })),
        0.99,
      )
      assert_true(
        (@UiNative.eval_dyn_num(fn() { "0.42" }) - 0.42).abs() < 1.0e-9,
      )
    }
    _ => fail("expected Element VNode")
  }

  // 2. Mount animated box with Tailwind opacity-50 translate-x-4 and advance 10 frames
  let host = @UiNativeTesting.MockNativeHost::new(
    viewport_w=640.0,
    viewport_h=480.0,
  )
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "TypedAnimTest",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _m) { ctx.set(()) },
    view=fn(_ctx, _m) {
      let card = @UiNative.bind_anim_style(
        @UiNative.box(
          class="w-40 h-16 bg-blue-500 opacity-50 translate-x-4",
          testid="anim-card",
          [],
        ),
        opacity=fn() { av.get() },
        translate_x=fn() { av.get() * 100.0 },
        translate_y=fn() { av.get() * 20.0 },
        scale=fn() { 1.0 + av.get() },
      )
      @UiNative.vstack([card])
    },
  )
  let root = @UiNativeReconciler.mount_root(host.host_ops(), comp, (), graph=g)
  let card_id = host.node_by_testid("anim-card").unwrap()

  host.reset_counters()
  let lp_before = root.layout_pass_count()
  let vp_before = host.visual_patch_count()
  av.timing(0.25, duration_ms=160.0, easing=Linear)
  for _ in 0..<10 {
    ignore(root.advance_frame_ms(16.0))
  }
  assert_eq(root.layout_pass_count(), lp_before)
  assert_eq(host.visual_patch_count(), vp_before)
  assert_true((host.opacity_of(card_id) - 0.25).abs() < 1.0e-6)
  let (tx, ty, sx, sy) = host.transform_of(card_id)
  assert_true((tx - 25.0).abs() < 1.0e-6)
  assert_true((ty - 5.0).abs() < 1.0e-6)
  assert_true((sx - 1.25).abs() < 1.0e-6)
  assert_true((sy - 1.25).abs() < 1.0e-6)
  // Visuals mirror animated overrides over Tailwind opacity-50/translate-x-4
  let vis = host.visuals_of(card_id).unwrap()
  assert_true((vis.view.opacity - 0.25).abs() < 1.0e-6)
  assert_true((vis.view.transform.tx - 25.0).abs() < 1.0e-6)

  root.dispose()
}

///|
test "B-P1-NATIVE-02: VirtualList persists sync_props, retains focused cells, and handles ScrollEnded" {
  let shared_vl : @Ui.UiEmitComp[
    @UiNative.VirtualListProps[@Ui.NoEnv],
    @UiNative.VirtualListState,
    @UiNative.VirtualListMsg,
    @Ui.ScrolledEvent,
    @Ui.NoEnv,
  ] = @UiNative.virtual_list_component()

  // 1. Mount virtual_list_component inside a wrapper to verify focus retention and ScrollEnded
  let vl_focus_parent : @Ui.UiComp[
    Unit,
    Array[@Ui.ScrolledEvent],
    @Ui.ScrolledEvent,
    @Ui.NoEnv,
  ] = @Ui.UiComp::make(
    "VlFocusScrollEndParent",
    init=fn(ctx) { ctx.set([]) },
    update=fn(ctx, ev) {
      let next = ctx.model().copy()
      next.push(ev)
      ctx.set(next)
    },
    view=fn(ctx, _evs) {
      let vp_50 = @Ui.VirtualizerProps::make(
        count=50,
        item_size=40.0,
        follow_end=Auto,
      )
      ctx.child_on(
        shared_vl,
        @UiNative.VirtualListProps::make(
          vp_50,
          render_item=fn(idx) {
            let uncontrolled_tf : @Ui.ViewNode[
              @UiNative.VirtualListMsg,
              @Ui.NoEnv,
            ] = @Ui.ViewBuilder::make("ui:text_field")
              .attr("data-testid", "uncontrolled-input-\{idx}")
              .to_node()
            @UiNative.hstack(key="row-\{idx}", testid="row-\{idx}", [
              @UiNative.text_field(
                value="Item \{idx}",
                on_edit=fn(_) { @UiNative.VirtualListMsg::ScrollEnded },
                testid="input-\{idx}",
              ),
              uncontrolled_tf,
            ])
          },
          initial_viewport=200.0,
          height=200.0,
          testid="vl-direct",
        ),
        on_emit=fn(ev) { Some(ev) },
        key="vl-focus",
      )
    },
  )
  let (host1, root1) = @UiNativeTesting.mount_root(
    vl_focus_parent,
    (),
    viewport_w=400.0,
    viewport_h=200.0,
  )
  let scroll_id = host1.node_by_testid("vl-direct").unwrap()

  // Focus input inside row 0 -> bubbles focusin to row 0 -> pins FocusedItem(0)
  let input0 = host1.node_by_testid("input-0").unwrap()
  host1.focus(input0, true)

  // Scroll all the way to bottom (y = 1800): row 0 MUST stay mounted while focused!
  host1.scroll_to(scroll_id, 0.0, 1800.0)
  let evs_during = root1.model()
  assert_true(!evs_during.is_empty())
  assert_true(evs_during[evs_during.length() - 1].scrolling)
  assert_true(host1.node_by_testid("row-0") is Some(_))
  assert_true(host1.node_by_testid("input-0") is Some(_))

  // HostAppKit emits Custom("scroll_end", []) -> ScrollEnded clears scrolling!
  root1.session().emit_node_event(scroll_id, Custom("scroll_end", []))
  let evs_after_end = root1.model()
  assert_false(evs_after_end[evs_after_end.length() - 1].scrolling)

  // Blur input-0 -> releases focus retention so row 0 unmounts while scrolled at y = 1800
  host1.focus(input0, false)
  assert_true(host1.node_by_testid("row-0") is None)

  // Uncontrolled, event-less TextField inside row 1 must also attach host listener on create
  // and bubble focusin/focusout to pin and unpin its row
  host1.scroll_to(scroll_id, 0.0, 0.0)
  let uncontrolled1 = host1.node_by_testid("uncontrolled-input-1").unwrap()
  host1.focus(uncontrolled1, true)
  host1.scroll_to(scroll_id, 0.0, 1800.0)
  assert_true(host1.node_by_testid("row-1") is Some(_))
  assert_true(host1.node_by_testid("uncontrolled-input-1") is Some(_))
  host1.focus(uncontrolled1, false)
  assert_true(host1.node_by_testid("row-1") is None)
  root1.dispose()

  // 2. Parent growing count 50 -> 60 -> 70 -> 70 -> 65 with NO scroll echo (AppKit applying=true)
  let parent_comp : @Ui.UiComp[Unit, (Int32, Int32), (Int32, Int32), @Ui.NoEnv] = @Ui.UiComp::make(
    "VlGrowParent",
    init=fn(ctx) { ctx.set((50, 0)) },
    update=fn(ctx, next) { ctx.set(next) },
    view=fn(ctx, st) {
      let (cnt, _rev) = st
      let vp = @Ui.VirtualizerProps::make(
        count=cnt,
        item_size=40.0,
        measure=false,
        follow_end=Auto,
      )
      ctx.child_on(
        shared_vl,
        @UiNative.VirtualListProps::make(
          vp,
          render_item=fn(idx) {
            @UiNative.label("Row \{idx}", key="r-\{idx}", testid="r-\{idx}")
          },
          initial_viewport=200.0,
          height=200.0,
          testid="vl-grow",
        ),
        on_emit=fn(_ev) { None },
        key="vl",
      )
    },
  )
  let (host2, root2) = @UiNativeTesting.mount_root(
    parent_comp,
    (),
    viewport_w=400.0,
    viewport_h=200.0,
  )
  let grow_scroll_id = host2.node_by_testid("vl-grow").unwrap()
  host2.scroll_to(grow_scroll_id, 0.0, 1800.0)

  // Grow 50 -> 60 (new bottom = 2200)
  root2.send((60, 1))
  assert_eq(host2.scroll_offset_of(grow_scroll_id), (0.0, 2200.0))

  // Grow 60 -> 70 without scroll echo (new bottom = 2600)
  root2.send((70, 2))
  assert_eq(host2.scroll_offset_of(grow_scroll_id), (0.0, 2600.0))

  // Unrelated re-render with same count=70 must NOT re-write or snap back scroll_offset_y
  host2.reset_counters()
  root2.send((70, 3))
  assert_eq(host2.set_prop_count(), 0)
  assert_eq(host2.scroll_offset_of(grow_scroll_id), (0.0, 2600.0))

  // Shrink 70 -> 65 must NOT falsely treat 65 as growth over stale 50
  root2.send((65, 4))
  assert_eq(host2.scroll_offset_of(grow_scroll_id), (0.0, 2600.0))
  root2.dispose()
}

///|
test "B-P1-NATIVE-02: UiNativeReconciler forwards role and aria-* attributes to host props" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "RoleForwardTest",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _m) { ctx.set(()) },
    view=fn(_ctx, _m) {
      let role_box : @Ui.ViewNode[Unit, @Ui.NoEnv] = @Ui.ViewBuilder::make(
          "ui:box",
        )
        .attr("role", "button")
        .attr("aria-label", "Submit Form")
        .attr("aria-checked", "true")
        .attr("aria-selected", "false")
        .attr("data-testid", "a11y-box")
        .attr("data-state", "open")
        .to_node()
      let tf : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiNative.text_field(
        value="hi",
        on_edit=fn(_) { () },
        testid="a11y-tf",
      )
      let sf : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiNative.search_field(
        value="",
        on_edit=fn(_) { () },
        testid="a11y-sf",
      )
      let sec : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitSystem.secure_field(
        value="secret",
        testid="a11y-sec",
      )
      @UiNative.vstack([role_box, tf, sf, sec])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let box_id = host.node_by_testid("a11y-box").unwrap()
  let tf_id = host.node_by_testid("a11y-tf").unwrap()
  let sf_id = host.node_by_testid("a11y-sf").unwrap()
  let sec_id = host.node_by_testid("a11y-sec").unwrap()

  assert_eq(
    host.prop_of(box_id, "custom:role"),
    Some(@UiNativeReconciler.NativeProp::CustomProp("role", Str("button"))),
  )
  assert_eq(
    host.prop_of(box_id, "custom:aria_label"),
    Some(
      @UiNativeReconciler.NativeProp::CustomProp(
        "aria_label",
        Str("Submit Form"),
      ),
    ),
  )
  assert_eq(
    host.prop_of(box_id, "custom:aria_checked"),
    Some(
      @UiNativeReconciler.NativeProp::CustomProp("aria_checked", Str("true")),
    ),
  )
  assert_eq(
    host.prop_of(box_id, "custom:aria_selected"),
    Some(
      @UiNativeReconciler.NativeProp::CustomProp("aria_selected", Str("false")),
    ),
  )
  // Wave 2 forwards `data_state` to hosts so CSS-Native / SSR `[data-state="open"]` selectors match.
  assert_eq(
    host.prop_of(box_id, "custom:data_state"),
    Some(@UiNativeReconciler.NativeProp::CustomProp("data_state", Str("open"))),
  )
  assert_eq(
    host.prop_of(tf_id, "custom:role"),
    Some(@UiNativeReconciler.NativeProp::CustomProp("role", Str("textbox"))),
  )
  assert_eq(
    host.prop_of(sf_id, "custom:role"),
    Some(@UiNativeReconciler.NativeProp::CustomProp("role", Str("searchbox"))),
  )
  assert_eq(
    host.prop_of(sec_id, "custom:role"),
    Some(@UiNativeReconciler.NativeProp::CustomProp("role", Str("textbox"))),
  )

  root.dispose()
}

///|
priv struct KbModel {
  kb_visible : Bool
  kb_height : Double
  frame : @UiNative.KeyboardAvoidingFrame?
}

///|
priv enum KbMsg {
  SetKb(Bool, Double)
  Measured(Double, Double, Double, Double)
}

///|
test "B-P1-NATIVE-02: keyboard_avoiding_view computes frame-relative overlap via on_layout and shrinks Height without spacer" {
  // 1. Pure overlap math checks
  let kb250 : @UiNative.KeyboardState = {
    visible: true,
    height: 250.0,
    animation_duration_ms: 200.0,
  }
  // Card at y=100, h=400 (bottom=500) in 800px viewport: keyboard top=550 -> 0 overlap!
  assert_eq(
    @UiNative.keyboard_avoiding_overlap(
      keyboard=kb250,
      viewport_height=800.0,
      frame_y=100.0,
      frame_height=400.0,
    ),
    0.0,
  )
  // Card at y=100, h=550 (bottom=650) in 800px viewport: keyboard top=550 -> 100px overlap!
  assert_eq(
    @UiNative.keyboard_avoiding_overlap(
      keyboard=kb250,
      viewport_height=800.0,
      frame_y=100.0,
      frame_height=550.0,
    ),
    100.0,
  )

  // 2. Live mounted Height-mode test using real on_layout capture
  let comp : @Ui.UiComp[Unit, KbModel, KbMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "KbAvoidHeightTest",
    init=fn(ctx) {
      ctx.set({ kb_visible: false, kb_height: 0.0, frame: None, })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        SetKb(vis, h) => ctx.set({ ..m, kb_visible: vis, kb_height: h, })
        Measured(x, y, w, h) => {
          let next_frame = @UiNative.KeyboardAvoidingFrame::from_layout(
            m.frame,
            x,
            y,
            w,
            h,
            keyboard_visible=m.kb_visible,
          )
          if m.frame == Some(next_frame) {
            ctx.set(m)
          } else {
            ctx.set({ ..m, frame: Some(next_frame), })
          }
        }
      }
    },
    view=fn(_ctx, m) {
      let header = @UiNative.vstack(height=100.0, testid="kb-header", [])
      let body = @UiNative.keyboard_avoiding_view(
        keyboard={
          visible: m.kb_visible,
          height: m.kb_height,
          animation_duration_ms: 200.0,
        },
        behavior=Height,
        viewport_height=800.0,
        frame?=m.frame,
        on_frame_layout=fn(x, y, w, h) { Measured(x, y, w, h) },
        grow=false,
        testid="kb-box",
        [@UiNative.vstack(height=400.0, testid="kb-child", [])],
      )
      @UiNative.vstack([header, body])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(
    comp,
    (),
    viewport_w=400.0,
    viewport_h=800.0,
  )
  let kb_id = host.node_by_testid("kb-box").unwrap()
  // Initial on_layout captured y=100, h=400
  let init_frame = host.frame_of(kb_id).unwrap()
  assert_eq(init_frame.y, 100.0)
  assert_eq(init_frame.h, 400.0)
  assert_eq(host.children_of(kb_id).length(), 1)

  // Keyboard opens at height=250 (top=550 > bottom=500): 0 overlap -> stays 400px!
  root.send(SetKb(true, 250.0))
  assert_eq(host.frame_of(kb_id).unwrap().h, 400.0)
  assert_eq(host.children_of(kb_id).length(), 1)

  // Keyboard grows to height=380 (top=420, overlap=80): Height shrinks to 320px with NO dummy spacer!
  root.send(SetKb(true, 380.0))
  assert_eq(host.frame_of(kb_id).unwrap().h, 320.0)
  assert_eq(host.children_of(kb_id).length(), 1)

  // Keyboard hides: restores back to 400px!
  root.send(SetKb(false, 0.0))
  assert_eq(host.frame_of(kb_id).unwrap().h, 400.0)
  assert_eq(host.children_of(kb_id).length(), 1)

  root.dispose()
}
