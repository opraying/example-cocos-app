///|
/// Scroll axis scaling for huge tables (`MAX_EXTENT = 3_000_000.0`, `f32`-safe).

///|
pub const MAX_EXTENT : Double = 3_000_000.0

///|
#derive(Eq, Debug)
pub(all) struct AxisAnchor {
  scroll : Double
  content : Double
}

///|
#derive(Eq, Debug)
pub(all) struct TableAxis {
  total : Double
  viewport : Double
}

///|
pub fn TableAxis::new(total : Double, viewport : Double) -> TableAxis {
  {
    total: if total > 0.0 {
      total
    } else {
      0.0
    },
    viewport: if viewport > 0.0 {
      viewport
    } else {
      0.0
    },
  }
}

///|
pub fn TableAxis::extent(self : TableAxis) -> Double {
  self.total.min(MAX_EXTENT)
}

///|
pub fn TableAxis::scaled(self : TableAxis) -> Bool {
  self.total > MAX_EXTENT
}

///|
pub fn TableAxis::ratio(self : TableAxis) -> Double {
  if !self.scaled() {
    return 1.0
  }
  let content = (self.total - self.viewport).max(0.0)
  let scroll = (self.extent() - self.viewport).max(1.0)
  content / scroll
}

///|
pub fn TableAxis::content_offset(self : TableAxis, scroll : Double) -> Double {
  let max_c = (self.total - self.viewport).max(0.0)
  (scroll * self.ratio()).max(0.0).min(max_c)
}

///|
pub fn TableAxis::scroll_offset(self : TableAxis, content : Double) -> Double {
  let max_s = (self.extent() - self.viewport).max(0.0)
  (content / self.ratio()).max(0.0).min(max_s)
}

///|
fn axis_follow(by : Double, room : Double, content : Double) -> Double {
  if content <= room {
    return by.min(content)
  }
  let half = room / 2.0
  if by <= half {
    by
  } else {
    let denom = (room - half).max(1.0e-12)
    half + (by - half) * (content - half) / denom
  }
}

///|
pub fn TableAxis::content_offset_from(
  self : TableAxis,
  scroll : Double,
  anchor : AxisAnchor,
) -> Double {
  if !self.scaled() {
    return self.content_offset(scroll)
  }
  let smax = (self.extent() - self.viewport).max(0.0)
  let cmax = (self.total - self.viewport).max(0.0)
  let a_scroll = anchor.scroll.max(0.0).min(smax)
  let a_content = anchor.content.max(0.0).min(cmax)
  let at = if scroll >= a_scroll {
    a_content +
    axis_follow(scroll - a_scroll, smax - a_scroll, cmax - a_content)
  } else {
    a_content - axis_follow(a_scroll - scroll, a_scroll, a_content)
  }
  at.max(0.0).min(cmax)
}

///|
pub fn TableAxis::content_offset_drag(
  self : TableAxis,
  scroll : Double,
  anchor : AxisAnchor,
) -> Double {
  if !self.scaled() {
    return self.content_offset(scroll)
  }
  let smax = (self.extent() - self.viewport).max(0.0)
  let cmax = (self.total - self.viewport).max(0.0)
  let at = if scroll >= anchor.scroll {
    let denom = (smax - anchor.scroll).max(1.0e-12)
    anchor.content + (scroll - anchor.scroll) * (cmax - anchor.content) / denom
  } else {
    let denom = anchor.scroll.max(1.0e-12)
    anchor.content * scroll / denom
  }
  at.max(0.0).min(cmax)
}

///|
pub fn TableAxis::anchor_at(
  self : TableAxis,
  content : Double,
  pixel_ratio~ : Double = 1.0,
) -> AxisAnchor {
  let max_c = (self.total - self.viewport).max(0.0)
  let c = content.max(0.0).min(max_c)
  let room = (self.extent() - self.viewport).max(0.0)
  let pad = (room / 64.0).min(room / 2.0)
  let lo = c.min(pad)
  let hi = (room - (max_c - c).min(pad)).max(0.0)
  let raw_scroll = self.scroll_offset(c).max(lo).min(hi)
  let pr = pixel_ratio.max(1.0e-6)
  let snapped = (raw_scroll * pr).round() / pr
  let f32_scroll = Float::from_double(snapped).to_double().max(0.0).min(room)
  { scroll: f32_scroll, content: c, }
}

///|
/// Convert a target content offset to an `f32`-representable scroll offset that
/// does not undershoot `content`.
pub fn TableAxis::scroll_f32_for_content(
  self : TableAxis,
  content : Double,
) -> Float {
  let max_s = Float::from_double((self.extent() - self.viewport).max(0.0))
  let mut at = Float::from_double(self.scroll_offset(content))
  if at > max_s {
    at = max_s
  }
  if at < max_s && self.content_offset(at.to_double()) < content - 1.0e-6 {
    let bits = at.reinterpret_as_uint()
    let next = Float::reinterpret_from_uint(bits + 1U)
    if next <= max_s {
      at = next
    } else {
      at = max_s
    }
  }
  at
}

///|
pub fn TableAxis::reveal(
  self : TableAxis,
  from : Double,
  start : Double,
  end : Double,
) -> Double {
  if start < from || end - start > self.viewport {
    start
  } else if end > from + self.viewport {
    end - self.viewport
  } else {
    from
  }
}

///|
pub fn TableAxis::visible_rows(
  self : TableAxis,
  scroll_offset : Double,
  row_height : Double,
  row_count : Int32,
  overscan~ : Int32 = 2,
) -> (Int32, Int32) {
  if row_count <= 0 || row_height <= 0.0 {
    return (0, -1)
  }
  let content_off = self.content_offset(scroll_offset)
  let first = ((content_off / row_height).floor().to_int() - overscan)
    .max(0)
    .min(row_count - 1)
  let last = (((content_off + self.viewport) / row_height).ceil().to_int() -
    1 +
    overscan)
    .max(0)
    .min(row_count - 1)
  (first, last)
}
