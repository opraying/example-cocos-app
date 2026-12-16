/// - **Overlay**: builder-values — `0.3.0` `Contain` constructors, `LayoutStyle` percentage/calc/text-align/contain/flag builders, and fast-path edge/gap/calc resolution helpers.

///|
/// Active `calc(...)` resolver bound for the duration of a `LayoutTree` layout pass.
let active_calc_resolver : Ref[((Int32, Double) -> Double)?] = Ref(None)

///|
/// Set the callback used to resolve `Dimension::Calc(id)` values against a percentage basis.
pub fn LayoutTree::set_calc_resolver(
  self : LayoutTree,
  resolver : ((Int32, Double) -> Double)?,
) -> Unit {
  self.calc_resolver = resolver
}

///|
/// Resolve a `Dimension::Calc(id)` value against `basis` using the configured `calc_resolver`
/// (returns `0.0` if no resolver is installed).
pub fn LayoutTree::resolve_calc(
  self : LayoutTree,
  id : Int32,
  basis : Double,
) -> Double {
  match self.calc_resolver {
    Some(f) => f(id, basis)
    None => 0.0
  }
}

///|
/// Return `true` when this alignment carries CSS Box Alignment `safe` overflow protection.
pub fn AlignItems::is_safe(self : AlignItems) -> Bool {
  match self {
    SafeStart
    | SafeEnd
    | SafeFlexStart
    | SafeFlexEnd
    | SafeCenter
    | SafeSelfStart
    | SafeSelfEnd => true
    _ => false
  }
}

///|
/// Strip the `safe` overflow modifier and return the base alignment keyword.
pub fn AlignItems::keyword(self : AlignItems) -> AlignItems {
  match self {
    SafeStart => Start
    SafeEnd => End
    SafeFlexStart => FlexStart
    SafeFlexEnd => FlexEnd
    SafeCenter => Center
    SafeSelfStart => SelfStart
    SafeSelfEnd => SelfEnd
    other => other
  }
}

///|
/// Apply CSS `safe` overflow protection to a positional `AlignItems` value.
pub fn AlignItems::safe(self : AlignItems) -> AlignItems {
  match self {
    Start => SafeStart
    End => SafeEnd
    FlexStart => SafeFlexStart
    FlexEnd => SafeFlexEnd
    Center => SafeCenter
    SelfStart => SafeSelfStart
    SelfEnd => SafeSelfEnd
    other => other
  }
}

///|
/// Return `true` when this content alignment carries CSS Box Alignment `safe` overflow protection.
pub fn AlignContent::is_safe(self : AlignContent) -> Bool {
  match self {
    SafeStart | SafeEnd | SafeFlexStart | SafeFlexEnd | SafeCenter => true
    _ => false
  }
}

///|
/// Strip the `safe` overflow modifier and return the base content alignment keyword.
pub fn AlignContent::keyword(self : AlignContent) -> AlignContent {
  match self {
    SafeStart => Start
    SafeEnd => End
    SafeFlexStart => FlexStart
    SafeFlexEnd => FlexEnd
    SafeCenter => Center
    other => other
  }
}

///|
/// Apply CSS `safe` overflow protection to a positional `AlignContent` value.
pub fn AlignContent::safe(self : AlignContent) -> AlignContent {
  match self {
    Start => SafeStart
    End => SafeEnd
    FlexStart => SafeFlexStart
    FlexEnd => SafeFlexEnd
    Center => SafeCenter
    other => other
  }
}

///|
/// Return empty `Contain` flags (no containment).
pub fn Contain::none() -> Contain {
  default_contain_none_singleton
}

///|
/// Return `Contain` with `layout` containment enabled.
pub fn Contain::layout() -> Contain {
  { size: false, inline_size: false, layout: true, style: false, paint: false, }
}

///|
/// Return `Contain` with `paint` containment enabled.
pub fn Contain::paint() -> Contain {
  { size: false, inline_size: false, layout: false, style: false, paint: true, }
}

///|
/// Return `Contain` with `size` containment enabled.
pub fn Contain::size() -> Contain {
  { size: true, inline_size: false, layout: false, style: false, paint: false, }
}

///|
/// Return `Contain` with `inline-size` containment enabled.
pub fn Contain::inline_size() -> Contain {
  { size: false, inline_size: true, layout: false, style: false, paint: false, }
}

