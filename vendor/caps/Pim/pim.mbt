///|
/// Portable Personal Information Management (PIM) capability covering
/// Calendars & Events (`EventKit` / Android `CalendarContract`), Contacts
/// (`CNContactStore` / `ContactsContract`), and Reminders (`EKReminder` /
/// OS task lists).
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Metadata describing an OS calendar container.
#derive(Eq, Debug)
pub(all) struct CalendarInfo {
  id : String
  title : String
  color_hex : String?
  read_only : Bool
  is_primary : Bool
}

///|
/// Constructs a `CalendarInfo` with sensible defaults.
pub fn CalendarInfo::new(
  id : String,
  title : String,
  color_hex~ : String? = None,
  read_only~ : Bool = false,
  is_primary~ : Bool = false,
) -> CalendarInfo {
  { id, title, color_hex, read_only, is_primary, }
}

///|
/// Frequency unit for a recurring calendar event.
#derive(Eq, Debug)
pub(all) enum RecurrenceFreq {
  Daily
  Weekly
  Monthly
  Yearly
}

///|
/// Returns the canonical wire name for a `RecurrenceFreq`.
pub fn RecurrenceFreq::wire_name(self : RecurrenceFreq) -> String {
  match self {
    Daily => "daily"
    Weekly => "weekly"
    Monthly => "monthly"
    Yearly => "yearly"
  }
}

///|
/// Parses a wire string into a `RecurrenceFreq`.
pub fn RecurrenceFreq::from_wire_name(raw : String) -> RecurrenceFreq? {
  match raw.trim().to_owned().to_lower() {
    "daily" => Some(Daily)
    "weekly" => Some(Weekly)
    "monthly" => Some(Monthly)
    "yearly" => Some(Yearly)
    _ => None
  }
}

///|
/// Recurrence specification attached to a `CalendarEvent`.
#derive(Eq, Debug)
pub(all) struct RecurrenceRule {
  freq : RecurrenceFreq
  interval : Int32
  count : Int32?
  until_ms : Int64?
}

///|
/// Constructs a `RecurrenceRule` with `interval = 1` by default.
pub fn RecurrenceRule::new(
  freq : RecurrenceFreq,
  interval~ : Int32 = 1,
  count~ : Int32? = None,
  until_ms~ : Int64? = None,
) -> RecurrenceRule {
  { freq, interval, count, until_ms, }
}

///|
/// Returns `true` when interval and optional count are positive.
pub fn RecurrenceRule::is_valid(self : RecurrenceRule) -> Bool {
  if self.interval <= 0 {
    return false
  }
  match self.count {
    Some(c) => if c <= 0 { return false }
    None => ()
  }
  true
}

///|
/// Calendar event record stored in a user calendar.
#derive(Eq, Debug)
pub(all) struct CalendarEvent {
  id : String
  calendar_id : String
  title : String
  notes : String?
  location : String?
  start_ms : Int64
  end_ms : Int64
  all_day : Bool
  recurrence : RecurrenceRule?
}

///|
/// Constructs a `CalendarEvent` with sensible optional defaults.
pub fn CalendarEvent::new(
  id~ : String = "",
  calendar_id~ : String = "",
  title : String,
  notes~ : String? = None,
  location~ : String? = None,
  start_ms : Int64,
  end_ms : Int64,
  all_day~ : Bool = false,
  recurrence~ : RecurrenceRule? = None,
) -> CalendarEvent {
  {
    id,
    calendar_id,
    title,
    notes,
    location,
    start_ms,
    end_ms,
    all_day,
    recurrence,
  }
}

///|
/// Labeled string field (e.g. phone number or email address with label `"work"`).
#derive(Eq, Debug)
pub(all) struct LabeledValue {
  label : String
  value : String
}

///|
/// Constructs a `LabeledValue`.
pub fn LabeledValue::new(label : String, value : String) -> LabeledValue {
  { label, value, }
}

///|
/// Structured postal address attached to a `ContactRecord`.
#derive(Eq, Debug)
pub(all) struct PostalAddress {
  label : String
  street : String
  city : String
  region : String
  postal_code : String
  country : String
}

///|
/// Constructs a `PostalAddress` with sensible empty defaults.
pub fn PostalAddress::new(
  label~ : String = "home",
  street~ : String = "",
  city~ : String = "",
  region~ : String = "",
  postal_code~ : String = "",
  country~ : String = "",
) -> PostalAddress {
  { label, street, city, region, postal_code, country, }
}

///|
/// Structured address-book contact record.
#derive(Eq, Debug)
pub(all) struct ContactRecord {
  id : String
  given_name : String
  family_name : String
  organization : String?
  phones : Array[LabeledValue]
  emails : Array[LabeledValue]
  addresses : Array[PostalAddress]
  birthday_iso : String?
  note : String?
}

///|
/// Constructs a `ContactRecord` with sensible optional defaults.
pub fn ContactRecord::new(
  id~ : String = "",
  given_name~ : String = "",
  family_name~ : String = "",
  organization~ : String? = None,
  phones~ : Array[LabeledValue] = [],
  emails~ : Array[LabeledValue] = [],
  addresses~ : Array[PostalAddress] = [],
  birthday_iso~ : String? = None,
  note~ : String? = None,
) -> ContactRecord {
  {
    id,
    given_name,
    family_name,
    organization,
    phones: phones.copy(),
    emails: emails.copy(),
    addresses: addresses.copy(),
    birthday_iso,
    note,
  }
}

