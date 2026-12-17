///|
/// Cross-platform WebRTC capability (peer calls and data channels): `RTCPeerConnection`
/// on Web, `libwebrtc` on Apple/Android, `MemoryWebRtcDriver` for tests/headless.
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// STUN/TURN server descriptor.
#derive(Eq, Debug)
pub(all) struct IceServer {
  urls : Array[String]
  username : String?
  credential : String?
}

///|
/// Aggregate peer connection state.
#derive(Eq, Debug)
pub(all) enum RtcSessionState {
  New
  Connecting
  Connected
  Disconnected
  Failed(String)
  Closed
}

///|
/// Data channel readiness state.
#derive(Eq, Debug)
pub(all) enum RtcDataChannelState {
  Connecting
  Open
  Closing
  Closed
}

///|
/// A message sent or received over a data channel.
#derive(Eq, Debug)
pub(all) enum RtcDataMessage {
  Text(String)
  Binary(Bytes)
}

///|
/// Media tracks requested for a peer connection.
#derive(Eq, Debug)
pub(all) struct RtcTrackConfig {
  audio : Bool
  video : Bool
  screen_share : Bool
}

///|
/// Descriptor for creating a peer connection.
#derive(Eq, Debug)
pub(all) struct RtcPeerSpec {
  peer_id : String
  ice_servers : Array[IceServer]
  tracks : RtcTrackConfig
}

///|
/// Kind of local media track that can be enabled or disabled.
#derive(Eq, Debug)
pub(all) enum RtcMediaKind {
  Audio
  Video
  ScreenShare
}

///|
/// Session description type exchanged during signalling.
#derive(Eq, Debug)
pub(all) enum RtcSdpType {
  Offer
  Answer
}

///|
/// Creates an `IceServer` with optional TURN credentials.
pub fn IceServer::new(
  urls : Array[String],
  username~ : String? = None,
  credential~ : String? = None,
) -> IceServer {
  { urls, username, credential, }
}

///|
/// Creates an `RtcPeerSpec` (audio-only by default).
pub fn RtcPeerSpec::new(
  peer_id : String,
  ice_servers~ : Array[IceServer] = [],
  tracks~ : RtcTrackConfig = { audio: true, video: false, screen_share: false, },
) -> RtcPeerSpec {
  { peer_id, ice_servers, tracks, }
}

///|
/// Returns the canonical wire name of a session state.
pub fn RtcSessionState::code(self : RtcSessionState) -> String {
  match self {
    New => "new"
    Connecting => "connecting"
    Connected => "connected"
    Disconnected => "disconnected"
    Failed(_) => "failed"
    Closed => "closed"
  }
}

///|
/// Returns the canonical wire name of a data channel state.
pub fn RtcDataChannelState::code(self : RtcDataChannelState) -> String {
  match self {
    Connecting => "connecting"
    Open => "open"
    Closing => "closing"
    Closed => "closed"
  }
}

///|
/// Validates ICE server URLs and TURN credentials.
pub fn RtcPeerSpec::validate(self : RtcPeerSpec) -> Result[Unit, String] {
  if self.peer_id.trim().to_owned() == "" {
    return Err("peer_id must not be empty")
  }
  for server in self.ice_servers {
    if server.urls.is_empty() {
      return Err("ice server needs at least one url")
    }
    for url in server.urls {
      let is_turn = url.has_prefix("turn:") || url.has_prefix("turns:")
      let is_stun = url.has_prefix("stun:") || url.has_prefix("stuns:")
      if !is_turn && !is_stun {
        return Err("unsupported ice url scheme: \{url}")
      }
      if is_turn && (server.username is None || server.credential is None) {
        return Err("turn server requires username and credential: \{url}")
      }
    }
  }
  Ok(())
}

