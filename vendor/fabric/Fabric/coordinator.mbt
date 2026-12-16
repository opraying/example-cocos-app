///|
/// Unified Platform-Neutral `FabricCoordinator[D : ToolkitDriver]` composing
/// Scroll/VirtualList, Nav/Overlay, Keymap, ElementDeliveryRouter, and AX sync.

///|
/// Diagnostic summary returned by `FabricCoordinator::step_display_frame`.
#derive(Eq, @debug.Debug)
pub(all) struct DisplayFrameSummary {
  scrolls_active : Bool
  nav_active : Bool
  ax_updates : Int32
  wants_next_frame : Bool
  emitted_events : Int32
}

///|
const DENSE_PAGE_SHIFT : Int32 = 6

///|
const DENSE_PAGE_SIZE : Int32 = 64

///|
const DENSE_PAGE_MASK : Int32 = 63

///|
const DENSE_ID_LIMIT : Int32 = 4096

///|
priv struct CoordEmitSlot {
  mut transform : Transform2D
  mut opacity : Double
  mut emitted_frame : Rect
  mut has_emitted : Bool
  mut retiring : Bool
}

///|
/// Unified platform-neutral coordinator driving any `ToolkitDriver` implementation.
pub struct FabricCoordinator[D] {
  driver : D
  scrolls : ScrollAndVirtualList
  nav : NavAndOverlayController
  keymap : KeymapDispatcher
  elements : ElementDeliveryRouter
  ax : AxTreeSynchronizer
  node_kinds : Map[Int32, ViewKind]
  node_parents : Map[Int32, Int32]
  mut input_queue : Array[HostInputEvent]
  mut guest_events : Array[GuestEvent]
  mut hovered_node : Int32
  mut has_app_back_handler : Bool
  mut frame_seq : Int32
  priv mut last_input_config : (Int32, Int32, Int32)?
  priv dense_pages : Array[FixedArray[CoordEmitSlot?]?]
  priv mut sparse_slots : Map[Int32, CoordEmitSlot]?
  priv mut frame_mutations : Int32
  priv mut last_frame_quiet : Bool
  priv mut work_meter : WorkMeter?
}

///|
/// Compatibility alias for `FabricCoordinator[D]` during migration from `HostRing`.
pub type HostRing[D] = FabricCoordinator[D]

///|
/// Create a new `FabricCoordinator[D]` wrapping `driver`.
pub fn[D] FabricCoordinator::new(
  driver : D,
  reduce_motion~ : Bool = false,
  dev_reload_guard~ : Bool = false,
) -> FabricCoordinator[D] {
  let node_kinds : Map[Int32, ViewKind] = Map([])
  let node_parents : Map[Int32, Int32] = Map([])
  node_kinds.set(1, View)
  node_parents.set(1, 0)
  {
    driver,
    scrolls: ScrollAndVirtualList::new(),
    nav: NavAndOverlayController::new(reduce_motion~),
    keymap: KeymapDispatcher::new(dev_reload_guard~),
    elements: ElementDeliveryRouter::new(),
    ax: AxTreeSynchronizer::new(),
    node_kinds,
    node_parents,
    input_queue: [],
    guest_events: [],
    hovered_node: 0,
    has_app_back_handler: false,
    frame_seq: 0,
    last_input_config: None,
    dense_pages: [],
    sparse_slots: None,
    frame_mutations: 0,
    last_frame_quiet: true,
    work_meter: None,
  }
}

///|
fn new_coord_emit_slot() -> CoordEmitSlot {
  {
    transform: get_default_identity_transform(),
    opacity: 1.0,
    emitted_frame: get_default_zero_rect(),
    has_emitted: false,
    retiring: false,
  }
}

///|
fn[D] FabricCoordinator::get_slot(
  self : FabricCoordinator[D],
  id : Int32,
) -> CoordEmitSlot? {
  if id >= 0 && id < DENSE_ID_LIMIT {
    let pidx = (id >> DENSE_PAGE_SHIFT).to_int()
    if pidx < self.dense_pages.length() {
      match self.dense_pages[pidx] {
        Some(page) => page[(id & DENSE_PAGE_MASK).to_int()]
        None => None
      }
    } else {
      None
    }
  } else {
    match self.sparse_slots {
      Some(m) => m.get(id)
      None => None
    }
  }
}

