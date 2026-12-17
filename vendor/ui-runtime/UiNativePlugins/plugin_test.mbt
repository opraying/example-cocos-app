///|
priv struct CameraAiHost {
  mut model : String
  queue : Array[@CapMount.CapEvent]
}

///|
priv enum CameraAppMsg {
  RunDetect
  DetectDone(String)
  Streamed(Json)
  ZoomRejected
  CapFailed(@CapError.CapError)
}

///|
test "PluginBundle fail-fast validation blocks bad view names, reserved overrides, kit_def duplicates, and collides safely" {
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  let noop_view = fn() {
    @UiHostCore.HostCustomViewSpec::make(create=fn() { 1 })
  }
  let noop_handler = @UiKitHost.KitComponentHandler::make(render=fn(_ctx) {
    @Ui.ViewBuilder::make("ui:vstack").to_node()
  })

  // Double-prefixed or system-reserved view name rejected by default.
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="bad_prefix", views=[
        @PluginSpec.stateless_view("ui:custom:acme:preview", noop_view),
      ]),
    )
    is Err(InvalidNativeViewName(_)),
  )
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="bad_override", views=[
        @PluginSpec.stateless_view("switch", noop_view),
      ]),
    )
    is Err(InvalidNativeViewName("switch")),
  )
  // Explicit opt-in allows overriding reserved system view.
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(
        name="sys_override",
        views=[@PluginSpec.stateless_view("switch", noop_view)],
        allow_system_view_override=true,
      ),
    )
    is Ok(_),
  )

  // Underscore in component handler tag is now accepted uniformly across planes.
  assert_true(
    bundle.add(
      @UiNativePlugins.with_kit_handler(
        @PluginSpec.FeaturePlugin::new(name="ok_underscore"),
        "acme_camera_ai:CameraScanner",
        noop_handler,
      ),
    )
    is Ok(_),
  )

  // Underscore boundary stays distinct ("com.acme_ai" vs "com_acme.ai" accepted)
  // while genuine TS namespace ident collision ("com.acme.ai" vs "com.acme__ai") is rejected!
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="ns_1", caps=[
        @CapMount.CapMount::new(@CapTable.CapTable::new("com.acme_ai", []), make_host=fn() {
          ()
        }).def(),
      ]),
    )
    is Ok(_),
  )
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="ns_distinct", caps=[
        @CapMount.CapMount::new(@CapTable.CapTable::new("com_acme.ai", []), make_host=fn() {
          ()
        }).def(),
      ]),
    )
    is Ok(_),
  )
  // Adding "com.acme__ai" alongside "com.acme_ai" collides on mbt_ns_prefix ("com__acme_ai").
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="ns_mbt_collide", caps=[
        @CapMount.CapMount::new(@CapTable.CapTable::new("com.acme__ai", []), make_host=fn() {
          ()
        }).def(),
      ]),
    )
    is Err(
      DuplicateMbtFacadePrefix("com.acme__ai", "com.acme_ai", "com__acme_ai"),
    ),
  )
  // On a fresh bundle without "com.acme_ai", genuine TS namespace ident collision
  // ("com.acme.ai" vs "com.acme__ai") is rejected with DuplicateTsNamespaceIdent!
  let ts_collide_bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(
    ts_collide_bundle.add(
      @PluginSpec.FeaturePlugin::new(name="ns_2_collide", caps=[
        @CapMount.CapMount::new(@CapTable.CapTable::new("com.acme__ai", []), make_host=fn() {
          ()
        }).def(),
        @CapMount.CapMount::new(@CapTable.CapTable::new("com.acme.ai", []), make_host=fn() {
          ()
        }).def(),
      ]),
    )
    is Err(
      DuplicateTsNamespaceIdent("com.acme.ai", "com.acme__ai", "com__acme__ai"),
    ),
  )

  // Invalid kit_def fails fast inside `add`.
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="bad_kit_def", kit_defs=[
        fn(_reg) { Err(DuplicateName("Button")) },
      ]),
    )
    is Err(KitEnvError(DuplicateName("Button"))),
  )
}

