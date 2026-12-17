///|
/// Framework-agnostic Primitive Spec & Slot contracts, unifying `holt/core/element`
/// (`ComponentSpec` / `ComponentMeta`) with `ui-sdk.dev`'s `definePrimitive` slot model.

///|
#derive(Eq, Debug)
pub(all) enum ValueType {
  Bool
  Int
  Float
  Text
  Void
  Json
  Structured(String)
}

///|
pub fn ValueType::name(self : ValueType) -> String {
  match self {
    Bool => "bool"
    Int => "int"
    Float => "float"
    Text => "string"
    Void => "void"
    Json => "json"
    Structured(ts) => ts
  }
}

///|
/// Map a spec `ValueType` to its TypeScript type string.
pub fn ValueType::ts_type(self : ValueType) -> String {
  match self {
    Bool => "boolean"
    Int | Float => "number"
    Text => "string"
    Void => "void"
    Json => "unknown"
    Structured(ts) => ts
  }
}

///|
/// Whether `self` crosses the `GuestUi` boundary JSON-encoded as a string.
pub fn ValueType::is_json_wire(self : ValueType) -> Bool {
  match self {
    Json | Structured(_) => true
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PropSpec {
  name : String
  ty : ValueType
  optional : Bool
  is_slot : Bool
}

///|
pub fn PropSpec::value(
  name : String,
  ty~ : ValueType = Text,
  optional~ : Bool = true,
) -> PropSpec {
  { name, ty, optional, is_slot: false, }
}

///|
pub fn PropSpec::slot(name : String) -> PropSpec {
  { name, ty: Void, optional: true, is_slot: true, }
}

///|
/// Canonical `GuestUi` snake_case wire key for `self` (e.g. `"openIds"` -> `"open_ids"`).
pub fn PropSpec::wire_key(self : PropSpec) -> String {
  to_snake_case(self.name)
}

///|
/// Canonical TypeScript camelCase prop name for `self` (e.g. `"total_pages"` -> `"totalPages"`).
pub fn PropSpec::ts_name(self : PropSpec) -> String {
  to_camel_case(self.name)
}

///|
/// Structured command/action contract for a component instance (`GuestUi::command`).
#derive(Eq, Debug)
pub(all) struct ActionSpec {
  /// Canonical snake_case command name (e.g. `"open"`, `"set_value"`, `"set_checked"`).
  name : String
  /// Input argument type (`Void` when the command takes no argument).
  arg : ValueType
  /// Return value type (`Void`, `Bool`, `Text`, `Float`, `Json`, ...).
  ret : ValueType
}

///|
pub fn ActionSpec::new(
  name : String,
  arg~ : ValueType = Void,
  ret~ : ValueType = Void,
) -> ActionSpec {
  { name, arg, ret, }
}

///|
pub fn ActionSpec::to_json(self : ActionSpec) -> Json {
  Json::object(
    Map([
      ("name", Json::string(self.name)),
      ("arg", Json::string(self.arg.name())),
      ("ret", Json::string(self.ret.name())),
    ]),
  )
}

///|
#derive(Eq, Debug)
pub(all) struct EventSpec {
  name : String
  payload : ValueType
}

///|
pub fn EventSpec::new(name : String, payload~ : ValueType = Void) -> EventSpec {
  { name, payload, }
}

///|
#derive(Eq, Debug)
pub(all) struct SlotSpec {
  /// Logical slot name (e.g. `"root"`, `"label"`, `"thumb"`), emitted as `data-slot`.
  name : String
  /// Default `DesignSystemSpec` part key (e.g. `"button.root.primary.md"`).
  part_key : String
  /// Optional ARIA role for this slot.
  role : String
  /// Opt-out of skin `part_key` validation for unstyled/third-party slots.
  unstyled : Bool
}

///|
pub fn SlotSpec::new(
  name : String,
  part_key~ : String = "",
  role~ : String = "",
  unstyled~ : Bool = false,
) -> SlotSpec {
  { name, part_key, role, unstyled, }
}

///|
/// Construct an unstyled third-party component slot that does not require a
/// built-in `DesignSystemSpec` `part_key`.
pub fn SlotSpec::unstyled(name : String, role~ : String = "") -> SlotSpec {
  { name, part_key: "", role, unstyled: true, }
}

///|
#derive(Eq, Debug)
pub(all) struct ComponentMeta {
  /// ARIA role of the root element (e.g. `"button"`, `"switch"`, `"tablist"`).
  role : String
  /// State variants the component's parts respond to (`"checked"`, `"disabled"`, ...).
  states : Array[String]
  /// Whether the root is a keyboard focus stop.
  focusable : Bool
  /// Optional native OS widget kind ordinal (0 = self-styled / custom).
  native_widget : Int32
}

///|
pub fn ComponentMeta::new(
  role~ : String = "",
  states~ : Array[String] = [],
  focusable~ : Bool = false,
  native_widget~ : Int32 = 0,
) -> ComponentMeta {
  { role, states, focusable, native_widget, }
}

///|
/// Architectural layer classification within the 4-layer `ui-kit` stack.
#derive(Eq, Debug)
pub(all) enum ComponentLayer {
  Core
  Navigation
  Widget
}

///|
pub fn ComponentLayer::name(self : ComponentLayer) -> String {
  match self {
    Core => "core"
    Navigation => "navigation"
    Widget => "widget"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ComponentSpec {
  name : String
  js_name : String
  layer : ComponentLayer
  meta : ComponentMeta
  slots : Array[SlotSpec]
  props : Array[PropSpec]
  events : Array[EventSpec]
  actions : Array[ActionSpec]
}

///|
/// Look up the declared typed `ActionSpec` for a command name on `self`
/// (snake_case or camelCase accepted). Actions are declared typed in the spec
/// itself (§3.3); there is no inference from prop names.
pub fn ComponentSpec::action_spec(
  self : ComponentSpec,
  action : String,
) -> ActionSpec? {
  let canonical = to_snake_case(action)
  for a in self.actions {
    if a.name == canonical {
      return Some(a)
    }
  }
  None
}

///|
/// Typed `ActionSpec` entries for every command declared on `self`.
pub fn ComponentSpec::action_specs(self : ComponentSpec) -> Array[ActionSpec] {
  self.actions.copy()
}

///|
/// Declared command names on `self` in declaration order (agent snapshot wire form).
pub fn ComponentSpec::action_names(self : ComponentSpec) -> Array[String] {
  self.actions.map(fn(a) { a.name })
}

///|
/// Canonical snake_case wire keys for all non-slot value props on `self`.
pub fn ComponentSpec::wire_prop_keys(self : ComponentSpec) -> Array[String] {
  let out : Array[String] = []
  for p in self.props {
    if !p.is_slot {
      let key = p.wire_key()
      if !out.contains(key) {
        out.push(key)
      }
    }
  }
  out
}

///|
/// Canonical snake_case wire keys for props crossing `GuestUi` JSON-encoded as strings.
pub fn ComponentSpec::json_wire_prop_keys(
  self : ComponentSpec,
) -> Array[String] {
  let out : Array[String] = []
  for p in self.props {
    if !p.is_slot && p.ty.is_json_wire() {
      let key = p.wire_key()
      if !out.contains(key) {
        out.push(key)
      }
    }
  }
  out
}

///|
/// Guest child slot names declared via `PropSpec::slot(...)` on `self`.
pub fn ComponentSpec::guest_slot_names(self : ComponentSpec) -> Array[String] {
  let out : Array[String] = []
  for p in self.props {
    if p.is_slot && !out.contains(p.name) {
      out.push(p.name)
    }
  }
  out
}

///|
pub fn ComponentSpec::to_json(self : ComponentSpec) -> Json {
  let slots = self.slots.map(fn(s) {
    let entries : Array[(String, Json)] = [
      ("name", Json::string(s.name)),
      ("partKey", Json::string(s.part_key)),
      ("role", Json::string(s.role)),
    ]
    if s.unstyled {
      entries.push(("unstyled", Json::boolean(true)))
    }
    Json::object(Map::from_array(entries))
  })
  let props = self.props.map(fn(p) {
    Json::object(
      Map([
        ("name", Json::string(p.name)),
        ("wireKey", Json::string(p.wire_key())),
        ("type", Json::string(p.ty.name())),
        ("jsonWire", Json::boolean(p.ty.is_json_wire())),
        ("optional", Json::boolean(p.optional)),
        ("slot", Json::boolean(p.is_slot)),
      ]),
    )
  })
  let events = self.events.map(fn(e) {
    Json::object(
      Map([
        ("name", Json::string(e.name)),
        ("payload", Json::string(e.payload.name())),
      ]),
    )
  })
  let states = self.meta.states.map(Json::string)
  let actions = self.action_names().map(Json::string)
  let action_specs = self.action_specs().map(fn(a) { a.to_json() })
  Json::object(
    Map([
      ("name", Json::string(self.name)),
      ("jsName", Json::string(self.js_name)),
      ("layer", Json::string(self.layer.name())),
      ("hostTag", Json::string(self.host_tag())),
      (
        "meta",
        Json::object(
          Map([
            ("role", Json::string(self.meta.role)),
            ("states", Json::array(states)),
            ("focusable", Json::boolean(self.meta.focusable)),
            ("nativeWidget", Json::number(self.meta.native_widget.to_double())),
          ]),
        ),
      ),
      ("slots", Json::array(slots)),
      ("props", Json::array(props)),
      ("events", Json::array(events)),
      ("actions", Json::array(actions)),
      ("actionSpecs", Json::array(action_specs)),
    ]),
  )
}

///|
pub fn button_spec() -> ComponentSpec {
  {
    name: "ui-kit::Button",
    js_name: "Button",
    meta: ComponentMeta::new(
      role="button",
      states=["hover", "active", "focus-visible", "disabled", "selected"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new(
        "button-root",
        part_key="button.root.primary.md",
        role="button",
      ),
      SlotSpec::new("button-label", part_key="button.label.primary"),
    ],
    props: [
      PropSpec::value("variant", ty=Text),
      PropSpec::value("size", ty=Text),
      PropSpec::value("disabled", ty=Bool),
      PropSpec::value("selected", ty=Bool),
      PropSpec::slot("children"),
    ],
    events: [EventSpec::new("press")],
    actions: [ActionSpec::new("press")],
  }
}

///|
pub fn badge_spec() -> ComponentSpec {
  {
    name: "ui-kit::Badge",
    js_name: "Badge",
    meta: ComponentMeta::new(role="status"),
    layer: Core,
    slots: [
      SlotSpec::new("badge-root", part_key="badge.root.neutral"),
      SlotSpec::new("badge-label", part_key="badge.label.neutral"),
    ],
    props: [PropSpec::value("tone", ty=Text), PropSpec::slot("children")],
    events: [],
    actions: [],
  }
}

///|
pub fn card_spec() -> ComponentSpec {
  {
    name: "ui-kit::Card",
    js_name: "Card",
    meta: ComponentMeta::new(role="region"),
    layer: Core,
    slots: [
      SlotSpec::new("card-root", part_key="card.root", role="region"),
      SlotSpec::new("card-title", part_key="card.title"),
      SlotSpec::new("card-description", part_key="card.description"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("detail", ty=Text),
      PropSpec::slot("children"),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn switch_spec() -> ComponentSpec {
  {
    name: "ui-kit::Switch",
    js_name: "Switch",
    meta: ComponentMeta::new(
      role="switch",
      states=["checked", "disabled", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("switch-track", part_key="switch.track", role="switch"),
      SlotSpec::new("switch-thumb", part_key="switch.thumb"),
    ],
    props: [
      PropSpec::value("checked", ty=Bool),
      PropSpec::value("disabled", ty=Bool),
      PropSpec::value("label", ty=Text),
    ],
    events: [EventSpec::new("change", payload=Bool)],
    actions: [
      ActionSpec::new("toggle", ret=Bool),
      ActionSpec::new("set_checked", arg=Bool, ret=Bool),
    ],
  }
}

///|
/// Stateful input batch (P6a): the controlled-Signal composites migrated
/// from `UiKitReactive` as typed registry entries (`UiKitAuthoring`).
/// `segments` is the one JSON-wire prop (array of `[value, label]` pairs).
pub fn segmented_control_spec() -> ComponentSpec {
  {
    name: "ui-kit::SegmentedControl",
    js_name: "SegmentedControl",
    meta: ComponentMeta::new(
      role="tablist",
      states=["selected", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("segment-track", part_key="segment.track", role="tablist"),
      SlotSpec::new("segment-root", part_key="segment.root", role="tab"),
      SlotSpec::new("segment-label", part_key="segment.label"),
    ],
    props: [
      PropSpec::value("segments", ty=Json),
      PropSpec::value("selected", ty=Text),
    ],
    events: [EventSpec::new("change", payload=Text)],
    actions: [ActionSpec::new("select", arg=Text, ret=Text)],
  }
}

///|
pub fn stepper_control_spec() -> ComponentSpec {
  {
    name: "ui-kit::StepperControl",
    js_name: "StepperControl",
    meta: ComponentMeta::new(
      role="spinbutton",
      states=["focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new(
        "stepper-control",
        part_key="stepper.control",
        role="spinbutton",
      ),
      SlotSpec::new("stepper-button", part_key="stepper.button"),
      SlotSpec::new("stepper-value-box", part_key="stepper.valueBox"),
      SlotSpec::new("stepper-value-text", part_key="stepper.valueText"),
    ],
    props: [
      PropSpec::value("value", ty=Int),
      PropSpec::value("min", ty=Int),
      PropSpec::value("max", ty=Int),
      PropSpec::value("step", ty=Int),
      PropSpec::value("label", ty=Text),
    ],
    events: [EventSpec::new("change", payload=Int)],
    actions: [
      ActionSpec::new("increment", ret=Int),
      ActionSpec::new("decrement", ret=Int),
      ActionSpec::new("set_value", arg=Int, ret=Int),
    ],
  }
}

///|
pub fn number_input_spec() -> ComponentSpec {
  {
    name: "ui-kit::NumberInput",
    js_name: "NumberInput",
    meta: ComponentMeta::new(
      role="spinbutton",
      states=["disabled", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new(
        "number-control",
        part_key="stepper.control",
        role="spinbutton",
      ),
      SlotSpec::new("number-button", part_key="stepper.button"),
    ],
    props: [
      PropSpec::value("value", ty=Float),
      PropSpec::value("min", ty=Float),
      PropSpec::value("max", ty=Float),
      PropSpec::value("step", ty=Float),
      PropSpec::value("label", ty=Text),
      PropSpec::value("disabled", ty=Bool),
    ],
    events: [EventSpec::new("change", payload=Float)],
    actions: [
      ActionSpec::new("increment", ret=Float),
      ActionSpec::new("decrement", ret=Float),
      ActionSpec::new("set_value", arg=Float, ret=Float),
    ],
  }
}

///|
pub fn secure_field_spec() -> ComponentSpec {
  {
    name: "ui-kit::SecureField",
    js_name: "SecureField",
    meta: ComponentMeta::new(
      role="textbox",
      states=["disabled", "revealed", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("secure-field", part_key="input.root", role="textbox"),
      SlotSpec::new(
        "secure-toggle",
        part_key="button.root.secondary.sm",
        role="button",
      ),
    ],
    props: [
      PropSpec::value("value", ty=Text),
      PropSpec::value("label", ty=Text),
      PropSpec::value("placeholder", ty=Text),
      PropSpec::value("disabled", ty=Bool),
      PropSpec::value("revealed", ty=Bool),
    ],
    events: [EventSpec::new("change", payload=Text)],
    actions: [
      ActionSpec::new("toggle_visibility", ret=Bool),
      ActionSpec::new("set_value", arg=Text, ret=Text),
    ],
  }
}

///|
pub fn otp_input_spec() -> ComponentSpec {
  {
    name: "ui-kit::OtpInput",
    js_name: "OtpInput",
    meta: ComponentMeta::new(
      role="textbox",
      states=["complete", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [SlotSpec::new("otp-slot", part_key="otp.slot", role="textbox")],
    props: [
      PropSpec::value("length", ty=Int),
      PropSpec::value("alphanumeric", ty=Bool),
    ],
    events: [EventSpec::new("complete", payload=Text)],
    actions: [],
  }
}

///|
/// Date/time/color/emoji batch (P6a batch 2): the remaining controlled
/// composites migrated from `UiKitReactive` as typed registry entries.
/// Date values cross the wire as ISO text (`YYYY-MM-DD`, `HH:MM`), which
/// is also the shape the agent actions accept and return.
pub fn calendar_grid_spec() -> ComponentSpec {
  {
    name: "ui-kit::CalendarGrid",
    js_name: "CalendarGrid",
    meta: ComponentMeta::new(role="grid", states=["selected"], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("calendar-root", part_key="calendar.root", role="grid"),
      SlotSpec::new("calendar-day", part_key="calendar.day", role="gridcell"),
    ],
    props: [PropSpec::value("selected", ty=Text)],
    events: [EventSpec::new("change", payload=Text)],
    actions: [
      ActionSpec::new("prev_month", ret=Text),
      ActionSpec::new("next_month", ret=Text),
      ActionSpec::new("select_day", arg=Text, ret=Text),
    ],
  }
}

///|
pub fn date_picker_spec() -> ComponentSpec {
  {
    name: "ui-kit::DatePicker",
    js_name: "DatePicker",
    meta: ComponentMeta::new(
      role="combobox",
      states=["open", "selected"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("date-trigger", part_key="select.trigger", role="button"),
    ],
    props: [PropSpec::value("selected", ty=Text)],
    events: [EventSpec::new("change", payload=Text)],
    actions: [
      ActionSpec::new("open", ret=Bool),
      ActionSpec::new("close", ret=Bool),
      ActionSpec::new("select_day", arg=Text, ret=Text),
    ],
  }
}

///|
pub fn time_field_spec() -> ComponentSpec {
  {
    name: "ui-kit::TimeField",
    js_name: "TimeField",
    meta: ComponentMeta::new(role="spinbutton", states=[], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("time-root", part_key="timefield.root", role="spinbutton"),
      SlotSpec::new("time-value", part_key="timefield.value"),
    ],
    props: [
      PropSpec::value("value", ty=Text),
      PropSpec::value("use_24h", ty=Bool),
    ],
    events: [EventSpec::new("change", payload=Text)],
    actions: [
      ActionSpec::new("step_hour", arg=Int, ret=Text),
      ActionSpec::new("step_minute", arg=Int, ret=Text),
      ActionSpec::new("set_value", arg=Text, ret=Text),
    ],
  }
}

///|
pub fn color_picker_spec() -> ComponentSpec {
  {
    name: "ui-kit::ColorPicker",
    js_name: "ColorPicker",
    meta: ComponentMeta::new(role="group", states=[], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("color-root", part_key="colorpicker.root"),
      SlotSpec::new("color-swatch", part_key="colorpicker.swatch"),
      SlotSpec::new("color-preview", part_key="colorpicker.preview"),
    ],
    props: [
      PropSpec::value("value", ty=Int),
      PropSpec::value("swatches", ty=Json),
    ],
    events: [EventSpec::new("change", payload=Int)],
    actions: [ActionSpec::new("set_value", arg=Int, ret=Int)],
  }
}

///|
pub fn emoji_picker_spec() -> ComponentSpec {
  {
    name: "ui-kit::EmojiPicker",
    js_name: "EmojiPicker",
    meta: ComponentMeta::new(role="group", states=["selected"], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("emoji-root", part_key="card.root"),
      SlotSpec::new("emoji-search", part_key="input.root", role="textbox"),
      SlotSpec::new("emoji-tab", part_key="button.root.primary.sm", role="tab"),
    ],
    props: [
      PropSpec::value("selected", ty=Text),
      PropSpec::value("placeholder", ty=Text),
    ],
    events: [EventSpec::new("select", payload=Text)],
    actions: [
      ActionSpec::new("select", arg=Text, ret=Text),
      ActionSpec::new("search", arg=Text, ret=Bool),
    ],
  }
}

///|
pub fn checkbox_spec() -> ComponentSpec {
  {
    name: "ui-kit::Checkbox",
    js_name: "Checkbox",
    meta: ComponentMeta::new(
      role="checkbox",
      states=["checked", "disabled", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new(
        "checkbox-indicator",
        part_key="checkbox.indicator",
        role="checkbox",
      ),
      SlotSpec::new("checkbox-label", part_key="label.regular.label.sm"),
    ],
    props: [
      PropSpec::value("checked", ty=Bool),
      PropSpec::value("disabled", ty=Bool),
      PropSpec::value("label", ty=Text),
    ],
    events: [EventSpec::new("change", payload=Bool)],
    actions: [
      ActionSpec::new("toggle", ret=Bool),
      ActionSpec::new("set_checked", arg=Bool, ret=Bool),
    ],
  }
}

///|
pub fn tabs_spec() -> ComponentSpec {
  {
    name: "ui-kit::Tabs",
    js_name: "Tabs",
    meta: ComponentMeta::new(
      role="tablist",
      states=["selected", "disabled", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("tabs-track", part_key="tabs.track", role="tablist"),
      SlotSpec::new("tab-trigger", part_key="tab.root", role="tab"),
      SlotSpec::new("tab-label", part_key="tab.label"),
    ],
    props: [PropSpec::value("active", ty=Text), PropSpec::slot("items")],
    events: [EventSpec::new("change", payload=Text)],
    actions: [ActionSpec::new("select", arg=Text, ret=Text)],
  }
}

///|
/// Canonical guest wire tag for `self`: the bare component name (e.g.
/// `"Button"`). The retired `kit:` prefix has no alias (§3.5 rule 1, §5.3).
pub fn ComponentSpec::host_tag(self : ComponentSpec) -> String {
  self.js_name
}

///|
fn ascii_lower(c : Char) -> Char {
  if c >= 'A' && c <= 'Z' {
    Int32::unsafe_to_char(c.to_int() + 32)
  } else {
    c
  }
}

///|
fn ascii_upper(c : Char) -> Char {
  if c >= 'a' && c <= 'z' {
    Int32::unsafe_to_char(c.to_int() - 32)
  } else {
    c
  }
}

///|
/// Convert an identifier (`openIds`, `total-pages`) into `snake_case` wire keys.
pub fn to_snake_case(s : String) -> String {
  let sb = StringBuilder()
  let chars = s.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    let c = chars[i]
    if c == '-' || c == ' ' {
      sb.write_char('_')
    } else if c >= 'A' && c <= 'Z' {
      if i > 0 && chars[i - 1] != '_' && chars[i - 1] != '-' {
        sb.write_char('_')
      }
      sb.write_char(ascii_lower(c))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Convert a wire identifier (`total_pages`, `open_ids`) into TypeScript `camelCase`.
pub fn to_camel_case(s : String) -> String {
  let sb = StringBuilder()
  let mut cap_next = false
  for c in s {
    if c == '_' || c == '-' {
      cap_next = sb.to_string().length() > 0
    } else if cap_next {
      sb.write_char(ascii_upper(c))
      cap_next = false
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Convert an identifier (`page_change`, `press`) into `PascalCase`.
pub fn to_pascal_case(s : String) -> String {
  let sb = StringBuilder()
  let mut cap_next = true
  for c in s {
    if c == '_' || c == '-' {
      cap_next = true
    } else if cap_next {
      sb.write_char(ascii_upper(c))
      cap_next = false
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
pub fn core_component_specs() -> Array[ComponentSpec] {
  [
    button_spec(),
    badge_spec(),
    card_spec(),
    switch_spec(),
    checkbox_spec(),
    tabs_spec(),
  ]
}