///|
fn[D] FabricCoordinator::ensure_slot(
  self : FabricCoordinator[D],
  id : Int32,
) -> CoordEmitSlot {
  if id >= 0 && id < DENSE_ID_LIMIT {
    let pidx = (id >> DENSE_PAGE_SHIFT).to_int()
    let off = (id & DENSE_PAGE_MASK).to_int()
    if pidx < self.dense_pages.length() {
      match self.dense_pages[pidx] {
        Some(page) =>
          match page[off] {
            Some(slot) => return slot
            None => {
              let slot = new_coord_emit_slot()
              page[off] = Some(slot)
              return slot
            }
          }
        None => {
          let page : FixedArray[CoordEmitSlot?] = FixedArray::make(
            DENSE_PAGE_SIZE.to_int(),
            None,
          )
          let slot = new_coord_emit_slot()
          page[off] = Some(slot)
          self.dense_pages[pidx] = Some(page)
          return slot
        }
      }
    }
    while self.dense_pages.length() <= pidx {
      self.dense_pages.push(None)
    }
    let page : FixedArray[CoordEmitSlot?] = FixedArray::make(
      DENSE_PAGE_SIZE.to_int(),
      None,
    )
    let slot = new_coord_emit_slot()
    page[off] = Some(slot)
    self.dense_pages[pidx] = Some(page)
    slot
  } else {
    let m = match self.sparse_slots {
      Some(m) => m
      None => {
        let m : Map[Int32, CoordEmitSlot] = Map([])
        self.sparse_slots = Some(m)
        m
      }
    }
    match m.get(id) {
      Some(slot) => slot
      None => {
        let slot = new_coord_emit_slot()
        m.set(id, slot)
        slot
      }
    }
  }
}

///|
fn[D] FabricCoordinator::invalidate_emitted_slot(
  self : FabricCoordinator[D],
  id : Int32,
) -> Unit {
  match self.get_slot(id) {
    Some(slot) => slot.has_emitted = false
    None => ()
  }
}

///|
fn[D] FabricCoordinator::clear_node_slot(
  self : FabricCoordinator[D],
  id : Int32,
) -> Unit {
  if id >= 0 && id < DENSE_ID_LIMIT {
    let pidx = (id >> DENSE_PAGE_SHIFT).to_int()
    if pidx < self.dense_pages.length() {
      match self.dense_pages[pidx] {
        Some(page) => {
          let off = (id & DENSE_PAGE_MASK).to_int()
          match page[off] {
            Some(slot) =>
              if slot.retiring {
                slot.transform = get_default_identity_transform()
                slot.opacity = 1.0
                slot.emitted_frame = get_default_zero_rect()
                slot.has_emitted = false
              } else {
                page[off] = None
              }
            None => ()
          }
        }
        None => ()
      }
    }
  } else {
    match self.sparse_slots {
      Some(m) =>
        match m.get(id) {
          Some(slot) =>
            if slot.retiring {
              slot.transform = get_default_identity_transform()
              slot.opacity = 1.0
              slot.emitted_frame = get_default_zero_rect()
              slot.has_emitted = false
            } else {
              m.remove(id)
            }
          None => ()
        }
      None => ()
    }
  }
}

///|
/// Register whether the application intercepts hardware/system Back events.
pub fn[D] FabricCoordinator::set_app_back_handler(
  self : FabricCoordinator[D],
  on : Bool,
) -> Unit {
  self.has_app_back_handler = on
}

///|
/// Return the `PlatformKind` reported by the underlying `ToolkitDriver`.
pub fn[D : ToolkitDriver] FabricCoordinator::platform_kind(
  self : FabricCoordinator[D],
) -> PlatformKind {
  self.driver.platform_kind()
}