///|
test "Multi-window PluginBundle isolation, strict=true build_kit_env without Switch, and CameraAi end-to-end" {
  let camera_slot : @CapMount.CapSlot[CameraAiHost] = @CapMount.CapSlot::new(
    "com.acme.camera_ai",
  )
  let camera_table : @CapTable.CapTable[CameraAiHost] = @CapTable.CapTable::new(
    "com.acme.camera_ai",
    version="1.0.0",
    [
      @CapTable.OpSpec::new("setModel", args=[("model", Str)], ret=Bool, fn(
        h,
        args,
      ) {
        h.model = @HostValue.arg_str(args, 0)
        Ok(Bool(true))
      }),
      @CapTable.OpSpec::new("detectFrame", args=[("frame", Bytes)], ret=Str, fn(
        h,
        args,
      ) {
        let bytes = match args.get(0) {
          Some(Bytes(b)) => b
          _ => b""
        }
        Ok(
          Str(
            Json::object({
              "model": Json::string(h.model),
              "bytes": Json::number(bytes.length().to_double()),
            }).stringify(),
          ),
        )
      }),
    ],
    events=[
      @CapTable.EventSpec::new(
        "detection",
        Record([@CapTable.Field::new("label", Str)]),
        survives_reload=true,
      ),
    ],
  )
  let made_hosts = Ref(0)
  let cap_def = @CapMount.CapMount::new(
    camera_table,
    make_host=fn() {
      made_hosts.val += 1
      { model: "yolo-v8", queue: [], }
    },
    take_events=fn(h) {
      let ev = h.queue.copy()
      h.queue.clear()
      ev
    },
    has_pending=fn(h) { !h.queue.is_empty() },
  ).def(slot=camera_slot)

  let m1 = @HostTesting.MockNativeHost::new(viewport_w=480.0, viewport_h=320.0)
  let m2 = @HostTesting.MockNativeHost::new(viewport_w=480.0, viewport_h=320.0)
  let preview_emit : Ref[((@UiHostCore.HostEvent) -> Unit)?] = { val: None, }
  let applied_zooms : Array[Double] = []
  let view_allocs = Ref(0)
  let view_factory = fn() {
    view_allocs.val += 1
    let which = view_allocs.val
    let host_target = if which == 1 { m1 } else { m2 }
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { host_target.alloc_custom_node("acme:camera_preview") },
      attach=fn(_node, emit) { preview_emit.val = Some(emit) },
      set_prop=fn(_node, prop) {
        match prop {
          CustomProp("zoom", Num(z)) => applied_zooms.push(z)
          _ => ()
        }
      },
      controlled_props=["zoom"],
    )
  }

  let scanner_handler = @UiKitHost.KitComponentHandler::make(
    render=fn(ctx) {
      let zoom = ctx.prop_num("zoom", default=1.0)
      @Ui.ViewBuilder::make("ui:vstack").children([
        @Ui.ViewBuilder::make("ui:custom:acme:camera_preview")
        .prop_str("testid", "cam-preview")
        .prop_num("zoom", zoom)
        .to_node(),
        ctx.slot_anchor("hud"),
      ])
    },
    command_value=fn(ctx, name, arg) {
      match name {
        "capture" => {
          ctx.emit("captured", [arg])
          Ok(Str("captured"))
        }
        _ => Err(UnsupportedAction(name))
      }
    },
  )

  let custom_ext_tag : @CapMount.ExtensionTag[String] = @CapMount.ExtensionTag::new(
    "custom_meta",
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(
    bundle.add(
      @UiNativePlugins.with_kit_handler(
        @PluginSpec.FeaturePlugin::new(name="acme-camera-ai", caps=[cap_def], views=[
          @PluginSpec.stateless_view("acme:camera_preview", view_factory),
        ]),
        "acme_camera_ai:CameraScanner",
        scanner_handler,
      )
      .with_napi_addon(
        @PluginSpec.NapiAddonDecl::new(
          name="acme_tensor_rt",
          static_symbol="napi_register_acme_trt",
        ),
      )
      .with_extension(custom_ext_tag, "meta-v1"),
    )
    is Ok(_),
  )
  assert_eq(bundle.napi_addons().length(), 1)
  assert_eq(bundle.extensions(custom_ext_tag), ["meta-v1"])
  assert_eq(made_hosts.val, 0)
  assert_true(bundle.to_host_caps_dts().contains("com.acme.camera_ai"))
  assert_eq(made_hosts.val, 0)

  // Install the SAME PluginBundle onto TWO independent CapSessions -> zero shared state!
  let caps1 = @CapSession.CapSession::memory()
  let caps2 = @CapSession.CapSession::memory()
  assert_true(bundle.install_caps(caps1) is Ok(_))
  assert_true(bundle.install_caps(caps2) is Ok(_))
  assert_true(
    caps1.dispatch("com.acme.camera_ai", "setModel", [Str("v1-custom")])
    is Ok(Bool(true)),
  )
  assert_eq(caps1.host(camera_slot).unwrap().model, "v1-custom")
  assert_eq(caps2.host(camera_slot).unwrap().model, "yolo-v8")
  caps2.close()
  // Closing session 2 leaves session 1 healthy.
  assert_eq(caps1.host(camera_slot).unwrap().model, "v1-custom")

  // strict=true build_kit_env / guest_kit_options SUCCEEDS on MockNativeHost without "switch"!
  let bare_sess = @UiHost.UiHostSession::new(m2.host_ops())
  assert_true(bundle.build_kit_env(bare_sess, strict=true) is Ok(_))
  bare_sess.dispose()

  // Effect UI root on MockNativeHost 1 with CameraAi cap + preview rollback + wake.
  let root_comp : @Ui.UiComp[
    Unit,
    String,
    CameraAppMsg,
    @Ui.Provided[@CapsUi.CapSessionCap],
  ] = @Ui.UiComp::make(
    "CameraApp",
    init=fn(ctx) { ctx.set("idle") },
    update=fn(ctx, msg) {
      match msg {
        RunDetect =>
          ctx.run_one(
            @CapsUi.cap_dispatch_cmd.issue_match(
              ("com.acme.camera_ai", "detectFrame", [Bytes(b"\xaa\xbb")]),
              on_success=fn(ret) {
                match ret {
                  Str(s) => DetectDone(s)
                  _ => DetectDone("other")
                }
              },
              on_failure=fn(e) { CapFailed(e) },
            ),
          )
        DetectDone(res) => ctx.set("op:" + res)
        Streamed(ev) => ctx.set("det:" + ev.stringify())
        ZoomRejected => ctx.set("zoom-rejected")
        CapFailed(e) => ctx.set("err:" + e.to_string())
      }
    },
    subscriptions=fn(_m, _p) {
      [
        @CapsUi.cap_ns_channel_sub.subscribe(
          ("com.acme.camera_ai", "detection"),
          fn(j) { Streamed(j) },
        ),
      ]
    },
    view=fn(_h, state) {
      @Ui.ViewBuilder::make("ui:vstack").children([
        @Ui.ViewBuilder::make("ui:custom:acme:camera_preview")
        .prop_str("testid", "preview")
        .prop_num("zoom", 1.5)
        .on_with("change", fn(_) { Some(ZoomRejected) })
        .to_node(),
        @Ui.ViewBuilder::make("ui:label")
        .prop_str("testid", "status")
        .prop_str("text", state)
        .to_node(),
      ])
    },
  )

  let root = @UiNativeReconciler.mount_root_host(
    m1.host_ops(),
    root_comp.provide(@CapsUi.cap_session_layer(caps1)),
    (),
    setup_session=fn(sess) { bundle.install_views_on_host(m1, sess) },
  )
  let _att = @UiNativeCaps.attach_cap_session(
    root,
    caps1,
    close_on_dispose=true,
  )
  root.flush()

  root.send(RunDetect)
  root.flush()
  let lbl = m1.node_by_testid("status").unwrap()
  match m1.prop_of(lbl, "text") {
    Some(Text(s)) => assert_true(s.contains("\"bytes\":2"))
    _ => fail("expected CmdService result on status")
  }

  // Controlled zoom reverts ChangeNum(3.0) back to 1.5.
  assert_eq(applied_zooms, [1.5])
  preview_emit.val.unwrap()(ChangeNum(3.0))
  root.flush()
  assert_eq(applied_zooms, [1.5, 1.5])

  // Background wake pushes event into cap_ns_channel_sub.
  caps1.host(camera_slot).unwrap().queue.push({
    channel: "detection",
    payload: Json::object({ "label": Json::string("person") }),
  })
  caps1.wake()
  match m1.prop_of(lbl, "text") {
    Some(Text(s)) => assert_true(s.contains("\"label\":\"person\""))
    _ => fail("expected detection payload on status")
  }

  let guest_opts = bundle
    .guest_kit_options(root.session(), strict=true)
    .unwrap()
  let kit_reg = @UiKitHost.UiKitHostRegistry::new(root.session())
  kit_reg.set_kit_env_before_mount(guest_opts.kit_env.unwrap())
  for h in guest_opts.custom_handlers {
    assert_true(kit_reg.register_component(h.0, h.1) is Ok(_))
  }
  let scanner_id = kit_reg.create("acme_camera_ai:CameraScanner").unwrap()
  let hud_id = root.session().create_node(Label)
  assert_true(
    kit_reg.insert_child(scanner_id, hud_id, Some("hud"), None) is Ok(_),
  )
  assert_true(
    kit_reg.command_value(scanner_id, "capture", Str("frame-99"))
    is Ok(Str("captured")),
  )
  assert_eq(kit_reg.drain_events(), [
    { node: scanner_id, name: "captured", args: [Str("frame-99")], },
  ])
  kit_reg.dispose()

  let dts = bundle.to_host_caps_dts()
  assert_true(dts.contains("export declare namespace com__acme__camera_ai {"))
  let facades = bundle.to_mbt_js_facades()
  assert_eq(facades.length(), 1)
  assert_true(
    facades[0].1.contains(
      "pub extern \"js\" fn com__acme__camera_ai_detect_frame(frame : Bytes) -> String",
    ),
  )

  root.dispose()
  assert_true(caps1.is_closed())
}

