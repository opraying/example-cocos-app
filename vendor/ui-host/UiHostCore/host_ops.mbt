///|
/// Primitive property value passed inside `HostProp::CustomProp` without depending on `@Ui.PropValue`.
#derive(Eq, Debug)
pub(all) enum HostPropValue {
  Str(String)
  Num(Double)
  Bool(Bool)
  Bytes(Bytes)
}

///|
pub impl Show for HostPropValue with fn output(self, logger) {
  match self {
    Str(s) => logger.write_string("Str(\{s})")
    Num(n) => logger.write_string("Num(\{n})")
    Bool(b) => logger.write_string("Bool(\{b})")
    Bytes(bs) => logger.write_string("Bytes(\{bs.length()})")
  }
}

///|
/// Typed property applied to a native host widget by `UiHost`.
#derive(Eq, Debug)
pub(all) enum HostProp {
  // Layout
  Padding(Insets)
  Spacing(Double)
  Grow(Bool)
  FlexGrow(Double)
  FlexShrink(Double)
  FillCross(Bool)
  Align(Align)
  Justify(Justify)
  Wrap(WrapMode)
  Width(Double)
  Height(Double)
  MinWidth(Double)
  MaxWidth(Double)
  MinHeight(Double)
  MaxHeight(Double)
  GridColumns(Array[GridTrack])
  GridRows(Array[GridTrack])
  RowGap(Double)
  ColumnGap(Double)
  TitlebarSafeArea(Bool)
  Vertical(Bool)
  Horizontal(Bool)
  Sticky(Bool)
  ScrollOffsetX(Double)
  ScrollOffsetY(Double)
  // Surface, chrome & animation transforms
  ClassName(String)
  Chrome(@FabricStyle.ChromeMode)
  Surface(SurfaceToken)
  CornerRadius(Double)
  Border(Bool)
  Variant(String)
  Opacity(Double)
  TranslateX(Double)
  TranslateY(Double)
  ScaleX(Double)
  ScaleY(Double)
  // Typography & color
  TextRole(TextRole)
  FontSize(Double)
  FontWeight(FontWeight)
  Color(ColorToken)
  Selectable(Bool)
  // Content, image & controlled values
  Text(String)
  Title(String)
  Value(String)
  NumValue(Double)
  Checked(Bool)
  Selected(String)
  Min(Double)
  Max(Double)
  Step(Double)
  Indeterminate(Bool)
  Placeholder(String)
  Symbol(String)
  ImageSource(ImageSource)
  ImageFit(ImageFit)
  Items(Array[(String, String)])
  // Popover
  Open(Bool)
  AnchorWidth(Double)
  // Gestures & Pressable states
  PanEnabled(Bool)
  PanThreshold(Double)
  PanAxis(PanAxis)
  PanCapture(Bool)
  PanCancelable(Bool)
  HoverEnabled(Bool)
  PressedSurface(SurfaceToken)
  HoverSurface(SurfaceToken)
  PressedOpacity(Double)
  // State, metadata & custom views
  Disabled(Bool)
  TestId(String)
  Tooltip(String)
  CustomProp(String, HostPropValue)
}

