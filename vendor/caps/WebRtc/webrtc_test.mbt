///|
struct MinimalWebRtcDriver {
  tag : Int32
}

///|
impl @webrtc.WebRtcDriver for MinimalWebRtcDriver

///|
fn spec(id : String, video~ : Bool = false) -> @webrtc.RtcPeerSpec {
  @webrtc.RtcPeerSpec::new(
    id,
    ice_servers=[
      @webrtc.IceServer::new(["stun:stun.example.com:3478"]),
      @webrtc.IceServer::new(
        ["turn:turn.example.com:3478"],
        username=Some("u"),
        credential=Some("c"),
      ),
    ],
    tracks={ audio: true, video, screen_share: false, },
  )
}

///|
fn connect(host : @webrtc.WebRtcHost, id : String) -> Unit {
  host.create_peer(spec(id, video=true)).unwrap()
  let _ = host.create_offer(id).unwrap()
  host
  .set_remote_description(id, @webrtc.RtcSdpType::Answer, "v=0 answer")
  .unwrap()
  host.add_ice_candidate(id, "candidate:1 1 udp 1 10.0.0.1 9 typ host").unwrap()
}

///|
test "RtcPeerSpec validation" {
  assert_true(@webrtc.RtcPeerSpec::new("").validate() is Err(_))
  assert_true(spec("a").validate() is Ok(_))
  let bad_scheme = @webrtc.RtcPeerSpec::new("a", ice_servers=[
    @webrtc.IceServer::new(["http://x"]),
  ])
  assert_true(bad_scheme.validate() is Err(_))
  let no_cred = @webrtc.RtcPeerSpec::new("a", ice_servers=[
    @webrtc.IceServer::new(["turns:t.example.com"]),
  ])
  assert_true(no_cred.validate() is Err(_))
  let empty = @webrtc.RtcPeerSpec::new("a", ice_servers=[
    @webrtc.IceServer::new([]),
  ])
  assert_true(empty.validate() is Err(_))
}

///|
test "WebRtcDriver defaults are clean and unavailable" {
  let min : MinimalWebRtcDriver = { tag: 1, }
  assert_eq(min.tag, 1)
  let host = @webrtc.WebRtcHost::new_dyn(min)
  assert_false(host.is_available())
  assert_true(host.create_peer(spec("a")) is Err(_))
  assert_true(host.create_offer("a") is Err(_))
  assert_true(host.create_answer("a") is Err(_))
  assert_true(
    host.set_remote_description("a", @webrtc.RtcSdpType::Offer, "x") is Err(_),
  )
  assert_true(host.add_ice_candidate("a", "c") is Err(_))
  assert_true(host.open_data_channel("a", "l") is Err(_))
  assert_eq(host.data_channel_state("a", "l"), None)
  assert_true(
    host.send_data("a", "l", @webrtc.RtcDataMessage::Text("x")) is Err(_),
  )
  assert_true(
    host.set_media_enabled("a", @webrtc.RtcMediaKind::Audio, false) is Err(_),
  )
  assert_eq(host.peer_state("a"), None)
  assert_false(host.close_peer("a"))
}

