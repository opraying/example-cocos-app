///|
test "UiHostSession extensible plugin protocol: define_view, attach emit, Bytes prop, unset_prop, run_op, flush/dispose hooks" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let ops = mock.host_ops()
  let session = @UiHost.UiHostSession::new(ops)

  let log : Array[String] = []
  let attached_emit : Ref[((@UiHostCore.HostEvent) -> Unit)?] = Ref(None)
  let disposed_flag = Ref(false)

  session.define_view(
    "probe",
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { (ops.create_node)(Custom("probe")) },
      attach=fn(node, emit) {
        attached_emit.val = Some(emit)
        emit(Custom("attached", [Num(node.to_double())]))
      },
      set_prop=fn(node, prop) {
        match prop {
          CustomProp(k, Bytes(bs)) =>
            log.push("set:\{node}:\{k}:bytes(\{bs.length()})")
          CustomProp(k, v) => log.push("set:\{node}:\{k}=\{v}")
          _ => ()
        }
      },
      unset_prop=fn(node, key) { log.push("unset:\{node}:\{key}") },
      measure_leaf=fn(_node, _w, _h) { (80.0, 24.0) },
      run_command=fn(node, cmd, arg) {
        match (cmd, arg) {
          ("echo_bytes", Bytes(bs)) => Ok(Bytes(bs))
          _ => {
            log.push("cmd:\{node}:\{cmd}=\{arg}")
            Ok(Str("node-ok"))
          }
        }
      },
    ),
  )

  session.register_op("ping", fn(_tid, arg) { Ok(Str("pong:\{arg}")) })
  session.register_op_namespace("ext:", fn(name, tid, arg) {
    let tid_s = match tid {
      Some(id) => id.to_string()
      None => "none"
    }
    Ok(Str("\{name}@\{tid_s}:\{arg}"))
  })

  let flushes = Ref(0)
  let unsub_flush = session.add_after_flush_hook(fn() { flushes.val += 1 })
  session.add_dispose_hook(fn() { disposed_flag.val = true })

  let events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    events.push("\{id}:\{ev}")
  })

  let root = session.create_node(VStack)
  let probe = session.create_node(Custom("probe"))
  session.insert_before(root, probe)
  let payload = Bytes::from_array([b'\x01', b'\x02', b'\x03'])
  session.set_raw_prop(probe, "batch", Bytes(payload))
  session.remove_prop(probe, "batch")
  session.flush()
  assert_eq(flushes.val, 1)

  // Unsubscribe flush hook and verify second flush doesn't increment
  unsub_flush()
  session.flush()
  assert_eq(flushes.val, 1)

  // Node-scoped binary command via run_op
  assert_eq(
    session.run_op("echo_bytes", target_id=probe, arg=Bytes(payload)),
    Ok(Bytes(payload)),
  )
  assert_eq(
    session.run_op("seek", target_id=probe, arg=Num(12.5)),
    Ok(Str("node-ok")),
  )
  // Session op & namespace op
  assert_eq(session.run_op("ping", arg=Bool(true)), Ok(Str("pong:Bool(true)")))
  assert_eq(
    session.run_op("ext:load", target_id=root, arg=Str("demo")),
    Ok(Str("ext:load@\{root}:Str(demo)")),
  )
  // Backwards-compatible run_host_effect routes through node run_command / op_handlers too
  assert_eq(session.run_host_effect("ping", "v1"), "pong:Str(v1)")

  // Plugin pushes custom event back through attach emitter
  match attached_emit.val {
    Some(emit) => emit(Custom("frame_ready", [Str("done"), Num(2.0)]))
    None => fail("missing attach emitter")
  }

  assert_true(events.length() >= 2)
  assert_true(events[0].contains("Custom(attached"))
  assert_true(events[events.length() - 1].contains("Custom(frame_ready"))
  assert_true(log.any(fn(s) { s.contains("bytes(3)") }))
  assert_true(log.any(fn(s) { s.contains(":batch") && s.has_prefix("unset:") }))
  assert_true(log.any(fn(s) { s.contains(":seek=Num(12.5)") }))

  session.dispose()
  assert_true(disposed_flag.val)
}