///|
/// Return `Contain` matching CSS `contain: content` (`layout`, `style`, `paint`).
pub fn Contain::content() -> Contain {
  { size: false, inline_size: false, layout: true, style: true, paint: true, }
}

///|
/// Return `Contain` matching CSS `contain: strict` (`size`, `layout`, `style`, `paint`).
pub fn Contain::strict() -> Contain {
  { size: true, inline_size: false, layout: true, style: true, paint: true, }
}

///|
/// Combine two `Contain` flag sets via logical OR.
pub fn Contain::union(self : Contain, other : Contain) -> Contain {
  {
    size: self.size || other.size,
    inline_size: self.inline_size || other.inline_size,
    layout: self.layout || other.layout,
    style: self.style || other.style,
    paint: self.paint || other.paint,
  }
}

///|
/// Return `true` when this containment establishes an independent formatting context (`layout` or `paint`).
pub fn Contain::establishes_independent_formatting_context(
  self : Contain,
) -> Bool {
  self.layout || self.paint
}

///|
/// Return `true` when this containment suppresses the box's baseline (`layout` or `size`).
pub fn Contain::suppresses_baseline(self : Contain) -> Bool {
  self.layout || self.size
}

///|
/// Return `true` when this containment prevents overflowing content from contributing to ancestor scrollable overflow.
pub fn Contain::contains_scrollable_overflow(self : Contain) -> Bool {
  self.layout || self.paint
}

///|
/// Set dimension-typed padding edges (`Length`, `Percent`, `Calc`, or `Auto` to fall back to `padding`).
pub fn LayoutStyle::with_padding_edges(
  self : LayoutStyle,
  top~ : Dimension = Auto,
  right~ : Dimension = Auto,
  bottom~ : Dimension = Auto,
  left~ : Dimension = Auto,
) -> LayoutStyle {
  { ..self, padding_dim: Some({ top, right, bottom, left, }), }
}

///|
/// Set percentage padding edges (fractions `0.0..=1.0` resolved against containing block width).
pub fn LayoutStyle::with_padding_percent(
  self : LayoutStyle,
  pct : Edges,
) -> LayoutStyle {
  {
    ..self,
    padding_dim: Some({
      top: Percent(pct.top),
      right: Percent(pct.right),
      bottom: Percent(pct.bottom),
      left: Percent(pct.left),
    }),
  }
}

///|
/// Set dimension-typed margin edges (`Length`, `Percent`, `Calc`, or `Auto` to fall back to `margin`/`margin_auto`).
pub fn LayoutStyle::with_margin_edges(
  self : LayoutStyle,
  top~ : Dimension = Auto,
  right~ : Dimension = Auto,
  bottom~ : Dimension = Auto,
  left~ : Dimension = Auto,
) -> LayoutStyle {
  { ..self, margin_dim: Some({ top, right, bottom, left, }), }
}

///|
/// Set percentage margin edges (fractions `0.0..=1.0` resolved against containing block width).
pub fn LayoutStyle::with_margin_percent(
  self : LayoutStyle,
  pct : Edges,
) -> LayoutStyle {
  {
    ..self,
    margin_dim: Some({
      top: Percent(pct.top),
      right: Percent(pct.right),
      bottom: Percent(pct.bottom),
      left: Percent(pct.left),
    }),
  }
}

///|
/// Set dimension-typed border edges (`Length`, `Percent`, `Calc`, or `Auto` to fall back to `border`).
pub fn LayoutStyle::with_border_edges(
  self : LayoutStyle,
  top~ : Dimension = Auto,
  right~ : Dimension = Auto,
  bottom~ : Dimension = Auto,
  left~ : Dimension = Auto,
) -> LayoutStyle {
  { ..self, border_dim: Some({ top, right, bottom, left, }), }
}

///|
/// Set both row and column gaps as `Dimension` values (`Length`, `Percent`, `Calc`).
pub fn LayoutStyle::with_gap_dim(
  self : LayoutStyle,
  gap : Dimension,
) -> LayoutStyle {
  { ..self, row_gap_dim: Some(gap), column_gap_dim: Some(gap), }
}

///|
/// Set `row-gap` as a `Dimension` (`Length`, `Percent`, `Calc`).
pub fn LayoutStyle::with_row_gap_dim(
  self : LayoutStyle,
  row_gap : Dimension,
) -> LayoutStyle {
  { ..self, row_gap_dim: Some(row_gap), }
}

