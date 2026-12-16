/// - **Overlay**: builder-values — CSS Grid track definitions (`GridTrackSize`, `GridRepeatCount`), explicit/implicit track initialization (`repeat(auto-fill/auto-fit)`, `grid-auto-rows/columns`), and track sizing function predicates.

///|
/// Maximum explicit/implicit grid tracks per axis (CSS Grid overlarge-grid clamp).
const MAX_GRID_TRACKS : Int32 = 10000

///|
/// CSS Grid `repeat(...)` count mode (`Count(n)`, `AutoFill`, `AutoFit`).
#derive(Eq, Debug)
pub(all) enum GridRepeatCount {
  Count(Int32)
  AutoFill
  AutoFit
}

///|
/// Format `GridRepeatCount` using its debug representation.
pub impl Show for GridRepeatCount with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Grid track sizing function: plain `Dimension`, CSS `minmax(min, max)`, or `repeat(...)`.
#derive(Eq, Debug)
#unsafe_cycle_free
pub(all) enum GridTrackSize {
  /// Auto / Length / Percent / Fr / MinContent / MaxContent / FitContent track.
  Simple(Dimension)
  /// CSS `minmax(min, max)` track sizing function.
  MinMax(Dimension, Dimension)
  /// CSS `repeat(count | auto-fill | auto-fit, <track-list>)`.
  Repeat(GridRepeatCount, Array[GridTrackSize])
}

///|
/// `GridTrackSize::simple` layout helper.
pub fn GridTrackSize::simple(dim : Dimension) -> GridTrackSize {
  Simple(dim)
}

///|
/// `GridTrackSize::length` layout helper.
pub fn GridTrackSize::length(v : Double) -> GridTrackSize {
  Simple(Length(v))
}

///|
/// `GridTrackSize::percent` layout helper.
pub fn GridTrackSize::percent(v : Double) -> GridTrackSize {
  Simple(Percent(v))
}

///|
/// `GridTrackSize::fr` layout helper.
pub fn GridTrackSize::fr(v : Double) -> GridTrackSize {
  Simple(Fr(v))
}

///|
/// `GridTrackSize::auto` layout helper.
pub fn GridTrackSize::auto() -> GridTrackSize {
  Simple(Auto)
}

///|
/// Construct a `min-content` grid track sizing function.
pub fn GridTrackSize::min_content() -> GridTrackSize {
  Simple(MinContent)
}

///|
/// Construct a `max-content` grid track sizing function.
pub fn GridTrackSize::max_content() -> GridTrackSize {
  Simple(MaxContent)
}

///|
/// Construct a `fit-content(<length>)` grid track sizing function.
pub fn GridTrackSize::fit_content(v : Double) -> GridTrackSize {
  Simple(FitContent(v))
}

///|
/// Construct a `fit-content(<percentage>)` grid track sizing function.
pub fn GridTrackSize::fit_content_percent(p : Double) -> GridTrackSize {
  Simple(FitContentPercent(p))
}

///|
/// `GridTrackSize::minmax` layout helper.
pub fn GridTrackSize::minmax(min : Dimension, max : Dimension) -> GridTrackSize {
  MinMax(min, max)
}

///|
/// Construct a fixed-count `repeat(count, tracks)` track template component.
pub fn GridTrackSize::repeat_count(
  count : Int32,
  tracks : ArrayView[GridTrackSize],
) -> GridTrackSize {
  Repeat(Count(if count < 0 { 0 } else { count }), tracks.to_owned())
}

///|
/// Construct a `repeat(auto-fill, tracks)` track template component.
pub fn GridTrackSize::repeat_auto_fill(
  tracks : ArrayView[GridTrackSize],
) -> GridTrackSize {
  Repeat(AutoFill, tracks.to_owned())
}

///|
/// Construct a `repeat(auto-fit, tracks)` track template component.
pub fn GridTrackSize::repeat_auto_fit(
  tracks : ArrayView[GridTrackSize],
) -> GridTrackSize {
  Repeat(AutoFit, tracks.to_owned())
}

///|
/// Map a plain Dimension template entry into a track sizing function.
pub fn GridTrackSize::from_dimension(dim : Dimension) -> GridTrackSize {
  Simple(dim)
}

///|
/// Map Dimension template arrays (LayoutStyle setters) → track sizes.
pub fn grid_tracks_from_dimensions(
  dims : ArrayView[Dimension],
) -> Array[GridTrackSize] {
  let out : Array[GridTrackSize] = []
  for d in dims {
    out.push(Simple(d))
  }
  out
}

