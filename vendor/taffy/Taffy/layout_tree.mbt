/// - **Overlay**: raii-async — Slab-allocated `LayoutTree` with dirty relayout boundaries, 8-slot leaf measure caching, and scrollport/sticky queries.

///|
/// Number of speculative text-boundary probes skipped after a miss (`backoff = 3`).
pub const TEXT_BOUNDARY_BACKOFF : Int32 = 3

///|
/// Marks a node as a sticky scrollport (Scroll / root list lite).
#valtype
#derive(Eq, Debug)
pub(all) struct ScrollPortInfo {
  horizontal : Bool
}

///|
/// One node in the layout tree slab. Context is concrete [`LeafContext`].
#unsafe_cycle_free
pub(all) struct LayoutNode {
  mut style : LayoutStyle
  mut parent : NodeId?
  mut children : Array[NodeId]
  mut cache : LayoutCache
  mut unrounded : LayoutBox
  mut detailed : DetailedLayoutInfo
  mut context : LeafContext?
  /// Core view key/tag ([`LayoutTree::set_tag`]).
  mut tag : UInt32?
  /// Last full-layout `(input, output)` for boundary relayout.
  mut last : (LayoutInput, LayoutOutput)?
  mut queued : Bool
  mut holder : Bool
  mut unstyled : Bool
  mut stale : Bool
  /// Leaf measure history since cache clear (bounded ring buffer of size [`MEASURED`]).
  mut measured : Array[(LayoutInput, LayoutOutput)]?
  /// Next overwrite index into `measured` once it reaches [`MEASURED`].
  mut measured_cursor : Int32
  /// Descendants' hit extent outside this node's bounds ([`LayoutTree::update_overflow`]).
  mut overflow : Rect?
  /// Out-of-flow children claimed by this containing block (scaffold).
  mut hoisted : Array[NodeId]
  /// Sticky travel range when `style.position` is Sticky (lite).
  mut sticky_range : ViewStickyRange?
  /// When set, this node is a sticky scrollport (scroller-walk target).
  mut scrollport : ScrollPortInfo?
  /// Consumer-neutral semantic flags (scrollport & page-walk boundary).
  mut flags : NodeFlags
  /// Child paint order within this node's stacking context (lite).
  mut paint_order : Array[NodeId]
  /// Remaining text relayout-boundary skips after a miss (`TEXT_BOUNDARY_BACKOFF`).
  mut boundary_backoff : Int32
}

///|
let empty_node_id_arr : Array[NodeId] = []

///|
let empty_measured_arr : Array[(LayoutInput, LayoutOutput)] = []

///|
let default_layout_box_singleton : LayoutBox = LayoutBox::new()

///|
let default_node_flags_singleton : NodeFlags = NodeFlags::default()

///|
fn compute_node_style_flags(style : LayoutStyle) -> UInt32 {
  let mut f = NODE_FLAG_STYLE_VALID
  if container_depends_on_parent(style) {
    f = f | NODE_FLAG_DEPS_PARENT
  }
  if leaf_sizing_mode_irrelevant(style) {
    f = f | NODE_FLAG_LEAF_MODE_IRREL
  }
  f
}

///|
#inline
fn node_style_depends_on_parent(n : LayoutNode) -> Bool {
  let modes = n.cache.measure_modes
  if (modes & NODE_FLAG_STYLE_VALID) != 0U {
    (modes & NODE_FLAG_DEPS_PARENT) != 0U
  } else {
    let f = compute_node_style_flags(n.style)
    n.cache.measure_modes = (modes & 0xF8FF_FFFFU) | f
    (f & NODE_FLAG_DEPS_PARENT) != 0U
  }
}

///|
#inline
fn node_leaf_sizing_irrelevant(n : LayoutNode) -> Bool {
  let modes = n.cache.measure_modes
  if (modes & NODE_FLAG_STYLE_VALID) != 0U {
    (modes & NODE_FLAG_LEAF_MODE_IRREL) != 0U
  } else {
    let f = compute_node_style_flags(n.style)
    n.cache.measure_modes = (modes & 0xF8FF_FFFFU) | f
    (f & NODE_FLAG_LEAF_MODE_IRREL) != 0U
  }
}

///|
fn LayoutNode::new(style : LayoutStyle, context : LeafContext?) -> LayoutNode {
  let cache = LayoutCache::new()
  cache.measure_modes = compute_node_style_flags(style)
  {
    style,
    parent: None,
    children: empty_node_id_arr,
    cache,
    unrounded: default_layout_box_singleton,
    detailed: DetailedNone,
    context,
    tag: None,
    last: None,
    queued: false,
    holder: false,
    unstyled: false,
    stale: true,
    measured: Some(empty_measured_arr),
    measured_cursor: 0,
    overflow: None,
    hoisted: empty_node_id_arr,
    sticky_range: None,
    scrollport: None,
    flags: default_node_flags_singleton,
    paint_order: empty_node_id_arr,
    boundary_backoff: 0,
  }
}

///|
fn LayoutNode::clear_cache(self : LayoutNode) -> Unit {
  self.cache.clear()
  self.measured = Some(empty_measured_arr)
  self.measured_cursor = 0
}