///|
/// Set `column-gap` as a `Dimension` (`Length`, `Percent`, `Calc`).
pub fn LayoutStyle::with_column_gap_dim(
  self : LayoutStyle,
  column_gap : Dimension,
) -> LayoutStyle {
  { ..self, column_gap_dim: Some(column_gap), }
}

///|
/// Set both row and column gaps as percentage fractions (`0.0..=1.0`).
pub fn LayoutStyle::with_gap_percent(
  self : LayoutStyle,
  pct : Double,
) -> LayoutStyle {
  self.with_gap_dim(Percent(pct))
}

///|
/// Set `row-gap` as a percentage fraction (`0.0..=1.0`, resolves against container height when definite).
pub fn LayoutStyle::with_row_gap_percent(
  self : LayoutStyle,
  pct : Double,
) -> LayoutStyle {
  self.with_row_gap_dim(Percent(pct))
}

///|
/// Set `column-gap` as a percentage fraction (`0.0..=1.0`, resolves against container width when definite).
pub fn LayoutStyle::with_column_gap_percent(
  self : LayoutStyle,
  pct : Double,
) -> LayoutStyle {
  self.with_column_gap_dim(Percent(pct))
}

///|
/// Set CSS `text-align` legacy block alignment (`Auto`, `LegacyLeft`, `LegacyRight`, `LegacyCenter`).
pub fn LayoutStyle::with_text_align(
  self : LayoutStyle,
  text_align : TextAlign,
) -> LayoutStyle {
  { ..self, text_align, }
}

///|
/// Set CSS `contain` flags.
pub fn LayoutStyle::with_contain(
  self : LayoutStyle,
  contain : Contain,
) -> LayoutStyle {
  { ..self, contain, }
}

///|
/// Set `item_is_table` flag for CSS table intrinsic sizing / alignment rules.
pub fn LayoutStyle::with_item_is_table(
  self : LayoutStyle,
  item_is_table : Bool,
) -> LayoutStyle {
  { ..self, item_is_table, }
}

///|
/// Set `item_is_replaced` flag for replaced-element sizing rules.
pub fn LayoutStyle::with_item_is_replaced(
  self : LayoutStyle,
  item_is_replaced : Bool,
) -> LayoutStyle {
  { ..self, item_is_replaced, }
}

