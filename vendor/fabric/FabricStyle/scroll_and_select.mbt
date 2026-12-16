///|
/// Text selection (`user-select`) and scroll CSS (`scroll-behavior`, `scroll-snap-*`,
/// `scroll-padding-*`, `scroll-margin-*`, `overscroll-behavior-*`) elevation from
/// compiled Tailwind v4 cascade rules.

///|
/// Text selection policy applied to a mounted view (`select-*` utilities).
/// `Default` represents no explicit `user-select` utility (clears CSS `user-select` to `""`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum UserSelectMode {
  Default
  None_
  Text
  Auto
  All
}

///|
/// Parse a CSS `user-select` keyword (`""`, `none`, `text`, `auto`, `all`).
pub fn UserSelectMode::parse(s : StringView) -> UserSelectMode? {
  match s.trim() {
    "" => Some(Default)
    "none" => Some(None_)
    "text" => Some(Text)
    "auto" => Some(Auto)
    "all" => Some(All)
    _ => None
  }
}

///|
/// Format `UserSelectMode` as a CSS `user-select` property string (`""` when `Default`).
pub fn UserSelectMode::to_css(self : UserSelectMode) -> String {
  match self {
    Default => ""
    None_ => "none"
    Text => "text"
    Auto => "auto"
    All => "all"
  }
}

///|
/// Return `true` when selection is permitted (`self != None_`).
pub fn UserSelectMode::is_selectable(self : UserSelectMode) -> Bool {
  self != None_
}

///|
/// CSS `scroll-behavior` mode (`scroll-auto`, `scroll-smooth`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ScrollBehaviorMode {
  Default
  Auto
  Smooth
}

///|
/// Parse a CSS `scroll-behavior` keyword (`""`, `auto`, `smooth`).
pub fn ScrollBehaviorMode::parse(s : StringView) -> ScrollBehaviorMode? {
  match s.trim() {
    "" => Some(Default)
    "auto" => Some(Auto)
    "smooth" => Some(Smooth)
    _ => None
  }
}

///|
/// Format `ScrollBehaviorMode` as a CSS `scroll-behavior` string (`""` when `Default`).
pub fn ScrollBehaviorMode::to_css(self : ScrollBehaviorMode) -> String {
  match self {
    Default => ""
    Auto => "auto"
    Smooth => "smooth"
  }
}

///|
/// CSS `scroll-snap-type` axis (`snap-none`, `snap-x`, `snap-y`, `snap-both`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ScrollSnapAxis {
  Default
  None_
  X
  Y
  Both
}

///|
/// CSS `scroll-snap-type` strictness (`snap-proximity`, `snap-mandatory`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ScrollSnapStrictness {
  Proximity
  Mandatory
}

///|
/// CSS `scroll-snap-align` mode (`snap-start`, `snap-end`, `snap-center`, `snap-align-none`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ScrollSnapAlign {
  Default
  None_
  Start
  End
  Center
}

///|
/// Parse a CSS `scroll-snap-align` keyword (`""`, `none`, `start`, `end`, `center`).
pub fn ScrollSnapAlign::parse(s : StringView) -> ScrollSnapAlign? {
  match s.trim() {
    "" => Some(Default)
    "none" => Some(None_)
    "start" => Some(Start)
    "end" => Some(End)
    "center" => Some(Center)
    _ => None
  }
}

///|
/// Format `ScrollSnapAlign` as a CSS `scroll-snap-align` string (`""` when `Default`).
pub fn ScrollSnapAlign::to_css(self : ScrollSnapAlign) -> String {
  match self {
    Default => ""
    None_ => "none"
    Start => "start"
    End => "end"
    Center => "center"
  }
}

///|
/// CSS `scroll-snap-stop` mode (`snap-normal`, `snap-always`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ScrollSnapStop {
  Default
  Normal
  Always
}

///|
/// Parse a CSS `scroll-snap-stop` keyword (`""`, `normal`, `always`).
pub fn ScrollSnapStop::parse(s : StringView) -> ScrollSnapStop? {
  match s.trim() {
    "" => Some(Default)
    "normal" => Some(Normal)
    "always" => Some(Always)
    _ => None
  }
}

///|
/// Format `ScrollSnapStop` as a CSS `scroll-snap-stop` string (`""` when `Default`).
pub fn ScrollSnapStop::to_css(self : ScrollSnapStop) -> String {
  match self {
    Default => ""
    Normal => "normal"
    Always => "always"
  }
}

