///|
/// Linux / Libadwaita-idiomatic components (`opraying/ui-kit/linux`).

///|
pub fn is_available(platform_id : String) -> Bool {
  platform_id == "linux"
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
/// Adwaita-style centered HeaderBar.
pub fn[Msg, R] header_bar(
  title : String,
  start~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  end~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.hstack(
    height=46.0,
    spacing=8.0,
    align=Center,
    justify=SpaceBetween,
    class="w-full h-[46px] px-3 bg-surface border-b border-line",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.hstack(spacing=6.0, align=Center, start),
      @UiKitSystem.label(title, class="text-sm font-bold text-label"),
      @UiKitSystem.hstack(spacing=6.0, align=Center, end),
    ],
  )
}

///|
/// Adwaita boxed preferences group.
pub fn[Msg, R] adw_preferences_group(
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
      @UiKitSystem.label(title, class="text-xs font-bold text-label"),
      @UiKitSystem.vstack(
        spacing=4.0,
        class="w-full rounded-[10px] bg-surface border border-line p-2 gap-1",
        children,
      ),
    ],
  )
}

///|
/// Adwaita boxed action row with title, subtitle, and optional trailing suffix.
pub fn[Msg, R] adw_action_row(
  title : String,
  subtitle~ : String = "",
  suffix~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_press? : Msg,
  on_click? : () -> Unit,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let text_col : Array[@Ui.ViewNode[Msg, R]] = [
    @UiKitSystem.label(title, class="text-sm font-medium text-label"),
  ]
  if !subtitle.is_empty() {
    text_col.push(@UiKitSystem.label(subtitle, class="text-xs text-muted"))
  }
  row_button_opt(
    on_press?,
    on_click?,
    class="w-full px-3 py-2 rounded-[8px] flex-row items-center justify-between gap-2 hover:bg-hover",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.vstack(spacing=2.0, class="flex-1 gap-0.5", text_col),
      @UiKitSystem.hstack(spacing=8.0, align=Center, suffix),
    ],
  )
}

///|
/// Adwaita pill toast banner.
pub fn[Msg, R] adw_toast_banner(
  title : String,
  action_label~ : String = "",
  on_action? : Msg,
  on_click? : () -> Unit,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let children : Array[@Ui.ViewNode[Msg, R]] = [
    @UiKitSystem.label(title, class="text-xs font-semibold text-label"),
  ]
  if !action_label.is_empty() {
    children.push(
      row_button_opt(
        on_press?=on_action,
        on_click?,
        class="px-2.5 h-[24px] rounded-full bg-elevated border border-line items-center justify-center hover:bg-hover",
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
    class="px-4 py-2 rounded-full bg-surface border border-line shadow-md self-center",
    key?,
    testid?=effective_testid(testid, id),
    children,
  )
}
