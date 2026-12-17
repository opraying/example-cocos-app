///|
/// Android / Material-idiomatic components (`opraying/ui-kit/android`).

///|
pub fn is_available(platform_id : String) -> Bool {
  platform_id == "android"
}

///|
fn effective_testid(testid : String?, id : String) -> String? {
  match testid {
    Some(t) if !t.is_empty() => Some(t)
    _ => if !id.is_empty() { Some(id) } else { None }
  }
}

///|
fn[Msg, R] row_button_opt(
  on_press? : Msg,
  on_click? : () -> Unit,
  class~ : String = "",
  key? : String,
  testid? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  match on_press {
    Some(msg) =>
      @UiKitSystem.row_button(on_press=msg, class~, key?, testid?, children)
    None => {
      let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::RowButton.tag())
        .attr("role", "button")
        .attr("class", class)
        .prop_str("class", class)
      match key {
        Some(k) if !k.is_empty() => b = b.key(k)
        _ => ()
      }
      match testid {
        Some(tid) => b = b.attr("data-testid", tid).prop_str("testid", tid)
        None => ()
      }
      match on_click {
        Some(cb) =>
          b = b.on_ex("click", fn(_) {
            cb()
            None
          })
        None => ()
      }
      b.children(children)
    }
  }
}

///|
/// Material-style top app bar.
pub fn[Msg, R] material_top_bar(
  title : String,
  trailing~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.hstack(
    height=56.0,
    align=Center,
    justify=SpaceBetween,
    class="w-full h-[56px] px-4 bg-surface border-b border-line",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.label(title, class="text-base font-bold text-label"),
      @UiKitSystem.hstack(spacing=8.0, align=Center, trailing),
    ],
  )
}

///|
/// Floating action button (FAB) styled with semantic tokens.
pub fn[Msg, R] fab_action(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  row_button_opt(
    on_press?,
    on_click?,
    class="h-[48px] px-4 rounded-[16px] bg-accent shadow-md items-center justify-center self-start",
    key?,
    testid?=effective_testid(testid, id),
    [@UiKitSystem.label(label, class="text-sm font-bold text-on-accent")],
  )
}

///|
/// Material 3 bottom navigation bar backed by `@Reactive.Signal[String]` and/or `on_select`.
pub fn[Msg, R] bottom_navigation_bar(
  items : ArrayView[(String, String)],
  active_id : @Reactive.Signal[String],
  on_select? : (String) -> Msg,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let btns : Array[@Ui.ViewNode[Msg, R]] = []
  for pair in items {
    let item_key = pair.0
    let label = pair.1
    let lbl = @UiKitSystem.bind_class(@UiKitSystem.label(label), fn() {
      if active_id.get() == item_key {
        "text-xs font-bold text-accent"
      } else {
        "text-xs text-muted"
      }
    })
    let btn = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::RowButton.tag())
      .key(item_key)
      .attr("role", "tab")
      .dyn_attr("class", fn() {
        if active_id.get() == item_key {
          "flex-1 h-[44px] rounded-full bg-selection items-center justify-center"
        } else {
          "flex-1 h-[44px] rounded-full bg-transparent hover:bg-hover items-center justify-center"
        }
      })
      .dyn_attr("ui_prop:class", fn() {
        if active_id.get() == item_key {
          "flex-1 h-[44px] rounded-full bg-selection items-center justify-center"
        } else {
          "flex-1 h-[44px] rounded-full bg-transparent hover:bg-hover items-center justify-center"
        }
      })
      .on_ex("click", fn(_) {
        ignore(active_id.set(item_key))
        match on_select {
          Some(f) => Some(f(item_key))
          None => None
        }
      })
      .children([lbl])
    btns.push(btn)
  }
  @UiKitSystem.hstack(
    height=60.0,
    spacing=8.0,
    align=Center,
    justify=SpaceAround,
    class="w-full h-[60px] px-3 bg-surface border-t border-line",
    key?,
    testid?=effective_testid(testid, id),
    btns,
  )
}

///|
/// Material snackbar banner with optional action trigger.
pub fn[Msg, R] snackbar_card(
  message : String,
  action_label~ : String = "",
  on_action? : Msg,
  on_click? : () -> Unit,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let children : Array[@Ui.ViewNode[Msg, R]] = [
    @UiKitSystem.label(message, class="flex-1 text-xs font-medium text-label"),
  ]
  if !action_label.is_empty() {
    children.push(
      row_button_opt(
        on_press?=on_action,
        on_click?,
        class="px-2.5 h-[28px] rounded-[6px] items-center justify-center hover:bg-hover",
        [
          @UiKitSystem.label(
            action_label,
            class="text-xs font-bold text-accent",
          ),
        ],
      ),
    )
  }
  @UiKitSystem.hstack(
    spacing=12.0,
    align=Center,
    class="w-full px-3.5 py-2.5 rounded-[8px] bg-elevated border border-line shadow-md",
    key?,
    testid?=effective_testid(testid, id),
    children,
  )
}
