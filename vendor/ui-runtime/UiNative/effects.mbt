///|
/// Issue a `HostEffect` command asking the native host to update the window title.
pub fn[Msg, R] set_window_title(
  title : String,
  on_done? : (String) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="window_title", arg=title, on_done=fn(
        res,
      ) {
        Some(f(res))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="window_title", arg=title)
  }
}

///|
/// Issue a `HostEffect` command asking the native host to write `text` to the system clipboard.
pub fn[Msg, R] copy_clipboard(
  text : String,
  on_done? : (String) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="copy_clipboard", arg=text, on_done=fn(
        res,
      ) {
        Some(f(res))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="copy_clipboard", arg=text)
  }
}

///|
/// Issue a `HostEffect` command asking the native host to focus the widget bound to `target`.
pub fn[Msg, R, N] focus(
  target : @Ui.ElemRef[N],
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="native_focus", target=target.name(), on_done=fn(
        res,
      ) {
        Some(f(res == "true"))
      })
    Option::None =>
      @Ui.IssuedCmd::host_effect(kind="native_focus", target=target.name())
  }
}

///|
/// Issue a `HostEffect` command asking the native host to blur the widget bound to `target`.
pub fn[Msg, R, N] blur(
  target : @Ui.ElemRef[N],
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="native_blur", target=target.name(), on_done=fn(
        res,
      ) {
        Some(f(res == "true"))
      })
    Option::None =>
      @Ui.IssuedCmd::host_effect(kind="native_blur", target=target.name())
  }
}

///|
/// Issue a `HostEffect` command asking the native host to set the caret/selection `[start, end]`
/// on the focused or referenced text input (`TextField` / `SearchField`).
pub fn[Msg, R, N] set_selection(
  target : @Ui.ElemRef[N],
  start~ : Int32,
  end~ : Int32,
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  let arg = "\{start},\{end}"
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(
        kind="set_selection",
        target=target.name(),
        arg~,
        on_done=fn(res) { Some(f(res == "true")) },
      )
    Option::None =>
      @Ui.IssuedCmd::host_effect(
        kind="set_selection",
        target=target.name(),
        arg~,
      )
  }
}

///|
/// Issue a `HostEffect` command asking the native host to scroll the nearest
/// enclosing `scroll` so the widget bound to `target` starts `margin` points
/// below the top of the viewport (DOM `scrollIntoView()` + `scroll-margin-top`).
pub fn[Msg, R, N] scroll_into_view(
  target : @Ui.ElemRef[N],
  margin~ : Double = 0.0,
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  let arg = margin.to_string()
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(
        kind="scroll_into_view",
        target=target.name(),
        arg~,
        on_done=fn(res) { Some(f(res == "true")) },
      )
    Option::None =>
      @Ui.IssuedCmd::host_effect(
        kind="scroll_into_view",
        target=target.name(),
        arg~,
      )
  }
}

///|
/// Issue a `HostEffect` command asking the native host to clear the text of a referenced `TextField` / `SearchField`.
pub fn[Msg, R, N] clear_text(
  target : @Ui.ElemRef[N],
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="clear_text", target=target.name(), on_done=fn(
        res,
      ) {
        Some(f(res == "true"))
      })
    Option::None =>
      @Ui.IssuedCmd::host_effect(kind="clear_text", target=target.name())
  }
}

///|
/// Issue a `HostEffect` command asking the OS to open `url` (`@effect/ui-native/kit/Linking.Open`).
pub fn[Msg, R] open_url(
  url : String,
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="open_url", arg=url, on_done=fn(res) {
        Some(f(res == "true"))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="open_url", arg=url)
  }
}

///|
/// Issue a `HostEffect` command asking the OS to present a native alert dialog (`@effect/ui-native/kit/Alert.Alert`).
pub fn[Msg, R] alert(
  title : String,
  message~ : String = "",
  on_done? : (String) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  let payload = title + "\n" + message
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="native_alert", arg=payload, on_done=fn(
        res,
      ) {
        Some(f(res))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="native_alert", arg=payload)
  }
}

///|
/// Issue a `HostEffect` command dismissing the active on-screen keyboard / resigning first responder (`@effect/ui-native/kit/Keyboard.Dismiss`).
pub fn[Msg, R] dismiss_keyboard(
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="dismiss_keyboard", on_done=fn(res) {
        Some(f(res == "true"))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="dismiss_keyboard")
  }
}

///|
/// Issue a `HostEffect` command updating the platform status bar / window chrome appearance (`@effect/ui-native/kit/StatusBar`).
pub fn[Msg, R] set_status_bar_style(
  style : StatusBarStyle,
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  let arg = style.to_token()
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="status_bar_style", arg~, on_done=fn(
        res,
      ) {
        Some(f(res == "true"))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="status_bar_style", arg~)
  }
}

///|
/// Issue a `HostEffect` command presenting the OS share sheet (`NSSharingServicePicker` on macOS, host callback on Linux/Testing).
pub fn[Msg, R] share(
  text : String,
  title~ : String = "",
  url~ : String = "",
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  let payload = Json::object({
    "text": Json::string(text),
    "title": Json::string(title),
    "url": Json::string(url),
  }).stringify()
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="native_share", arg=payload, on_done=fn(
        res,
      ) {
        Some(f(res == "true"))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="native_share", arg=payload)
  }
}

///|
/// Issue a `HostEffect` command triggering native haptic feedback / vibration (`NSHapticFeedbackManager::generic()` on macOS).
pub fn[Msg, R] vibrate(
  style~ : HapticStyle = Generic,
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  let arg = style.to_token()
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="native_vibrate", arg~, on_done=fn(res) {
        Some(f(res == "true"))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="native_vibrate", arg~)
  }
}

///|
/// Issue a `HostEffect` command announcing `message` to assistive technologies (`@effect/ui-native/kit/AccessibilityInfo.announce`).
pub fn[Msg, R] announce_accessibility(
  message : String,
  on_done? : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="accessibility_announce", arg=message, on_done=fn(
        res,
      ) {
        Some(f(res == "true"))
      })
    Option::None =>
      @Ui.IssuedCmd::host_effect(kind="accessibility_announce", arg=message)
  }
}

///|
/// Issue a `HostEffect` command running the platform's default Back exit action (`@effect/ui-native/kit/BackHandler.Exit`).
pub fn[Msg, R] back_exit(on_done? : (Bool) -> Msg) -> @Ui.IssuedCmd[Msg, R] {
  match on_done {
    Some(f) =>
      @Ui.IssuedCmd::host_effect(kind="back_exit", on_done=fn(res) {
        Some(f(res == "true"))
      })
    Option::None => @Ui.IssuedCmd::host_effect(kind="back_exit")
  }
}
