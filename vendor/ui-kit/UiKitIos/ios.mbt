///|
/// iOS-idiomatic declarative components (`opraying/ui-kit/ios`).

///|
pub fn is_available(platform_id : String) -> Bool {
  platform_id == "ios"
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
/// iOS navigation bar with top safe-area clearance.
pub fn[Msg, R] safe_area_header(
  title : String,
  leading~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  trailing~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  top_inset~ : Double = 44.0,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.vstack(
    class="w-full bg-surface border-b border-line",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.vstack(height=top_inset, class="w-full shrink-0", []),
      @UiKitSystem.hstack(
        height=44.0,
        spacing=8.0,
        align=Center,
        justify=SpaceBetween,
        class="w-full h-[44px] px-4",
        [
          @UiKitSystem.hstack(spacing=8.0, align=Center, leading),
          @UiKitSystem.label(title, class="text-sm font-bold text-label"),
          @UiKitSystem.hstack(spacing=8.0, align=Center, trailing),
        ],
      ),
    ],
  )
}

///|
/// iOS bottom tab bar backed by `@Reactive.Signal[String]` and/or typed `on_select` messages.
pub fn[Msg, R] tab_bar(
  items : ArrayView[(String, String)],
  active_id : @Reactive.Signal[String],
  on_select? : (String) -> Msg,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let buttons : Array[@Ui.ViewNode[Msg, R]] = []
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
    let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::RowButton.tag())
      .key(item_key)
      .attr("role", "tab")
      .attr(
        "class", "flex-1 h-[44px] items-center justify-center rounded-[8px]",
      )
      .prop_str(
        "class", "flex-1 h-[44px] items-center justify-center rounded-[8px]",
      )
      .on_ex("click", fn(_) {
        ignore(active_id.set(item_key))
        match on_select {
          Some(f) => Some(f(item_key))
          None => None
        }
      })
    b = b.dyn_attr("aria-selected", fn() {
      if active_id.get() == item_key {
        "true"
      } else {
        "false"
      }
    })
    buttons.push(b.children([lbl]))
  }
  @UiKitSystem.hstack(
    align=Center,
    justify=SpaceAround,
    class="w-full px-2 py-1 bg-surface border-t border-line",
    key?,
    testid?=effective_testid(testid, id),
    buttons,
  )
}

///|
/// iOS inset grouped list section.
pub fn[Msg, R] grouped_section(
  title : String,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.vstack(
    spacing=6.0,
    class="w-full gap-1.5",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.label(title, class="text-xs font-semibold text-muted px-2"),
      @UiKitSystem.vstack(
        spacing=4.0,
        class="w-full rounded-[12px] bg-surface border border-line p-2 gap-1",
        children,
      ),
    ],
  )
}

///|
/// iOS inset table navigation row with optional detail label & chevron.
pub fn[Msg, R] navigation_row(
  title : String,
  detail~ : String = "",
  show_chevron~ : Bool = true,
  on_press? : Msg,
  on_click? : () -> Unit,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let right : Array[@Ui.ViewNode[Msg, R]] = []
  if !detail.is_empty() {
    right.push(@UiKitSystem.label(detail, class="text-xs text-muted"))
  }
  if show_chevron {
    right.push(@UiKitSystem.label("›", class="text-sm font-bold text-muted"))
  }
  row_button_opt(
    on_press?,
    on_click?,
    class="w-full h-[40px] px-3 rounded-[8px] flex-row items-center justify-between gap-2 bg-transparent hover:bg-hover",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.label(title, class="text-sm text-label"),
      @UiKitSystem.hstack(spacing=6.0, align=Center, right),
    ],
  )
}

///|
/// iOS modal action-sheet button stack.
pub fn[Msg, R] action_sheet_group(
  title~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let body : Array[@Ui.ViewNode[Msg, R]] = []
  if !title.is_empty() {
    body.push(
      @UiKitSystem.label(
        title,
        class="text-xs font-semibold text-muted px-2 py-1",
      ),
    )
  }
  for c in children {
    body.push(c)
  }
  @UiKitSystem.vstack(
    spacing=6.0,
    class="w-full rounded-[14px] bg-surface border border-line p-2 gap-1.5",
    key?,
    testid?=effective_testid(testid, id),
    body,
  )
}
