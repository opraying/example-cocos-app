///|
/// Declarative system tray, menu tree, event wire codec, and multi-display
/// specification model for `Tray` / `Window` (`native+js`, zero FFI).

///|
/// Structured errors raised by tray menu validation, lookup, or JSON codecs.
#derive(Eq, Debug)
pub(all) suberror TrayError {
  EmptyItemId
  DuplicateItemId(String)
  InvalidAccelerator(String)
  InvalidRadioGroup(String)
  InvalidJson(String)
  ItemNotFound(String)
}

///|
pub extend TrayError with Eq::{equal, not_equal}

///|
pub extend TrayError with @debug.Debug::{to_repr}

///|
pub extend TrayError with Show::{to_string, output}

///|
pub impl Show for TrayError with fn output(self, logger) {
  let msg = match self {
    EmptyItemId => "EmptyItemId"
    DuplicateItemId(s) => "DuplicateItemId(\{s})"
    InvalidAccelerator(s) => "InvalidAccelerator(\{s})"
    InvalidRadioGroup(s) => "InvalidRadioGroup(\{s})"
    InvalidJson(s) => "InvalidJson(\{s})"
    ItemNotFound(s) => "ItemNotFound(\{s})"
  }
  logger.write_string(msg)
}

///|
/// System tray indicator visibility/attention state.
#derive(Eq, Debug)
pub(all) enum TrayStatus {
  Active
  Attention
  Passive
}

///|
pub extend TrayStatus with Eq::{equal, not_equal}

///|
pub extend TrayStatus with @debug.Debug::{to_repr}

///|
pub fn TrayStatus::to_wire_string(self : TrayStatus) -> String {
  match self {
    Active => "active"
    Attention => "attention"
    Passive => "passive"
  }
}

///|
pub fn TrayStatus::from_wire_string(s : String) -> TrayStatus raise TrayError {
  match trim_and_lower_ascii(s) {
    "active" => Active
    "attention" => Attention
    "passive" => Passive
    _ => raise InvalidJson("Invalid TrayStatus: \{s}")
  }
}

///|
/// Kind-specific payload of a declarative `TrayMenuItem`.
#derive(Eq, Debug)
pub(all) enum TrayMenuItemKind {
  Normal
  Checkbox(checked~ : Bool)
  Radio(checked~ : Bool, group~ : Int32)
  Separator
  Submenu(children~ : Array[TrayMenuItem])
}

///|
pub extend TrayMenuItemKind with Eq::{equal, not_equal}

///|
pub extend TrayMenuItemKind with @debug.Debug::{to_repr}

///|
/// A declarative menu entry in a system tray popup menu.
#derive(Eq, Debug)
pub(all) struct TrayMenuItem {
  id : String
  label : String
  enabled : Bool
  accelerator : String?
  kind : TrayMenuItemKind
}

///|
pub extend TrayMenuItem with Eq::{equal, not_equal}

///|
pub extend TrayMenuItem with @debug.Debug::{to_repr}

///|
pub fn TrayMenuItem::normal(
  id : String,
  label : String,
  enabled~ : Bool = true,
  accelerator~ : String? = None,
) -> TrayMenuItem {
  { id, label, enabled, accelerator, kind: Normal, }
}

///|
pub fn TrayMenuItem::checkbox(
  id : String,
  label : String,
  checked~ : Bool = false,
  enabled~ : Bool = true,
  accelerator~ : String? = None,
) -> TrayMenuItem {
  { id, label, enabled, accelerator, kind: Checkbox(checked~), }
}

///|
pub fn TrayMenuItem::radio(
  id : String,
  label : String,
  group~ : Int32,
  checked~ : Bool = false,
  enabled~ : Bool = true,
  accelerator~ : String? = None,
) -> TrayMenuItem {
  { id, label, enabled, accelerator, kind: Radio(checked~, group~), }
}

///|
pub fn TrayMenuItem::separator(id~ : String = "") -> TrayMenuItem {
  { id, label: "", enabled: false, accelerator: None, kind: Separator, }
}

///|
pub fn TrayMenuItem::submenu(
  id : String,
  label : String,
  children : Array[TrayMenuItem],
  enabled~ : Bool = true,
) -> TrayMenuItem {
  { id, label, enabled, accelerator: None, kind: Submenu(children~), }
}

