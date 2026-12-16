///|
/// Cross-axis / content alignment token for native containers and text widgets.
#derive(Eq, Debug)
pub(all) enum Align {
  Start
  Center
  End
  Stretch
}

///|
pub impl Show for Align with fn output(self, logger) {
  logger.write_string(
    match self {
      Start => "Start"
      Center => "Center"
      End => "End"
      Stretch => "Stretch"
    },
  )
}

///|
/// Encode `Align` into a canonical token string.
pub fn Align::to_token(self : Align) -> String {
  match self {
    Start => "start"
    Center => "center"
    End => "end"
    Stretch => "stretch"
  }
}

///|
/// Parse a canonical `Align` token string.
pub fn Align::from_token(raw : String) -> Align? {
  match raw {
    "start" => Some(Start)
    "center" => Some(Center)
    "end" => Some(End)
    "stretch" => Some(Stretch)
    _ => Option::None
  }
}

///|
/// Main-axis content justification token for flex and grid containers.
#derive(Eq, Debug)
pub(all) enum Justify {
  Start
  Center
  End
  SpaceBetween
  SpaceAround
  SpaceEvenly
}

///|
pub impl Show for Justify with fn output(self, logger) {
  logger.write_string(
    match self {
      Start => "Start"
      Center => "Center"
      End => "End"
      SpaceBetween => "SpaceBetween"
      SpaceAround => "SpaceAround"
      SpaceEvenly => "SpaceEvenly"
    },
  )
}

///|
/// Encode `Justify` into a canonical token string.
pub fn Justify::to_token(self : Justify) -> String {
  match self {
    Start => "start"
    Center => "center"
    End => "end"
    SpaceBetween => "space_between"
    SpaceAround => "space_around"
    SpaceEvenly => "space_evenly"
  }
}

///|
/// Parse a canonical `Justify` token string.
pub fn Justify::from_token(raw : String) -> Justify? {
  match raw {
    "start" => Some(Start)
    "center" => Some(Center)
    "end" => Some(End)
    "space_between" => Some(SpaceBetween)
    "space_around" => Some(SpaceAround)
    "space_evenly" => Some(SpaceEvenly)
    _ => Option::None
  }
}

///|
/// Flex-line wrapping behavior token for stack containers.
#derive(Eq, Debug)
pub(all) enum WrapMode {
  NoWrap
  Wrap
}

///|
pub impl Show for WrapMode with fn output(self, logger) {
  logger.write_string(
    match self {
      NoWrap => "NoWrap"
      Wrap => "Wrap"
    },
  )
}

///|
/// Encode `WrapMode` into a canonical token string.
pub fn WrapMode::to_token(self : WrapMode) -> String {
  match self {
    NoWrap => "nowrap"
    Wrap => "wrap"
  }
}

///|
/// Parse a canonical `WrapMode` token string.
pub fn WrapMode::from_token(raw : String) -> WrapMode? {
  match raw {
    "nowrap" => Some(NoWrap)
    "wrap" => Some(Wrap)
    _ => Option::None
  }
}

///|
/// CSS Grid track sizing token (`Px`, `Fr`, `Percent`, `Auto`, or `MinMaxPxFr`).
#derive(Eq, Debug)
pub(all) enum GridTrack {
  Px(Double)
  Fr(Double)
  Percent(Double)
  Auto
  MinMaxPxFr(Double, Double)
}

///|
pub impl Show for GridTrack with fn output(self, logger) {
  match self {
    Px(v) => logger.write_string("Px(\{v})")
    Fr(v) => logger.write_string("Fr(\{v})")
    Percent(v) => logger.write_string("Percent(\{v})")
    Auto => logger.write_string("Auto")
    MinMaxPxFr(min_px, max_fr) =>
      logger.write_string("MinMaxPxFr(\{min_px}, \{max_fr})")
  }
}

///|
/// Encode a single `GridTrack` into a compact canonical token string.
pub fn GridTrack::to_token(self : GridTrack) -> String {
  match self {
    Px(v) => "px:\{v}"
    Fr(v) => "fr:\{v}"
    Percent(v) => "pct:\{v}"
    Auto => "auto"
    MinMaxPxFr(min_px, max_fr) => "minmax:\{min_px}:\{max_fr}"
  }
}

///|
/// Parse a single `GridTrack` from its compact canonical token string.
pub fn GridTrack::from_token(raw : String) -> GridTrack? {
  let trimmed = raw.trim()
  if trimmed == "auto" {
    return Some(Auto)
  }
  let parts : Array[StringView] = []
  for part in trimmed.split(":") {
    parts.push(part)
  }
  match parts {
    [tag, v_str] =>
      match parse_double_view(v_str) {
        Some(v) =>
          if tag == "px" {
            Some(Px(v))
          } else if tag == "fr" {
            Some(Fr(v))
          } else if tag == "pct" {
            Some(Percent(v))
          } else {
            Option::None
          }
        Option::None => Option::None
      }
    [tag, min_str, max_str] if tag == "minmax" =>
      match (parse_double_view(min_str), parse_double_view(max_str)) {
        (Some(min_px), Some(max_fr)) => Some(MinMaxPxFr(min_px, max_fr))
        _ => Option::None
      }
    _ => Option::None
  }
}

///|
/// Encode a list of `GridTrack` definitions into a compact `;`-delimited wire string.
pub fn encode_grid_tracks(tracks : ArrayView[GridTrack]) -> String {
  if tracks.is_empty() {
    return ""
  }
  let buf = StringBuilder()
  for i, track in tracks {
    if i > 0 {
      buf.write_char(';')
    }
    buf.write_string(track.to_token())
  }
  buf.to_string()
}

