///|
/// Mail/SMS composers, in-app browser (`SFSafariViewController` / Chrome Custom
/// Tabs), inbound share intake, and RFC 3986 `mailto:` / `sms:` URI builders
/// (`supported_targets = "native+js"`, 0 C stubs).

///|
/// File attachment for a mail or message composer request.
#derive(Eq, Debug)
pub(all) struct MailAttachment {
  path : String
  mime_type : String
  filename : String
}

///|
/// Creates a `MailAttachment`.
pub fn MailAttachment::new(
  path : String,
  mime_type : String,
  filename : String,
) -> MailAttachment {
  { path, mime_type, filename, }
}

///|
/// Specification for presenting a native email composer or generating a
/// `mailto:` fallback URI.
#derive(Eq, Debug)
pub(all) struct MailComposeSpec {
  to : Array[String]
  cc : Array[String]
  bcc : Array[String]
  subject : String
  body : String
  is_html : Bool
  attachments : Array[MailAttachment]
}

///|
/// Creates a `MailComposeSpec` with optional fields defaulting to empty values.
pub fn MailComposeSpec::new(
  to~ : Array[String] = [],
  cc~ : Array[String] = [],
  bcc~ : Array[String] = [],
  subject~ : String = "",
  body~ : String = "",
  is_html~ : Bool = false,
  attachments~ : Array[MailAttachment] = [],
) -> MailComposeSpec {
  { to, cc, bcc, subject, body, is_html, attachments, }
}

///|
/// Specification for presenting a native SMS/MMS composer or generating an
/// `sms:` fallback URI.
#derive(Eq, Debug)
pub(all) struct MessageComposeSpec {
  recipients : Array[String]
  body : String
  attachments : Array[MailAttachment]
}

///|
/// Creates a `MessageComposeSpec` with optional fields defaulting to empty values.
pub fn MessageComposeSpec::new(
  recipients~ : Array[String] = [],
  body~ : String = "",
  attachments~ : Array[MailAttachment] = [],
) -> MessageComposeSpec {
  { recipients, body, attachments, }
}

///|
/// Outcome returned by mail and message composer flows.
#derive(Eq, Debug)
pub(all) enum ComposeOutcome {
  Sent
  SavedDraft
  Cancelled
  Unavailable(String)
  Failed(String)
}

///|
/// Returns the stable wire string name for a `ComposeOutcome`.
pub fn ComposeOutcome::wire_name(self : ComposeOutcome) -> String {
  match self {
    Sent => "sent"
    SavedDraft => "saved_draft"
    Cancelled => "cancelled"
    Unavailable(_) => "unavailable"
    Failed(_) => "failed"
  }
}

///|
/// Dismiss button style for an in-app browser sheet.
#derive(Eq, Debug)
pub(all) enum BrowserDismissStyle {
  Done
  Close
  Cancel
}

///|
/// Returns the stable wire string name for a `BrowserDismissStyle`.
pub fn BrowserDismissStyle::wire_name(self : BrowserDismissStyle) -> String {
  match self {
    Done => "done"
    Close => "close"
    Cancel => "cancel"
  }
}

///|
/// Parses a wire string name into a `BrowserDismissStyle`.
pub fn BrowserDismissStyle::from_wire_name(
  name : String,
) -> BrowserDismissStyle? {
  match name {
    "done" => Some(Done)
    "close" => Some(Close)
    "cancel" => Some(Cancel)
    _ => None
  }
}

///|
/// Configuration for presenting an in-app browser (`SFSafariViewController` /
/// Android Custom Tabs).
#derive(Eq, Debug)
pub(all) struct InAppBrowserSpec {
  url : String
  bar_tint_hex : String?
  control_tint_hex : String?
  reader_mode : Bool
  dismiss_style : BrowserDismissStyle
}

///|
/// Creates an `InAppBrowserSpec`.
pub fn InAppBrowserSpec::new(
  url : String,
  bar_tint_hex~ : String? = None,
  control_tint_hex~ : String? = None,
  reader_mode~ : Bool = false,
  dismiss_style~ : BrowserDismissStyle = Done,
) -> InAppBrowserSpec {
  { url, bar_tint_hex, control_tint_hex, reader_mode, dismiss_style, }
}