///|
test "PluginBundle checks bare channels generically via CapSession (mount_defaults=false vs true) and supports SlotSpec::unstyled" {
  let empty_caps = @CapSession.CapSession::memory(mount_defaults=false)
  let bare_plugin : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="custom-bare-tray",
    caps=[
      @CapMount.CapMount::new(
        @CapTable.CapTable::new("tray_alt", [], events=[
          @CapTable.EventSpec::new("tray", Str),
        ]),
        make_host=fn() { () },
      ).def(),
    ],
    kit_defs=[
      fn(reg) {
        let spec : @UiKitSpec.ComponentSpec = {
          name: "acme::RawOverlay",
          js_name: "acme:RawOverlay",
          meta: @UiKitSpec.ComponentMeta::new(role="region"),
          layer: Core,
          slots: [@UiKitSpec.SlotSpec::unstyled("overlay")],
          props: [],
          events: [],
          actions: [],
        }
        reg.add(
          @UiKitAuthoring.define_bag_component(spec, fn(c) {
            c.slot_or_empty("overlay")
          }),
        )
      },
    ],
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  // Bare "tray" channel is allowed at add() time (no hardcoded builtin blocklist).
  assert_true(bundle.add(bare_plugin) is Ok(_))
  // On mount_defaults=false CapSession, installing it succeeds!
  assert_true(bundle.install_caps(empty_caps) is Ok(_))
  // On mount_defaults=true CapSession (which already owns "tray" event channel),
  // install_caps detects the bare channel conflict generically!
  let default_caps = @CapSession.CapSession::memory(mount_defaults=true)
  assert_true(
    bundle.install_caps(default_caps)
    is Err(ConflictingEventChannel("tray_alt", "tray", "tray")),
  )
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let ui_sess = @UiHost.UiHostSession::new(mock.host_ops())
  assert_true(bundle.guest_kit_options(ui_sess, strict=true) is Ok(_))
  ui_sess.dispose()
  default_caps.close()
  empty_caps.close()
}

///|
test "PluginBundle::install_caps skip_existing and to_mbt_js_facades zero_copy_input_bytes" {
  let table : @CapTable.CapTable[Ref[Int32]] = @CapTable.CapTable::new(
    "com.acme.bytes",
    [
      @CapTable.OpSpec::new("send", args=[("buf", Bytes)], ret=Void, fn(
        _h,
        _args,
      ) {
        Ok(Void)
      }),
    ],
  )
  let plugin : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="bytes_plug",
    caps=[@CapMount.CapMount::new(table, make_host=fn() { Ref(0) }).def()],
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(bundle.add(plugin) is Ok(_))
  let shared_caps = @CapSession.CapSession::memory(mount_defaults=false)
  assert_true(bundle.install_caps(shared_caps) is Ok(_))
  assert_true(bundle.install_caps(shared_caps) is Err(CapMountFailed(_, _)))
  assert_true(bundle.install_caps(shared_caps, skip_existing=true) is Ok(_))
  shared_caps.close()

  let zc = bundle.to_mbt_js_facades(zero_copy_input_bytes=true)
  assert_eq(zc.length(), 1)
  assert_false(zc[0].1.contains("new Uint8Array(__p0)"))
}

