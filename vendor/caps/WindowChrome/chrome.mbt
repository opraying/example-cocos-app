///|
/// OX-228 chrome fields after preset expand. `None` means omit on the wire.
#derive(Eq, Debug)
pub(all) struct ChromeFields {
  titlebar_style : String?
  window_material : String?
  sidebar_material : String?
  content_material : String?
  trailing_material : String?
  transparent : Bool?
}

///|
/// Guest / HostBoot input. `window_chrome` is a preset name.
#derive(Eq, Debug)
pub(all) struct ChromeInput {
  window_chrome : String?
  titlebar_style : String?
  window_material : String?
  sidebar_material : String?
  content_material : String?
  trailing_material : String?
  transparent : Bool?
}

///|
pub let empty_fields : ChromeFields = {
  titlebar_style: None,
  window_material: None,
  sidebar_material: None,
  content_material: None,
  trailing_material: None,
  transparent: None,
}

///|
pub let material_names : Array[String] = [
  "under-window", "sidebar", "hud", "popover", "sheet", "titlebar", "header-view",
  "content-background", "window-background", "menu", "selection", "full-screen-ui",
  "tool-tip", "under-page-background",
]

///|
pub let preset_names : Array[String] = [
  "macos", "opaque", "glass", "glass-sidebar", "glass-hud", "glass-popover", "glass-sheet",
]

///|
pub let toolbar_style_names : Array[String] = [
  "automatic", "expanded", "unified", "unifiedCompact",
]

///|
pub let titlebar_separator_names : Array[String] = [
  "automatic", "none", "line", "shadow",
]

///|
fn has_name(names : Array[String], s : String) -> Bool {
  for n in names {
    if n == s {
      return true
    }
  }
  false
}

///|
pub fn is_window_material_name(s : String) -> Bool {
  has_name(material_names, s)
}

///|
pub fn is_toolbar_style_name(s : String) -> Bool {
  has_name(toolbar_style_names, s)
}

///|
pub fn is_titlebar_separator_style_name(s : String) -> Bool {
  has_name(titlebar_separator_names, s)
}

///|
pub fn is_window_chrome_preset(s : String) -> Bool {
  has_name(preset_names, s)
}

///|
fn fields(titlebar_style : String?, window_material : String?) -> ChromeFields {
  {
    titlebar_style,
    window_material,
    sidebar_material: None,
    content_material: None,
    trailing_material: None,
    transparent: None,
  }
}

///|
/// Unknown names yield empty fields (same as TS `expandWindowChrome`).
pub fn expand_window_chrome(preset : String) -> ChromeFields {
  match preset {
    "macos" => fields(Some("transparent"), None)
    "opaque" => fields(Some("default"), None)
    "glass" => fields(Some("transparent"), Some("under-window"))
    "glass-sidebar" => fields(Some("transparent"), Some("sidebar"))
    "glass-hud" => fields(Some("transparent"), Some("hud"))
    "glass-popover" => fields(Some("transparent"), Some("popover"))
    "glass-sheet" => fields(Some("transparent"), Some("sheet"))
    _ => empty_fields
  }
}

///|
/// Preset first; explicit keys win. Slot materials are explicit-only.
/// `transparent: false` is forwarded so the host can restore an opaque plate.
pub fn resolve_window_chrome(input : ChromeInput) -> ChromeFields {
  let base = match input.window_chrome {
    Some(name) => expand_window_chrome(name)
    None => empty_fields
  }
  let transparent = match input.transparent {
    Some(t) => Some(t)
    None =>
      match base.transparent {
        Some(true) => Some(true)
        _ => None
      }
  }
  {
    titlebar_style: match input.titlebar_style {
      Some(s) => Some(s)
      None => base.titlebar_style
    },
    window_material: match input.window_material {
      Some(s) => Some(s)
      None => base.window_material
    },
    sidebar_material: input.sidebar_material,
    content_material: input.content_material,
    trailing_material: input.trailing_material,
    transparent,
  }
}