///|
/// Kind of payload received by the app via OS share extension / `ACTION_SEND`.
#derive(Eq, Debug)
pub(all) enum InboundShareKind {
  Text
  Url
  Image
  Video
  Audio
  File
}

///|
/// Returns the stable wire string name for an `InboundShareKind`.
pub fn InboundShareKind::wire_name(self : InboundShareKind) -> String {
  match self {
    Text => "text"
    Url => "url"
    Image => "image"
    Video => "video"
    Audio => "audio"
    File => "file"
  }
}

///|
/// Parses a wire string name into an `InboundShareKind`.
pub fn InboundShareKind::from_wire_name(name : String) -> InboundShareKind? {
  match name {
    "text" => Some(Text)
    "url" => Some(Url)
    "image" => Some(Image)
    "video" => Some(Video)
    "audio" => Some(Audio)
    "file" => Some(File)
    _ => None
  }
}

///|
/// A single item shared into the application from another app or OS share target.
#derive(Eq, Debug)
pub(all) struct SharedInboundItem {
  kind : InboundShareKind
  text : String?
  url : String?
  file_path : String?
  mime_type : String
  size_bytes : Int64
}

///|
/// Creates a `SharedInboundItem`.
pub fn SharedInboundItem::new(
  kind : InboundShareKind,
  text~ : String? = None,
  url~ : String? = None,
  file_path~ : String? = None,
  mime_type~ : String = "",
  size_bytes~ : Int64 = 0L,
) -> SharedInboundItem {
  { kind, text, url, file_path, mime_type, size_bytes, }
}

///|
let uri_hex_digits : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F',
]

///|
fn write_pct_byte(buf : StringBuilder, byte : Int32) -> Unit {
  buf.write_char('%')
  buf.write_char(uri_hex_digits[(byte >> 4) & 0xF])
  buf.write_char(uri_hex_digits[byte & 0xF])
}

///|
fn is_rfc3986_unreserved(cp : Int32) -> Bool {
  (cp >= 0x41 && cp <= 0x5A) || // A-Z
  (cp >= 0x61 && cp <= 0x7A) || // a-z
  (cp >= 0x30 && cp <= 0x39) || // 0-9
  cp == 0x2D || // -
  cp == 0x2E || // .
  cp == 0x5F || // _
  cp == 0x7E // ~
}

///|
fn write_utf8_pct_char(buf : StringBuilder, c : Char) -> Unit {
  let cp = c.to_int()
  if cp < 0x80 {
    write_pct_byte(buf, cp)
  } else if cp < 0x800 {
    write_pct_byte(buf, 0xC0 | (cp >> 6))
    write_pct_byte(buf, 0x80 | (cp & 0x3F))
  } else if cp < 0x10000 {
    write_pct_byte(buf, 0xE0 | (cp >> 12))
    write_pct_byte(buf, 0x80 | ((cp >> 6) & 0x3F))
    write_pct_byte(buf, 0x80 | (cp & 0x3F))
  } else {
    write_pct_byte(buf, 0xF0 | (cp >> 18))
    write_pct_byte(buf, 0x80 | ((cp >> 12) & 0x3F))
    write_pct_byte(buf, 0x80 | ((cp >> 6) & 0x3F))
    write_pct_byte(buf, 0x80 | (cp & 0x3F))
  }
}

///|
/// RFC 3986 percent-encodes a UTF-8 string, leaving only unreserved characters
/// (`A-Z`, `a-z`, `0-9`, `-`, `.`, `_`, `~`) unencoded.
pub fn percent_encode_rfc3986(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    let cp = c.to_int()
    if is_rfc3986_unreserved(cp) {
      buf.write_char(c)
    } else {
      write_utf8_pct_char(buf, c)
    }
  }
  buf.to_string()
}