///|
test "UiHostSession plugin/op introspection and idempotent namespace replacement" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let ops = mock.host_ops()
  let session = @UiHost.UiHostSession::new(ops)

  assert_false(session.has_view("alpha"))
  assert_false(session.has_op("demo:run"))

  session.define_view(
    "beta",
    @UiHostCore.HostCustomViewSpec::make(create=fn() {
      (ops.create_node)(Custom("beta"))
    }),
  )
  session.define_view(
    "alpha",
    @UiHostCore.HostCustomViewSpec::make(create=fn() {
      (ops.create_node)(Custom("alpha"))
    }),
  )
  assert_true(session.has_view("alpha"))
  assert_true(session.has_view("beta"))
  assert_eq(session.registered_views(), ["alpha", "beta"])

  session.register_op("zeta", fn(_tid, _arg) { Ok(Str("z")) })
  session.register_op_namespace("demo:", fn(_name, _tid, _arg) { Ok(Str("v1")) })
  assert_eq(session.run_op("demo:ping"), Ok(Str("v1")))

  // Replacing existing prefix replaces handler in-place instead of duplicating
  session.register_op_namespace("demo:", fn(name, _tid, _arg) {
    Ok(Str("v2:\{name}"))
  })
  assert_eq(session.run_op("demo:ping"), Ok(Str("v2:demo:ping")))
  assert_true(session.has_op("zeta"))
  assert_true(session.has_op("demo:anything"))
  assert_false(session.has_op("unknown:op"))
  assert_eq(session.registered_ops(), ["demo:", "zeta"])

  session.dispose()
}

///|
test "UiHostSession emits one diagnostic per unknown custom view name and exposes device_hub" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let ops = mock.host_ops()
  let hub = @UiHostCore.HostDeviceHub::new()
  let session = @UiHost.UiHostSession::new(ops, device=hub)
  assert_true(session.device_hub() is Some(h) && physical_equal(h, hub))
  assert_true(@UiHost.UiHostSession::new(ops).device_hub() is None)

  let diags : Array[String] = []
  session.set_diagnostic_handler(Some(fn(msg) { diags.push(msg) }))
  session.define_view(
    "known",
    @UiHostCore.HostCustomViewSpec::make(create=fn() {
      (ops.create_node)(Custom("known"))
    }),
  )
  let root = session.create_node(VStack)
  for name in ["mystery_a", "known", "mystery_a", "date_picker", "mystery_b"] {
    session.insert_before(root, session.create_node(Custom(name)))
  }
  session.flush()
  assert_eq(diags, [
    "[ui-host] unknown custom view \"ui:custom:mystery_a\": no define_view registered on this session; rendering an empty host view",
    "[ui-host] unknown custom view \"ui:custom:mystery_b\": no define_view registered on this session; rendering an empty host view",
  ])
  session.dispose()
}

///|
fn[H : @UiHostCore.NativeViewHost] query_host_custom_views(
  host : H,
) -> (Bool, Array[String]) {
  (host.has_custom_view("dual_probe"), host.custom_view_names())
}

///|
test "NativeViewHost trait and UiHost::define_native_component keep host and session synced" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  assert_false(mock.has_custom_view("dual_probe"))
  let spec = @UiHostCore.HostCustomViewSpec::make(create=fn() {
    mock.alloc_custom_node("dual_probe")
  })
  @UiHost.define_native_component(mock, Some(session), "dual_probe", spec)
  let (has_probe, names) = query_host_custom_views(mock)
  assert_true(has_probe)
  assert_eq(names, ["dual_probe"])
  assert_true(session.has_native_view("dual_probe"))
  session.dispose()
}

