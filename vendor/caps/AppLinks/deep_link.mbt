///|
/// DeepLinkHost with a 16-URL startup unheard buffer.

///|
pub const DEEP_LINK_MAX_STARTUP_BUFFER : Int32 = 16

///|
priv struct DeepLinkListener {
  id : Int32
  cb : (String) -> Unit
}

///|
pub struct DeepLinkHost {
  priv mut current_url : String?
  priv unheard : Array[String]
  priv listeners : Array[DeepLinkListener]
  priv mut next_id : Int32
}

///|
pub fn extract_cli_deep_link(args : ArrayView[String]) -> String? {
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--frames" ||
      a == "--quit-after" ||
      a == "--screenshot" ||
      a == "--dev-server" ||
      a == "--inspect" ||
      a == "--entry" ||
      a == "--app" ||
      a == "--data-root" ||
      a == "--grants" {
      i += 2
      continue
    }
    if !a.has_prefix("-") && a.contains("://") {
      return Some(a)
    }
    i += 1
  }
  None
}

///|
pub fn DeepLinkHost::seed_from_cli_args(
  self : DeepLinkHost,
  args : ArrayView[String],
) -> Unit {
  match extract_cli_deep_link(args) {
    Some(u) => self.push_url(u)
    None => ()
  }
}

///|
pub fn DeepLinkHost::new(initial_url~ : String? = None) -> DeepLinkHost {
  let host = { current_url: None, unheard: [], listeners: [], next_id: 1, }
  match initial_url {
    Some(u) if u != "" => host.push_url(u)
    _ => ()
  }
  host
}

///|
pub fn DeepLinkHost::app_url(self : DeepLinkHost) -> String? {
  self.current_url
}

///|
pub fn DeepLinkHost::set_app_url(self : DeepLinkHost, url : String?) -> Unit {
  self.current_url = url
}

///|
pub fn DeepLinkHost::unheard_count(self : DeepLinkHost) -> Int32 {
  self.unheard.length()
}

///|
pub fn DeepLinkHost::push_url(self : DeepLinkHost, url : String) -> Unit {
  if url == "" {
    return
  }
  self.current_url = Some(url)
  if self.listeners.length() == 0 {
    if self.unheard.length() >= DEEP_LINK_MAX_STARTUP_BUFFER {
      ignore(self.unheard.remove(0))
    }
    self.unheard.push(url)
  } else {
    let snapshot = self.listeners.copy()
    for l in snapshot {
      (l.cb)(url)
    }
  }
}

///|
pub fn DeepLinkHost::on_open(
  self : DeepLinkHost,
  cb : (String) -> Unit,
) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  if self.unheard.length() > 0 {
    let buffered = self.unheard.copy()
    self.unheard.clear()
    for u in buffered {
      cb(u)
    }
  }
  self.listeners.push({ id, cb, })
  id
}

///|
pub fn DeepLinkHost::off_open(self : DeepLinkHost, listener_id : Int32) -> Bool {
  for i = 0; i < self.listeners.length(); i = i + 1 {
    if self.listeners[i].id == listener_id {
      ignore(self.listeners.remove(i))
      return true
    }
  }
  false
}