///|
fn encode_mailto_addr(addr : String) -> String {
  let buf = StringBuilder()
  for c in addr {
    let cp = c.to_int()
    if is_rfc3986_unreserved(cp) || cp == 0x40 || cp == 0x2B {
      // unreserved + '@' + '+'
      buf.write_char(c)
    } else {
      write_utf8_pct_char(buf, c)
    }
  }
  buf.to_string()
}

///|
fn encode_sms_recipient(recipient : String) -> String {
  let buf = StringBuilder()
  for c in recipient {
    let cp = c.to_int()
    if is_rfc3986_unreserved(cp) || cp == 0x2B {
      // unreserved + '+'
      buf.write_char(c)
    } else {
      write_utf8_pct_char(buf, c)
    }
  }
  buf.to_string()
}

///|
fn join_encoded_addrs(
  addrs : Array[String],
  encoder : (String) -> String,
) -> String {
  let buf = StringBuilder()
  let mut first = true
  for raw in addrs {
    let trimmed = raw.trim().to_owned()
    if trimmed == "" {
      continue
    }
    if !first {
      buf.write_char(',')
    }
    first = false
    buf.write_string(encoder(trimmed))
  }
  buf.to_string()
}

///|
/// Builds an RFC 6068 `mailto:` URI with RFC 3986 percent-encoding for
/// desktop/fallback URI launchers.
pub fn build_mailto_uri(spec : MailComposeSpec) -> String {
  let buf = StringBuilder()
  buf.write_string("mailto:")
  buf.write_string(join_encoded_addrs(spec.to, encode_mailto_addr))
  let params : Array[String] = []
  let cc_joined = join_encoded_addrs(spec.cc, encode_mailto_addr)
  if cc_joined != "" {
    params.push("cc=\{cc_joined}")
  }
  let bcc_joined = join_encoded_addrs(spec.bcc, encode_mailto_addr)
  if bcc_joined != "" {
    params.push("bcc=\{bcc_joined}")
  }
  if spec.subject != "" {
    params.push("subject=\{percent_encode_rfc3986(spec.subject)}")
  }
  if spec.body != "" {
    params.push("body=\{percent_encode_rfc3986(spec.body)}")
  }
  if params.length() > 0 {
    buf.write_char('?')
    for i = 0; i < params.length(); i = i + 1 {
      if i > 0 {
        buf.write_char('&')
      }
      buf.write_string(params[i])
    }
  }
  buf.to_string()
}

///|
/// Builds an RFC 5724 `sms:` URI with RFC 3986 percent-encoding for
/// desktop/fallback URI launchers.
pub fn build_sms_uri(spec : MessageComposeSpec) -> String {
  let buf = StringBuilder()
  buf.write_string("sms:")
  buf.write_string(join_encoded_addrs(spec.recipients, encode_sms_recipient))
  if spec.body != "" {
    buf.write_string("?body=")
    buf.write_string(percent_encode_rfc3986(spec.body))
  }
  buf.to_string()
}

///|
impl ShareDriver with fn can_compose_mail(_self) {
  false
}

///|
impl ShareDriver with fn compose_mail(_self, _spec) {
  Unavailable("mail composer unsupported on this platform")
}

///|
impl ShareDriver with fn can_compose_message(_self) {
  false
}

///|
impl ShareDriver with fn compose_message(_self, _spec) {
  Unavailable("message composer unsupported on this platform")
}

///|
impl ShareDriver with fn open_in_app_browser(_self, _spec) {
  Err("in-app browser unsupported on this platform")
}

///|
impl ShareDriver with fn close_in_app_browser(_self) {
  false
}

///|
impl ShareDriver with fn drain_inbound_shares(_self) {
  []
}

///|
impl ShareDriver with fn on_inbound_share(_self, _cb) {
  -1
}

///|
impl ShareDriver with fn off_inbound_share(_self, _id) {
  false
}

///|
/// Sets the next `ComposeOutcome` returned by `MemoryShareDriver::compose_mail`
/// and `MemoryShareDriver::compose_message`.
pub fn MemoryShareDriver::set_next_compose_outcome(
  self : MemoryShareDriver,
  outcome : ComposeOutcome,
) -> Unit {
  self.next_compose_outcome = outcome
}

