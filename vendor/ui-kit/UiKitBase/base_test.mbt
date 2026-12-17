///|
test "UiKitBase headless primitives construct ViewNodes with canonical ui:* tags and attributes" {
  let checked = @Reactive.Signal::new(true)
  let slider_val = @Reactive.Signal::new(42.0)
  let step_val = @Reactive.Signal::new(3.0)
  let txt = @Reactive.Signal::new("hello")
  let open = @Reactive.Signal::new(true)
  let page = @Reactive.Signal::new(1)
  let idx = @Reactive.Signal::new(0)
  let sizes = @Reactive.Signal::new("1,1")
  let color = @Reactive.Signal::new("#2563EB")
  let time = @Reactive.Signal::new("14:30")
  let lbl : (String) -> @Ui.ViewNode[Unit, Unit] = fn(t) {
    @Ui.ViewBuilder::make("ui:label").prop_str("text", t).text_child(t)
  }
  let tree : @Ui.ViewNode[Unit, Unit] = @Ui.ViewBuilder::make("ui:vstack").children([
      @UiKitBase.button(
        class="px-3 py-1 bg-primary",
        children=[lbl("Press")],
        id="b-btn",
      ),
      @UiKitBase.checkbox(
        fn() { checked.get() },
        indicator_class="w-[16px] h-[16px]",
        indicator=[lbl("✓")],
        id="b-chk",
      ),
      @UiKitBase.switch_toggle(
        fn() { checked.get() },
        track_class="w-[36px] h-[20px]",
        thumb_class="w-[14px] h-[14px]",
        id="b-sw",
      ),
      @UiKitBase.slider(
        fn() { slider_val.get() },
        min=0.0,
        max=100.0,
        id="b-sl",
      ),
      @UiKitBase.stepper(
        fn() { step_val.get() },
        decrement=[lbl("-")],
        increment=[lbl("+")],
        id="b-st",
      ),
      @UiKitBase.secure_field(fn() { txt.get() }, id="b-sec"),
      @UiKitBase.text_area(fn() { txt.get() }, id="b-ta"),
      @UiKitBase.color_well(fn() { Some(color.get()) }, id="b-cw"),
      @UiKitBase.color_field(fn() { color.get() }, id="b-cf"),
      @UiKitBase.time_field(fn() { time.get() }, id="b-tf"),
      @UiKitBase.scroll_area(children=[@UiKitBase.kbd("Cmd+K")]),
      @UiKitBase.hover_card(fn() { open.get() }, content=[lbl("Tip")], children=[
        lbl("Trigger"),
      ]),
      @UiKitBase.sheet(fn() { open.get() }, children=[lbl("Sheet body")]),
      @UiKitBase.toast(children=[lbl("Saved")]),
      @UiKitBase.carousel(fn() { idx.get() }, children=[lbl("Slide 1")]),
      @UiKitBase.resizable(fn() { sizes.get() }),
      @UiKitBase.pagination(fn() { page.get() }, total_pages=5),
      @UiKitBase.glass(children=[lbl("Glass")]),
    ],
  )
  match tree.to_vnode() {
    Element(tag~, children~, ..) => {
      assert_eq(tag, "ui:vstack")
      assert_eq(children.length(), 18)
    }
    _ => abort("expected Element VNode")
  }
}