///|
fn LayoutNode::clear_final_cache(self : LayoutNode) -> Unit {
  self.cache.clear_final_only()
}

///|
/// host-layout layout tree: slab of nodes + dirty relayout boundaries.
///
/// Differs from TaffyTree (see Rust module docs): dirty always walks to root
/// or the first boundary; holders laid out through; leaf `measures_as_before`;
/// no hoisted children / no rounding pass.
pub(all) struct LayoutTree {
  mut nodes : Array[LayoutNode?]
  mut free : Array[Int32]
  mut dirty_boundaries : Array[NodeId]
  mut compute_count : Int32
  mut calc_resolver : ((Int32, Double) -> Double)?
}

///|
/// `LayoutTree::with_capacity` layout helper.
pub fn LayoutTree::with_capacity(capacity : Int32) -> LayoutTree {
  let nodes : Array[LayoutNode?] = if capacity > 0 {
    Array(capacity~)
  } else {
    []
  }
  {
    nodes,
    free: [],
    dirty_boundaries: [],
    compute_count: 0,
    calc_resolver: None,
  }
}

///|
/// `LayoutTree::new` layout helper.
pub fn LayoutTree::new() -> LayoutTree {
  LayoutTree::with_capacity(0)
}

///|
fn LayoutTree::insert_node(self : LayoutTree, node : LayoutNode) -> NodeId {
  match self.free.pop() {
    Some(index) => {
      self.nodes[index] = Some(node)
      NodeId::from_index(index)
    }
    None => {
      let index = self.nodes.length()
      self.nodes.push(Some(node))
      NodeId::from_index(index)
    }
  }
}

///|
#inline(never)
fn dangling_node_msg(node : NodeId) -> String {
  "LayoutTree: dangling NodeId \{node.key()}"
}

///|
#inline(never)
fn[T] abort_dangling_node(node : NodeId) -> T {
  abort(dangling_node_msg(node))
}

///|
#inline
fn LayoutTree::require(self : LayoutTree, node : NodeId) -> LayoutNode {
  match self.nodes[node.key()] {
    Some(n) => n
    None => abort_dangling_node(node)
  }
}

///|
#inline
fn LayoutTree::set_parent(
  self : LayoutTree,
  node : NodeId,
  parent : NodeId?,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.parent = parent
    None => abort_dangling_node(node)
  }
}

///|
#inline
fn LayoutTree::set_last(
  self : LayoutTree,
  node : NodeId,
  last : (LayoutInput, LayoutOutput)?,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => {
      n.last = last
      n.cache.measure_modes = n.cache.measure_modes &
        NODE_LAST_SYNCED_CLEAR_MASK
    }
    None => abort_dangling_node(node)
  }
}

///|
/// `set_last(node, Some((inputs, output)))` that skips the tuple/`Some`
/// allocation when the node already records the same output object for an
/// equal input (the common re-layout cache-hit case).
fn LayoutTree::set_last_if_changed(
  self : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
  output : LayoutOutput,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => {
      match n.last {
        Some((li, lo)) if physical_equal(lo, output) &&
          (physical_equal(li, inputs) || layout_input_eq_nan_safe(li, inputs)) =>
          ()
        _ => n.last = Some((inputs, output))
      }
      n.cache.measure_modes = n.cache.measure_modes | NODE_FLAG_LAST_SYNCED
    }
    None => abort_dangling_node(node)
  }
}

///|
#inline
fn LayoutTree::get_last(
  self : LayoutTree,
  node : NodeId,
) -> (LayoutInput, LayoutOutput)? {
  match self.nodes[node.key()] {
    Some(n) => n.last
    None => abort_dangling_node(node)
  }
}

///|
#inline
fn LayoutTree::has_hoisted(self : LayoutTree, node : NodeId) -> Bool {
  match self.nodes[node.key()] {
    Some(n) => !n.hoisted.is_empty()
    None => abort_dangling_node(node)
  }
}

///|
#inline
fn LayoutTree::get_tag(self : LayoutTree, node : NodeId) -> UInt32? {
  match self.nodes[node.key()] {
    Some(n) => n.tag
    None => abort_dangling_node(node)
  }
}

///|
#inline
fn LayoutTree::set_queued(
  self : LayoutTree,
  node : NodeId,
  queued : Bool,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.queued = queued
    None => abort_dangling_node(node)
  }
}

///|
#inline(never)
fn LayoutTree::queue_boundary_if_needed(
  self : LayoutTree,
  node : NodeId,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) =>
      if !n.queued {
        n.queued = true
        self.dirty_boundaries.push(node)
      }
    None => abort(dangling_node_msg(node))
  }
}

///|
#inline(never)
fn LayoutTree::clear_hidden_node(self : LayoutTree, node : NodeId) -> Unit {
  match self.nodes[node.key()] {
    Some(entry) => {
      entry.clear_cache()
      entry.last = None
      entry.cache.measure_modes = entry.cache.measure_modes &
        NODE_LAST_SYNCED_CLEAR_MASK
      if !entry.hoisted.is_empty() {
        entry.hoisted = empty_node_id_arr
      }
      if !entry.paint_order.is_empty() {
        entry.paint_order = empty_node_id_arr
      }
    }
    None => abort(dangling_node_msg(node))
  }
}

