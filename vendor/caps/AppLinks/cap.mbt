///|
/// Host-event channel of opened URLs: one `{"url": ...}` payload per URL.
pub const DEEP_LINK_CHANNEL : String = "deep_link"

///|
/// Wire payload of one opened URL: `{"url": ...}`, the shape of
/// `DeepLinkEvent` in the appLinks CapTable.
pub fn deep_link_payload(url : String) -> Json {
  { "url": Json::string(url) }
}

///|
/// The deep links of one guest session over a shared `DeepLinkHost`.
///
/// While attached, every URL pushed to the host (and every URL it buffered
/// before the first listener) is queued here until `take_events`.
/// `detach` removes the listener: URLs opened meanwhile go back to the
/// host's startup buffer and are replayed by the next `attach`.
pub struct AppLinksSession {
  priv links : DeepLinkHost
  priv mut listener : Int32?
  priv pending : Array[String]
}

///|
/// A session over `links`, attached.
pub fn AppLinksSession::new(links : DeepLinkHost) -> AppLinksSession {
  let s = { links, listener: None, pending: [], }
  s.attach()
  s
}

///|
/// Listen to the host (no-op when attached). URLs the host buffered while
/// nobody listened are queued first.
pub fn AppLinksSession::attach(self : AppLinksSession) -> Unit {
  if self.listener is None {
    let pending = self.pending
    self.listener = Some(self.links.on_open(fn(url) { pending.push(url) }))
  }
}

///|
/// Stop listening (no-op when detached). Queued URLs are kept.
pub fn AppLinksSession::detach(self : AppLinksSession) -> Unit {
  if self.listener is Some(id) {
    ignore(self.links.off_open(id))
    self.listener = None
  }
}

///|
pub fn AppLinksSession::is_attached(self : AppLinksSession) -> Bool {
  self.listener is Some(_)
}

///|
/// The latest opened URL (the launch URL until another one is opened).
pub fn AppLinksSession::app_url(self : AppLinksSession) -> String? {
  self.links.app_url()
}

///|
/// Whether `take_events` would return something, or a detached session has
/// URLs waiting in the host's buffer.
pub fn AppLinksSession::has_pending_events(self : AppLinksSession) -> Bool {
  !self.pending.is_empty() ||
  (self.listener is None && self.links.unheard_count() > 0)
}

///|
/// Remove and return the queued URLs as `DeepLinkEvent` payloads.
pub fn AppLinksSession::take_events(self : AppLinksSession) -> Array[Json] {
  let out = self.pending.map(deep_link_payload)
  self.pending.clear()
  out
}

///|
/// The `appLinks` capability: deep links opened in the app (OS URL handler,
/// launch arguments). `pollEvents` is the compatibility pull form of the
/// `deep_link` channel (served, left out of the TypeScript declaration).
pub fn app_links_cap_table() -> @cap_table.CapTable[AppLinksSession] {
  @cap_table.CapTable::new(
    "appLinks",
    doc="Deep links opened in the app (OS URL handler, launch arguments).",
    types=[
      @cap_table.NamedType::new(
        "DeepLinkEvent",
        Record([@cap_table.Field::new("url", Str)]),
        doc="A URL was opened in the app.",
      ),
    ],
    [
      @cap_table.OpSpec::new(
        "appUrl",
        ret=Opt(Str),
        doc="The latest opened URL (the launch URL until another one is opened), or `null`.",
        fn(s, _args) {
          match s.app_url() {
            Some(url) => Ok(Str(url))
            None => Ok(Null)
          }
        },
      ),
      @cap_table.OpSpec::new(
        "pollEvents",
        ret=Json,
        hidden=true,
        doc="Opened URLs not delivered yet, as a JSON array of `DeepLinkEvent` (compatibility pull form).",
        fn(s, _args) { Ok(Str(Json::array(s.take_events()).stringify())) },
      ),
    ],
    events=[
      @cap_table.EventSpec::new(
        DEEP_LINK_CHANNEL,
        Ref("DeepLinkEvent"),
        survives_reload=true,
        poll_op=Some("pollEvents"),
        doc="Listen for opened URLs; the ones opened before the first listener (launch URL included) are delivered to it.",
      ),
    ],
  )
}

///|
/// The appLinks mount: one `AppLinksSession` per mount over `links`.
///
/// The mount is `eager`: the session attaches when the mount is installed,
/// so URLs opened at launch are queued before the guest reads the namespace
/// (the host keeps at most `DEEP_LINK_MAX_STARTUP_BUFFER` of them before
/// that). Reload policy: `Destroy` detaches the listener; the next `pump`
/// re-attaches it and the URLs opened in between are replayed, so a reload
/// loses none (the channel also `survives_reload`).
pub fn app_links_cap_mount(
  links : DeepLinkHost,
) -> @cap_mount.CapMount[AppLinksSession] {
  @cap_mount.CapMount::new(
    app_links_cap_table(),
    make_host=fn() { AppLinksSession::new(links) },
    pump=Some(fn(s) { s.attach() }),
    take_events=fn(s) {
      s.take_events().map(fn(p) { { channel: DEEP_LINK_CHANNEL, payload: p, } })
    },
    has_pending=fn(s) { s.has_pending_events() },
    on_reload=Destroy,
    destroy=fn(s) { s.detach() },
    eager=true,
  )
}
