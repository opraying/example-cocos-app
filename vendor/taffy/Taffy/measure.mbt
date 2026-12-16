/// - **Overlay**: c-procedural — Single-pass flex facade layout solver (`Available`, `measure`, `measure_with`).

///|
/// Available space for a root measure (definite border-box size).
#valtype
#derive(Eq, Debug)
pub(all) struct Available {
  width : Double
  height : Double
}

///|
/// `Available::new` layout helper.
pub fn Available::new(width~ : Double, height~ : Double) -> Available {
  { width, height, }
}

///|
/// L5 spike: host-supplied intrinsic measure for leaves without definite
/// main size and `flex_grow == 0`. Callback shape:
/// `(FlexNode, max_width, max_height) -> (width, height)`.
/// No Hermes / FFI inside layout.
fn max0(v : Double) -> Double {
  if v > 0.0 {
    v
  } else {
    0.0
  }
}

///|
fn clamp_dim(v : Double, min_v : Double?, max_v : Double?) -> Double {
  let lo = match min_v {
    Some(m) => if v < m { m } else { v }
    None => v
  }
  match max_v {
    Some(m) => if lo > m { m } else { lo }
    None => lo
  }
}

///|
fn clamp_main(child : FlexNode, row : Bool, size : Double) -> Double {
  if row {
    clamp_dim(size, child.style.min_width, child.style.max_width)
  } else {
    clamp_dim(size, child.style.min_height, child.style.max_height)
  }
}

///|
fn clamp_cross(child : FlexNode, row : Bool, size : Double) -> Double {
  if row {
    clamp_dim(size, child.style.min_height, child.style.max_height)
  } else {
    clamp_dim(size, child.style.min_width, child.style.max_width)
  }
}

///|
fn child_main_definite(child : FlexNode, row : Bool) -> Double? {
  if row {
    child.style.width
  } else {
    child.style.height
  }
}

///|
fn child_cross_definite(child : FlexNode, row : Bool) -> Double? {
  if row {
    child.style.height
  } else {
    child.style.width
  }
}

///|
/// In-place flex measure (row or column). Writes absolute `frame` on every
/// node under `root`. No wrap, grid, absolute, or percentages.
///
/// Free main space is shared by `flex_grow` after base sizes + gaps.
/// Cross axis: definite size, else stretch to the content box.
/// When main axis overflows (`free < 0`), definite children with
/// `flex_shrink > 0` share the deficit proportional to
/// `flex_shrink * base_main` (CSS flex). host-layout default shrink is **0**.
///
/// Optional `measurer` (L5): leaves with no definite main size and
/// `flex_grow == 0` get an intrinsic base from the callback.
pub fn measure(root : FlexNode, available : Available) -> Unit {
  measure_with(root, available, None)
}

///|
/// `measure_with` layout helper.
pub fn measure_with(
  root : FlexNode,
  available : Available,
  measurer : ((FlexNode, Double, Double) -> (Double, Double))?,
) -> Unit {
  let width = match root.style.width {
    Some(w) => w
    None => available.width
  }
  let height = match root.style.height {
    Some(h) => h
    None => available.height
  }
  root.frame = Rect::new(x=0.0, y=0.0, w=width, h=height)
  measure_children(root, measurer)
}

///|
fn intrinsic_main(
  child : FlexNode,
  row : Bool,
  max_main : Double,
  max_cross : Double,
  measurer : ((FlexNode, Double, Double) -> (Double, Double))?,
) -> Double? {
  match measurer {
    None => None
    Some(m) => {
      let max_w = if row { max_main } else { max_cross }
      let max_h = if row { max_cross } else { max_main }
      let (w, h) = m(child, max_w, max_h)
      Some(if row { w } else { h })
    }
  }
}