///|
test "Memory peer handshake, data channels and lifecycle" {
  let drv = @webrtc.MemoryWebRtcDriver::new()
  let host = @webrtc.WebRtcHost::new(drv)
  assert_true(host.is_available())
  host.create_peer(spec("p1", video=true)).unwrap()
  assert_eq(host.peer_state("p1"), Some(@webrtc.RtcSessionState::New))
  assert_eq(drv.peer_spec("p1").map(fn(s) { s.ice_servers.length() }), Some(2))
  assert_true(host.create_peer(spec("p1")) is Err(_))

  // Cannot send candidates or answers before the right signalling step.
  assert_true(host.add_ice_candidate("p1", "c0") is Err(_))
  assert_true(
    host.set_remote_description("p1", @webrtc.RtcSdpType::Answer, "ans")
    is Err(_),
  )
  let sdp = host.create_offer("p1").unwrap()
  assert_true(sdp.contains("mem-offer"))
  assert_eq(host.peer_state("p1"), Some(@webrtc.RtcSessionState::Connecting))
  assert_true(host.add_ice_candidate("p1", "c0") is Err(_))
  assert_true(
    host.set_remote_description("p1", @webrtc.RtcSdpType::Answer, " ") is Err(_),
  )

  // Channel opened early stays Connecting until the peer connects.
  host.open_data_channel("p1", "chat", ordered=false).unwrap()
  assert_eq(
    host.data_channel_state("p1", "chat"),
    Some(@webrtc.RtcDataChannelState::Connecting),
  )
  assert_eq(drv.data_channel_ordered("p1", "chat"), Some(false))
  assert_true(
    host.send_data("p1", "chat", @webrtc.RtcDataMessage::Text("early"))
    is Err(_),
  )
  assert_true(host.open_data_channel("p1", "chat") is Err(_))
  assert_true(host.open_data_channel("p1", " ") is Err(_))

  host
  .set_remote_description("p1", @webrtc.RtcSdpType::Answer, "v=0 ans")
  .unwrap()
  assert_eq(host.peer_state("p1"), Some(@webrtc.RtcSessionState::Connecting))
  assert_true(host.add_ice_candidate("p1", "") is Err(_))
  host.add_ice_candidate("p1", "candidate:1").unwrap()
  assert_eq(host.peer_state("p1"), Some(@webrtc.RtcSessionState::Connected))
  assert_eq(drv.candidate_count("p1"), 1)
  assert_eq(
    host.data_channel_state("p1", "chat"),
    Some(@webrtc.RtcDataChannelState::Open),
  )

  host.send_data("p1", "chat", @webrtc.RtcDataMessage::Text("hi")).unwrap()
  host
  .send_data("p1", "chat", @webrtc.RtcDataMessage::Binary(b"\x01\x02"))
  .unwrap()
  assert_eq(drv.sent_messages("p1", "chat"), [
    @webrtc.RtcDataMessage::Text("hi"),
    @webrtc.RtcDataMessage::Binary(b"\x01\x02"),
  ])
  assert_true(
    host.send_data("p1", "nope", @webrtc.RtcDataMessage::Text("x")) is Err(_),
  )
  assert_true(
    drv.simulate_remote_message(
      "p1",
      "chat",
      @webrtc.RtcDataMessage::Text("yo"),
    ),
  )
  assert_eq(drv.received_messages("p1", "chat"), [
    @webrtc.RtcDataMessage::Text("yo"),
  ])

  // A channel opened after connect is Open immediately.
  host.open_data_channel("p1", "files").unwrap()
  assert_eq(
    host.data_channel_state("p1", "files"),
    Some(@webrtc.RtcDataChannelState::Open),
  )

  // Media toggles
  host.set_media_enabled("p1", @webrtc.RtcMediaKind::Video, false).unwrap()
  assert_eq(drv.media_enabled("p1", @webrtc.RtcMediaKind::Video), Some(false))
  assert_eq(drv.media_enabled("p1", @webrtc.RtcMediaKind::Audio), Some(true))
  assert_true(
    host.set_media_enabled("p1", @webrtc.RtcMediaKind::ScreenShare, true)
    is Err(_),
  )

  // Disconnect / reconnect
  assert_true(drv.simulate_disconnect("p1"))
  assert_eq(host.peer_state("p1"), Some(@webrtc.RtcSessionState::Disconnected))
  assert_false(drv.simulate_disconnect("p1"))
  assert_true(drv.simulate_reconnect("p1"))
  assert_eq(host.peer_state("p1"), Some(@webrtc.RtcSessionState::Connected))

  // Close
  assert_true(host.close_peer("p1"))
  assert_false(host.close_peer("p1"))
  assert_eq(host.peer_state("p1"), Some(@webrtc.RtcSessionState::Closed))
  assert_eq(
    host.data_channel_state("p1", "chat"),
    Some(@webrtc.RtcDataChannelState::Closed),
  )
  assert_true(host.create_offer("p1") is Err(_))
  // A closed peer id may be reused.
  host.create_peer(spec("p1")).unwrap()
  assert_eq(host.peer_state("p1"), Some(@webrtc.RtcSessionState::New))
}

///|
test "Memory answerer flow, failures and unavailable driver" {
  let drv = @webrtc.MemoryWebRtcDriver::new()
  let host = @webrtc.WebRtcHost::new(drv)
  host.create_peer(spec("callee")).unwrap()
  assert_true(host.create_answer("callee") is Err(_))
  host
  .set_remote_description("callee", @webrtc.RtcSdpType::Offer, "v=0 offer")
  .unwrap()
  assert_eq(
    host.peer_state("callee"),
    Some(@webrtc.RtcSessionState::Connecting),
  )
  assert_true(host.create_answer("callee").unwrap().contains("mem-answer"))
  host.add_ice_candidate("callee", "cand").unwrap()
  assert_eq(host.peer_state("callee"), Some(@webrtc.RtcSessionState::Connected))

  host.open_data_channel("callee", "dc").unwrap()
  assert_true(drv.simulate_failure("callee", "ice failed"))
  assert_eq(
    host.peer_state("callee"),
    Some(@webrtc.RtcSessionState::Failed("ice failed")),
  )
  assert_eq(
    host.data_channel_state("callee", "dc"),
    Some(@webrtc.RtcDataChannelState::Closed),
  )
  assert_true(
    host.send_data("callee", "dc", @webrtc.RtcDataMessage::Text("x")) is Err(_),
  )
  assert_false(
    drv.simulate_remote_message(
      "callee",
      "dc",
      @webrtc.RtcDataMessage::Text("x"),
    ),
  )

  assert_true(host.create_offer("ghost") is Err(_))
  drv.set_available(false)
  assert_true(host.create_peer(spec("z")) is Err(_))
  assert_true(host.create_offer("callee") is Err(_))
}

