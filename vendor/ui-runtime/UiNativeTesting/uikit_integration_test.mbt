///|
priv struct KitTestModel {
  clicks : Int32
  text : String
  slider_val : Double
  checked : Bool
  tab : String
}

///|
priv enum KitTestMsg {
  Clicked
  TextChanged(String)
  SliderChanged(Double)
  ToggleChecked
  SelectTab(String)
}

///|
test "UiKit components run interactively inside UiNativeReconciler with scoped DesignSystemSpec and data-state" {
  let hub = @UiNative.DeviceHub::new()
  let design_hub = @UiNative.DesignHub::new(
    design=@UiKitSkinBuiltin.default_skin().design(),
  )
  design_hub.set_scoped_design_system(
    "preview",
    @UiKitSkinBuiltin.cartridge().design(),
    dark=false,
  )

  let comp : @Ui.UiComp[Unit, KitTestModel, KitTestMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "UiKitIntegration",
    init=fn(ctx) {
      ctx.set({
        clicks: 0,
        text: "hello",
        slider_val: 25.0,
        checked: true,
        tab: "scales",
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        Clicked => ctx.set({ ..m, clicks: m.clicks + 1, })
        TextChanged(s) => ctx.set({ ..m, text: s, })
        SliderChanged(v) => ctx.set({ ..m, slider_val: v, })
        ToggleChecked => ctx.set({ ..m, checked: !m.checked, })
        SelectTab(t) => ctx.set({ ..m, tab: t, })
      }
    },
    view=fn(_ctx, m) {
      let root_ds = @UiKitSkinBuiltin.default_skin().design()
      let preview_ds = @UiKitSkinBuiltin.cartridge().design()
      @UiNative.vstack([
        @UiNative.with_testid(
          @UiKit.button("Save", design=root_ds, on_press=Clicked, key="kit-btn"),
          "kit-btn",
        ),
        @UiNative.with_testid(
          @UiKit.input(
            value=m.text,
            placeholder="Type",
            design=root_ds,
            on_input=fn(s) { TextChanged(s) },
            key="kit-input",
          ),
          "kit-input",
        ),
        @UiNative.with_testid(
          @UiKit.slider(
            value=m.slider_val,
            min=0.0,
            max=100.0,
            design=root_ds,
            on_change=fn(v) { SliderChanged(v) },
            key="kit-slider",
          ),
          "kit-slider",
        ),
        @UiNative.with_testid(
          @UiKit.switch_toggle(
            checked=m.checked,
            design=root_ds,
            on_toggle=ToggleChecked,
            key="kit-switch",
          ),
          "kit-switch",
        ),
        @UiNative.with_data_state(
          @UiNative.box(
            class="bg-amber-200 data-[state=checked]:bg-blue-600",
            testid="state-probe",
            [],
          ),
          if m.checked {
            "checked"
          } else {
            "idle"
          },
        ),
        @UiKit.tabs(
          [("scales", "Scales"), ("gallery", "Gallery")],
          active=m.tab,
          design=root_ds,
          on_select=fn(t) { SelectTab(t) },
        ),
        @UiNative.theme_scope("preview", testid="preview-scope", [
          @UiKit.card(
            [
              @UiNative.with_testid(
                @UiKit.button(
                  "PreviewBtn",
                  design=preview_ds,
                  extra_class="",
                  key="preview-btn",
                ),
                "preview-btn",
              ),
            ],
            design=preview_ds,
            title="Scoped",
            extra_class="bg-card",
          ),
        ]),
        @UiNative.box(class="bg-card", testid="root-card", []),
      ])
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

  let btn_id = host.node_by_testid("kit-btn").unwrap()
  let input_id = host.node_by_testid("kit-input").unwrap()
  let slider_id = host.node_by_testid("kit-slider").unwrap()
  let switch_id = host.node_by_testid("kit-switch").unwrap()
  let probe_id = host.node_by_testid("state-probe").unwrap()
  let preview_scope_id = host.node_by_testid("preview-scope").unwrap()
  let preview_btn_id = host.node_by_testid("preview-btn").unwrap()
  let root_card_id = host.node_by_testid("root-card").unwrap()

  assert_eq(host.kind_of(btn_id), Some(@UiNative.NativeKind::RowButton))
  assert_eq(host.kind_of(input_id), Some(@UiNative.NativeKind::TextField))
  assert_eq(host.kind_of(slider_id), Some(@UiNative.NativeKind::Slider))
  assert_eq(host.kind_of(switch_id), Some(@UiNative.NativeKind::RowButton))

  // Interactive events dispatch cleanly
  host.click(btn_id)
  assert_eq(root.model().clicks, 1)
  host.edit_text(input_id, "ui-kit")
  assert_eq(root.model().text, "ui-kit")
  host.change_num(slider_id, 64.0)
  assert_true((root.model().slider_val - 64.0).abs() < 1.0e-6)

  // data-state="checked" activates data-[state=checked]:bg-blue-600
  let checked_vis = host.visuals_of(probe_id).unwrap()
  assert_true(checked_vis.view.background.b() > checked_vis.view.background.r())
  host.click(switch_id)
  assert_false(root.model().checked)
  let unchecked_vis = host.visuals_of(probe_id).unwrap()
  assert_true(
    unchecked_vis.view.background.r() > unchecked_vis.view.background.b(),
  )

  // Scoped DesignSystemSpec updates subtree independently of root DesignSystemSpec
  let root_card_vis_before = host.visuals_of(root_card_id).unwrap()
  let preview_card_id = host.children_of(preview_scope_id)[0]
  let preview_vis_light = host.visuals_of(preview_card_id).unwrap()
  assert_true(
    preview_vis_light.view.background != root_card_vis_before.view.background,
  )
  let btn_vis_before = host.visuals_of(preview_btn_id).unwrap()

  // Update preview scope to dark Apple HIG -> only preview subtree changes, root stays identical
  design_hub.set_scoped_design_system(
    "preview",
    @UiKitSkinBuiltin.apple_hig().design(),
    dark=true,
  )
  let root_card_vis_after = host.visuals_of(root_card_id).unwrap()
  let preview_vis_dark = host.visuals_of(preview_card_id).unwrap()
  let btn_vis_after = host.visuals_of(preview_btn_id).unwrap()
  assert_eq(
    root_card_vis_before.view.background,
    root_card_vis_after.view.background,
  )
  assert_true(
    preview_vis_dark.view.background != preview_vis_light.view.background,
  )
  assert_true(btn_vis_after.view.background != btn_vis_before.view.background)

  root.dispose()
}