///|
/// Decode a compact `;`-delimited wire string into `Array[GridTrack]`.
pub fn decode_grid_tracks(raw : String) -> Array[GridTrack] {
  if raw.is_empty() {
    return []
  }
  let out : Array[GridTrack] = []
  for part in raw.split(";") {
    match GridTrack::from_token(part.to_owned()) {
      Some(track) => out.push(track)
      Option::None => ()
    }
  }
  out
}

///|
/// Edge padding insets (`top`, `right`, `bottom`, `left` in points / logical pixels).
#derive(Eq, Debug)
pub(all) struct Insets {
  top : Double
  right : Double
  bottom : Double
  left : Double
}

///|
pub impl Show for Insets with fn output(self, logger) {
  logger.write_string("Insets(top=")
  logger.write_string(self.top.to_string())
  logger.write_string(", right=")
  logger.write_string(self.right.to_string())
  logger.write_string(", bottom=")
  logger.write_string(self.bottom.to_string())
  logger.write_string(", left=")
  logger.write_string(self.left.to_string())
  logger.write_string(")")
}

///|
/// Zero insets on all edges.
pub fn Insets::zero() -> Insets {
  { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0, }
}

///|
/// Uniform insets on all four edges.
pub fn Insets::all(value : Double) -> Insets {
  { top: value, right: value, bottom: value, left: value, }
}

///|
/// Symmetric horizontal (`left`/`right`) and vertical (`top`/`bottom`) insets.
pub fn Insets::xy(horizontal : Double, vertical : Double) -> Insets {
  { top: vertical, right: horizontal, bottom: vertical, left: horizontal, }
}

///|
/// Construct `Insets` with explicit optional edge values (defaulting to `0.0`).
pub fn Insets::make(
  top~ : Double = 0.0,
  right~ : Double = 0.0,
  bottom~ : Double = 0.0,
  left~ : Double = 0.0,
) -> Insets {
  { top, right, bottom, left, }
}

///|
/// Encode `Insets` in `top,right,bottom,left` wire format.
pub fn Insets::encode(self : Insets) -> String {
  "\{self.top},\{self.right},\{self.bottom},\{self.left}"
}

///|
fn parse_double_view(raw : StringView) -> Double? {
  let trimmed = raw.trim()
  if trimmed.is_empty() {
    return Option::None
  }
  let v = @string.parse_double(trimmed) catch { _ => return Option::None }
  if v.is_nan() || v.is_inf() {
    Option::None
  } else {
    Some(v)
  }
}

///|
/// Parse a wire-encoded floating-point string into `Double?` (used by `UiNativeReconciler` dynamic props).
pub fn parse_double_wire(raw : StringView) -> Double? {
  parse_double_view(raw)
}

///|
/// Decode `Insets` from `top,right,bottom,left` wire format.
pub fn Insets::decode(raw : String) -> Insets? {
  let parts : Array[StringView] = []
  for part in raw.split(",") {
    parts.push(part)
  }
  if parts.length() != 4 {
    return Option::None
  }
  match
    (
      parse_double_view(parts[0]),
      parse_double_view(parts[1]),
      parse_double_view(parts[2]),
      parse_double_view(parts[3]),
    ) {
    (Some(top), Some(right), Some(bottom), Some(left)) =>
      Some({ top, right, bottom, left, })
    _ => Option::None
  }
}

///|
/// Font weight semantic token.
#derive(Eq, Debug)
pub(all) enum FontWeight {
  Regular
  Medium
  Semibold
  Bold
}

///|
pub impl Show for FontWeight with fn output(self, logger) {
  logger.write_string(
    match self {
      Regular => "Regular"
      Medium => "Medium"
      Semibold => "Semibold"
      Bold => "Bold"
    },
  )
}

///|
/// Encode `FontWeight` into a canonical token string.
pub fn FontWeight::to_token(self : FontWeight) -> String {
  match self {
    Regular => "regular"
    Medium => "medium"
    Semibold => "semibold"
    Bold => "bold"
  }
}

///|
/// Parse a canonical `FontWeight` token string.
pub fn FontWeight::from_token(raw : String) -> FontWeight? {
  match raw {
    "regular" => Some(Regular)
    "medium" => Some(Medium)
    "semibold" => Some(Semibold)
    "bold" => Some(Bold)
    _ => Option::None
  }
}

///|
/// Semantic typography scale token.
#derive(Eq, Debug)
pub(all) enum TextRole {
  HeroTitle
  Title
  SectionHeader
  Body
  Caption
  Mono
}

///|
pub impl Show for TextRole with fn output(self, logger) {
  logger.write_string(
    match self {
      HeroTitle => "HeroTitle"
      Title => "Title"
      SectionHeader => "SectionHeader"
      Body => "Body"
      Caption => "Caption"
      Mono => "Mono"
    },
  )
}

///|
/// Encode `TextRole` into a canonical token string.
pub fn TextRole::to_token(self : TextRole) -> String {
  match self {
    HeroTitle => "hero_title"
    Title => "title"
    SectionHeader => "section_header"
    Body => "body"
    Caption => "caption"
    Mono => "mono"
  }
}

///|
/// Parse a canonical `TextRole` token string.
pub fn TextRole::from_token(raw : String) -> TextRole? {
  match raw {
    "hero_title" => Some(HeroTitle)
    "title" => Some(Title)
    "section_header" => Some(SectionHeader)
    "body" => Some(Body)
    "caption" => Some(Caption)
    "mono" => Some(Mono)
    _ => Option::None
  }
}

///|
/// Default logical font size associated with each `TextRole`.
pub fn TextRole::default_font_size(self : TextRole) -> Double {
  match self {
    HeroTitle => 26.0
    Title => 20.0
    SectionHeader => 14.0
    Body => 13.0
    Caption => 11.5
    Mono => 12.5
  }
}

