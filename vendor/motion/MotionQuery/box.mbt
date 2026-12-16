///|
/// An axis-aligned box in scene space (y down), in points.
#derive(Eq, Debug)
pub(all) struct Box {
  left : Double
  top : Double
  right : Double
  bottom : Double
}

///|
#inline
pub fn Box::width(self : Box) -> Double {
  self.right - self.left
}

///|
#inline
pub fn Box::height(self : Box) -> Double {
  self.bottom - self.top
}

///|
#inline
pub fn Box::center(self : Box) -> (Double, Double) {
  ((self.left + self.right) / 2.0, (self.top + self.bottom) / 2.0)
}

///|
/// The smallest box containing both.
#inline
pub fn Box::union(a : Box, b : Box) -> Box {
  {
    left: a.left.min(b.left),
    top: a.top.min(b.top),
    right: a.right.max(b.right),
    bottom: a.bottom.max(b.bottom),
  }
}

///|
/// Whether `inner` lies inside `outer` (edges may touch).
#inline
pub fn Box::contains(outer : Box, inner : Box) -> Bool {
  inner.left >= outer.left &&
  inner.top >= outer.top &&
  inner.right <= outer.right &&
  inner.bottom <= outer.bottom
}

///|
/// Whether the boxes share area (touching edges do not count).
#inline
pub fn Box::overlaps(a : Box, b : Box) -> Bool {
  a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom
}

///|
/// Euclidean distance between the boxes; 0 when they touch or overlap.
#inline
pub fn Box::gap(a : Box, b : Box) -> Double {
  let dx = (b.left - a.right).max(a.left - b.right).max(0.0)
  let dy = (b.top - a.bottom).max(a.top - b.bottom).max(0.0)
  (dx * dx + dy * dy).sqrt()
}

///|
fn Box::expand(self : Box, by : Double) -> Box {
  {
    left: self.left - by,
    top: self.top - by,
    right: self.right + by,
    bottom: self.bottom + by,
  }
}
