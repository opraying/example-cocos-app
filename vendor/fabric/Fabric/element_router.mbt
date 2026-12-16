///|
/// Headless control delivery & focus router (`ElementDeliveryRouter`):
/// Control registration, part ownership, property updates, and press/key/slider delivery.

///|
/// Semantic interactive control kind managed by `ElementDeliveryRouter`.
#derive(Eq, @debug.Debug)
pub(all) enum ElementControlKind {
  CtrlButton
  CtrlCheckbox
  CtrlSwitch
  CtrlRadio
  CtrlSlider
  CtrlTextField
  CtrlTab
  CtrlMenuItem
}

///|
/// Focus traversal direction along keyboard Tab order.
#derive(Eq, @debug.Debug)
pub(all) enum FocusMoveDir {
  FocusNext
  FocusPrev
}

///|
/// Typed property value passed to `ElementDeliveryRouter::set_prop`.
#derive(Eq, @debug.Debug)
pub(all) struct ElementPropValue {
  bool_val : Bool?
  num_val : Double?
  str_val : String?
}

///|
/// Construct a boolean `ElementPropValue`.
pub fn ElementPropValue::bool(v : Bool) -> ElementPropValue {
  { bool_val: Some(v), num_val: None, str_val: None, }
}

///|
/// Construct a numeric `ElementPropValue`.
pub fn ElementPropValue::num(v : Double) -> ElementPropValue {
  { bool_val: None, num_val: Some(v), str_val: None, }
}

///|
/// Construct a string `ElementPropValue`.
pub fn ElementPropValue::str(v : String) -> ElementPropValue {
  { bool_val: None, num_val: None, str_val: Some(v), }
}

///|
/// Retained semantic control state inside `ElementDeliveryRouter`.
pub(all) struct ElementInstance {
  id : Int32
  kind : ElementControlKind
  mut controlled : Bool
  mut disabled : Bool
  mut checked : Bool
  mut selected : Bool
  mut value : Double
  mut min_val : Double
  mut max_val : Double
  mut step : Double
  mut text : String
  mut edit_count : Int32
  mut composing : Bool
  mut selection_start : Int32
  mut selection_end : Int32
  mut focusable : Bool
  parts : Array[Int32]
}

///|
/// Per-node focusability and hierarchy record for Tab traversal.
pub(all) struct FocusNodeRecord {
  id : Int32
  mut parent : Int32
  mut focusable : Bool
  mut tab_index : Int32
  mut disabled : Bool
  mut hidden : Bool
  mut is_text_input : Bool
}

///|
/// Platform-neutral semantic control state machine and focus router.
pub struct ElementDeliveryRouter {
  controls : Map[Int32, ElementInstance]
  part_owners : Map[Int32, Int32]
  focus_nodes : Map[Int32, FocusNodeRecord]
  priv composing_nodes : Map[Int32, Bool]
  mount_order : Array[Int32]
  priv mut dead_mount_entries : Int32
  priv mut tombstone_ids : Map[Int32, Bool]?
  mut focused_id : Int32
  mut focus_visible : Bool
  mut pending_events : Array[GuestEvent]
}

///|
/// Create a new empty `ElementDeliveryRouter`.
pub fn ElementDeliveryRouter::new() -> ElementDeliveryRouter {
  {
    controls: Map([]),
    part_owners: Map([]),
    focus_nodes: Map([]),
    composing_nodes: Map([]),
    mount_order: [],
    dead_mount_entries: 0,
    tombstone_ids: None,
    focused_id: 0,
    focus_visible: false,
    pending_events: [],
  }
}

///|
fn ElementDeliveryRouter::compact_mount_order(
  self : ElementDeliveryRouter,
) -> Unit {
  if self.dead_mount_entries > 0 {
    self.mount_order.retain(fn(nid) { self.focus_nodes.contains(nid) })
    self.dead_mount_entries = 0
    self.tombstone_ids = None
  }
}