///|
test "FeaturePlugin::views validates uniqueness and receives live UiHostSession on install" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let sessions_seen = Ref(0)
  let cam_plugin : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="session-cam",
    views=[
      (
        "acme:session_cam",
        fn(sess) {
          sessions_seen.val += 1
          let host = sess.host_surface(@HostTesting.surface_slot).unwrap()
          @UiHostCore.HostCustomViewSpec::make(create=fn() {
            host.alloc_custom_node("acme:session_cam")
          })
        },
      ),
    ],
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(bundle.add(cam_plugin) is Ok(_))
  assert_eq(bundle.native_view_names(), ["acme:session_cam"])
  let bad_dup : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="dup-cam",
    views=[
      @PluginSpec.stateless_view("acme:session_cam", fn() {
        @UiHostCore.HostCustomViewSpec::make(create=fn() { 1 })
      }),
    ],
  )
  assert_true(
    bundle.add(bad_dup) is Err(DuplicateNativeView("acme:session_cam")),
  )

  let sess1 = @UiHost.UiHostSession::new(mock.host_ops())
  bundle.install_views(sess1)
  assert_true(sess1.has_view("acme:session_cam"))
  assert_eq(sessions_seen.val, 1)

  let sess2 = @UiHost.UiHostSession::new(mock.host_ops())
  bundle.install_views_on_host(mock, sess2)
  assert_true(sess2.has_view("acme:session_cam"))
  assert_eq(sessions_seen.val, 2)

  sess1.dispose()
  sess2.dispose()
}

///|
test "PluginBundle::to_mbt_native_facades emits pure-MoonBit CapSession wrappers" {
  let table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "com.acme.native_cap",
    [
      @CapTable.OpSpec::new("ping", args=[("name", Str)], ret=Str, fn(
        _h,
        _args,
      ) {
        Ok(Str("pong"))
      }),
      @CapTable.OpSpec::new("send", args=[("buf", Bytes)], ret=Void, fn(
        _h,
        _args,
      ) {
        Ok(Void)
      }),
    ],
    events=[@CapTable.EventSpec::new("updated", Str)],
  )
  let plugin : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="native-facade-plug",
    caps=[@CapMount.CapMount::new(table, make_host=fn() { () }).def()],
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(bundle.add(plugin) is Ok(_))

  let facades = bundle.to_mbt_native_facades()
  assert_eq(facades.length(), 1)
  assert_eq(facades[0].0, "com.acme.native_cap")
  let src = facades[0].1
  assert_false(src.contains("extern \"js\""))
  assert_true(
    src.contains(
      "pub fn com__acme__native_cap_ping(session : @CapSession.CapSession, name : String) -> Result[String, @HostValue.HostError]",
    ),
  )
  assert_true(
    src.contains("session.dispatch(\"com.acme.native_cap\", \"ping\", __args)"),
  )
  assert_true(
    src.contains(
      "pub fn com__acme__native_cap_send(session : @CapSession.CapSession, buf : Bytes) -> Result[Unit, @HostValue.HostError]",
    ),
  )
}

///|
test "try_prepare_mount delivers PluginBundle KitEnv and views before mount_root_host" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let greeting_plugin : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="greeting-kit",
    views=[
      (
        "acme:banner",
        fn(sess) {
          let host = sess.host_surface(@HostTesting.surface_slot).unwrap()
          @UiHostCore.HostCustomViewSpec::make(create=fn() {
            host.alloc_custom_node("acme:banner")
          })
        },
      ),
    ],
    kit_defs=[
      fn(reg) {
        let spec : @UiKitSpec.ComponentSpec = {
          name: "acme::Greeting",
          js_name: "acme:Greeting",
          meta: @UiKitSpec.ComponentMeta::new(role="region"),
          layer: Core,
          slots: [],
          props: [@UiKitSpec.PropSpec::value("name", ty=Text)],
          events: [],
          actions: [],
        }
        reg.add(
          @UiKitAuthoring.define_bag_component(spec, fn(c) {
            @Ui.ViewBuilder::make("ui:label")
            .prop_str("testid", "acme-greeting")
            .prop_str("text", "hi:" + c.str("name", default="guest"))
            .to_node()
          }),
        )
      },
    ],
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(bundle.add(greeting_plugin) is Ok(_))

  let app_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "PluginKitApp",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      let kit_env = h
        .read_shared(@UiKitAuthoring.kit_env_slot)
        .unwrap()
        .env()
        .unwrap()
      let entry = kit_env.registry.get("acme:Greeting").unwrap()
      @Ui.ViewBuilder::make("ui:vstack").children([
        @Ui.ViewBuilder::make("ui:custom:acme:banner")
        .prop_str("testid", "acme-banner")
        .to_node(),
        @UiKitAuthoring.mount_bag_named(
          h,
          "acme:Greeting",
          entry,
          @UiKitAuthoring.BagProps::new(
            @UiKitSpec.PropBag::of([("name", Str("world"))]),
          ),
        ),
      ])
    },
  )

  let prepared : @UiNativePlugins.PreparedMount[
    @HostTesting.MockNativeHost,
    Unit,
    Unit,
    Unit,
    @Ui.NoEnv,
  ] = @UiNativePlugins.try_prepare_mount(Some(bundle), None, app_comp).unwrap()
  let finalize_res : Ref[Result[Unit, @UiNativePlugins.PluginError]?] = Ref(
    None,
  )
  let root = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    prepared.comp(),
    (),
    setup_session=fn(sess) {
      prepared.install_views(mock, sess)
      finalize_res.val = Some(prepared.finalize_kit_env(sess))
    },
  )
  assert_true(finalize_res.val is Some(Ok(_)))
  root.flush()

  assert_true(mock.node_by_testid("acme-banner") is Some(_))
  let lbl = mock.node_by_testid("acme-greeting").unwrap()
  match mock.prop_of(lbl, "text") {
    Some(Text(s)) => assert_eq(s, "hi:world")
    _ => fail("expected custom kit_defs component text on MockNativeHost")
  }
  root.dispose()

  // Explicit system_components still fail fast under strict=true when missing.
  let sys_bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(
    sys_bundle.add(
      @PluginSpec.FeaturePlugin::new(name="needs-switch", system_components=[
        "Switch",
      ]),
    )
    is Ok(_),
  )
  let bare_sess = @UiHost.UiHostSession::new(mock.host_ops())
  assert_true(
    sys_bundle.build_kit_env(bare_sess, strict=true)
    is Err(KitEnvError(MissingImpl("Switch", System))),
  )
  bare_sess.dispose()
}

