///|
priv struct FakeNet {
  mut batch : String?
  mut in_flight : Bool
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn net_start(self, _, _) {
  self.in_flight = true
  1
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn net_poll(self) {
  let b = self.batch
  self.batch = None
  if b is Some(_) {
    self.in_flight = false
  }
  b
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn net_take_buffer(_, _) {
  Some(b"ok")
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn net_last_error(_) {
  ""
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn has_pending_io(self) {
  self.in_flight
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn io_open(_, _, _, _) {
  -1
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn io_send_text(_, _, _) {
  ()
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn io_send_bytes(_, _, _) {
  ()
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn io_close(_, _, _, _) {
  ()
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn io_poll(_) {
  None
}

///|
impl @CapSession.NetIoDriver for FakeNet with fn io_bytes(_, _) {
  None
}

///|
test "has_pending clears one poll after a request settles" {
  let net = FakeNet::{ batch: None, in_flight: false, }
  let hooks = CoreCapHooks::from_drivers(
    kv=MemoryKvStorageDriver::new(),
    secrets=MemorySecretStoreDriver::new(),
    net_io=net,
    clipboard=@caps_clipboard.MemoryClipboardDriver::new(),
    sys_info=fn() {
      {
        platform: "test",
        arch: "test",
        hostname: "",
        locale: "",
        os_version: "",
        cpu_count: 1,
      }
    },
  )
  assert_false((hooks.has_pending)())
  let got : Ref[Int32] = Ref(0)
  (hooks.http_request)("https://example.test/", "GET", [], b"", fn(r) {
    if r is Ok((200, _)) {
      got.val += 1
    }
  })
  assert_true((hooks.has_pending)())
  (hooks.poll_tasks)()
  assert_true((hooks.has_pending)())
  net.batch = Some("[{\"h\":1,\"t\":\"done\",\"status\":200}]")
  (hooks.poll_tasks)()
  assert_eq(got.val, 1)
  // settled this poll: one more frame
  assert_true((hooks.has_pending)())
  (hooks.poll_tasks)()
  assert_false((hooks.has_pending)())
}
