///|
test "one HostCustomViewSpec + register_op_namespace works identically in native mode and via HostGuestUi" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=200.0,
  )
  let ops = mock.host_ops()
  let session = @UiHost.UiHostSession::new(ops)

  let log : Array[String] = []
  let attached_emit : Ref[((@UiHostCore.HostEvent) -> Unit)?] = Ref(None)

  session.define_view(
    "probe",
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { (ops.create_node)(Custom("probe")) },
      attach=fn(_node, emit) { attached_emit.val = Some(emit) },
      set_prop=fn(node, prop) {
        match prop {
          CustomProp(k, Bytes(bs)) =>
            log.push("set:\{node}:\{k}:bytes(\{bs.length()})")
          CustomProp(k, v) => log.push("set:\{node}:\{k}=\{v}")
          _ => ()
        }
      },
      unset_prop=fn(node, key) { log.push("unset:\{node}:\{key}") },
      run_command=fn(_node, cmd, arg) {
        match (cmd, arg) {
          ("echo_bytes", Bytes(bs)) => Ok(Bytes(bs))
          _ => Ok(Str("node:\{cmd}:\{arg}"))
        }
      },
    ),
  )
  session.register_op_namespace("probe:", fn(name, _tid, arg) {
    Ok(Str("ns:\{name}:\{arg}"))
  })

  // 1) Pure native mode
  let native_id = session.create_node(Custom("probe"))
  let payload = Bytes::from_array([b'\x0A', b'\x0B', b'\x0C', b'\x0D'])
  session.set_raw_prop(native_id, "batch", Bytes(payload))
  assert_eq(
    session.run_op("echo_bytes", target_id=native_id, arg=Bytes(payload)),
    Ok(Bytes(payload)),
  )
  assert_eq(
    session.run_op("probe:ping", arg=Num(7.0)),
    Ok(Str("ns:probe:ping:Num(7)")),
  )

  // 2) Engine GuestUi mode over the exact same UiHostSession plugin
  let ui = @HostGuestUi.HostGuestUi::new(session)
  let guest_id = @ui_core_guest.GuestUi::create(ui, "ui:custom:probe").unwrap()
  @ui_core_guest.GuestUi::listen(ui, guest_id, true).unwrap()
  @ui_core_guest.GuestUi::set_prop(ui, guest_id, "batch", Bytes(payload)).unwrap()
  @ui_core_guest.GuestUi::unset_prop(ui, guest_id, "batch").unwrap()

  assert_eq(
    @ui_core_guest.GuestUi::run_op(
      ui,
      "echo_bytes",
      Some(guest_id),
      Bytes(payload),
    ),
    Ok(@HostValue.HostRet::Bytes(payload)),
  )
  assert_eq(
    @ui_core_guest.GuestUi::run_op(ui, "probe:guest", None, Str("hi")),
    Ok(@HostValue.HostRet::Str("ns:probe:guest:Str(hi)")),
  )

  match attached_emit.val {
    Some(emit) => emit(Custom("ready", [Str("ok"), Num(42.0)]))
    None => fail("missing attach emitter")
  }
  let evs = @ui_core_guest.GuestUi::drain_events(ui)
  assert_true(
    evs.any(fn(e) {
      e.node == guest_id &&
      e.name == "ready" &&
      e.args ==
      [@HostValue.HostArg::Str("ok"), @HostValue.HostArg::Number(42.0)]
    }),
  )
  assert_true(log.any(fn(s) { s.contains("bytes(4)") }))
  assert_true(log.any(fn(s) { s.has_prefix("unset:") && s.contains("batch") }))
}
