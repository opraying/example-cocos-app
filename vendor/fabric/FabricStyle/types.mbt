///|
/// Window-inactive pseudo-state flag (`window-inactive:` variant) paired with `@Tailwind.TW_STATE_*`.
pub const STATE_WINDOW_INACTIVE : UInt32 = @Tailwind.TW_STATE_WINDOW_INACTIVE

///|
/// Dependency bitmask for safe-area padding utilities (`p-safe`, `px-safe`, `py-safe`, `pt-safe`, `pr-safe`, `pb-safe`, `pl-safe`, `ps-safe`, `pe-safe`).
pub const TW_DEP_SAFE_AREA : UInt32 = @Tailwind.TW_DEP_SAFE_AREA

///|
/// Dependency bitmask for host window active/inactive state (`window-inactive:`).
pub const TW_DEP_WINDOW_ACTIVE : UInt32 = @Tailwind.TW_DEP_WINDOW_ACTIVE

///|
/// Dynamic dependency bitmask covering all runtime-varying Tailwind variant inputs.
pub const DYNAMIC_DEPS_MASK : UInt32 = @Tailwind.TW_DEP_DARK |
  @Tailwind.TW_DEP_WIDTH |
  @Tailwind.TW_DEP_HEIGHT |
  @Tailwind.TW_DEP_RTL |
  @Tailwind.TW_DEP_STATE |
  @Tailwind.TW_DEP_GROUP |
  @Tailwind.TW_DEP_PEER |
  @Tailwind.TW_DEP_POSITION |
  @Tailwind.TW_DEP_MOTION |
  @Tailwind.TW_DEP_THEME |
  @Tailwind.TW_DEP_CURRENT_COLOR |
  @Tailwind.TW_DEP_DATA |
  @Tailwind.TW_DEP_CONTAINER |
  @Tailwind.TW_DEP_SAFE_AREA |
  @Tailwind.TW_DEP_WINDOW_ACTIVE

///|
/// Native OS control size scale (maps to AppKit `NSControlSize`, UIKit/GTK/Win32 compact/regular/large metrics).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ControlSize {
  Mini
  Small
  Regular
  Large
}

///|
/// Infer a native `ControlSize` from optional explicit height and font size.
pub fn ControlSize::from_metrics(
  height? : Double,
  font_size~ : Double = 14.0,
) -> ControlSize {
  match height {
    Some(h) =>
      if h <= 20.0 {
        Mini
      } else if h <= 25.0 {
        Small
      } else if h >= 34.0 {
        Large
      } else {
        Regular
      }
    None =>
      if font_size <= 11.5 {
        Mini
      } else if font_size <= 12.5 {
        Small
      } else if font_size >= 15.5 {
        Large
      } else {
        Regular
      }
  }
}

///|
/// Convert `ControlSize` to a stable integer code (`0=Mini`, `1=Small`, `2=Regular`, `3=Large`).
pub fn ControlSize::to_code(self : ControlSize) -> Int32 {
  match self {
    Mini => 0
    Small => 1
    Regular => 2
    Large => 3
  }
}

///|
/// Native OS system button bezel flavor (maps cleanly to AppKit `NSBezelStyle` / UIKit / GTK / Fluent).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum SystemButtonBezel {
  Push
  AccentPush
  DestructivePush
  Glass
  Capsule
  Toolbar
  Borderless
}

///|
/// Convert `SystemButtonBezel` to a stable integer code (`0..6`).
pub fn SystemButtonBezel::to_code(self : SystemButtonBezel) -> Int32 {
  match self {
    Push => 0
    AccentPush => 1
    DestructivePush => 2
    Glass => 3
    Capsule => 4
    Toolbar => 5
    Borderless => 6
  }
}

///|
/// Native OS system control kind rendered with platform-authentic chrome.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum SystemWidgetKind {
  Button(SystemButtonBezel)
  Switch
  Checkbox
  Radio
  PopUp
  Segmented
  Slider
  Stepper
  Progress
  SearchField
  DatePicker
  ColorWell
  GlassSurface
}

///|
/// Specification for an OS system-styled native control (`ChromeMode::System`).
#derive(Eq, Hash, @debug.Debug)
pub(all) struct SystemChromeSpec {
  kind : SystemWidgetKind
  control_size : ControlSize?
}