///|
/// Resolve a style Dimension against an optional parent axis size.
pub fn grid_resolve_dimension(dim : Dimension, parent : Double?) -> Double? {
  flex_resolve_dimension(dim, parent)
}

///|
/// Clamp `size` into [min, max] when present.
pub fn grid_clamp_size(size : Double?, min : Double?, max : Double?) -> Double? {
  flex_clamp_size(size, min, max)
}

///|
/// Edges sum on both axes → (horizontal, vertical) padding/border contribution.
pub fn grid_edges_sum_axes(e : Edges) -> (Double, Double) {
  flex_edges_sum_axes(e)
}

///|
/// Parent available axis → optional definite px.
pub fn grid_available_definite(space : AvailableSpace) -> Double? {
  flex_available_definite(space)
}

///|
/// Style-based preferred outer size for a grid container.
pub fn grid_styled_known_size(
  style : LayoutStyle,
  parent_w : Double?,
  parent_h : Double?,
) -> (Double?, Double?) {
  style_sized_axes(style, parent_w, parent_h)
}

///|
/// taffy `outer_node_size`: known_dimensions.or(preferred).clamp(min,max).max(pad).
pub fn grid_outer_node_size(
  known_w : Double?,
  known_h : Double?,
  styled_w : Double?,
  styled_h : Double?,
  pad_w : Double,
  pad_h : Double,
) -> (Double?, Double?) {
  let raw_w = match known_w {
    Some(_) => known_w
    None => styled_w
  }
  let raw_h = match known_h {
    Some(_) => known_h
    None => styled_h
  }
  let width = match raw_w {
    Some(v) => Some(if v < pad_w { pad_w } else { v })
    None => None
  }
  let height = match raw_h {
    Some(v) => Some(if v < pad_h { pad_h } else { v })
    None => None
  }
  (width, height)
}

///|
/// Clamp resolved grid track sizes against `minmax(min, max)` bounds and return a new array.
pub fn grid_clamp_track_sizes(
  tracks : ArrayView[GridTrackSize],
  sizes : ArrayView[Double],
  basis : Double?,
) -> Array[Double] {
  let out = sizes.to_owned()
  let n = tracks.length()
  let mut i = 0
  while i < n && i < out.length() {
    match tracks[i] {
      MinMax(min_d, max_d) => {
        let basis_opt = OptF64::from_opt(basis)
        let min_px = grid_dim_definite_opt(min_d, basis_opt).unwrap_or(0.0)
        if out[i] < min_px {
          out[i] = min_px
        }
        match max_d {
          Fr(_) => ()
          _ => {
            let max_opt = grid_dim_definite_opt(max_d, basis_opt)
            if max_opt.is_some() {
              let m = max_opt.0
              let hi = if m < min_px { min_px } else { m }
              if out[i] > hi {
                out[i] = hi
              }
            }
          }
        }
      }
      Simple(_) | Repeat(_, _) => ()
    }
    i = i + 1
  }
  out
}

///|
/// Counts of negative-implicit, explicit, and positive-implicit grid tracks along one axis.
#unsafe_cycle_free
priv struct GridTrackCounts {
  mut negative_implicit : Int32
  mut explicit : Int32
  mut positive_implicit : Int32
}

///|
fn GridTrackCounts::len(self : GridTrackCounts) -> Int32 {
  @TaffyKernel.grid_track_total(
    self.negative_implicit,
    self.explicit,
    self.positive_implicit,
  )
}

///|
fn GridTrackCounts::implicit_start_line(self : GridTrackCounts) -> Int32 {
  -self.negative_implicit
}

///|
fn GridTrackCounts::implicit_end_line(self : GridTrackCounts) -> Int32 {
  self.explicit + self.positive_implicit
}

///|
/// Convert an OriginZero grid line into an index into the interleaved `[Gutter, Track, ...]` array.
fn GridTrackCounts::oz_line_to_vec_index(
  self : GridTrackCounts,
  oz : Int32,
) -> Int32 {
  let shifted = oz + self.negative_implicit
  let clamped = if shifted < 0 {
    0
  } else if shifted > self.len() {
    self.len()
  } else {
    shifted
  }
  clamped * 2
}

///|
priv enum GridTrackKind {
  Track
  Gutter
}

