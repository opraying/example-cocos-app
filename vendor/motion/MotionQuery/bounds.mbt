///|
fn scale_of(m : @MotionCore.Matrix) -> Double {
  (m.a * m.a + m.b * m.b).sqrt().max((m.c * m.c + m.d * m.d).sqrt())
}

///|
fn paint_alpha(p : @MotionCore.Paint) -> Double {
  match p {
    Solid(c) => c.a
    Linear(stops~, ..) | Radial(stops~, ..) =>
      stops.fold(init=0.0, (m, s) => m.max(s.color.a))
  }
}

///|
/// Local-space points that bound what the entry itself draws (not its
/// children), and how far a stroke reaches past them, in local units.
fn ink_points(n : @MotionCore.NodeFrame) -> (Array[(Double, Double)], Double) {
  let (w, h) = n.size
  match n.kind {
    Group | Replicator(_) => ([], 0.0)
    Text(_) | Image(_) | Shader(_) =>
      if w > 0.0 && h > 0.0 {
        ([(0.0, 0.0), (w, 0.0), (w, h), (0.0, h)], 0.0)
      } else {
        ([], 0.0)
      }
    Rect | Ellipse | Path => {
      let filled = paint_alpha(n.fill) > 0.0
      let stroked = n.stroke_width > 0.0 && n.stroke.a > 0.0
      if !filled && !stroked {
        return ([], 0.0)
      }
      let pts = []
      for poly in n.path.flatten() {
        for p in poly {
          pts.push(p)
        }
      }
      // A stroke is centred on the outline. Square caps and mitre joins reach
      // further, so this is the round-cap extent.
      (pts, if stroked { n.stroke_width / 2.0 } else { 0.0 })
    }
  }
}

///|
/// Scene-space box of the entry's own ink (no children), before clipping.
fn own_bounds(n : @MotionCore.NodeFrame) -> Box? {
  let (pts, pad) = ink_points(n)
  if pts.is_empty() {
    return None
  }
  let mut left = 1.0 / 0.0
  let mut top = 1.0 / 0.0
  let mut right = -1.0 / 0.0
  let mut bottom = -1.0 / 0.0
  for (x, y) in pts {
    let (sx, sy) = n.world.apply(x, y)
    left = left.min(sx)
    top = top.min(sy)
    right = right.max(sx)
    bottom = bottom.max(sy)
  }
  Some({ left, top, right, bottom, }.expand(pad * scale_of(n.world)))
}

///|
/// The box of a clipping or masking node's own shape, in scene space.
fn shape_bounds(n : @MotionCore.NodeFrame) -> Box? {
  let (w, h) = n.size
  let pts : Array[(Double, Double)] = match n.kind {
    Text(_) | Image(_) | Shader(_) | Group | Replicator(_) =>
      [(0.0, 0.0), (w, 0.0), (w, h), (0.0, h)]
    Rect | Ellipse | Path => {
      let out = []
      for poly in n.path.flatten() {
        for p in poly {
          out.push(p)
        }
      }
      out
    }
  }
  if pts.is_empty() {
    return None
  }
  let mut left = 1.0 / 0.0
  let mut top = 1.0 / 0.0
  let mut right = -1.0 / 0.0
  let mut bottom = -1.0 / 0.0
  for (x, y) in pts {
    let (sx, sy) = n.world.apply(x, y)
    left = left.min(sx)
    top = top.min(sy)
    right = right.max(sx)
    bottom = bottom.max(sy)
  }
  Some({ left, top, right, bottom, })
}

///|
fn intersect(a : Box, b : Box) -> Box? {
  let out = {
    left: a.left.max(b.left),
    top: a.top.max(b.top),
    right: a.right.min(b.right),
    bottom: a.bottom.min(b.bottom),
  }
  if out.left > out.right || out.top > out.bottom {
    None
  } else {
    Some(out)
  }
}

///|
/// The mask subtree of the entry at `index`, if it has one.
fn mask_root(f : @MotionCore.Frame, index : Int32) -> Int32? {
  for i, n in f.nodes {
    if n.mask_of == Some(index) {
      return Some(i)
    }
  }
  None
}