///|
/// Overrides whether mail composition is reported as supported.
pub fn MemoryShareDriver::set_mail_supported(
  self : MemoryShareDriver,
  supported : Bool,
) -> Unit {
  self.mail_supported = supported
}

///|
/// Overrides whether message composition is reported as supported.
pub fn MemoryShareDriver::set_message_supported(
  self : MemoryShareDriver,
  supported : Bool,
) -> Unit {
  self.message_supported = supported
}

///|
/// Overrides whether the in-app browser is reported as supported.
pub fn MemoryShareDriver::set_browser_supported(
  self : MemoryShareDriver,
  supported : Bool,
) -> Unit {
  self.browser_supported = supported
}

///|
/// Pushes a simulated inbound share item into the queue and notifies all active
/// `on_inbound_share` listeners.
pub fn MemoryShareDriver::push_inbound_share(
  self : MemoryShareDriver,
  item : SharedInboundItem,
) -> Unit {
  self.inbound_queue.push(item)
  self.inbound_listeners.each(fn(_id, cb) { cb(item) })
}

///|
/// Returns a snapshot of all mail composition requests recorded by the driver.
pub fn MemoryShareDriver::recorded_mails(
  self : MemoryShareDriver,
) -> Array[MailComposeSpec] {
  self.recorded_mails.copy()
}

///|
/// Returns a snapshot of all message composition requests recorded by the driver.
pub fn MemoryShareDriver::recorded_messages(
  self : MemoryShareDriver,
) -> Array[MessageComposeSpec] {
  self.recorded_messages.copy()
}

///|
/// Returns a snapshot of all in-app browser specs opened by the driver.
pub fn MemoryShareDriver::opened_browsers(
  self : MemoryShareDriver,
) -> Array[InAppBrowserSpec] {
  self.opened_browsers.copy()
}

///|
/// Returns whether the simulated in-app browser is currently open.
pub fn MemoryShareDriver::is_browser_open(self : MemoryShareDriver) -> Bool {
  self.browser_open
}

///|
pub impl ShareDriver for MemoryShareDriver with fn can_compose_mail(self) {
  self.supported && self.mail_supported
}

///|
pub impl ShareDriver for MemoryShareDriver with fn compose_mail(self, spec) {
  if !(self.supported && self.mail_supported) {
    return Unavailable("mail composer unsupported")
  }
  self.recorded_mails.push(spec)
  self.next_compose_outcome
}

///|
pub impl ShareDriver for MemoryShareDriver with fn can_compose_message(self) {
  self.supported && self.message_supported
}

///|
pub impl ShareDriver for MemoryShareDriver with fn compose_message(self, spec) {
  if !(self.supported && self.message_supported) {
    return Unavailable("message composer unsupported")
  }
  self.recorded_messages.push(spec)
  self.next_compose_outcome
}

///|
pub impl ShareDriver for MemoryShareDriver with fn open_in_app_browser(
  self,
  spec,
) {
  if !(self.supported && self.browser_supported) {
    return Err("in-app browser unsupported")
  }
  self.opened_browsers.push(spec)
  self.browser_open = true
  Ok(())
}

///|
pub impl ShareDriver for MemoryShareDriver with fn close_in_app_browser(self) {
  if !self.browser_open {
    return false
  }
  self.browser_open = false
  true
}

///|
pub impl ShareDriver for MemoryShareDriver with fn drain_inbound_shares(self) {
  let out = self.inbound_queue.copy()
  self.inbound_queue.clear()
  out
}