///|
/// Platform driver contract for WebRTC. Every method has a safe default so
/// drivers only implement what the platform supports.
pub(open) trait WebRtcDriver {
  fn is_available(Self) -> Bool = _
  fn create_peer(Self, RtcPeerSpec) -> Result[Unit, String] = _
  fn create_offer(Self, String) -> Result[String, String] = _
  fn create_answer(Self, String) -> Result[String, String] = _
  fn set_remote_description(Self, String, RtcSdpType, String) -> Result[
    Unit,
    String,
  ] = _
  fn add_ice_candidate(Self, String, String) -> Result[Unit, String] = _
  fn open_data_channel(Self, String, String, Bool) -> Result[Unit, String] = _
  fn data_channel_state(Self, String, String) -> RtcDataChannelState? = _
  fn send_data(Self, String, String, RtcDataMessage) -> Result[Unit, String] = _
  fn set_media_enabled(Self, String, RtcMediaKind, Bool) -> Result[Unit, String] = _
  fn peer_state(Self, String) -> RtcSessionState? = _
  fn close_peer(Self, String) -> Bool = _
}

///|
const UNAVAILABLE : String = "webrtc unavailable"

///|
impl WebRtcDriver with fn is_available(_self) {
  false
}

///|
impl WebRtcDriver with fn create_peer(_self, _spec) {
  Err(UNAVAILABLE)
}

///|
impl WebRtcDriver with fn create_offer(_self, _peer) {
  Err(UNAVAILABLE)
}

///|
impl WebRtcDriver with fn create_answer(_self, _peer) {
  Err(UNAVAILABLE)
}

///|
impl WebRtcDriver with fn set_remote_description(_self, _peer, _kind, _sdp) {
  Err(UNAVAILABLE)
}

///|
impl WebRtcDriver with fn add_ice_candidate(_self, _peer, _candidate) {
  Err(UNAVAILABLE)
}

///|
impl WebRtcDriver with fn open_data_channel(_self, _peer, _label, _ordered) {
  Err(UNAVAILABLE)
}

///|
impl WebRtcDriver with fn data_channel_state(_self, _peer, _label) {
  None
}

///|
impl WebRtcDriver with fn send_data(_self, _peer, _label, _msg) {
  Err(UNAVAILABLE)
}

///|
impl WebRtcDriver with fn set_media_enabled(_self, _peer, _kind, _enabled) {
  Err(UNAVAILABLE)
}

///|
impl WebRtcDriver with fn peer_state(_self, _peer) {
  None
}

///|
impl WebRtcDriver with fn close_peer(_self, _peer) {
  false
}

///|
priv struct ChannelEntry {
  label : String
  ordered : Bool
  mut state : RtcDataChannelState
  sent : Array[RtcDataMessage]
  inbox : Array[RtcDataMessage]
}

///|
priv struct PeerEntry {
  spec : RtcPeerSpec
  mut state : RtcSessionState
  mut local_sdp : String?
  mut remote_sdp : String?
  mut remote_type : RtcSdpType?
  candidates : Array[String]
  channels : Array[ChannelEntry]
  media : Map[String, Bool]
}

///|
/// Deterministic in-memory `WebRtcDriver` for tests and headless environments.
///
/// Signalling flow: `create_offer` / `create_answer` moves `New` -> `Connecting`; once
/// a remote description is set and an ICE candidate is added the peer becomes
/// `Connected` and pending data channels open.
pub struct MemoryWebRtcDriver {
  priv mut available : Bool
  priv peers : Map[String, PeerEntry]
  priv mut sdp_seq : Int32
}

///|
/// Creates a `MemoryWebRtcDriver`.
pub fn MemoryWebRtcDriver::new(available~ : Bool = true) -> MemoryWebRtcDriver {
  { available, peers: Map([]), sdp_seq: 0, }
}

