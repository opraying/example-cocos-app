/// - **Overlay**: builder-values — Simplified `FlexStyle` facade (`FlexDirection`, `FlexAlign`, `FlexJustify`) for lightweight flex trees.

///|
/// Main-axis direction for the MVP flex measure.
///
/// **Divergence:** host-layout default for an unstyled view is **column** (RN-like);
/// CSS/`display:flex` and Tailwind `flex` default to **row**. This façade
/// defaults to **Row** because the leaf's first job is flex-row → MountBatch.
#derive(Eq, Debug)
pub(all) enum FlexDirection {
  Row
  Column
  RowReverse
  ColumnReverse
}

///|
/// `FlexDirection::is_row` layout helper.
pub fn FlexDirection::is_row(self : FlexDirection) -> Bool {
  match self {
    Row | RowReverse => true
    Column | ColumnReverse => false
  }
}

///|
/// Return whether the main axis runs in reverse order (`row-reverse` or `column-reverse`).
pub fn FlexDirection::is_reverse(self : FlexDirection) -> Bool {
  match self {
    RowReverse | ColumnReverse => true
    Row | Column => false
  }
}

///|
/// Layout style for one flex node. Only the fields the MVP measure reads.
///
/// Missing vs layout-engine **taffy 0.15** / host-layout (tracked in checklist): wrap, grid,
/// absolute/fixed/sticky, percentages, aspect-ratio, align-content,
/// baseline, margin auto, out-of-flow hoist, real font measure.

///|
/// Cross-axis alignment for MVP flex measure (`align-items`).
/// Mirrors TOKEN_PROPS / tip AlignItems codes used by Memory PROP 19.
#derive(Eq, Debug)
pub(all) enum FlexAlign {
  Stretch
  Start
  Center
  End
}

///|
/// Main-axis distribution for MVP flex measure (`justify-content`).
/// Mirrors TOKEN_PROPS codes used by Memory PROP 18 (0 start / 1 center /
/// 2 end / 3 space-between). LayoutStyle.justify_content still deferred.
#derive(Eq, Debug)
pub(all) enum FlexJustify {
  Start
  Center
  End
  SpaceBetween
}

///|
#derive(Debug)
pub(all) struct FlexStyle {
  direction : FlexDirection
  gap : Double
  padding : Edges
  /// Outer margin (points). `margin: auto` not supported.
  margin : Edges
  /// Definite width in points; `None` → content / stretch / grow.
  width : Double?
  /// Definite height in points; `None` → content / stretch / grow.
  height : Double?
  /// Minimum width (points); `None` = no floor.
  min_width : Double?
  /// Maximum width (points); `None` = no cap.
  max_width : Double?
  /// Minimum height (points); `None` = no floor.
  min_height : Double?
  /// Maximum height (points); `None` = no cap.
  max_height : Double?
  /// Share of free main-axis space (CSS `flex-grow`). Default 0.
  flex_grow : Double
  /// Main-axis shrink factor. Default **0** (host-layout / RN), not CSS/taffy **1**.
  flex_shrink : Double
  /// Cross-axis align-items. Default Stretch (pre-PROP-19 behavior).
  align_items : FlexAlign
  /// Main-axis justify-content. Default Start (pre-PROP-18 behavior).
  justify_content : FlexJustify
}

///|
fn style_of(
  direction : FlexDirection,
  gap : Double,
  padding : Edges,
  margin : Edges,
  width : Double?,
  height : Double?,
  min_width : Double?,
  max_width : Double?,
  min_height : Double?,
  max_height : Double?,
  flex_grow : Double,
  flex_shrink : Double,
  align_items : FlexAlign,
  justify_content : FlexJustify,
) -> FlexStyle {
  {
    direction,
    gap,
    padding,
    margin,
    width,
    height,
    min_width,
    max_width,
    min_height,
    max_height,
    flex_grow,
    flex_shrink,
    align_items,
    justify_content,
  }
}