///|
/// Register a mounted view node in the focus hierarchy.
pub fn ElementDeliveryRouter::register_node(
  self : ElementDeliveryRouter,
  id : Int32,
  parent : Int32,
  kind : ViewKind,
) -> Unit {
  let is_input = kind == Input
  // `mount_order` and `focus_nodes` always hold the same ids (both written
  // here, both dropped by `remove_node` / `reset_for_reload`), so the map
  // answers membership in O(1) instead of a linear `mount_order` scan.
  let known = self.focus_nodes.contains(id)
  self.focus_nodes.set(id, {
    id,
    parent,
    focusable: is_input,
    tab_index: 0,
    disabled: false,
    hidden: false,
    is_text_input: is_input,
  })
  if !known {
    match self.tombstone_ids {
      Some(ts) => if ts.contains(id) { self.compact_mount_order() }
      None => ()
    }
    self.mount_order.push(id)
  }
}

///|
/// Update the parent node ID for `id`.
pub fn ElementDeliveryRouter::set_node_parent(
  self : ElementDeliveryRouter,
  id : Int32,
  parent : Int32,
) -> Unit {
  match self.focus_nodes.get(id) {
    Some(rec) => rec.parent = parent
    None => ()
  }
}

///|
/// Update focusability, `tab_index`, disabled, or hidden flags on node `id`.
pub fn ElementDeliveryRouter::set_node_focus_flags(
  self : ElementDeliveryRouter,
  id : Int32,
  focusable~ : Bool? = None,
  tab_index~ : Int32? = None,
  disabled~ : Bool? = None,
  hidden~ : Bool? = None,
) -> Unit {
  match self.focus_nodes.get(id) {
    None => ()
    Some(rec) => {
      match focusable {
        Some(v) => rec.focusable = v
        None => ()
      }
      match tab_index {
        Some(v) => rec.tab_index = v
        None => ()
      }
      match disabled {
        Some(v) => rec.disabled = v
        None => ()
      }
      match hidden {
        Some(v) => rec.hidden = v
        None => ()
      }
    }
  }
}

///|
/// Return `true` when node `id` can receive pointer or programmatic focus
/// (including `tabindex = -1` nodes skipped by keyboard Tab traversal).
pub fn ElementDeliveryRouter::is_focus_target(
  self : ElementDeliveryRouter,
  id : Int32,
) -> Bool {
  if id <= 1 {
    return false
  }
  match self.focus_nodes.get(id) {
    Some(rec) => rec.focusable && self.node_effectively_enabled(id)
    None => false
  }
}

///|
/// Remove node `id` from controls, part mappings, and focus tracking.
pub fn ElementDeliveryRouter::remove_node(
  self : ElementDeliveryRouter,
  id : Int32,
) -> Unit {
  self.controls.remove(id)
  self.part_owners.remove(id)
  let was_mounted = self.focus_nodes.contains(id)
  self.focus_nodes.remove(id)
  self.composing_nodes.remove(id)
  if was_mounted {
    if self.mount_order.length() <= 32 {
      self.mount_order.retain(x => x != id)
    } else {
      self.dead_mount_entries += 1
      let ts = match self.tombstone_ids {
        Some(m) => m
        None => {
          let m : Map[Int32, Bool] = Map([])
          self.tombstone_ids = Some(m)
          m
        }
      }
      ts.set(id, true)
      if self.dead_mount_entries >= 64 &&
        self.dead_mount_entries * 2 >= self.mount_order.length() {
        self.compact_mount_order()
      }
    }
  }
  if self.focused_id == id {
    self.focused_id = 0
  }
}

///|
/// Register a semantic interactive control root `id`.
pub fn ElementDeliveryRouter::register_control(
  self : ElementDeliveryRouter,
  id : Int32,
  kind : ElementControlKind,
  controlled~ : Bool = false,
  checked~ : Bool = false,
  selected~ : Bool = false,
  value~ : Double = 0.0,
  min_val~ : Double = 0.0,
  max_val~ : Double = 100.0,
  step~ : Double = 1.0,
  focusable~ : Bool = true,
) -> Unit {
  self.controls.set(id, {
    id,
    kind,
    controlled,
    disabled: false,
    checked,
    selected,
    value,
    min_val,
    max_val,
    step,
    text: "",
    edit_count: 0,
    composing: false,
    selection_start: 0,
    selection_end: 0,
    focusable,
    parts: [id],
  })
  self.part_owners.set(id, id)
  self.composing_nodes.remove(id)
  self.set_node_focus_flags(id, focusable=Some(focusable))
}