///|
/// Internal grid track or gutter used by the §11.4-11.8 CSS Grid Track Sizing Algorithm.
#unsafe_cycle_free
priv struct GridTrack {
  mut kind : GridTrackKind
  mut is_collapsed : Bool
  mut min_fn : Dimension
  mut max_fn : Dimension
  mut offset : Double
  mut base_size : Double
  mut growth_limit : Double
  mut content_alignment_adjustment : Double
  mut item_incurred_increase : Double
  mut base_size_planned_increase : Double
  mut growth_limit_planned_increase : Double
  mut infinitely_growable : Bool
  mut fit_content_limit : Double
}

///|
const GRID_INF : Double = 1.0e308

///|
fn grid_is_inf(v : Double) -> Bool {
  v >= 1.0e300
}

///|
fn GridTrack::new(min_fn : Dimension, max_fn : Dimension) -> GridTrack {
  {
    kind: Track,
    is_collapsed: false,
    min_fn,
    max_fn,
    offset: 0.0,
    base_size: 0.0,
    growth_limit: 0.0,
    content_alignment_adjustment: 0.0,
    item_incurred_increase: 0.0,
    base_size_planned_increase: 0.0,
    growth_limit_planned_increase: 0.0,
    infinitely_growable: false,
    fit_content_limit: GRID_INF,
  }
}

///|
fn GridTrack::blank() -> GridTrack {
  GridTrack::new(Auto, Auto)
}

///|
#inline
fn GridTrack::reset_track(
  self : GridTrack,
  min_fn : Dimension,
  max_fn : Dimension,
) -> Unit {
  self.kind = Track
  self.is_collapsed = false
  self.min_fn = min_fn
  self.max_fn = max_fn
  self.offset = 0.0
  self.base_size = 0.0
  self.growth_limit = 0.0
  self.content_alignment_adjustment = 0.0
  self.item_incurred_increase = 0.0
  self.base_size_planned_increase = 0.0
  self.growth_limit_planned_increase = 0.0
  self.infinitely_growable = false
  self.fit_content_limit = GRID_INF
}

///|
#inline
fn GridTrack::reset_gutter(self : GridTrack, dim : Dimension) -> Unit {
  self.kind = Gutter
  self.is_collapsed = false
  self.min_fn = dim
  self.max_fn = dim
  self.offset = 0.0
  self.base_size = 0.0
  self.growth_limit = 0.0
  self.content_alignment_adjustment = 0.0
  self.item_incurred_increase = 0.0
  self.base_size_planned_increase = 0.0
  self.growth_limit_planned_increase = 0.0
  self.infinitely_growable = false
  self.fit_content_limit = GRID_INF
}

///|
fn GridTrack::collapse(self : GridTrack) -> Unit {
  self.is_collapsed = true
  self.min_fn = Length(0.0)
  self.max_fn = Length(0.0)
  self.fit_content_limit = GRID_INF
}

///|
/// Decompose a single non-Repeat `GridTrackSize` into `(min_fn, max_fn)` per CSS Grid §7.2.
fn grid_track_min_max_fns(ts : GridTrackSize) -> (Dimension, Dimension) {
  match ts {
    Simple(Fr(f)) => (Auto, Fr(f))
    Simple(FitContent(px)) => (Auto, FitContent(px))
    Simple(FitContentPercent(p)) => (Auto, FitContentPercent(p))
    Simple(FitContentKeyword) => (Auto, Auto)
    Simple(d) => (d, d)
    MinMax(lo, hi) => {
      // Fr is invalid as a minmax min bound -> behaves as auto per CSS Grid §7.2.1.
      let min_d : Dimension = match lo {
        Fr(_) | FitContent(_) | FitContentPercent(_) | FitContentKeyword => Auto
        other => other
      }
      (min_d, hi)
    }
    Repeat(_, _) => (Auto, Auto)
  }
}

///|
fn grid_dim_definite_opt(dim : Dimension, basis : OptF64) -> OptF64 {
  match dim {
    Length(v) => OptF64::some(if v < 0.0 { 0.0 } else { v })
    Percent(p) =>
      if basis.is_some() {
        let v = p * basis.0
        OptF64::some(if v < 0.0 { 0.0 } else { v })
      } else {
        OptF64::none()
      }
    Calc(id) =>
      if basis.is_some() {
        match active_calc_resolver.val {
          Some(f) => {
            let v = f(id, basis.0)
            OptF64::some(if v < 0.0 { 0.0 } else { v })
          }
          None => OptF64::some(0.0)
        }
      } else {
        OptF64::none()
      }
    Auto
    | Content
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => OptF64::none()
  }
}

///|
fn grid_dim_behaves_as_auto_opt(dim : Dimension, basis : OptF64) -> Bool {
  match dim {
    Auto | Stretch | FitContentKeyword => true
    Percent(_) | Calc(_) => basis.is_none()
    _ => false
  }
}