///|
/// Construct a `SystemChromeSpec` for `kind` with optional explicit `control_size`.
pub fn SystemChromeSpec::new(
  kind : SystemWidgetKind,
  control_size? : ControlSize,
) -> SystemChromeSpec {
  { kind, control_size, }
}

///|
/// Dual-mode native appearance contract:
/// - `Styled`: Native OS view with platform chrome stripped (`appearance-none`), 100% styled by Tailwind / `DesignSystemSpec`.
/// - `System(spec)`: Native OS system-styled control (`appearance-auto`), measured intrinsically with `SystemWidgetVisuals`.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ChromeMode {
  Styled
  System(SystemChromeSpec)
}

///|
/// Projected visual styling for an OS system-chrome native control (`ChromeMode::System`).
#derive(Eq, @debug.Debug)
pub(all) struct SystemWidgetVisuals {
  kind : SystemWidgetKind
  control_size : ControlSize
  tint_color : @TailwindTokens.RgbaColor?
  text_color : @TailwindTokens.RgbaColor?
  font_size : Double
  font_weight : Int32
  font_family : String?
  disabled : Bool
  window_active : Bool
}

///|
/// Explicit diff field distinguishing "unchanged" (`Keep`) from "update/reset to concrete value" (`Set`).
#derive(Eq, @debug.Debug)
pub(all) enum PatchVal[T] {
  Keep
  Set(T)
}

///|
/// Explicit inline/base override allowing `Unset` to clear a previous override and fall back to classes/inheritance.
#derive(Eq, @debug.Debug)
pub(all) enum PropOverride[T] {
  Unchanged
  Override(T)
  Unset
}

///|
/// Canonical visual paint properties of a native view container.
#derive(Eq, @debug.Debug)
pub(all) struct ViewVisuals {
  background : @TailwindTokens.RgbaColor
  border_sides : @TailwindTokens.BorderSides?
  corner_radii : @TailwindTokens.CornerRadiiSpec?
  outline : @TailwindTokens.OutlineSpec?
  shadows : Array[@TailwindTokens.BoxShadowSpec]
  gradient : @TailwindTokens.GradientSpec?
  /// Multi-layer CSS `background-image` (ambient canvases, repeat textures).
  background_paint : BackgroundPaint?
  filter : @TailwindTokens.FilterSpec?
  backdrop_filter : @TailwindTokens.FilterSpec?
  opacity : Double
  transform : Transform2D
  /// Ordered CSS transform operations preserving `%` translates, `skewX`/`skewY`, 3D ops, and op order.
  transform_ops : Array[@TailwindTokens.TransformOp]
  /// Optional CSS `transform-origin` string (e.g. `"top left"`, `"50% 50%"`).
  transform_origin : String?
  clips : Bool
  hidden : Bool
  cursor : CursorMode?
  pointer_events : PointerEventsMode?
  user_select : UserSelectMode
  scroll : ScrollStyleSpec
  touch_action : TouchActionSpec
  tab_index : Int32?
}

///|
/// Shared immutable empty arrays reused by default/unstyled visuals to avoid
/// per-node heap allocations (`NEVER` mutate in place).
let empty_transform_ops : Array[@TailwindTokens.TransformOp] = []

///|
let empty_shadows : Array[@TailwindTokens.BoxShadowSpec] = []

///|
let empty_text_shadows : Array[TextShadow] = []

///|
/// Default transparent, unstyled `ViewVisuals`.
pub fn ViewVisuals::default() -> ViewVisuals {
  {
    background: @TailwindTokens.RgbaColor::transparent(),
    border_sides: None,
    corner_radii: None,
    outline: None,
    shadows: empty_shadows,
    gradient: None,
    background_paint: None,
    filter: None,
    backdrop_filter: None,
    opacity: 1.0,
    transform: Transform2D::identity(),
    transform_ops: empty_transform_ops,
    transform_origin: None,
    clips: false,
    hidden: false,
    cursor: None,
    pointer_events: None,
    user_select: Default,
    scroll: ScrollStyleSpec::default(),
    touch_action: TouchActionSpec::default(),
    tab_index: None,
  }
}