///|
fn FlexStyle::clone_with(
  self : FlexStyle,
  gap : Double,
  padding : Edges,
  margin : Edges,
  width : Double?,
  height : Double?,
  min_width : Double?,
  max_width : Double?,
  min_height : Double?,
  max_height : Double?,
  flex_grow : Double,
  flex_shrink : Double,
) -> FlexStyle {
  style_of(
    self.direction,
    gap,
    padding,
    margin,
    width,
    height,
    min_width,
    max_width,
    min_height,
    max_height,
    flex_grow,
    flex_shrink,
    self.align_items,
    self.justify_content,
  )
}

///|
/// `FlexStyle::row` layout helper.
pub fn FlexStyle::row() -> FlexStyle {
  style_of(
    Row,
    0.0,
    Edges::zero(),
    Edges::zero(),
    None,
    None,
    None,
    None,
    None,
    None,
    0.0,
    0.0,
    FlexAlign::Stretch,
    FlexJustify::Start,
  )
}

///|
/// `FlexStyle::column` layout helper.
pub fn FlexStyle::column() -> FlexStyle {
  style_of(
    Column,
    0.0,
    Edges::zero(),
    Edges::zero(),
    None,
    None,
    None,
    None,
    None,
    None,
    0.0,
    0.0,
    FlexAlign::Stretch,
    FlexJustify::Start,
  )
}

///|
/// `FlexStyle::with_gap` layout helper.
pub fn FlexStyle::with_gap(self : FlexStyle, gap : Double) -> FlexStyle {
  self.clone_with(
    gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_padding` layout helper.
pub fn FlexStyle::with_padding(self : FlexStyle, padding : Edges) -> FlexStyle {
  self.clone_with(
    self.gap,
    padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_margin` layout helper.
pub fn FlexStyle::with_margin(self : FlexStyle, margin : Edges) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_size` layout helper.
pub fn FlexStyle::with_size(
  self : FlexStyle,
  width~ : Double,
  height~ : Double,
) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    Some(width),
    Some(height),
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_width` layout helper.
pub fn FlexStyle::with_width(self : FlexStyle, width : Double) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    Some(width),
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_height` layout helper.
pub fn FlexStyle::with_height(self : FlexStyle, height : Double) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    self.width,
    Some(height),
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_min_width` layout helper.
pub fn FlexStyle::with_min_width(
  self : FlexStyle,
  min_width : Double,
) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    Some(min_width),
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_max_width` layout helper.
pub fn FlexStyle::with_max_width(
  self : FlexStyle,
  max_width : Double,
) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    Some(max_width),
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_min_height` layout helper.
pub fn FlexStyle::with_min_height(
  self : FlexStyle,
  min_height : Double,
) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    Some(min_height),
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_max_height` layout helper.
pub fn FlexStyle::with_max_height(
  self : FlexStyle,
  max_height : Double,
) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    Some(max_height),
    self.flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_grow` layout helper.
pub fn FlexStyle::with_grow(self : FlexStyle, flex_grow : Double) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    flex_grow,
    self.flex_shrink,
  )
}

///|
/// `FlexStyle::with_shrink` layout helper.
pub fn FlexStyle::with_shrink(
  self : FlexStyle,
  flex_shrink : Double,
) -> FlexStyle {
  self.clone_with(
    self.gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    flex_shrink,
  )
}

///|
/// `FlexStyle::with_align_items` layout helper.
pub fn FlexStyle::with_align_items(
  self : FlexStyle,
  align_items : FlexAlign,
) -> FlexStyle {
  style_of(
    self.direction,
    self.gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
    align_items,
    self.justify_content,
  )
}

///|
/// `FlexStyle::with_justify_content` layout helper.
pub fn FlexStyle::with_justify_content(
  self : FlexStyle,
  justify_content : FlexJustify,
) -> FlexStyle {
  style_of(
    self.direction,
    self.gap,
    self.padding,
    self.margin,
    self.width,
    self.height,
    self.min_width,
    self.max_width,
    self.min_height,
    self.max_height,
    self.flex_grow,
    self.flex_shrink,
    self.align_items,
    justify_content,
  )
}
