///|
/// Portable interactive controls (`holt/ui/components`):
/// checkbox, switch, slider, tabs, accordion, form-bound inputs, and radio group.

///|
pub fn[Msg, R] switch_control(
  label : String,
  on : @Reactive.Signal[Bool],
  on_change~ : ((Bool) -> Unit)? = None,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  reactive_dyn(key="sw-" + id, fn() {
    let cur = on.get()
    let tid = if id.is_empty() { None } else { Some(id) }
    comp_row(
      class=part_class(
        "switch.root",
        extra="items-center gap-2.5 px-2 py-1 rounded-(--radius-control) hover:bg-hover self-start",
      ),
      children=[
        @UiKit.switch_toggle(
          checked=cur,
          design=@UiKitSkinCore.default_design(),
          label~,
          on_toggle_cb=fn() {
            let next = !on.peek()
            ignore(on.set(next))
            match on_change {
              Some(cb) => cb(next)
              None => ()
            }
          },
          testid?=tid,
        ),
        comp_text(label, class="text-sm text-foreground"),
      ],
    )
  })
}

///|
pub fn[Msg, R] slider_bar(
  label : String,
  value : @Reactive.Signal[Double],
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 10.0,
  palette~ : @UiKitSkinCore.SemanticPalette? = None,
  on_change~ : ((Double) -> Unit)? = None,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = palette
  let slider_node = @headless.slider(
    fn() { value.get() },
    min~,
    max~,
    step~,
    track_class=part_class("slider.track"),
    indicator_class=part_class("slider.indicator"),
    range_class=part_class("slider.range"),
    thumb_class=part_class("slider.thumb"),
    accessibility_label=Some(label),
    on_change=Some(fn(next) {
      ignore(value.set(next))
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
    }),
    class="flex-1",
    id=if id != "" { id + "-track" } else { "" },
  )
  comp_row(
    id~,
    class="w-[300px] max-w-full items-center gap-3 px-2.5 py-2 rounded-(--radius-control) border border-input bg-field self-start",
    children=[
      comp_text(label, class="text-[13px] font-medium text-foreground shrink-0"),
      slider_node,
      comp_dyn_text(
        fn() { "\{value.get().round().to_int()}" },
        class="text-[13px] font-mono font-semibold tabular-nums text-foreground min-w-[2rem] text-right shrink-0",
      ),
    ],
  )
}

///|
pub fn[Msg, R] tabs_bar(
  tabs : Array[(String, String)],
  active_index : @Reactive.Signal[Int32],
  id~ : String = "",
  on_change~ : ((Int32) -> Unit)? = None,
) -> @Ui.ViewNode[Msg, R] {
  fn apply_tab(idx : Int32) -> Unit {
    ignore(active_index.set(idx))
    match on_change {
      Some(cb) => cb(idx)
      None => ()
    }
  }

  reactive_dyn(key="tabs-" + id, fn() {
    let idx = active_index.get()
    let active_key = if idx >= 0 && idx < tabs.length() {
      tabs[idx].0
    } else {
      ""
    }
    let tid = if id.is_empty() { None } else { Some(id) }
    @UiKit.tabs(
      tabs[:],
      active=active_key,
      design=@UiKitSkinCore.default_design(),
      on_select_cb=fn(key) {
        for i in 0..<tabs.length() {
          if tabs[i].0 == key {
            apply_tab(i)
            break
          }
        }
      },
      extra_class="self-start",
      testid?=tid,
    )
  })
}

///|
pub fn[Msg, R] accordion_item(
  title : String,
  open : @Reactive.Signal[Bool],
  content : () -> @Ui.ViewNode[Msg, R],
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  reactive_dyn(key="acc-" + id, fn() {
    let is_open = open.get()
    let item_id = if id.is_empty() { "item" } else { id }
    let tid = if id.is_empty() { None } else { Some(id) }
    @UiKit.accordion(
      [
        {
          id: item_id,
          title,
          open: is_open,
          body: if is_open {
            content()
          } else {
            @Ui.ViewNode::empty()
          },
        },
      ],
      design=@UiKitSkinCore.default_design(),
      on_toggle_cb=fn(_) { ignore(open.set(!open.peek())) },
      extra_class="w-full",
      testid?=tid,
    )
  })
}
