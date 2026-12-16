///|
/// Unit tests (`native+js`) for `ViewRecyclePool`, `ToolkitDriver` defaulted recycle hooks,
/// and `FabricCoordinator::{create_or_reuse_node, recycle_node}`.

///|
priv struct MinimalNonRecyclingDriver {
  mut created : Int32
  mut destroyed : Int32
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn platform_kind(
  _self,
) {
  MacOS
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn create_node(
  self,
  _id,
  _kind,
) {
  self.created += 1
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn mount_node(
  _self,
  _parent,
  _child,
  _before,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn unmount_node(
  self,
  _id,
  destroy,
) {
  if destroy {
    self.destroyed += 1
  }
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn patch_node_props(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn apply_layout_and_transform(
  _self,
  _id,
  _frame,
  _transform,
  _opacity,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn measure_text(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  (32.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn viewport_metrics(
  _self,
) {
  (800.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn set_scroll_state(
  _self,
  _id,
  _ox,
  _oy,
  _zoom,
  _cw,
  _ch,
  _ia,
  _iv,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn apply_nav_layer(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn present_overlay(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _focus_scope,
  _keymap_active_count,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn sync_ax_node(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for MinimalNonRecyclingDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

///|
priv struct PooledTestDriver {
  pool : @Fabric.ViewRecyclePool
  live : Map[Int32, Int32]
  mut next_native_handle : Int32
  mut native_allocs : Int32
  mut native_destroys : Int32
  mut reused_bindings : Int32
}

///|
fn PooledTestDriver::new(
  max_per_kind~ : Int32 = 8,
  policy~ : @Fabric.RecyclePolicy = Lifo,
) -> PooledTestDriver {
  {
    pool: @Fabric.ViewRecyclePool::new(max_per_kind~, policy~),
    live: Map([]),
    next_native_handle: 1,
    native_allocs: 0,
    native_destroys: 0,
    reused_bindings: 0,
  }
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn platform_kind(_self) {
  MacOS
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn create_node(
  self,
  id,
  _kind,
) {
  let handle = self.next_native_handle
  self.next_native_handle += 1
  self.native_allocs += 1
  self.live.set(id, handle)
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn mount_node(
  _self,
  _parent,
  _child,
  _before,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn unmount_node(
  self,
  id,
  destroy,
) {
  if destroy && self.live.contains(id) {
    self.live.remove(id)
    self.native_destroys += 1
  }
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn recycle_node(
  self,
  id,
  kind,
) {
  match self.live.get(id) {
    Some(handle) => {
      self.live.remove(id)
      match self.pool.recycle(kind, handle) {
        Some(_evicted_handle) => self.native_destroys += 1
        None => ()
      }
      true
    }
    None => false
  }
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn reuse_recycled_node(
  self,
  id,
  kind,
) {
  match self.pool.acquire(kind) {
    Some(handle) => {
      self.live.set(id, handle)
      self.reused_bindings += 1
      true
    }
    None => false
  }
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn patch_node_props(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn apply_layout_and_transform(
  _self,
  _id,
  _frame,
  _transform,
  _opacity,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn measure_text(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  (32.0, 16.0)
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn viewport_metrics(_self) {
  (800.0, 600.0, 2.0)
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn set_scroll_state(
  _self,
  _id,
  _ox,
  _oy,
  _zoom,
  _cw,
  _ch,
  _ia,
  _iv,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn apply_nav_layer(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn present_overlay(
  _self,
  _op,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _focus_scope,
  _keymap_active_count,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn sync_ax_node(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for PooledTestDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

///|
test "ViewRecyclePool enforces per-kind isolation, LIFO vs LRU reuse, cap eviction, and stats" {
  // 1. LIFO reuse + LRU overflow eviction
  let lifo = @Fabric.ViewRecyclePool::new(max_per_kind=3, policy=Lifo)
  assert_eq(lifo.policy(), Lifo)
  assert_eq(lifo.acquire(View), None)
  assert_eq(lifo.misses(), 1L)
  assert_eq(lifo.hits(), 0L)
  assert_eq(lifo.hit_rate(), 0.0)

  assert_eq(lifo.recycle(View, 10), None)
  assert_eq(lifo.recycle(View, 20), None)
  assert_eq(lifo.recycle(View, 30), None)
  assert_eq(lifo.recycle(Text, 100), None)
  assert_eq(lifo.pooled_count(kind=View), 3)
  assert_eq(lifo.pooled_count(kind=Text), 1)
  assert_eq(lifo.pooled_count(), 4)

  // Duplicate recycle of oldest (10) promotes it to MRU without eviction.
  assert_eq(lifo.recycle(View, 10), None)
  assert_eq(lifo.evictions(), 0L)
  assert_eq(lifo.pooled_count(kind=View), 3)

  // Overflow evicts 20 (the true LRU entry), keeping [30, 10, 40].
  assert_eq(lifo.recycle(View, 40), Some(20))
  assert_eq(lifo.evictions(), 1L)
  assert_eq(lifo.pooled_count(kind=View), 3)

  // LIFO pops newest first: 40 -> 10 -> 30 -> None
  assert_eq(lifo.acquire(View), Some(40))
  assert_eq(lifo.acquire(View), Some(10))
  assert_eq(lifo.acquire(View), Some(30))
  assert_eq(lifo.acquire(View), None)
  assert_eq(lifo.acquire(Text), Some(100))

  let st = lifo.stats()
  assert_eq(st.hits, 4L)
  assert_eq(st.misses, 2L)
  assert_eq(st.evictions, 1L)
  assert_eq(st.pooled, 0)
  assert_true((st.hit_rate - 4.0 / 6.0).abs() < 1.0e-9)

  // 2. LRU reuse pops oldest first + dynamic per-kind cap shrink & zero-cap eviction
  let lru = @Fabric.ViewRecyclePool::new(max_per_kind=3, policy=Lru)
  assert_eq(lru.recycle(Image, 1), None)
  assert_eq(lru.recycle(Image, 2), None)
  assert_eq(lru.recycle(Image, 3), None)
  assert_eq(lru.recycle(Image, 4), Some(1))
  assert_eq(lru.acquire(Image), Some(2))
  assert_eq(lru.acquire(Image), Some(3))
  assert_eq(lru.acquire(Image), Some(4))

  // Disable pooling for WebView via set_max_for_kind(WebView, 0)
  assert_eq(lru.recycle(WebView, 500), None)
  assert_eq(lru.recycle(WebView, 501), None)
  let evicted_wv = lru.set_max_for_kind(WebView, 0)
  assert_eq(evicted_wv, [500, 501])
  assert_eq(lru.max_per_kind(WebView), 0)
  assert_eq(lru.recycle(WebView, 502), Some(502))
  assert_eq(lru.pooled_count(kind=WebView), 0)

  // Remove specific ID & drain_all
  assert_eq(lru.recycle(View, 70), None)
  assert_eq(lru.recycle(View, 71), None)
  assert_eq(lru.recycle(View, 72), None)
  assert_true(lru.remove(View, 71))
  assert_false(lru.remove(View, 999))
  let drained = lru.drain_all()
  assert_eq(drained, [(View, 70), (View, 72)])
  assert_eq(lru.pooled_count(), 0)
  lru.reset_stats()
  assert_eq(lru.hits(), 0L)
  assert_eq(lru.misses(), 0L)
  assert_eq(lru.evictions(), 0L)
}

///|
test "ToolkitDriver default recycle hooks are non-breaking and PooledTestDriver eliminates churn in 1000-row scroll" {
  // 1. Existing 14-method driver without recycle overrides compiles and defaults to false.
  let min_drv : MinimalNonRecyclingDriver = { created: 0, destroyed: 0, }
  let as_dyn : &@Fabric.ToolkitDriver = min_drv
  assert_false(as_dyn.recycle_node(10, View))
  assert_false(as_dyn.reuse_recycled_node(10, View))

  let min_coord = @Fabric.FabricCoordinator::new(min_drv)
  assert_false(min_coord.create_or_reuse_node(2, View))
  min_coord.insert_node(1, 2)
  assert_false(min_coord.recycle_node(2))
  assert_eq(min_drv.created, 1)
  assert_eq(min_drv.destroyed, 1)

  // 2. Recycling driver backed by ViewRecyclePool scrolling 1,000 rows with a 20-row window.
  let pooled_drv = PooledTestDriver::new(max_per_kind=24, policy=Lifo)
  let coord = @Fabric.FabricCoordinator::new(pooled_drv)
  let window = 20
  for row in 0..<window {
    let view_id = 100 + row * 2
    let text_id = 101 + row * 2
    assert_false(coord.create_or_reuse_node(view_id, View))
    assert_false(coord.create_or_reuse_node(text_id, Text))
    coord.insert_node(1, view_id)
    coord.insert_node(view_id, text_id)
  }
  assert_eq(pooled_drv.native_allocs, 40)

  // Scroll 980 more rows: retire oldest row into pool, reuse immediately for entering row.
  let mut reused_count = 0
  for row in window..<1000 {
    let old_row = row - window
    let old_view = 100 + old_row * 2
    let old_text = 101 + old_row * 2
    assert_true(coord.recycle_node(old_text))
    assert_true(coord.recycle_node(old_view))

    let new_view = 100 + row * 2
    let new_text = 101 + row * 2
    if coord.create_or_reuse_node(new_view, View) {
      reused_count += 1
    }
    if coord.create_or_reuse_node(new_text, Text) {
      reused_count += 1
    }
    coord.insert_node(1, new_view)
    coord.insert_node(new_view, new_text)
  }

  // Zero additional OS view allocations or destroys across all 980 scrolled rows.
  assert_eq(reused_count, 1960)
  assert_eq(pooled_drv.native_allocs, 40)
  assert_eq(pooled_drv.native_destroys, 0)
  assert_eq(pooled_drv.reused_bindings, 1960)
  assert_eq(pooled_drv.pool.hits(), 1960L)
  assert_eq(pooled_drv.pool.misses(), 40L)
  assert_eq(pooled_drv.pool.evictions(), 0L)
  assert_true(pooled_drv.pool.hit_rate() > 0.97)
}