///|
pub impl Show for HostProp with fn output(self, logger) {
  match self {
    Padding(v) => {
      logger.write_string("Padding(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Spacing(v) => logger.write_string("Spacing(\{v})")
    Grow(v) => logger.write_string("Grow(\{v})")
    FlexGrow(v) => logger.write_string("FlexGrow(\{v})")
    FlexShrink(v) => logger.write_string("FlexShrink(\{v})")
    FillCross(v) => logger.write_string("FillCross(\{v})")
    Align(v) => {
      logger.write_string("Align(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Justify(v) => {
      logger.write_string("Justify(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Wrap(v) => {
      logger.write_string("Wrap(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Width(v) => logger.write_string("Width(\{v})")
    Height(v) => logger.write_string("Height(\{v})")
    MinWidth(v) => logger.write_string("MinWidth(\{v})")
    MaxWidth(v) => logger.write_string("MaxWidth(\{v})")
    MinHeight(v) => logger.write_string("MinHeight(\{v})")
    MaxHeight(v) => logger.write_string("MaxHeight(\{v})")
    GridColumns(v) => logger.write_string("GridColumns(len=\{v.length()})")
    GridRows(v) => logger.write_string("GridRows(len=\{v.length()})")
    RowGap(v) => logger.write_string("RowGap(\{v})")
    ColumnGap(v) => logger.write_string("ColumnGap(\{v})")
    TitlebarSafeArea(v) => logger.write_string("TitlebarSafeArea(\{v})")
    Vertical(v) => logger.write_string("Vertical(\{v})")
    Horizontal(v) => logger.write_string("Horizontal(\{v})")
    Sticky(v) => logger.write_string("Sticky(\{v})")
    ScrollOffsetX(v) => logger.write_string("ScrollOffsetX(\{v})")
    ScrollOffsetY(v) => logger.write_string("ScrollOffsetY(\{v})")
    ClassName(v) => logger.write_string("ClassName(\{v})")
    Chrome(v) => logger.write_string("Chrome(\{encode_chrome_mode(v)})")
    Surface(v) => {
      logger.write_string("Surface(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    CornerRadius(v) => logger.write_string("CornerRadius(\{v})")
    Border(v) => logger.write_string("Border(\{v})")
    Variant(v) => logger.write_string("Variant(\{v})")
    Opacity(v) => logger.write_string("Opacity(\{v})")
    TranslateX(v) => logger.write_string("TranslateX(\{v})")
    TranslateY(v) => logger.write_string("TranslateY(\{v})")
    ScaleX(v) => logger.write_string("ScaleX(\{v})")
    ScaleY(v) => logger.write_string("ScaleY(\{v})")
    TextRole(v) => {
      logger.write_string("TextRole(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    FontSize(v) => logger.write_string("FontSize(\{v})")
    FontWeight(v) => {
      logger.write_string("FontWeight(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Color(v) => {
      logger.write_string("Color(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Selectable(v) => logger.write_string("Selectable(\{v})")
    Text(v) => logger.write_string("Text(\{v})")
    Title(v) => logger.write_string("Title(\{v})")
    Value(v) => logger.write_string("Value(\{v})")
    NumValue(v) => logger.write_string("NumValue(\{v})")
    Checked(v) => logger.write_string("Checked(\{v})")
    Selected(v) => logger.write_string("Selected(\{v})")
    Min(v) => logger.write_string("Min(\{v})")
    Max(v) => logger.write_string("Max(\{v})")
    Step(v) => logger.write_string("Step(\{v})")
    Indeterminate(v) => logger.write_string("Indeterminate(\{v})")
    Placeholder(v) => logger.write_string("Placeholder(\{v})")
    Symbol(v) => logger.write_string("Symbol(\{v})")
    ImageSource(v) => {
      logger.write_string("ImageSource(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    ImageFit(v) => {
      logger.write_string("ImageFit(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Items(v) => logger.write_string("Items(len=\{v.length()})")
    Open(v) => logger.write_string("Open(\{v})")
    AnchorWidth(v) => logger.write_string("AnchorWidth(\{v})")
    PanEnabled(v) => logger.write_string("PanEnabled(\{v})")
    PanThreshold(v) => logger.write_string("PanThreshold(\{v})")
    PanAxis(v) => {
      logger.write_string("PanAxis(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    PanCapture(v) => logger.write_string("PanCapture(\{v})")
    PanCancelable(v) => logger.write_string("PanCancelable(\{v})")
    HoverEnabled(v) => logger.write_string("HoverEnabled(\{v})")
    PressedSurface(v) => {
      logger.write_string("PressedSurface(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    HoverSurface(v) => {
      logger.write_string("HoverSurface(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    PressedOpacity(v) => logger.write_string("PressedOpacity(\{v})")
    Disabled(v) => logger.write_string("Disabled(\{v})")
    TestId(v) => logger.write_string("TestId(\{v})")
    Tooltip(v) => logger.write_string("Tooltip(\{v})")
    CustomProp(k, _) => logger.write_string("CustomProp(\{k})")
  }
}

///|
/// Canonical slot key identifying a `HostProp` variant for diffing and inspection.
pub fn HostProp::key(self : HostProp) -> String {
  match self {
    Padding(_) => "padding"
    Spacing(_) => "spacing"
    Grow(_) => "grow"
    FlexGrow(_) => "flex_grow"
    FlexShrink(_) => "flex_shrink"
    FillCross(_) => "fill_cross"
    Align(_) => "align"
    Justify(_) => "justify"
    Wrap(_) => "wrap"
    Width(_) => "width"
    Height(_) => "height"
    MinWidth(_) => "min_width"
    MaxWidth(_) => "max_width"
    MinHeight(_) => "min_height"
    MaxHeight(_) => "max_height"
    GridColumns(_) => "grid_columns"
    GridRows(_) => "grid_rows"
    RowGap(_) => "row_gap"
    ColumnGap(_) => "column_gap"
    TitlebarSafeArea(_) => "titlebar_safe_area"
    Vertical(_) => "vertical"
    Horizontal(_) => "horizontal"
    Sticky(_) => "sticky"
    ScrollOffsetX(_) => "scroll_offset_x"
    ScrollOffsetY(_) => "scroll_offset_y"
    ClassName(_) => "class"
    Chrome(_) => "chrome"
    Surface(_) => "surface"
    CornerRadius(_) => "corner_radius"
    Border(_) => "border"
    Variant(_) => "variant"
    Opacity(_) => "opacity"
    TranslateX(_) => "translate_x"
    TranslateY(_) => "translate_y"
    ScaleX(_) => "scale_x"
    ScaleY(_) => "scale_y"
    TextRole(_) => "text_role"
    FontSize(_) => "font_size"
    FontWeight(_) => "font_weight"
    Color(_) => "color"
    Selectable(_) => "selectable"
    Text(_) => "text"
    Title(_) => "title"
    Value(_) => "value"
    NumValue(_) => "num_value"
    Checked(_) => "checked"
    Selected(_) => "selected"
    Min(_) => "min"
    Max(_) => "max"
    Step(_) => "step"
    Indeterminate(_) => "indeterminate"
    Placeholder(_) => "placeholder"
    Symbol(_) => "symbol"
    ImageSource(_) => "image_source"
    ImageFit(_) => "image_fit"
    Items(_) => "items"
    Open(_) => "open"
    AnchorWidth(_) => "anchor_width"
    PanEnabled(_) => "pan_enabled"
    PanThreshold(_) => "pan_threshold"
    PanAxis(_) => "pan_axis"
    PanCapture(_) => "pan_capture"
    PanCancelable(_) => "pan_cancelable"
    HoverEnabled(_) => "hover_enabled"
    PressedSurface(_) => "pressed_surface"
    HoverSurface(_) => "hover_surface"
    PressedOpacity(_) => "pressed_opacity"
    Disabled(_) => "disabled"
    TestId(_) => "testid"
    Tooltip(_) => "tooltip"
    CustomProp(k, _) => "custom:" + k
  }
}

///|
pub fn default_reset_prop(key : String) -> HostProp? {
  match key {
    "padding" => Some(Padding(Insets::zero()))
    "spacing" => Some(Spacing(0.0))
    "grow" => Some(Grow(false))
    "flex_grow" => Some(FlexGrow(0.0))
    "flex_shrink" => Some(FlexShrink(0.0))
    "fill_cross" => Some(FillCross(false))
    "align" => Some(Align(Align::Start))
    "justify" => Some(Justify(Justify::Start))
    "wrap" => Some(Wrap(WrapMode::NoWrap))
    "width" => Some(Width(0.0))
    "height" => Some(Height(0.0))
    "min_width" => Some(MinWidth(0.0))
    "max_width" => Some(MaxWidth(0.0))
    "min_height" => Some(MinHeight(0.0))
    "max_height" => Some(MaxHeight(0.0))
    "grid_columns" => Some(GridColumns([]))
    "grid_rows" => Some(GridRows([]))
    "row_gap" => Some(RowGap(0.0))
    "column_gap" => Some(ColumnGap(0.0))
    "titlebar_safe_area" => Some(TitlebarSafeArea(false))
    "vertical" => Some(Vertical(false))
    "horizontal" => Some(Horizontal(false))
    "sticky" => Some(Sticky(false))
    "scroll_offset_x" => Some(ScrollOffsetX(0.0))
    "scroll_offset_y" => Some(ScrollOffsetY(0.0))
    "class" => Some(ClassName(""))
    "chrome" => Some(Chrome(@FabricStyle.ChromeMode::Styled))
    "surface" => Some(Surface(SurfaceToken::None))
    "corner_radius" => Some(CornerRadius(0.0))
    "border" => Some(Border(false))
    "variant" => Some(Variant(""))
    "opacity" => Some(Opacity(1.0))
    "translate_x" => Some(TranslateX(0.0))
    "translate_y" => Some(TranslateY(0.0))
    "scale_x" => Some(ScaleX(1.0))
    "scale_y" => Some(ScaleY(1.0))
    "text_role" => Some(TextRole(TextRole::Body))
    "font_size" => Some(FontSize(0.0))
    "font_weight" => Some(FontWeight(FontWeight::Regular))
    "color" => Some(Color(ColorToken::Primary))
    "selectable" => Some(Selectable(false))
    "text" => Some(Text(""))
    "title" => Some(Title(""))
    "value" => Some(Value(""))
    "num_value" => Some(NumValue(0.0))
    "checked" => Some(Checked(false))
    "selected" => Some(Selected(""))
    "min" => Some(Min(0.0))
    "max" => Some(Max(1.0))
    "step" => Some(Step(0.0))
    "indeterminate" => Some(Indeterminate(false))
    "placeholder" => Some(Placeholder(""))
    "symbol" => Some(Symbol(""))
    "image_source" => Some(ImageSource(ImageSource::FilePath("")))
    "image_fit" => Some(ImageFit(ImageFit::Contain))
    "items" => Some(Items([]))
    "open" => Some(Open(false))
    "anchor_width" => Some(AnchorWidth(0.0))
    "pan_enabled" => Some(PanEnabled(false))
    "pan_threshold" => Some(PanThreshold(10.0))
    "pan_axis" => Some(PanAxis(PanAxis::Any))
    "pan_capture" => Some(PanCapture(false))
    "pan_cancelable" => Some(PanCancelable(true))
    "hover_enabled" => Some(HoverEnabled(false))
    "pressed_surface" => Some(PressedSurface(SurfaceToken::None))
    "hover_surface" => Some(HoverSurface(SurfaceToken::None))
    "pressed_opacity" => Some(PressedOpacity(1.0))
    "disabled" => Some(Disabled(false))
    "testid" => Some(TestId(""))
    "tooltip" => Some(Tooltip(""))
    "cursor" | "custom:cursor" => Some(CustomProp("cursor", Str("")))
    "drag_cursor" | "custom:drag_cursor" =>
      Some(CustomProp("drag_cursor", Str("")))
    "zoom_enabled" | "custom:zoom_enabled" =>
      Some(CustomProp("zoom_enabled", Bool(false)))
    "rotate_deg" | "custom:rotate_deg" =>
      Some(CustomProp("rotate_deg", Num(0.0)))
    "custom:theme_scope" => Some(CustomProp("theme_scope", Str("")))
    "custom:data_state" => Some(CustomProp("data_state", Str("")))
    "custom:role" => Some(CustomProp("role", Str("")))
    "custom:aria-label" => Some(CustomProp("aria-label", Str("")))
    "custom:aria_label" => Some(CustomProp("aria_label", Str("")))
    "custom:aria-checked" => Some(CustomProp("aria-checked", Str("")))
    "custom:aria_checked" => Some(CustomProp("aria_checked", Str("")))
    "custom:aria-selected" => Some(CustomProp("aria-selected", Str("")))
    "custom:aria_selected" => Some(CustomProp("aria_selected", Str("")))
    "custom:__rich_runs" => Some(CustomProp("__rich_runs", Str("")))
    "custom:__rich_resolved" => Some(CustomProp("__rich_resolved", Str("")))
    "custom:__motion_transition" =>
      Some(CustomProp("__motion_transition", Str("")))
    "custom:__motion_layout" => Some(CustomProp("__motion_layout", Bool(false)))
    "custom:__presence_enter" => Some(CustomProp("__presence_enter", Str("")))
    "custom:__presence_exit" => Some(CustomProp("__presence_exit", Str("")))
    "custom:__presence_transition" =>
      Some(CustomProp("__presence_transition", Str("")))
    "custom:__matched_geometry" =>
      Some(CustomProp("__matched_geometry", Str("")))
    "custom:__matched_transition" =>
      Some(CustomProp("__matched_transition", Str("")))
    _ =>
      if map_custom_html_attr(key) is Some(attr_name) {
        Some(CustomProp(attr_name, Str("")))
      } else {
        None
      }
  }
}

///|
#inline(never)
pub fn decode_host_prop(name : String, val : HostPropValue) -> HostProp? {
  match (name, val) {
    ("padding", Str(s)) =>
      match Insets::decode(s) {
        Some(insets) => Some(Padding(insets))
        None => None
      }
    // A bare number (`padding: 12` from a guest) is the same inset on every side.
    ("padding", Num(n)) => Some(Padding(Insets::all(n)))
    ("spacing", Num(n)) => Some(Spacing(n))
    ("grow", Bool(b)) => Some(Grow(b))
    ("flex_grow", Num(n)) => Some(FlexGrow(n))
    ("flex_shrink", Num(n)) => Some(FlexShrink(n))
    ("fill_cross", Bool(b)) => Some(FillCross(b))
    ("align", Str(s)) =>
      match Align::from_token(s) {
        Some(a) => Some(Align(a))
        None => None
      }
    ("justify", Str(s)) =>
      match Justify::from_token(s) {
        Some(j) => Some(Justify(j))
        None => None
      }
    ("wrap", Str(s)) =>
      match WrapMode::from_token(s) {
        Some(w) => Some(Wrap(w))
        None => None
      }
    ("width", Num(n)) => Some(Width(n))
    ("height", Num(n)) => Some(Height(n))
    ("min_width", Num(n)) => Some(MinWidth(n))
    ("max_width", Num(n)) => Some(MaxWidth(n))
    ("min_height", Num(n)) => Some(MinHeight(n))
    ("max_height", Num(n)) => Some(MaxHeight(n))
    ("grid_columns", Str(s)) => Some(GridColumns(decode_grid_tracks(s)))
    ("grid_rows", Str(s)) => Some(GridRows(decode_grid_tracks(s)))
    ("row_gap", Num(n)) => Some(RowGap(n))
    ("column_gap", Num(n)) => Some(ColumnGap(n))
    ("titlebar_safe_area", Bool(b)) => Some(TitlebarSafeArea(b))
    ("vertical", Bool(b)) => Some(Vertical(b))
    ("horizontal", Bool(b)) => Some(Horizontal(b))
    ("sticky", Bool(b)) => Some(Sticky(b))
    ("scroll_offset_x", Num(n)) => Some(ScrollOffsetX(n))
    ("scroll_offset_y", Num(n)) => Some(ScrollOffsetY(n))
    ("class", Str(s)) => Some(ClassName(s))
    ("chrome", Str(s)) =>
      match decode_chrome_mode(s) {
        Some(m) => Some(Chrome(m))
        None => None
      }
    ("surface", Str(s)) =>
      match SurfaceToken::from_token(s) {
        Some(tok) => Some(Surface(tok))
        None => None
      }
    ("corner_radius", Num(n)) => Some(CornerRadius(n))
    ("border", Bool(b)) => Some(Border(b))
    ("variant", Str(s)) => Some(Variant(s))
    ("opacity", Num(n)) => Some(Opacity(n))
    ("translate_x", Num(n)) => Some(TranslateX(n))
    ("translate_y", Num(n)) => Some(TranslateY(n))
    ("scale_x", Num(n)) => Some(ScaleX(n))
    ("scale_y", Num(n)) => Some(ScaleY(n))
    ("text_role", Str(s)) =>
      match TextRole::from_token(s) {
        Some(r) => Some(TextRole(r))
        None => None
      }
    ("font_size", Num(n)) => Some(FontSize(n))
    ("font_weight", Str(s)) =>
      match FontWeight::from_token(s) {
        Some(w) => Some(FontWeight(w))
        None => None
      }
    ("color", Str(s)) =>
      match ColorToken::from_token(s) {
        Some(c) => Some(Color(c))
        None => None
      }
    ("selectable", Bool(b)) => Some(Selectable(b))
    ("text", Str(s)) => Some(Text(s))
    ("title", Str(s)) => Some(Title(s))
    ("value", Str(s)) => Some(Value(s))
    ("num_value", Num(n)) => Some(NumValue(n))
    ("checked", Bool(b)) => Some(Checked(b))
    ("selected", Str(s)) => Some(Selected(s))
    ("min", Num(n)) => Some(Min(n))
    ("max", Num(n)) => Some(Max(n))
    ("step", Num(n)) => Some(Step(n))
    ("indeterminate", Bool(b)) => Some(Indeterminate(b))
    ("placeholder", Str(s)) => Some(Placeholder(s))
    ("symbol", Str(s)) => Some(Symbol(s))
    ("image_source", Str(s)) =>
      match ImageSource::from_wire(s) {
        Some(src) => Some(ImageSource(src))
        None => None
      }
    ("image_fit", Str(s)) =>
      match ImageFit::from_token(s) {
        Some(f) => Some(ImageFit(f))
        None => None
      }
    ("items", Str(s)) => Some(Items(decode_items(s)))
    ("open", Bool(b)) => Some(Open(b))
    ("anchor_width", Num(n)) => Some(AnchorWidth(n))
    ("pan_enabled", Bool(b)) => Some(PanEnabled(b))
    ("pan_threshold", Num(n)) => Some(PanThreshold(n))
    ("pan_axis", Str(s)) =>
      match PanAxis::from_token(s) {
        Some(a) => Some(PanAxis(a))
        None => None
      }
    ("pan_capture", Bool(b)) => Some(PanCapture(b))
    ("pan_cancelable", Bool(b)) => Some(PanCancelable(b))
    ("hover_enabled", Bool(b)) => Some(HoverEnabled(b))
    ("pressed_surface", Str(s)) =>
      match SurfaceToken::from_token(s) {
        Some(tok) => Some(PressedSurface(tok))
        None => None
      }
    ("hover_surface", Str(s)) =>
      match SurfaceToken::from_token(s) {
        Some(tok) => Some(HoverSurface(tok))
        None => None
      }
    ("pressed_opacity", Num(n)) => Some(PressedOpacity(n))
    ("disabled", Bool(b)) => Some(Disabled(b))
    ("testid", Str(s)) => Some(TestId(s))
    ("tooltip", Str(s)) => Some(Tooltip(s))
    ("theme_scope", Str(s)) => Some(CustomProp("theme_scope", Str(s)))
    ("data_state", Str(s)) => Some(CustomProp("data_state", Str(s)))
    ("role", Str(s)) => Some(CustomProp("role", Str(s)))
    ("aria-label" | "aria_label", Str(s)) =>
      Some(CustomProp("aria-label", Str(s)))
    ("aria-checked" | "aria_checked", Str(s)) =>
      Some(CustomProp("aria-checked", Str(s)))
    ("aria-checked" | "aria_checked", Bool(b)) =>
      Some(CustomProp("aria-checked", Str(if b { "true" } else { "false" })))
    ("aria-selected" | "aria_selected", Str(s)) =>
      Some(CustomProp("aria-selected", Str(s)))
    ("aria-selected" | "aria_selected", Bool(b)) =>
      Some(CustomProp("aria-selected", Str(if b { "true" } else { "false" })))
    ("cursor", Str(s)) => Some(CustomProp("cursor", Str(s)))
    ("drag_cursor", Str(s)) => Some(CustomProp("drag_cursor", Str(s)))
    ("zoom_enabled", Bool(b)) => Some(CustomProp("zoom_enabled", Bool(b)))
    (k, v) if k.has_prefix("__") => Some(CustomProp(k, v))
    (k, v) =>
      if map_custom_html_attr(k) is Some(attr_name) {
        Some(CustomProp(attr_name, v))
      } else {
        None
      }
  }
}

///|
priv enum DynPropWireKind {
  WireStr
  WireNum
  WireBool
}

///|
#inline(never)
fn dyn_prop_wire_kind(name : String) -> DynPropWireKind? {
  match name {
    "spacing"
    | "flex_grow"
    | "flex_shrink"
    | "width"
    | "height"
    | "min_width"
    | "max_width"
    | "min_height"
    | "max_height"
    | "row_gap"
    | "column_gap"
    | "scroll_offset_x"
    | "scroll_offset_y"
    | "corner_radius"
    | "opacity"
    | "translate_x"
    | "translate_y"
    | "scale_x"
    | "scale_y"
    | "font_size"
    | "num_value"
    | "min"
    | "max"
    | "step"
    | "anchor_width" => Some(WireNum)
    "grow"
    | "fill_cross"
    | "titlebar_safe_area"
    | "vertical"
    | "horizontal"
    | "sticky"
    | "border"
    | "selectable"
    | "checked"
    | "indeterminate"
    | "open"
    | "disabled" => Some(WireBool)
    "padding"
    | "align"
    | "justify"
    | "wrap"
    | "grid_columns"
    | "grid_rows"
    | "class"
    | "chrome"
    | "surface"
    | "variant"
    | "text_role"
    | "font_weight"
    | "color"
    | "text"
    | "title"
    | "value"
    | "selected"
    | "placeholder"
    | "symbol"
    | "image_source"
    | "image_fit"
    | "testid"
    | "tooltip" => Some(WireStr)
    _ => None
  }
}

///|
#inline(never)
pub fn dyn_prop_key(attr_key : String) -> String? {
  if attr_key == "data-testid" {
    return Some("testid")
  }
  match attr_key.strip_prefix("ui_prop:") {
    Some(rest) => {
      let name = rest.to_owned()
      if dyn_prop_wire_kind(name) is Some(_) {
        Some(name)
      } else {
        None
      }
    }
    None => None
  }
}

///|
#inline(never)
pub fn decode_host_dyn_prop(attr_key : String, raw : String) -> HostProp? {
  if attr_key == "data-testid" {
    return if raw.is_empty() { None } else { Some(TestId(raw)) }
  }
  match attr_key.strip_prefix("ui_prop:") {
    Some(rest) => {
      let name = rest.to_owned()
      match dyn_prop_wire_kind(name) {
        Some(WireStr) => decode_host_prop(name, Str(raw))
        Some(WireBool) => decode_host_prop(name, Bool(raw == "true"))
        Some(WireNum) =>
          match parse_double_wire(raw) {
            Some(n) => decode_host_prop(name, Num(n))
            None => None
          }
        None => None
      }
    }
    None => None
  }
}

///|
/// Typed user interaction event emitted by a native host widget.
#derive(Eq, Debug)
pub(all) enum HostEvent {
  Press
  PressIn
  PressOut
  Hover(Bool)
  Focus(Bool)
  Edit(String)
  ChangeBool(Bool)
  ChangeStr(String)
  ChangeNum(Double)
  Dismiss
  KeyDown(String)
  Scroll(Double, Double)
  Refresh
  PointerDown(Double, Double, Double)
  PointerMove(Double, Double, Double)
  PointerUp(Double, Double, Double)
  PointerCancel
  Pan(PanPhase, PanGesture)
  Custom(String, Array[HostPropValue])
}

///|
pub impl Show for HostEvent with fn output(self, logger) {
  match self {
    Press => logger.write_string("Press")
    PressIn => logger.write_string("PressIn")
    PressOut => logger.write_string("PressOut")
    Hover(b) => logger.write_string("Hover(\{b})")
    Focus(b) => logger.write_string("Focus(\{b})")
    Edit(s) => logger.write_string("Edit(\{s})")
    ChangeBool(b) => logger.write_string("ChangeBool(\{b})")
    ChangeStr(s) => logger.write_string("ChangeStr(\{s})")
    ChangeNum(n) => logger.write_string("ChangeNum(\{n})")
    Dismiss => logger.write_string("Dismiss")
    KeyDown(k) => logger.write_string("KeyDown(\{k})")
    Scroll(x, y) => logger.write_string("Scroll(\{x}, \{y})")
    Refresh => logger.write_string("Refresh")
    PointerDown(x, y, t) => logger.write_string("PointerDown(\{x}, \{y}, \{t})")
    PointerMove(x, y, t) => logger.write_string("PointerMove(\{x}, \{y}, \{t})")
    PointerUp(x, y, t) => logger.write_string("PointerUp(\{x}, \{y}, \{t})")
    PointerCancel => logger.write_string("PointerCancel")
    Pan(phase, g) => logger.write_string("Pan(\{phase}, \{g})")
    Custom(name, args) =>
      logger.write_string("Custom(\{name}, \{args.length()})")
  }
}

///|
/// Custom native widget registration descriptor for `HostOps::define_view` (`@effect/ui-native/Native.defineView`).
pub struct HostCustomViewSpec[Node] {
  create : () -> Node
  attach : ((Node, (HostEvent) -> Unit) -> Unit)?
  set_prop : (Node, HostProp) -> Unit
  unset_prop : ((Node, String) -> Unit)?
  measure_leaf : (Node, Double?, Double?) -> (Double, Double)
  set_frame : (Node, Double, Double, Double, Double) -> Unit
  on_event : ((Node, HostEvent) -> Unit)?
  run_command : ((Node, String, HostPropValue) -> Result[HostPropValue, String])?
  destroy : (Node) -> Unit
  controlled_props : Array[String]
  should_recycle : ((Node) -> Bool)?
  prepare_for_recycle : ((Node) -> Unit)?
}

///|
/// Construct a `HostCustomViewSpec[Node]` for registering a custom native widget with `HostOps::define_view`.
pub fn[Node] HostCustomViewSpec::make(
  create~ : () -> Node,
  attach? : (Node, (HostEvent) -> Unit) -> Unit,
  set_prop? : (Node, HostProp) -> Unit,
  unset_prop? : (Node, String) -> Unit,
  measure_leaf? : (Node, Double?, Double?) -> (Double, Double),
  set_frame? : (Node, Double, Double, Double, Double) -> Unit,
  on_event? : (Node, HostEvent) -> Unit,
  run_command? : (Node, String, HostPropValue) -> Result[HostPropValue, String],
  destroy? : (Node) -> Unit,
  controlled_props? : Array[String],
  should_recycle? : (Node) -> Bool,
  prepare_for_recycle? : (Node) -> Unit,
) -> HostCustomViewSpec[Node] {
  {
    create,
    attach,
    set_prop: set_prop.unwrap_or(fn(_n, _p) { () }),
    unset_prop,
    measure_leaf: measure_leaf.unwrap_or(fn(_n, _w, _h) { (0.0, 0.0) }),
    set_frame: set_frame.unwrap_or(fn(_n, _x, _y, _w, _h) { () }),
    on_event,
    run_command,
    destroy: destroy.unwrap_or(fn(_n) { () }),
    controlled_props: controlled_props.unwrap_or([]),
    should_recycle,
    prepare_for_recycle,
  }
}

///|
/// Capability trait implemented by native host surfaces (`Int32` node handles)
/// that support registering and querying custom views.
pub(open) trait NativeViewHost {
  fn define_view(Self, String, HostCustomViewSpec[Int32]) -> Unit
  fn has_custom_view(Self, String) -> Bool
  fn custom_view_names(Self) -> Array[String]
}

///|
/// Tracked pseudo-state bitmask constants re-exported for host surfaces.
pub const TRACKED_STATE_HOVERED : UInt32 = @Tailwind.TW_STATE_HOVERED

///|
pub const TRACKED_STATE_PRESSED : UInt32 = @Tailwind.TW_STATE_PRESSED

///|
pub const TRACKED_STATE_FOCUSED : UInt32 = @Tailwind.TW_STATE_FOCUSED |
  @Tailwind.TW_STATE_FOCUS_VISIBLE |
  @Tailwind.TW_STATE_FOCUS_WITHIN

///|
/// Optional compositor/render-server motion capability table (`HostMotionOps[Node]`).
///
/// When a host supplies `motion` on `HostOps` (for example macOS AppKit backed by
/// Core Animation via `opraying/motion`), `UiHost` writes terminal
/// model values immediately and delegates smooth interpolation, velocity-continuous
/// additive residuals, enter/exit retire lifecycles, and shared-element geometry
/// transitions directly to the render server — skipping per-frame main-thread
/// stepping in `advance_frame_ms`.
pub struct HostMotionOps[Node] {
  animate_frame : (Node, @Taffy.Rect, @Taffy.Rect, AnimTransition) -> Unit
  animate_visuals : (
    Node,
    @FabricStyle.NodeVisuals,
    @FabricStyle.NodeVisuals,
    @FabricStyle.VisualPatch,
    AnimTransition,
  ) -> Unit
  animate_presence_enter : (Node, PresenceEffect, AnimTransition) -> Unit
  retire_node : (Node, PresenceEffect, AnimTransition, () -> Unit) -> Bool
  presentation_frame : (Node) -> @Taffy.Rect?
  cancel_node : (Node) -> Unit
  sync_keyframe_animation : (Node, String?) -> Unit
}

///|
/// Construct a `HostMotionOps[Node]` capability table with sensible defaults for optional hooks.
pub fn[Node] HostMotionOps::make(
  animate_frame~ : (Node, @Taffy.Rect, @Taffy.Rect, AnimTransition) -> Unit,
  animate_visuals~ : (
    Node,
    @FabricStyle.NodeVisuals,
    @FabricStyle.NodeVisuals,
    @FabricStyle.VisualPatch,
    AnimTransition,
  ) -> Unit,
  animate_presence_enter? : (Node, PresenceEffect, AnimTransition) -> Unit,
  retire_node? : (Node, PresenceEffect, AnimTransition, () -> Unit) -> Bool,
  presentation_frame? : (Node) -> @Taffy.Rect?,
  cancel_node? : (Node) -> Unit,
  sync_keyframe_animation? : (Node, String?) -> Unit,
) -> HostMotionOps[Node] {
  {
    animate_frame,
    animate_visuals,
    animate_presence_enter: animate_presence_enter.unwrap_or(fn(_n, _fx, _tr) {
      ()
    }),
    retire_node: retire_node.unwrap_or(fn(_n, _fx, _tr, _done) { false }),
    presentation_frame: presentation_frame.unwrap_or(fn(_n) { None }),
    cancel_node: cancel_node.unwrap_or(fn(_n) { () }),
    sync_keyframe_animation: sync_keyframe_animation.unwrap_or(fn(_n, _anim) {
      ()
    }),
  }
}

///|
/// Backend-agnostic capability table implemented by macOS AppKit, Linux GTK4, JS/Web, or MockNativeHost.
pub struct HostOps[Node] {
  root_node : () -> Node
  create_node : (NativeKind) -> Node
  insert_before : (Node, Node, Node?) -> Unit
  detach_node : (Node) -> Unit
  destroy_node : (Node) -> Unit
  set_prop : (Node, HostProp) -> Unit
  set_listener : (Node, ((HostEvent) -> Unit)?) -> Unit
  run_host_effect : (String, Node?, String) -> String
  set_window_title : (String) -> Unit
  schedule_flush : ((() -> Unit) -> Unit)?
  schedule_frame : (((Double) -> Unit) -> Unit)?
  commit : () -> Unit
  engine_layout : Bool
  viewport_size : () -> (Double, Double, Double)
  titlebar_safe_insets : () -> Insets
  measure_leaf : (Node, Double?, Double?) -> (Double, Double)
  /// First text baseline of a measured leaf, as an offset from the top of its
  /// border box (CSS `align-items: baseline`). `None` = synthesize from the box.
  leaf_baseline : (Node) -> Double?
  set_frame : (Node, Double, Double, Double, Double) -> Unit
  set_scroll_content_size : (Node, Double, Double) -> Unit
  set_scroll_offset : (Node, Double, Double) -> Unit
  bring_to_front : (Node, Node) -> Unit
  set_popover_frame : (Node, Double, Double) -> Unit
  apply_visuals : (Node, @FabricStyle.NodeVisuals, @FabricStyle.VisualPatch) -> Unit
  apply_layout : (Node, @Taffy.LayoutStyle?) -> Unit
  set_tracked_states : (Node, UInt32) -> Unit
  custom_views : Map[String, HostCustomViewSpec[Node]]
  motion : HostMotionOps[Node]?
  surface : SurfaceDyn?
  /// Optional opt-in predicate controlling whether a detached OS view may enter
  /// `UiHostSession`'s per-`NativeKind` `ViewRecyclePool` instead of being destroyed.
  /// Defaults to `false` so backends opt in once their `prepare_for_recycle` reset is wired.
  should_recycle : (NativeKind, Node) -> Bool
  /// Reset a detached OS view to a clean default state before entering the recycle pool.
  prepare_for_recycle : (NativeKind, Node) -> Unit
  /// Optional hook invoked right before a pooled OS view is handed to a newly created `HostNode`.
  on_reuse_recycled : (NativeKind, Node) -> Unit
}

///|
/// Construct a `HostOps[Node]` capability table with optional defaults for effects, title, scheduling, layout engine, frame ticker, custom views, motion, recycling, and commit.
pub fn[Node] HostOps::make(
  root_node~ : () -> Node,
  create_node~ : (NativeKind) -> Node,
  insert_before~ : (Node, Node, Node?) -> Unit,
  detach_node~ : (Node) -> Unit,
  destroy_node~ : (Node) -> Unit,
  set_prop~ : (Node, HostProp) -> Unit,
  set_listener~ : (Node, ((HostEvent) -> Unit)?) -> Unit,
  run_host_effect? : (String, Node?, String) -> String,
  set_window_title? : (String) -> Unit,
  schedule_flush? : (() -> Unit) -> Unit,
  schedule_frame? : ((Double) -> Unit) -> Unit,
  commit? : () -> Unit,
  engine_layout~ : Bool = false,
  viewport_size? : () -> (Double, Double, Double),
  titlebar_safe_insets? : () -> Insets,
  measure_leaf? : (Node, Double?, Double?) -> (Double, Double),
  leaf_baseline? : (Node) -> Double?,
  set_frame? : (Node, Double, Double, Double, Double) -> Unit,
  set_scroll_content_size? : (Node, Double, Double) -> Unit,
  set_scroll_offset? : (Node, Double, Double) -> Unit,
  bring_to_front? : (Node, Node) -> Unit,
  set_popover_frame? : (Node, Double, Double) -> Unit,
  apply_visuals? : (Node, @FabricStyle.NodeVisuals, @FabricStyle.VisualPatch) -> Unit,
  apply_layout? : (Node, @Taffy.LayoutStyle?) -> Unit,
  set_tracked_states? : (Node, UInt32) -> Unit,
  custom_views? : Map[String, HostCustomViewSpec[Node]],
  motion? : HostMotionOps[Node],
  surface? : SurfaceDyn,
  should_recycle? : (NativeKind, Node) -> Bool,
  prepare_for_recycle? : (NativeKind, Node) -> Unit,
  on_reuse_recycled? : (NativeKind, Node) -> Unit,
) -> HostOps[Node] {
  {
    root_node,
    create_node,
    insert_before,
    detach_node,
    destroy_node,
    set_prop,
    set_listener,
    run_host_effect: run_host_effect.unwrap_or(fn(_kind, _node, _arg) { "" }),
    set_window_title: set_window_title.unwrap_or(fn(_title) { () }),
    schedule_flush,
    schedule_frame,
    commit: commit.unwrap_or(fn() { () }),
    engine_layout,
    viewport_size: viewport_size.unwrap_or(fn() { (1280.0, 820.0, 1.0) }),
    titlebar_safe_insets: titlebar_safe_insets.unwrap_or(fn() { Insets::zero() }),
    measure_leaf: measure_leaf.unwrap_or(fn(_node, _w, _h) { (0.0, 0.0) }),
    leaf_baseline: leaf_baseline.unwrap_or(fn(_node) { None }),
    set_frame: set_frame.unwrap_or(fn(_node, _x, _y, _w, _h) { () }),
    set_scroll_content_size: set_scroll_content_size.unwrap_or(fn(
      _node,
      _w,
      _h,
    ) {
      ()
    }),
    set_scroll_offset: set_scroll_offset.unwrap_or(fn(_node, _x, _y) { () }),
    bring_to_front: bring_to_front.unwrap_or(fn(_parent, _child) { () }),
    set_popover_frame: set_popover_frame.unwrap_or(fn(_node, _w, _h) { () }),
    apply_visuals: apply_visuals.unwrap_or(fn(_node, _vis, _patch) { () }),
    apply_layout: apply_layout.unwrap_or(fn(_node, _layout) { () }),
    set_tracked_states: set_tracked_states.unwrap_or(fn(_node, _mask) { () }),
    custom_views: custom_views.unwrap_or(Map([])),
    motion,
    surface,
    should_recycle: should_recycle.unwrap_or(fn(_kind, _node) { false }),
    prepare_for_recycle: prepare_for_recycle.unwrap_or(fn(_kind, _node) { () }),
    on_reuse_recycled: on_reuse_recycled.unwrap_or(fn(_kind, _node) { () }),
  }
}

///|
/// Recover the typed live host surface `S` attached via `SurfaceSlot::pack`, if matching.
pub fn[Node, S] HostOps::host_surface(
  self : HostOps[Node],
  slot : SurfaceSlot[S],
) -> S? {
  match self.surface {
    Some(packed) => slot.unpack(packed)
    None => None
  }
}

///|
/// Register a custom native widget implementation for `NativeKind::Custom(name)` directly on `HostOps`.
pub fn[Node] HostOps::define_view(
  self : HostOps[Node],
  name : String,
  spec : HostCustomViewSpec[Node],
) -> Unit {
  self.custom_views[name] = spec
}