///|
/// CSS `overscroll-behavior` mode (`overscroll-auto`, `overscroll-contain`, `overscroll-none`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum OverscrollMode {
  Default
  Auto
  Contain
  None_
}

///|
/// Parse a CSS `overscroll-behavior` keyword (`""`, `auto`, `contain`, `none`).
pub fn OverscrollMode::parse(s : StringView) -> OverscrollMode? {
  match s.trim() {
    "" => Some(Default)
    "auto" => Some(Auto)
    "contain" => Some(Contain)
    "none" => Some(None_)
    _ => None
  }
}

///|
/// Format `OverscrollMode` as a CSS `overscroll-behavior` string (`""` when `Default`).
pub fn OverscrollMode::to_css(self : OverscrollMode) -> String {
  match self {
    Default => ""
    Auto => "auto"
    Contain => "contain"
    None_ => "none"
  }
}

///|
/// Resolved scroll-related CSS properties for a view or scroll container.
#derive(Eq, @debug.Debug)
pub(all) struct ScrollStyleSpec {
  behavior : ScrollBehaviorMode
  snap_axis : ScrollSnapAxis
  snap_strictness : ScrollSnapStrictness
  snap_align : ScrollSnapAlign
  snap_stop : ScrollSnapStop
  overscroll : OverscrollMode
  overscroll_x : OverscrollMode
  overscroll_y : OverscrollMode
  pad_top : Double?
  pad_right : Double?
  pad_bottom : Double?
  pad_left : Double?
  margin_top : Double?
  margin_right : Double?
  margin_bottom : Double?
  margin_left : Double?
}

///|
/// Construct an empty, unspecified `ScrollStyleSpec`.
pub fn ScrollStyleSpec::default() -> ScrollStyleSpec {
  {
    behavior: Default,
    snap_axis: Default,
    snap_strictness: Proximity,
    snap_align: Default,
    snap_stop: Default,
    overscroll: Default,
    overscroll_x: Default,
    overscroll_y: Default,
    pad_top: None,
    pad_right: None,
    pad_bottom: None,
    pad_left: None,
    margin_top: None,
    margin_right: None,
    margin_bottom: None,
    margin_left: None,
  }
}

///|
/// Return `true` when any scroll CSS property is explicitly specified on `self`.
pub fn ScrollStyleSpec::is_specified(self : ScrollStyleSpec) -> Bool {
  self.behavior != Default ||
  self.snap_axis != Default ||
  self.snap_align != Default ||
  self.snap_stop != Default ||
  self.overscroll != Default ||
  self.overscroll_x != Default ||
  self.overscroll_y != Default ||
  self.pad_top is Some(_) ||
  self.pad_right is Some(_) ||
  self.pad_bottom is Some(_) ||
  self.pad_left is Some(_) ||
  self.margin_top is Some(_) ||
  self.margin_right is Some(_) ||
  self.margin_bottom is Some(_) ||
  self.margin_left is Some(_)
}

///|
/// Format `scroll-behavior` CSS string (`""` when unspecified).
pub fn ScrollStyleSpec::behavior_css(self : ScrollStyleSpec) -> String {
  self.behavior.to_css()
}

///|
/// Format `scroll-snap-type` CSS string (`""`, `"none"`, `"x proximity"`, `"x mandatory"`, ...).
pub fn ScrollStyleSpec::snap_type_css(self : ScrollStyleSpec) -> String {
  let strict = match self.snap_strictness {
    Mandatory => "mandatory"
    Proximity => "proximity"
  }
  match self.snap_axis {
    Default => ""
    None_ => "none"
    X => "x \{strict}"
    Y => "y \{strict}"
    Both => "both \{strict}"
  }
}

///|
/// Format `scroll-snap-align` CSS string (`""` when unspecified).
pub fn ScrollStyleSpec::snap_align_css(self : ScrollStyleSpec) -> String {
  self.snap_align.to_css()
}

///|
/// Format `scroll-snap-stop` CSS string (`""` when unspecified).
pub fn ScrollStyleSpec::snap_stop_css(self : ScrollStyleSpec) -> String {
  self.snap_stop.to_css()
}

///|
/// Format shorthand `overscroll-behavior` CSS string (`""` when unspecified).
pub fn ScrollStyleSpec::overscroll_css(self : ScrollStyleSpec) -> String {
  self.overscroll.to_css()
}