///|
/// A new detached leaf.
pub fn LayoutTree::new_leaf(self : LayoutTree, style : LayoutStyle) -> NodeId {
  self.insert_node(LayoutNode::new(style, None))
}

///|
/// A new detached leaf measured with `context`.
pub fn LayoutTree::new_leaf_with_context(
  self : LayoutTree,
  style : LayoutStyle,
  context : LeafContext,
) -> NodeId {
  self.insert_node(LayoutNode::new(style, Some(context)))
}

///|
/// A new detached node holding `children` (must be detached).
pub fn LayoutTree::new_with_children(
  self : LayoutTree,
  style : LayoutStyle,
  children : ArrayView[NodeId],
) -> NodeId {
  let id = self.insert_node(LayoutNode::new(style, None))
  let arr = children.to_owned()
  for child in arr {
    self.set_parent(child, Some(id))
  }
  match self.nodes[id.key()] {
    Some(n) => n.children = arr
    None => abort(dangling_node_msg(id))
  }
  id
}

///|
/// `LayoutTree::set_tag` layout helper.
#inline(never)
pub fn LayoutTree::set_tag(
  self : LayoutTree,
  node : NodeId,
  tag : UInt32,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.tag = Some(tag)
    None => abort(dangling_node_msg(node))
  }
}

///|
fn LayoutTree::collect_subtree_ids(
  self : LayoutTree,
  root : NodeId,
  out : Map[NodeId, Bool],
) -> Unit {
  let stack : Array[NodeId] = [root]
  while stack.pop() is Some(cur) {
    out[cur] = true
    for k in self.children(cur) {
      stack.push(k)
    }
  }
}

///|
fn LayoutTree::purge_hoisted_in_ancestors(
  self : LayoutTree,
  start_ancestor : NodeId,
  detached_roots : ArrayView[NodeId],
) -> Unit {
  if detached_roots.is_empty() {
    return
  }
  let mut any_hoisted = false
  let mut scan : NodeId? = Some(start_ancestor)
  while scan is Some(cur) {
    if self.has_hoisted(cur) {
      any_hoisted = true
      break
    }
    scan = self.parent(cur)
  }
  if !any_hoisted {
    return
  }
  if detached_roots.length() == 1 && self.children(detached_roots[0]).is_empty() {
    let target = detached_roots[0]
    let mut at : NodeId? = Some(start_ancestor)
    while at is Some(cur) {
      let mut dirty = false
      let next = match self.nodes[cur.key()] {
        Some(anc) => {
          if !anc.hoisted.is_empty() {
            let before = anc.hoisted.length()
            anc.hoisted.retain(fn(h) { !(h == target) })
            if anc.hoisted.length() != before {
              if anc.hoisted.is_empty() {
                anc.hoisted = empty_node_id_arr
              }
              dirty = true
            }
          }
          anc.parent
        }
        None => abort(dangling_node_msg(cur))
      }
      if dirty {
        self.mark_dirty(cur)
      }
      at = next
    }
    return
  }
  let detached : Map[NodeId, Bool] = Map([])
  for r in detached_roots {
    self.collect_subtree_ids(r, detached)
  }
  let mut at : NodeId? = Some(start_ancestor)
  while at is Some(cur) {
    let mut dirty = false
    let next = match self.nodes[cur.key()] {
      Some(anc) => {
        if !anc.hoisted.is_empty() {
          let before = anc.hoisted.length()
          anc.hoisted.retain(fn(h) { !detached.contains(h) })
          if anc.hoisted.length() != before {
            if anc.hoisted.is_empty() {
              anc.hoisted = empty_node_id_arr
            }
            dirty = true
          }
        }
        anc.parent
      }
      None => abort(dangling_node_msg(cur))
    }
    if dirty {
      self.mark_dirty(cur)
    }
    at = next
  }
}

///|
/// Frees `node`, detaching it from its parent; children are left parentless.
pub fn LayoutTree::remove(self : LayoutTree, node : NodeId) -> Unit {
  let (parent_opt, queued, children) = match self.nodes[node.key()] {
    Some(n) => (n.parent, n.queued, n.children)
    None => abort(dangling_node_msg(node))
  }
  match parent_opt {
    Some(parent) => {
      match self.nodes[parent.key()] {
        Some(p) => {
          if !p.children.is_empty() {
            p.children.retain(fn(c) { !(c == node) })
          }
          if !p.paint_order.is_empty() {
            p.paint_order.retain(fn(c) { !(c == node) })
            if p.paint_order.is_empty() {
              p.paint_order = empty_node_id_arr
            }
          }
        }
        None => abort(dangling_node_msg(parent))
      }
      self.purge_hoisted_in_ancestors(parent, [node])
      self.mark_dirty(parent)
    }
    None => ()
  }
  if queued {
    self.dirty_boundaries.retain(fn(b) { !(b == node) })
  }
  self.nodes[node.key()] = None
  self.free.push(node.key())
  for child in children {
    self.set_parent(child, None)
  }
}