///|
fn grid_dim_is_intrinsic(dim : Dimension) -> Bool {
  match dim {
    Auto
    | Content
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => true
    Length(_) | Percent(_) | Fr(_) | Calc(_) => false
  }
}

///|
fn grid_dim_is_max_content_alike(dim : Dimension) -> Bool {
  match dim {
    Auto
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword => true
    _ => false
  }
}

///|
fn grid_dim_is_max_or_fit_content(dim : Dimension) -> Bool {
  match dim {
    MaxContent | FitContent(_) | FitContentPercent(_) => true
    _ => false
  }
}

///|
fn grid_dim_is_fr(dim : Dimension) -> Bool {
  match dim {
    Fr(_) => true
    _ => false
  }
}

///|
fn grid_dim_fr_value(dim : Dimension) -> Double {
  match dim {
    Fr(v) => if v < 0.0 { 0.0 } else { v }
    _ => 0.0
  }
}

///|
fn grid_dim_is_auto(dim : Dimension) -> Bool {
  match dim {
    Auto | Stretch | FitContentKeyword => true
    _ => false
  }
}

///|
fn grid_dim_is_min_content(dim : Dimension) -> Bool {
  match dim {
    MinContent => true
    _ => false
  }
}

///|
fn grid_dim_is_max_content(dim : Dimension) -> Bool {
  match dim {
    MaxContent => true
    _ => false
  }
}

///|
fn grid_dim_is_fit_content(dim : Dimension) -> Bool {
  match dim {
    FitContent(_) | FitContentPercent(_) => true
    _ => false
  }
}

///|
fn grid_dim_uses_percentage(dim : Dimension) -> Bool {
  match dim {
    Percent(_) | FitContentPercent(_) | Calc(_) => true
    _ => false
  }
}

///|
fn grid_dim_fit_content_limit_opt(dim : Dimension, basis : OptF64) -> Double {
  match dim {
    FitContent(px) => if px < 0.0 { 0.0 } else { px }
    FitContentPercent(p) =>
      if basis.is_some() {
        let v = p * basis.0
        if v < 0.0 {
          0.0
        } else {
          v
        }
      } else {
        GRID_INF
      }
    _ => GRID_INF
  }
}

///|
fn grid_dim_definite_limit_opt(dim : Dimension, basis : OptF64) -> OptF64 {
  match dim {
    Length(v) => OptF64::some(if v < 0.0 { 0.0 } else { v })
    Percent(p) =>
      if basis.is_some() {
        let v = p * basis.0
        OptF64::some(if v < 0.0 { 0.0 } else { v })
      } else {
        OptF64::none()
      }
    Calc(id) =>
      if basis.is_some() {
        match active_calc_resolver.val {
          Some(f) => {
            let v = f(id, basis.0)
            OptF64::some(if v < 0.0 { 0.0 } else { v })
          }
          None => OptF64::some(0.0)
        }
      } else {
        OptF64::none()
      }
    FitContent(px) => OptF64::some(if px < 0.0 { 0.0 } else { px })
    FitContentPercent(p) =>
      if basis.is_some() {
        let v = p * basis.0
        OptF64::some(if v < 0.0 { 0.0 } else { v })
      } else {
        OptF64::none()
      }
    _ => OptF64::none()
  }
}

///|
fn GridTrack::is_flexible(self : GridTrack) -> Bool {
  grid_dim_is_fr(self.max_fn)
}

///|
fn GridTrack::flex_factor(self : GridTrack) -> Double {
  grid_dim_fr_value(self.max_fn)
}

///|
fn GridTrack::uses_percentage(self : GridTrack) -> Bool {
  grid_dim_uses_percentage(self.min_fn) || grid_dim_uses_percentage(self.max_fn)
}

///|
fn GridTrack::has_intrinsic_sizing(self : GridTrack) -> Bool {
  grid_dim_is_intrinsic(self.min_fn) || grid_dim_is_intrinsic(self.max_fn)
}

///|
fn GridTrack::resolve_fit_content_limit_opt(
  self : GridTrack,
  basis : OptF64,
) -> Unit {
  self.fit_content_limit = grid_dim_fit_content_limit_opt(self.max_fn, basis)
}

///|
fn GridTrack::fit_content_limited_growth_limit(self : GridTrack) -> Double {
  if self.fit_content_limit < self.growth_limit {
    self.fit_content_limit
  } else {
    self.growth_limit
  }
}