///|
/// Allocate and register a driver view node `id` of `kind`.
pub fn[D : ToolkitDriver] FabricCoordinator::create_node(
  self : FabricCoordinator[D],
  id : Int32,
  kind : ViewKind,
) -> Unit {
  self.node_kinds.set(id, kind)
  self.elements.register_node(id, 0, kind)
  self.frame_mutations += 1
  self.driver.create_node(id, kind)
}

///|
/// Allocate or reuse a pooled driver view for node `id` of `kind`.
/// Attempts `ToolkitDriver::reuse_recycled_node(id, kind)` first and falls back to
/// `ToolkitDriver::create_node(id, kind)` when the driver returns `false`.
/// Returns `true` if a recycled native view was reused, `false` if freshly created.
pub fn[D : ToolkitDriver] FabricCoordinator::create_or_reuse_node(
  self : FabricCoordinator[D],
  id : Int32,
  kind : ViewKind,
) -> Bool {
  self.node_kinds.set(id, kind)
  self.elements.register_node(id, 0, kind)
  self.frame_mutations += 1
  if self.driver.reuse_recycled_node(id, kind) {
    true
  } else {
    self.driver.create_node(id, kind)
    false
  }
}

///|
/// Mount `child` under `parent` before sibling `before` (`-1` appends).
pub fn[D : ToolkitDriver] FabricCoordinator::insert_node(
  self : FabricCoordinator[D],
  parent : Int32,
  child : Int32,
  before~ : Int32 = -1,
) -> Unit {
  let kind = self.node_kinds.get(child).unwrap_or(View)
  if self.node_parents.get(child) != Some(parent) {
    self.invalidate_emitted_slot(child)
  }
  self.node_parents.set(child, parent)
  self.elements.set_node_parent(child, parent)
  self.frame_mutations += 1
  self.driver.mount_node(parent, child, before)
  self.nav.on_inserted(parent, child, kind, self.driver)
  self.sync_sub_layout_commits()
}

///|
/// Unmount `id` without destroying it (optionally deferring removal for leave animation).
pub fn[D : ToolkitDriver] FabricCoordinator::remove_node(
  self : FabricCoordinator[D],
  id : Int32,
  animate_leave~ : Bool = false,
  scale_out~ : Bool = false,
) -> Unit {
  let deferred = self.nav.on_removing(
    id,
    false,
    animate_leave,
    scale_out,
    self.driver,
  )
  self.node_parents.remove(id)
  self.invalidate_emitted_slot(id)
  self.frame_mutations += 1
  if !deferred {
    self.driver.unmount_node(id, false)
  }
}

///|
fn[D] FabricCoordinator::detach_node_state(
  self : FabricCoordinator[D],
  id : Int32,
) -> Unit {
  self.node_parents.remove(id)
  self.node_kinds.remove(id)
  self.clear_node_slot(id)
  self.keymap.remove_node(id)
  self.elements.remove_node(id)
  self.ax.remove_node(id)
  self.scrolls.remove_node(id)
  self.nav.node_frames.remove(id)
  self.nav.overlays.retain(o => o.id != id)
  if self.hovered_node == id {
    self.hovered_node = 0
  }
}

///|
/// Unmount and permanently destroy node `id` across all parity subsystems.
pub fn[D : ToolkitDriver] FabricCoordinator::delete_node(
  self : FabricCoordinator[D],
  id : Int32,
  animate_leave~ : Bool = false,
  scale_out~ : Bool = false,
) -> Unit {
  let deferred = self.nav.on_removing(
    id,
    true,
    animate_leave,
    scale_out,
    self.driver,
  )
  self.detach_node_state(id)
  self.frame_mutations += 1
  if !deferred {
    self.driver.unmount_node(id, true)
  }
}

///|
/// Detach node `id` from all parity subsystems and offer its native view to
/// `ToolkitDriver::recycle_node(id, kind)` for pooling.
/// Falls back to `ToolkitDriver::unmount_node(id, true)` when the driver declines
/// recycling (returning `false`). Returns `true` when the driver accepted and
/// recycled the node.
pub fn[D : ToolkitDriver] FabricCoordinator::recycle_node(
  self : FabricCoordinator[D],
  id : Int32,
) -> Bool {
  if self.is_node_retiring(id) {
    return false
  }
  let kind = self.node_kinds.get(id).unwrap_or(View)
  let deferred = self.nav.on_removing(id, true, false, false, self.driver)
  self.detach_node_state(id)
  self.frame_mutations += 1
  if deferred {
    return false
  }
  if self.driver.recycle_node(id, kind) {
    true
  } else {
    self.driver.unmount_node(id, true)
    false
  }
}