///|
/// Toggles whether WebRTC is available.
pub fn MemoryWebRtcDriver::set_available(
  self : MemoryWebRtcDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Returns the number of tracked peers (including closed ones).
pub fn MemoryWebRtcDriver::peer_count(self : MemoryWebRtcDriver) -> Int32 {
  self.peers.length()
}

///|
/// Returns the number of ICE candidates added to a peer.
pub fn MemoryWebRtcDriver::candidate_count(
  self : MemoryWebRtcDriver,
  peer_id : String,
) -> Int32 {
  match self.peers.get(peer_id) {
    Some(p) => p.candidates.length()
    None => 0
  }
}

///|
/// Returns whether a local track kind is currently enabled (`None` if not configured).
pub fn MemoryWebRtcDriver::media_enabled(
  self : MemoryWebRtcDriver,
  peer_id : String,
  kind : RtcMediaKind,
) -> Bool? {
  match self.peers.get(peer_id) {
    Some(p) => p.media.get(media_key(kind))
    None => None
  }
}

///|
/// Returns the spec a peer was created with, if tracked.
pub fn MemoryWebRtcDriver::peer_spec(
  self : MemoryWebRtcDriver,
  peer_id : String,
) -> RtcPeerSpec? {
  match self.peers.get(peer_id) {
    Some(p) => Some(p.spec)
    None => None
  }
}

///|
/// Returns whether a data channel is ordered, if it exists.
pub fn MemoryWebRtcDriver::data_channel_ordered(
  self : MemoryWebRtcDriver,
  peer_id : String,
  label : String,
) -> Bool? {
  match self.find_channel(peer_id, label) {
    Some(c) => Some(c.ordered)
    None => None
  }
}

///|
/// Returns messages sent by the local side over a data channel.
pub fn MemoryWebRtcDriver::sent_messages(
  self : MemoryWebRtcDriver,
  peer_id : String,
  label : String,
) -> Array[RtcDataMessage] {
  match self.find_channel(peer_id, label) {
    Some(c) => c.sent.copy()
    None => []
  }
}

///|
/// Returns messages received from the remote side over a data channel.
pub fn MemoryWebRtcDriver::received_messages(
  self : MemoryWebRtcDriver,
  peer_id : String,
  label : String,
) -> Array[RtcDataMessage] {
  match self.find_channel(peer_id, label) {
    Some(c) => c.inbox.copy()
    None => []
  }
}

///|
/// Simulates the remote side sending a message. Returns `false` if the channel is not open.
pub fn MemoryWebRtcDriver::simulate_remote_message(
  self : MemoryWebRtcDriver,
  peer_id : String,
  label : String,
  msg : RtcDataMessage,
) -> Bool {
  match self.find_channel(peer_id, label) {
    Some(c) if c.state == Open => {
      c.inbox.push(msg)
      true
    }
    _ => false
  }
}

///|
/// Simulates a transient network drop (`Connected` -> `Disconnected`).
pub fn MemoryWebRtcDriver::simulate_disconnect(
  self : MemoryWebRtcDriver,
  peer_id : String,
) -> Bool {
  match self.peers.get(peer_id) {
    Some(p) if p.state == Connected => {
      p.state = Disconnected
      true
    }
    _ => false
  }
}

///|
/// Simulates ICE reconnection (`Disconnected` -> `Connected`).
pub fn MemoryWebRtcDriver::simulate_reconnect(
  self : MemoryWebRtcDriver,
  peer_id : String,
) -> Bool {
  match self.peers.get(peer_id) {
    Some(p) if p.state == Disconnected => {
      p.state = Connected
      true
    }
    _ => false
  }
}

///|
/// Simulates a fatal connection failure; all channels close.
pub fn MemoryWebRtcDriver::simulate_failure(
  self : MemoryWebRtcDriver,
  peer_id : String,
  reason : String,
) -> Bool {
  match self.peers.get(peer_id) {
    Some(p) if p.state != Closed => {
      p.state = Failed(reason)
      for c in p.channels {
        c.state = RtcDataChannelState::Closed
      }
      true
    }
    _ => false
  }
}

///|
fn media_key(kind : RtcMediaKind) -> String {
  match kind {
    Audio => "audio"
    Video => "video"
    ScreenShare => "screen_share"
  }
}

///|
fn MemoryWebRtcDriver::find_channel(
  self : MemoryWebRtcDriver,
  peer_id : String,
  label : String,
) -> ChannelEntry? {
  match self.peers.get(peer_id) {
    None => None
    Some(p) => {
      for c in p.channels {
        if c.label == label {
          return Some(c)
        }
      }
      None
    }
  }
}

///|
fn MemoryWebRtcDriver::live_peer(
  self : MemoryWebRtcDriver,
  peer_id : String,
) -> Result[PeerEntry, String] {
  if !self.available {
    return Err(UNAVAILABLE)
  }
  match self.peers.get(peer_id) {
    None => Err("unknown peer: \{peer_id}")
    Some(p) =>
      match p.state {
        Closed => Err("peer closed: \{peer_id}")
        Failed(reason) => Err("peer failed: \{reason}")
        _ => Ok(p)
      }
  }
}

///|
fn PeerEntry::try_connect(self : PeerEntry) -> Unit {
  if self.state == Connecting &&
    self.remote_sdp is Some(_) &&
    !self.candidates.is_empty() {
    self.state = Connected
  }
  if self.state == Connected {
    for c in self.channels {
      if c.state == RtcDataChannelState::Connecting {
        c.state = RtcDataChannelState::Open
      }
    }
  }
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn is_available(self) {
  self.available
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn create_peer(self, spec) {
  if !self.available {
    return Err(UNAVAILABLE)
  }
  match spec.validate() {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  match self.peers.get(spec.peer_id) {
    Some(p) if p.state != Closed =>
      return Err("peer already exists: \{spec.peer_id}")
    _ => ()
  }
  let media : Map[String, Bool] = Map([])
  if spec.tracks.audio {
    media.set("audio", true)
  }
  if spec.tracks.video {
    media.set("video", true)
  }
  if spec.tracks.screen_share {
    media.set("screen_share", true)
  }
  self.peers.set(spec.peer_id, {
    spec,
    state: New,
    local_sdp: None,
    remote_sdp: None,
    remote_type: None,
    candidates: [],
    channels: [],
    media,
  })
  Ok(())
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn create_offer(self, peer_id) {
  let p = match self.live_peer(peer_id) {
    Ok(p) => p
    Err(msg) => return Err(msg)
  }
  if p.state != New && p.state != Connecting {
    return Err("cannot create offer in state \{p.state.code()}")
  }
  self.sdp_seq += 1
  let sdp = "v=0\r\ns=mem-offer\r\na=peer:\{peer_id}\r\na=seq:\{self.sdp_seq}\r\n"
  p.local_sdp = Some(sdp)
  p.state = Connecting
  Ok(sdp)
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn create_answer(
  self,
  peer_id,
) {
  let p = match self.live_peer(peer_id) {
    Ok(p) => p
    Err(msg) => return Err(msg)
  }
  if p.remote_type != Some(Offer) {
    return Err("no remote offer to answer")
  }
  self.sdp_seq += 1
  let sdp = "v=0\r\ns=mem-answer\r\na=peer:\{peer_id}\r\na=seq:\{self.sdp_seq}\r\n"
  p.local_sdp = Some(sdp)
  p.state = Connecting
  Ok(sdp)
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn set_remote_description(
  self,
  peer_id,
  kind,
  sdp,
) {
  let p = match self.live_peer(peer_id) {
    Ok(p) => p
    Err(msg) => return Err(msg)
  }
  if sdp.trim().to_owned() == "" {
    return Err("sdp must not be empty")
  }
  match kind {
    Answer =>
      if p.local_sdp is None {
        return Err("answer received before local offer")
      }
    Offer => ()
  }
  p.remote_sdp = Some(sdp)
  p.remote_type = Some(kind)
  if kind == Offer && p.state == New {
    p.state = Connecting
  }
  p.try_connect()
  Ok(())
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn add_ice_candidate(
  self,
  peer_id,
  candidate,
) {
  let p = match self.live_peer(peer_id) {
    Ok(p) => p
    Err(msg) => return Err(msg)
  }
  if candidate.trim().to_owned() == "" {
    return Err("candidate must not be empty")
  }
  if p.remote_sdp is None {
    return Err("remote description not set")
  }
  p.candidates.push(candidate)
  p.try_connect()
  Ok(())
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn open_data_channel(
  self,
  peer_id,
  label,
  ordered,
) {
  let p = match self.live_peer(peer_id) {
    Ok(p) => p
    Err(msg) => return Err(msg)
  }
  if label.trim().to_owned() == "" {
    return Err("data channel label must not be empty")
  }
  for c in p.channels {
    if c.label == label && c.state != RtcDataChannelState::Closed {
      return Err("data channel already exists: \{label}")
    }
  }
  let initial = if p.state == Connected {
    RtcDataChannelState::Open
  } else {
    RtcDataChannelState::Connecting
  }
  p.channels.push({ label, ordered, state: initial, sent: [], inbox: [], })
  Ok(())
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn data_channel_state(
  self,
  peer_id,
  label,
) {
  match self.find_channel(peer_id, label) {
    Some(c) => Some(c.state)
    None => None
  }
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn send_data(
  self,
  peer_id,
  label,
  msg,
) {
  match self.live_peer(peer_id) {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  match self.find_channel(peer_id, label) {
    None => Err("unknown data channel: \{label}")
    Some(c) =>
      if c.state != RtcDataChannelState::Open {
        Err("data channel not open: \{label}")
      } else {
        c.sent.push(msg)
        Ok(())
      }
  }
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn set_media_enabled(
  self,
  peer_id,
  kind,
  enabled,
) {
  let p = match self.live_peer(peer_id) {
    Ok(p) => p
    Err(msg) => return Err(msg)
  }
  let key = media_key(kind)
  if !p.media.contains(key) {
    return Err("track not configured: \{key}")
  }
  p.media.set(key, enabled)
  Ok(())
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn peer_state(self, peer_id) {
  match self.peers.get(peer_id) {
    Some(p) => Some(p.state)
    None => None
  }
}

///|
pub impl WebRtcDriver for MemoryWebRtcDriver with fn close_peer(self, peer_id) {
  match self.peers.get(peer_id) {
    Some(p) if p.state != Closed => {
      p.state = Closed
      for c in p.channels {
        c.state = RtcDataChannelState::Closed
      }
      true
    }
    _ => false
  }
}

///|
/// High-level portable host facade over any `WebRtcDriver`.
pub struct WebRtcHost(&WebRtcDriver)

///|
/// Wraps a concrete `WebRtcDriver` in a `WebRtcHost`.
pub fn[D : WebRtcDriver] WebRtcHost::new(driver : D) -> WebRtcHost {
  WebRtcHost(driver)
}

///|
/// Wraps a trait object `&WebRtcDriver` in a `WebRtcHost`.
pub fn WebRtcHost::new_dyn(driver : &WebRtcDriver) -> WebRtcHost {
  WebRtcHost(driver)
}

///|
/// Returns whether WebRTC is available on this host.
pub fn WebRtcHost::is_available(self : WebRtcHost) -> Bool {
  self.0.is_available()
}

///|
/// Creates a peer connection.
pub fn WebRtcHost::create_peer(
  self : WebRtcHost,
  spec : RtcPeerSpec,
) -> Result[Unit, String] {
  self.0.create_peer(spec)
}

///|
/// Creates a local SDP offer.
pub fn WebRtcHost::create_offer(
  self : WebRtcHost,
  peer_id : String,
) -> Result[String, String] {
  self.0.create_offer(peer_id)
}

///|
/// Creates a local SDP answer for a previously set remote offer.
pub fn WebRtcHost::create_answer(
  self : WebRtcHost,
  peer_id : String,
) -> Result[String, String] {
  self.0.create_answer(peer_id)
}

///|
/// Applies the remote session description.
pub fn WebRtcHost::set_remote_description(
  self : WebRtcHost,
  peer_id : String,
  kind : RtcSdpType,
  sdp : String,
) -> Result[Unit, String] {
  self.0.set_remote_description(peer_id, kind, sdp)
}

///|
/// Adds a remote ICE candidate.
pub fn WebRtcHost::add_ice_candidate(
  self : WebRtcHost,
  peer_id : String,
  candidate : String,
) -> Result[Unit, String] {
  self.0.add_ice_candidate(peer_id, candidate)
}

///|
/// Opens a named data channel on a peer.
pub fn WebRtcHost::open_data_channel(
  self : WebRtcHost,
  peer_id : String,
  label : String,
  ordered~ : Bool = true,
) -> Result[Unit, String] {
  self.0.open_data_channel(peer_id, label, ordered)
}

///|
/// Returns the state of a data channel, if it exists.
pub fn WebRtcHost::data_channel_state(
  self : WebRtcHost,
  peer_id : String,
  label : String,
) -> RtcDataChannelState? {
  self.0.data_channel_state(peer_id, label)
}

///|
/// Sends a text or binary message over an open data channel.
pub fn WebRtcHost::send_data(
  self : WebRtcHost,
  peer_id : String,
  label : String,
  msg : RtcDataMessage,
) -> Result[Unit, String] {
  self.0.send_data(peer_id, label, msg)
}

///|
/// Enables or disables a local media track.
pub fn WebRtcHost::set_media_enabled(
  self : WebRtcHost,
  peer_id : String,
  kind : RtcMediaKind,
  enabled : Bool,
) -> Result[Unit, String] {
  self.0.set_media_enabled(peer_id, kind, enabled)
}

///|
/// Returns the aggregate state of a peer, if it exists.
pub fn WebRtcHost::peer_state(
  self : WebRtcHost,
  peer_id : String,
) -> RtcSessionState? {
  self.0.peer_state(peer_id)
}

///|
/// Closes a peer and all of its data channels.
pub fn WebRtcHost::close_peer(self : WebRtcHost, peer_id : String) -> Bool {
  self.0.close_peer(peer_id)
}

///|
fn err_json(msg : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("error", Json::string(msg))
  Json::object(m).stringify()
}

///|
fn ok_json(fields : Map[String, Json]) -> String {
  fields.set("ok", Json::boolean(true))
  Json::object(fields).stringify()
}

///|
fn unit_result_json(r : Result[Unit, String]) -> String {
  match r {
    Ok(_) => ok_json(Map([]))
    Err(msg) => err_json(msg)
  }
}

///|
fn state_json(state : RtcSessionState) -> Map[String, Json] {
  let m : Map[String, Json] = Map([])
  m.set("state", Json::string(state.code()))
  match state {
    Failed(reason) => m.set("reason", Json::string(reason))
    _ => ()
  }
  m
}

///|
fn parse_ice_servers(v : Json?) -> Result[Array[IceServer], String] {
  let out : Array[IceServer] = []
  match v {
    None => return Ok(out)
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(o) => {
            let urls : Array[String] = []
            match o.get("urls") {
              Some(String(s)) => urls.push(s)
              Some(Array(us)) =>
                for u in us {
                  match u {
                    String(s) => urls.push(s)
                    _ => return Err("ice server urls must be strings")
                  }
                }
              _ => return Err("ice server missing 'urls'")
            }
            let username = match o.get("username") {
              Some(String(s)) => Some(s)
              _ => None
            }
            let credential = match o.get("credential") {
              Some(String(s)) => Some(s)
              _ => None
            }
            out.push({ urls, username, credential, })
          }
          _ => return Err("ice server must be an object")
        }
      }
    _ => return Err("'iceServers' must be an array")
  }
  Ok(out)
}

///|
/// Dispatches a JSON WebRTC operation against this host.
///
/// Supported ops (all take `peerId` except `isAvailable`): `"isAvailable"`,
/// `"createPeer"` (`iceServers`, `audio`, `video`, `screenShare`), `"createOffer"`,
/// `"createAnswer"`, `"setRemoteDescription"` (`type` = `offer|answer`, `sdp`),
/// `"addIceCandidate"` (`candidate`), `"openDataChannel"` (`label`, `ordered`),
/// `"sendData"` (`label` plus `text` or `bytes` as an array of `0..=255`),
/// `"setMediaEnabled"` (`kind` = `audio|video|screen_share`, `enabled`),
/// `"peerState"`, `"dataChannelState"` (`label`), and `"closePeer"`.
pub fn WebRtcHost::dispatch_op(self : WebRtcHost, req_json : String) -> String {
  let parsed = @json.parse(req_json) catch {
    err => return err_json("invalid json: \{err}")
  }
  let obj = match parsed {
    Object(m) => m
    _ => return err_json("request must be a JSON object")
  }
  let op = match obj.get("op") {
    Some(String(s)) => s
    _ => return err_json("missing string field 'op'")
  }
  if op == "isAvailable" {
    let res : Map[String, Json] = Map([])
    res.set("available", Json::boolean(self.is_available()))
    return ok_json(res)
  }
  let str_field = fn(key : String) -> String? {
    match obj.get(key) {
      Some(String(s)) => Some(s)
      _ => None
    }
  }
  let bool_field = fn(key : String, default : Bool) -> Bool {
    match obj.get(key) {
      Some(True) => true
      Some(False) => false
      _ => default
    }
  }
  let peer = match str_field("peerId") {
    Some(s) => s
    None => return err_json("missing string field 'peerId'")
  }
  match op {
    "createPeer" => {
      let servers = match parse_ice_servers(obj.get("iceServers")) {
        Ok(s) => s
        Err(msg) => return err_json(msg)
      }
      let tracks : RtcTrackConfig = {
        audio: bool_field("audio", true),
        video: bool_field("video", false),
        screen_share: bool_field("screenShare", false),
      }
      unit_result_json(
        self.create_peer({ peer_id: peer, ice_servers: servers, tracks, }),
      )
    }
    "createOffer" | "createAnswer" => {
      let r = if op == "createOffer" {
        self.create_offer(peer)
      } else {
        self.create_answer(peer)
      }
      match r {
        Ok(sdp) => {
          let res : Map[String, Json] = Map([])
          res.set("sdp", Json::string(sdp))
          ok_json(res)
        }
        Err(msg) => err_json(msg)
      }
    }
    "setRemoteDescription" => {
      let kind = match str_field("type") {
        Some("offer") => Offer
        Some("answer") => Answer
        _ => return err_json("field 'type' must be 'offer' or 'answer'")
      }
      let sdp = match str_field("sdp") {
        Some(s) => s
        None => return err_json("missing string field 'sdp'")
      }
      unit_result_json(self.set_remote_description(peer, kind, sdp))
    }
    "addIceCandidate" =>
      match str_field("candidate") {
        Some(c) => unit_result_json(self.add_ice_candidate(peer, c))
        None => err_json("missing string field 'candidate'")
      }
    "openDataChannel" =>
      match str_field("label") {
        Some(l) =>
          unit_result_json(
            self.open_data_channel(peer, l, ordered=bool_field("ordered", true)),
          )
        None => err_json("missing string field 'label'")
      }
    "dataChannelState" =>
      match str_field("label") {
        Some(l) =>
          match self.data_channel_state(peer, l) {
            Some(s) => {
              let res : Map[String, Json] = Map([])
              res.set("state", Json::string(s.code()))
              ok_json(res)
            }
            None => err_json("unknown data channel: \{l}")
          }
        None => err_json("missing string field 'label'")
      }
    "sendData" => {
      let label = match str_field("label") {
        Some(l) => l
        None => return err_json("missing string field 'label'")
      }
      let msg : RtcDataMessage = match (str_field("text"), obj.get("bytes")) {
        (Some(t), _) => Text(t)
        (None, Some(Array(items))) => {
          let bytes : Array[Byte] = []
          for item in items {
            match item {
              Number(n, ..) if n >= 0.0 && n <= 255.0 =>
                bytes.push(n.to_int().to_byte())
              _ => return err_json("bytes must be integers in 0..=255")
            }
          }
          Binary(Bytes::from_array(bytes))
        }
        _ => return err_json("sendData needs 'text' or 'bytes'")
      }
      unit_result_json(self.send_data(peer, label, msg))
    }
    "setMediaEnabled" => {
      let kind = match str_field("kind") {
        Some("audio") => Audio
        Some("video") => Video
        Some("screen_share") => ScreenShare
        _ => return err_json("field 'kind' must be audio|video|screen_share")
      }
      unit_result_json(
        self.set_media_enabled(peer, kind, bool_field("enabled", true)),
      )
    }
    "peerState" =>
      match self.peer_state(peer) {
        Some(s) => ok_json(state_json(s))
        None => err_json("unknown peer: \{peer}")
      }
    "closePeer" => {
      let res : Map[String, Json] = Map([])
      res.set("closed", Json::boolean(self.close_peer(peer)))
      ok_json(res)
    }
    other => err_json("unknown webrtc op: \{other}")
  }
}
