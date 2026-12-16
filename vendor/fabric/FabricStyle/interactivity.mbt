///|
/// Platform-neutral interactivity style specifications (`PointerEventsMode`,
/// `TouchActionSpec`, `CursorMode`) resolved through `StyleEngine` and projected
/// into `VisualPatch` / `ViewPropsPatch`.

///|
/// Hit-testing policy applied to a mounted view (`pointer-events-*`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum PointerEventsMode {
  Auto
  BoxNone
  BoxOnly
  None_
}

///|
/// Parse a CSS / Tailwind `pointer-events` keyword (`auto`, `none`, `box-only`,
/// `box-none`, `bounding-box`). Unmapped SVG paint/stroke/fill keywords return `None`.
pub fn PointerEventsMode::parse(s : StringView) -> PointerEventsMode? {
  match s.trim() {
    "auto" | "bounding-box" => Some(Auto)
    "none" => Some(None_)
    "box-only" => Some(BoxOnly)
    "box-none" => Some(BoxNone)
    _ => None
  }
}

///|
/// Format `PointerEventsMode` as its canonical keyword (`auto`, `box-none`, `box-only`, `none`).
pub fn PointerEventsMode::to_css(self : PointerEventsMode) -> String {
  match self {
    Auto => "auto"
    BoxNone => "box-none"
    BoxOnly => "box-only"
    None_ => "none"
  }
}

///|
/// Format `PointerEventsMode` as a standard DOM CSS `pointer-events` value (`auto` or `none`).
pub fn PointerEventsMode::to_web_css(self : PointerEventsMode) -> String {
  match self {
    Auto | BoxOnly => "auto"
    BoxNone | None_ => "none"
  }
}

///|
/// Return `true` when the node itself can receive pointer hits (`Auto` or `BoxOnly`).
pub fn PointerEventsMode::allows_self_hit(self : PointerEventsMode) -> Bool {
  match self {
    Auto | BoxOnly => true
    BoxNone | None_ => false
  }
}

///|
/// Return `true` when descendant nodes can receive pointer hits (`Auto` or `BoxNone`).
pub fn PointerEventsMode::allows_children_hit(self : PointerEventsMode) -> Bool {
  match self {
    Auto | BoxNone => true
    BoxOnly | None_ => false
  }
}

///|
/// Resolved CSS / Tailwind `touch-action` gesture negotiation policy for a mounted view.
#derive(Eq, Hash, @debug.Debug)
pub(all) struct TouchActionSpec {
  specified : Bool
  is_auto : Bool
  manipulation : Bool
  pan_x : Bool
  pan_y : Bool
  pinch : Bool
  unmapped : Bool
}

///|
/// Default unspecified `TouchActionSpec` (preserves platform defaults; emits no patch).
pub fn TouchActionSpec::default() -> TouchActionSpec {
  {
    specified: false,
    is_auto: false,
    manipulation: false,
    pan_x: false,
    pan_y: false,
    pinch: false,
    unmapped: false,
  }
}

///|
/// Explicit `touch-action: auto` policy (allows panning and pinch-zoom under platform defaults).
pub fn TouchActionSpec::auto() -> TouchActionSpec {
  {
    specified: true,
    is_auto: true,
    manipulation: false,
    pan_x: true,
    pan_y: true,
    pinch: true,
    unmapped: false,
  }
}

///|
/// Explicit `touch-action: none` policy (disables OS pan and pinch negotiation).
pub fn TouchActionSpec::none() -> TouchActionSpec {
  {
    specified: true,
    is_auto: false,
    manipulation: false,
    pan_x: false,
    pan_y: false,
    pinch: false,
    unmapped: false,
  }
}

///|
/// Explicit `touch-action: manipulation` policy (allows pan-x, pan-y, and pinch-zoom).
pub fn TouchActionSpec::manipulation() -> TouchActionSpec {
  {
    specified: true,
    is_auto: false,
    manipulation: true,
    pan_x: true,
    pan_y: true,
    pinch: true,
    unmapped: false,
  }
}

///|
/// Return `true` when any `touch-action` utility or override was specified on this node.
pub fn TouchActionSpec::is_specified(self : TouchActionSpec) -> Bool {
  self.specified
}

///|
/// Return `true` when horizontal touch panning is allowed (`!specified`, `is_auto`, or `pan_x`).
pub fn TouchActionSpec::allows_pan_x(self : TouchActionSpec) -> Bool {
  !self.specified || self.is_auto || self.pan_x
}

///|
/// Return `true` when vertical touch panning is allowed (`!specified`, `is_auto`, or `pan_y`).
pub fn TouchActionSpec::allows_pan_y(self : TouchActionSpec) -> Bool {
  !self.specified || self.is_auto || self.pan_y
}

