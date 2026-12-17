///|
/// Kernel navigation chrome bars (`nav_header_bar`, `nav_tabs_bar`) rendered
/// inside `NavStack` and `NavTabs` and exported by `opraying/ui-kit`.

///|
/// Stack navigation bar with optional back trigger, title, and subtitle.
pub fn[Msg, R] nav_header_bar(
  title~ : String = "",
  subtitle~ : String = "",
  back_label~ : String = "Back",
  can_back~ : Bool = false,
  large_title~ : Bool = false,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_back? : Msg,
  on_back_cb? : () -> Unit,
  back_testid? : String,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = if extra_class.is_empty() {
    "w-full shrink-0 flex-row items-center gap-2 px-3 py-2 border-b border-border bg-panel"
  } else {
    "w-full shrink-0 flex-row items-center gap-2 px-3 py-2 border-b border-border bg-panel " +
    extra_class
  }
  let items : Array[@ui.ViewNode[Msg, R]] = []
  if can_back {
    items.push(
      button(
        back_label,
        design~,
        variant="ghost",
        size="sm",
        on_press?=on_back,
        on_press_cb?=on_back_cb,
        testid?=back_testid,
      ),
    )
  }
  let title_cls = if large_title {
    "text-lg font-semibold text-foreground"
  } else {
    "text-sm font-semibold text-foreground"
  }
  let titles : Array[@ui.ViewNode[Msg, R]] = [
    styled_text("nav-title", title_cls, title),
  ]
  if !subtitle.is_empty() {
    titles.push(
      styled_text("nav-subtitle", "text-xs text-muted-foreground", subtitle),
    )
  }
  items.push(
    styled_el(tag_vstack, "nav-titles", "flex-1 min-w-0 flex-col").children(
      titles,
    ),
  )
  styled_el(
    tag_hstack,
    "nav-header-bar",
    root_cls,
    role="banner",
    testid?,
    key?,
  ).children(items)
}

///|
/// Top or bottom navigation tabs bar wrapping `tabs`.
pub fn[Msg, R] nav_tabs_bar(
  items : ArrayView[(String, String)],
  active~ : String = "",
  placement~ : String = "top",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_change? : (String) -> Msg,
  on_change_cb? : (String) -> Unit,
  item_testid_prefix? : String,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let edge = if placement == "bottom" {
    "border-t border-border"
  } else {
    "border-b border-border"
  }
  let base = "w-full shrink-0 flex-row items-center px-3 py-1.5 bg-panel " +
    edge
  let root_cls = if extra_class.is_empty() {
    base
  } else {
    base + " " + extra_class
  }
  let track_tid = match item_testid_prefix {
    Some(p) if !p.is_empty() => Some("\{p}-track")
    _ => None
  }
  styled_el(
    tag_hstack,
    "nav-tabs-bar",
    root_cls,
    role="navigation",
    testid?,
    key?,
  ).children([
    tabs(
      items,
      active~,
      design~,
      on_select?=on_change,
      on_select_cb?=on_change_cb,
      testid?=track_tid,
    ),
  ])
}