///|
/// Resolve a `Dimension` (`Length`, `Percent`, `Calc`) against an optional percentage `basis`.
pub fn resolve_dim_with_calc(
  dim : Dimension,
  basis : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> Double? {
  match dim {
    Length(v) => Some(v)
    Percent(p) =>
      match basis {
        Some(b) => Some(b * p)
        None => None
      }
    Calc(id) =>
      match (basis, calc) {
        (Some(b), Some(f)) => Some(f(id, b))
        (Some(_), None) => Some(0.0)
        (None, _) => None
      }
    Auto
    | Content
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => None
  }
}

///|
fn resolve_edge_dim(
  dim : Dimension,
  fallback : Double,
  cb_width : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> Double {
  match dim {
    Auto => fallback
    Length(v) => v
    Percent(p) =>
      match cb_width {
        Some(w) => w * p
        None => 0.0
      }
    Calc(id) =>
      match (cb_width, calc) {
        (Some(w), Some(f)) => f(id, w)
        _ => 0.0
      }
    _ => fallback
  }
}

///|
/// Resolve `style.padding` (and optional `padding_dim` `%`/`calc`) against containing block `cb_width`.
/// Zero-overhead fast path when `style.padding_dim` is `None`.
pub fn resolve_style_padding(
  style : LayoutStyle,
  cb_width : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> Edges {
  match style.padding_dim {
    None => style.padding
    Some(d) =>
      {
        top: resolve_edge_dim(d.top, style.padding.top, cb_width, calc),
        right: resolve_edge_dim(d.right, style.padding.right, cb_width, calc),
        bottom: resolve_edge_dim(d.bottom, style.padding.bottom, cb_width, calc),
        left: resolve_edge_dim(d.left, style.padding.left, cb_width, calc),
      }
  }
}

///|
/// Resolve `style.margin` (and optional `margin_dim` `%`/`calc`) against containing block `cb_width`.
/// Zero-overhead fast path when `style.margin_dim` is `None`.
pub fn resolve_style_margin(
  style : LayoutStyle,
  cb_width : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> Edges {
  match style.margin_dim {
    None => style.margin
    Some(d) =>
      {
        top: resolve_edge_dim(d.top, style.margin.top, cb_width, calc),
        right: resolve_edge_dim(d.right, style.margin.right, cb_width, calc),
        bottom: resolve_edge_dim(d.bottom, style.margin.bottom, cb_width, calc),
        left: resolve_edge_dim(d.left, style.margin.left, cb_width, calc),
      }
  }
}

///|
/// Resolve `style.border` (and optional `border_dim` `%`/`calc`) against containing block `cb_width`.
/// Zero-overhead fast path when `style.border_dim` is `None`.
pub fn resolve_style_border(
  style : LayoutStyle,
  cb_width : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> Edges {
  match style.border_dim {
    None => style.border
    Some(d) =>
      {
        top: resolve_edge_dim(d.top, style.border.top, cb_width, calc),
        right: resolve_edge_dim(d.right, style.border.right, cb_width, calc),
        bottom: resolve_edge_dim(d.bottom, style.border.bottom, cb_width, calc),
        left: resolve_edge_dim(d.left, style.border.left, cb_width, calc),
      }
  }
}

///|
/// Resolve `style.row_gap` (and optional `row_gap_dim` `%`/`calc`) against container height `cb_height`.
pub fn resolve_style_row_gap(
  style : LayoutStyle,
  cb_height : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> Double {
  match style.row_gap_dim {
    // A negative gap is not CSS `gap`; it carries Tailwind's `-space-y-*`
    // (negative sibling margins), so stacked items overlap by that amount.
    None => if style.row_gap != 0.0 { style.row_gap } else { style.gap }
    Some(dim) =>
      match resolve_dim_with_calc(dim, cb_height, calc) {
        Some(v) => if v > 0.0 { v } else { 0.0 }
        None => 0.0
      }
  }
}

///|
/// Resolve `style.column_gap` (and optional `column_gap_dim` `%`/`calc`) against container width `cb_width`.
pub fn resolve_style_column_gap(
  style : LayoutStyle,
  cb_width : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> Double {
  match style.column_gap_dim {
    // See `resolve_style_row_gap`: negative = `-space-x-*` overlap.
    None => if style.column_gap != 0.0 { style.column_gap } else { style.gap }
    Some(dim) =>
      match resolve_dim_with_calc(dim, cb_width, calc) {
        Some(v) => if v > 0.0 { v } else { 0.0 }
        None => 0.0
      }
  }
}

///|
/// Resolve `(left, right, top, bottom)` content-box inset (`padding + border + scrollbar_gutter`)
/// with percentage/calc edge resolution against `cb_width`.
#inline
pub fn resolve_content_box_inset(
  style : LayoutStyle,
  cb_width : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> (Double, Double, Double, Double) {
  let pad = resolve_style_padding(style, cb_width, calc)
  let bdr = resolve_style_border(style, cb_width, calc)
  let (gx, gy) = style_scrollbar_gutter(style)
  let left = pad.left +
    bdr.left +
    (if style.writing_direction.is_rtl() { gx } else { 0.0 })
  let right = pad.right +
    bdr.right +
    (if style.writing_direction.is_rtl() { 0.0 } else { gx })
  let top = pad.top + bdr.top
  let bottom = pad.bottom + bdr.bottom + gy
  (left, right, top, bottom)
}

///|
/// Resolve `(horizontal_pb, vertical_pb)` = `padding + border` sum per axis with `%`/`calc`.
#inline
pub fn resolve_padding_border_axes(
  style : LayoutStyle,
  cb_width : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> (Double, Double) {
  let pad = resolve_style_padding(style, cb_width, calc)
  let bdr = resolve_style_border(style, cb_width, calc)
  (pad.horizontal() + bdr.horizontal(), pad.vertical() + bdr.vertical())
}

///|
/// Resolve `box-sizing: content-box` adjustment `(add_w, add_h)` with `%`/`calc` padding/border.
#inline
pub fn resolve_box_sizing_adjustment(
  style : LayoutStyle,
  cb_width : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> (Double, Double) {
  match style.box_sizing {
    ContentBox => resolve_padding_border_axes(style, cb_width, calc)
    BorderBox => (0.0, 0.0)
  }
}