///|
/// Default `FontWeight` associated with each `TextRole`.
pub fn TextRole::default_weight(self : TextRole) -> FontWeight {
  match self {
    HeroTitle => Bold
    Title => Semibold
    SectionHeader => Semibold
    Body => Regular
    Caption => Regular
    Mono => Regular
  }
}

///|
/// Semantic foreground / accent / tint color token.
#derive(Eq, Debug)
pub(all) enum ColorToken {
  Primary
  Secondary
  Tertiary
  Accent
  Blue
  Green
  Orange
  Teal
  Purple
  Pink
  Danger
}

///|
pub impl Show for ColorToken with fn output(self, logger) {
  logger.write_string(
    match self {
      Primary => "Primary"
      Secondary => "Secondary"
      Tertiary => "Tertiary"
      Accent => "Accent"
      Blue => "Blue"
      Green => "Green"
      Orange => "Orange"
      Teal => "Teal"
      Purple => "Purple"
      Pink => "Pink"
      Danger => "Danger"
    },
  )
}

///|
/// Encode `ColorToken` into a canonical token string.
pub fn ColorToken::to_token(self : ColorToken) -> String {
  match self {
    Primary => "primary"
    Secondary => "secondary"
    Tertiary => "tertiary"
    Accent => "accent"
    Blue => "blue"
    Green => "green"
    Orange => "orange"
    Teal => "teal"
    Purple => "purple"
    Pink => "pink"
    Danger => "danger"
  }
}

///|
/// Parse a canonical `ColorToken` token string.
pub fn ColorToken::from_token(raw : String) -> ColorToken? {
  match raw {
    "primary" => Some(Primary)
    "secondary" => Some(Secondary)
    "tertiary" => Some(Tertiary)
    "accent" => Some(Accent)
    "blue" => Some(Blue)
    "green" => Some(Green)
    "orange" => Some(Orange)
    "teal" => Some(Teal)
    "purple" => Some(Purple)
    "pink" => Some(Pink)
    "danger" => Some(Danger)
    _ => Option::None
  }
}

///|
/// Semantic background surface material token.
#derive(Eq, Debug)
pub(all) enum SurfaceToken {
  None
  Window
  Sidebar
  Toolbar
  Card
  SelectedRow
  SubtleCard
  Banner
  Popover
}

///|
pub impl Show for SurfaceToken with fn output(self, logger) {
  logger.write_string(
    match self {
      None => "None"
      Window => "Window"
      Sidebar => "Sidebar"
      Toolbar => "Toolbar"
      Card => "Card"
      SelectedRow => "SelectedRow"
      SubtleCard => "SubtleCard"
      Banner => "Banner"
      Popover => "Popover"
    },
  )
}

///|
/// Encode `SurfaceToken` into a canonical token string.
pub fn SurfaceToken::to_token(self : SurfaceToken) -> String {
  match self {
    None => "none"
    Window => "window"
    Sidebar => "sidebar"
    Toolbar => "toolbar"
    Card => "card"
    SelectedRow => "selected_row"
    SubtleCard => "subtle_card"
    Banner => "banner"
    Popover => "popover"
  }
}

///|
/// Parse a canonical `SurfaceToken` token string.
pub fn SurfaceToken::from_token(raw : String) -> SurfaceToken? {
  match raw {
    "none" => Some(SurfaceToken::None)
    "window" => Some(Window)
    "sidebar" => Some(Sidebar)
    "toolbar" => Some(Toolbar)
    "card" => Some(Card)
    "selected_row" => Some(SelectedRow)
    "subtle_card" => Some(SubtleCard)
    "banner" => Some(Banner)
    "popover" => Some(Popover)
    _ => Option::None
  }
}

///|
/// Image content scaling mode for `NativeKind::Image`.
#derive(Eq, Debug)
pub(all) enum ImageFit {
  Contain
  Cover
  Fill
  Center
}

///|
pub impl Show for ImageFit with fn output(self, logger) {
  logger.write_string(
    match self {
      Contain => "Contain"
      Cover => "Cover"
      Fill => "Fill"
      Center => "Center"
    },
  )
}

///|
/// Encode `ImageFit` into a canonical token string.
pub fn ImageFit::to_token(self : ImageFit) -> String {
  match self {
    Contain => "contain"
    Cover => "cover"
    Fill => "fill"
    Center => "center"
  }
}

///|
/// Parse a canonical `ImageFit` token string.
pub fn ImageFit::from_token(raw : String) -> ImageFit? {
  match raw {
    "contain" => Some(Contain)
    "cover" => Some(Cover)
    "fill" => Some(Fill)
    "center" => Some(Center)
    _ => Option::None
  }
}

///|
/// Axis constraint for `Pan` gesture recognition.
#derive(Eq, Debug)
pub(all) enum PanAxis {
  Any
  Horizontal
  Vertical
}

///|
pub impl Show for PanAxis with fn output(self, logger) {
  logger.write_string(
    match self {
      Any => "Any"
      Horizontal => "Horizontal"
      Vertical => "Vertical"
    },
  )
}

///|
/// Encode `PanAxis` into a canonical token string.
pub fn PanAxis::to_token(self : PanAxis) -> String {
  match self {
    Any => "any"
    Horizontal => "horizontal"
    Vertical => "vertical"
  }
}

///|
/// Parse a canonical `PanAxis` token string.
pub fn PanAxis::from_token(raw : String) -> PanAxis? {
  match raw {
    "any" => Some(Any)
    "horizontal" => Some(Horizontal)
    "vertical" => Some(Vertical)
    _ => Option::None
  }
}

///|
/// Edge from which a `Drawer` slides into view.
#derive(Eq, Debug)
pub(all) enum DrawerEdge {
  Left
  Right
}

///|
pub impl Show for DrawerEdge with fn output(self, logger) {
  logger.write_string(
    match self {
      Left => "Left"
      Right => "Right"
    },
  )
}

