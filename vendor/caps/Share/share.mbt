///|
/// Portable OS share sheet contract (`NSSharingServicePicker` / `UIActivityViewController`
/// / Android `ACTION_SEND` / Web Share API) with path validation (`caps/share`).

///|
#derive(Eq, Debug)
pub(all) struct ShareContent {
  title : String?
  text : String?
  url : String?
  files : Array[String]
}

///|
pub fn ShareContent::new(
  title~ : String? = None,
  text~ : String? = None,
  url~ : String? = None,
  files~ : Array[String] = [],
) -> ShareContent {
  { title, text, url, files, }
}

///|
#derive(Eq, Debug)
pub(all) enum ShareResult {
  Completed(String?)
  Cancelled
  Failed(String)
}

///|
pub(open) trait ShareDriver {
  fn is_supported(Self) -> Bool
  fn share(Self, ShareContent) -> ShareResult
  fn can_compose_mail(Self) -> Bool = _
  fn compose_mail(Self, MailComposeSpec) -> ComposeOutcome = _
  fn can_compose_message(Self) -> Bool = _
  fn compose_message(Self, MessageComposeSpec) -> ComposeOutcome = _
  fn open_in_app_browser(Self, InAppBrowserSpec) -> Result[Unit, String] = _
  fn close_in_app_browser(Self) -> Bool = _
  fn drain_inbound_shares(Self) -> Array[SharedInboundItem] = _
  fn on_inbound_share(Self, (SharedInboundItem) -> Unit) -> Int32 = _
  fn off_inbound_share(Self, Int32) -> Bool = _
}

///|
pub struct MemoryShareDriver {
  priv supported : Bool
  priv shared_items : Array[ShareContent]
  priv mut next_result : ShareResult
  priv mut mail_supported : Bool
  priv mut message_supported : Bool
  priv mut browser_supported : Bool
  priv mut next_compose_outcome : ComposeOutcome
  priv recorded_mails : Array[MailComposeSpec]
  priv recorded_messages : Array[MessageComposeSpec]
  priv opened_browsers : Array[InAppBrowserSpec]
  priv mut browser_open : Bool
  priv inbound_queue : Array[SharedInboundItem]
  priv inbound_listeners : Map[Int32, (SharedInboundItem) -> Unit]
  priv mut next_listener_id : Int32
}

///|
pub fn MemoryShareDriver::new(supported~ : Bool = true) -> MemoryShareDriver {
  {
    supported,
    shared_items: [],
    next_result: Completed(Some("mem.share")),
    mail_supported: supported,
    message_supported: supported,
    browser_supported: supported,
    next_compose_outcome: Sent,
    recorded_mails: [],
    recorded_messages: [],
    opened_browsers: [],
    browser_open: false,
    inbound_queue: [],
    inbound_listeners: Map([]),
    next_listener_id: 1,
  }
}

///|
pub fn MemoryShareDriver::recorded(
  self : MemoryShareDriver,
) -> Array[ShareContent] {
  self.shared_items.copy()
}

///|
pub fn MemoryShareDriver::set_next_result(
  self : MemoryShareDriver,
  res : ShareResult,
) -> Unit {
  self.next_result = res
}

///|
pub impl ShareDriver for MemoryShareDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl ShareDriver for MemoryShareDriver with fn share(self, content) {
  if !self.supported {
    return Failed("share unsupported")
  }
  self.shared_items.push(content)
  self.next_result
}

///|
pub struct ShareHost(&ShareDriver)

///|
pub fn[D : ShareDriver] ShareHost::new(driver : D) -> ShareHost {
  ShareHost(driver)
}

///|
pub fn ShareHost::new_dyn(driver : &ShareDriver) -> ShareHost {
  ShareHost(driver)
}

///|
pub fn ShareHost::share(
  self : ShareHost,
  content : ShareContent,
) -> ShareResult {
  let has_any = !(content.text is None) ||
    !(content.url is None) ||
    content.files.length() > 0
  if !has_any {
    return Failed("share content must specify text, url, or files")
  }
  for f in content.files {
    if f == "" || f.contains("\u0000") || f.contains("..") {
      return Failed("unsafe share file path: \{f}")
    }
  }
  self.0.share(content)
}