///|
pub impl ShareDriver for MemoryShareDriver with fn on_inbound_share(self, cb) {
  if !self.supported {
    return -1
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.inbound_listeners.set(id, cb)
  id
}

///|
pub impl ShareDriver for MemoryShareDriver with fn off_inbound_share(self, id) {
  if self.inbound_listeners.contains(id) {
    self.inbound_listeners.remove(id)
    true
  } else {
    false
  }
}

///|
fn validate_attachments(attachments : Array[MailAttachment]) -> String? {
  for att in attachments {
    if att.path == "" || att.path.contains("\u0000") || att.path.contains("..") {
      return Some("unsafe attachment path: \{att.path}")
    }
  }
  None
}

///|
/// Returns whether the underlying share driver is supported.
pub fn ShareHost::is_supported(self : ShareHost) -> Bool {
  self.0.is_supported()
}

///|
/// Returns whether native mail composition is available.
pub fn ShareHost::can_compose_mail(self : ShareHost) -> Bool {
  self.0.can_compose_mail()
}

///|
/// Validates attachment paths and presents the native mail composer.
pub fn ShareHost::compose_mail(
  self : ShareHost,
  spec : MailComposeSpec,
) -> ComposeOutcome {
  match validate_attachments(spec.attachments) {
    Some(err) => Failed(err)
    None => self.0.compose_mail(spec)
  }
}

///|
/// Returns whether native SMS/message composition is available.
pub fn ShareHost::can_compose_message(self : ShareHost) -> Bool {
  self.0.can_compose_message()
}

///|
/// Validates attachment paths and presents the native SMS/message composer.
pub fn ShareHost::compose_message(
  self : ShareHost,
  spec : MessageComposeSpec,
) -> ComposeOutcome {
  match validate_attachments(spec.attachments) {
    Some(err) => Failed(err)
    None => self.0.compose_message(spec)
  }
}

///|
/// Validates the target URL (`http://` or `https://`) and opens the in-app
/// browser.
pub fn ShareHost::open_in_app_browser(
  self : ShareHost,
  spec : InAppBrowserSpec,
) -> Result[Unit, String] {
  let trimmed = spec.url.trim().to_owned()
  if !trimmed.has_prefix("http://") && !trimmed.has_prefix("https://") {
    return Err("in-app browser requires an http:// or https:// URL")
  }
  self.0.open_in_app_browser(spec)
}

///|
/// Dismisses the currently open in-app browser if any.
pub fn ShareHost::close_in_app_browser(self : ShareHost) -> Bool {
  self.0.close_in_app_browser()
}

///|
/// Drains all queued inbound share items received by the app.
pub fn ShareHost::drain_inbound_shares(
  self : ShareHost,
) -> Array[SharedInboundItem] {
  self.0.drain_inbound_shares()
}

///|
/// Registers a listener for inbound share items; returns a handle (`>= 0`) or
/// `-1` when unsupported.
pub fn ShareHost::on_inbound_share(
  self : ShareHost,
  cb : (SharedInboundItem) -> Unit,
) -> Int32 {
  self.0.on_inbound_share(cb)
}

///|
/// Unregisters a previously registered inbound share listener.
pub fn ShareHost::off_inbound_share(self : ShareHost, id : Int32) -> Bool {
  self.0.off_inbound_share(id)
}

///|
fn share_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn share_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn share_parse_payload_obj(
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
fn share_opt_string(
  obj : Map[String, Json],
  k1 : String,
  k2 : String,
) -> Result[String?, String] {
  let val = match obj.get(k1) {
    Some(v) => Some(v)
    None => obj.get(k2)
  }
  match val {
    None | Some(Null) => Ok(None)
    Some(String(s)) => Ok(Some(s))
    _ => Err("field '\{k1}' must be a string or null")
  }
}

///|
fn share_bool_or(
  obj : Map[String, Json],
  k1 : String,
  k2 : String,
  default : Bool,
) -> Bool {
  let val = match obj.get(k1) {
    Some(v) => Some(v)
    None => obj.get(k2)
  }
  match val {
    Some(True) => true
    Some(False) => false
    _ => default
  }
}

///|
fn share_string_array(
  obj : Map[String, Json],
  key : String,
) -> Result[Array[String], String] {
  match obj.get(key) {
    None | Some(Null) => Ok([])
    Some(Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => return Err("field '\{key}' entries must be strings")
        }
      }
      Ok(out)
    }
    _ => Err("field '\{key}' must be an array of strings")
  }
}