///|
test "WebRtcHost dispatch_op JSON surface" {
  let drv = @webrtc.MemoryWebRtcDriver::new()
  let host = @webrtc.WebRtcHost::new(drv)
  assert_true(
    host.dispatch_op("{\"op\":\"isAvailable\"}").contains("\"available\":true"),
  )

  let created = host.dispatch_op(
    "{\"op\":\"createPeer\",\"peerId\":\"j1\",\"video\":true,\"iceServers\":[{\"urls\":[\"stun:s.example.com\"]},{\"urls\":\"turn:t.example.com\",\"username\":\"u\",\"credential\":\"c\"}]}",
  )
  assert_true(created.contains("\"ok\":true"))
  assert_eq(drv.peer_spec("j1").map(fn(s) { s.tracks.video }), Some(true))
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"createPeer\",\"peerId\":\"j2\",\"iceServers\":[{\"urls\":[\"turn:t\"]}]}",
    )
    .contains("\"ok\":false"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"createPeer\",\"peerId\":\"j2\",\"iceServers\":5}")
    .contains("must be an array"),
  )

  assert_true(
    host
    .dispatch_op("{\"op\":\"createOffer\",\"peerId\":\"j1\"}")
    .contains("\"sdp\""),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"setRemoteDescription\",\"peerId\":\"j1\",\"type\":\"answer\",\"sdp\":\"v=0\"}",
    )
    .contains("\"ok\":true"),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"setRemoteDescription\",\"peerId\":\"j1\",\"type\":\"zzz\",\"sdp\":\"v=0\"}",
    )
    .contains("must be 'offer'"),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"openDataChannel\",\"peerId\":\"j1\",\"label\":\"c\"}",
    )
    .contains("\"ok\":true"),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"addIceCandidate\",\"peerId\":\"j1\",\"candidate\":\"cand\"}",
    )
    .contains("\"ok\":true"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"peerState\",\"peerId\":\"j1\"}")
    .contains("\"state\":\"connected\""),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"dataChannelState\",\"peerId\":\"j1\",\"label\":\"c\"}",
    )
    .contains("\"state\":\"open\""),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"sendData\",\"peerId\":\"j1\",\"label\":\"c\",\"text\":\"hello\"}",
    )
    .contains("\"ok\":true"),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"sendData\",\"peerId\":\"j1\",\"label\":\"c\",\"bytes\":[0,255,7]}",
    )
    .contains("\"ok\":true"),
  )
  assert_eq(drv.sent_messages("j1", "c"), [
    @webrtc.RtcDataMessage::Text("hello"),
    @webrtc.RtcDataMessage::Binary(b"\x00\xff\x07"),
  ])
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"sendData\",\"peerId\":\"j1\",\"label\":\"c\",\"bytes\":[256]}",
    )
    .contains("0..=255"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"sendData\",\"peerId\":\"j1\",\"label\":\"c\"}")
    .contains("needs 'text' or 'bytes'"),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"setMediaEnabled\",\"peerId\":\"j1\",\"kind\":\"video\",\"enabled\":false}",
    )
    .contains("\"ok\":true"),
  )
  assert_eq(drv.media_enabled("j1", @webrtc.RtcMediaKind::Video), Some(false))
  assert_true(
    host
    .dispatch_op("{\"op\":\"closePeer\",\"peerId\":\"j1\"}")
    .contains("\"closed\":true"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"peerState\",\"peerId\":\"j1\"}")
    .contains("\"state\":\"closed\""),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"peerState\",\"peerId\":\"nope\"}")
    .contains("unknown peer"),
  )

  assert_true(host.dispatch_op("nope").contains("invalid json"))
  assert_true(
    host
    .dispatch_op("{\"op\":\"createOffer\"}")
    .contains("missing string field 'peerId'"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"zzz\",\"peerId\":\"a\"}")
    .contains("unknown webrtc op"),
  )
}

///|
test "Connect helper reaches Connected" {
  let drv = @webrtc.MemoryWebRtcDriver::new()
  let host = @webrtc.WebRtcHost::new(drv)
  connect(host, "h")
  assert_eq(host.peer_state("h"), Some(@webrtc.RtcSessionState::Connected))
}