///|
/// Unified frame + transform + opacity commit into `ToolkitDriver`, deduplicating
/// unchanged `(frame, transform, opacity)` triples across all platform drivers.
pub fn[D : ToolkitDriver] FabricCoordinator::set_layout_transform(
  self : FabricCoordinator[D],
  id : Int32,
  frame : Rect,
  transform : Transform2D,
  opacity : Double,
) -> Unit {
  let op = clamp_opacity(opacity)
  self.nav.record_node_frame(id, frame)
  self.scrolls.set_viewport(id, frame.w, frame.h)
  let slot = self.ensure_slot(id)
  if slot.has_emitted &&
    slot.opacity == op &&
    slot.emitted_frame == frame &&
    slot.transform == transform {
    return
  }
  slot.transform = transform
  slot.opacity = op
  slot.emitted_frame = frame
  slot.has_emitted = true
  self.frame_mutations += 1
  self.driver.apply_layout_and_transform(id, frame, transform, op)
}

///|
/// Commit layout `frame` for `id`, preserving its current transform and opacity.
pub fn[D : ToolkitDriver] FabricCoordinator::set_layout_frame(
  self : FabricCoordinator[D],
  id : Int32,
  frame : Rect,
) -> Unit {
  match self.get_slot(id) {
    Some(slot) =>
      self.set_layout_transform(id, frame, slot.transform, slot.opacity)
    None =>
      self.set_layout_transform(
        id,
        frame,
        get_default_identity_transform(),
        1.0,
      )
  }
}

///|
fn[D] FabricCoordinator::sync_sub_layout_commits(
  self : FabricCoordinator[D],
) -> Unit {
  if self.nav.layout_commits.length() > 0 {
    for item in self.nav.layout_commits {
      let (id, frame, tr, op) = item
      if self.node_kinds.contains(id) {
        let slot = self.ensure_slot(id)
        slot.transform = tr
        slot.opacity = op
        slot.emitted_frame = frame
        slot.has_emitted = true
      }
    }
    self.nav.layout_commits.clear()
  }
  if self.scrolls.layout_commits.length() > 0 {
    for item in self.scrolls.layout_commits {
      let (id, frame, tr, op) = item
      let slot = self.ensure_slot(id)
      slot.transform = tr
      slot.opacity = op
      slot.emitted_frame = frame
      slot.has_emitted = true
    }
    self.scrolls.layout_commits.clear()
  }
}

///|
/// Apply a `ViewPropsPatch` to node `id`, synchronizing focusability/hidden state.
pub fn[D : ToolkitDriver] FabricCoordinator::patch_props(
  self : FabricCoordinator[D],
  id : Int32,
  patch : ViewPropsPatch,
) -> Unit {
  match patch.focusable {
    Some(f) => {
      let (foc, ti) = unpack_focusable_patch(f)
      self.elements.set_node_focus_flags(
        id,
        focusable=Some(foc),
        tab_index=Some(ti),
      )
    }
    None => ()
  }
  match patch.hidden {
    Some(h) => self.elements.set_node_focus_flags(id, hidden=Some(h))
    None => ()
  }
  match patch.scroll {
    Some(s) => self.scrolls.set_scroll_style(id, s)
    None => ()
  }
  match patch.touch_action {
    Some(ta) => self.scrolls.set_touch_action(id, ta)
    None => ()
  }
  if !patch.is_empty() {
    self.frame_mutations += 1
  }
  self.driver.patch_node_props(id, patch)
}

///|
/// Register a `ScrollViewState` and initialize its viewport from any recorded frame.
pub fn[D] FabricCoordinator::register_scroll(
  self : FabricCoordinator[D],
  state : ScrollViewState,
) -> Unit {
  self.scrolls.register_scroll(state)
  match self.nav.node_frames.get(state.id) {
    Some(f) if state.viewport_w == 0.0 && state.viewport_h == 0.0 =>
      self.scrolls.set_viewport(state.id, f.w, f.h)
    _ => ()
  }
}

