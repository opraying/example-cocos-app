///|
/// Fake kit registry: each instance is a kernel vstack anchor; slotted
/// children land under the anchor and the slot name is recorded.
struct FakeKit {
  ui : @HostGuestUi.HostGuestUi[Int32]
  ids : Map[Int32, String]
  log : Array[String]
  events : Array[@ui_core_guest.GuestEvent]
  args : Array[@HostValue.HostArg]
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn create(self, tag) {
  let id = self.ui.session().create_node(VStack)
  self.ids.set(id, tag)
  Ok(id)
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn is_component(self, id) {
  self.ids.contains(id)
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn set_prop(
  self,
  id,
  key,
  _v,
) {
  self.log.push("prop \{self.ids[id]} \{key}")
  if key == "open" {
    self.events.push({ node: id, name: "open_change", args: [Bool(true)], })
  }
  Ok(())
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn unset_prop(self, id, key) {
  self.log.push("unset \{self.ids[id]} \{key}")
  Ok(())
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn insert(
  self,
  comp,
  child,
  slot,
  _before,
) {
  self.log.push("slot \{slot.unwrap_or("default")}")
  self.ui.session().insert_before(comp, child)
  Ok(())
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn remove(self, _comp, child) {
  self.ui.session().detach_node(child)
  Ok(())
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn command(
  self,
  id,
  name,
  arg,
) {
  self.log.push("cmd \{self.ids[id]} \{name}")
  self.args.push(arg)
  match (name, arg) {
    ("echo", Bytes(b)) => Ok(Bytes(b))
    ("snapshot", _) => Ok(Bytes(b"png"))
    _ => Ok(Str("ok"))
  }
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn destroy(self, id) {
  self.log.push("destroy \{self.ids[id]}")
  self.ui.session().destroy_node(id)
  self.ids.remove(id)
}

///|
impl @ui_core_guest.ComponentHost for FakeKit with fn drain_events(self) {
  let out = self.events.copy()
  self.events.clear()
  out
}

///|
test "component-name tags route through the ComponentHost hook" {
  let mock = @HostTesting.MockNativeHost::new()
  let ui = @HostGuestUi.HostGuestUi::new(
    @UiHost.UiHostSession::new(mock.host_ops()),
  )
  let kit = { ui, ids: {}, log: [], events: [], args: [], }
  ui.set_component_host(kit)
  let g : &@ui_core_guest.GuestUi = ui
  let dlg = g.create("Dialog").unwrap()
  g.insert_before(g.root(), dlg, None).unwrap()
  let title = g.create("ui:label").unwrap()
  g.set_prop(title, "slot", Str("title")).unwrap()
  g.set_prop(title, "testid", Str("dlg-title")).unwrap()
  g.insert_before(dlg, title, None).unwrap()
  g.set_prop(dlg, "open", Bool(true)).unwrap()
  assert_eq(g.command("close", Some(dlg), "").unwrap(), "ok")
  let evs = g.drain_events()
  assert_true(evs == [{ node: dlg, name: "open_change", args: [Bool(true)], }])
  g.flush()
  assert_true(mock.node_by_testid("dlg-title") is Some(_))
  g.destroy(dlg).unwrap()
  assert_eq(kit.log, [
    "slot title", "prop Dialog open", "cmd Dialog close", "destroy Dialog",
  ])
  // Without a component host, component tags are an explicit unsupported op.
  let bare = @HostGuestUi.HostGuestUi::new(
    @UiHost.UiHostSession::new(mock.host_ops()),
  )
  let b : &@ui_core_guest.GuestUi = bare
  match b.create("Select") {
    Err(e) => assert_eq(e.code, UnsupportedOp)
    Ok(_) => fail("component tag without host must fail")
  }
  // Namespaced third-party names route to the host too; ui: stays elemental.
  match b.create("acme:Counter") {
    Err(e) => assert_eq(e.code, UnsupportedOp)
    Ok(_) => fail("namespaced component without host must fail")
  }
  match b.create("ui:nope") {
    Err(e) => assert_eq(e.code, BadArgs)
    Ok(_) => fail("unknown ui: element must fail")
  }
}

///|
test "ComponentHost::command receives typed args unchanged (Bytes intact)" {
  let mock = @HostTesting.MockNativeHost::new()
  let ui = @HostGuestUi.HostGuestUi::new(
    @UiHost.UiHostSession::new(mock.host_ops()),
  )
  let kit = { ui, ids: {}, log: [], events: [], args: [], }
  ui.set_component_host(kit)
  let g : &@ui_core_guest.GuestUi = ui
  let list = g.create("List").unwrap()
  let payload = Bytes::from_array([b'\x00', b'\xFF', b'\x10', b'\x80'])
  // run_op forwards the HostArg as-is and returns the component's HostRet.
  assert_eq(
    g.run_op("echo", Some(list), Bytes(payload)),
    Ok(@HostValue.HostRet::Bytes(payload)),
  )
  assert_eq(
    g.run_op("scroll_to_index", Some(list), Number(3.0)).unwrap(),
    Str("ok"),
  )
  // The string command surface wraps its argument as Str.
  assert_eq(g.command("open", Some(list), "x").unwrap(), "ok")
  assert_eq(kit.args, [Bytes(payload), Number(3.0), Str("x")])
  // A binary component result is never collapsed to "" on the string surface.
  match g.command("snapshot", Some(list), "") {
    Err(e) => assert_eq(e.code, BadArgs)
    Ok(s) => fail("binary result must not become \{s}")
  }
  assert_eq(
    g.run_op("snapshot", Some(list), Undef),
    Ok(@HostValue.HostRet::Bytes(b"png")),
  )
}

///|
priv struct SlotTrackHost {
  ui : @HostGuestUi.HostGuestUi[Int32]
  comps : Set[Int32]
  ops : Array[String]
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn create(self, _tag) {
  let id = self.ui.session().create_node(VStack)
  self.comps.add(id)
  Ok(id)
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn is_component(
  self,
  id,
) {
  self.comps.contains(id)
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn set_prop(
  _self,
  _id,
  _k,
  _v,
) {
  Ok(())
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn unset_prop(
  _self,
  _id,
  _k,
) {
  Ok(())
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn insert(
  self,
  comp,
  child,
  slot,
  _before,
) {
  self.ops.push("insert:\{comp}:\{child}:\{slot.unwrap_or("default")}")
  Ok(())
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn remove(
  self,
  comp,
  child,
) {
  self.ops.push("remove:\{comp}:\{child}")
  Ok(())
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn command(
  _self,
  _id,
  _name,
  _arg,
) {
  Ok(Undef)
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn destroy(_self, _id) {
  ()
}

///|
impl @ui_core_guest.ComponentHost for SlotTrackHost with fn drain_events(_self) {
  []
}

///|
test "HostGuestUi syncs dynamic slot re-projection and child detach/destroy with ComponentHost::remove" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let ui = @HostGuestUi.HostGuestUi::new(session)
  let track : SlotTrackHost = { ui, comps: Set([]), ops: [], }
  ui.set_component_host(track)
  let g : &@ui_core_guest.GuestUi = ui

  let scanner = g.create("acme:CameraScanner").unwrap()
  let hud = g.create("ui:label").unwrap()
  g.set_prop(hud, "slot", Str("hud")).unwrap()
  g.insert_before(scanner, hud, None).unwrap()
  // Dynamic slot move removes from old slot and re-inserts into new slot.
  g.set_prop(hud, "slot", Str("footer")).unwrap()
  // Explicit detach removes child via ComponentHost::remove without calling session.detach_node twice.
  g.detach(hud).unwrap()
  // Unset slot on detached child does not spuriously remove again.
  g.unset_prop(hud, "slot").unwrap()

  // Re-attach and destroy child directly -> notifies ComponentHost::remove too.
  g.insert_before(scanner, hud, None).unwrap()
  g.destroy(hud).unwrap()

  assert_eq(track.ops, [
    "insert:\{scanner}:\{hud}:hud",
    "remove:\{scanner}:\{hud}",
    "insert:\{scanner}:\{hud}:footer",
    "remove:\{scanner}:\{hud}",
    "insert:\{scanner}:\{hud}:default",
    "remove:\{scanner}:\{hud}",
  ])
  session.dispose()
}
