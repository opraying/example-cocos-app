///|
/// Live Accessibility Tree Synchronizer (`AxTreeSynchronizer`):
/// - Computes effective role (`resolve_ax_role`: Text / Image / Button / Group / None)
/// - Applies text-like label->value split & range/checkable formatting
/// - Diffs against per-node `AxAppliedSnapshot` so unchanged nodes make 0 driver calls
/// - Emits minimal `AxChangeKind` notifications only on subsequent spoken changes
/// - Handles polite/assertive live-region announcements & `activate` press fallback.

///|
/// Desired accessibility attributes authored on a shadow node.
pub(all) struct AxDesired {
  kind : ViewKind
  explicit_role : AxRole
  label : String
  hint : String
  identifier : String
  disabled : Bool
  selected : Bool
  expanded : Int32
  busy : Bool
  checked : Int32
  pressed : Int32
  current : Int32
  value : AxValue
  level : Int32
  live_region : Int32
  focusable : Int32
  accessible : Bool?
  hidden : Bool
  pressable : Bool
  has_custom_ax_action : Bool
  actions : Array[AxActionSpec]
}

///|
/// Construct a default `AxDesired` record for `kind`.
pub fn AxDesired::default(kind~ : ViewKind = View) -> AxDesired {
  {
    kind,
    explicit_role: AxNone,
    label: "",
    hint: "",
    identifier: "",
    disabled: false,
    selected: false,
    expanded: -1,
    busy: false,
    checked: -1,
    pressed: -1,
    current: -1,
    value: AxNoValue,
    level: -1,
    live_region: 0,
    focusable: -1,
    accessible: None,
    hidden: false,
    pressable: false,
    has_custom_ax_action: false,
    actions: [],
  }
}

///|
/// Convert a Holt `AX_ROLE_*` numeric wire ordinal into `AxRole`.
pub fn AxRole::from_holt_ordinal(role : Int32) -> AxRole {
  match role {
    0 => AxNone
    1 | 5 | 6 => AxButton
    4 => AxImage
    7 => AxText
    8 | 21 => AxSlider
    9 => AxHeader
    11 | 45 => AxAlertDialog
    12 => AxCheckbox
    13 => AxTextField
    14 | 15 => AxMenu
    16 | 41 | 42 => AxMenuItem
    17 => AxProgressBar
    18 => AxRadio
    22 => AxSwitch
    23 => AxTab
    27 | 34 | 39 => AxList
    35 => AxOption
    40 => AxTreeItem
    44 => AxDialog
    46 => AxTooltip
    19 | 24 | 26 | 28 | 29 | 30 | 31 | 32 | 33 | 36 | 37 | 38 => AxGroup
    _ => AxView
  }
}

///|
/// Resolve the effective `AxRole` from an `AxDesired` specification.
pub fn resolve_ax_role(d : AxDesired) -> AxRole {
  if d.explicit_role != AxNone {
    return d.explicit_role
  }
  match d.kind {
    Text => AxText
    Image => if d.label.length() > 0 { AxImage } else { AxNone }
    Input => AxTextField
    List => AxList
    Modal => AxDialog
    _ =>
      if d.accessible == Some(false) {
        AxNone
      } else if d.pressable {
        AxButton
      } else if d.label.length() > 0 || d.accessible == Some(true) {
        AxGroup
      } else {
        AxNone
      }
  }
}

///|
/// Return `true` for text-like accessibility roles (`AxText`, `AxHeader`, `AxOption`, `AxTreeItem`).
pub fn ax_role_is_text_like(role : AxRole) -> Bool {
  match role {
    AxText | AxHeader | AxOption | AxTreeItem => true
    _ => false
  }
}

///|
/// Return `true` for checkable/toggleable accessibility roles.
pub fn ax_role_is_checkable(role : AxRole) -> Bool {
  match role {
    AxCheckbox | AxSwitch | AxRadio | AxMenuItem | AxTab | AxButton => true
    _ => false
  }
}

///|
/// Return `true` for range accessibility roles (`AxSlider`, `AxProgressBar`).
pub fn ax_role_is_range(role : AxRole) -> Bool {
  match role {
    AxSlider | AxProgressBar => true
    _ => false
  }
}

