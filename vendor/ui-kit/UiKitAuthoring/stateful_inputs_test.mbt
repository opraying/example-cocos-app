///|
/// P6a batch 1: the stateful-input registry entries (`SegmentedControl`,
/// `StepperControl`, `NumberInput`, `SecureField`, `OtpInput`) mount
/// under a bound `KitEnv`, user events and agent `act()` drive the same
/// single change channel, and controlled Signal props stay the store.

///|
pub struct BatchModel {
  env_ref : @UiKitAuthoring.KitEnvRef
  seg_sig : @Reactive.Signal[String]
  step_sig : @Reactive.Signal[Int32]
  num_sig : @Reactive.Signal[Double]
  sec_sig : @Reactive.Signal[String]
  rev_sig : @Reactive.Signal[Bool]
  otp_state : @UiKitBehaviors.OtpState
  log : Ref[Array[String]]
}

///|
fn make_batch_model(env : KitEnv) -> BatchModel {
  {
    env_ref: @UiKitAuthoring.KitEnvRef::new(env),
    seg_sig: @Reactive.Signal::new("a"),
    step_sig: @Reactive.Signal::new(0),
    num_sig: @Reactive.Signal::new(0.0),
    sec_sig: @Reactive.Signal::new(""),
    rev_sig: @Reactive.Signal::new(false),
    otp_state: @UiKitBehaviors.OtpState::new(length=4),
    log: Ref([]),
  }
}

///|
fn make_batch_comp(
  model : BatchModel,
) -> @Ui.UiComp[Unit, BatchModel, Unit, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "Batch1App",
    init=fn(ctx) { ctx.set(model) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    shares=[
      @UiKitAuthoring.kit_env_share(fn(m : BatchModel) { Some(m.env_ref) }),
    ],
    view=fn(h, model) {
      h
      .el("ui:vstack")
      .children([
        @UiKitAuthoring.segmented_control(
          h,
          [("a", "Alpha"), ("b", "Beta")],
          model.seg_sig,
          on_change=fn(v) { model.log.val.push("seg:\{v}") },
          id="seg",
        ),
        @UiKitAuthoring.stepper_control(
          h,
          model.step_sig,
          min=0,
          max=2,
          step=1,
          on_change=fn(v) { model.log.val.push("step:\{v}") },
          id="step",
        ),
        @UiKitAuthoring.number_input(
          h,
          model.num_sig,
          min=Some(0.0),
          max=Some(10.0),
          on_change=fn(_) { model.log.val.push("num") },
          id="num",
        ),
        @UiKitAuthoring.secure_field(
          h,
          model.sec_sig,
          revealed=model.rev_sig,
          on_change=fn(v) { model.log.val.push("sec:\{v}") },
          id="sec",
        ),
        @UiKitAuthoring.otp_input(
          h,
          model.otp_state,
          on_complete=fn(v) { model.log.val.push("otp:\{v}") },
          id="otp",
        ),
      ])
    },
  )
}

///|
fn find_snap(env : KitEnv, component : String) -> @spec.AgentNodeSnapshot {
  for s in env.agents.snapshot() {
    if s.component == component {
      return s
    }
  }
  abort("no agent snapshot for " + component)
}

///|
async test "batch1: user events drive each entry's signal and on_change" {
  let env = builtin_env(@skin.default_skin())
  let model = make_batch_model(env)
  let root = @UiTesting.mount_test_root(make_batch_comp(model), ())
  root.settle()

  root.fire(@UiTesting.Locator::test_id("seg-b"), "click")
  root.settle()
  assert_eq(model.seg_sig.peek(), "b")
  assert_true(model.log.val.contains("seg:b"))

  root.fire(@UiTesting.Locator::test_id("step-inc"), "click")
  root.settle()
  assert_eq(model.step_sig.peek(), 1)
  assert_true(model.log.val.contains("step:1"))

  root.fire(@UiTesting.Locator::test_id("num-inc"), "click")
  root.settle()
  assert_eq(model.num_sig.peek(), 1.0)
  assert_true(model.log.val.contains("num"))

  root.fire(@UiTesting.Locator::test_id("sec-toggle"), "click")
  root.settle()
  assert_true(model.rev_sig.peek())
  assert_true(root.html().contains("Hide"))

  root.fire_value(@UiTesting.Locator::test_id("sec-input"), "input", "pw")
  root.settle()
  assert_eq(model.sec_sig.peek(), "pw")
  assert_true(model.log.val.contains("sec:pw"))

  for i in 0..<4 {
    root.fire_value(
      @UiTesting.Locator::test_id("otp-slot-\{i}"),
      "input",
      "\{i + 1}",
    )
    root.settle()
  }
  assert_eq(model.otp_state.value(), "1234")
  assert_true(model.log.val.contains("otp:1234"))
  root.dispose()
}

///|
async test "batch1: agent act drives the same channel (and clamps)" {
  let env = builtin_env(@skin.default_skin())
  let model = make_batch_model(env)
  let root = @UiTesting.mount_test_root(make_batch_comp(model), ())
  root.settle()

  let seg = find_snap(env, "SegmentedControl")
  assert_eq(
    env.agents.act(seg.id, "select", payload=Json::string("b")),
    Ok(Json::string("b")),
  )
  root.settle()
  assert_eq(model.seg_sig.peek(), "b")
  assert_true(model.log.val.contains("seg:b"))
  // Re-selecting the current segment is an idempotent Ok without firing.
  let log_len = model.log.val.length()
  assert_eq(
    env.agents.act(seg.id, "select", payload=Json::string("b")),
    Ok(Json::string("b")),
  )
  assert_eq(model.log.val.length(), log_len)
  assert_true(
    env.agents.act(seg.id, "select", payload=Json::string("zzz"))
    is InvalidAction(_),
  )

  let step = find_snap(env, "StepperControl")
  assert_eq(
    env.agents.act(step.id, "set_value", payload=Json::number(99.0)),
    Ok(Json::number(2.0)),
  )
  assert_eq(model.step_sig.peek(), 2)
  assert_eq(env.agents.act(step.id, "decrement"), Ok(Json::number(1.0)))
  assert_eq(model.step_sig.peek(), 1)

  let num = find_snap(env, "NumberInput")
  assert_eq(
    env.agents.act(num.id, "set_value", payload=Json::number(42.0)),
    Ok(Json::number(10.0)),
  )
  assert_eq(model.num_sig.peek(), 10.0)

  let sec = find_snap(env, "SecureField")
  assert_eq(
    env.agents.act(sec.id, "toggle_visibility"),
    Ok(Json::boolean(true)),
  )
  assert_true(model.rev_sig.peek())
  assert_eq(
    env.agents.act(sec.id, "set_value", payload=Json::string("agent-pw")),
    Ok(Json::string("agent-pw")),
  )
  root.settle()
  assert_eq(model.sec_sig.peek(), "agent-pw")
  assert_true(model.log.val.contains("sec:agent-pw"))
  assert_true(
    env.agents.act(sec.id, "set_value", payload=Json::number(1.0))
    is InvalidAction(_),
  )

  // OtpInput snapshot exists (spec-registered) but declares no actions.
  let otp_snap = find_snap(env, "OtpInput")
  assert_eq(otp_snap.actions.length(), 0)
  assert_true(env.agents.act(otp_snap.id, "bogus") is InvalidAction(_))
  root.dispose()
}
