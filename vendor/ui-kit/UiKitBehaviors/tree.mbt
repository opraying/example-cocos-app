///|
/// Headless tree flattening (`TreeFlat`), `keepSet` ancestor-preserving filter,
/// and Finder/DevTools keyboard navigation (`ArrowLeft`/`Right`/`Up`/`Down`/`Home`/`End`).

///|
pub(all) struct TreeItem[T] {
  id : String
  label : String
  data : T
  children : Array[TreeItem[T]]
  disabled : Bool
}

///|
pub fn[T] TreeItem::new(
  id : String,
  label : String,
  data : T,
  children~ : Array[TreeItem[T]] = [],
  disabled~ : Bool = false,
) -> TreeItem[T] {
  { id, label, data, children, disabled, }
}

///|
pub(all) struct TreeFlatRow[T] {
  id : String
  label : String
  data : T
  depth : Int32
  parent_idx : Int32
  expandable : Bool
  expanded : Bool
  disabled : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum TreeKey {
  ArrowUp
  ArrowDown
  ArrowLeft
  ArrowRight
  Home
  End
}

///|
#derive(Eq, Debug)
pub(all) struct TreeMove {
  select_index : Int32
  toggle_id : String?
}

///|
pub struct TreeFlat[T] {
  rows : Array[TreeFlatRow[T]]
  index_by_id : Map[String, Int32]
}

///|
/// Compute the `keepSet` of node IDs that match `pred` or have a matching
/// descendant, keeping all ancestors along matching branches.
pub fn[T] filter_keep_ancestors(
  roots : Array[TreeItem[T]],
  pred : (TreeItem[T]) -> Bool,
) -> Map[String, Bool] {
  let keep : Map[String, Bool] = Map([])
  fn visit(node : TreeItem[T]) -> Bool {
    let mut any = pred(node)
    for child in node.children {
      if visit(child) {
        any = true
      }
    }
    if any {
      keep.set(node.id, true)
    }
    any
  }
  for root in roots {
    ignore(visit(root))
  }
  keep
}

///|
/// Flatten visible tree rows depth-first. When `filter_pred` is `Some`,
/// `filter_keep_ancestors` keeps matching nodes and their ancestors and opens
/// every kept branch automatically.
pub fn[T] TreeFlat::flatten(
  roots : Array[TreeItem[T]],
  expanded_ids : Map[String, Bool],
  filter_pred~ : ((TreeItem[T]) -> Bool)? = None,
) -> TreeFlat[T] {
  let rows : Array[TreeFlatRow[T]] = []
  let index_by_id : Map[String, Int32] = Map([])
  let keep_opt : Map[String, Bool]? = match filter_pred {
    Some(pred) => Some(filter_keep_ancestors(roots, pred))
    None => None
  }
  fn walk(node : TreeItem[T], depth : Int32, parent_idx : Int32) -> Unit {
    match keep_opt {
      Some(keep) => if !keep.contains(node.id) { return }
      None => ()
    }
    let expandable = node.children.length() > 0
    let is_open = expandable &&
      (match keep_opt {
        Some(_) => true
        None => expanded_ids.get(node.id).unwrap_or(false)
      })
    let idx = rows.length()
    rows.push({
      id: node.id,
      label: node.label,
      data: node.data,
      depth,
      parent_idx,
      expandable,
      expanded: is_open,
      disabled: node.disabled,
    })
    if !index_by_id.contains(node.id) {
      index_by_id.set(node.id, idx)
    }
    if is_open {
      for child in node.children {
        walk(child, depth + 1, idx)
      }
    }
  }
  for root in roots {
    walk(root, 0, -1)
  }
  { rows, index_by_id, }
}

///|
pub fn[T] TreeFlat::len(self : TreeFlat[T]) -> Int32 {
  self.rows.length()
}

///|
pub fn[T] TreeFlat::row_of(self : TreeFlat[T], id : String) -> Int32? {
  self.index_by_id.get(id)
}

///|
pub fn[T] TreeFlat::key_move(
  self : TreeFlat[T],
  current : Int32,
  key : TreeKey,
) -> TreeMove {
  let last = self.rows.length() - 1
  if last < 0 {
    return { select_index: -1, toggle_id: None, }
  }
  if current < 0 || current > last {
    let idx = match key {
      ArrowUp | End => last
      _ => 0
    }
    return { select_index: idx, toggle_id: None, }
  }
  let row = self.rows[current]
  match key {
    ArrowUp => { select_index: (current - 1).max(0), toggle_id: None, }
    ArrowDown => { select_index: (current + 1).min(last), toggle_id: None, }
    Home => { select_index: 0, toggle_id: None, }
    End => { select_index: last, toggle_id: None, }
    ArrowLeft =>
      if row.expandable && row.expanded {
        { select_index: current, toggle_id: Some(row.id), }
      } else {
        {
          select_index: if row.parent_idx >= 0 {
            row.parent_idx
          } else {
            current
          },
          toggle_id: None,
        }
      }
    ArrowRight =>
      if row.expandable && !row.expanded {
        { select_index: current, toggle_id: Some(row.id), }
      } else if row.expandable &&
        current < last &&
        self.rows[current + 1].parent_idx == current {
        { select_index: current + 1, toggle_id: None, }
      } else {
        { select_index: current, toggle_id: None, }
      }
  }
}

///|
pub fn[T] tree_path_to(
  roots : Array[TreeItem[T]],
  target_id : String,
) -> Array[String] {
  let path : Array[String] = []
  fn visit(node : TreeItem[T]) -> Bool {
    path.push(node.id)
    if node.id == target_id {
      return true
    }
    for child in node.children {
      if visit(child) {
        return true
      }
    }
    ignore(path.pop())
    false
  }
  for root in roots {
    if visit(root) {
      return path
    }
  }
  []
}
