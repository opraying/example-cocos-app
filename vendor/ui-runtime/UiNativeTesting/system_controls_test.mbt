///|
priv enum SystemCtrlMsg {
  SysSaved
  SysToggled(Bool)
  SysPicked(String)
  SysStepped(Double)
  SysDatePicked(Double)
  SysColorPicked(String)
}

///|
priv struct SystemCtrlModel {
  clicks : Int32
  enabled : Bool
  tab : String
  count : Double
  epoch_ms : Double
  color : String
}

///|
test "UiNativeSystem emits single-pass TEA and extended OS-native controls" {
  let comp : @Ui.UiComp[Unit, SystemCtrlModel, SystemCtrlMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "SystemControlsTest",
    init=fn(ctx) {
      ctx.set({
        clicks: 0,
        enabled: false,
        tab: "day",
        count: 3.0,
        epoch_ms: 1700000000000.0,
        color: "#0a84ff",
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        SysSaved => ctx.set({ ..m, clicks: m.clicks + 1, })
        SysToggled(v) => ctx.set({ ..m, enabled: v, })
        SysPicked(s) => ctx.set({ ..m, tab: s, })
        SysStepped(v) => ctx.set({ ..m, count: v, })
        SysDatePicked(v) => ctx.set({ ..m, epoch_ms: v, })
        SysColorPicked(c) => ctx.set({ ..m, color: c, })
      }
    },
    view=fn(_ctx, m) {
      @UiNative.vstack([
        @UiKitSystem.button(
          "Save",
          on_press=SysSaved,
          bezel=Glass,
          size=Small,
          tint=Blue,
          testid="sys-save",
        ),
        @UiKitSystem.switch_toggle(
          checked=m.enabled,
          on_change=fn(v) { SysToggled(v) },
          testid="sys-sw",
        ),
        @UiKitSystem.segmented(
          [("day", "Day"), ("week", "Week"), ("month", "Month")],
          selected=m.tab,
          on_change=fn(s) { SysPicked(s) },
          testid="sys-seg",
        ),
        @UiKitSystem.secure_field(value="secret", testid="sys-sec"),
        @UiKitSystem.stepper(
          value=m.count,
          on_change=fn(v) { SysStepped(v) },
          testid="sys-step",
        ),
        @UiKitSystem.date_picker(
          epoch_ms=m.epoch_ms,
          mode=DateAndTime,
          on_change=fn(v) { SysDatePicked(v) },
          testid="sys-date",
        ),
        @UiKitSystem.color_well(
          hex=m.color,
          on_change=fn(c) { SysColorPicked(c) },
          testid="sys-color",
        ),
        @UiKitSystem.glass_view(testid="sys-glass", children=[
          @UiNative.label("Inside Glass"),
        ]),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  let save_id = host.node_by_testid("sys-save").unwrap()
  let sw_id = host.node_by_testid("sys-sw").unwrap()
  let seg_id = host.node_by_testid("sys-seg").unwrap()
  let sec_id = host.node_by_testid("sys-sec").unwrap()
  let step_id = host.node_by_testid("sys-step").unwrap()
  let date_id = host.node_by_testid("sys-date").unwrap()
  let color_id = host.node_by_testid("sys-color").unwrap()
  let glass_id = host.node_by_testid("sys-glass").unwrap()

  assert_eq(host.kind_of(save_id), Some(@UiNative.NativeKind::Button))
  assert_eq(host.kind_of(sw_id), Some(@UiNative.NativeKind::Switch))
  assert_eq(host.kind_of(seg_id), Some(@UiNative.NativeKind::Segmented))
  assert_eq(host.kind_of(sec_id), Some(@UiNative.NativeKind::TextField))
  assert_eq(
    host.prop_of(sec_id, "custom:__secure"),
    Some(@UiNativeReconciler.NativeProp::CustomProp("__secure", Bool(true))),
  )
  assert_eq(host.kind_of(step_id), Some(@UiNative.NativeKind::HStack))
  assert_eq(host.kind_of(date_id), Some(@UiNative.NativeKind::HStack))
  assert_eq(host.kind_of(color_id), Some(@UiNative.NativeKind::HStack))
  assert_eq(host.kind_of(glass_id), Some(@UiNative.NativeKind::VStack))

  host.click(save_id)
  assert_eq(root.model().clicks, 1)
  host.toggle_bool(sw_id, true)
  assert_true(root.model().enabled)
  host.select_item(seg_id, "month")
  assert_eq(root.model().tab, "month")
  root.dispose()
}

///|
test "UiNativeSystem supports optional Msg? = None and imperative callbacks" {
  let log : Array[String] = []
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "ImperativeSystemControlsTest",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(_ctx, _m) {
      @UiNative.vstack([
        @UiKitSystem.button(
          "Tap",
          on_click=fn() { log.push("click") },
          testid="imp-btn",
        ),
        @UiKitSystem.button(
          "Disabled",
          on_click=fn() { log.push("disabled-click") },
          disabled=true,
          testid="imp-btn-dis",
        ),
        @UiKitSystem.switch_toggle(
          checked=false,
          on_toggle=fn(v) { log.push("sw:\{v}") },
          testid="imp-sw",
        ),
        @UiKitSystem.checkbox(
          "Check",
          checked=false,
          on_toggle=fn(v) { log.push("chk:\{v}") },
          testid="imp-chk",
        ),
        @UiKitSystem.slider(
          value=0.5,
          min=0.0,
          max=1.0,
          on_value=fn(v) { log.push("sld:\{v}") },
          testid="imp-sld",
        ),
        @UiKitSystem.segmented(
          [("a", "A"), ("b", "B")],
          selected="a",
          on_select=fn(s) { log.push("seg:\{s}") },
          testid="imp-seg",
        ),
        @UiKitSystem.popup_select(
          [("x", "X"), ("y", "Y")],
          on_pick=fn(s) { log.push("pop:\{s}") },
          testid="imp-pop",
        ),
        @UiKitSystem.text_field(
          value="",
          on_change=fn(s) { log.push("txt:\{s}") },
          testid="imp-txt",
        ),
        @UiKitSystem.search_field(
          value="",
          on_change=fn(s) { log.push("srch:\{s}") },
          testid="imp-srch",
        ),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  host.click(host.node_by_testid("imp-btn").unwrap())
  host.click(host.node_by_testid("imp-btn-dis").unwrap())
  host.toggle_bool(host.node_by_testid("imp-sw").unwrap(), true)
  host.toggle_bool(host.node_by_testid("imp-chk").unwrap(), true)
  host.change_num(host.node_by_testid("imp-sld").unwrap(), 0.75)
  host.select_item(host.node_by_testid("imp-seg").unwrap(), "b")
  host.select_item(host.node_by_testid("imp-pop").unwrap(), "y")
  host.edit_text(host.node_by_testid("imp-txt").unwrap(), "hello")
  host.edit_text(host.node_by_testid("imp-srch").unwrap(), "world")
  assert_eq(log, [
    "click", "sw:true", "chk:true", "sld:0.75", "seg:b", "pop:y", "txt:hello", "srch:world",
  ])
  root.dispose()
}