///|
/// Format `overscroll-behavior-x` CSS string (`""` when unspecified).
pub fn ScrollStyleSpec::overscroll_x_css(self : ScrollStyleSpec) -> String {
  self.overscroll_x.to_css()
}

///|
/// Format `overscroll-behavior-y` CSS string (`""` when unspecified).
pub fn ScrollStyleSpec::overscroll_y_css(self : ScrollStyleSpec) -> String {
  self.overscroll_y.to_css()
}

///|
/// Return effective horizontal `OverscrollMode` (`overscroll_x` falling back to `overscroll`).
pub fn ScrollStyleSpec::effective_overscroll_x(
  self : ScrollStyleSpec,
) -> OverscrollMode {
  if self.overscroll_x != Default {
    self.overscroll_x
  } else {
    self.overscroll
  }
}

///|
/// Return effective vertical `OverscrollMode` (`overscroll_y` falling back to `overscroll`).
pub fn ScrollStyleSpec::effective_overscroll_y(
  self : ScrollStyleSpec,
) -> OverscrollMode {
  if self.overscroll_y != Default {
    self.overscroll_y
  } else {
    self.overscroll
  }
}

///|
/// Return effective `OverscrollMode` along the vertical (`vertical=true`) or horizontal axis.
pub fn ScrollStyleSpec::effective_overscroll(
  self : ScrollStyleSpec,
  vertical~ : Bool,
) -> OverscrollMode {
  if vertical {
    self.effective_overscroll_y()
  } else {
    self.effective_overscroll_x()
  }
}

///|
/// Return `true` when any `scroll-padding-*` side is specified.
pub fn ScrollStyleSpec::has_padding(self : ScrollStyleSpec) -> Bool {
  self.pad_top is Some(_) ||
  self.pad_right is Some(_) ||
  self.pad_bottom is Some(_) ||
  self.pad_left is Some(_)
}

///|
/// Return `(top, right, bottom, left)` scroll padding insets in logical points (`0.0` for unset edges).
pub fn ScrollStyleSpec::padding_insets(
  self : ScrollStyleSpec,
) -> (Double, Double, Double, Double) {
  (
    self.pad_top.unwrap_or(0.0),
    self.pad_right.unwrap_or(0.0),
    self.pad_bottom.unwrap_or(0.0),
    self.pad_left.unwrap_or(0.0),
  )
}

///|
fn opt_px_to_css(v : Double?) -> String {
  match v {
    Some(px) => "\{px}px"
    None => ""
  }
}

///|
/// Format `scroll-padding-top` CSS string (`""` when unset).
pub fn ScrollStyleSpec::padding_top_css(self : ScrollStyleSpec) -> String {
  opt_px_to_css(self.pad_top)
}

///|
/// Format `scroll-padding-right` CSS string (`""` when unset).
pub fn ScrollStyleSpec::padding_right_css(self : ScrollStyleSpec) -> String {
  opt_px_to_css(self.pad_right)
}

///|
/// Format `scroll-padding-bottom` CSS string (`""` when unset).
pub fn ScrollStyleSpec::padding_bottom_css(self : ScrollStyleSpec) -> String {
  opt_px_to_css(self.pad_bottom)
}

///|
/// Format `scroll-padding-left` CSS string (`""` when unset).
pub fn ScrollStyleSpec::padding_left_css(self : ScrollStyleSpec) -> String {
  opt_px_to_css(self.pad_left)
}

///|
/// Format `scroll-margin-top` CSS string (`""` when unset).
pub fn ScrollStyleSpec::margin_top_css(self : ScrollStyleSpec) -> String {
  opt_px_to_css(self.margin_top)
}

///|
/// Format `scroll-margin-right` CSS string (`""` when unset).
pub fn ScrollStyleSpec::margin_right_css(self : ScrollStyleSpec) -> String {
  opt_px_to_css(self.margin_right)
}

///|
/// Format `scroll-margin-bottom` CSS string (`""` when unset).
pub fn ScrollStyleSpec::margin_bottom_css(self : ScrollStyleSpec) -> String {
  opt_px_to_css(self.margin_bottom)
}

///|
/// Format `scroll-margin-left` CSS string (`""` when unset).
pub fn ScrollStyleSpec::margin_left_css(self : ScrollStyleSpec) -> String {
  opt_px_to_css(self.margin_left)
}