///|
/// Associate descendant part node `part_id` with owning control `root_id`.
pub fn ElementDeliveryRouter::attach_part(
  self : ElementDeliveryRouter,
  root_id : Int32,
  part_id : Int32,
) -> Unit {
  self.part_owners.set(part_id, root_id)
  self.composing_nodes.remove(part_id)
  match self.controls.get(root_id) {
    Some(c) => if !c.parts.contains(part_id) { c.parts.push(part_id) }
    None => ()
  }
}

///|
/// Return the owning semantic control ID for `node_id`, if any.
pub fn ElementDeliveryRouter::owner_of(
  self : ElementDeliveryRouter,
  node_id : Int32,
) -> Int32? {
  self.part_owners.get(node_id)
}

///|
/// Return `true` when focus is currently inside a text input / text field.
pub fn ElementDeliveryRouter::is_editing(self : ElementDeliveryRouter) -> Bool {
  if self.focused_id <= 0 {
    return false
  }
  match self.focus_nodes.get(self.focused_id) {
    Some(rec) if rec.is_text_input => return true
    _ => ()
  }
  match self.owner_of(self.focused_id) {
    Some(root) =>
      match self.controls.get(root) {
        Some(c) => c.kind == CtrlTextField
        None => false
      }
    None => false
  }
}

///|
/// Update a controlled or uncontrolled semantic property on control `id`.
pub fn ElementDeliveryRouter::set_prop(
  self : ElementDeliveryRouter,
  id : Int32,
  name : String,
  val : ElementPropValue,
) -> Bool {
  let root = self.owner_of(id).unwrap_or(id)
  let c = match self.controls.get(root) {
    Some(v) => v
    None => return false
  }
  match name {
    "checked" =>
      match val.bool_val {
        Some(b) => c.checked = b
        None => ()
      }
    "selected" =>
      match val.bool_val {
        Some(b) => c.selected = b
        None => ()
      }
    "disabled" =>
      match val.bool_val {
        Some(b) => {
          c.disabled = b
          self.set_node_focus_flags(root, disabled=Some(b))
        }
        None => ()
      }
    "value" => {
      match val.num_val {
        Some(n) => c.value = n.clamp(min=c.min_val, max=c.max_val)
        None => ()
      }
      match val.str_val {
        Some(s) => c.text = s
        None => ()
      }
    }
    "composing" =>
      match val.bool_val {
        Some(b) => c.composing = b
        None => ()
      }
    _ => return false
  }
  true
}

///|
/// Deliver a pointer/accessibility press to `node_id` (or its owning control).
pub fn ElementDeliveryRouter::deliver_press(
  self : ElementDeliveryRouter,
  node_id : Int32,
) -> Int32 {
  let root = match self.owner_of(node_id) {
    Some(r) => r
    None => return 0
  }
  let c = match self.controls.get(root) {
    Some(v) => v
    None => return 0
  }
  if c.disabled {
    return 0
  }
  match c.kind {
    CtrlButton => {
      self.pending_events.push(
        ComponentEvent(
          root_id=root,
          name="press",
          checked=None,
          number=None,
          string_val=None,
        ),
      )
      1
    }
    CtrlCheckbox | CtrlSwitch => {
      let next = !c.checked
      if !c.controlled {
        c.checked = next
      }
      self.pending_events.push(
        ComponentEvent(
          root_id=root,
          name="change",
          checked=Some(next),
          number=None,
          string_val=None,
        ),
      )
      1
    }
    CtrlRadio => {
      if !c.controlled {
        c.checked = true
      }
      self.pending_events.push(
        ComponentEvent(
          root_id=root,
          name="change",
          checked=Some(true),
          number=None,
          string_val=None,
        ),
      )
      1
    }
    CtrlTab | CtrlMenuItem => {
      if !c.controlled {
        c.selected = true
      }
      self.pending_events.push(
        ComponentEvent(
          root_id=root,
          name="select",
          checked=Some(true),
          number=None,
          string_val=None,
        ),
      )
      1
    }
    CtrlSlider | CtrlTextField => 0
  }
}