///|
fn share_parse_attachments(
  obj : Map[String, Json],
) -> Result[Array[MailAttachment], String] {
  match obj.get("attachments") {
    None | Some(Null) => Ok([])
    Some(Array(items)) => {
      let out : Array[MailAttachment] = []
      for item in items {
        match item {
          Object(am) => {
            let path = match am.get("path") {
              Some(String(s)) => s
              _ => return Err("attachment missing string field 'path'")
            }
            let mime_type = match am.get("mime_type") {
              Some(String(s)) => s
              None =>
                match am.get("mimeType") {
                  Some(String(s)) => s
                  _ => "application/octet-stream"
                }
              _ => return Err("attachment field 'mime_type' must be a string")
            }
            let filename = match am.get("filename") {
              Some(String(s)) => s
              None => ""
              _ => return Err("attachment field 'filename' must be a string")
            }
            out.push({ path, mime_type, filename, })
          }
          _ => return Err("each attachment must be a JSON object")
        }
      }
      Ok(out)
    }
    _ => Err("field 'attachments' must be an array")
  }
}

///|
fn share_parse_mail_spec(
  obj : Map[String, Json],
) -> Result[MailComposeSpec, String] {
  let to = match share_string_array(obj, "to") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cc = match share_string_array(obj, "cc") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let bcc = match share_string_array(obj, "bcc") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let subject = match share_opt_string(obj, "subject", "subject") {
    Ok(v) => v.unwrap_or("")
    Err(e) => return Err(e)
  }
  let body = match share_opt_string(obj, "body", "body") {
    Ok(v) => v.unwrap_or("")
    Err(e) => return Err(e)
  }
  let is_html = share_bool_or(obj, "is_html", "isHtml", false)
  let attachments = match share_parse_attachments(obj) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ to, cc, bcc, subject, body, is_html, attachments, })
}

///|
fn share_parse_message_spec(
  obj : Map[String, Json],
) -> Result[MessageComposeSpec, String] {
  let recipients = match share_string_array(obj, "recipients") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let body = match share_opt_string(obj, "body", "body") {
    Ok(v) => v.unwrap_or("")
    Err(e) => return Err(e)
  }
  let attachments = match share_parse_attachments(obj) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ recipients, body, attachments, })
}

///|
fn compose_outcome_json(outcome : ComposeOutcome) -> String {
  match outcome {
    Sent => share_ok_json([("status", Json::string("sent"))])
    SavedDraft => share_ok_json([("status", Json::string("saved_draft"))])
    Cancelled => share_ok_json([("status", Json::string("cancelled"))])
    Unavailable(msg) => {
      let obj : Map[String, Json] = Map([])
      obj.set("ok", Json::boolean(false))
      obj.set("status", Json::string("unavailable"))
      obj.set("error", Json::string(msg))
      Json::object(obj).stringify()
    }
    Failed(msg) => {
      let obj : Map[String, Json] = Map([])
      obj.set("ok", Json::boolean(false))
      obj.set("status", Json::string("failed"))
      obj.set("error", Json::string(msg))
      Json::object(obj).stringify()
    }
  }
}

///|
fn inbound_item_to_json(item : SharedInboundItem) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("kind", Json::string(item.kind.wire_name()))
  m.set(
    "text",
    match item.text {
      Some(s) => Json::string(s)
      None => Json::null()
    },
  )
  m.set(
    "url",
    match item.url {
      Some(s) => Json::string(s)
      None => Json::null()
    },
  )
  m.set(
    "file_path",
    match item.file_path {
      Some(s) => Json::string(s)
      None => Json::null()
    },
  )
  m.set("mime_type", Json::string(item.mime_type))
  m.set("size_bytes", Json::number(item.size_bytes.to_double()))
  Json::object(m)
}