///|
/// `LayoutTree::style` layout helper.
#inline
pub fn LayoutTree::style(self : LayoutTree, node : NodeId) -> LayoutStyle {
  match self.nodes[node.key()] {
    Some(n) => n.style
    None => abort_dangling_node(node)
  }
}

///|
/// Mark `node` as a JSX holder: unstyled + one child ⇒ laid out through.
pub fn LayoutTree::set_holder(self : LayoutTree, node : NodeId) -> Unit {
  let parent_opt = match self.nodes[node.key()] {
    Some(n) => {
      if n.holder {
        return
      }
      n.holder = true
      n.unstyled = layout_style_is_unstyled(n.style)
      n.clear_cache()
      n.parent
    }
    None => abort_dangling_node(node)
  }
  match parent_opt {
    Some(parent) => self.mark_dirty(parent)
    None => ()
  }
}

///|
#inline
fn LayoutTree::through(self : LayoutTree, node : NodeId) -> Bool {
  match self.nodes[node.key()] {
    Some(n) => n.holder && n.unstyled && n.children.length() == 1
    None => abort_dangling_node(node)
  }
}

///|
/// What is laid out in `node`'s place (skip through holders).
pub fn LayoutTree::laid_out(self : LayoutTree, node : NodeId) -> NodeId {
  let mut at = node
  while self.through(at) {
    at = self.children(at)[0]
  }
  at
}

///|
fn LayoutTree::layout_parent(self : LayoutTree, node : NodeId) -> NodeId? {
  match self.parent(node) {
    None => None
    Some(p0) => {
      let mut parent = p0
      while self.through(parent) {
        match self.parent(parent) {
          None => return None
          Some(p) => parent = p
        }
      }
      Some(parent)
    }
  }
}

///|
/// `LayoutTree::set_style` layout helper.
pub fn LayoutTree::set_style(
  self : LayoutTree,
  node : NodeId,
  style : LayoutStyle,
) -> Unit {
  let parent_opt = match self.nodes[node.key()] {
    Some(n) => {
      if physical_equal(n.style, style) || n.style == style {
        return
      }
      if n.holder {
        n.unstyled = layout_style_is_unstyled(style)
      }
      n.style = style
      n.clear_cache()
      n.cache.measure_modes = (n.cache.measure_modes & 0xF8FF_FFFFU) |
        compute_node_style_flags(style)
      n.parent
    }
    None => abort(dangling_node_msg(node))
  }
  self.mark_stale(node)
  match parent_opt {
    Some(parent) => self.mark_dirty(parent)
    None => ()
  }
}

///|
/// `LayoutTree::set_node_context` layout helper.
#inline(never)
pub fn LayoutTree::set_node_context(
  self : LayoutTree,
  node : NodeId,
  context : LeafContext?,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.context = context
    None => abort(dangling_node_msg(node))
  }
  self.mark_dirty(node)
}

///|
/// Updates `node`'s leaf context without invalidating its cache or `measured`
/// history so `mark_content_dirty` can check `measures_as_before`.
#inline(never)
pub fn LayoutTree::update_context_only(
  self : LayoutTree,
  node : NodeId,
  context : LeafContext?,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.context = context
    None => abort(dangling_node_msg(node))
  }
}

///|
/// Return the remaining text relayout-boundary backoff skip count for `node`.
#inline(never)
pub fn LayoutTree::boundary_backoff(self : LayoutTree, node : NodeId) -> Int32 {
  match self.nodes[node.key()] {
    Some(n) => n.boundary_backoff
    None => abort(dangling_node_msg(node))
  }
}

///|
fn LayoutTree::set_boundary_backoff(
  self : LayoutTree,
  node : NodeId,
  skips : Int32,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.boundary_backoff = skips
    None => abort(dangling_node_msg(node))
  }
}

///|
fn LayoutTree::consume_boundary_backoff(
  self : LayoutTree,
  node : NodeId,
) -> Bool {
  match self.nodes[node.key()] {
    Some(n) => {
      let step = @TaffyKernel.boundary_backoff_consume(n.boundary_backoff)
      n.boundary_backoff = step.first
      step.last == 1
    }
    None => abort(dangling_node_msg(node))
  }
}