///|
test "[F-06] try_prepare_mount returns Err on missing caps or duplicate cap namespace" {
  let table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "com.acme.preflight",
    [],
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="preflight", caps=[
        @CapMount.CapMount::new(table, make_host=fn() { () }).def(),
      ]),
    )
    is Ok(_),
  )
  let app_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "PreflightApp",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_h, _) { @Ui.ViewNode::empty() },
  )

  // Missing CapSession returns Err(CapMountFailed) instead of aborting.
  let missing_res : Result[
    @UiNativePlugins.PreparedMount[
      @HostTesting.MockNativeHost,
      Unit,
      Unit,
      Unit,
      @Ui.NoEnv,
    ],
    @UiNativePlugins.PluginError,
  ] = @UiNativePlugins.try_prepare_mount(Some(bundle), None, app_comp)
  assert_true(missing_res is Err(CapMountFailed("com.acme.preflight", _)))

  // First mount succeeds; duplicate mount with skip_existing=false returns Err.
  let caps = @CapSession.CapSession::memory(mount_defaults=false)
  let ok_res : Result[
    @UiNativePlugins.PreparedMount[
      @HostTesting.MockNativeHost,
      Unit,
      Unit,
      Unit,
      @Ui.NoEnv,
    ],
    @UiNativePlugins.PluginError,
  ] = @UiNativePlugins.try_prepare_mount(
    Some(bundle),
    Some(caps),
    app_comp,
    skip_existing=false,
  )
  assert_true(ok_res is Ok(_))

  let dup_res : Result[
    @UiNativePlugins.PreparedMount[
      @HostTesting.MockNativeHost,
      Unit,
      Unit,
      Unit,
      @Ui.NoEnv,
    ],
    @UiNativePlugins.PluginError,
  ] = @UiNativePlugins.try_prepare_mount(
    Some(bundle),
    Some(caps),
    app_comp,
    skip_existing=false,
  )
  assert_true(dup_res is Err(CapMountFailed("com.acme.preflight", _)))

  // skip_existing=true and prepare_scene_mount both succeed on already-mounted caps.
  let skip_res : Result[
    @UiNativePlugins.PreparedMount[
      @HostTesting.MockNativeHost,
      Unit,
      Unit,
      Unit,
      @Ui.NoEnv,
    ],
    @UiNativePlugins.PluginError,
  ] = @UiNativePlugins.try_prepare_mount(
    Some(bundle),
    Some(caps),
    app_comp,
    skip_existing=true,
  )
  assert_true(skip_res is Ok(_))
  let _scene : @UiNativePlugins.PreparedMount[
    @HostTesting.MockNativeHost,
    Unit,
    Unit,
    Unit,
    @Ui.NoEnv,
  ] = @UiNativePlugins.prepare_scene_mount(Some(bundle), app_comp)
  caps.close()
}

///|
test "[UI-2] PreparedMount::finalize_kit_env sees views registered in user setup_session and install_views is idempotent" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let view_installs = Ref(0)
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(
        name="needs-switch-from-user-setup",
        views=[
          (
            "acme:badge",
            fn(sess) {
              view_installs.val += 1
              let host = sess.host_surface(@HostTesting.surface_slot).unwrap()
              @UiHostCore.HostCustomViewSpec::make(create=fn() {
                host.alloc_custom_node("acme:badge")
              })
            },
          ),
        ],
        system_components=["Switch"],
      ),
    )
    is Ok(_),
  )

  let captured_binding : Ref[@UiKitAuthoring.Realization?] = Ref(None)
  let app_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "Ui2OrderApp",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      let env = h
        .read_shared(@UiKitAuthoring.kit_env_slot)
        .unwrap()
        .env()
        .unwrap()
      captured_binding.val = Some(env.binding_of("Switch"))
      @Ui.ViewBuilder::make("ui:custom:acme:badge")
      .prop_str("testid", "ui2-badge")
      .to_node()
    },
  )

  let prepared : @UiNativePlugins.PreparedMount[
    @HostTesting.MockNativeHost,
    Unit,
    Unit,
    Unit,
    @Ui.NoEnv,
  ] = @UiNativePlugins.try_prepare_mount(Some(bundle), None, app_comp).unwrap()

  let finalize_res : Ref[Result[Unit, @UiNativePlugins.PluginError]?] = Ref(
    None,
  )
  let root = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    prepared.comp(),
    (),
    setup_session=fn(sess) {
      prepared.install_views(mock, sess)
      // Calling install_views twice is a no-op (idempotent).
      prepared.install_views(mock, sess)
      // Simulated user setup_session registers "switch" AFTER install_views.
      sess.define_view(
        "switch",
        @UiHostCore.HostCustomViewSpec::make(create=fn() {
          mock.alloc_custom_node("switch")
        }),
      )
      finalize_res.val = Some(prepared.finalize_kit_env(sess))
    },
  )
  assert_true(finalize_res.val is Some(Ok(_)))
  root.flush()
  assert_eq(view_installs.val, 1)
  assert_true(mock.node_by_testid("ui2-badge") is Some(_))
  assert_eq(captured_binding.val, Some(@UiKitAuthoring.Realization::System))
  root.dispose()
}