///|
/// Returns a human-readable display name for the contact.
pub fn ContactRecord::display_name(self : ContactRecord) -> String {
  let g = self.given_name.trim().to_owned()
  let f = self.family_name.trim().to_owned()
  if g != "" && f != "" {
    "\{g} \{f}"
  } else if g != "" {
    g
  } else if f != "" {
    f
  } else {
    match self.organization {
      Some(org) => org.trim().to_owned()
      None => ""
    }
  }
}

///|
/// Structured task / reminder record.
#derive(Eq, Debug)
pub(all) struct ReminderItem {
  id : String
  title : String
  notes : String?
  due_ms : Int64?
  completed : Bool
  priority : Int32
}

///|
/// Constructs a `ReminderItem` with sensible optional defaults.
pub fn ReminderItem::new(
  id~ : String = "",
  title : String,
  notes~ : String? = None,
  due_ms~ : Int64? = None,
  completed~ : Bool = false,
  priority~ : Int32 = 0,
) -> ReminderItem {
  { id, title, notes, due_ms, completed, priority, }
}

///|
fn json_str_or(obj : Map[String, Json], key : String, def : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => def
  }
}

///|
fn json_opt_str(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn json_bool_or(obj : Map[String, Json], key : String, def : Bool) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => def
  }
}

///|
fn json_opt_i64(obj : Map[String, Json], key : String) -> Int64? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int64())
    _ => None
  }
}

///|
fn json_i32_or(obj : Map[String, Json], key : String, def : Int32) -> Int32 {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => def
  }
}

///|
fn json_opt_i32(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
fn opt_str_json(v : String?) -> Json {
  match v {
    Some(s) => Json::string(s)
    None => Json::null()
  }
}

///|
fn opt_i64_json(v : Int64?) -> Json {
  match v {
    Some(n) => Json::number(n.to_double())
    None => Json::null()
  }
}

///|
fn opt_i32_json(v : Int32?) -> Json {
  match v {
    Some(n) => Json::number(n.to_double())
    None => Json::null()
  }
}

///|
/// Encodes a `CalendarInfo` to `Json`.
pub fn CalendarInfo::to_json(self : CalendarInfo) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("id", Json::string(self.id))
  obj.set("title", Json::string(self.title))
  obj.set("color_hex", opt_str_json(self.color_hex))
  obj.set("read_only", Json::boolean(self.read_only))
  obj.set("is_primary", Json::boolean(self.is_primary))
  Json::object(obj)
}

///|
/// Decodes a `CalendarInfo` from `Json`.
pub fn CalendarInfo::from_json(raw : Json) -> Result[CalendarInfo, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("CalendarInfo must be a JSON object")
  }
  let id = match obj.get("id") {
    Some(String(s)) => s
    _ => return Err("CalendarInfo missing string field 'id'")
  }
  let title = match obj.get("title") {
    Some(String(s)) => s
    _ => return Err("CalendarInfo missing string field 'title'")
  }
  Ok({
    id,
    title,
    color_hex: json_opt_str(obj, "color_hex"),
    read_only: json_bool_or(obj, "read_only", false),
    is_primary: json_bool_or(obj, "is_primary", false),
  })
}

///|
/// Encodes a `RecurrenceRule` to `Json`.
pub fn RecurrenceRule::to_json(self : RecurrenceRule) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("freq", Json::string(self.freq.wire_name()))
  obj.set("interval", Json::number(self.interval.to_double()))
  obj.set("count", opt_i32_json(self.count))
  obj.set("until_ms", opt_i64_json(self.until_ms))
  Json::object(obj)
}

///|
/// Decodes a `RecurrenceRule` from `Json`.
pub fn RecurrenceRule::from_json(raw : Json) -> Result[RecurrenceRule, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("RecurrenceRule must be a JSON object")
  }
  let freq_str = match obj.get("freq") {
    Some(String(s)) => s
    _ => return Err("RecurrenceRule missing string field 'freq'")
  }
  let freq = match RecurrenceFreq::from_wire_name(freq_str) {
    Some(f) => f
    None => return Err("unknown recurrence freq: \{freq_str}")
  }
  Ok({
    freq,
    interval: json_i32_or(obj, "interval", 1),
    count: json_opt_i32(obj, "count"),
    until_ms: json_opt_i64(obj, "until_ms"),
  })
}

///|
/// Encodes a `CalendarEvent` to `Json`.
pub fn CalendarEvent::to_json(self : CalendarEvent) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("id", Json::string(self.id))
  obj.set("calendar_id", Json::string(self.calendar_id))
  obj.set("title", Json::string(self.title))
  obj.set("notes", opt_str_json(self.notes))
  obj.set("location", opt_str_json(self.location))
  obj.set("start_ms", Json::number(self.start_ms.to_double()))
  obj.set("end_ms", Json::number(self.end_ms.to_double()))
  obj.set("all_day", Json::boolean(self.all_day))
  obj.set(
    "recurrence",
    match self.recurrence {
      Some(r) => r.to_json()
      None => Json::null()
    },
  )
  Json::object(obj)
}