///|
/// Return `true` when pinch-zoom gestures are allowed (`!specified`, `is_auto`, or `pinch`).
pub fn TouchActionSpec::allows_pinch(self : TouchActionSpec) -> Bool {
  !self.specified || self.is_auto || self.pinch
}

///|
fn is_touch_action_keyword(kw : StringView) -> Bool {
  match kw {
    "auto"
    | "none"
    | "manipulation"
    | "pan-x"
    | "pan-y"
    | "pinch-zoom"
    | "pan-left"
    | "pan-right"
    | "pan-up"
    | "pan-down" => true
    _ => false
  }
}

///|
fn touch_action_normalize_raw(raw : StringView) -> String {
  let buf = StringBuilder()
  for c in raw.trim() {
    if c == '_' {
      buf.write_char(' ')
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Fold a CSS `touch-action` property value onto `self`, composing orthogonal
/// axis/pinch keywords (`pan-x`, `pan-y`, `pinch-zoom`) while resetting on
/// `auto`, `none`, or `manipulation`.
pub fn TouchActionSpec::apply_css_value(
  self : TouchActionSpec,
  raw : StringView,
) -> TouchActionSpec {
  let normalized = touch_action_normalize_raw(raw)
  let trimmed = normalized.trim()
  if trimmed.is_empty() {
    return TouchActionSpec::default()
  }
  let mut cur = self
  for part in trimmed.split(" ") {
    let kw = part.trim()
    if kw.is_empty() {
      continue
    }
    match kw {
      "auto" => cur = TouchActionSpec::auto()
      "none" => cur = TouchActionSpec::none()
      "manipulation" => cur = TouchActionSpec::manipulation()
      "pan-x" =>
        if !cur.specified || cur.is_auto || cur.manipulation {
          cur = { ..TouchActionSpec::none(), pan_x: true, }
        } else {
          cur = { ..cur, pan_x: true, }
        }
      "pan-y" =>
        if !cur.specified || cur.is_auto || cur.manipulation {
          cur = { ..TouchActionSpec::none(), pan_y: true, }
        } else {
          cur = { ..cur, pan_y: true, }
        }
      "pinch-zoom" =>
        if !cur.specified || cur.is_auto || cur.manipulation {
          cur = { ..TouchActionSpec::none(), pinch: true, }
        } else {
          cur = { ..cur, pinch: true, }
        }
      "pan-left" | "pan-right" | "pan-up" | "pan-down" =>
        if !cur.specified || cur.is_auto || cur.manipulation {
          cur = { ..TouchActionSpec::none(), unmapped: true, }
        } else {
          cur = { ..cur, unmapped: true, }
        }
      _ => ()
    }
  }
  cur
}

///|
/// Parse a CSS `touch-action` value (`""`, `auto`, `none`, `manipulation`,
/// `pan-x`, `pan-y`, `pinch-zoom`, one-way pans, or space-separated combinations).
pub fn TouchActionSpec::parse(raw : StringView) -> TouchActionSpec? {
  let normalized = touch_action_normalize_raw(raw)
  let trimmed = normalized.trim()
  if trimmed.is_empty() {
    return Some(TouchActionSpec::default())
  }
  let mut any_tok = false
  for part in trimmed.split(" ") {
    let kw = part.trim()
    if kw.is_empty() {
      continue
    }
    if !is_touch_action_keyword(kw) {
      return None
    }
    any_tok = true
  }
  if !any_tok {
    return Some(TouchActionSpec::default())
  }
  Some(TouchActionSpec::default().apply_css_value(trimmed))
}

///|
/// Format `TouchActionSpec` as a CSS `touch-action` value (`""` when unspecified).
pub fn TouchActionSpec::to_css(self : TouchActionSpec) -> String {
  if !self.specified {
    return ""
  }
  if self.is_auto {
    return "auto"
  }
  if self.manipulation {
    return "manipulation"
  }
  let buf = StringBuilder()
  let mut has = false
  if self.pan_x {
    buf.write_string("pan-x")
    has = true
  }
  if self.pan_y {
    if has {
      buf.write_char(' ')
    }
    buf.write_string("pan-y")
    has = true
  }
  if self.pinch {
    if has {
      buf.write_char(' ')
    }
    buf.write_string("pinch-zoom")
    has = true
  }
  if has {
    buf.to_string()
  } else {
    "none"
  }
}

///|
/// Complete canonical CSS / Tailwind pointer cursor style (`0..20`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum CursorMode {
  Auto
  Default
  Pointer
  Text
  NotAllowed
  Grab
  Grabbing
  EwResize
  NsResize
  NeswResize
  NwseResize
  ColResize
  RowResize
  Move
  Crosshair
  Wait
  Progress
  ZoomIn
  ZoomOut
  None_
  Help
}

///|
/// Convert a `@TailwindTokens.CursorStyleSpec` into `CursorMode`.
pub fn CursorMode::from_tailwind(
  c : @TailwindTokens.CursorStyleSpec,
) -> CursorMode {
  match c {
    Auto => Auto
    Default => Default
    Pointer => Pointer
    Text => Text
    NotAllowed => NotAllowed
    Grab => Grab
    Grabbing => Grabbing
    ColResize => ColResize
    RowResize => RowResize
    Crosshair => Crosshair
    Move => Move
    ZoomIn => ZoomIn
    ZoomOut => ZoomOut
    None => None_
  }
}

///|
fn sv_cmp_str(a : StringView, b : String) -> Int32 {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i in 0..<n {
    let ca = a.unsafe_get(i)
    let cb = b.unsafe_get(i)
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
fn sv_eq(a : StringView, b : String) -> Bool {
  sv_cmp_str(a, b) == 0
}

///|
fn[T] bsearch_sv(table : ReadOnlyArray[(String, T)], key : StringView) -> T? {
  let mut lo = 0
  let mut hi = table.length() - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let entry = table[mid]
    let c = sv_cmp_str(key, entry.0)
    if c == 0 {
      return Some(entry.1)
    } else if c < 0 {
      hi = mid - 1
    } else {
      lo = mid + 1
    }
  }
  None
}

///|
let cursor_mode_table : ReadOnlyArray[(String, CursorMode)] = [
  ("auto", Auto),
  ("col-resize", ColResize),
  ("crosshair", Crosshair),
  ("default", Default),
  ("ew-resize", EwResize),
  ("grab", Grab),
  ("grabbing", Grabbing),
  ("help", Help),
  ("move", Move),
  ("nesw-resize", NeswResize),
  ("none", None_),
  ("not-allowed", NotAllowed),
  ("ns-resize", NsResize),
  ("nwse-resize", NwseResize),
  ("pointer", Pointer),
  ("progress", Progress),
  ("row-resize", RowResize),
  ("text", Text),
  ("wait", Wait),
  ("zoom-in", ZoomIn),
  ("zoom-out", ZoomOut),
]

///|
/// Parse a CSS / Tailwind cursor keyword (`auto`, `default`, `pointer`, `text`,
/// `not-allowed`, `grab`, `grabbing`, resize axes, `move`, `crosshair`, `wait`,
/// `progress`, `zoom-in`, `zoom-out`, `none`, `help`).
pub fn CursorMode::parse(s : StringView) -> CursorMode? {
  bsearch_sv(cursor_mode_table, s.trim())
}

///|
/// Convert `CursorMode` into its stable integer driver code (`0..20`).
pub fn CursorMode::to_code(self : CursorMode) -> Int32 {
  match self {
    Auto => 0
    Default => 1
    Pointer => 2
    Text => 3
    NotAllowed => 4
    Grab => 5
    Grabbing => 6
    EwResize => 7
    NsResize => 8
    NeswResize => 9
    NwseResize => 10
    ColResize => 11
    RowResize => 12
    Move => 13
    Crosshair => 14
    Wait => 15
    Progress => 16
    ZoomIn => 17
    ZoomOut => 18
    None_ => 19
    Help => 20
  }
}

///|
/// Convert a driver cursor integer code (`0..20`) into `CursorMode` (unknown codes fall back to `Auto`).
pub fn CursorMode::from_code(code : Int32) -> CursorMode {
  match code {
    1 => Default
    2 => Pointer
    3 => Text
    4 => NotAllowed
    5 => Grab
    6 => Grabbing
    7 => EwResize
    8 => NsResize
    9 => NeswResize
    10 => NwseResize
    11 => ColResize
    12 => RowResize
    13 => Move
    14 => Crosshair
    15 => Wait
    16 => Progress
    17 => ZoomIn
    18 => ZoomOut
    19 => None_
    20 => Help
    _ => Auto
  }
}

///|
/// Return the canonical CSS `cursor` keyword for `self`.
pub fn CursorMode::to_css(self : CursorMode) -> String {
  match self {
    Auto => "auto"
    Default => "default"
    Pointer => "pointer"
    Text => "text"
    NotAllowed => "not-allowed"
    Grab => "grab"
    Grabbing => "grabbing"
    EwResize => "ew-resize"
    NsResize => "ns-resize"
    NeswResize => "nesw-resize"
    NwseResize => "nwse-resize"
    ColResize => "col-resize"
    RowResize => "row-resize"
    Move => "move"
    Crosshair => "crosshair"
    Wait => "wait"
    Progress => "progress"
    ZoomIn => "zoom-in"
    ZoomOut => "zoom-out"
    None_ => "none"
    Help => "help"
  }
}