///|
test "[UI-1] PreparedMount::set_dark_mode and set_window_active update KitEnv signals and palette reactively" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  let captured_env : Ref[@UiKitAuthoring.KitEnv?] = Ref(None)
  let app_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "Ui1ReactiveApp",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      let env = h
        .read_shared(@UiKitAuthoring.kit_env_slot)
        .unwrap()
        .env()
        .unwrap()
      captured_env.val = Some(env)
      @Ui.ViewBuilder::make("ui:label")
      .prop_str("testid", "ui1-status")
      .dyn_attr("ui_prop:text", fn() {
        let _pal = env.palette()
        let mode_label = if env.dark.get() { "dark" } else { "light" }
        let active_label = if env.window_active.get() {
          "active"
        } else {
          "inactive"
        }
        "\{mode_label}:\{active_label}"
      })
      .to_node()
    },
  )

  let prepared : @UiNativePlugins.PreparedMount[
    @HostTesting.MockNativeHost,
    Unit,
    Unit,
    Unit,
    @Ui.NoEnv,
  ] = @UiNativePlugins.try_prepare_mount(Some(bundle), None, app_comp).unwrap()
  let finalize_res : Ref[Result[Unit, @UiNativePlugins.PluginError]?] = Ref(
    None,
  )
  let root = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    prepared.comp(),
    (),
    setup_session=fn(sess) {
      prepared.install_views(mock, sess)
      finalize_res.val = Some(
        prepared.finalize_kit_env(sess, dark=false, window_active=true),
      )
    },
  )
  assert_true(finalize_res.val is Some(Ok(_)))
  root.flush()

  let env = captured_env.val.unwrap()
  assert_false(env.dark.peek())
  assert_true(env.window_active.peek())
  let light_pal = env.skin.peek().palette_for(false)
  let dark_pal = env.skin.peek().palette_for(true)
  assert_true(light_pal != dark_pal)
  assert_eq(env.palette(), light_pal)

  prepared.set_dark_mode(true)
  prepared.set_window_active(false)
  root.flush()

  assert_true(env.dark.peek())
  assert_false(env.window_active.peek())
  assert_eq(env.palette(), dark_pal)
  let lbl = mock.node_by_testid("ui1-status").unwrap()
  match mock.prop_of(lbl, "text") {
    Some(Text(s)) => assert_eq(s, "dark:inactive")
    _ => fail("expected reactive ui1-status label text")
  }
  root.dispose()
}

///|
test "[NEW-4] PreparedMount::bind_device_hub propagates HostDeviceHub changes and unsubscribes on dispose" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let hub = @UiHostCore.HostDeviceHub::new()
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  let captured_env : Ref[@UiKitAuthoring.KitEnv?] = Ref(None)
  let app_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "New4DeviceHubApp",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      let env = h
        .read_shared(@UiKitAuthoring.kit_env_slot)
        .unwrap()
        .env()
        .unwrap()
      captured_env.val = Some(env)
      @Ui.ViewBuilder::make("ui:label")
      .prop_str("testid", "new4-status")
      .dyn_attr("ui_prop:text", fn() {
        let _pal = env.palette()
        let mode_label = if env.dark.get() { "dark" } else { "light" }
        let active_label = if env.window_active.get() {
          "active"
        } else {
          "inactive"
        }
        "\{mode_label}:\{active_label}"
      })
      .to_node()
    },
  )

  let prepared : @UiNativePlugins.PreparedMount[
    @HostTesting.MockNativeHost,
    Unit,
    Unit,
    Unit,
    @Ui.NoEnv,
  ] = @UiNativePlugins.try_prepare_mount(Some(bundle), None, app_comp).unwrap()
  let root = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    prepared.comp(),
    (),
    device=hub,
    setup_session=fn(sess) {
      prepared.install_views(mock, sess)
      match prepared.finalize_kit_env(sess, dark=false, window_active=true) {
        Ok(_) => ()
        Err(err) => abort("finalize_kit_env failed: \{err}")
      }
    },
  )
  prepared.bind_device_hub(root.session())
  root.flush()

  let env = captured_env.val.unwrap()
  let light_pal = env.skin.peek().palette_for(false)
  let dark_pal = env.skin.peek().palette_for(true)
  assert_false(env.dark.peek())
  assert_true(env.window_active.peek())
  assert_eq(env.palette(), light_pal)

  hub.set_color_scheme(@UiHostCore.ColorScheme::Dark)
  hub.set_window_active(false)
  root.flush()

  assert_true(env.dark.peek())
  assert_false(env.window_active.peek())
  assert_eq(env.palette(), dark_pal)
  let lbl = mock.node_by_testid("new4-status").unwrap()
  match mock.prop_of(lbl, "text") {
    Some(Text(s)) => assert_eq(s, "dark:inactive")
    _ => fail("expected reactive new4-status label text")
  }

  root.dispose()
  hub.set_color_scheme(@UiHostCore.ColorScheme::Light)
  hub.set_window_active(true)
  assert_true(env.dark.peek())
  assert_false(env.window_active.peek())
  assert_eq(env.palette(), dark_pal)
}