///|
/// How `keyboard_avoiding_view` compensates for an open on-screen keyboard.
#derive(Eq, Debug)
pub(all) enum KeyboardAvoidingBehavior {
  Padding
  Height
  Position
}

///|
pub impl Show for KeyboardAvoidingBehavior with fn output(self, logger) {
  logger.write_string(
    match self {
      Padding => "Padding"
      Height => "Height"
      Position => "Position"
    },
  )
}

///|
/// Semantic landmark container kind corresponding to HTML5 landmark elements.
#derive(Eq, Debug)
pub(all) enum LandmarkKind {
  Main
  Nav
  Header
  Footer
  Aside
  Section
  Article
  Search
}

///|
pub impl Show for LandmarkKind with fn output(self, logger) {
  match self {
    Main => logger.write_string("Main")
    Nav => logger.write_string("Nav")
    Header => logger.write_string("Header")
    Footer => logger.write_string("Footer")
    Aside => logger.write_string("Aside")
    Section => logger.write_string("Section")
    Article => logger.write_string("Article")
    Search => logger.write_string("Search")
  }
}

///|
pub fn LandmarkKind::tag(self : LandmarkKind) -> String {
  match self {
    Main => "main"
    Nav => "nav"
    Header => "header"
    Footer => "footer"
    Aside => "aside"
    Section => "section"
    Article => "article"
    Search => "search"
  }
}

///|
pub fn LandmarkKind::from_tag(tag : String) -> LandmarkKind? {
  match tag {
    "main" => Some(Main)
    "nav" => Some(Nav)
    "header" => Some(Header)
    "footer" => Some(Footer)
    "aside" => Some(Aside)
    "section" => Some(Section)
    "article" => Some(Article)
    "search" => Some(Search)
    _ => Option::None
  }
}

///|
/// Canonical native widget kind recognized by `UiNativeReconciler` and platform backends.
#derive(Eq, Debug)
pub(all) enum NativeKind {
  Root
  VStack
  HStack
  ZStack
  Grid
  Scroll
  Spacer
  Divider
  Popover
  Label
  Paragraph
  Icon
  Image
  Button
  RowButton
  Link
  Heading(Int32)
  Form
  Landmark(LandmarkKind)
  Checkbox
  Switch
  Segmented
  MenuButton
  SearchField
  TextField
  Slider
  Progress
  RefreshControl
  Custom(String)
}

///|
pub impl Show for NativeKind with fn output(self, logger) {
  match self {
    Root => logger.write_string("Root")
    VStack => logger.write_string("VStack")
    HStack => logger.write_string("HStack")
    ZStack => logger.write_string("ZStack")
    Grid => logger.write_string("Grid")
    Scroll => logger.write_string("Scroll")
    Spacer => logger.write_string("Spacer")
    Divider => logger.write_string("Divider")
    Popover => logger.write_string("Popover")
    Label => logger.write_string("Label")
    Paragraph => logger.write_string("Paragraph")
    Icon => logger.write_string("Icon")
    Image => logger.write_string("Image")
    Button => logger.write_string("Button")
    RowButton => logger.write_string("RowButton")
    Link => logger.write_string("Link")
    Heading(level) => logger.write_string("Heading(\{level})")
    Form => logger.write_string("Form")
    Landmark(lk) => logger.write_string("Landmark(\{lk})")
    Checkbox => logger.write_string("Checkbox")
    Switch => logger.write_string("Switch")
    Segmented => logger.write_string("Segmented")
    MenuButton => logger.write_string("MenuButton")
    SearchField => logger.write_string("SearchField")
    TextField => logger.write_string("TextField")
    Slider => logger.write_string("Slider")
    Progress => logger.write_string("Progress")
    RefreshControl => logger.write_string("RefreshControl")
    Custom(name) => logger.write_string("Custom(\{name})")
  }
}

///|
/// Structured `"ui:<kind>"` element tag used in `@Ui.ViewNode`.
pub fn NativeKind::tag(self : NativeKind) -> String {
  match self {
    Root => "ui:root"
    VStack => "ui:vstack"
    HStack => "ui:hstack"
    ZStack => "ui:zstack"
    Grid => "ui:grid"
    Scroll => "ui:scroll"
    Spacer => "ui:spacer"
    Divider => "ui:divider"
    Popover => "ui:popover"
    Label => "ui:label"
    Paragraph => "ui:paragraph"
    Icon => "ui:icon"
    Image => "ui:image"
    Button => "ui:button"
    RowButton => "ui:row_button"
    Link => "ui:link"
    Heading(level) => "ui:heading:\{level}"
    Form => "ui:form"
    Landmark(lk) => "ui:landmark:" + lk.tag()
    Checkbox => "ui:checkbox"
    Switch => "ui:switch"
    Segmented => "ui:segmented"
    MenuButton => "ui:menu_button"
    SearchField => "ui:search_field"
    TextField => "ui:text_field"
    Slider => "ui:slider"
    Progress => "ui:progress"
    RefreshControl => "ui:refresh_control"
    Custom(name) => "ui:custom:" + name
  }
}