///|
/// Content-only dirtying (`measures_as_before`) with text relayout-boundary backoff:
/// if every cached measure input still produces the same output, only marks
/// `node` stale (no ancestor relayout) and returns `false`. On a miss, arms
/// `TEXT_BOUNDARY_BACKOFF` (`3`) skips so rapidly resizing text skips wasted
/// speculative re-measures on the next 3 ticks, calls `mark_dirty(node)`, and
/// returns `true`.
pub fn LayoutTree::mark_content_dirty(
  self : LayoutTree,
  node : NodeId,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Bool {
  if self.consume_boundary_backoff(node) {
    self.mark_dirty_inner(node, true)
    return true
  }
  if self.measures_as_before(node, measure) {
    self.mark_stale(node)
    false
  } else {
    self.set_boundary_backoff(node, TEXT_BOUNDARY_BACKOFF)
    self.mark_dirty_inner(node, true)
    true
  }
}

///|
/// `LayoutTree::reset_compute_count` layout helper.
pub fn LayoutTree::reset_compute_count(self : LayoutTree) -> Unit {
  self.compute_count = 0
}

///|
/// `LayoutTree::compute_count` layout helper.
pub fn LayoutTree::compute_count(self : LayoutTree) -> Int32 {
  self.compute_count
}

///|
/// `LayoutTree::get_node_context` layout helper.
#inline
pub fn LayoutTree::get_node_context(
  self : LayoutTree,
  node : NodeId,
) -> LeafContext? {
  match self.nodes[node.key()] {
    Some(n) => n.context
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::parent` layout helper.
#inline
pub fn LayoutTree::parent(self : LayoutTree, node : NodeId) -> NodeId? {
  match self.nodes[node.key()] {
    Some(n) => n.parent
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::children` layout helper.
#inline
pub fn LayoutTree::children(self : LayoutTree, node : NodeId) -> Array[NodeId] {
  match self.nodes[node.key()] {
    Some(n) => n.children
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::add_child` layout helper.
pub fn LayoutTree::add_child(
  self : LayoutTree,
  parent : NodeId,
  child : NodeId,
) -> Unit {
  let index = self.child_count(parent)
  self.insert_child_at_index(parent, index, child)
}

///|
/// `LayoutTree::insert_child_at_index` layout helper.
pub fn LayoutTree::insert_child_at_index(
  self : LayoutTree,
  parent : NodeId,
  index : Int32,
  child : NodeId,
) -> Unit {
  match self.parent(child) {
    Some(old_parent) => self.remove_child(old_parent, child)
    None => ()
  }
  self.set_parent(child, Some(parent))
  match self.nodes[parent.key()] {
    Some(p) =>
      if p.children.is_empty() {
        p.children = [child]
      } else {
        let idx = if index > p.children.length() {
          p.children.length()
        } else {
          index
        }
        p.children.insert(idx, child)
      }
    None => abort(dangling_node_msg(parent))
  }
  self.mark_dirty(parent)
  self.mark_stale(child)
}

///|
/// `LayoutTree::remove_child` layout helper.
pub fn LayoutTree::remove_child(
  self : LayoutTree,
  parent : NodeId,
  child : NodeId,
) -> Unit {
  match self.nodes[parent.key()] {
    Some(p) => {
      if !p.children.is_empty() {
        p.children.retain(fn(c) { !(c == child) })
      }
      if !p.paint_order.is_empty() {
        p.paint_order.retain(fn(c) { !(c == child) })
        if p.paint_order.is_empty() {
          p.paint_order = empty_node_id_arr
        }
      }
    }
    None => abort(dangling_node_msg(parent))
  }
  self.purge_hoisted_in_ancestors(parent, [child])
  self.set_parent(child, None)
  self.mark_dirty(parent)
}

///|
/// Replace `parent`'s children (detached nodes). Marks dirty.
pub fn LayoutTree::set_children(
  self : LayoutTree,
  parent : NodeId,
  children : ArrayView[NodeId],
) -> Unit {
  let old = self.children(parent)
  let arr = children.to_owned()
  if !old.is_empty() {
    if arr.is_empty() {
      match self.nodes[parent.key()] {
        Some(p) =>
          if !p.paint_order.is_empty() {
            p.paint_order = empty_node_id_arr
          }
        None => abort(dangling_node_msg(parent))
      }
      self.purge_hoisted_in_ancestors(parent, old)
    } else {
      let removed : Array[NodeId] = []
      if arr.length() <= 8 {
        for c in old {
          if !arr.contains(c) {
            removed.push(c)
          }
        }
      } else {
        let keep : Map[NodeId, Bool] = Map([])
        for c in arr {
          keep[c] = true
        }
        for c in old {
          if !keep.contains(c) {
            removed.push(c)
          }
        }
      }
      if !removed.is_empty() {
        match self.nodes[parent.key()] {
          Some(p) =>
            if !p.paint_order.is_empty() {
              if removed.length() <= 8 {
                p.paint_order.retain(fn(id) { !removed.contains(id) })
              } else {
                let rem_map : Map[NodeId, Bool] = Map([])
                for r in removed {
                  rem_map[r] = true
                }
                p.paint_order.retain(fn(id) { !rem_map.contains(id) })
              }
              if p.paint_order.is_empty() {
                p.paint_order = empty_node_id_arr
              }
            }
          None => abort(dangling_node_msg(parent))
        }
        self.purge_hoisted_in_ancestors(parent, removed)
      }
    }
  }
  for c in old {
    self.set_parent(c, None)
    self.mark_stale(c)
  }
  for c in arr {
    match self.parent(c) {
      Some(old_parent) if old_parent != parent =>
        self.remove_child(old_parent, c)
      _ => ()
    }
    self.set_parent(c, Some(parent))
    self.mark_stale(c)
  }
  match self.nodes[parent.key()] {
    Some(p) => p.children = if arr.is_empty() { empty_node_id_arr } else { arr }
    None => abort(dangling_node_msg(parent))
  }
  self.mark_dirty(parent)
}

///|
fn LayoutTree::mark_dirty_inner(
  self : LayoutTree,
  node : NodeId,
  bypass_self_boundary : Bool,
) -> Unit {
  self.mark_stale(node)
  let mut at : NodeId? = Some(node)
  let mut first = true
  for ;; {
    match at {
      None => return
      Some(n) => {
        self.cache_clear(n)
        let is_b = self.is_boundary(n)
        let backoff_consumed = if !(first && bypass_self_boundary) && is_b {
          self.consume_boundary_backoff(n)
        } else {
          false
        }
        if @TaffyKernel.dirty_walk_should_stop(
            first, bypass_self_boundary, is_b, backoff_consumed,
          ) {
          self.queue_boundary_if_needed(n)
          return
        }
        first = false
        at = self.parent(n)
      }
    }
  }
}

///|
/// Clear caches up to root or the first boundary (queued). Always marks stale.
pub fn LayoutTree::mark_dirty(self : LayoutTree, node : NodeId) -> Unit {
  self.mark_dirty_inner(node, false)
}

///|
#inline(never)
fn LayoutTree::set_unrounded(
  self : LayoutTree,
  node : NodeId,
  layout : LayoutBox,
) -> Unit {
  let changed = match self.nodes[node.key()] {
    Some(n) =>
      if n.unrounded != layout {
        n.unrounded = layout
        true
      } else {
        false
      }
    None => abort(dangling_node_msg(node))
  }
  if changed {
    self.mark_stale(node)
  }
}

///|
/// `LayoutTree::mark_stale` layout helper.
pub fn LayoutTree::mark_stale(self : LayoutTree, node : NodeId) -> Unit {
  let mut at : NodeId? = Some(node)
  for ;; {
    match at {
      None => return
      Some(n) =>
        at = match self.nodes[n.key()] {
          Some(entry) => {
            entry.stale = true
            entry.parent
          }
          None => abort(dangling_node_msg(n))
        }
    }
  }
}

///|
/// `LayoutTree::stale` layout helper.
#inline
pub fn LayoutTree::stale(self : LayoutTree, node : NodeId) -> Bool {
  match self.nodes[node.key()] {
    Some(n) => n.stale
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::emitted` layout helper.
#inline
pub fn LayoutTree::emitted(self : LayoutTree, node : NodeId) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.stale = false
    None => abort_dangling_node(node)
  }
}

///|
fn is_px_or_pct(d : Dimension) -> Bool {
  match d {
    Length(_) | Percent(_) => true
    _ => false
  }
}

///|
fn is_auto_or_px(d : Dimension) -> Bool {
  match d {
    Auto | Length(_) => true
    _ => false
  }
}

///|
/// Reports whether an absolutely positioned box's size and placement follow
/// from its own style alone.
fn placed_by_insets(style : LayoutStyle) -> Bool {
  let ins = style.inset
  style.width.is_fixed_length() &&
  style.height.is_fixed_length() &&
  style.aspect_ratio is None &&
  (is_px_or_pct(ins.left) || is_px_or_pct(ins.right)) &&
  (is_px_or_pct(ins.top) || is_px_or_pct(ins.bottom)) &&
  is_auto_or_px(style.min_width) &&
  is_auto_or_px(style.min_height) &&
  is_auto_or_px(style.max_width) &&
  is_auto_or_px(style.max_height)
}

///|
/// Relayout boundary check: either a fixed-size flex item whose used size
/// is determined by its own style alone (no grow, no container-dependent
/// min/max clamps, no aspect-ratio transfer; see
/// `@TaffyKernel.flex_boundary_eligible`) or an `Absolute` box placed by
/// insets.
fn LayoutTree::is_boundary(self : LayoutTree, node : NodeId) -> Bool {
  let style = match self.nodes[node.key()] {
    Some(n) => {
      if n.last is None {
        return false
      }
      n.style
    }
    None => abort(dangling_node_msg(node))
  }
  if style.position == Absolute {
    return style.display != DisplayNone && placed_by_insets(style)
  }
  match self.layout_parent(node) {
    None => false
    Some(parent_id) => {
      let parent = self.style(parent_id)
      let baseline_self = match style.align_self {
        Some(a) => a.is_baseline()
        None => false
      }
      @TaffyKernel.flex_boundary_eligible(
        parent.display == Flex,
        style.display == DisplayNone,
        style.position == Relative,
        style.width.is_fixed_length(),
        style.height.is_fixed_length(),
        style.flex_grow == 0.0,
        style.flex_shrink == 0.0,
        style.flex_basis == Auto,
        parent.align_items.is_baseline(),
        baseline_self,
        is_auto_or_px(style.min_width) &&
        is_auto_or_px(style.min_height) &&
        is_auto_or_px(style.max_width) &&
        is_auto_or_px(style.max_height),
        style.aspect_ratio is None,
      )
    }
  }
}

///|
/// Whether leaf `node` still measures as every stored input (caller dirties if false).
pub fn LayoutTree::measures_as_before(
  self : LayoutTree,
  node : NodeId,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Bool {
  let (measured_opt, ctx, style) = match self.nodes[node.key()] {
    Some(n) => (n.measured, n.context, n.style)
    None => abort(dangling_node_msg(node))
  }
  match measured_opt {
    None => false
    Some(measured) => {
      for pair in measured {
        let (input, output) = pair
        let again = measure(input, node, ctx, style)
        if again != output {
          return false
        }
      }
      true
    }
  }
}

///|
/// `LayoutTree::dirty` layout helper.
#inline
pub fn LayoutTree::dirty(self : LayoutTree, node : NodeId) -> Bool {
  match self.nodes[node.key()] {
    Some(n) => n.cache.is_empty()
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::unrounded_layout` layout helper.
#inline
pub fn LayoutTree::unrounded_layout(
  self : LayoutTree,
  node : NodeId,
) -> LayoutBox {
  match self.nodes[node.key()] {
    Some(n) => n.unrounded
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::detailed` layout helper.
#inline
pub fn LayoutTree::detailed(
  self : LayoutTree,
  node : NodeId,
) -> DetailedLayoutInfo {
  match self.nodes[node.key()] {
    Some(n) => n.detailed
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::set_detailed` layout helper.
#inline
pub fn LayoutTree::set_detailed(
  self : LayoutTree,
  node : NodeId,
  detailed : DetailedLayoutInfo,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.detailed = detailed
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::is_holder` layout helper.
#inline
pub fn LayoutTree::is_holder(self : LayoutTree, node : NodeId) -> Bool {
  match self.nodes[node.key()] {
    Some(n) => n.holder
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::dirty_boundary_count` layout helper.
pub fn LayoutTree::dirty_boundary_count(self : LayoutTree) -> Int32 {
  self.dirty_boundaries.length()
}

///|
/// `LayoutTree::hoisted` layout helper.
#inline
pub fn LayoutTree::hoisted(self : LayoutTree, node : NodeId) -> Array[NodeId] {
  match self.nodes[node.key()] {
    Some(n) => n.hoisted
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::clear_hoisted` layout helper.
#inline(never)
pub fn LayoutTree::clear_hoisted(self : LayoutTree, node : NodeId) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.hoisted = []
    None => abort(dangling_node_msg(node))
  }
}

///|
/// `LayoutTree::set_hoisted` layout helper.
#inline(never)
pub fn LayoutTree::set_hoisted(
  self : LayoutTree,
  node : NodeId,
  kids : ArrayView[NodeId],
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.hoisted = kids.to_owned()
    None => abort(dangling_node_msg(node))
  }
}

///|
/// `LayoutTree::sticky_range` layout helper.
#inline(never)
pub fn LayoutTree::sticky_range(
  self : LayoutTree,
  node : NodeId,
) -> ViewStickyRange? {
  match self.nodes[node.key()] {
    Some(n) => n.sticky_range
    None => abort(dangling_node_msg(node))
  }
}

///|
/// `LayoutTree::set_sticky_range` layout helper.
#inline(never)
pub fn LayoutTree::set_sticky_range(
  self : LayoutTree,
  node : NodeId,
  range : ViewStickyRange?,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.sticky_range = range
    None => abort(dangling_node_msg(node))
  }
}

///|
/// Mark `node` as an explicit sticky scrollport along the vertical or horizontal axis.
#inline(never)
pub fn LayoutTree::set_scrollport(
  self : LayoutTree,
  node : NodeId,
  horizontal : Bool,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => {
      n.scrollport = Some({ horizontal, })
      n.flags = { ..n.flags, is_scrollport: true, }
    }
    None => abort(dangling_node_msg(node))
  }
}

///|
/// Set consumer-neutral `NodeFlags` on `node` (scrollport & page-walk boundary).
#inline
pub fn LayoutTree::set_flags(
  self : LayoutTree,
  node : NodeId,
  flags : NodeFlags,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.flags = flags
    None => abort_dangling_node(node)
  }
}

///|
/// Return the `NodeFlags` currently set on `node`.
#inline
pub fn LayoutTree::flags(self : LayoutTree, node : NodeId) -> NodeFlags {
  match self.nodes[node.key()] {
    Some(n) => n.flags
    None => abort_dangling_node(node)
  }
}

///|
/// Clear any scrollport annotation on `node`.
#inline(never)
pub fn LayoutTree::clear_scrollport(self : LayoutTree, node : NodeId) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => {
      n.scrollport = None
      n.flags = { ..n.flags, is_scrollport: false, }
    }
    None => abort(dangling_node_msg(node))
  }
}

///|
/// `LayoutTree::scrollport` layout helper.
#inline(never)
pub fn LayoutTree::scrollport(
  self : LayoutTree,
  node : NodeId,
) -> ScrollPortInfo? {
  match self.nodes[node.key()] {
    Some(n) => n.scrollport
    None => abort(dangling_node_msg(node))
  }
}

///|
/// Walk parents for the nearest scrollport (Rust `sticky_scroller`). `None` at
/// root / no scrollport. Does not treat the tree root itself as a scroller.
pub fn LayoutTree::sticky_scroller(
  self : LayoutTree,
  node : NodeId,
) -> (NodeId, Bool)? {
  match self.parent(node) {
    None => None
    Some(start) => {
      let mut k : NodeId? = Some(start)
      while k is Some(cur) {
        match self.nodes[cur.key()] {
          Some(n) =>
            match n.scrollport {
              Some(sp) => return Some((cur, sp.horizontal))
              None =>
                // Kind::Scroll auto-detect (Rust sticky_scroller Kind::Scroll).
                // Horizontal defaults false until ScrollPortInfo / ScrollConfig lands.
                if n.flags.is_scrollport {
                  return Some((cur, false))
                } else {
                  k = n.parent
                }
            }
          None => abort(dangling_node_msg(cur))
        }
      }
      None
    }
  }
}

///|
/// Content-coordinate offset of `node` inside `view` along the scrollport axis
/// (Rust `offset_in`): sum unrounded origins on the walk up to `view`.
pub fn LayoutTree::sticky_offset_in_tree(
  self : LayoutTree,
  node : NodeId,
  view : NodeId,
  horizontal : Bool,
) -> Double? {
  let mut at = 0.0
  let mut k = node
  while k != view {
    let lay = self.unrounded_layout(k)
    let o = if horizontal { lay.x } else { lay.y }
    if o.is_nan() {
      return None
    }
    at = at + o
    match self.parent(k) {
      None => return None
      Some(p) => k = p
    }
  }
  Some(at)
}

///|
/// Parent content-box end along the axis, in `view` content coords (sticky
/// bound lite). Uses unrounded border box minus padding on the trailing edge.
pub fn LayoutTree::sticky_parent_bound(
  self : LayoutTree,
  sticky : NodeId,
  view : NodeId,
  horizontal : Bool,
) -> Double? {
  match self.parent(sticky) {
    None => None
    Some(parent) => {
      let at_parent = self.sticky_offset_in_tree(parent, view, horizontal)
      match at_parent {
        None => None
        Some(at_p) => {
          let play = self.unrounded_layout(parent)
          let pad = self.style(parent).padding
          let end = if horizontal {
            play.width - pad.right
          } else {
            play.height - pad.bottom
          }
          Some(at_p + end)
        }
      }
    }
  }
}

///|
/// Full sticky range against the real scrollport (no animated offset).
/// Returns `None` when not sticky, no scroller, or offset/bound missing.
pub fn LayoutTree::compute_sticky_range(
  self : LayoutTree,
  node : NodeId,
) -> ViewStickyRange? {
  let style = self.style(node)
  if !style.position.is_sticky() {
    return None
  }
  match self.sticky_scroller(node) {
    None => None
    Some((view, horizontal)) => {
      let vlay = self.unrounded_layout(view)
      let vstyle = self.style(view)
      let sp = vstyle.scroll_padding
      let sm = style.scroll_margin
      let (pad_lead, pad_trail) = if horizontal {
        (sp.left, sp.right)
      } else {
        (sp.top, sp.bottom)
      }
      let (mar_lead, mar_trail) = if horizontal {
        (sm.left, sm.right)
      } else {
        (sm.top, sm.bottom)
      }
      // scroll-padding insets the sticky viewing region (CSS scrollport pad).
      let viewport_raw = if horizontal { vlay.width } else { vlay.height }
      let viewport = (viewport_raw - pad_lead - pad_trail).max(0.0)
      match self.sticky_offset_in_tree(node, view, horizontal) {
        None => None
        Some(at) => {
          let lay = self.unrounded_layout(node)
          let size = if horizontal { lay.width } else { lay.height }
          match self.sticky_parent_bound(node, view, horizontal) {
            None => None
            Some(bound) => {
              // Content `at` relative to padded scrollport origin; scroll-margin
              // expands the sticky target (reduces travel / shifts start).
              let at_adj = at - pad_lead + mar_lead
              let bound_adj = bound - pad_lead - mar_trail
              oof_sticky_range(
                node.key(),
                horizontal,
                viewport,
                style.inset,
                at_adj,
                size,
                bound_adj,
              )
            }
          }
        }
      }
    }
  }
}

///|
/// Refresh sticky_range for `node` from scroller-walk (clears when not sticky /
/// no scrollport).
pub fn LayoutTree::refresh_sticky_range(
  self : LayoutTree,
  node : NodeId,
) -> Unit {
  self.set_sticky_range(node, self.compute_sticky_range(node))
}

///|
/// Cached paint order of `node`'s children (empty until refresh).
#inline(never)
pub fn LayoutTree::paint_order(
  self : LayoutTree,
  node : NodeId,
) -> Array[NodeId] {
  match self.nodes[node.key()] {
    Some(n) => n.paint_order
    None => abort(dangling_node_msg(node))
  }
}

///|
/// Recompute paint order for `parent`'s children (block+OOF siblings lite).
pub fn LayoutTree::refresh_paint_order(
  self : LayoutTree,
  parent : NodeId,
) -> Unit {
  let kids = self.children(parent)
  let order = stack_paint_order_walk(kids, fn(id) { self.style(id) })
  match self.nodes[parent.key()] {
    Some(pn) => pn.paint_order = order
    None => abort(dangling_node_msg(parent))
  }
}