///|
fn intrinsic_cross(
  child : FlexNode,
  row : Bool,
  max_main : Double,
  max_cross : Double,
  measurer : ((FlexNode, Double, Double) -> (Double, Double))?,
) -> Double? {
  match measurer {
    None => None
    Some(m) => {
      let max_w = if row { max_main } else { max_cross }
      let max_h = if row { max_cross } else { max_main }
      let (w, h) = m(child, max_w, max_h)
      Some(if row { h } else { w })
    }
  }
}

///|
fn child_main_base(
  child : FlexNode,
  row : Bool,
  max_main : Double,
  max_cross : Double,
  measurer : ((FlexNode, Double, Double) -> (Double, Double))?,
) -> Double? {
  match child_main_definite(child, row) {
    Some(m) => Some(m)
    None =>
      if max0(child.style.flex_grow) > 0.0 {
        None
      } else {
        intrinsic_main(child, row, max_main, max_cross, measurer)
      }
  }
}

///|
fn measure_children(
  parent : FlexNode,
  measurer : ((FlexNode, Double, Double) -> (Double, Double))?,
) -> Unit {
  let row = parent.style.direction.is_row()
  let pad = parent.style.padding
  let content_x = parent.frame.x + pad.left
  let content_y = parent.frame.y + pad.top
  let content_w = max0(parent.frame.w - pad.horizontal())
  let content_h = max0(parent.frame.h - pad.vertical())
  let n = parent.children.length()
  if n == 0 {
    return
  }

  let gap = parent.style.gap
  let gap_total = if n > 1 { gap * (n - 1).to_double() } else { 0.0 }
  let main_content = if row { content_w } else { content_h }
  let cross_content = if row { content_h } else { content_w }

  fn margin_main(child : FlexNode) -> Double {
    let m = child.style.margin
    if row {
      m.horizontal()
    } else {
      m.vertical()
    }
  }

  fn margin_main_start(child : FlexNode) -> Double {
    let m = child.style.margin
    if row {
      m.left
    } else {
      m.top
    }
  }

  fn margin_cross_start(child : FlexNode) -> Double {
    let m = child.style.margin
    if row {
      m.top
    } else {
      m.left
    }
  }

  fn margin_cross(child : FlexNode) -> Double {
    let m = child.style.margin
    if row {
      m.vertical()
    } else {
      m.horizontal()
    }
  }

  let mut base_sum = 0.0
  let mut grow_sum = 0.0
  let mut shrink_weight_sum = 0.0
  let bases : Array[Double] = Array(capacity=n)
  for child in parent.children {
    let base = child_main_base(
      child, row, main_content, cross_content, measurer,
    )
    match base {
      Some(m) => {
        bases.push(m)
        base_sum = base_sum + m + margin_main(child)
        let sh = max0(child.style.flex_shrink)
        if sh > 0.0 {
          shrink_weight_sum = shrink_weight_sum + sh * m
        }
      }
      None => {
        bases.push(0.0 / 0.0)
        base_sum = base_sum + margin_main(child)
        grow_sum = grow_sum + max0(child.style.flex_grow)
      }
    }
  }

  let free = main_content - base_sum - gap_total

  // Phase 1: tentative main sizes, clamp to min/max.
  let mains : Array[Double] = Array(capacity=n)
  let mut i = 0
  while i < n {
    let child = parent.children[i]
    let b_m = bases[i]
    let main_raw = if !b_m.is_nan() {
      if free < 0.0 && shrink_weight_sum > 0.0 {
        let sh = max0(child.style.flex_shrink)
        if sh > 0.0 {
          let weight = sh * b_m
          let deficit = -free * (weight / shrink_weight_sum)
          max0(b_m - deficit)
        } else {
          b_m
        }
      } else {
        b_m
      }
    } else if free > 0.0 && grow_sum > 0.0 {
      free * (max0(child.style.flex_grow) / grow_sum)
    } else {
      0.0
    }
    mains.push(clamp_main(child, row, main_raw))
    i = i + 1
  }

  // Phase 2 (overflow only): one freeze redistrib onto children still above min.
  let mut used = gap_total
  let mut j = 0
  while j < n {
    used = used + mains[j] + margin_main(parent.children[j])
    j = j + 1
  }
  let still = used - main_content
  let mains2 : Array[Double] = []
  if free < 0.0 && still > 0.0 {
    let mut weight2 = 0.0
    let mut k = 0
    while k < n {
      let child = parent.children[k]
      let sh = max0(child.style.flex_shrink)
      let floor = if row {
        match child.style.min_width {
          Some(m) => m
          None => 0.0
        }
      } else {
        match child.style.min_height {
          Some(m) => m
          None => 0.0
        }
      }
      if sh > 0.0 && mains[k] > floor {
        weight2 = weight2 + sh * mains[k]
      }
      k = k + 1
    }
    let mut k2 = 0
    while k2 < n {
      let child = parent.children[k2]
      let sh = max0(child.style.flex_shrink)
      let floor = if row {
        match child.style.min_width {
          Some(m) => m
          None => 0.0
        }
      } else {
        match child.style.min_height {
          Some(m) => m
          None => 0.0
        }
      }
      if weight2 > 0.0 && sh > 0.0 && mains[k2] > floor {
        let cut = still * (sh * mains[k2] / weight2)
        let next = max0(mains[k2] - cut)
        mains2.push(if next < floor { floor } else { next })
      } else {
        mains2.push(mains[k2])
      }
      k2 = k2 + 1
    }
  } else {
    let mut k3 = 0
    while k3 < n {
      mains2.push(mains[k3])
      k3 = k3 + 1
    }
  }

  // Used main extent after grow/shrink (incl. gaps + margins).
  let mut used_main = gap_total
  let mut um = 0
  while um < n {
    used_main = used_main + mains2[um] + margin_main(parent.children[um])
    um = um + 1
  }
  let free_main = main_content - used_main
  // justify-content: offset pack start (Center/End) or SpaceBetween gaps.
  let (main_origin, between_extra) = match parent.style.justify_content {
    FlexJustify::Start => (0.0, 0.0)
    FlexJustify::Center =>
      (if free_main > 0.0 { free_main / 2.0 } else { 0.0 }, 0.0)
    FlexJustify::End => (if free_main > 0.0 { free_main } else { 0.0 }, 0.0)
    FlexJustify::SpaceBetween =>
      if n > 1 && free_main > 0.0 {
        (0.0, free_main / (n - 1).to_double())
      } else {
        (0.0, 0.0)
      }
  }

  let mut cursor = main_origin
  let mut i2 = 0
  while i2 < n {
    let child = parent.children[i2]
    let main_size = mains2[i2]
    let cross_avail = max0(cross_content - margin_cross(child))
    let cross_raw = match child_cross_definite(child, row) {
      Some(c) => c
      None =>
        // Stretch fills cross; otherwise prefer intrinsic, else leave 0 for
        // caller measurer / definite min — do NOT stretch when centered.
        match parent.style.align_items {
          FlexAlign::Stretch => cross_avail
          FlexAlign::Start | FlexAlign::Center | FlexAlign::End =>
            match
              intrinsic_cross(child, row, main_size, cross_avail, measurer) {
              Some(c) => c
              None => 0.0
            }
        }
    }
    let cross_size = clamp_cross(child, row, cross_raw)

    let main0 = cursor + margin_main_start(child)
    let cross_extra = max0(cross_avail - cross_size)
    let cross_off = match parent.style.align_items {
      FlexAlign::Stretch | FlexAlign::Start => 0.0
      FlexAlign::Center => cross_extra / 2.0
      FlexAlign::End => cross_extra
    }
    let cross0 = margin_cross_start(child) + cross_off
    let x = if row { content_x + main0 } else { content_x + cross0 }
    let y = if row { content_y + cross0 } else { content_y + main0 }
    let w = if row { main_size } else { cross_size }
    let h = if row { cross_size } else { main_size }
    child.frame = Rect::new(x~, y~, w~, h~)
    measure_children(child, measurer)
    cursor = cursor + margin_main(child) + main_size + gap + between_extra
    i2 = i2 + 1
  }
}
