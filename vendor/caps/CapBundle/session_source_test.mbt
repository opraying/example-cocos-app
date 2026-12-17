///|
priv struct BundleMockTransport {
  kv : Map[String, String]
  secrets : Map[String, String]
  net_polled : Ref[Bool]
  io_polled : Ref[Bool]
  panel_done : Ref[String?]
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_get(self, k) {
  self.kv.get(k)
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_set(
  self,
  k,
  v,
) {
  self.kv[k] = v
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_remove(
  self,
  k,
) {
  self.kv.remove(k)
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_clear(self) {
  self.kv.clear()
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_keys(self) {
  let out : Array[String] = []
  self.kv.each(fn(k, _) { out.push(k) })
  out
}

///|
impl @CapSession.SecretStoreDriver for BundleMockTransport with fn secret_get(
  self,
  k,
) {
  Ok(self.secrets.get(k))
}

///|
impl @CapSession.SecretStoreDriver for BundleMockTransport with fn secret_set(
  self,
  k,
  v,
) {
  self.secrets[k] = v
  Ok(())
}

///|
impl @CapSession.SecretStoreDriver for BundleMockTransport with fn secret_delete(
  self,
  k,
) {
  let had = self.secrets.contains(k)
  self.secrets.remove(k)
  Ok(had)
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn net_start(
  _self,
  _m,
  _b,
) {
  7
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn net_poll(self) {
  if self.net_polled.val {
    None
  } else {
    self.net_polled.val = true
    Some("[{\"id\":7,\"status\":200}]")
  }
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn net_take_buffer(
  _self,
  h,
) {
  if h == 7 {
    Some(b"NET-OK")
  } else {
    None
  }
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn net_last_error(
  _self,
) {
  ""
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn has_pending_io(
  _self,
) {
  true
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_open(
  _self,
  _k,
  _u,
  _m,
) {
  3
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_send_text(
  _self,
  _h,
  _t,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_send_bytes(
  _self,
  _h,
  _b,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_close(
  _self,
  _h,
  _c,
  _r,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_poll(self) {
  if self.io_polled.val {
    None
  } else {
    self.io_polled.val = true
    Some("[{\"h\":3,\"bytesId\":9}]")
  }
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_bytes(_self, id) {
  if id == 9 {
    Some(b"IO-OK")
  } else {
    None
  }
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_open(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_save(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_info(
  _self,
) {
  "ready"
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_read_bytes(
  _self,
  _i,
  _o,
  _l,
) {
  b"FILE"
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_write(
  _self,
  _i,
  _o,
  _s,
) {
  4
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_poll_done(
  self,
) {
  let out = self.panel_done.val
  self.panel_done.val = None
  out
}

///|
test "NativeCapBundle implements CapSessionSource with fine-grained drivers" {
  let transport : BundleMockTransport = {
    kv: Map([]),
    secrets: Map([]),
    net_polled: { val: false, },
    io_polled: { val: false, },
    panel_done: { val: Some("ready"), },
  }
  let base = @bundle.NativeCapBundle::memory()
  let bundle : @bundle.NativeCapBundle = {
    ..base,
    kv_storage: Some(transport),
    secret_store: Some(transport),
    net_io: Some(transport),
    file_panel: Some(transport),
  }
  let s = @CapSession.CapSession::new(bundle)
  assert_eq(s.mounts().length(), 23)
  let dts = s.to_host_caps_dts()
  for ns in ["origin", "defaults", "secrets", "net", "io", "files", "ecosystem"] {
    assert_true(dts.contains("export declare namespace \{ns} {"))
  }

  s.set_runtime_app_id(Some("app.transport"))
  s.set_runtime_cpu_count(Some(fn() { 8 }))
  assert_eq(s.dispatch("origin", "set", [Str("k"), Str("v")]), Ok(Void))
  assert_eq(s.dispatch("origin", "get", [Str("k")]), Ok(Str("v")))
  assert_eq(
    s.dispatch("defaults", "set", [Str("theme"), Str("dark")]),
    Ok(Str("dark")),
  )
  assert_eq(s.dispatch("defaults", "get", [Str("theme")]), Ok(Str("dark")))
  match s.dispatch("origin", "info", []) {
    Ok(Str(j)) =>
      assert_true(j.contains("app.transport") && j.contains("\"cores\":8"))
    _ => fail("expected origin info json")
  }
  let big = "a".repeat(5 * 1024 * 1024 + 10)
  assert_true(
    s.dispatch("origin", "set", [Str("big"), Str(big)])
    is Err({ code: Internal, .. }),
  )

  assert_eq(
    s.dispatch("secrets", "set", [Str("tok"), Str("s3cr3t")]),
    Ok(Bool(true)),
  )
  assert_eq(s.dispatch("secrets", "get", [Str("tok")]), Ok(Str("s3cr3t")))
  assert_true(s.dispatch("net", "pollPacket", []) is Ok(ExternalBytes(_)))
  assert_true(s.dispatch("io", "pollPacket", []) is Ok(ExternalBytes(_)))
  let panel_events : Array[String] = []
  let unsub = s.subscribe("filePanel", fn(pl) {
    panel_events.push(pl.stringify())
  })
  ignore(s.pump_subscribers())
  assert_eq(panel_events, ["\"ready\""])
  unsub()
  match s.dispatch("ecosystem", "services", []) {
    Ok(Str(json)) =>
      assert_true(json.contains("\"diagnostics\"") && json.contains("\"auth\""))
    _ => fail("expected ecosystem.services list")
  }
  s.close()

  let kv = @bundle.MemoryKvStorageDriver::new()
  let sec = @bundle.MemorySecretStoreDriver::new()
  let fine = @CapSession.CapSession::new({
    ..@bundle.NativeCapBundle::memory(),
    kv_storage: Some(kv),
    secret_store: Some(sec),
  })
  assert_eq(fine.dispatch("origin", "set", [Str("k1"), Str("v1")]), Ok(Void))
  assert_eq(kv.kv_get("k1"), Some("v1"))
  assert_eq(
    fine.dispatch("secrets", "set", [Str("api"), Str("tok")]),
    Ok(Bool(true)),
  )
  assert_eq(sec.secret_get("api"), Ok(Some("tok")))
  fine.close()
}

///|
test "CoreCapHooks::from_drivers does not steal files completion from CapSession::pump_subscribers" {
  let kv = @bundle.MemoryKvStorageDriver::new()
  let sec = @bundle.MemorySecretStoreDriver::new()
  let dlg = @caps_desktop_io.MemoryDialogDriver::new()
  dlg.push_response(Paths(["/picked/shared.txt"]))
  let wakes = Ref(0)
  let panel = @CapSession.DialogBackedFilePanel::new(
    dlg,
    open_picked=fn(path, _save) {
      Ok(
        @caps_desktop_io.PickedFile::from_bytes(
          name="shared.txt",
          path~,
          b"shared-data",
        ),
      )
    },
    wake=fn() { wakes.val += 1 },
  )
  let core = @bundle.CoreCapHooks::from_drivers(
    kv~,
    secrets=sec,
    net_io=(
      BundleMockTransport::{
        kv: Map([]),
        secrets: Map([]),
        net_polled: Ref(true),
        io_polled: Ref(true),
        panel_done: Ref(None),
      } : &@CapSession.NetIoDriver),
    file_panel=panel,
    clipboard=@caps_clipboard.MemoryClipboardDriver::new(),
    sys_info=fn() {
      {
        platform: "macos",
        arch: "arm64",
        hostname: "test",
        locale: "en-US",
        os_version: "15.0",
        cpu_count: 4,
      }
    },
  )
  let bundle = {
    ..@bundle.NativeCapBundle::memory(),
    core,
    kv_storage: Some(kv),
    secret_store: Some(sec),
    dialog: dlg,
    file_panel: Some(panel),
  }
  let s = @CapSession.CapSession::new(bundle)
  let seen : Array[String] = []
  let unsub = s.subscribe("filePanel", fn(pl) { seen.push(pl.stringify()) })
  assert_eq(s.dispatch("files", "open", [Undef]), Ok(Str("{\"opened\":true}")))
  // Simulate CapsHermes frame begin order: poll_tasks() runs BEFORE pump_subscribers().
  s.poll_tasks()
  ignore(s.pump_subscribers())
  assert_eq(seen, ["\"ready\""])
  assert_eq(
    s.dispatch("files", "readBytes", [Number(0.0), Number(0.0), Number(11.0)]),
    Ok(ExternalBytes(b"shared-data")),
  )
  unsub()
  s.close()

  // NativeCapBundle::memory() falls back to DialogBackedFilePanel when file_panel is None.
  let mem_dlg = @caps_desktop_io.MemoryDialogDriver::new()
  mem_dlg.push_response(Cancelled)
  let mem_bundle = { ..@bundle.NativeCapBundle::memory(), dialog: mem_dlg, }
  let ms = @CapSession.CapSession::new(mem_bundle)
  assert_eq(ms.dispatch("files", "open", [Undef]), Ok(Str("{\"opened\":true}")))
  assert_eq(ms.dispatch("files", "info", []), Ok(Str("cancelled")))
  ms.close()
}

///|
test "NativeCapBundle::file_panel_factory isolates picked files and wakes per CapSession" {
  let dlg = @caps_desktop_io.MemoryDialogDriver::new()
  dlg.push_response(Paths(["/doc/alpha.txt"]))
  dlg.push_response(Paths(["/doc/beta.txt"]))
  let bundle : @bundle.NativeCapBundle = {
    ..@bundle.NativeCapBundle::memory(),
    dialog: dlg,
    file_panel_factory: Some(fn(wake) {
      @CapSession.DialogBackedFilePanel::new(
        dlg,
        open_picked=fn(path, _save) {
          Ok(
            @caps_desktop_io.PickedFile::from_bytes(
              name=path,
              path~,
              if path == "/doc/alpha.txt" {
                b"ALPHA"
              } else {
                b"BETA"
              },
            ),
          )
        },
        wake~,
      )
    }),
  }
  let wakes_a = Ref(0)
  let wakes_b = Ref(0)
  let sess_a = @CapSession.CapSession::new(
    bundle,
    scope=@CapSession.SessionScope::new(wake=fn() { wakes_a.val += 1 }),
  )
  let sess_b = @CapSession.CapSession::new(
    bundle,
    scope=@CapSession.SessionScope::new(wake=fn() { wakes_b.val += 1 }),
  )
  assert_eq(
    sess_a.dispatch("files", "open", [Undef]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_eq((wakes_a.val, wakes_b.val), (1, 0))
  assert_eq(
    sess_b.dispatch("files", "open", [Undef]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_eq((wakes_a.val, wakes_b.val), (1, 1))
  assert_eq(
    sess_a.dispatch("files", "readBytes", [
      Number(0.0),
      Number(0.0),
      Number(5.0),
    ]),
    Ok(ExternalBytes(b"ALPHA")),
  )
  assert_eq(
    sess_b.dispatch("files", "readBytes", [
      Number(0.0),
      Number(0.0),
      Number(4.0),
    ]),
    Ok(ExternalBytes(b"BETA")),
  )
  // Closing Session B must NOT clear Session A's picked files.
  sess_b.close()
  assert_true(sess_b.dispatch("files", "info", []) is Err({ code: Closed, .. }))
  match sess_a.dispatch("files", "info", []) {
    Ok(Str(info)) => assert_true(info.contains("/doc/alpha.txt"))
    _ => fail("expected Session A picked file info to remain intact")
  }
  assert_eq(
    sess_a.dispatch("files", "readBytes", [
      Number(0.0),
      Number(0.0),
      Number(5.0),
    ]),
    Ok(ExternalBytes(b"ALPHA")),
  )
  sess_a.close()
}

///|
test "NativeCapBundle ecosystem mount filters services by SessionScope::allowed_caps" {
  let b = @bundle.NativeCapBundle::memory()
  let eco_only = @CapSession.CapSession::new(
    b,
    scope=@CapSession.SessionScope::new(allowed_caps=Some(["ecosystem"])),
  )
  assert_eq(eco_only.dispatch("ecosystem", "services", []), Ok(Str("[]")))
  assert_eq(
    eco_only.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("status"),
      Str("{}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"permission_denied\"}")),
  )
  eco_only.close()

  let partial = @CapSession.CapSession::new(
    b,
    scope=@CapSession.SessionScope::new(
      allowed_caps=Some(["ecosystem", "location", "ecosystem.iap"]),
    ),
  )
  assert_eq(
    partial.dispatch("ecosystem", "services", []),
    Ok(Str("[\"iap\",\"location\"]")),
  )
  match
    partial.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("status"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("\"ok\":true"))
    _ => fail("expected iap allowed")
  }
  match
    partial.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("status"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("\"ok\":true"))
    _ => fail("expected location allowed")
  }
  assert_eq(
    partial.dispatch("ecosystem", "dispatch", [
      Str("bluetooth"),
      Str("status"),
      Str("{}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"permission_denied\"}")),
  )
  partial.close()
}

///|
test "two concurrent CapSessions sharing KvStorageDriver enforce shared 5 MiB quota without underflow" {
  let kv = @bundle.MemoryKvStorageDriver::new()
  let core = @bundle.CoreCapHooks::from_drivers(
    kv~,
    secrets=@bundle.MemorySecretStoreDriver::new(),
    net_io=(
      BundleMockTransport::{
        kv: Map([]),
        secrets: Map([]),
        net_polled: Ref(true),
        io_polled: Ref(true),
        panel_done: Ref(None),
      } : &@CapSession.NetIoDriver),
    clipboard=@caps_clipboard.MemoryClipboardDriver::new(),
    sys_info=fn() {
      {
        platform: "macos",
        arch: "arm64",
        hostname: "test",
        locale: "en-US",
        os_version: "15.0",
        cpu_count: 4,
      }
    },
  )
  let bundle : @bundle.NativeCapBundle = {
    ..@bundle.NativeCapBundle::memory(),
    core,
    kv_storage: Some(kv),
  }
  let s1 = @CapSession.CapSession::new(bundle)
  let s2 = @CapSession.CapSession::new(bundle)

  let three_mb = String::make(3 * 1024 * 1024, 'x')
  assert_eq(s1.dispatch("origin", "set", [Str("a"), Str(three_mb)]), Ok(Void))
  // Second concurrent session cannot bypass the shared 5 MiB quota.
  assert_true(
    s2.dispatch("origin", "set", [Str("b"), Str(three_mb)])
    is Err({ code: Internal, .. }),
  )

  // Removing via s1 updates shared quota so s2 can now store 3 MiB.
  assert_eq(s1.dispatch("origin", "remove", [Str("a")]), Ok(Void))
  assert_eq(s2.dispatch("origin", "set", [Str("b"), Str(three_mb)]), Ok(Void))

  // Direct core.kv_remove resets cached quota_bytes cleanly and never underflows.
  (bundle.core.kv_remove)("b")
  assert_eq(s1.dispatch("origin", "remove", [Str("b")]), Ok(Void))
  assert_eq(s1.dispatch("origin", "set", [Str("c"), Str(three_mb)]), Ok(Void))
  s1.close()
  s2.close()
}

///|
priv struct MultiDeferredIapDriver {
  pending_queries : Array[(Result[Array[@caps_iap.IapProduct], String]) -> Unit]
}

///|
impl @caps_iap.IapDriver for MultiDeferredIapDriver with fn is_available(_self) {
  true
}

///|
impl @caps_iap.IapDriver for MultiDeferredIapDriver with fn query_products(
  self,
  _ids,
  _kind,
  cb,
) {
  self.pending_queries.push(cb)
}

///|
impl @caps_iap.IapDriver for MultiDeferredIapDriver with fn launch_purchase(
  _self,
  _pid,
  cb,
) {
  cb({
    product_id: "p",
    purchase_token: "t",
    order_id: None,
    acknowledged: false,
    state: @caps_iap.IapPurchaseState::Cancelled,
  })
}

///|
impl @caps_iap.IapDriver for MultiDeferredIapDriver with fn acknowledge_purchase(
  _self,
  _tok,
  cb,
) {
  cb(Ok(()))
}

///|
impl @caps_iap.IapDriver for MultiDeferredIapDriver with fn restore_purchases(
  _self,
  cb,
) {
  cb(Ok([]))
}

///|
priv struct DeferredLocationDriver {
  inner : @caps_location.MemoryLocationDriver
  pending_locates : Array[(Result[@caps_location.Coordinates, String]) -> Unit]
}

///|
impl @caps_location.LocationDriver for DeferredLocationDriver with fn is_supported(
  _self,
) {
  true
}

///|
impl @caps_location.LocationDriver for DeferredLocationDriver with fn locate(
  self,
  _req,
  cb,
) {
  self.pending_locates.push(cb)
}

///|
impl @caps_location.LocationDriver for DeferredLocationDriver with fn start_watch(
  self,
  req,
  cb,
) {
  @caps_location.LocationDriver::start_watch(self.inner, req, cb)
}

///|
impl @caps_location.LocationDriver for DeferredLocationDriver with fn stop_watch(
  self,
  id,
) {
  @caps_location.LocationDriver::stop_watch(self.inner, id)
}

///|
impl @caps_location.LocationDriver for DeferredLocationDriver with fn add_geofence(
  self,
  region,
) {
  @caps_location.LocationDriver::add_geofence(self.inner, region)
}

///|
impl @caps_location.LocationDriver for DeferredLocationDriver with fn remove_geofence(
  self,
  id,
) {
  @caps_location.LocationDriver::remove_geofence(self.inner, id)
}

///|
impl @caps_location.LocationDriver for DeferredLocationDriver with fn on_geofence(
  self,
  cb,
) {
  @caps_location.LocationDriver::on_geofence(self.inner, cb)
}

///|
impl @caps_location.LocationDriver for DeferredLocationDriver with fn reverse_geocode(
  self,
  lat,
  lon,
  cb,
) {
  @caps_location.LocationDriver::reverse_geocode(self.inner, lat, lon, cb)
}

///|
test "two concurrent CapSessions sharing NativeCapBundle isolate pollResult, drainEvents, and wakes" {
  let iap_drv : MultiDeferredIapDriver = { pending_queries: [], }
  let loc_inner = @caps_location.MemoryLocationDriver::new(supported=true)
  let loc_drv : DeferredLocationDriver = {
    inner: loc_inner,
    pending_locates: [],
  }
  let bundle : @bundle.NativeCapBundle = {
    ..@bundle.NativeCapBundle::memory(),
    iap: iap_drv,
    location: loc_drv,
  }
  let wakes_a = Ref(0)
  let wakes_b = Ref(0)
  let sess_a = @CapSession.CapSession::new(
    bundle,
    scope=@CapSession.SessionScope::new(wake=fn() { wakes_a.val += 1 }),
  )
  let sess_b = @CapSession.CapSession::new(
    bundle,
    scope=@CapSession.SessionScope::new(wake=fn() { wakes_b.val += 1 }),
  )

  // Both sessions start an async IAP query and get req_1 in their own state.
  match
    sess_a.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("query_products"),
      Str("{\"ids\":[\"pro\"],\"kind\":\"non_consumable\"}"),
    ]) {
    Ok(Str(s)) =>
      assert_true(s.contains("\"pending\":true") && s.contains("req_1"))
    _ => fail("expected pending req_1 for session A")
  }
  match
    sess_b.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("query_products"),
      Str("{\"ids\":[\"plus\"],\"kind\":\"non_consumable\"}"),
    ]) {
    Ok(Str(s)) =>
      assert_true(s.contains("\"pending\":true") && s.contains("req_1"))
    _ => fail("expected pending req_1 for session B")
  }
  assert_eq(iap_drv.pending_queries.length(), 2)

  // Completing session A wakes only session A and leaves session B pending.
  iap_drv.pending_queries[0](
    Ok([
      {
        id: "pro",
        title: "Pro",
        description: "Pro tier",
        formatted_price: "$4.99",
        price_micros: 4990000L,
        currency_code: "USD",
        kind: @caps_iap.IapProductKind::NonConsumable,
      },
    ]),
  )
  assert_eq((wakes_a.val, wakes_b.val), (1, 0))
  assert_eq(
    sess_b.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("poll_result"),
      Str("{\"requestId\":\"req_1\"}"),
    ]),
    Ok(Str("{\"ok\":true,\"pending\":true}")),
  )
  match
    sess_a.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("poll_result"),
      Str("{\"requestId\":\"req_1\"}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("\"id\":\"pro\""))
    _ => fail("expected session A to receive pro product")
  }

  // Completing session B wakes only session B and returns session B's product.
  iap_drv.pending_queries[1](
    Ok([
      {
        id: "plus",
        title: "Plus",
        description: "Plus tier",
        formatted_price: "$9.99",
        price_micros: 9990000L,
        currency_code: "USD",
        kind: @caps_iap.IapProductKind::NonConsumable,
      },
    ]),
  )
  assert_eq((wakes_a.val, wakes_b.val), (1, 1))
  match
    sess_b.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("poll_result"),
      Str("{\"requestId\":\"req_1\"}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("\"id\":\"plus\""))
    _ => fail("expected session B to receive plus product")
  }

  // Streaming drainEvents and wakes remain isolated per CapSession.
  match
    sess_a.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("start_watch"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("\"watchId\":1"))
    _ => fail("expected start_watch for session A")
  }
  loc_inner.push_location(
    @caps_location.Coordinates::new(10.5, 20.5, timestamp_ms=1000L),
  )
  assert_eq((wakes_a.val, wakes_b.val), (2, 1))
  assert_eq(
    sess_b.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("drain_events"),
      Str("{}"),
    ]),
    Ok(Str("{\"ok\":true,\"events\":[],\"dropped\":0}")),
  )
  match
    sess_a.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("drain_events"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("10.5"))
    _ => fail("expected session A to drain its own location event")
  }

  // Switching active watch to session B wakes only session B.
  assert_eq(
    sess_a.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("stop_watch"),
      Str("{\"watchId\":1}"),
    ]),
    Ok(Str("{\"ok\":true}")),
  )
  match
    sess_b.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("start_watch"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("\"watchId\":2"))
    _ => fail("expected start_watch for session B")
  }
  let wakes_a_before = wakes_a.val
  let wakes_b_before = wakes_b.val
  loc_inner.push_location(
    @caps_location.Coordinates::new(30.5, 40.5, timestamp_ms=2000L),
  )
  assert_eq((wakes_a.val, wakes_b.val), (wakes_a_before, wakes_b_before + 1))
  assert_eq(
    sess_a.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("drain_events"),
      Str("{}"),
    ]),
    Ok(Str("{\"ok\":true,\"events\":[],\"dropped\":0}")),
  )
  match
    sess_b.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("drain_events"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("30.5"))
    _ => fail("expected session B to drain its own location event")
  }
  sess_a.close()
  sess_b.close()
}

///|
test "ecosystem poll_result enforces service-tag isolation and top-level ecosystem.* gate" {
  let loc_drv : DeferredLocationDriver = {
    inner: @caps_location.MemoryLocationDriver::new(supported=true),
    pending_locates: [],
  }
  let bundle : @bundle.NativeCapBundle = {
    ..@bundle.NativeCapBundle::memory(),
    location: loc_drv,
  }
  let scoped = @CapSession.CapSession::new(
    bundle,
    scope=@CapSession.SessionScope::new(
      allowed_caps=Some(["ecosystem", "ecosystem.iap", "ecosystem.location"]),
    ),
  )
  match
    scoped.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("locate"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("req_1"))
    _ => fail("expected pending location req_1")
  }
  // Cross-service poll_result fails even while pending.
  assert_eq(
    scoped.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("poll_result"),
      Str("{\"requestId\":\"req_1\"}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"unknown_request\"}")),
  )
  // Top-level poll_result / pollResult rejected without ecosystem.*.
  assert_eq(
    scoped.dispatch("ecosystem", "dispatch", [
      Str("poll_result"),
      Str(""),
      Str("{\"requestId\":\"req_1\"}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"permission_denied\"}")),
  )
  assert_eq(
    scoped.dispatch("ecosystem", "dispatch", [
      Str("pollResult"),
      Str(""),
      Str("{\"requestId\":\"req_1\"}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"permission_denied\"}")),
  )

  // Complete location request; cross-service poll_result must neither read nor consume it.
  loc_drv.pending_locates[0](
    Ok(@caps_location.Coordinates::new(48.8566, 2.3522, timestamp_ms=3000L)),
  )
  assert_eq(
    scoped.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("poll_result"),
      Str("{\"requestId\":\"req_1\"}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"unknown_request\"}")),
  )
  assert_eq(
    scoped.dispatch("ecosystem", "dispatch", [
      Str("poll_result"),
      Str(""),
      Str("{\"requestId\":\"req_1\"}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"permission_denied\"}")),
  )
  match
    scoped.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("poll_result"),
      Str("{\"requestId\":\"req_1\"}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("48.8566"))
    _ => fail("expected location.poll_result to return intact result")
  }
  scoped.close()

  // With ecosystem.* allowed, top-level poll_result works while cross-service poll_result still rejects.
  let star = @CapSession.CapSession::new(
    bundle,
    scope=@CapSession.SessionScope::new(
      allowed_caps=Some(["ecosystem", "ecosystem.*"]),
    ),
  )
  match
    star.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("locate"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("req_1"))
    _ => fail("expected pending location req_1 on wildcard session")
  }
  loc_drv.pending_locates[1](
    Ok(@caps_location.Coordinates::new(51.5074, -0.1278, timestamp_ms=4000L)),
  )
  assert_eq(
    star.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("poll_result"),
      Str("{\"requestId\":\"req_1\"}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"unknown_request\"}")),
  )
  match
    star.dispatch("ecosystem", "dispatch", [
      Str("poll_result"),
      Str(""),
      Str("{\"requestId\":\"req_1\"}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("51.5074"))
    _ => fail("expected top-level poll_result to succeed with ecosystem.*")
  }
  star.close()
}