///|
/// Return `true` when `self` paints no visible box decoration and requires no clip/transform/opacity layer.
pub fn ViewVisuals::is_visually_empty(self : ViewVisuals) -> Bool {
  let has_bg = self.background.a() > 0
  let has_border = match self.border_sides {
    Some(bs) => bs.is_visible()
    None => false
  }
  let has_outline = match self.outline {
    Some(o) => o.is_visible()
    None => false
  }
  !has_bg &&
  !has_border &&
  !has_outline &&
  self.shadows.is_empty() &&
  self.gradient is None &&
  self.background_paint is None &&
  self.filter is None &&
  self.backdrop_filter is None &&
  self.opacity == 1.0 &&
  self.transform.is_identity() &&
  self.transform_ops.is_empty() &&
  !self.clips &&
  !self.hidden &&
  self.cursor is None &&
  self.pointer_events is None &&
  self.user_select == Default &&
  !self.scroll.is_specified() &&
  !self.touch_action.is_specified() &&
  self.tab_index is None
}

///|
/// Canonical resolved typography properties (after CSS inheritance).
/// `text_align`: `0=Start/Left`, `1=Center`, `2=End/Right`, `3=Justify`.
/// `text_decoration`: `0=None`, `1=Underline`, `2=LineThrough`, `3=Overline`, `4=UnderlineLineThrough`.
/// `text_transform` (inherited): `0=None`, `1=Uppercase`, `2=Lowercase`, `3=Capitalize`.
#derive(Eq, @debug.Debug)
pub(all) struct TextVisuals {
  color : @TailwindTokens.RgbaColor
  color_explicit : Bool
  font_size : Double
  font_weight : Int32
  font_family : String?
  italic : Bool
  line_height : Double
  letter_spacing : Double
  text_align : Int32
  max_lines : Int32
  text_decoration : Int32
  placeholder_color : @TailwindTokens.RgbaColor?
  text_transform : Int32
  /// Own (non-inherited) CSS `text-shadow` layers, first layer on top.
  text_shadows : Array[TextShadow]
}

///|
/// Default `TextVisuals` (`14.0pt`, weight `400`, non-italic, no decoration).
pub fn TextVisuals::default() -> TextVisuals {
  {
    color: @TailwindTokens.RgbaColor::black(),
    color_explicit: false,
    font_size: 14.0,
    font_weight: 400,
    font_family: None,
    italic: false,
    line_height: 0.0,
    letter_spacing: 0.0,
    text_align: 0,
    max_lines: 0,
    text_decoration: 0,
    placeholder_color: None,
    text_transform: 0,
    text_shadows: empty_text_shadows,
  }
}

///|
/// Immutable shared box holding low-frequency visual fields (`shadows`, `gradient`,
/// `filter`, `backdrop_filter`, `transform`, `outline`). Allocated only when at least
/// one rare field is non-default (`NodeVisuals.rare == None` for common nodes).
#derive(Eq, @debug.Debug)
pub(all) struct RareVisualBox {
  shadows : Array[@TailwindTokens.BoxShadowSpec]
  gradient : @TailwindTokens.GradientSpec?
  filter : @TailwindTokens.FilterSpec?
  backdrop_filter : @TailwindTokens.FilterSpec?
  transform : Transform2D
  outline : @TailwindTokens.OutlineSpec?
}

///|
/// Return `true` when all rare visual fields are empty/default.
pub fn RareVisualBox::is_empty(self : RareVisualBox) -> Bool {
  self.shadows.is_empty() &&
  self.gradient is None &&
  self.filter is None &&
  self.backdrop_filter is None &&
  self.transform.is_identity() &&
  self.outline is None
}

///|
/// Extract a `RareVisualBox` from `v`, returning `None` when all rare fields are default.
pub fn RareVisualBox::from_view(v : ViewVisuals) -> RareVisualBox? {
  let has_outline = match v.outline {
    Some(o) => o.is_visible()
    None => false
  }
  if v.shadows.is_empty() &&
    v.gradient is None &&
    v.filter is None &&
    v.backdrop_filter is None &&
    v.transform.is_identity() &&
    v.transform_ops.is_empty() &&
    !has_outline {
    None
  } else {
    Some({
      shadows: v.shadows,
      gradient: v.gradient,
      filter: v.filter,
      backdrop_filter: v.backdrop_filter,
      transform: v.transform,
      outline: v.outline,
    })
  }
}