///|
test "UiHostSession::is_controlled_prop honors controlled_props and define_view clears fallback_views" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  // Touch "date_picker" system fallback and unknown "late_ctrl" first.
  let dp = session.create_node(Custom("date_picker"))
  let late = session.create_node(Custom("late_ctrl"))
  let root = session.create_node(VStack)
  session.insert_before(root, dp)
  session.insert_before(root, late)
  session.flush()
  assert_true(session.is_fallback_view("date_picker"))

  // Register native implementations -> clears fallback_views entry cleanly.
  session.define_view(
    "date_picker",
    @UiHostCore.HostCustomViewSpec::make(create=fn() {
      mock.alloc_custom_node("date_picker")
    }),
  )
  assert_false(session.is_fallback_view("date_picker"))
  assert_true(session.has_native_view("date_picker"))

  // Register a custom controlled widget with multiple controlled props.
  session.define_view(
    "multi_ctrl",
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { mock.alloc_custom_node("multi_ctrl") },
      controlled_props=["checked", "value"],
    ),
  )
  assert_true(session.is_controlled_prop(Custom("multi_ctrl"), "checked"))
  assert_true(
    session.is_controlled_prop(Custom("multi_ctrl"), "custom:checked"),
  )
  assert_true(session.is_controlled_prop(Custom("multi_ctrl"), "value"))
  assert_false(session.is_controlled_prop(Custom("multi_ctrl"), "text"))

  let node = session.create_node(Custom("multi_ctrl"))
  session.insert_before(session.root_id(), node)
  session.set_prop(node, CustomProp("checked", Bool(true)))
  session.set_prop(node, CustomProp("value", Str("a")))
  session.flush()
  // Removing one controlled prop keeps has_controlled_prop active because "value" remains.
  session.remove_prop(node, "custom:checked")
  assert_true(session.is_controlled_prop(Custom("multi_ctrl"), "value"))
  assert_eq(session.controlled_props_for(Custom("multi_ctrl")), [
    "checked", "value",
  ])
  assert_eq(session.controlled_props_for(Button), [])

  // Custom view with unset_prop must receive unset_prop (not default_reset_prop Checked(false))
  // when removing a built-in controlled key like "checked", and removing "value" clears last_edit_val.
  let unset_log : Array[String] = []
  session.define_view(
    "switch_unset",
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { mock.alloc_custom_node("switch_unset") },
      controlled_props=["checked", "value"],
      set_prop=fn(_, p) {
        match p {
          Checked(b) => unset_log.push("set:checked:\{b}")
          CustomProp(k, Bool(b)) => unset_log.push("set:\{k}:\{b}")
          _ => ()
        }
      },
      unset_prop=fn(_, key) { unset_log.push("unset:\{key}") },
    ),
  )
  let sw = session.create_node(Custom("switch_unset"))
  session.insert_before(session.root_id(), sw)
  session.set_prop(sw, Checked(true))
  session.set_prop(sw, Value("hello"))
  session.flush()
  assert_eq(session.get_node(sw).unwrap().last_edit_val, Some("hello"))
  session.remove_prop(sw, "checked")
  session.remove_prop(sw, "value")
  assert_eq(session.get_node(sw).unwrap().last_edit_val, None)
  assert_true(unset_log.contains("unset:checked"))
  assert_false(unset_log.contains("set:checked:false"))

  // Custom view WITHOUT unset_prop resets default_reset_prop(raw_key) even when key has "custom:" prefix.
  let plain_set_log : Array[String] = []
  session.define_view(
    "plain_custom",
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { mock.alloc_custom_node("plain_custom") },
      set_prop=fn(_, p) {
        match p {
          Checked(b) => plain_set_log.push("checked:\{b}")
          _ => ()
        }
      },
    ),
  )
  let pc = session.create_node(Custom("plain_custom"))
  session.insert_before(session.root_id(), pc)
  session.set_prop(pc, CustomProp("checked", Bool(true)))
  session.flush()
  session.remove_prop(pc, "custom:checked")
  assert_true(plain_set_log.contains("checked:false"))
  session.dispose()
}

///|
test "destroy_host_node detaches externally-owned projected children safely without destroying them" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let outlet_id = session.create_node(VStack)
  let ext_child_id = session.create_node(Label)
  let container_id = session.create_node(VStack)
  session.insert_before(session.root_id(), outlet_id)
  session.insert_before(outlet_id, ext_child_id)
  session.flush()
  let outlet_live = session.get_node(outlet_id).unwrap()
  session.detach_node(outlet_id)
  session.destroy_host_node(outlet_live)

  assert_true(session.get_node(outlet_id) is None)
  assert_eq(session.parent_of(ext_child_id), None)
  assert_true(session.get_node(ext_child_id) is Some(_))
  session.insert_before(container_id, ext_child_id)
  assert_eq(session.parent_of(ext_child_id), Some(container_id))
  session.dispose()
}