///|
/// Decodes a `CalendarEvent` from `Json`.
pub fn CalendarEvent::from_json(raw : Json) -> Result[CalendarEvent, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("CalendarEvent must be a JSON object")
  }
  let title = match obj.get("title") {
    Some(String(s)) => s
    _ => return Err("CalendarEvent missing string field 'title'")
  }
  let start_ms = match obj.get("start_ms") {
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("CalendarEvent missing numeric field 'start_ms'")
  }
  let end_ms = match obj.get("end_ms") {
    Some(Number(n, ..)) => n.to_int64()
    _ => return Err("CalendarEvent missing numeric field 'end_ms'")
  }
  let recurrence = match obj.get("recurrence") {
    None | Some(Null) => None
    Some(r_json) =>
      match RecurrenceRule::from_json(r_json) {
        Ok(r) => Some(r)
        Err(msg) => return Err(msg)
      }
  }
  Ok({
    id: json_str_or(obj, "id", ""),
    calendar_id: json_str_or(obj, "calendar_id", ""),
    title,
    notes: json_opt_str(obj, "notes"),
    location: json_opt_str(obj, "location"),
    start_ms,
    end_ms,
    all_day: json_bool_or(obj, "all_day", false),
    recurrence,
  })
}

///|
/// Encodes a `LabeledValue` to `Json`.
pub fn LabeledValue::to_json(self : LabeledValue) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("label", Json::string(self.label))
  obj.set("value", Json::string(self.value))
  Json::object(obj)
}

///|
/// Decodes a `LabeledValue` from `Json`.
pub fn LabeledValue::from_json(raw : Json) -> Result[LabeledValue, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("LabeledValue must be a JSON object")
  }
  let value = match obj.get("value") {
    Some(String(s)) => s
    _ => return Err("LabeledValue missing string field 'value'")
  }
  Ok({ label: json_str_or(obj, "label", ""), value, })
}

///|
/// Encodes a `PostalAddress` to `Json`.
pub fn PostalAddress::to_json(self : PostalAddress) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("label", Json::string(self.label))
  obj.set("street", Json::string(self.street))
  obj.set("city", Json::string(self.city))
  obj.set("region", Json::string(self.region))
  obj.set("postal_code", Json::string(self.postal_code))
  obj.set("country", Json::string(self.country))
  Json::object(obj)
}

///|
/// Decodes a `PostalAddress` from `Json`.
pub fn PostalAddress::from_json(raw : Json) -> Result[PostalAddress, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("PostalAddress must be a JSON object")
  }
  Ok({
    label: json_str_or(obj, "label", ""),
    street: json_str_or(obj, "street", ""),
    city: json_str_or(obj, "city", ""),
    region: json_str_or(obj, "region", ""),
    postal_code: json_str_or(obj, "postal_code", ""),
    country: json_str_or(obj, "country", ""),
  })
}

///|
/// Encodes a `ContactRecord` to `Json`.
pub fn ContactRecord::to_json(self : ContactRecord) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("id", Json::string(self.id))
  obj.set("given_name", Json::string(self.given_name))
  obj.set("family_name", Json::string(self.family_name))
  obj.set("organization", opt_str_json(self.organization))
  let phones : Array[Json] = Array(capacity=self.phones.length())
  for p in self.phones {
    phones.push(p.to_json())
  }
  obj.set("phones", Json::array(phones))
  let emails : Array[Json] = Array(capacity=self.emails.length())
  for e in self.emails {
    emails.push(e.to_json())
  }
  obj.set("emails", Json::array(emails))
  let addresses : Array[Json] = Array(capacity=self.addresses.length())
  for a in self.addresses {
    addresses.push(a.to_json())
  }
  obj.set("addresses", Json::array(addresses))
  obj.set("birthday_iso", opt_str_json(self.birthday_iso))
  obj.set("note", opt_str_json(self.note))
  Json::object(obj)
}

///|
/// Decodes a `ContactRecord` from `Json`.
pub fn ContactRecord::from_json(raw : Json) -> Result[ContactRecord, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("ContactRecord must be a JSON object")
  }
  let phones : Array[LabeledValue] = []
  match obj.get("phones") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        match LabeledValue::from_json(item) {
          Ok(v) => phones.push(v)
          Err(msg) => return Err(msg)
        }
      }
    _ => return Err("ContactRecord field 'phones' must be an array")
  }
  let emails : Array[LabeledValue] = []
  match obj.get("emails") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        match LabeledValue::from_json(item) {
          Ok(v) => emails.push(v)
          Err(msg) => return Err(msg)
        }
      }
    _ => return Err("ContactRecord field 'emails' must be an array")
  }
  let addresses : Array[PostalAddress] = []
  match obj.get("addresses") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        match PostalAddress::from_json(item) {
          Ok(v) => addresses.push(v)
          Err(msg) => return Err(msg)
        }
      }
    _ => return Err("ContactRecord field 'addresses' must be an array")
  }
  Ok({
    id: json_str_or(obj, "id", ""),
    given_name: json_str_or(obj, "given_name", ""),
    family_name: json_str_or(obj, "family_name", ""),
    organization: json_opt_str(obj, "organization"),
    phones,
    emails,
    addresses,
    birthday_iso: json_opt_str(obj, "birthday_iso"),
    note: json_opt_str(obj, "note"),
  })
}

