///|
/// Portable split-pane terminal multiplexer geometry & tab tree
/// Pure-MoonBit geometry and tab-tree model.

///|
pub const SPLIT_MIN_RATIO : Double = 0.18

///|
pub const SPLIT_MAX_RATIO : Double = 0.82

///|
pub const SPLIT_GAP : Double = 8.0

///|
pub const STAGE_PAD : Double = 8.0

///|
pub fn clamp_ratio(value : Double) -> Double {
  if value < SPLIT_MIN_RATIO {
    SPLIT_MIN_RATIO
  } else if value > SPLIT_MAX_RATIO {
    SPLIT_MAX_RATIO
  } else {
    value
  }
}

///|
pub fn lerp_step(
  from_val : Double,
  to_val : Double,
  ease~ : Double = 0.18,
) -> Double {
  let next = from_val + (to_val - from_val) * ease
  if (to_val - next).abs() < 0.5 {
    to_val
  } else {
    next
  }
}

///|
#derive(Eq)
pub(all) struct Rect {
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
#derive(Eq)
pub(all) enum SplitAxis {
  Horizontal
  Vertical
}

///|
pub(all) struct PaneLeaf {
  id : Int32
  title : String
  mut bounds : Rect
}

///|
pub(all) enum PaneTree {
  Leaf(PaneLeaf)
  Split(
    id~ : Int32,
    axis~ : SplitAxis,
    ratio~ : Double,
    a~ : PaneTree,
    b~ : PaneTree,
  )
}

///|
pub fn panes_of(node : PaneTree) -> Array[PaneLeaf] {
  let out : Array[PaneLeaf] = []
  fn walk(n : PaneTree) {
    match n {
      Leaf(p) => out.push(p)
      Split(a~, b~, ..) => {
        walk(a)
        walk(b)
      }
    }
  }
  walk(node)
  out
}

///|
pub fn contains_pane(node : PaneTree, pane_id : Int32) -> Bool {
  match node {
    Leaf(p) => p.id == pane_id
    Split(a~, b~, ..) => contains_pane(a, pane_id) || contains_pane(b, pane_id)
  }
}

///|
fn replace_leaf_with_split(
  node : PaneTree,
  target_pane_id : Int32,
  split_id : Int32,
  axis : SplitAxis,
  new_leaf : PaneLeaf,
) -> (PaneTree, Bool) {
  match node {
    Leaf(p) =>
      if p.id == target_pane_id {
        (
          Split(id=split_id, axis~, ratio=0.5, a=Leaf(p), b=Leaf(new_leaf)),
          true,
        )
      } else {
        (node, false)
      }
    Split(id~, axis=ax, ratio~, a~, b~) => {
      let (na, did_a) = replace_leaf_with_split(
        a, target_pane_id, split_id, axis, new_leaf,
      )
      if did_a {
        return (Split(id~, axis=ax, ratio~, a=na, b~), true)
      }
      let (nb, did_b) = replace_leaf_with_split(
        b, target_pane_id, split_id, axis, new_leaf,
      )
      if did_b {
        return (Split(id~, axis=ax, ratio~, a~, b=nb), true)
      }
      (node, false)
    }
  }
}

///|
fn remove_pane_from_tree(node : PaneTree, target_pane_id : Int32) -> PaneTree? {
  match node {
    Leaf(p) => if p.id == target_pane_id { None } else { Some(Leaf(p)) }
    Split(id~, axis~, ratio~, a~, b~) =>
      match a {
        Leaf(pa) if pa.id == target_pane_id => Some(b)
        _ =>
          match b {
            Leaf(pb) if pb.id == target_pane_id => Some(a)
            _ => {
              let na = remove_pane_from_tree(a, target_pane_id)
              let nb = remove_pane_from_tree(b, target_pane_id)
              match (na, nb) {
                (Some(la), Some(lb)) =>
                  Some(Split(id~, axis~, ratio~, a=la, b=lb))
                (Some(la), None) => Some(la)
                (None, Some(lb)) => Some(lb)
                (None, None) => None
              }
            }
          }
      }
  }
}

///|
fn update_split_ratio_in_tree(
  node : PaneTree,
  target_split_id : Int32,
  ratio : Double,
) -> PaneTree {
  let clamped = clamp_ratio(ratio)
  match node {
    Leaf(_) => node
    Split(id~, axis~, ratio=r, a~, b~) =>
      if id == target_split_id {
        Split(id~, axis~, ratio=clamped, a~, b~)
      } else {
        Split(
          id~,
          axis~,
          ratio=r,
          a=update_split_ratio_in_tree(a, target_split_id, ratio),
          b=update_split_ratio_in_tree(b, target_split_id, ratio),
        )
      }
  }
}

///|
pub fn place_tree(
  node : PaneTree,
  rect : Rect,
  gap~ : Double = SPLIT_GAP,
) -> Unit {
  match node {
    Leaf(p) => p.bounds = rect
    Split(axis~, ratio~, a~, b~, ..) => {
      if rect.w < 1.0 || rect.h < 1.0 {
        return
      }
      match axis {
        Vertical => {
          let inner = if rect.h > gap { rect.h - gap } else { 0.0 }
          let ah = inner * ratio
          let bh = if inner > ah { inner - ah } else { 0.0 }
          place_tree(a, { x: rect.x, y: rect.y, w: rect.w, h: ah, }, gap~)
          place_tree(
            b,
            { x: rect.x, y: rect.y + ah + gap, w: rect.w, h: bh, },
            gap~,
          )
        }
        Horizontal => {
          let inner = if rect.w > gap { rect.w - gap } else { 0.0 }
          let aw = inner * ratio
          let bw = if inner > aw { inner - aw } else { 0.0 }
          place_tree(a, { x: rect.x, y: rect.y, w: aw, h: rect.h, }, gap~)
          place_tree(
            b,
            { x: rect.x + aw + gap, y: rect.y, w: bw, h: rect.h, },
            gap~,
          )
        }
      }
    }
  }
}

///|
pub(all) struct MuxTab {
  id : Int32
  title : String
  mut root : PaneTree
  mut focus_pane_id : Int32
  mut zoom_pane_id : Int32?
}

///|
pub struct MuxState {
  mut next_id : Int32
  tabs : Array[MuxTab]
  mut active_tab : Int32
}

///|
pub fn MuxState::new() -> MuxState {
  let state : MuxState = { next_id: 1, tabs: [], active_tab: 0, }
  ignore(state.new_tab(title="Shell 1"))
  state
}

///|
fn MuxState::alloc_id(self : MuxState) -> Int32 {
  let id = self.next_id
  self.next_id = id + 1
  id
}

///|
pub fn MuxState::new_tab(self : MuxState, title~ : String = "") -> Int32 {
  let tab_id = self.alloc_id()
  let pane_id = self.alloc_id()
  let label = if title == "" { "Tab \{self.tabs.length() + 1}" } else { title }
  let pane : PaneLeaf = {
    id: pane_id,
    title: "pane-\{pane_id}",
    bounds: { x: 0.0, y: 0.0, w: 0.0, h: 0.0, },
  }
  self.tabs.push({
    id: tab_id,
    title: label,
    root: Leaf(pane),
    focus_pane_id: pane_id,
    zoom_pane_id: None,
  })
  self.active_tab = self.tabs.length() - 1
  pane_id
}

///|
pub fn MuxState::close_tab(self : MuxState, tab_idx : Int32) -> Bool {
  if self.tabs.length() <= 1 || tab_idx < 0 || tab_idx >= self.tabs.length() {
    return false
  }
  ignore(self.tabs.remove(tab_idx))
  if self.active_tab >= self.tabs.length() {
    self.active_tab = self.tabs.length() - 1
  }
  true
}

///|
pub fn MuxState::select_tab(self : MuxState, tab_idx : Int32) -> Bool {
  if tab_idx < 0 || tab_idx >= self.tabs.length() {
    return false
  }
  self.active_tab = tab_idx
  true
}

///|
pub fn MuxState::split_active(self : MuxState, axis : SplitAxis) -> Int32? {
  if self.tabs.length() == 0 {
    return None
  }
  let tab = self.tabs[self.active_tab]
  let split_id = self.alloc_id()
  let pane_id = self.alloc_id()
  let leaf : PaneLeaf = {
    id: pane_id,
    title: "pane-\{pane_id}",
    bounds: { x: 0.0, y: 0.0, w: 0.0, h: 0.0, },
  }
  let (next_tree, ok) = replace_leaf_with_split(
    tab.root,
    tab.focus_pane_id,
    split_id,
    axis,
    leaf,
  )
  if !ok {
    return None
  }
  tab.root = next_tree
  tab.focus_pane_id = pane_id
  tab.zoom_pane_id = None
  Some(pane_id)
}

///|
pub fn MuxState::close_active_pane(self : MuxState) -> Bool {
  if self.tabs.length() == 0 {
    return false
  }
  let tab = self.tabs[self.active_tab]
  let all = panes_of(tab.root)
  if all.length() <= 1 {
    return false
  }
  match remove_pane_from_tree(tab.root, tab.focus_pane_id) {
    Some(next_root) => {
      tab.root = next_root
      let rem = panes_of(next_root)
      tab.focus_pane_id = rem[0].id
      if tab.zoom_pane_id == Some(tab.focus_pane_id) {
        ()
      } else {
        tab.zoom_pane_id = None
      }
      true
    }
    None => false
  }
}

///|
pub fn MuxState::focus_next_pane(self : MuxState) -> Int32? {
  if self.tabs.length() == 0 {
    return None
  }
  let tab = self.tabs[self.active_tab]
  let all = panes_of(tab.root)
  if all.length() == 0 {
    return None
  }
  let mut idx = 0
  for i = 0; i < all.length(); i = i + 1 {
    if all[i].id == tab.focus_pane_id {
      idx = i
      break
    }
  }
  let next = all[(idx + 1) % all.length()]
  tab.focus_pane_id = next.id
  Some(next.id)
}

///|
pub fn MuxState::toggle_zoom(self : MuxState) -> Bool {
  if self.tabs.length() == 0 {
    return false
  }
  let tab = self.tabs[self.active_tab]
  match tab.zoom_pane_id {
    Some(_) => {
      tab.zoom_pane_id = None
      false
    }
    None => {
      tab.zoom_pane_id = Some(tab.focus_pane_id)
      true
    }
  }
}

///|
pub fn MuxState::set_ratio(
  self : MuxState,
  split_id : Int32,
  ratio : Double,
) -> Unit {
  if self.tabs.length() == 0 {
    return
  }
  let tab = self.tabs[self.active_tab]
  tab.root = update_split_ratio_in_tree(tab.root, split_id, ratio)
}

///|
pub fn MuxState::layout_active(
  self : MuxState,
  viewport_w : Double,
  viewport_h : Double,
  header_h~ : Double = 52.0,
) -> Array[PaneLeaf] {
  if self.tabs.length() == 0 {
    return []
  }
  let tab = self.tabs[self.active_tab]
  let stage : Rect = {
    x: STAGE_PAD,
    y: STAGE_PAD,
    w: if viewport_w > STAGE_PAD * 2.0 {
      viewport_w - STAGE_PAD * 2.0
    } else {
      1.0
    },
    h: if viewport_h > header_h + STAGE_PAD * 2.0 {
      viewport_h - header_h - STAGE_PAD * 2.0
    } else {
      1.0
    },
  }
  place_tree(tab.root, stage)
  let leaves = panes_of(tab.root)
  match tab.zoom_pane_id {
    Some(zid) =>
      for p in leaves {
        if p.id == zid {
          p.bounds = stage
        }
      }
    None => ()
  }
  leaves
}