///|
test "portal_boundary survives presence-exit retire, ancestor destroy_node, and Hidden -> Visible rematerialization" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let deferred_finalize : Array[() -> Unit] = []
  mock.set_motion_ops(
    Some(
      @HostDriverCore.HostMotionOps::make(
        animate_frame=fn(_, _, _, _) { () },
        animate_visuals=fn(_, _, _, _, _) { () },
        presentation_frame=fn(node) { mock.frame_of(node) },
        retire_node=fn(_node, _fx, _tr, done) {
          deferred_finalize.push(done)
          true
        },
      ),
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let ancestor_id = session.create_node(VStack)
  session.set_prop(ancestor_id, CustomProp("__presence_exit", Str("fade")))
  let outlet_id = session.create_node(VStack)
  let sh_id = session.create_node(VStack)
  let guest_leaf = session.create_node(Label)
  session.set_prop(guest_leaf, Text("HUD"))
  session.set_portal_boundary(sh_id, true)

  session.insert_before(session.root_id(), ancestor_id)
  session.insert_before(ancestor_id, outlet_id)
  session.insert_before(outlet_id, sh_id)
  session.insert_before(sh_id, guest_leaf)
  session.flush()

  // Ancestor retires with presence_exit animation: portal_boundary sh_id + guest_leaf stay live!
  session.destroy_node(ancestor_id)
  assert_eq(deferred_finalize.length(), 1)
  deferred_finalize[0]()
  assert_true(session.get_node(ancestor_id) is None)
  assert_true(session.get_node(outlet_id) is None)
  assert_true(session.get_node(sh_id) is Some(_))
  assert_true(session.get_node(guest_leaf) is Some(_))
  assert_eq(session.parent_of(sh_id), None)
  assert_eq(session.parent_of(guest_leaf), Some(sh_id))

  // Mount sh_id under a fresh non-animated ancestor, then destroy_node(ancestor) -> still safe!
  let anc2 = session.create_node(VStack)
  let out2 = session.create_node(VStack)
  session.insert_before(session.root_id(), anc2)
  session.insert_before(anc2, out2)
  session.insert_before(out2, sh_id)
  session.flush()
  session.destroy_node(anc2)
  assert_true(session.get_node(sh_id) is Some(_))
  assert_true(session.get_node(guest_leaf) is Some(_))
  assert_eq(session.parent_of(sh_id), None)

  // DisplayMode::Hidden -> Visible while sh_id is detached, then re-attach sh_id: OS views rematerialize!
  session.set_display_mode(Hidden)
  assert_eq(mock.live_node_count(), 0)
  session.set_display_mode(Visible)
  let re_out = session.create_node(VStack)
  session.insert_before(session.root_id(), re_out)
  session.insert_before(re_out, sh_id)
  let re_out_os = session.get_node(re_out).unwrap().node
  let sh_os = session.get_node(sh_id).unwrap().node
  let leaf_os = session.get_node(guest_leaf).unwrap().node
  assert_eq(mock.kind_of(sh_os), Some(VStack))
  assert_eq(mock.kind_of(leaf_os), Some(Label))
  assert_true(mock.children_of(re_out_os).contains(sh_os))
  assert_true(mock.children_of(sh_os).contains(leaf_os))
  session.dispose()
}

///|
test "add_before_flush_hook runs before style/layout/commit and unsubscribe is idempotent" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let box_id = session.create_node(VStack)
  let lbl_id = session.create_node(Label)
  session.set_prop(lbl_id, Text("initial"))
  session.insert_before(session.root_id(), box_id)
  session.insert_before(box_id, lbl_id)

  let events : Array[String] = []
  let before_runs = Ref(0)
  let unsub_before = session.add_before_flush_hook(fn() {
    before_runs.val += 1
    events.push("before")
    if before_runs.val == 1 {
      session.set_class(box_id, "p-4")
      session.set_prop(lbl_id, Text("updated-in-before-flush"))
    }
  })
  let unsub_after = session.add_after_flush_hook(fn() { events.push("after") })

  session.flush()
  assert_eq(events, ["before", "after"])
  let lbl_os = session.get_node(lbl_id).unwrap().node
  assert_eq(mock.text_of(lbl_os), "updated-in-before-flush")
  let lbl_frame = session.frame_of_id(lbl_id).unwrap()
  assert_eq(lbl_frame.x, 16.0)
  assert_eq(lbl_frame.y, 16.0)

  unsub_before()
  unsub_before()
  unsub_after()
  unsub_after()
  events.clear()
  session.flush()
  assert_eq(events, [])
  session.dispose()
}
