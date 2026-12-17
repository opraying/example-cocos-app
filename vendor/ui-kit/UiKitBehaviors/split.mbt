///|
/// Headless recursive `SplitNode` tree layout solver, clamping, and collapse-snap helpers.

///|
pub const SPLIT_DIVIDER_PX : Double = 5.0

///|
#derive(Eq, Debug)
pub(all) enum SplitAxis {
  Horizontal
  Vertical
}

///|
#derive(Eq, Debug)
pub(all) enum SplitSize {
  Px(Double)
  Pct(Double)
  Flex(Double)
}

///|
pub(all) enum SplitNode {
  Leaf(
    id~ : String,
    min_size~ : Double,
    max_size~ : Double,
    collapsible~ : Bool,
  )
  Group(
    axis~ : SplitAxis,
    sizes~ : Array[SplitSize],
    children~ : Array[SplitNode],
  )
}

///|
pub fn SplitNode::leaf(
  id : String,
  min_size~ : Double = 40.0,
  max_size~ : Double = 10000.0,
  collapsible~ : Bool = false,
) -> SplitNode {
  Leaf(id~, min_size~, max_size~, collapsible~)
}

///|
pub fn SplitNode::group(
  axis : SplitAxis,
  sizes : Array[SplitSize],
  children : Array[SplitNode],
) -> SplitNode {
  Group(axis~, sizes~, children~)
}