///|
/// Dispatches a JSON share RPC operation `(op, payload_json)` and returns a
/// structured JSON response (`{"ok": true, ...}` or `{"ok": false, "error": ...}`).
pub fn ShareHost::dispatch_op(
  self : ShareHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match share_parse_payload_obj(payload_json) {
    Ok(m) => m
    Err(msg) => return share_err_json(msg)
  }
  match op {
    "is_supported" | "isSupported" =>
      share_ok_json([("supported", Json::boolean(self.is_supported()))])
    "share" => {
      let title = match share_opt_string(obj, "title", "title") {
        Ok(v) => v
        Err(e) => return share_err_json(e)
      }
      let text = match share_opt_string(obj, "text", "text") {
        Ok(v) => v
        Err(e) => return share_err_json(e)
      }
      let url = match share_opt_string(obj, "url", "url") {
        Ok(v) => v
        Err(e) => return share_err_json(e)
      }
      let files = match share_string_array(obj, "files") {
        Ok(v) => v
        Err(e) => return share_err_json(e)
      }
      match self.share({ title, text, url, files, }) {
        Completed(activity) =>
          share_ok_json([
            ("status", Json::string("completed")),
            (
              "activity_type",
              match activity {
                Some(a) => Json::string(a)
                None => Json::null()
              },
            ),
          ])
        Cancelled => share_ok_json([("status", Json::string("cancelled"))])
        Failed(msg) => share_err_json(msg)
      }
    }
    "can_compose_mail" | "canComposeMail" =>
      share_ok_json([("supported", Json::boolean(self.can_compose_mail()))])
    "compose_mail" | "composeMail" => {
      let spec = match share_parse_mail_spec(obj) {
        Ok(s) => s
        Err(msg) => return share_err_json(msg)
      }
      compose_outcome_json(self.compose_mail(spec))
    }
    "can_compose_message" | "canComposeMessage" =>
      share_ok_json([("supported", Json::boolean(self.can_compose_message()))])
    "compose_message" | "composeMessage" => {
      let spec = match share_parse_message_spec(obj) {
        Ok(s) => s
        Err(msg) => return share_err_json(msg)
      }
      compose_outcome_json(self.compose_message(spec))
    }
    "open_in_app_browser" | "openInAppBrowser" => {
      let url = match obj.get("url") {
        Some(String(s)) => s
        _ => return share_err_json("missing string field 'url'")
      }
      let bar_tint_hex = match
        share_opt_string(obj, "bar_tint_hex", "barTintHex") {
        Ok(v) => v
        Err(e) => return share_err_json(e)
      }
      let control_tint_hex = match
        share_opt_string(obj, "control_tint_hex", "controlTintHex") {
        Ok(v) => v
        Err(e) => return share_err_json(e)
      }
      let reader_mode = share_bool_or(obj, "reader_mode", "readerMode", false)
      let dismiss_style = match
        share_opt_string(obj, "dismiss_style", "dismissStyle") {
        Ok(None) => Done
        Ok(Some(s)) =>
          match BrowserDismissStyle::from_wire_name(s) {
            Some(style) => style
            None => return share_err_json("unknown dismiss_style: \{s}")
          }
        Err(e) => return share_err_json(e)
      }
      match
        self.open_in_app_browser({
          url,
          bar_tint_hex,
          control_tint_hex,
          reader_mode,
          dismiss_style,
        }) {
        Ok(_) => share_ok_json([])
        Err(msg) => share_err_json(msg)
      }
    }
    "close_in_app_browser" | "closeInAppBrowser" =>
      share_ok_json([("closed", Json::boolean(self.close_in_app_browser()))])
    "drain_inbound_shares" | "drainInboundShares" => {
      let items = self.drain_inbound_shares()
      let arr : Array[Json] = []
      for item in items {
        arr.push(inbound_item_to_json(item))
      }
      share_ok_json([("items", Json::array(arr))])
    }
    "build_mailto_uri" | "buildMailtoUri" => {
      let spec = match share_parse_mail_spec(obj) {
        Ok(s) => s
        Err(msg) => return share_err_json(msg)
      }
      share_ok_json([("uri", Json::string(build_mailto_uri(spec)))])
    }
    "build_sms_uri" | "buildSmsUri" => {
      let spec = match share_parse_message_spec(obj) {
        Ok(s) => s
        Err(msg) => return share_err_json(msg)
      }
      share_ok_json([("uri", Json::string(build_sms_uri(spec)))])
    }
    other => share_err_json("unknown share op: \{other}")
  }
}
