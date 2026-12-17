///|
test "bare-name components mount through GuestUi onto the shared kernel" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let ui = @HostGuestUi.HostGuestUi::new(
    @UiHost.UiHostSession::new(mock.host_ops()),
  )
  let kit = @UiKitGuest.install(ui)
  let g : &@ui_core_guest.GuestUi = ui
  assert_true(@UiKitGuest.supported_tags().contains("Button"))
  assert_true(g.create("Nope") is Err({ code: BadArgs, .. }))
  // The retired kit: prefix has no alias.
  assert_true(g.create("kit:Button") is Err({ code: BadArgs, .. }))
  // Button: props, press event lifted to GuestEvent.
  let btn = g.create("Button").unwrap()
  ignore(g.set_prop(btn, "label", Str("Save")))
  ignore(g.set_prop(btn, "testid", Str("kit-btn")))
  ignore(g.insert_before(g.root(), btn, None))
  // Card: a guest label placed into the "body" slot survives prop re-renders.
  let card = g.create("Card").unwrap()
  ignore(g.set_prop(card, "title", Str("Profile")))
  ignore(g.insert_before(g.root(), card, None))
  let lbl = g.create("ui:label").unwrap()
  ignore(g.set_prop(lbl, "testid", Str("slot-child")))
  ignore(g.set_prop(lbl, "slot", Str("body")))
  ignore(g.insert_before(card, lbl, None))
  ignore(g.set_prop(card, "title", Str("Updated")))
  g.flush()
  let s = ui.session()
  assert_eq(s.parent_of(s.parent_of(lbl).unwrap()), Some(card))
  mock.click(mock.node_by_testid("kit-btn").unwrap())
  let evs = g.drain_events()
  assert_true(evs.length() == 1 && evs[0].node == btn && evs[0].name == "press")
  // Select: component command.
  let sel = g.create("Select").unwrap()
  ignore(
    g.set_prop(sel, "options", Str("[[\"a\",\"Alpha\"],[\"b\",\"Beta\"]]")),
  )
  ignore(g.insert_before(g.root(), sel, None))
  assert_true(g.command("select", Some(sel), "b") is Ok("b"))
  assert_true(g.destroy(card) is Ok(_))
  kit.dispose()
}

///|
test "kit command passes scalars as strings and rejects bytes" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let ui = @HostGuestUi.HostGuestUi::new(
    @UiHost.UiHostSession::new(mock.host_ops()),
  )
  let kit = @UiKitGuest.install(ui)
  let g : &@ui_core_guest.GuestUi = ui
  let sel = g.create("Select").unwrap()
  ignore(
    g.set_prop(sel, "options", Str("[[\"a\",\"Alpha\"],[\"b\",\"Beta\"]]")),
  )
  ignore(g.insert_before(g.root(), sel, None))
  assert_true(g.run_op("select", Some(sel), Str("a")) is Ok(Str("a")))
  assert_true(
    g.run_op("select", Some(sel), Bytes(b"\x01\x02"))
    is Err({ code: BadArgs, .. }),
  )
  kit.dispose()
}

///|
test "install_with_options and components_with mount KitEnv custom tag and pass Bytes command" {
  let spec : @UiKitSpec.ComponentSpec = {
    name: "acme:CounterCard",
    js_name: "acme:CounterCard",
    layer: @UiKitSpec.ComponentLayer::Widget,
    meta: @UiKitSpec.ComponentMeta::new(role="region"),
    slots: [],
    props: [
      @UiKitSpec.PropSpec::value("title", ty=@UiKitSpec.ValueType::Text),
      @UiKitSpec.PropSpec::value("testid", ty=@UiKitSpec.ValueType::Text),
    ],
    events: [],
    actions: [],
  }
  let def = @UiKitAuthoring.define_bag_component(spec, fn(bctx) {
    let title = bctx.str("title", default="Init")
    @Ui.ViewBuilder::make("ui:label")
    .prop_str("testid", bctx.str("testid", default="guest-acme-lbl"))
    .prop_str("text", "Card:\{title}")
    .to_node()
  })
  let comp_reg = @UiKitHost.host_catalog_registry()
  comp_reg.add(def).unwrap()
  let env = @UiKitAuthoring.KitEnv::new(
    @UiKitSkinCore.default_skin(),
    comp_reg,
    @UiKitSpec.AgentRegistry::new(),
  )
  let byte_echo = @UiKitHost.KitComponentHandler::make(
    render=fn(_) { @Ui.ViewBuilder::make("ui:vstack").to_node() },
    command_value=fn(_ctx, name, arg) {
      if name == "echo" {
        Ok(arg)
      } else {
        Err(@UiKitHost.KitHostError::UnsupportedAction(name))
      }
    },
  )
  let opts = @UiKitGuest.GuestKitOptions::new(kit_env=env, custom_handlers=[
    ("acme:ByteEcho", byte_echo),
  ])
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let ui = @HostGuestUi.HostGuestUi::new(
    @UiHost.UiHostSession::new(mock.host_ops()),
  )
  let dispose = @UiKitGuest.components_with(opts)(ui)
  let g : &@ui_core_guest.GuestUi = ui
  let card = g.create("acme:CounterCard").unwrap()
  ignore(g.set_prop(card, "title", Str("GuestOk")))
  ignore(g.set_prop(card, "testid", Str("guest-acme-lbl")))
  ignore(g.insert_before(g.root(), card, None))
  g.flush()
  let lbl = mock.node_by_testid("guest-acme-lbl").unwrap()
  assert_true(mock.prop_of(lbl, "text") is Some(Text("Card:GuestOk")))

  let echo = g.create("acme:ByteEcho").unwrap()
  ignore(g.insert_before(g.root(), echo, None))
  assert_true(
    g.run_op("echo", Some(echo), Bytes(b"\xaa\xbb\xcc"))
    is Ok(Bytes(b"\xaa\xbb\xcc")),
  )
  dispose()

  let bad_opts = @UiKitGuest.GuestKitOptions::new(custom_handlers=[
    ("kit:BadPrefix", byte_echo),
  ])
  assert_true(
    @UiKitGuest.try_install_with_options(ui, bad_opts) is Err(InvalidName(_)),
  )
}