///|
fn ax_actions_fingerprint(actions : Array[AxActionSpec]) -> String {
  let sb = StringBuilder()
  for a in actions {
    sb.write_string(a.name)
    sb.write_char('\t')
    sb.write_string(a.label)
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
fn spec_ax_label_and_value(
  role : AxRole,
  label : String,
  raw_value : AxValue,
  checked : Int32,
  pressed : Int32,
) -> (String, AxValue) {
  if ax_role_is_range(role) {
    match raw_value {
      AxRangeValue(..) => return (label, raw_value)
      AxNumberValue(n) =>
        return (label, AxRangeValue(now=n, min=None, max=None))
      _ => ()
    }
  }
  let check_val = if role == AxButton && pressed >= 0 {
    pressed
  } else {
    checked
  }
  if ax_role_is_checkable(role) && check_val >= 0 {
    return (label, AxNumberValue(check_val.to_double()))
  }
  if ax_role_is_text_like(role) {
    let val_text = match raw_value {
      AxTextValue(s) => s
      _ => ""
    }
    let merged = if label.length() == 0 {
      val_text
    } else if val_text.length() == 0 {
      label
    } else {
      label + ", " + val_text
    }
    if merged.length() == 0 {
      return ("", AxNoValue)
    } else {
      return ("", AxTextValue(merged))
    }
  }
  if !(raw_value is AxNoValue) {
    (label, raw_value)
  } else if pressed >= 0 {
    (label, AxNumberValue(pressed.to_double()))
  } else if checked >= 0 {
    (label, AxNumberValue(checked.to_double()))
  } else {
    (label, AxNoValue)
  }
}

///|
/// Last applied accessibility snapshot cached per node for zero-redundancy diffing.
#derive(Eq, @debug.Debug)
pub(all) struct AxAppliedSnapshot {
  element_on : Bool
  role : AxRole
  label : String
  hint : String
  identifier : String
  disabled : Bool
  selected : Bool
  expanded : Int32
  busy : Bool
  checked : Int32
  pressed : Int32
  current : Int32
  value : AxValue
  level : Int32
  live_region : Int32
  focusable : Int32
  hidden : Bool
  actions_fp : String
}

///|
fn compute_change_kinds(
  prev : AxAppliedSnapshot,
  next : AxAppliedSnapshot,
) -> Array[AxChangeKind] {
  let out : Array[AxChangeKind] = []
  if next.value != prev.value ||
    next.checked != prev.checked ||
    next.pressed != prev.pressed {
    out.push(AxValueChanged)
  }
  let prev_sel = prev.selected || prev.current >= 0
  let next_sel = next.selected || next.current >= 0
  if next_sel != prev_sel {
    out.push(AxSelectedChanged)
  }
  if next.expanded != prev.expanded && next.expanded >= 0 {
    if next.expanded > 0 {
      out.push(AxExpandedChanged)
    } else {
      out.push(AxCollapsedChanged)
    }
  }
  out
}

///|
/// Platform-neutral accessibility tree differ & live-region announcer.
pub struct AxTreeSynchronizer {
  desired : Map[Int32, AxDesired]
  applied : Map[Int32, AxAppliedSnapshot]
  dirty : Array[Int32]
  mut sync_calls : Int32
  mut skipped_calls : Int32
  mut pending_events : Array[GuestEvent]
}

///|
/// Create a new empty `AxTreeSynchronizer`.
pub fn AxTreeSynchronizer::new() -> AxTreeSynchronizer {
  {
    desired: Map([]),
    applied: Map([]),
    dirty: [],
    sync_calls: 0,
    skipped_calls: 0,
    pending_events: [],
  }
}

///|
/// Update the desired accessibility attributes of `id` and mark it dirty.
pub fn AxTreeSynchronizer::set_node(
  self : AxTreeSynchronizer,
  id : Int32,
  spec : AxDesired,
) -> Unit {
  self.desired.set(id, spec)
  let n = self.dirty.length()
  if n == 0 || (self.dirty[n - 1] != id && !self.dirty.contains(id)) {
    self.dirty.push(id)
  }
}

///|
/// Remove all tracked accessibility state for `id`.
pub fn AxTreeSynchronizer::remove_node(
  self : AxTreeSynchronizer,
  id : Int32,
) -> Unit {
  self.desired.remove(id)
  self.applied.remove(id)
  self.dirty.retain(x => x != id)
}

///|
/// Queue a screen-reader announcement (`live_region`: 1=polite, 2=assertive).
pub fn AxTreeSynchronizer::announce(
  self : AxTreeSynchronizer,
  text : String,
  live_region~ : Int32 = 2,
) -> Unit {
  if text.length() > 0 {
    self.pending_events.push(AxAnnouncement(text~, live_region~))
  }
}

///|
/// Return `true` when screen-reader `activate` should fall back to semantic press.
pub fn AxTreeSynchronizer::activate_is_press(
  self : AxTreeSynchronizer,
  id : Int32,
) -> Bool {
  match self.desired.get(id) {
    Some(d) => !d.has_custom_ax_action && d.pressable
    None => false
  }
}

///|
/// Handle an accessibility action; returns `true` if the caller should route a press.
pub fn AxTreeSynchronizer::handle_ax_action(
  self : AxTreeSynchronizer,
  id : Int32,
  action_name : String,
) -> Bool {
  if action_name == "activate" && self.activate_is_press(id) {
    return true
  }
  self.pending_events.push(AxActionEvent(id~, name=action_name))
  false
}

///|
fn[D : ToolkitDriver] AxTreeSynchronizer::flush_one(
  self : AxTreeSynchronizer,
  id : Int32,
  driver : D,
) -> Int32 {
  let d = match self.desired.get(id) {
    Some(v) => v
    None => return 0
  }
  let role = resolve_ax_role(d)
  let element_on = role != AxNone && !d.hidden
  let (resolved_label, resolved_value) = spec_ax_label_and_value(
    role,
    d.label,
    d.value,
    d.checked,
    d.pressed,
  )
  let actions_fp = ax_actions_fingerprint(d.actions)
  let next : AxAppliedSnapshot = {
    element_on,
    role,
    label: resolved_label,
    hint: d.hint,
    identifier: d.identifier,
    disabled: d.disabled,
    selected: d.selected,
    expanded: d.expanded,
    busy: d.busy,
    checked: d.checked,
    pressed: d.pressed,
    current: d.current,
    value: resolved_value,
    level: d.level,
    live_region: d.live_region,
    focusable: d.focusable,
    hidden: d.hidden,
    actions_fp,
  }
  match self.applied.get(id) {
    Some(prev) => {
      if prev == next {
        self.skipped_calls += 1
        return 0
      }
      let changes = compute_change_kinds(prev, next)
      self.applied.set(id, next)
      self.sync_calls += 1
      if next.live_region > 0 && next.value != prev.value {
        match next.value {
          AxTextValue(t) if t.length() > 0 =>
            self.announce(t, live_region=next.live_region)
          _ => ()
        }
      }
      driver.sync_ax_node(id, {
        element_on: next.element_on,
        role: next.role,
        label: next.label,
        hint: next.hint,
        identifier: next.identifier,
        disabled: next.disabled,
        selected: next.selected,
        expanded: next.expanded,
        busy: next.busy,
        checked: next.checked,
        pressed: next.pressed,
        current: next.current,
        value: next.value,
        level: next.level,
        live_region: next.live_region,
        focusable: next.focusable,
        hidden: next.hidden,
        actions: d.actions,
        changes,
      })
      1
    }
    None => {
      self.applied.set(id, next)
      self.sync_calls += 1
      driver.sync_ax_node(id, {
        element_on: next.element_on,
        role: next.role,
        label: next.label,
        hint: next.hint,
        identifier: next.identifier,
        disabled: next.disabled,
        selected: next.selected,
        expanded: next.expanded,
        busy: next.busy,
        checked: next.checked,
        pressed: next.pressed,
        current: next.current,
        value: next.value,
        level: next.level,
        live_region: next.live_region,
        focusable: next.focusable,
        hidden: next.hidden,
        actions: d.actions,
        changes: [],
      })
      1
    }
  }
}

///|
/// Diff all dirty AX nodes against `applied` snapshots and emit minimal
/// `ToolkitDriver::sync_ax_node` updates.
pub fn[D : ToolkitDriver] AxTreeSynchronizer::flush(
  self : AxTreeSynchronizer,
  driver : D,
) -> Int32 {
  let n = self.dirty.length()
  if n == 0 {
    return 0
  }
  if n == 1 {
    let id = self.dirty[0]
    self.dirty.clear()
    return self.flush_one(id, driver)
  }
  let ids = self.dirty.copy()
  self.dirty.clear()
  let mut emitted = 0
  for id in ids {
    emitted += self.flush_one(id, driver)
  }
  emitted
}

///|
/// Drain pending accessibility `GuestEvent`s.
pub fn AxTreeSynchronizer::take_events(
  self : AxTreeSynchronizer,
) -> Array[GuestEvent] {
  let out = self.pending_events
  self.pending_events = []
  out
}