///|
/// Encodes a `ReminderItem` to `Json`.
pub fn ReminderItem::to_json(self : ReminderItem) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("id", Json::string(self.id))
  obj.set("title", Json::string(self.title))
  obj.set("notes", opt_str_json(self.notes))
  obj.set("due_ms", opt_i64_json(self.due_ms))
  obj.set("completed", Json::boolean(self.completed))
  obj.set("priority", Json::number(self.priority.to_double()))
  Json::object(obj)
}

///|
/// Decodes a `ReminderItem` from `Json`.
pub fn ReminderItem::from_json(raw : Json) -> Result[ReminderItem, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("ReminderItem must be a JSON object")
  }
  let title = match obj.get("title") {
    Some(String(s)) => s
    _ => return Err("ReminderItem missing string field 'title'")
  }
  Ok({
    id: json_str_or(obj, "id", ""),
    title,
    notes: json_opt_str(obj, "notes"),
    due_ms: json_opt_i64(obj, "due_ms"),
    completed: json_bool_or(obj, "completed", false),
    priority: json_i32_or(obj, "priority", 0),
  })
}

///|
/// Platform driver contract for Calendar, Contacts, and Reminders.
/// Every method provides a sensible default fallback so OS drivers can
/// selectively override only supported PIM domains.
pub(open) trait PimDriver {
  fn list_calendars(Self) -> Result[Array[CalendarInfo], String] = _
  fn query_events(Self, Int64, Int64) -> Result[Array[CalendarEvent], String] = _
  fn upsert_event(Self, CalendarEvent) -> Result[CalendarEvent, String] = _
  fn delete_event(Self, String) -> Result[Bool, String] = _
  fn on_calendar_changed(Self, () -> Unit) -> Unit = _
  fn search_contacts(Self, String) -> Result[Array[ContactRecord], String] = _
  fn get_contact(Self, String) -> Result[ContactRecord?, String] = _
  fn upsert_contact(Self, ContactRecord) -> Result[ContactRecord, String] = _
  fn delete_contact(Self, String) -> Result[Bool, String] = _
  fn list_reminders(Self, Bool) -> Result[Array[ReminderItem], String] = _
  fn upsert_reminder(Self, ReminderItem) -> Result[ReminderItem, String] = _
  fn complete_reminder(Self, String, Bool) -> Result[ReminderItem, String] = _
}

///|
impl PimDriver with fn list_calendars(_self) {
  Err("calendar unavailable")
}

///|
impl PimDriver with fn query_events(_self, _start_ms, _end_ms) {
  Err("calendar unavailable")
}

///|
impl PimDriver with fn upsert_event(_self, _event) {
  Err("calendar unavailable")
}

///|
impl PimDriver with fn delete_event(_self, _id) {
  Err("calendar unavailable")
}

///|
impl PimDriver with fn on_calendar_changed(_self, _cb) {
  ()
}

///|
impl PimDriver with fn search_contacts(_self, _query) {
  Err("contacts unavailable")
}

///|
impl PimDriver with fn get_contact(_self, _id) {
  Err("contacts unavailable")
}

///|
impl PimDriver with fn upsert_contact(_self, _contact) {
  Err("contacts unavailable")
}

///|
impl PimDriver with fn delete_contact(_self, _id) {
  Err("contacts unavailable")
}

///|
impl PimDriver with fn list_reminders(_self, _include_completed) {
  Err("reminders unavailable")
}

///|
impl PimDriver with fn upsert_reminder(_self, _reminder) {
  Err("reminders unavailable")
}

///|
impl PimDriver with fn complete_reminder(_self, _id, _completed) {
  Err("reminders unavailable")
}

///|
/// Deterministic in-memory `PimDriver` for tests and headless environments.
pub struct MemoryPimDriver {
  priv mut available : Bool
  priv calendars : Map[String, CalendarInfo]
  priv calendar_order : Array[String]
  priv events : Map[String, CalendarEvent]
  priv calendar_listeners : Array[() -> Unit]
  priv contacts : Map[String, ContactRecord]
  priv contact_order : Array[String]
  priv reminders : Map[String, ReminderItem]
  priv reminder_order : Array[String]
  priv mut next_event_id : Int64
  priv mut next_contact_id : Int64
  priv mut next_reminder_id : Int64
}

///|
/// Creates a `MemoryPimDriver`. By default seeds a writable primary calendar
/// (`id = "primary"`) when `calendars` is omitted.
pub fn MemoryPimDriver::new(
  available~ : Bool = true,
  calendars~ : Array[CalendarInfo]? = None,
) -> MemoryPimDriver {
  let cal_map : Map[String, CalendarInfo] = Map([])
  let cal_order : Array[String] = []
  let initial_cals = match calendars {
    Some(list) => list
    None =>
      [
        CalendarInfo::new(
          "primary",
          "Primary",
          color_hex=Some("#0A84FF"),
          read_only=false,
          is_primary=true,
        ),
      ]
  }
  for cal in initial_cals {
    if !cal_map.contains(cal.id) {
      cal_order.push(cal.id)
    }
    cal_map.set(cal.id, cal)
  }
  {
    available,
    calendars: cal_map,
    calendar_order: cal_order,
    events: Map([]),
    calendar_listeners: [],
    contacts: Map([]),
    contact_order: [],
    reminders: Map([]),
    reminder_order: [],
    next_event_id: 1L,
    next_contact_id: 1L,
    next_reminder_id: 1L,
  }
}

