///|
fn encode_control_size(sz : ControlSize) -> String {
  match sz {
    Mini => "mini"
    Small => "small"
    Regular => "regular"
    Large => "large"
  }
}

///|
fn decode_control_size(raw : StringView) -> ControlSize? {
  match raw.to_owned() {
    "mini" => Some(Mini)
    "small" => Some(Small)
    "regular" => Some(Regular)
    "large" => Some(Large)
    _ => Option::None
  }
}

///|
fn encode_button_bezel(bezel : SystemButtonBezel) -> String {
  match bezel {
    Push => "push"
    AccentPush => "accent"
    DestructivePush => "destructive"
    Glass => "glass"
    Capsule => "capsule"
    Toolbar => "toolbar"
    Borderless => "borderless"
  }
}

///|
fn decode_button_bezel(raw : StringView) -> SystemButtonBezel? {
  match raw.to_owned() {
    "push" => Some(Push)
    "accent" => Some(AccentPush)
    "destructive" => Some(DestructivePush)
    "glass" => Some(Glass)
    "capsule" => Some(Capsule)
    "toolbar" => Some(Toolbar)
    "borderless" => Some(Borderless)
    _ => Option::None
  }
}

///|
/// Encode a `ChromeMode` into a canonical wire string for `ViewBuilder` properties.
pub fn encode_chrome_mode(mode : ChromeMode) -> String {
  match mode {
    Styled => "styled"
    System(spec) => {
      let base = match spec.kind {
        Button(bezel) => "system:button:" + encode_button_bezel(bezel)
        Switch => "system:switch"
        Checkbox => "system:checkbox"
        Radio => "system:radio"
        PopUp => "system:popup"
        Segmented => "system:segmented"
        Slider => "system:slider"
        Stepper => "system:stepper"
        Progress => "system:progress"
        SearchField => "system:search"
        DatePicker => "system:datepicker"
        ColorWell => "system:colorwell"
        GlassSurface => "system:glass"
      }
      match spec.control_size {
        Some(sz) => base + "@" + encode_control_size(sz)
        Option::None => base
      }
    }
  }
}

///|
/// Decode a canonical wire string produced by `encode_chrome_mode` back into a `ChromeMode`.
pub fn decode_chrome_mode(raw : String) -> ChromeMode? {
  if raw == "styled" {
    return Some(Styled)
  }
  if !raw.has_prefix("system:") {
    return Option::None
  }
  let mut body : StringView = raw[:]
  let mut size : ControlSize? = Option::None
  let parts : Array[StringView] = []
  for part in raw.split("@") {
    parts.push(part)
  }
  if parts.length() == 2 {
    body = parts[0]
    size = decode_control_size(parts[1])
  } else if parts.length() > 2 {
    return Option::None
  }
  let kind : SystemWidgetKind? = match body.to_owned() {
    "system:switch" => Some(Switch)
    "system:checkbox" => Some(Checkbox)
    "system:radio" => Some(Radio)
    "system:popup" => Some(PopUp)
    "system:segmented" => Some(Segmented)
    "system:slider" => Some(Slider)
    "system:stepper" => Some(Stepper)
    "system:progress" => Some(Progress)
    "system:search" => Some(SearchField)
    "system:datepicker" => Some(DatePicker)
    "system:colorwell" => Some(ColorWell)
    "system:glass" => Some(GlassSurface)
    _ =>
      if body.has_prefix("system:button:") {
        let segs : Array[StringView] = []
        for s in body.split(":") {
          segs.push(s)
        }
        if segs.length() == 3 {
          match decode_button_bezel(segs[2]) {
            Some(bezel) => Some(Button(bezel))
            Option::None => Option::None
          }
        } else {
          Option::None
        }
      } else {
        Option::None
      }
  }
  match kind {
    Some(k) => Some(System(SystemChromeSpec::new(k, control_size?=size)))
    Option::None => Option::None
  }
}

///|
/// Parse either CSS cursor tokens (`col-resize`, `grab`, `grabbing`, `ew-resize`,
/// `pointer`) or AppKit-style camelCase names (`colResize`, `openHand`, `closedHand`,
/// `pointingHand`) into `CursorMode`.
pub fn parse_cursor_mode(token : String) -> CursorMode? {
  match token {
    "auto" => Some(Auto)
    "default" | "arrow" => Some(Default)
    "pointer" | "pointingHand" | "pointing_hand" => Some(Pointer)
    "text" | "ibeam" | "iBeam" => Some(Text)
    "not-allowed" | "notAllowed" | "not_allowed" => Some(NotAllowed)
    "grab" | "openHand" | "open_hand" => Some(Grab)
    "grabbing" | "closedHand" | "closed_hand" => Some(Grabbing)
    "move" => Some(Move)
    "ew-resize"
    | "ewResize"
    | "col-resize"
    | "colResize"
    | "col_resize"
    | "resizeLeftRight"
    | "resize_left_right" => Some(ColResize)
    "ns-resize"
    | "nsResize"
    | "row-resize"
    | "rowResize"
    | "row_resize"
    | "resizeUpDown"
    | "resize_up_down" => Some(RowResize)
    "nwse-resize" | "nwseResize" | "nwse_resize" => Some(NwseResize)
    "nesw-resize" | "neswResize" | "nesw_resize" => Some(NeswResize)
    "crosshair" => Some(Crosshair)
    "zoom-in" | "zoomIn" | "zoom_in" => Some(ZoomIn)
    "zoom-out" | "zoomOut" | "zoom_out" => Some(ZoomOut)
    "none" | "invisible" => Some(None_)
    "wait" => Some(Wait)
    "progress" => Some(Progress)
    "help" => Some(Help)
    _ => None
  }
}

///|
/// Convert a cursor token string directly into a CSS `cursor` keyword, if recognized.
pub fn cursor_token_to_css(token : String) -> String? {
  match parse_cursor_mode(token) {
    Some(cm) => Some(cm.to_css())
    None => None
  }
}