///|
/// Whether the entry at `index` is inside some mask subtree.
fn in_mask(f : @MotionCore.Frame, index : Int32) -> Bool {
  let mut at = Some(index)
  while at is Some(i) {
    if f.nodes[i].mask_of is Some(_) {
      return true
    }
    at = f.nodes[i].parent
  }
  false
}

///|
/// Bounds of the entry at `index` and its descendants, each clipped by the
/// clips and masks between it and `index` (inclusive). Entries that are
/// themselves invisible contribute nothing. Mask subtrees are not ink.
fn subtree_bounds(f : @MotionCore.Frame, index : Int32) -> Box? {
  let mut out : Box? = None
  fn add(i : Int32) -> Unit {
    let n = f.nodes[i]
    if !n.visible || n.world_opacity <= 0.0 {
      return
    }
    if own_bounds(n) is Some(b) {
      if clip_up_to(f, i, index, b) is Some(c) {
        out = Some(
          match out {
            Some(o) => o.union(c)
            None => c
          },
        )
      }
    }
    for j, c in f.nodes {
      if c.parent == Some(i) && c.mask_of is None {
        add(j)
      }
    }
  }

  add(index)
  out
}

///|
/// Clips `b` (ink of entry `from`) by clips and masks on entries from
/// `from` up to `stop`, inclusive.
fn clip_up_to(
  f : @MotionCore.Frame,
  from : Int32,
  stop : Int32,
  b : Box,
) -> Box? {
  let mut out = Some(b)
  let mut at = Some(from)
  while at is Some(i) && out is Some(cur) {
    let n = f.nodes[i]
    let box_clip = n.clip && !(n.kind is Path && n.size == (0.0, 0.0))
    if box_clip {
      out = match shape_bounds(n) {
        Some(c) => intersect(cur, c)
        None => out
      }
    }
    if out is Some(cur2) {
      if mask_root(f, i) is Some(m) {
        out = match subtree_bounds(f, m) {
          Some(mb) => intersect(cur2, mb)
          None => None
        }
      }
    }
    if i == stop {
      break
    }
    at = f.nodes[i].parent
  }
  out
}

///|
/// Scene-space bounds of everything the node named `key` draws, including
/// its descendants, clipped by its own and its ancestors' clips and masks.
/// `None` when nothing is drawn: the node is hidden, fully transparent, has
/// no ink, is a mask, or is clipped away.
///
/// Keys are node names; replicated copies are `name#i`. When several
/// entries share a key, the union is returned.
///
/// Approximations (always on the larger side): cubics are flattened into 16
/// lines; strokes are taken as round-capped; rotated clips and masks are
/// bounded by their axis-aligned box; shadows are not included.

///|
/// Clips `b` by clips and masks on ancestors of `index` (not `index` itself,
/// which `subtree_bounds` already applied).
fn clip_above(f : @MotionCore.Frame, index : Int32, b : Box) -> Box? {
  match f.nodes[index].parent {
    Some(p) => clip_up_to(f, p, -1, b)
    None => Some(b)
  }
}

///|
pub fn bounds(frame : @MotionCore.Frame, key : String) -> Box? {
  let mut out : Box? = None
  for i, n in frame.nodes {
    if n.key != key || in_mask(frame, i) {
      continue
    }
    guard subtree_bounds(frame, i) is Some(b) else { continue }
    guard clip_above(frame, i, b) is Some(c) else { continue }
    out = Some(
      match out {
        Some(o) => o.union(c)
        None => c
      },
    )
  }
  out
}

///|
/// Bounds of the node with id `id` (instance 0 when replicated).
pub fn bounds_of(frame : @MotionCore.Frame, id : Int32) -> Box? {
  for n in frame.nodes {
    if n.node == id {
      return bounds(frame, n.key)
    }
  }
  None
}

///|
/// The scene's own box, `[0, width] x [0, height]`.
pub fn stage(scene : @MotionCore.Scene) -> Box {
  { left: 0.0, top: 0.0, right: scene.size.0, bottom: scene.size.1, }
}
