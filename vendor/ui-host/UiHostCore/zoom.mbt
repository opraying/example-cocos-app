///|
/// Phase of a trackpad pinch-to-zoom (`magnifyWithEvent:`) or `Cmd+wheel` zoom gesture.
#derive(Eq, Debug)
pub(all) enum ZoomPhase {
  Start
  Move
  End
  Cancel
}

///|
pub fn ZoomPhase::to_token(self : ZoomPhase) -> String {
  match self {
    Start => "start"
    Move => "move"
    End => "end"
    Cancel => "cancel"
  }
}

///|
pub fn ZoomPhase::from_token(token : String) -> ZoomPhase? {
  match token {
    "start" => Some(Start)
    "move" => Some(Move)
    "end" => Some(End)
    "cancel" => Some(Cancel)
    _ => None
  }
}

///|
pub impl Show for ZoomPhase with fn output(self, logger) {
  logger.write_string(self.to_token())
}

///|
/// Input device origin of a `ZoomGesture`.
#derive(Eq, Debug)
pub(all) enum ZoomSource {
  Pinch
  Wheel
}

///|
pub fn ZoomSource::to_token(self : ZoomSource) -> String {
  match self {
    Pinch => "pinch"
    Wheel => "wheel"
  }
}

///|
pub fn ZoomSource::from_token(token : String) -> ZoomSource? {
  match token {
    "pinch" => Some(Pinch)
    "wheel" => Some(Wheel)
    _ => None
  }
}

///|
pub impl Show for ZoomSource with fn output(self, logger) {
  logger.write_string(self.to_token())
}

///|
/// Incremental zoom gesture payload emitted via `HostEvent::zoom(...)` (`Custom("zoom", ...)`).
#derive(Eq, Debug)
pub(all) struct ZoomGesture {
  phase : ZoomPhase
  source : ZoomSource
  delta : Double
  scale : Double
  x : Double
  y : Double
}

///|
pub fn ZoomGesture::make(
  phase~ : ZoomPhase = Move,
  source~ : ZoomSource = Pinch,
  delta~ : Double,
  scale? : Double,
  x~ : Double = 0.0,
  y~ : Double = 0.0,
) -> ZoomGesture {
  let raw_scale = scale.unwrap_or(1.0 + delta)
  let safe_scale = if raw_scale < 0.05 { 0.05 } else { raw_scale }
  { phase, source, delta, scale: safe_scale, x, y, }
}

///|
pub fn ZoomGesture::encode(self : ZoomGesture) -> String {
  "\{self.phase.to_token()},\{self.source.to_token()},\{self.delta},\{self.scale},\{self.x},\{self.y}"
}

///|
pub fn ZoomGesture::decode(raw : String) -> ZoomGesture? {
  let parts : Array[StringView] = []
  for part in raw.split(",") {
    parts.push(part)
  }
  if parts.length() != 6 {
    return None
  }
  guard ZoomPhase::from_token(parts[0].to_owned()) is Some(phase) else {
    return None
  }
  guard ZoomSource::from_token(parts[1].to_owned()) is Some(source) else {
    return None
  }
  guard parse_double_wire(parts[2]) is Some(delta) else { return None }
  guard parse_double_wire(parts[3]) is Some(scale) else { return None }
  guard parse_double_wire(parts[4]) is Some(x) else { return None }
  guard parse_double_wire(parts[5]) is Some(y) else { return None }
  Some({ phase, source, delta, scale, x, y, })
}

///|
pub impl Show for ZoomGesture with fn output(self, logger) {
  logger.write_string(
    "ZoomGesture(\{self.phase.to_token()}, \{self.source.to_token()}, delta=\{self.delta}, scale=\{self.scale}, x=\{self.x}, y=\{self.y})",
  )
}

///|
/// Wrap `gesture` into the canonical `HostEvent::Custom("zoom", ...)` payload.
pub fn HostEvent::zoom(gesture : ZoomGesture) -> HostEvent {
  Custom("zoom", [Str(gesture.encode())])
}

///|
/// Extract a typed `ZoomGesture` when `self` is a zoom event.
pub fn HostEvent::as_zoom(self : HostEvent) -> ZoomGesture? {
  match self {
    Custom("zoom", args) =>
      match args.get(0) {
        Some(Str(raw)) => ZoomGesture::decode(raw)
        _ => None
      }
    _ => None
  }
}

///|
/// Parse either CSS cursor tokens (`col-resize`, `grab`, `grabbing`, `ew-resize`,
/// `pointer`) or AppKit-style camelCase names (`colResize`, `openHand`, `closedHand`,
/// `pointingHand`) into `@FabricStyle.CursorMode`.
pub fn cursor_token_to_css(token : String) -> String? {
  match parse_cursor_mode(token) {
    Some(cm) => Some(cm.to_css())
    None => None
  }
}

///|
pub fn parse_cursor_mode(token : String) -> @FabricStyle.CursorMode? {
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
