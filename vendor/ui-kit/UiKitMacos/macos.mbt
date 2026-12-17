///|
/// macOS-idiomatic declarative components (`opraying/ui-kit/macos`).

///|
pub fn is_available(platform_id : String) -> Bool {
  platform_id == "macos" || platform_id == "darwin"
}

///|
fn effective_testid(testid : String?, id : String) -> String? {
  match testid {
    Some(t) if !t.is_empty() => Some(t)
    _ => if !id.is_empty() { Some(id) } else { None }
  }
}

///|
/// Spacer matching macOS traffic-light button width (`76px` default).
pub fn[Msg, R] traffic_light_spacer(
  width~ : Double = 76.0,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.vstack(
    width~,
    class="h-full shrink-0",
    key?,
    testid?=effective_testid(testid, id),
    [],
  )
}

///|
/// Draggable macOS unified window toolbar strip (`__window_drag` CustomProp).
pub fn[Msg, R] window_toolbar(
  title : String,
  leading~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  trailing~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  height~ : Double = 44.0,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let left : Array[@Ui.ViewNode[Msg, R]] = [traffic_light_spacer()]
  for n in leading {
    left.push(n)
  }
  let right : Array[@Ui.ViewNode[Msg, R]] = []
  for n in trailing {
    right.push(n)
  }
  @UiKitSystem.hstack(
    height~,
    spacing=8.0,
    align=Center,
    justify=SpaceBetween,
    window_drag=true,
    class="w-full px-3 bg-surface border-b border-line",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.hstack(spacing=8.0, align=Center, left),
      @UiKitSystem.label(title, class="text-xs font-bold text-label truncate"),
      @UiKitSystem.hstack(spacing=8.0, align=Center, right),
    ],
  )
}

///|
/// macOS sidebar + content split shell (`ui:custom:inspector_sidebar`).
pub fn[Msg, R] inspector_sidebar(
  sidebar~ : @Ui.ViewNode[Msg, R],
  content~ : @Ui.ViewNode[Msg, R],
  sidebar_width~ : Double = 220.0,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let node = @UiKitSystem.custom_view(
    "inspector_sidebar",
    props=[("sidebarWidth", Num(sidebar_width))],
    grow=true,
    key?,
    testid?=effective_testid(testid, id),
    children=[
      @UiKitSystem.vstack(
        width=sidebar_width,
        class="h-full bg-surface border-r border-line p-2",
        [sidebar],
      ),
      @UiKitSystem.vstack(grow=true, class="flex-1 h-full bg-canvas p-3", [
        content,
      ]),
    ],
  )
  @UiKitSystem.with_class(node, "w-full h-full flex-1 flex-row")
}

///|
/// macOS Finder/Mail-style sidebar source list row.
pub fn[Msg, R] source_list_item(
  label : String,
  selected~ : Bool = false,
  badge_text~ : String = "",
  on_press? : Msg,
  on_click? : () -> Unit,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let row_cls = if selected {
    "w-full h-[28px] px-2.5 rounded-[6px] flex-row items-center justify-between gap-2 bg-selection"
  } else {
    "w-full h-[28px] px-2.5 rounded-[6px] flex-row items-center justify-between gap-2 bg-transparent hover:bg-hover"
  }
  let label_cls = if selected {
    "text-xs font-bold text-label truncate"
  } else {
    "text-xs text-label truncate"
  }
  let children : Array[@Ui.ViewNode[Msg, R]] = [
    @UiKitSystem.label(label, class=label_cls),
  ]
  if !badge_text.is_empty() {
    children.push(
      @UiKitSystem.label(badge_text, class="text-xs font-mono text-muted"),
    )
  }
  let eff_testid = effective_testid(testid, id)
  let base = match on_press {
    Some(msg) =>
      @UiKitSystem.row_button(
        on_press=msg,
        selected~,
        class=row_cls,
        key?,
        testid?=eff_testid,
        children,
      )
    None => {
      let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::RowButton.tag())
        .attr("role", "button")
        .prop_str("class", row_cls)
        .attr("class", row_cls)
      if selected {
        b = b.attr("data-state", "selected").prop_str("data_state", "selected")
      }
      match key {
        Some(k) if !k.is_empty() => b = b.key(k)
        _ => ()
      }
      match eff_testid {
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
  base
}

///|
/// macOS window bottom status bar strip.
pub fn[Msg, R] status_bar(
  leading~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  trailing~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.hstack(
    height=24.0,
    spacing=8.0,
    align=Center,
    justify=SpaceBetween,
    class="w-full h-[24px] px-3 bg-surface border-t border-line",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.hstack(spacing=8.0, align=Center, leading),
      @UiKitSystem.hstack(spacing=8.0, align=Center, trailing),
    ],
  )
}

///|
/// macOS 26 Liquid Glass container (`NSGlassEffectView` with `NSVisualEffectView` fallback).
pub fn[Msg, R] glass_panel(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  corner_radius~ : Double = 16.0,
  padding~ : Double = 16.0,
  gap~ : Double = 12.0,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.glass_view(
    children~,
    corner_radius~,
    padding~,
    gap~,
    key?,
    testid?,
    id~,
  )
}

///|
/// Native AppKit bezel push button (`NSBezelStyle::glass` on macOS 26+).
pub fn[Msg, R] native_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  bezel~ : @UiKitSystem.NativeBezel = Glass,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.button(
    label,
    on_press?,
    on_click?,
    bezel~,
    size~,
    key?,
    testid?,
    id~,
  )
}

///|
/// Native AppKit `NSSwitch`.
pub fn[Msg, R] native_switch(
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.switch_toggle(
    checked~,
    on_change?,
    on_toggle?,
    size~,
    key?,
    testid?,
    id~,
  )
}

///|
/// Native AppKit continuous `NSSlider`.
pub fn[Msg, R] native_slider(
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  grow~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.slider(
    value~,
    min~,
    max~,
    on_change?,
    on_value?,
    size~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
/// Native AppKit `NSProgressIndicator` bar.
pub fn[Msg, R] native_progress(
  value? : Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  indeterminate~ : Bool = false,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  grow~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.progress(
    value?,
    min~,
    max~,
    indeterminate~,
    size~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}