///|
test "[UI-3] PluginBundle::add rejects cross-plugin case collisions on capability namespaces" {
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="cap-upper", caps=[
        @CapMount.CapMount::new(@CapTable.CapTable::new("com.acme.Foo", []), make_host=fn() {
          ()
        }).def(),
      ]),
    )
    is Ok(_),
  )
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="cap-lower", caps=[
        @CapMount.CapMount::new(@CapTable.CapTable::new("com.acme.foo", []), make_host=fn() {
          ()
        }).def(),
      ]),
    )
    is Err(
      DuplicateMbtFacadePrefix("com.acme.foo", "com.acme.Foo", "com__acme__foo"),
    ),
  )
  // Also catches upper/mixed-case single-segment collisions.
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="cap-mixed", caps=[
        @CapMount.CapMount::new(@CapTable.CapTable::new("com.acme.FOO", []), make_host=fn() {
          ()
        }).def(),
      ]),
    )
    is Err(
      DuplicateMbtFacadePrefix("com.acme.FOO", "com.acme.Foo", "com__acme__foo"),
    ),
  )
}

///|
test "PluginBundle::add rejects camelCase vs snake_case mbt_ns_prefix collisions" {
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="cap-camel", caps=[
        @CapMount.CapMount::new(
          @CapTable.CapTable::new("com.acme.fooBar", []),
          make_host=fn() { () },
        ).def(),
      ]),
    )
    is Ok(_),
  )
  assert_true(
    bundle.add(
      @PluginSpec.FeaturePlugin::new(name="cap-snake", caps=[
        @CapMount.CapMount::new(
          @CapTable.CapTable::new("com.acme.foo_bar", []),
          make_host=fn() { () },
        ).def(),
      ]),
    )
    is Err(
      DuplicateMbtFacadePrefix(
        "com.acme.foo_bar",
        "com.acme.fooBar",
        "com__acme__foo_bar",
      ),
    ),
  )
  // Also rejects intra-plugin camelCase vs snake_case prefix collision.
  let single : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(
    single.add(
      @PluginSpec.FeaturePlugin::new(name="cap-both", caps=[
        @CapMount.CapMount::new(
          @CapTable.CapTable::new("com.acme.fooBar", []),
          make_host=fn() { () },
        ).def(),
        @CapMount.CapMount::new(
          @CapTable.CapTable::new("com.acme.foo_bar", []),
          make_host=fn() { () },
        ).def(),
      ]),
    )
    is Err(
      DuplicateMbtFacadePrefix(
        "com.acme.foo_bar",
        "com.acme.fooBar",
        "com__acme__foo_bar",
      ),
    ),
  )
}

///|
test "community PluginSpec FeaturePlugin with ComponentDef + ui:custom:canvas resize_enabled + CapMount mounts across Route 0, Mode 1/2, and Mode 3" {
  // Construct the exact zero-host PluginSpec.FeaturePlugin pattern used by external plugins.
  let ops : Array[@CapTable.OpSpec[Ref[Double]]] = [
    @CapTable.OpSpec::new("read_level", args=[], ret=Num, fn(level_ref, _a) {
      Ok(Number(level_ref.val))
    }),
  ]
  let cap_def = @CapMount.CapMount::new(
    @CapTable.CapTable::new("acme.spark", ops),
    make_host=fn() { Ref(0.75) },
  ).def()
  let resize_log : Array[String] = []
  let gauge_spec : @UiKitSpec.ComponentSpec = {
    name: "acme::SparkGauge",
    js_name: "acme:SparkGauge",
    meta: @UiKitSpec.ComponentMeta::new(role="meter"),
    layer: Core,
    slots: [],
    props: [@UiKitSpec.PropSpec::value("level", ty=Float)],
    events: [],
    actions: [],
  }
  let view_def = @UiKitAuthoring.define_bag_component(gauge_spec, fn(c) {
    let b = @UiCanvas.DrawBatchBuilder::new()
    b.fill_rect(0.0, 0.0, 120.0, 20.0, 0.1, 0.5, 0.9, a=1.0)
    @Ui.ViewBuilder::make("ui:custom:canvas")
    .prop_str("testid", "spark-gauge-canvas")
    .prop_num("width", 120.0)
    .prop_num("height", 20.0)
    .prop_bool("resize_enabled", true)
    .prop_bytes("batch", b.to_bytes())
    .on_ex("resize", fn(ev) {
      resize_log.push(ev.value())
      None
    })
    .prop_str("label", "lvl=" + c.num("level", default=0.5).to_string())
    .to_node()
  })
  let canvas_emit : Ref[((@UiHostCore.HostEvent) -> Unit)?] = Ref(None)
  let resize_enabled_seen = Ref(false)
  let plugin : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="acme-spark-smoke",
    caps=[cap_def],
    views=[
      (
        "canvas",
        fn(ctx) {
          let host = ctx.host_surface(@HostTesting.surface_slot).unwrap()
          @UiHostCore.HostCustomViewSpec::make(
            create=fn() { host.alloc_custom_node("canvas") },
            attach=fn(_id, emit) { canvas_emit.val = Some(emit) },
            set_prop=fn(_id, prop) {
              if prop
                is @UiHostCore.HostProp::CustomProp(
                  "resize_enabled",
                  Bool(true),
                ) {
                resize_enabled_seen.val = true
              }
            },
          )
        },
      ),
    ],
    allow_system_view_override=true,
    kit_defs=[fn(reg) { reg.add(view_def) }],
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(bundle.add(plugin) is Ok(_))

  // Mode 3 & Route 0: CapSession + MockNativeHost + KitEnv mount + multi-arg Custom("resize", ...)
  let caps = @CapSession.CapSession::memory(mount_defaults=false)
  defer caps.close()
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=360.0,
    viewport_h=240.0,
  )
  let app : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "SparkSmokeHost",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      let env = h
        .read_shared(@UiKitAuthoring.kit_env_slot)
        .unwrap()
        .env()
        .unwrap()
      let entry = env.registry.get("acme:SparkGauge").unwrap()
      @UiKitAuthoring.mount_bag_named(
        h,
        "acme:SparkGauge",
        entry,
        @UiKitAuthoring.BagProps::new(
          @UiKitSpec.PropBag::of([("level", Num(0.8))]),
        ),
      )
    },
  )
  let prepared : @UiNativePlugins.PreparedMount[
    @HostTesting.MockNativeHost,
    Unit,
    Unit,
    Unit,
    @Ui.NoEnv,
  ] = @UiNativePlugins.try_prepare_mount(Some(bundle), Some(caps), app).unwrap()
  let sess_ref : Ref[@UiHost.UiHostSession[Int32]?] = Ref(None)
  let finalize_res : Ref[Result[Unit, @UiNativePlugins.PluginError]?] = Ref(
    None,
  )
  let root = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    prepared.comp(),
    (),
    setup_session=fn(sess) {
      prepared.install_views(mock, sess)
      finalize_res.val = Some(prepared.finalize_kit_env(sess))
      sess_ref.val = Some(sess)
    },
  )
  assert_true(finalize_res.val is Some(Ok(_)))
  root.flush()
  assert_true(caps.dispatch("acme.spark", "read_level", []) is Ok(Number(_)))
  let _ = mock.node_by_testid("spark-gauge-canvas").unwrap()
  assert_true(resize_enabled_seen.val)
  canvas_emit.val.unwrap()(
    @UiHostCore.HostEvent::Custom("resize", [Num(320.0), Num(180.0)]),
  )
  assert_eq(resize_log, ["320,180"])

  // Mode 1/2: GuestKitOptions mounts the same ComponentDef from bundle
  let guest_ui = @HostGuestUi.HostGuestUi::new(sess_ref.val.unwrap())
  let guest_opts = bundle
    .guest_kit_options(sess_ref.val.unwrap(), strict=false)
    .unwrap()
  match @UiKitGuest.try_install_with_options(guest_ui, guest_opts) {
    Ok(host_comp) => {
      let comp_id = @ui_core_guest.ComponentHost::create(
        host_comp, "acme:SparkGauge",
      ).unwrap()
      assert_true(
        @ui_core_guest.ComponentHost::is_component(host_comp, comp_id),
      )
    }
    Err(_) => fail("expected Mode 1/2 GuestKitOptions component host")
  }
  root.dispose()
}

