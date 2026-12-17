/// - **Overlay**: raii-async — Device environment hub (`DeviceHub = @UiHostCore.HostDeviceHub`) + `@Ui.SubItem` subscriptions and `link`/`safe_area`/`modal`/`activity_indicator`.

///|
pub type DeviceHub = @UiHostCore.HostDeviceHub

///|
/// Subscribe to `ColorScheme` changes on `hub`.
pub fn[Msg, R] appearance_sub(
  hub : DeviceHub,
  to_msg : (ColorScheme) -> Msg,
  key~ : String = "device:appearance",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_color_scheme(fn(s) { emit(to_msg(s)) })
  })
}

///|
/// Subscribe to `WindowDimensions` changes on `hub`.
pub fn[Msg, R] dimensions_sub(
  hub : DeviceHub,
  to_msg : (WindowDimensions) -> Msg,
  key~ : String = "device:dimensions",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_dimensions(fn(d) { emit(to_msg(d)) })
  })
}

///|
/// Subscribe to `AppLifecycleState` changes on `hub`.
pub fn[Msg, R] app_state_sub(
  hub : DeviceHub,
  to_msg : (AppLifecycleState) -> Msg,
  key~ : String = "device:app_state",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_app_state(fn(st) { emit(to_msg(st)) })
  })
}

///|
/// Subscribe to incoming OS deep link URLs on `hub`.
pub fn[Msg, R] linking_sub(
  hub : DeviceHub,
  to_msg : (String) -> Msg,
  key~ : String = "device:linking",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_deep_link(fn(url) { emit(to_msg(url)) })
  })
}

///|
/// Subscribe to on-screen `KeyboardState` changes on `hub`.
pub fn[Msg, R] keyboard_sub(
  hub : DeviceHub,
  to_msg : (KeyboardState) -> Msg,
  key~ : String = "device:keyboard",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_keyboard(fn(kb) { emit(to_msg(kb)) })
  })
}

///|
/// Subscribe to `AccessibilityState` changes on `hub`.
pub fn[Msg, R] accessibility_sub(
  hub : DeviceHub,
  to_msg : (AccessibilityState) -> Msg,
  key~ : String = "device:accessibility",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_accessibility(fn(acc) { emit(to_msg(acc)) })
  })
}

///|
/// Subscribe to host window active/key changes on `hub`.
pub fn[Msg, R] window_active_sub(
  hub : DeviceHub,
  to_msg : (Bool) -> Msg,
  key~ : String = "device:window_active",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_window_active(fn(a) { emit(to_msg(a)) })
  })
}

///|
pub type DesignHub = @HostDriverCore.DesignHub

///|
/// Subscribe to `DesignSystemSpec` changes on `hub`.
pub fn[Msg, R] design_system_sub(
  hub : DesignHub,
  to_msg : (DesignSystemSpec) -> Msg,
  key~ : String = "device:design_system",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_design_system(fn(d) { emit(to_msg(d)) })
  })
}

///|
/// Subscribe to `LayoutDirection` (`Ltr`/`Rtl`) changes on `hub`.
pub fn[Msg, R] direction_sub(
  hub : DeviceHub,
  to_msg : (LayoutDirection) -> Msg,
  key~ : String = "device:direction",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_direction(fn(dir) { emit(to_msg(dir)) })
  })
}

///|
/// Subscribe to safe-area `Insets` changes on `hub`.
pub fn[Msg, R] safe_area_sub(
  hub : DeviceHub,
  to_msg : (Insets) -> Msg,
  key~ : String = "device:safe_area",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_safe_area(fn(ins) { emit(to_msg(ins)) })
  })
}

///|
/// Subscribe to platform Back presses in LIFO priority order (`@effect/ui-native/kit/BackHandler`).
/// Return `Some(msg)` from `on_back` to consume the press and emit `msg`, or `None` to pass it down the chain.
pub fn[Msg, R] back_handler_sub(
  hub : DeviceHub,
  on_back : () -> Msg?,
  key~ : String = "device:back_handler",
  bottom~ : Bool = false,
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.register_back_handler(
      fn() {
        match on_back() {
          Some(m) => {
            emit(m)
            true
          }
          Option::None => false
        }
      },
      bottom~,
    )
  })
}

///|
/// Render a safe-area inset container (`@effect/ui-native/kit/SafeArea`).
pub fn[Msg, R] safe_area(
  insets~ : Insets = Insets::zero(),
  surface? : SurfaceToken,
  key? : String,
  testid? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  vstack(padding=insets, surface?, key?, testid?, children)
}

///|
/// Render a native modal overlay (`@effect/ui-native/kit/Modal`) when `open == true`.
pub fn[Msg, R] modal(
  open~ : Bool,
  on_dismiss~ : Msg,
  key? : String,
  testid? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  if !open {
    return @Ui.ViewNode::empty()
  }
  popover(open=true, on_toggle=on_dismiss, on_dismiss~, key?, testid?, children)
}

///|
/// Render a native activity indicator (`@effect/ui-native/kit/ActivityIndicator`) using indeterminate `progress`.
pub fn[Msg, R] activity_indicator(
  animating~ : Bool = true,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  if !animating {
    return @Ui.ViewNode::empty()
  }
  progress(indeterminate=true, key?, testid?)
}