///|
/// Parse a structured `"ui:<kind>"` element tag into `NativeKind`.
pub fn NativeKind::from_tag(tag : String) -> NativeKind? {
  match tag {
    "ui:root" => Some(Root)
    "ui:vstack" => Some(VStack)
    "ui:hstack" => Some(HStack)
    "ui:zstack" => Some(ZStack)
    "ui:grid" => Some(Grid)
    "ui:scroll" => Some(Scroll)
    "ui:spacer" => Some(Spacer)
    "ui:divider" => Some(Divider)
    "ui:popover" => Some(Popover)
    "ui:label" => Some(Label)
    "ui:paragraph" => Some(Paragraph)
    "ui:icon" => Some(Icon)
    "ui:image" => Some(Image)
    "ui:button" => Some(Button)
    "ui:row_button" => Some(RowButton)
    "ui:link" => Some(Link)
    "ui:heading" => Some(Heading(1))
    "ui:form" => Some(Form)
    "ui:checkbox" => Some(Checkbox)
    "ui:switch" => Some(Switch)
    "ui:segmented" => Some(Segmented)
    "ui:menu_button" => Some(MenuButton)
    "ui:search_field" => Some(SearchField)
    "ui:text_field" => Some(TextField)
    "ui:slider" => Some(Slider)
    "ui:progress" => Some(Progress)
    "ui:refresh_control" => Some(RefreshControl)
    _ =>
      if tag.has_prefix("ui:heading:") && tag.length() > 11 {
        Some(Heading(parse_heading_level(tag[11:].to_owned())))
      } else if tag.has_prefix("ui:landmark:") && tag.length() > 12 {
        match LandmarkKind::from_tag(tag[12:].to_owned()) {
          Some(lk) => Some(Landmark(lk))
          None => Option::None
        }
      } else if tag.has_prefix("ui:custom:") && tag.length() > 10 {
        Some(Custom(tag[10:].to_owned()))
      } else {
        Option::None
      }
  }
}

///|
fn parse_heading_level(raw : String) -> Int32 {
  let mut acc = 0
  let mut digits = 0
  for ch in raw {
    if ch >= '0' && ch <= '9' {
      acc = acc * 10 + (ch.to_int() - '0'.to_int())
      digits += 1
    } else {
      break
    }
  }
  if digits == 0 || acc < 1 {
    1
  } else if acc > 6 {
    6
  } else {
    acc
  }
}

///|
/// Canonical native widget fallback archetype for semantic web primitives on
/// desktop/mobile backends (`Link -> RowButton`, `Heading -> Label`, `Form|Landmark -> VStack`).
pub fn NativeKind::native_fallback_kind(self : NativeKind) -> NativeKind {
  match self {
    Link => RowButton
    Heading(_) => Label
    Form | Landmark(_) => VStack
    _ => self
  }
}

///|
/// Whether `self` hosts reconciled child native widgets.
pub fn NativeKind::is_container(self : NativeKind) -> Bool {
  match self {
    Root
    | VStack
    | HStack
    | ZStack
    | Grid
    | Scroll
    | Popover
    | RowButton
    | Link
    | Form
    | Landmark(_)
    | Custom(_) => true
    _ => false
  }
}

///|
/// Whether `self` is a controlled input widget guarded by the reconciler.
pub fn NativeKind::is_controlled(self : NativeKind) -> Bool {
  match self {
    TextField | SearchField | Checkbox | Switch | Segmented | Slider => true
    _ => false
  }
}

