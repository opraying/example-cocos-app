///|
/// Windows / Fluent-idiomatic components (`opraying/ui-kit/windows`).

///|
pub fn is_available(platform_id : String) -> Bool {
  platform_id == "windows" || platform_id == "win32"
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
/// Fluent Mica-style window header strip.
pub fn[Msg, R] mica_header(
  title : String,
  actions~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.hstack(
    height=40.0,
    spacing=8.0,
    align=Center,
    justify=SpaceBetween,
    class="w-full h-[40px] px-3 bg-surface border-b border-line",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.label(title, class="text-xs font-semibold text-label"),
      @UiKitSystem.hstack(spacing=6.0, align=Center, actions),
    ],
  )
}

///|
/// Fluent command bar strip.
pub fn[Msg, R] command_bar(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.hstack(
    height=40.0,
    spacing=8.0,
    align=Center,
    class="w-full h-[40px] px-3 bg-elevated border-b border-line",
    key?,
    testid?=effective_testid(testid, id),
    children,
  )
}

///|
/// Fluent NavigationView sidebar item with left active indicator pill.
pub fn[Msg, R] navigation_view_item(
  label : String,
  selected~ : Bool = false,
  on_press? : Msg,
  on_click? : () -> Unit,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  row_button_opt(
    on_press?,
    on_click?,
    class=if selected {
      "w-full h-[34px] px-2.5 rounded-[4px] bg-selection flex-row items-center gap-2"
    } else {
      "w-full h-[34px] px-2.5 rounded-[4px] bg-transparent hover:bg-hover flex-row items-center gap-2"
    },
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.vstack(
        width=3.0,
        height=16.0,
        class=if selected {
          "w-[3px] h-[16px] rounded-full bg-accent"
        } else {
          "w-[3px] h-[16px] rounded-full bg-transparent"
        },
        [],
      ),
      @UiKitSystem.label(
        label,
        class=if selected {
          "text-xs font-semibold text-label"
        } else {
          "text-xs text-label"
        },
      ),
    ],
  )
}

///|
/// Fluent InfoBar status strip.
pub fn[Msg, R] info_bar(
  title : String,
  message : String,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.vstack(
    spacing=2.0,
    class="w-full px-3 py-2 rounded-[4px] bg-surface border border-line gap-0.5",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.label(title, class="text-xs font-bold text-label"),
      @UiKitSystem.label(message, class="text-xs text-muted"),
    ],
  )
}