///|
/// Complete canonical visual state for a shadow node.
#derive(Eq, @debug.Debug)
pub(all) struct NodeVisuals {
  chrome_mode : ChromeMode
  view : ViewVisuals
  text : TextVisuals
  /// Immutable shared box for rare visual effects (`None` for nodes without shadows/gradients/filters/transforms/outline).
  rare : RareVisualBox?
  system : SystemWidgetVisuals?
  transition : @TailwindTokens.TransitionSpec?
  transition_property : String?
  /// CSS timing function from `ease-*` (`linear`, `cubic-bezier(...)`); `None` uses the engine default.
  transition_timing : String?
  /// Resolved Tailwind CSS `animation` value (`animate-spin`, `animate-pulse`, `animate-bounce`, `animate-ping`, `animate-none`).
  animation : String?
  /// Explicit opt-in for layout `frame` transitions (`transition-layout`); `transition-all` remains visual-only.
  transition_layout : Bool
  uses_intrinsic_measure : Bool
}

///|
/// Default `NodeVisuals` in `ChromeMode::Styled`.
pub fn NodeVisuals::default() -> NodeVisuals {
  {
    chrome_mode: Styled,
    view: ViewVisuals::default(),
    text: TextVisuals::default(),
    rare: None,
    system: None,
    transition: None,
    transition_property: None,
    transition_timing: None,
    animation: None,
    transition_layout: false,
    uses_intrinsic_measure: false,
  }
}

///|
/// Typed base or inline style override supporting explicit `Override(v)` and `Unset`.
#derive(Eq, @debug.Debug)
pub(all) struct StylePatch {
  width : PropOverride[@TailwindTokens.CssLength]
  height : PropOverride[@TailwindTokens.CssLength]
  min_width : PropOverride[@TailwindTokens.CssLength]
  max_width : PropOverride[@TailwindTokens.CssLength]
  min_height : PropOverride[@TailwindTokens.CssLength]
  max_height : PropOverride[@TailwindTokens.CssLength]
  padding : PropOverride[@Taffy.Edges]
  margin : PropOverride[@Taffy.Edges]
  gap_row : PropOverride[Double]
  gap_col : PropOverride[Double]
  flex_direction : PropOverride[@TailwindTokens.FlexDirection]
  flex_grow : PropOverride[Double]
  flex_shrink : PropOverride[Double]
  align_items : PropOverride[@TailwindTokens.AlignItems]
  justify_content : PropOverride[@TailwindTokens.JustifyContent]
  flex_wrap : PropOverride[@TailwindTokens.FlexWrap]
  background : PropOverride[@TailwindTokens.RgbaColor]
  text_color : PropOverride[@TailwindTokens.RgbaColor]
  border_color : PropOverride[@TailwindTokens.RgbaColor]
  border_width : PropOverride[Double]
  corner_radius : PropOverride[Double]
  opacity : PropOverride[Double]
  transform : PropOverride[Transform2D]
  font_size : PropOverride[Double]
  font_weight : PropOverride[Int32]
  font_family : PropOverride[String]
  italic : PropOverride[Bool]
  text_decoration : PropOverride[Int32]
  tint_color : PropOverride[@TailwindTokens.RgbaColor]
  control_size : PropOverride[ControlSize]
  cursor : PropOverride[CursorMode]
  pointer_events : PropOverride[PointerEventsMode]
  user_select : PropOverride[UserSelectMode]
  scroll : PropOverride[ScrollStyleSpec]
  touch_action : PropOverride[TouchActionSpec]
  tab_index : PropOverride[Int32]
}

///|
priv struct StyleSingletons {
  mut empty_style_patch : StylePatch?
  mut default_inherited : InheritedContext?
  mut default_tw_ctx : @Tailwind.TwContext?
  mut default_interactivity : InteractivityResolved?
}

///|
let style_singletons : StyleSingletons = {
  empty_style_patch: None,
  default_inherited: None,
  default_tw_ctx: None,
  default_interactivity: None,
}