///|
#derive(Eq, Debug)
pub(all) struct SplitRect {
  id : String
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
#derive(Eq, Debug)
pub(all) struct SplitDivider {
  axis : SplitAxis
  x : Double
  y : Double
  w : Double
  h : Double
  group_path : Array[Int32]
  index : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct SplitSolution {
  panes : Array[SplitRect]
  dividers : Array[SplitDivider]
}

///|
pub fn clamp_split_px(
  size : Double,
  min_size : Double,
  max_size : Double,
  parent_extent : Double,
  divider_px~ : Double = SPLIT_DIVIDER_PX,
) -> Double {
  let lo0 = min_size.max(0.0)
  let hi0 = max_size.max(lo0)
  if parent_extent <= 0.0 {
    return size.max(lo0).min(hi0)
  }
  let avail = (parent_extent - divider_px).max(0.0)
  let hi = hi0.min(avail)
  let lo = lo0.min(hi)
  size.max(lo).min(hi)
}

///|
pub fn collapse_threshold_px(
  min_size : Double,
  threshold~ : Double? = None,
) -> Double {
  match threshold {
    Some(t) if t >= 0.0 => t
    _ => (min_size / 2.0).floor().max(24.0)
  }
}

///|
pub fn should_snap_collapse(
  size_px : Double,
  collapsible : Bool,
  threshold : Double,
) -> Bool {
  collapsible && size_px < threshold
}

///|
fn node_bounds(node : SplitNode) -> (Double, Double) {
  match node {
    Leaf(min_size~, max_size~, ..) => (min_size.max(0.0), max_size.max(0.0))
    Group(..) => (40.0, 100000.0)
  }
}

///|
fn resolve_group_sizes(
  sizes : Array[SplitSize],
  children : Array[SplitNode],
  avail : Double,
) -> Array[Double] {
  let n = children.length()
  let out = Array::make(n, 0.0)
  if n == 0 {
    return out
  }
  let mut fixed_used = 0.0
  let mut flex_total = 0.0
  for i in 0..<n {
    let sz = if i < sizes.length() { sizes[i] } else { Flex(1.0) }
    let (lo, hi) = node_bounds(children[i])
    match sz {
      Px(px) => {
        let clamped = px.max(lo).min(hi.max(lo))
        out[i] = clamped
        fixed_used += clamped
      }
      Pct(pct) => {
        let px = (pct.max(0.0) / 100.0 * avail).max(lo).min(hi.max(lo))
        out[i] = px
        fixed_used += px
      }
      Flex(w) => flex_total += w.max(0.0)
    }
  }
  let rem = (avail - fixed_used).max(0.0)
  if flex_total > 0.0 {
    for i in 0..<n {
      let sz = if i < sizes.length() { sizes[i] } else { Flex(1.0) }
      match sz {
        Flex(w) => {
          let share = rem * (w.max(0.0) / flex_total)
          let (lo, hi) = node_bounds(children[i])
          out[i] = share.max(lo.min(rem)).min(hi.max(lo))
        }
        _ => ()
      }
    }
  }
  let sum = out.fold(init=0.0, fn(acc, v) { acc + v })
  if sum > avail && sum > 0.0 {
    let scale = avail / sum
    for i in 0..<n {
      out[i] = out[i] * scale
    }
  }
  out
}

///|
pub fn solve_split_tree(
  root : SplitNode,
  x~ : Double,
  y~ : Double,
  w~ : Double,
  h~ : Double,
  divider_px~ : Double = SPLIT_DIVIDER_PX,
) -> SplitSolution {
  let panes : Array[SplitRect] = []
  let dividers : Array[SplitDivider] = []
  fn walk(
    node : SplitNode,
    nx : Double,
    ny : Double,
    nw : Double,
    nh : Double,
    path : Array[Int32],
  ) -> Unit {
    match node {
      Leaf(id~, ..) =>
        panes.push({ id, x: nx, y: ny, w: nw.max(0.0), h: nh.max(0.0), })
      Group(axis~, sizes~, children~) => {
        let n = children.length()
        if n == 0 {
          return
        }
        let div_total = (n - 1).max(0).to_double() * divider_px
        let total_axis = match axis {
          Horizontal => (nw - div_total).max(0.0)
          Vertical => (nh - div_total).max(0.0)
        }
        let spans = resolve_group_sizes(sizes, children, total_axis)
        let mut cursor = match axis {
          Horizontal => nx
          Vertical => ny
        }
        for i in 0..<n {
          let span = spans[i]
          let child_path = path.copy()
          child_path.push(i)
          match axis {
            Horizontal => walk(children[i], cursor, ny, span, nh, child_path)
            Vertical => walk(children[i], nx, cursor, nw, span, child_path)
          }
          cursor += span
          if i + 1 < n {
            match axis {
              Horizontal =>
                dividers.push({
                  axis,
                  x: cursor,
                  y: ny,
                  w: divider_px,
                  h: nh.max(0.0),
                  group_path: path.copy(),
                  index: i,
                })
              Vertical =>
                dividers.push({
                  axis,
                  x: nx,
                  y: cursor,
                  w: nw.max(0.0),
                  h: divider_px,
                  group_path: path.copy(),
                  index: i,
                })
            }
            cursor += divider_px
          }
        }
      }
    }
  }
  walk(root, x, y, w, h, [])
  { panes, dividers, }
}

///|
/// Adjust sizes on either side of `divider_index` inside a root `Group` by `delta_px`.
pub fn resize_split_group(
  sizes : Array[SplitSize],
  children : Array[SplitNode],
  divider_index : Int32,
  delta_px : Double,
  total_extent : Double,
  divider_px~ : Double = SPLIT_DIVIDER_PX,
) -> Array[SplitSize] {
  let n = children.length()
  if divider_index < 0 || divider_index + 1 >= n {
    return sizes.copy()
  }
  let div_total = (n - 1).max(0).to_double() * divider_px
  let avail = (total_extent - div_total).max(0.0)
  let px_sizes = resolve_group_sizes(sizes, children, avail)
  let (lo_a, hi_a) = node_bounds(children[divider_index])
  let (lo_b, hi_b) = node_bounds(children[divider_index + 1])
  let pair_total = px_sizes[divider_index] + px_sizes[divider_index + 1]
  let mut next_a = clamp_split_px(
    px_sizes[divider_index] + delta_px,
    lo_a,
    hi_a,
    pair_total,
    divider_px=0.0,
  )
  let mut next_b = pair_total - next_a
  if next_b < lo_b.min(pair_total) {
    next_b = lo_b.min(pair_total)
    next_a = pair_total - next_b
  }
  if next_b > hi_b {
    next_b = hi_b
    next_a = pair_total - next_b
  }
  px_sizes[divider_index] = next_a
  px_sizes[divider_index + 1] = next_b
  let out : Array[SplitSize] = []
  for i in 0..<n {
    let orig = if i < sizes.length() { sizes[i] } else { Flex(1.0) }
    match orig {
      Pct(_) if avail > 0.0 => out.push(Pct(px_sizes[i] / avail * 100.0))
      Px(_) => out.push(Px(px_sizes[i]))
      _ =>
        if i == divider_index || i == divider_index + 1 {
          out.push(Px(px_sizes[i]))
        } else {
          out.push(orig)
        }
    }
  }
  out
}