///|
/// Register a `VirtualListState` and initialize its viewport from any recorded frame.
pub fn[D] FabricCoordinator::register_list(
  self : FabricCoordinator[D],
  list : VirtualListState,
) -> Unit {
  self.scrolls.register_list(list)
  match self.nav.node_frames.get(list.list_id) {
    Some(f) => self.scrolls.set_viewport(list.list_id, f.w, f.h)
    None => ()
  }
}

///|
/// Compile and install root-level keyboard shortcuts.
pub fn[D : ToolkitDriver] FabricCoordinator::set_root_keymap(
  self : FabricCoordinator[D],
  specs : Array[KeyBindingSpec],
) -> Array[String] {
  let errs = self.keymap.set_root_keymap(specs, self.driver.platform_kind())
  self.sync_input_config()
  errs
}

///|
/// Compile and install node-scoped keyboard shortcuts on `owner_id`.
pub fn[D : ToolkitDriver] FabricCoordinator::set_scoped_keymap(
  self : FabricCoordinator[D],
  owner_id : Int32,
  specs : Array[KeyBindingSpec],
) -> Array[String] {
  let errs = self.keymap.set_scoped_keymap(
    owner_id,
    specs,
    self.driver.platform_kind(),
  )
  self.sync_input_config()
  errs
}

///|
/// Open an overlay layer and synchronize modal/sheet focus trapping.
pub fn[D : ToolkitDriver] FabricCoordinator::open_overlay(
  self : FabricCoordinator[D],
  entry : OverlayEntry,
) -> Unit {
  self.invalidate_emitted_slot(entry.id)
  self.frame_mutations += 1
  self.nav.open_overlay(entry, self.driver)
  self.sync_overlay_focus_trap()
}

///|
/// Close overlay `id` with `reason` and restore any trapped focus scope.
pub fn[D : ToolkitDriver] FabricCoordinator::close_overlay(
  self : FabricCoordinator[D],
  id : Int32,
  reason~ : OpenChangeReason = Programmatic,
) -> Bool {
  self.invalidate_emitted_slot(id)
  let closed = self.nav.dismiss_overlay(id, reason, self.driver)
  if closed {
    self.frame_mutations += 1
  }
  self.sync_overlay_focus_trap()
  closed
}

///|
/// Update the desired accessibility attributes of node `id`.
pub fn[D] FabricCoordinator::set_ax_node(
  self : FabricCoordinator[D],
  id : Int32,
  spec : AxDesired,
) -> Unit {
  self.ax.set_node(id, spec)
}

///|
/// Enqueue a semantic guest event directly into the outgoing event queue.
pub fn[D] FabricCoordinator::push_guest_event(
  self : FabricCoordinator[D],
  ev : GuestEvent,
) -> Unit {
  self.guest_events.push(ev)
}

///|
fn[D : ToolkitDriver] FabricCoordinator::sync_input_config(
  self : FabricCoordinator[D],
) -> Unit {
  let cfg = (
    self.elements.focused_id,
    self.nav.active_focus_scope,
    self.keymap.active_binding_count(),
  )
  if self.last_input_config == Some(cfg) {
    return
  }
  self.last_input_config = Some(cfg)
  self.driver.configure_input_and_focus(cfg.0, cfg.1, cfg.2)
}

///|
fn[D : ToolkitDriver] FabricCoordinator::sync_overlay_focus_trap(
  self : FabricCoordinator[D],
) -> Unit {
  // No overlays: `resolve_focus_trap` would return `(active_focus_scope, None)`
  // without side effects, so skip it (and its per-frame closure) entirely.
  if self.nav.overlays.is_empty() {
    self.sync_input_config()
    return
  }
  let (scope, move_to) = self.nav.resolve_focus_trap(self.elements.focused_id, scope_id => {
    self.elements.tab_stops(scope_root=scope_id).get(0)
  })
  match move_to {
    Some(target) => {
      let km_count = self.keymap.active_binding_count()
      ignore(
        self.elements.focus_node(
          target,
          visible=true,
          focus_scope=scope,
          keymap_count=km_count,
          self.driver,
        ),
      )
      self.last_input_config = Some((self.elements.focused_id, scope, km_count))
    }
    None => self.sync_input_config()
  }
}