///|
fn ascii_lower_string(s : String) -> String {
  let buf = StringBuilder(capacity=s.length())
  for ch in s {
    let code = ch.to_int()
    if code >= 0x41 && code <= 0x5A {
      buf.write_char(Int32::unsafe_to_char(code + 32))
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Check whether a URL uses an unsafe executable scheme (`javascript:`, `vbscript:`,
/// `data:text/html`) after stripping ASCII control characters and whitespace (#11479).
pub fn is_dangerous_url(url : String) -> Bool {
  let buf = StringBuilder(capacity=url.length())
  for ch in url {
    let code = ch.to_int()
    if code <= 0x20 || code == 0x7F {
      continue
    }
    if code >= 0x41 && code <= 0x5A {
      buf.write_char(Int32::unsafe_to_char(code + 32))
    } else {
      buf.write_char(ch)
    }
  }
  let norm = buf.to_string()
  norm.has_prefix("javascript:") ||
  norm.has_prefix("vbscript:") ||
  norm.has_prefix("data:text/html") ||
  norm.has_prefix("data:image/svg+xml") ||
  norm.has_prefix("data:application/xhtml+xml")
}

///|
/// Validate an allowlisted semantic HTML tag name passed via `CustomProp("__html_tag", ...)`.
pub fn sanitize_semantic_html_tag(raw : String) -> String? {
  let tag = ascii_lower_string(raw)
  match tag {
    "pre"
    | "code"
    | "strong"
    | "em"
    | "ul"
    | "ol"
    | "li"
    | "blockquote"
    | "span"
    | "p"
    | "article"
    | "section"
    | "nav"
    | "main"
    | "header"
    | "footer"
    | "aside" => Some(tag)
    _ => Option::None
  }
}

///|
/// Convert `Array[GridTrack]` into CSS `grid-template-*` value shared by `HostDom` and `HostSsr`.
pub fn grid_tracks_to_css(tracks : Array[GridTrack]) -> String {
  if tracks.is_empty() {
    return ""
  }
  let buf = StringBuilder()
  for i in 0..<tracks.length() {
    if i > 0 {
      buf.write_string(" ")
    }
    match tracks[i] {
      Px(v) => buf.write_string("\{v}px")
      Fr(v) => buf.write_string("\{v}fr")
      Percent(v) => buf.write_string("\{v}%")
      Auto => buf.write_string("auto")
      MinMaxPxFr(a, b) => buf.write_string("minmax(\{a}px, \{b}fr)")
    }
  }
  buf.to_string()
}

///|
let shared_sf_symbol_glyphs : ReadOnlyArray[(String, String)] = [
  ("doc", "📄"),
  ("map", "🗺"),
  ("pin", "📌"),
  ("tag", "🏷"),
  ("bell", "🔔"),
  ("bolt", "⚡"),
  ("gear", "⚙"),
  ("lock", "🔒"),
  ("moon", "☾"),
  ("plus", "+"),
  ("star", "★"),
  ("tram", "🚊"),
  ("tray", "📥"),
  ("clock", "◷"),
  ("globe", "🌐"),
  ("heart", "♥"),
  ("house", "⌂"),
  ("minus", "−"),
  ("trash", "🗑"),
  ("xmark", "✕"),
  ("circle", "○"),
  ("folder", "📁"),
  ("pencil", "✎"),
  ("person", "👤"),
  ("sun.max", "☀"),
  ("arrow.up", "⌃"),
  ("bookmark", "🔖"),
  ("calendar", "📅"),
  ("doc.text", "📄"),
  ("ellipsis", "⋯"),
  ("envelope", "✉"),
  ("map.fill", "🗺"),
  ("pin.fill", "📌"),
  ("sparkles", "✦"),
  ("tag.fill", "🏷"),
  ("terminal", ">_"),
  ("bell.fill", "🔔"),
  ("bolt.fill", "⚡"),
  ("checklist", "≡"),
  ("checkmark", "✓"),
  ("gearshape", "⚙"),
  ("lock.fill", "🔒"),
  ("lock.open", "🔓"),
  ("moon.fill", "☾"),
  ("snowflake", "❄"),
  ("star.fill", "★"),
  ("tram.fill", "🚊"),
  ("tray.fill", "📥"),
  ("tray.full", "📥"),
  ("archivebox", "🗄"),
  ("arrow.down", "⌄"),
  ("arrow.left", "‹"),
  ("chevron.up", "⌃"),
  ("clock.fill", "◷"),
  ("doc.on.doc", "⧉"),
  ("heart.fill", "♥"),
  ("house.fill", "⌂"),
  ("mountain.2", "⛰"),
  ("trash.fill", "🗑"),
  ("arrow.right", "›"),
  ("circle.fill", "●"),
  ("folder.fill", "📁"),
  ("info.circle", "ⓘ"),
  ("list.bullet", "≡"),
  ("person.fill", "👤"),
  ("plus.circle", "+"),
  ("water.waves", "🌊"),
  ("chevron.down", "⌄"),
  ("chevron.left", "‹"),
  ("minus.circle", "−"),
  ("sidebar.left", "☰"),
  ("sun.max.fill", "☀"),
  ("xmark.circle", "✕"),
  ("bookmark.fill", "🔖"),
  ("chevron.right", "›"),
  ("circle.dotted", "◌"),
  ("doc.text.fill", "📄"),
  ("envelope.fill", "✉"),
  ("person.circle", "👤"),
  ("gearshape.fill", "⚙"),
  ("go-up-symbolic", "⌃"),
  ("lock.open.fill", "🔓"),
  ("wand.and.stars", "✦"),
  ("archivebox.fill", "🗄"),
  ("arrow.clockwise", "↻"),
  ("ellipsis.circle", "⋯"),
  ("folder-symbolic", "📁"),
  ("magnifyingglass", "⌕"),
  ("mountain.2.fill", "⛰"),
  ("square.grid.2x2", "⊞"),
  ("building.columns", "🏛"),
  ("checkmark.circle", "✓"),
  ("doc.on.clipboard", "⧉"),
  ("go-down-symbolic", "⌄"),
  ("go-next-symbolic", "›"),
  ("info.circle.fill", "ⓘ"),
  ("plus.circle.fill", "+"),
  ("starred-symbolic", "★"),
  ("line.3.horizontal", "☰"),
  ("list-add-symbolic", "+"),
  ("minus.circle.fill", "−"),
  ("square.and.pencil", "✎"),
  ("view-pin-symbolic", "📌"),
  ("xmark.circle.fill", "✕"),
  ("edit-copy-symbolic", "⧉"),
  ("open-menu-symbolic", "☰"),
  ("view-more-symbolic", "⋯"),
  ("mail-inbox-symbolic", "📥"),
  ("mail-label-symbolic", "🏷"),
  ("questionmark.circle", "?"),
  ("slider.horizontal.3", "☰"),
  ("user-trash-symbolic", "🗑"),
  ("go-previous-symbolic", "‹"),
  ("list-remove-symbolic", "−"),
  ("checkmark.circle.fill", "✓"),
  ("view-refresh-symbolic", "↻"),
  ("window-close-symbolic", "✕"),
  ("circle.lefthalf.filled", "◐"),
  ("document-edit-symbolic", "✎"),
  ("emblem-system-symbolic", "⚙"),
  ("exclamationmark.circle", "⊘"),
  ("object-select-symbolic", "✓"),
  ("system-search-symbolic", "⌕"),
  ("exclamationmark.octagon", "⊘"),
  ("text-x-generic-symbolic", "📄"),
  ("user-bookmarks-symbolic", "🔖"),
  ("emblem-favorite-symbolic", "♥"),
  ("exclamationmark.triangle", "⚠"),
  ("preferences-other-symbolic", "☰"),
  ("arrow.triangle.2.circlepath", "↻"),
  ("exclamationmark.triangle.fill", "⚠"),
  ("chevron.left.forwardslash.chevron.right", ">_"),
]

///|
/// Map an SF Symbol or freedesktop icon name to a Unicode glyph shared across `HostDom` and `HostSsr`.
pub fn sf_symbol_to_glyph(symbol : String) -> String {
  if symbol.is_empty() {
    return ""
  }
  let mut lo = 0
  let mut hi = shared_sf_symbol_glyphs.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let (k, v) = shared_sf_symbol_glyphs[mid]
    let cmp = symbol.compare(k)
    if cmp == 0 {
      return v
    } else if cmp < 0 {
      hi = mid
    } else {
      lo = mid + 1
    }
  }
  "•"
}

///|
fn is_safe_html_attr_name(name : String) -> Bool {
  if name.is_empty() {
    return false
  }
  for ch in name {
    let ok = (ch >= 'a' && ch <= 'z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_'
    if !ok {
      return false
    }
  }
  true
}

///|
fn replace_underscores_with_hyphens(s : String) -> String {
  let buf = StringBuilder(capacity=s.length())
  for ch in s {
    if ch == '_' {
      buf.write_char('-')
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Map a `CustomProp` key into a sanitized HTML/ARIA/data attribute name for
/// DOM/SSR pass-through, rejecting `on*` inline handlers and unsafe internal keys.
pub fn map_custom_html_attr(key : String) -> String? {
  let raw = if key.has_prefix("custom:") {
    key[7:].to_owned()
  } else if key.has_prefix("attr:") {
    key[5:].to_owned()
  } else {
    key
  }
  if raw.is_empty() || raw.has_prefix("__") || raw == "theme_scope" {
    return Option::None
  }
  let low = ascii_lower_string(raw)
  if low.has_prefix("on") {
    return Option::None
  }
  let normalized = if low.has_prefix("aria_") {
    "aria-" + replace_underscores_with_hyphens(low[5:].to_owned())
  } else if low.has_prefix("aria-") {
    low
  } else if low.has_prefix("data_") {
    "data-" + replace_underscores_with_hyphens(low[5:].to_owned())
  } else if low.has_prefix("data-") {
    low
  } else {
    match low {
      "html_for" | "htmlfor" => "for"
      "tab_index" | "tabindex" => "tabindex"
      "auto_complete" | "autocomplete" => "autocomplete"
      "auto_focus" | "autofocus" => "autofocus"
      "read_only" | "readonly" => "readonly"
      "max_length" | "maxlength" => "maxlength"
      "min_length" | "minlength" => "minlength"
      "no_validate" | "novalidate" => "novalidate"
      "enc_type" | "enctype" => "enctype"
      "input_mode" | "inputmode" => "inputmode"
      "col_span" | "colspan" => "colspan"
      "row_span" | "rowspan" => "rowspan"
      "content_editable" | "contenteditable" => "contenteditable"
      "spell_check" | "spellcheck" => "spellcheck"
      _ => low
    }
  }
  if !is_safe_html_attr_name(normalized) {
    return Option::None
  }
  if normalized.has_prefix("aria-") || normalized.has_prefix("data-") {
    return Some(normalized)
  }
  match normalized {
    "href"
    | "target"
    | "rel"
    | "download"
    | "role"
    | "id"
    | "name"
    | "type"
    | "action"
    | "method"
    | "enctype"
    | "novalidate"
    | "autocomplete"
    | "autofocus"
    | "readonly"
    | "required"
    | "multiple"
    | "pattern"
    | "min"
    | "max"
    | "step"
    | "minlength"
    | "maxlength"
    | "rows"
    | "cols"
    | "wrap"
    | "for"
    | "form"
    | "formaction"
    | "inputmode"
    | "tabindex"
    | "dir"
    | "lang"
    | "title"
    | "alt"
    | "src"
    | "loading"
    | "decoding"
    | "colspan"
    | "rowspan"
    | "scope"
    | "headers"
    | "hidden"
    | "draggable"
    | "contenteditable"
    | "spellcheck" => Some(normalized)
    _ => Option::None
  }
}

///|
fn write_json_escaped_string(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for ch in s {
    let code = ch.to_int()
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\b' => buf.write_string("\\b")
      '\u{0c}' => buf.write_string("\\f")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ if code < 0x20 => {
        buf.write_string("\\u00")
        let hex = "0123456789abcdef"
        buf.write_char(
          hex.unsafe_get((code >> 4) & 0xF).to_int().unsafe_to_char(),
        )
        buf.write_char(hex.unsafe_get(code & 0xF).to_int().unsafe_to_char())
      }
      _ => buf.write_char(ch)
    }
  }
  buf.write_char('"')
}

///|
fn skip_json_ws(s : String, start : Int32) -> Int32 {
  let len = s.length()
  let mut i = start
  while i < len {
    let cu = s.unsafe_get(i)
    if cu == 32 || cu == 9 || cu == 10 || cu == 13 {
      i = i + 1
    } else {
      break
    }
  }
  i
}

///|
fn parse_hex_digit(cu : UInt16) -> Int32 {
  let c = cu.to_int()
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 65 && c <= 70 {
    c - 55
  } else if c >= 97 && c <= 102 {
    c - 87
  } else {
    -1
  }
}

///|
fn parse_json_string(s : String, start : Int32) -> (String, Int32)? {
  let len = s.length()
  if start >= len || s.unsafe_get(start) != 34 {
    return None
  }
  let buf = StringBuilder()
  let mut i = start + 1
  while i < len {
    let cu = s.unsafe_get(i)
    if cu == 34 {
      return Some((buf.to_string(), i + 1))
    }
    if cu < 32 {
      return None
    }
    if cu == 92 {
      i = i + 1
      if i >= len {
        return None
      }
      let esc = s.unsafe_get(i)
      match esc {
        34 => buf.write_char('"')
        92 => buf.write_char('\\')
        47 => buf.write_char('/')
        98 => buf.write_char('\b')
        102 => buf.write_char('\u{0c}')
        110 => buf.write_char('\n')
        114 => buf.write_char('\r')
        116 => buf.write_char('\t')
        117 => {
          if i + 4 >= len {
            return None
          }
          let d0 = parse_hex_digit(s.unsafe_get(i + 1))
          let d1 = parse_hex_digit(s.unsafe_get(i + 2))
          let d2 = parse_hex_digit(s.unsafe_get(i + 3))
          let d3 = parse_hex_digit(s.unsafe_get(i + 4))
          if d0 < 0 || d1 < 0 || d2 < 0 || d3 < 0 {
            return None
          }
          let cp = (d0 << 12) | (d1 << 8) | (d2 << 4) | d3
          i = i + 4
          if cp >= 0xD800 &&
            cp <= 0xDBFF &&
            i + 6 < len &&
            s.unsafe_get(i + 1) == 92 &&
            s.unsafe_get(i + 2) == 117 {
            let l0 = parse_hex_digit(s.unsafe_get(i + 3))
            let l1 = parse_hex_digit(s.unsafe_get(i + 4))
            let l2 = parse_hex_digit(s.unsafe_get(i + 5))
            let l3 = parse_hex_digit(s.unsafe_get(i + 6))
            if l0 < 0 || l1 < 0 || l2 < 0 || l3 < 0 {
              return None
            }
            let low = (l0 << 12) | (l1 << 8) | (l2 << 4) | l3
            if low >= 0xDC00 && low <= 0xDFFF {
              let full = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00)
              buf.write_char(full.unsafe_to_char())
              i = i + 6
            } else {
              // Followed by a non-low-surrogate \uXXXX (e.g. "\uD800\u0041"):
              // emit lone high surrogate and let the next iteration decode it.
              buf.write_char(cp.unsafe_to_char())
            }
          } else {
            buf.write_char(cp.unsafe_to_char())
          }
        }
        _ => return None
      }
      i = i + 1
    } else if cu >= 0xD800 && cu <= 0xDBFF {
      if i + 1 < len {
        let lo = s.unsafe_get(i + 1)
        if lo >= 0xDC00 && lo <= 0xDFFF {
          let full = 0x10000 +
            ((cu.to_int() - 0xD800) << 10) +
            (lo.to_int() - 0xDC00)
          buf.write_char(full.unsafe_to_char())
          i = i + 2
        } else {
          buf.write_char(cu.to_int().unsafe_to_char())
          i = i + 1
        }
      } else {
        buf.write_char(cu.to_int().unsafe_to_char())
        i = i + 1
      }
    } else {
      buf.write_char(cu.to_int().unsafe_to_char())
      i = i + 1
    }
  }
  None
}

///|
/// Losslessly encode `(id, label)` option pairs to a JSON string for `segmented` / `menu_button`.
pub fn encode_items(items : ArrayView[(String, String)]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i, pair in items {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_char('[')
    write_json_escaped_string(buf, pair.0)
    buf.write_char(',')
    write_json_escaped_string(buf, pair.1)
    buf.write_char(']')
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Decode JSON-encoded `(id, label)` option pairs.
pub fn decode_items(raw : String) -> Array[(String, String)] {
  let len = raw.length()
  let mut i = skip_json_ws(raw, 0)
  if i >= len || raw.unsafe_get(i) != 91 {
    return []
  }
  i = skip_json_ws(raw, i + 1)
  let out : Array[(String, String)] = []
  if i < len && raw.unsafe_get(i) == 93 {
    i = skip_json_ws(raw, i + 1)
    return if i == len { out } else { [] }
  }
  for ;; {
    if i >= len || raw.unsafe_get(i) != 91 {
      return []
    }
    i = skip_json_ws(raw, i + 1)
    let (id, i1) = match parse_json_string(raw, i) {
      Some(p) => p
      None => return []
    }
    i = skip_json_ws(raw, i1)
    if i >= len || raw.unsafe_get(i) != 44 {
      return []
    }
    i = skip_json_ws(raw, i + 1)
    let (label, i2) = match parse_json_string(raw, i) {
      Some(p) => p
      None => return []
    }
    i = skip_json_ws(raw, i2)
    if i >= len || raw.unsafe_get(i) != 93 {
      return []
    }
    out.push((id, label))
    i = skip_json_ws(raw, i + 1)
    if i < len && raw.unsafe_get(i) == 44 {
      i = skip_json_ws(raw, i + 1)
    } else if i < len && raw.unsafe_get(i) == 93 {
      i = skip_json_ws(raw, i + 1)
      return if i == len { out } else { [] }
    } else {
      return []
    }
  }
}

///|
/// Pixel-rounded landing comparison matching native display backing scale (`1x`/`2x`/`3x`).
pub fn native_scroll_landed(
  current : Double,
  target : Double,
  scale~ : Double = 1.0,
) -> Bool {
  let s = if scale > 0.0 { scale } else { 1.0 }
  ((current * s).round() - (target * s).round()).abs() <= 0.5
}

///|
fn encode_control_size(sz : @FabricStyle.ControlSize) -> String {
  match sz {
    Mini => "mini"
    Small => "small"
    Regular => "regular"
    Large => "large"
  }
}

///|
fn decode_control_size(raw : StringView) -> @FabricStyle.ControlSize? {
  match raw.to_owned() {
    "mini" => Some(Mini)
    "small" => Some(Small)
    "regular" => Some(Regular)
    "large" => Some(Large)
    _ => Option::None
  }
}

///|
fn encode_button_bezel(bezel : @FabricStyle.SystemButtonBezel) -> String {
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
fn decode_button_bezel(raw : StringView) -> @FabricStyle.SystemButtonBezel? {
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
/// Encode a `@FabricStyle.ChromeMode` into a canonical wire string for `ViewBuilder` properties.
pub fn encode_chrome_mode(mode : @FabricStyle.ChromeMode) -> String {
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
/// Decode a canonical wire string produced by `encode_chrome_mode` back into a `@FabricStyle.ChromeMode`.
pub fn decode_chrome_mode(raw : String) -> @FabricStyle.ChromeMode? {
  if raw == "styled" {
    return Some(Styled)
  }
  if !raw.has_prefix("system:") {
    return Option::None
  }
  let mut body : StringView = raw[:]
  let mut size : @FabricStyle.ControlSize? = Option::None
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
  let kind : @FabricStyle.SystemWidgetKind? = match body.to_owned() {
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
    Some(k) =>
      Some(System(@FabricStyle.SystemChromeSpec::new(k, control_size?=size)))
    Option::None => Option::None
  }
}
