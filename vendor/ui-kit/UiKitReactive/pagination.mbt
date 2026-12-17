///|
/// Controlled pagination bar (`holt/ui/components`):
/// Prev / numbered pages / ellipsis gaps / Next with disabled boundary states,
/// composed over `@headless.button` and `DesignSystemSpec` `pagination.*` recipes.

///|
#derive(Eq, Debug)
pub(all) enum PaginationToken {
  Page(Int32)
  Ellipsis
}

///|
/// Compute visible page numbers and ellipsis gaps for 1-based `page` of `total_pages`.
pub fn pagination_tokens(
  page : Int32,
  total_pages : Int32,
  visible_pages~ : Int32 = 5,
) -> Array[PaginationToken] {
  if total_pages <= 0 {
    return []
  }
  let total = total_pages
  let vis = if visible_pages < 5 { 5 } else { visible_pages }
  let current = if page < 1 { 1 } else if page > total { total } else { page }
  if total <= vis {
    let out : Array[PaginationToken] = []
    for p in 1..<=total {
      out.push(Page(p))
    }
    return out
  }
  let side = (vis - 3) / 2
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
  let items : Array[PaginationToken] = [Page(1)]
  if start > 2 {
    items.push(Ellipsis)
  }
  for p in start..<=end {
    items.push(Page(p))
  }
  if end < total - 1 {
    items.push(Ellipsis)
  }
  items.push(Page(total))
  items
}