///|
test "PluginBundle symmetrical codegen emits TS/JSX, effect/ui, skill md, host-caps.d.ts and mounts GuestUi" {
  let badge_spec : @UiKitSpec.ComponentSpec = {
    name: "demo::Badge",
    js_name: "demo:Badge",
    meta: @UiKitSpec.ComponentMeta::new(role="status"),
    layer: Core,
    slots: [],
    props: [@UiKitSpec.PropSpec::value("text", ty=Text)],
    events: [],
    actions: [],
  }
  let badge_def = @UiKitAuthoring.define_bag_component(badge_spec, fn(c) {
    @Ui.ViewBuilder::make("ui:label")
    .prop_str("testid", "demo-badge-label")
    .prop_str("text", c.str("text", default="ready"))
    .to_node()
  })
  let cap_table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "demo.badge",
    [
      @CapTable.OpSpec::new("ping", args=[], ret=Str, fn(_, _) {
        Ok(@HostValue.HostRet::Str("pong"))
      }),
    ],
  )
  let plugin : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="demo-badge",
    version="0.1.0",
    caps=[@CapMount.CapMount::new(cap_table, make_host=fn() { () }).def()],
    kit_defs=[fn(reg) { reg.add(badge_def) }],
  )
  let bundle : @UiNativePlugins.PluginBundle[Int32] = @UiNativePlugins.PluginBundle::new()
  assert_true(bundle.add(plugin) is Ok(_))

  let specs = bundle.component_specs()
  assert_eq(specs.length(), 1)
  assert_eq(specs[0].js_name, "demo:Badge")

  let jsx = bundle.to_ts_jsx_ui(
    jsx_import_from="verx/jsx/ui-host",
    tree_import_from="verx/jsx/ui-tree",
  )
  assert_true(jsx.contains("from \"verx/jsx/ui-host\""))
  assert_true(
    jsx.contains("export function DemoBadge(props: DemoBadgeProps): UiNode"),
  )
  assert_true(jsx.contains("createElement(\"demo:Badge\")"))

  let eff = bundle.to_ts_effect_ui()
  assert_true(eff.contains("export const name = \"demo-badge\";"))
  assert_true(eff.contains("DemoBadge: \"demo:Badge\""))

  let md = bundle.to_agent_skill_md(title="`demo-badge` Skill")
  assert_true(md.contains("# `demo-badge` Skill"))
  assert_true(md.contains("## `demo:Badge` (`demo::Badge`)"))

  let dts = bundle.to_host_caps_dts()
  assert_true(dts.contains("export declare namespace demo__badge {"))
  assert_true(dts.contains("function ping(): string;"))

  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=120.0,
  )
  let sess = @UiHost.UiHostSession::new(mock.host_ops())
  let guest_ui = @HostGuestUi.HostGuestUi::new(sess)
  let guest_opts = bundle.guest_kit_options(sess, strict=false).unwrap()
  let host_comp = @UiKitGuest.try_install_with_options(guest_ui, guest_opts).unwrap()
  let g : &@ui_core_guest.GuestUi = guest_ui
  let comp_id = g.create("demo:Badge").unwrap()
  g.set_prop(comp_id, "text", Str("live")).unwrap()
  g.insert_before(g.root(), comp_id, None).unwrap()
  g.flush()
  let lbl = mock.node_by_testid("demo-badge-label").unwrap()
  match mock.prop_of(lbl, "text") {
    Some(Text(s)) => assert_eq(s, "live")
    _ => fail("expected live badge text on MockNativeHost")
  }
  host_comp.dispose()
}