///|
/// Canonical single display-frame tick: inputs -> scrolls -> nav/overlays -> AX -> events.
pub fn[D : ToolkitDriver] FabricCoordinator::step_display_frame(
  self : FabricCoordinator[D],
  now_ms : Double,
) -> DisplayFrameSummary {
  self.frame_seq += 1
  self.process_inputs(now_ms)
  let scrolls_active = self.scrolls.tick_scrolls(now_ms, self.driver)
  let nav_active = self.nav.tick_nav(now_ms, self.driver)
  self.sync_sub_layout_commits()
  self.nav.tick_tooltips(self.hovered_node, now_ms, self.driver)
  self.sync_overlay_focus_trap()
  let ax_updates = self.ax.flush(self.driver)
  let wants_next_frame = scrolls_active || nav_active
  self.driver.request_display_frame(wants_next_frame, now_ms)

  let before_len = self.guest_events.length()
  self.flush_sub_events()
  let emitted_events = self.guest_events.length() - before_len

  let quiet = !scrolls_active &&
    !nav_active &&
    ax_updates == 0 &&
    emitted_events == 0 &&
    self.frame_mutations == 0
  self.last_frame_quiet = quiet
  self.frame_mutations = 0
  match self.work_meter {
    Some(m) => if quiet { m.record_quiet_frame() }
    None => ()
  }

  { scrolls_active, nav_active, ax_updates, wants_next_frame, emitted_events, }
}

///|
/// Move `src` into `dst`, keeping `src`'s capacity (no fresh array per frame
/// when a subsystem has nothing to report).
fn move_guest_events(dst : Array[GuestEvent], src : Array[GuestEvent]) -> Unit {
  if src.length() > 0 {
    dst.append(src)
    src.clear()
  }
}

///|
fn[D] FabricCoordinator::flush_sub_events(self : FabricCoordinator[D]) -> Unit {
  move_guest_events(self.guest_events, self.scrolls.pending_events)
  move_guest_events(self.guest_events, self.nav.pending_events)
  move_guest_events(self.guest_events, self.elements.pending_events)
  move_guest_events(self.guest_events, self.ax.pending_events)
}

///|
/// Drain all accumulated semantic `GuestEvent`s from the coordinator and subsystems.
pub fn[D] FabricCoordinator::take_guest_events(
  self : FabricCoordinator[D],
) -> Array[GuestEvent] {
  self.flush_sub_events()
  let out = self.guest_events
  self.guest_events = []
  out
}

///|
/// Clear all retained runtime state across subsystems for hot-reload.
pub fn[D] FabricCoordinator::reset_for_reload(
  self : FabricCoordinator[D],
) -> Unit {
  self.scrolls.reset()
  self.nav.reset()
  self.keymap.root = []
  self.keymap.scoped.clear()
  self.keymap.errors = []
  self.elements.controls.clear()
  self.elements.part_owners.clear()
  self.elements.focus_nodes.clear()
  self.elements.composing_nodes.clear()
  self.elements.mount_order.clear()
  self.elements.dead_mount_entries = 0
  self.elements.tombstone_ids = None
  self.elements.focused_id = 0
  self.elements.focus_visible = false
  self.elements.pending_events = []
  self.ax.desired.clear()
  self.ax.applied.clear()
  self.ax.dirty.clear()
  self.ax.pending_events = []
  self.node_kinds.clear()
  self.node_parents.clear()
  self.dense_pages.clear()
  self.sparse_slots = None
  self.node_kinds.set(1, View)
  self.node_parents.set(1, 0)
  self.input_queue.clear()
  self.guest_events.clear()
  self.hovered_node = 0
  self.has_app_back_handler = false
  self.frame_seq = 0
  self.last_input_config = None
  self.frame_mutations = 0
  self.last_frame_quiet = true
}
