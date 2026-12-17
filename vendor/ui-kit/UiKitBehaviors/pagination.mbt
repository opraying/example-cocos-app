///|
/// Headless pagination item windowing (`PaginationItem`, `pagination_items`)
/// and `PaginationModel`.

///|
#derive(Eq, Debug)
pub(all) enum PaginationItem {
  Page(Int32)
  Ellipsis(Int32, Int32)
}

///|
pub fn pagination_clamp_total(v : Double) -> Int32 {
  let n = if v != v { 1 } else { v.to_int() }
  if n < 1 {
    1
  } else {
    n
  }
}

///|
pub fn pagination_clamp_visible(v : Double) -> Int32 {
  let n = if v != v { 5 } else { v.to_int() }
  if n < 5 {
    5
  } else {
    n
  }
}

///|
pub fn pagination_clamp_page(page : Double, total : Int32) -> Int32 {
  let n = if page != page { 1 } else { page.to_int() }
  if n < 1 {
    1
  } else if n > total {
    total
  } else {
    n
  }
}

///|
pub fn pagination_places(visible : Int32) -> Int32 {
  pagination_clamp_visible(visible.to_double()) + 2
}

///|
pub fn pagination_items(
  page : Int32,
  total_pages : Int32,
  visible_pages : Int32,
) -> Array[PaginationItem] {
  let total = if total_pages < 1 { 1 } else { total_pages }
  let current = if page < 1 { 1 } else if page > total { total } else { page }
  if total <= 1 {
    return []
  }
  let visible = if visible_pages < 5 { 5 } else { visible_pages }
  if total <= visible {
    let out : Array[PaginationItem] = []
    for p = 1; p <= total; p = p + 1 {
      out.push(Page(p))
    }
    return out
  }
  let side = (visible - 3) / 2
  let start = if current <= side + 1 {
    2
  } else if current > total - side - 1 {
    total - side - 1
  } else {
    current - side
  }
  let end = if current >= total - side {
    total - 1
  } else if current <= side + 1 {
    side + 2
  } else {
    current + side
  }
  let items : Array[PaginationItem] = [Page(1)]
  if start > 2 {
    items.push(Ellipsis(2, start))
  }
  for p = start; p <= end; p = p + 1 {
    items.push(Page(p))
  }
  if end < total - 1 {
    items.push(Ellipsis(end + 1, total))
  }
  items.push(Page(total))
  items
}

///|
pub struct PaginationModel {
  mut page : Int32
  mut total_pages : Int32
  visible_pages : Int32
  disabled : Bool
}

///|
pub fn PaginationModel::new(
  page~ : Int32 = 1,
  total_pages~ : Int32 = 1,
  visible_pages~ : Int32 = 5,
  disabled~ : Bool = false,
) -> PaginationModel {
  let total = total_pages.max(1)
  let vis = visible_pages.max(5)
  let cur = page.clamp(min=1, max=total)
  { page: cur, total_pages: total, visible_pages: vis, disabled, }
}

///|
pub fn PaginationModel::items(self : PaginationModel) -> Array[PaginationItem] {
  pagination_items(self.page, self.total_pages, self.visible_pages)
}

///|
pub fn PaginationModel::can_prev(self : PaginationModel) -> Bool {
  !self.disabled && self.page > 1
}

///|
pub fn PaginationModel::can_next(self : PaginationModel) -> Bool {
  !self.disabled && self.page < self.total_pages
}

///|
pub fn PaginationModel::set_page(
  self : PaginationModel,
  next : Int32,
) -> Int32? {
  if self.disabled || next < 1 || next > self.total_pages || next == self.page {
    return None
  }
  self.page = next
  Some(next)
}

///|
pub fn PaginationModel::prev(self : PaginationModel) -> Int32? {
  self.set_page(self.page - 1)
}

///|
pub fn PaginationModel::next(self : PaginationModel) -> Int32? {
  self.set_page(self.page + 1)
}

///|
pub fn PaginationModel::set_total(
  self : PaginationModel,
  total : Int32,
) -> Unit {
  let t = total.max(1)
  self.total_pages = t
  if self.page > t {
    self.page = t
  }
}