///|
fn get_empty_style_patch() -> StylePatch {
  match style_singletons.empty_style_patch {
    Some(v) => v
    None => {
      let v : StylePatch = {
        width: Unchanged,
        height: Unchanged,
        min_width: Unchanged,
        max_width: Unchanged,
        min_height: Unchanged,
        max_height: Unchanged,
        padding: Unchanged,
        margin: Unchanged,
        gap_row: Unchanged,
        gap_col: Unchanged,
        flex_direction: Unchanged,
        flex_grow: Unchanged,
        flex_shrink: Unchanged,
        align_items: Unchanged,
        justify_content: Unchanged,
        flex_wrap: Unchanged,
        background: Unchanged,
        text_color: Unchanged,
        border_color: Unchanged,
        border_width: Unchanged,
        corner_radius: Unchanged,
        opacity: Unchanged,
        transform: Unchanged,
        font_size: Unchanged,
        font_weight: Unchanged,
        font_family: Unchanged,
        italic: Unchanged,
        text_decoration: Unchanged,
        tint_color: Unchanged,
        control_size: Unchanged,
        cursor: Unchanged,
        pointer_events: Unchanged,
        user_select: Unchanged,
        scroll: Unchanged,
        touch_action: Unchanged,
        tab_index: Unchanged,
      }
      style_singletons.empty_style_patch = Some(v)
      v
    }
  }
}

///|
/// Empty `StylePatch` with all fields set to `Unchanged`.
pub fn StylePatch::empty() -> StylePatch {
  get_empty_style_patch()
}

///|
/// Inherited CSS typography, environment, and `--*` custom property context flowing down the tree.
#derive(Eq, @debug.Debug)
pub(all) struct InheritedContext {
  text_color : @TailwindTokens.RgbaColor
  font_size : Double
  font_weight : Int32
  font_family : String?
  italic : Bool
  line_height : Double
  /// Unitless inherited `line-height` ratio (`0.0` when the inherited value is a length or `normal`).
  line_height_ratio : Double
  letter_spacing : Double
  text_align : Int32
  text_transform : Int32
  dark : Bool
  window_active : Bool
  reduce_motion : Bool
  rtl : Bool
  viewport_w : Double
  viewport_h : Double
  container_w : Double
  safe_area : (Double, Double, Double, Double)
  custom_props : Map[String, String]
}

///|
/// Alias for `InheritedContext` as the full style evaluation context flowing through `StyleEngine`.
pub type StyleContext = InheritedContext

///|
/// Default `InheritedContext` (light mode, active window, `14.0pt` font, `1024x768` viewport, zero safe-area insets).
pub fn InheritedContext::default() -> InheritedContext {
  {
    text_color: @TailwindTokens.RgbaColor::black(),
    font_size: 14.0,
    font_weight: 400,
    font_family: None,
    italic: false,
    line_height: 0.0,
    line_height_ratio: 0.0,
    letter_spacing: 0.0,
    text_align: 0,
    text_transform: 0,
    dark: false,
    window_active: true,
    reduce_motion: false,
    rtl: false,
    viewport_w: 1024.0,
    viewport_h: 768.0,
    container_w: 1024.0,
    safe_area: (0.0, 0.0, 0.0, 0.0),
    custom_props: Map([]),
  }
}

///|
fn get_default_inherited_context() -> InheritedContext {
  match style_singletons.default_inherited {
    Some(v) => v
    None => {
      let v = InheritedContext::default()
      style_singletons.default_inherited = Some(v)
      v
    }
  }
}

///|
fn get_default_tw_context() -> @Tailwind.TwContext {
  match style_singletons.default_tw_ctx {
    Some(v) => v
    None => {
      let v = @Tailwind.TwContext::default()
      style_singletons.default_tw_ctx = Some(v)
      v
    }
  }
}

///|
fn get_default_interactivity_resolved() -> InteractivityResolved {
  match style_singletons.default_interactivity {
    Some(v) => v
    None => {
      let v : InteractivityResolved = {
        user_select: Default,
        scroll: ScrollStyleSpec::default(),
        touch_action: TouchActionSpec::default(),
        pointer_events: None,
        cursor: None,
        tab_index: None,
      }
      style_singletons.default_interactivity = Some(v)
      v
    }
  }
}

///|
/// Return a copy of `self` with non-negative safe-area insets `(top, right, bottom, left)` in points.
pub fn InheritedContext::with_safe_area(
  self : InheritedContext,
  top : Double,
  right : Double,
  bottom : Double,
  left : Double,
) -> InheritedContext {
  {
    ..self,
    safe_area: (
      if top > 0.0 {
        top
      } else {
        0.0
      },
      if right > 0.0 {
        right
      } else {
        0.0
      },
      if bottom > 0.0 {
        bottom
      } else {
        0.0
      },
      if left > 0.0 {
        left
      } else {
        0.0
      },
    ),
  }
}