///|
/// Toggles whether simulated PIM stores are available.
pub fn MemoryPimDriver::set_available(
  self : MemoryPimDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
fn MemoryPimDriver::notify_calendar_changed(self : MemoryPimDriver) -> Unit {
  for cb in self.calendar_listeners {
    cb()
  }
}

///|
/// Fires all registered `on_calendar_changed` callbacks.
pub fn MemoryPimDriver::emit_calendar_changed(self : MemoryPimDriver) -> Unit {
  self.notify_calendar_changed()
}

///|
/// Adds or updates a calendar container in the in-memory store.
pub fn MemoryPimDriver::add_calendar(
  self : MemoryPimDriver,
  calendar : CalendarInfo,
) -> Unit {
  if !self.calendars.contains(calendar.id) {
    self.calendar_order.push(calendar.id)
  }
  self.calendars.set(calendar.id, calendar)
  self.notify_calendar_changed()
}

///|
/// Returns the number of stored calendar events.
pub fn MemoryPimDriver::event_count(self : MemoryPimDriver) -> Int32 {
  self.events.length()
}

///|
/// Returns the number of stored contacts.
pub fn MemoryPimDriver::contact_count(self : MemoryPimDriver) -> Int32 {
  self.contacts.length()
}

///|
/// Returns the number of stored reminders.
pub fn MemoryPimDriver::reminder_count(self : MemoryPimDriver) -> Int32 {
  self.reminders.length()
}

///|
fn MemoryPimDriver::resolve_calendar_id(
  self : MemoryPimDriver,
  requested_id : String,
) -> Result[CalendarInfo, String] {
  let trimmed = requested_id.trim().to_owned()
  if trimmed != "" {
    match self.calendars.get(trimmed) {
      Some(cal) => return Ok(cal)
      None => return Err("calendar not found: \{trimmed}")
    }
  }
  for id in self.calendar_order {
    match self.calendars.get(id) {
      Some(cal) => if cal.is_primary { return Ok(cal) }
      None => ()
    }
  }
  for id in self.calendar_order {
    match self.calendars.get(id) {
      Some(cal) => return Ok(cal)
      None => ()
    }
  }
  Err("no calendars configured")
}

///|
fn contact_matches_query(contact : ContactRecord, lower_q : String) -> Bool {
  if lower_q == "" {
    return true
  }
  if contact.given_name.to_lower().contains(lower_q) ||
    contact.family_name.to_lower().contains(lower_q) ||
    contact.display_name().to_lower().contains(lower_q) {
    return true
  }
  match contact.organization {
    Some(org) => if org.to_lower().contains(lower_q) { return true }
    None => ()
  }
  match contact.note {
    Some(n) => if n.to_lower().contains(lower_q) { return true }
    None => ()
  }
  for p in contact.phones {
    if p.value.to_lower().contains(lower_q) ||
      p.label.to_lower().contains(lower_q) {
      return true
    }
  }
  for e in contact.emails {
    if e.value.to_lower().contains(lower_q) ||
      e.label.to_lower().contains(lower_q) {
      return true
    }
  }
  for a in contact.addresses {
    if a.street.to_lower().contains(lower_q) ||
      a.city.to_lower().contains(lower_q) ||
      a.region.to_lower().contains(lower_q) ||
      a.postal_code.to_lower().contains(lower_q) ||
      a.country.to_lower().contains(lower_q) {
      return true
    }
  }
  false
}

///|
pub impl PimDriver for MemoryPimDriver with fn list_calendars(self) {
  if !self.available {
    return Err("calendar unavailable")
  }
  let out : Array[CalendarInfo] = []
  for id in self.calendar_order {
    match self.calendars.get(id) {
      Some(cal) => out.push(cal)
      None => ()
    }
  }
  Ok(out)
}

///|
pub impl PimDriver for MemoryPimDriver with fn query_events(
  self,
  start_ms,
  end_ms,
) {
  if !self.available {
    return Err("calendar unavailable")
  }
  if end_ms < start_ms {
    return Err("end_ms must be >= start_ms")
  }
  let out : Array[CalendarEvent] = []
  for _, ev in self.events {
    if ev.end_ms >= start_ms && ev.start_ms <= end_ms {
      out.push(ev)
    }
  }
  out.sort_by(fn(a, b) {
    if a.start_ms < b.start_ms {
      -1
    } else if a.start_ms > b.start_ms {
      1
    } else if a.end_ms < b.end_ms {
      -1
    } else if a.end_ms > b.end_ms {
      1
    } else {
      a.id.compare(b.id)
    }
  })
  Ok(out)
}

///|
pub impl PimDriver for MemoryPimDriver with fn upsert_event(self, event) {
  if !self.available {
    return Err("calendar unavailable")
  }
  if event.title.trim().to_owned() == "" {
    return Err("event title must not be empty")
  }
  if event.end_ms < event.start_ms {
    return Err("event end_ms must be >= start_ms")
  }
  match event.recurrence {
    Some(r) => if !r.is_valid() { return Err("invalid recurrence rule") }
    None => ()
  }
  let cal = match self.resolve_calendar_id(event.calendar_id) {
    Ok(c) => c
    Err(msg) => return Err(msg)
  }
  if cal.read_only {
    return Err("calendar is read-only: \{cal.id}")
  }
  let assigned_id = if event.id.trim().to_owned() == "" {
    let seq = self.next_event_id
    self.next_event_id += 1L
    "evt-\{seq}"
  } else {
    event.id.trim().to_owned()
  }
  let saved : CalendarEvent = { ..event, id: assigned_id, calendar_id: cal.id, }
  self.events.set(assigned_id, saved)
  self.notify_calendar_changed()
  Ok(saved)
}

///|
pub impl PimDriver for MemoryPimDriver with fn delete_event(self, id) {
  if !self.available {
    return Err("calendar unavailable")
  }
  match self.events.get(id) {
    None => Ok(false)
    Some(ev) => {
      match self.calendars.get(ev.calendar_id) {
        Some(cal) =>
          if cal.read_only {
            return Err("calendar is read-only: \{cal.id}")
          }
        None => ()
      }
      self.events.remove(id)
      self.notify_calendar_changed()
      Ok(true)
    }
  }
}

///|
pub impl PimDriver for MemoryPimDriver with fn on_calendar_changed(self, cb) {
  self.calendar_listeners.push(cb)
}

///|
pub impl PimDriver for MemoryPimDriver with fn search_contacts(self, query) {
  if !self.available {
    return Err("contacts unavailable")
  }
  let lower_q = query.trim().to_owned().to_lower()
  let out : Array[ContactRecord] = []
  for id in self.contact_order {
    match self.contacts.get(id) {
      Some(c) => if contact_matches_query(c, lower_q) { out.push(c) }
      None => ()
    }
  }
  Ok(out)
}

///|
pub impl PimDriver for MemoryPimDriver with fn get_contact(self, id) {
  if !self.available {
    return Err("contacts unavailable")
  }
  Ok(self.contacts.get(id))
}

///|
pub impl PimDriver for MemoryPimDriver with fn upsert_contact(self, contact) {
  if !self.available {
    return Err("contacts unavailable")
  }
  if contact.display_name() == "" {
    return Err("contact must have given_name, family_name, or organization")
  }
  let assigned_id = if contact.id.trim().to_owned() == "" {
    let seq = self.next_contact_id
    self.next_contact_id += 1L
    "contact-\{seq}"
  } else {
    contact.id.trim().to_owned()
  }
  let saved : ContactRecord = {
    ..contact,
    id: assigned_id,
    phones: contact.phones.copy(),
    emails: contact.emails.copy(),
    addresses: contact.addresses.copy(),
  }
  if !self.contacts.contains(assigned_id) {
    self.contact_order.push(assigned_id)
  }
  self.contacts.set(assigned_id, saved)
  Ok(saved)
}

///|
pub impl PimDriver for MemoryPimDriver with fn delete_contact(self, id) {
  if !self.available {
    return Err("contacts unavailable")
  }
  if !self.contacts.contains(id) {
    return Ok(false)
  }
  self.contacts.remove(id)
  let next_order : Array[String] = []
  for cid in self.contact_order {
    if cid != id {
      next_order.push(cid)
    }
  }
  self.contact_order.clear()
  for cid in next_order {
    self.contact_order.push(cid)
  }
  Ok(true)
}

///|
pub impl PimDriver for MemoryPimDriver with fn list_reminders(
  self,
  include_completed,
) {
  if !self.available {
    return Err("reminders unavailable")
  }
  let out : Array[ReminderItem] = []
  for id in self.reminder_order {
    match self.reminders.get(id) {
      Some(rem) => if include_completed || !rem.completed { out.push(rem) }
      None => ()
    }
  }
  Ok(out)
}

///|
pub impl PimDriver for MemoryPimDriver with fn upsert_reminder(self, reminder) {
  if !self.available {
    return Err("reminders unavailable")
  }
  if reminder.title.trim().to_owned() == "" {
    return Err("reminder title must not be empty")
  }
  let assigned_id = if reminder.id.trim().to_owned() == "" {
    let seq = self.next_reminder_id
    self.next_reminder_id += 1L
    "rem-\{seq}"
  } else {
    reminder.id.trim().to_owned()
  }
  let saved : ReminderItem = { ..reminder, id: assigned_id, }
  if !self.reminders.contains(assigned_id) {
    self.reminder_order.push(assigned_id)
  }
  self.reminders.set(assigned_id, saved)
  Ok(saved)
}

///|
pub impl PimDriver for MemoryPimDriver with fn complete_reminder(
  self,
  id,
  completed,
) {
  if !self.available {
    return Err("reminders unavailable")
  }
  match self.reminders.get(id) {
    None => Err("reminder not found: \{id}")
    Some(rem) => {
      let updated : ReminderItem = { ..rem, completed, }
      self.reminders.set(id, updated)
      Ok(updated)
    }
  }
}

///|
/// High-level portable host facade and JSON op dispatcher over any `PimDriver`.
pub struct PimHost(&PimDriver)

///|
/// Wraps a concrete `PimDriver` implementation in a `PimHost`.
pub fn[D : PimDriver] PimHost::new(driver : D) -> PimHost {
  PimHost(driver)
}

///|
/// Wraps a trait object `&PimDriver` in a `PimHost`.
pub fn PimHost::new_dyn(driver : &PimDriver) -> PimHost {
  PimHost(driver)
}

///|
/// Lists all calendars visible to the application.
pub fn PimHost::list_calendars(
  self : PimHost,
) -> Result[Array[CalendarInfo], String] {
  self.0.list_calendars()
}

///|
/// Queries calendar events overlapping `[start_ms, end_ms]`.
pub fn PimHost::query_events(
  self : PimHost,
  start_ms : Int64,
  end_ms : Int64,
) -> Result[Array[CalendarEvent], String] {
  if end_ms < start_ms {
    return Err("end_ms must be >= start_ms")
  }
  self.0.query_events(start_ms, end_ms)
}

///|
/// Creates or updates a calendar event.
pub fn PimHost::upsert_event(
  self : PimHost,
  event : CalendarEvent,
) -> Result[CalendarEvent, String] {
  if event.title.trim().to_owned() == "" {
    return Err("event title must not be empty")
  }
  if event.end_ms < event.start_ms {
    return Err("event end_ms must be >= start_ms")
  }
  match event.recurrence {
    Some(r) => if !r.is_valid() { return Err("invalid recurrence rule") }
    None => ()
  }
  self.0.upsert_event(event)
}

///|
/// Deletes a calendar event by identifier.
pub fn PimHost::delete_event(
  self : PimHost,
  id : String,
) -> Result[Bool, String] {
  if id.trim().to_owned() == "" {
    return Err("event id must not be empty")
  }
  self.0.delete_event(id)
}

///|
/// Registers a listener invoked when calendars or events change.
pub fn PimHost::on_calendar_changed(self : PimHost, cb : () -> Unit) -> Unit {
  self.0.on_calendar_changed(cb)
}

///|
/// Searches contacts matching `query` (empty string returns all contacts).
pub fn PimHost::search_contacts(
  self : PimHost,
  query : String,
) -> Result[Array[ContactRecord], String] {
  self.0.search_contacts(query)
}

///|
/// Fetches a contact by identifier.
pub fn PimHost::get_contact(
  self : PimHost,
  id : String,
) -> Result[ContactRecord?, String] {
  if id.trim().to_owned() == "" {
    return Err("contact id must not be empty")
  }
  self.0.get_contact(id)
}

///|
/// Creates or updates a contact record.
pub fn PimHost::upsert_contact(
  self : PimHost,
  contact : ContactRecord,
) -> Result[ContactRecord, String] {
  if contact.display_name() == "" {
    return Err("contact must have given_name, family_name, or organization")
  }
  self.0.upsert_contact(contact)
}

///|
/// Deletes a contact by identifier.
pub fn PimHost::delete_contact(
  self : PimHost,
  id : String,
) -> Result[Bool, String] {
  if id.trim().to_owned() == "" {
    return Err("contact id must not be empty")
  }
  self.0.delete_contact(id)
}

///|
/// Lists reminders, optionally including completed items.
pub fn PimHost::list_reminders(
  self : PimHost,
  include_completed : Bool,
) -> Result[Array[ReminderItem], String] {
  self.0.list_reminders(include_completed)
}

///|
/// Creates or updates a reminder item.
pub fn PimHost::upsert_reminder(
  self : PimHost,
  reminder : ReminderItem,
) -> Result[ReminderItem, String] {
  if reminder.title.trim().to_owned() == "" {
    return Err("reminder title must not be empty")
  }
  self.0.upsert_reminder(reminder)
}

///|
/// Updates the completion status of a reminder by identifier.
pub fn PimHost::complete_reminder(
  self : PimHost,
  id : String,
  completed : Bool,
) -> Result[ReminderItem, String] {
  if id.trim().to_owned() == "" {
    return Err("reminder id must not be empty")
  }
  self.0.complete_reminder(id, completed)
}

///|
fn pim_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn pim_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn parse_payload_object(
  payload_json : String,
) -> Result[Map[String, Json], String] {
  if payload_json.trim().to_owned() == "" {
    return Ok(Map([]))
  }
  let parsed = @json.parse(payload_json) catch {
    err => return Err("invalid json: \{err}")
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("payload must be a JSON object")
  }
}

///|
/// Dispatches a PIM RPC operation `(op, payload_json)` and returns a JSON response.
///
/// Supported ops (snake_case and camelCase aliases):
/// `list_calendars`, `query_events`, `upsert_event`, `delete_event`,
/// `search_contacts`, `get_contact`, `upsert_contact`, `delete_contact`,
/// `list_reminders`, `upsert_reminder`, `complete_reminder`.
pub fn PimHost::dispatch_op(
  self : PimHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match parse_payload_object(payload_json) {
    Ok(m) => m
    Err(msg) => return pim_err_json(msg)
  }
  match op {
    "list_calendars" | "listCalendars" =>
      match self.list_calendars() {
        Ok(cals) => {
          let arr : Array[Json] = Array(capacity=cals.length())
          for c in cals {
            arr.push(c.to_json())
          }
          pim_ok_json([("calendars", Json::array(arr))])
        }
        Err(msg) => pim_err_json(msg)
      }
    "query_events" | "queryEvents" => {
      let start_ms = match obj.get("start_ms") {
        Some(Number(n, ..)) => n.to_int64()
        _ => return pim_err_json("missing numeric field 'start_ms'")
      }
      let end_ms = match obj.get("end_ms") {
        Some(Number(n, ..)) => n.to_int64()
        _ => return pim_err_json("missing numeric field 'end_ms'")
      }
      match self.query_events(start_ms, end_ms) {
        Ok(events) => {
          let arr : Array[Json] = Array(capacity=events.length())
          for e in events {
            arr.push(e.to_json())
          }
          pim_ok_json([("events", Json::array(arr))])
        }
        Err(msg) => pim_err_json(msg)
      }
    }
    "upsert_event" | "upsertEvent" => {
      let ev_json = match obj.get("event") {
        Some(v) => v
        None => Json::object(obj)
      }
      let ev = match CalendarEvent::from_json(ev_json) {
        Ok(v) => v
        Err(msg) => return pim_err_json(msg)
      }
      match self.upsert_event(ev) {
        Ok(saved) => pim_ok_json([("event", saved.to_json())])
        Err(msg) => pim_err_json(msg)
      }
    }
    "delete_event" | "deleteEvent" => {
      let id = match obj.get("id") {
        Some(String(s)) => s
        _ => return pim_err_json("missing string field 'id'")
      }
      match self.delete_event(id) {
        Ok(deleted) => pim_ok_json([("deleted", Json::boolean(deleted))])
        Err(msg) => pim_err_json(msg)
      }
    }
    "search_contacts" | "searchContacts" => {
      let query = json_str_or(obj, "query", "")
      match self.search_contacts(query) {
        Ok(contacts) => {
          let arr : Array[Json] = Array(capacity=contacts.length())
          for c in contacts {
            arr.push(c.to_json())
          }
          pim_ok_json([("contacts", Json::array(arr))])
        }
        Err(msg) => pim_err_json(msg)
      }
    }
    "get_contact" | "getContact" => {
      let id = match obj.get("id") {
        Some(String(s)) => s
        _ => return pim_err_json("missing string field 'id'")
      }
      match self.get_contact(id) {
        Ok(Some(c)) => pim_ok_json([("contact", c.to_json())])
        Ok(None) => pim_ok_json([("contact", Json::null())])
        Err(msg) => pim_err_json(msg)
      }
    }
    "upsert_contact" | "upsertContact" => {
      let contact_json = match obj.get("contact") {
        Some(v) => v
        None => Json::object(obj)
      }
      let contact = match ContactRecord::from_json(contact_json) {
        Ok(v) => v
        Err(msg) => return pim_err_json(msg)
      }
      match self.upsert_contact(contact) {
        Ok(saved) => pim_ok_json([("contact", saved.to_json())])
        Err(msg) => pim_err_json(msg)
      }
    }
    "delete_contact" | "deleteContact" => {
      let id = match obj.get("id") {
        Some(String(s)) => s
        _ => return pim_err_json("missing string field 'id'")
      }
      match self.delete_contact(id) {
        Ok(deleted) => pim_ok_json([("deleted", Json::boolean(deleted))])
        Err(msg) => pim_err_json(msg)
      }
    }
    "list_reminders" | "listReminders" => {
      let include_completed = json_bool_or(obj, "include_completed", false)
      match self.list_reminders(include_completed) {
        Ok(reminders) => {
          let arr : Array[Json] = Array(capacity=reminders.length())
          for r in reminders {
            arr.push(r.to_json())
          }
          pim_ok_json([("reminders", Json::array(arr))])
        }
        Err(msg) => pim_err_json(msg)
      }
    }
    "upsert_reminder" | "upsertReminder" => {
      let rem_json = match obj.get("reminder") {
        Some(v) => v
        None => Json::object(obj)
      }
      let rem = match ReminderItem::from_json(rem_json) {
        Ok(v) => v
        Err(msg) => return pim_err_json(msg)
      }
      match self.upsert_reminder(rem) {
        Ok(saved) => pim_ok_json([("reminder", saved.to_json())])
        Err(msg) => pim_err_json(msg)
      }
    }
    "complete_reminder" | "completeReminder" => {
      let id = match obj.get("id") {
        Some(String(s)) => s
        _ => return pim_err_json("missing string field 'id'")
      }
      let completed = json_bool_or(obj, "completed", true)
      match self.complete_reminder(id, completed) {
        Ok(updated) => pim_ok_json([("reminder", updated.to_json())])
        Err(msg) => pim_err_json(msg)
      }
    }
    _ => pim_err_json("unknown pim op: \{op}")
  }
}