///|
/// Declarative specification for a platform system tray icon.
#derive(Eq, Debug)
pub(all) struct TraySpec {
  id : String
  title : String
  tooltip : String
  icon_name : String?
  status : TrayStatus
  menu : Array[TrayMenuItem]
}

///|
pub extend TraySpec with Eq::{equal, not_equal}

///|
pub extend TraySpec with @debug.Debug::{to_repr}

///|
/// Inbound events emitted by platform tray hosts toward the guest/app.
#derive(Eq, Debug)
pub(all) enum TrayEvent {
  Click(item_id~ : String, checked~ : Bool?)
  TrayActivate(x~ : Double, y~ : Double)
  TraySecondaryActivate(x~ : Double, y~ : Double)
  ContextMenu(x~ : Double, y~ : Double)
}

///|
pub extend TrayEvent with Eq::{equal, not_equal}

///|
pub extend TrayEvent with @debug.Debug::{to_repr}

///|
fn is_ascii_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn trim_ascii(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut start = 0
  while start < chars.length() && is_ascii_ws(chars[start]) {
    start += 1
  }
  let mut end = chars.length()
  while end > start && is_ascii_ws(chars[end - 1]) {
    end -= 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn trim_and_lower_ascii(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut start = 0
  while start < chars.length() && is_ascii_ws(chars[start]) {
    start += 1
  }
  let mut end = chars.length()
  while end > start && is_ascii_ws(chars[end - 1]) {
    end -= 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    let ch = chars[i]
    let code = ch.to_int()
    if code >= 65 && code <= 90 {
      sb.write_char(Int32::unsafe_to_char(code + 32))
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn validate_menu_level(
  items : Array[TrayMenuItem],
  seen_ids : Map[String, Bool],
) -> Unit raise TrayError {
  let radio_checked_groups : Map[Int32, Bool] = Map([])
  for item in items {
    match item.kind {
      Separator =>
        if item.id != "" {
          if seen_ids.contains(item.id) {
            raise DuplicateItemId(item.id)
          }
          seen_ids.set(item.id, true)
        }
      _ => {
        if trim_ascii(item.id) == "" {
          raise EmptyItemId
        }
        if seen_ids.contains(item.id) {
          raise DuplicateItemId(item.id)
        }
        seen_ids.set(item.id, true)
        match item.accelerator {
          Some(acc) =>
            ignore(@hotkeys.parse_accelerator(acc)) catch {
              err => raise InvalidAccelerator(err.to_string())
            }
          None => ()
        }
        match item.kind {
          Radio(checked~, group~) => {
            if group < 0 {
              raise InvalidRadioGroup(
                "Radio group must be >= 0 for item \{item.id}",
              )
            }
            if checked {
              if radio_checked_groups.contains(group) {
                raise InvalidRadioGroup(
                  "Multiple checked radio items in group \{group}",
                )
              }
              radio_checked_groups.set(group, true)
            }
          }
          Submenu(children~) => validate_menu_level(children, seen_ids)
          _ => ()
        }
      }
    }
  }
}

///|
/// Validates a declarative tray menu tree: non-empty IDs on interactive items,
/// globally unique IDs across nested submenus, valid accelerator syntax, and
/// at most one checked item per radio group per level.
pub fn validate_tray_menu(items : Array[TrayMenuItem]) -> Unit raise TrayError {
  validate_menu_level(items, Map([]))
}

///|
/// Looks up a `TrayMenuItem` anywhere inside a nested menu tree by `id`.
pub fn find_tray_item(
  items : Array[TrayMenuItem],
  id : String,
) -> TrayMenuItem? {
  for item in items {
    if item.id == id {
      return Some(item)
    }
    match item.kind {
      Submenu(children~) =>
        match find_tray_item(children, id) {
          Some(found) => return Some(found)
          None => ()
        }
      _ => ()
    }
  }
  None
}

///|
fn collect_item_ids(items : Array[TrayMenuItem], out : Array[String]) -> Unit {
  for item in items {
    if item.id != "" {
      out.push(item.id)
    }
    match item.kind {
      Submenu(children~) => collect_item_ids(children, out)
      _ => ()
    }
  }
}

///|
/// Returns all non-empty item IDs in pre-order traversal.
pub fn flatten_tray_item_ids(items : Array[TrayMenuItem]) -> Array[String] {
  let out : Array[String] = []
  collect_item_ids(items, out)
  out
}

///|
fn try_toggle_level(
  items : Array[TrayMenuItem],
  target_id : String,
) -> (Array[TrayMenuItem], Bool, Bool?) {
  let mut matched = false
  let mut radio_group = -1
  let mut result_checked : Bool? = None
  for item in items {
    if item.id == target_id {
      matched = true
      match item.kind {
        Checkbox(checked~) => result_checked = Some(!checked)
        Radio(group~, ..) => {
          radio_group = group
          result_checked = Some(true)
        }
        _ => ()
      }
      break
    }
  }
  if matched {
    let updated : Array[TrayMenuItem] = []
    for item in items {
      if item.id == target_id {
        let new_kind = match item.kind {
          Checkbox(checked~) => Checkbox(checked=!checked)
          Radio(group~, ..) => Radio(checked=true, group~)
          other => other
        }
        updated.push({ ..item, kind: new_kind, })
      } else if radio_group >= 0 {
        match item.kind {
          Radio(group~, ..) if group == radio_group =>
            updated.push({ ..item, kind: Radio(checked=false, group~), })
          _ => updated.push(item)
        }
      } else {
        updated.push(item)
      }
    }
    return (updated, true, result_checked)
  }
  let updated : Array[TrayMenuItem] = []
  let mut found = false
  for item in items {
    if !found {
      match item.kind {
        Submenu(children~) => {
          let (next_children, sub_found, sub_checked) = try_toggle_level(
            children, target_id,
          )
          if sub_found {
            found = true
            result_checked = sub_checked
            updated.push({ ..item, kind: Submenu(children=next_children), })
          } else {
            updated.push(item)
          }
        }
        _ => updated.push(item)
      }
    } else {
      updated.push(item)
    }
  }
  (updated, found, result_checked)
}

///|
/// Returns an updated menu tree after toggling `id` (`Checkbox` flips
/// `checked`; `Radio` activates `id` and unchecks siblings in the same group;
/// `Normal` returns `None`).
pub fn toggle_tray_item(
  items : Array[TrayMenuItem],
  id : String,
) -> (Array[TrayMenuItem], Bool?) raise TrayError {
  let (next_items, found, next_checked) = try_toggle_level(items, id)
  if !found {
    raise ItemNotFound(id)
  }
  (next_items, next_checked)
}

///|
fn try_set_enabled_level(
  items : Array[TrayMenuItem],
  target_id : String,
  enabled : Bool,
) -> (Array[TrayMenuItem], Bool) {
  let out : Array[TrayMenuItem] = []
  let mut found = false
  for item in items {
    if item.id == target_id {
      found = true
      out.push({ ..item, enabled, })
    } else if !found {
      match item.kind {
        Submenu(children~) => {
          let (next_children, sub_found) = try_set_enabled_level(
            children, target_id, enabled,
          )
          if sub_found {
            found = true
            out.push({ ..item, kind: Submenu(children=next_children), })
          } else {
            out.push(item)
          }
        }
        _ => out.push(item)
      }
    } else {
      out.push(item)
    }
  }
  (out, found)
}

///|
/// Updates the `enabled` state of item `id` anywhere in the menu tree.
pub fn set_tray_item_enabled(
  items : Array[TrayMenuItem],
  id : String,
  enabled : Bool,
) -> Array[TrayMenuItem] raise TrayError {
  let (next_items, found) = try_set_enabled_level(items, id, enabled)
  if !found {
    raise ItemNotFound(id)
  }
  next_items
}

// ============================================================================
// JSON Wire Codecs
// ============================================================================

///|
fn parse_json_root(json_str : String) -> Json raise TrayError {
  @json.parse(json_str) catch {
    err => raise InvalidJson("JSON parse error: \{err}")
  }
}

///|
fn req_string_field(
  obj : Map[String, Json],
  key : String,
) -> String raise TrayError {
  match obj.get(key) {
    Some(String(s)) => s
    _ => raise InvalidJson("Missing or non-string field '\{key}'")
  }
}

///|
fn opt_string_field(
  obj : Map[String, Json],
  key : String,
) -> String? raise TrayError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ => raise InvalidJson("Expected string or null for field '\{key}'")
  }
}

///|
fn opt_bool_field(
  obj : Map[String, Json],
  key : String,
  default : Bool,
) -> Bool raise TrayError {
  match obj.get(key) {
    None | Some(Null) => default
    Some(True) => true
    Some(False) => false
    _ => raise InvalidJson("Expected boolean for field '\{key}'")
  }
}

///|
fn req_number_field(
  obj : Map[String, Json],
  key : String,
) -> Double raise TrayError {
  match obj.get(key) {
    Some(Number(n, ..)) => n
    _ => raise InvalidJson("Missing or non-number field '\{key}'")
  }
}

///|
fn opt_int_field(
  obj : Map[String, Json],
  key : String,
  default : Int32,
) -> Int32 raise TrayError {
  match obj.get(key) {
    None | Some(Null) => default
    Some(Number(n, ..)) => {
      let i = n.to_int()
      if i.to_double() != n {
        raise InvalidJson("Expected integer for field '\{key}'")
      }
      i
    }
    _ => raise InvalidJson("Expected integer for field '\{key}'")
  }
}

///|
fn decode_menu_item(j : Json) -> TrayMenuItem raise TrayError {
  let obj = match j {
    Object(m) => m
    _ => raise InvalidJson("TrayMenuItem must be a JSON object")
  }
  let kind_str = match opt_string_field(obj, "type") {
    Some(s) => trim_and_lower_ascii(s)
    None =>
      match opt_string_field(obj, "kind") {
        Some(s) => trim_and_lower_ascii(s)
        None => "normal"
      }
  }
  if kind_str == "separator" {
    let id = match opt_string_field(obj, "id") {
      Some(s) => s
      None => ""
    }
    return TrayMenuItem::separator(id~)
  }
  let id = req_string_field(obj, "id")
  let label = match opt_string_field(obj, "label") {
    Some(s) => s
    None => ""
  }
  let enabled = opt_bool_field(obj, "enabled", true)
  let accelerator = opt_string_field(obj, "accelerator")
  let kind : TrayMenuItemKind = match kind_str {
    "normal" => Normal
    "checkbox" => Checkbox(checked=opt_bool_field(obj, "checked", false))
    "radio" =>
      Radio(
        checked=opt_bool_field(obj, "checked", false),
        group=opt_int_field(obj, "group", 0),
      )
    "submenu" => {
      let arr = match obj.get("submenu") {
        Some(Array(xs)) => xs
        _ =>
          match obj.get("children") {
            Some(Array(xs)) => xs
            _ =>
              raise InvalidJson(
                "Submenu item '\{id}' requires 'submenu' or 'children' array",
              )
          }
      }
      let children : Array[TrayMenuItem] = []
      for child_json in arr {
        children.push(decode_menu_item(child_json))
      }
      Submenu(children~)
    }
    _ => raise InvalidJson("Unknown tray menu item kind: \{kind_str}")
  }
  { id, label, enabled, accelerator, kind, }
}

///|
/// Parses a JSON array of declarative tray menu items and validates the tree.
pub fn parse_tray_menu_json(
  json_str : String,
) -> Array[TrayMenuItem] raise TrayError {
  let root = parse_json_root(json_str)
  let arr = match root {
    Array(xs) => xs
    Object(obj) =>
      match obj.get("items") {
        Some(Array(xs)) => xs
        _ =>
          raise InvalidJson(
            "Tray menu JSON must be an array or object with 'items' array",
          )
      }
    _ => raise InvalidJson("Tray menu JSON must be an array")
  }
  let items : Array[TrayMenuItem] = []
  for elem in arr {
    items.push(decode_menu_item(elem))
  }
  validate_tray_menu(items)
  items
}

///|
fn encode_menu_item(item : TrayMenuItem) -> Json {
  let obj : Map[String, Json] = Map([])
  match item.kind {
    Separator => {
      obj.set("type", Json::string("separator"))
      if item.id != "" {
        obj.set("id", Json::string(item.id))
      }
    }
    Normal => {
      obj.set("id", Json::string(item.id))
      obj.set("label", Json::string(item.label))
      obj.set("type", Json::string("normal"))
      obj.set("enabled", Json::boolean(item.enabled))
      match item.accelerator {
        Some(acc) => obj.set("accelerator", Json::string(acc))
        None => ()
      }
    }
    Checkbox(checked~) => {
      obj.set("id", Json::string(item.id))
      obj.set("label", Json::string(item.label))
      obj.set("type", Json::string("checkbox"))
      obj.set("enabled", Json::boolean(item.enabled))
      obj.set("checked", Json::boolean(checked))
      match item.accelerator {
        Some(acc) => obj.set("accelerator", Json::string(acc))
        None => ()
      }
    }
    Radio(checked~, group~) => {
      obj.set("id", Json::string(item.id))
      obj.set("label", Json::string(item.label))
      obj.set("type", Json::string("radio"))
      obj.set("enabled", Json::boolean(item.enabled))
      obj.set("checked", Json::boolean(checked))
      obj.set("group", Json::number(group.to_double()))
      match item.accelerator {
        Some(acc) => obj.set("accelerator", Json::string(acc))
        None => ()
      }
    }
    Submenu(children~) => {
      obj.set("id", Json::string(item.id))
      obj.set("label", Json::string(item.label))
      obj.set("type", Json::string("submenu"))
      obj.set("enabled", Json::boolean(item.enabled))
      let enc_children : Array[Json] = []
      for c in children {
        enc_children.push(encode_menu_item(c))
      }
      obj.set("submenu", Json::array(enc_children))
    }
  }
  Json::object(obj)
}

///|
/// Serializes a declarative tray menu array to canonical wire JSON.
pub fn serialize_tray_menu_json(items : Array[TrayMenuItem]) -> String {
  let encoded : Array[Json] = []
  for item in items {
    encoded.push(encode_menu_item(item))
  }
  Json::array(encoded).stringify()
}

///|
/// Serializes an inbound `TrayEvent` into wire JSON.
pub fn serialize_tray_event_json(event : TrayEvent) -> String {
  let obj : Map[String, Json] = Map([])
  match event {
    Click(item_id~, checked~) => {
      obj.set("type", Json::string("click"))
      obj.set("itemId", Json::string(item_id))
      match checked {
        Some(b) => obj.set("checked", Json::boolean(b))
        None => ()
      }
    }
    TrayActivate(x~, y~) => {
      obj.set("type", Json::string("activate"))
      obj.set("x", Json::number(x))
      obj.set("y", Json::number(y))
    }
    TraySecondaryActivate(x~, y~) => {
      obj.set("type", Json::string("secondaryActivate"))
      obj.set("x", Json::number(x))
      obj.set("y", Json::number(y))
    }
    ContextMenu(x~, y~) => {
      obj.set("type", Json::string("contextMenu"))
      obj.set("x", Json::number(x))
      obj.set("y", Json::number(y))
    }
  }
  Json::object(obj).stringify()
}

///|
/// Parses a serialized `TrayEvent` wire JSON object.
pub fn parse_tray_event_json(json_str : String) -> TrayEvent raise TrayError {
  let obj = match parse_json_root(json_str) {
    Object(m) => m
    _ => raise InvalidJson("TrayEvent JSON must be an object")
  }
  match req_string_field(obj, "type") {
    "click" => {
      let item_id = req_string_field(obj, "itemId")
      let checked : Bool? = match obj.get("checked") {
        None | Some(Null) => None
        Some(True) => Some(true)
        Some(False) => Some(false)
        _ => raise InvalidJson("Expected boolean or null for 'checked'")
      }
      Click(item_id~, checked~)
    }
    "activate" =>
      TrayActivate(x=req_number_field(obj, "x"), y=req_number_field(obj, "y"))
    "secondaryActivate" =>
      TraySecondaryActivate(
        x=req_number_field(obj, "x"),
        y=req_number_field(obj, "y"),
      )
    "contextMenu" =>
      ContextMenu(x=req_number_field(obj, "x"), y=req_number_field(obj, "y"))
    other => raise InvalidJson("Unknown TrayEvent type: \{other}")
  }
}
