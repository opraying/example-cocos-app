///|
test "P4c catalog: core registry = typed pilots + bag entries, all from the spec catalog" {
  let reg = @UiKitComponents.catalog_registry()
  let names = reg.names()
  assert_eq(names[:3].to_array(), ["Button", "Switch", "Dialog"])
  assert_eq(names.length(), 65)
  for n in names {
    assert_true(
      @spec.all_component_specs().search_by(fn(s) { s.js_name == n }) is Some(_),
    )
  }
  // Every bag entry declares exactly the Styled realization.
  for d in @UiKitComponents.catalog_bag_defs() {
    assert_eq(d.declared_impls(), [@UiKitAuthoring.Realization::Styled])
  }
}

///|
pub enum BagAppMsg {
  Set(@spec.PropBag)
}

///|
pub struct BagAppModel {
  env_ref : @UiKitAuthoring.KitEnvRef
  bag : @spec.PropBag
  log : Ref[Array[String]]
}

///|
fn bag_app(
  name : String,
  init_model : BagAppModel,
) -> @Ui.UiComp[Unit, BagAppModel, BagAppMsg, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "BagApp",
    init=fn(ctx) { ctx.set(init_model) },
    update=fn(ctx, msg) {
      match msg {
        Set(b) => ctx.set({ ..ctx.model(), bag: b, })
      }
    },
    shares=[
      @UiKitAuthoring.kit_env_share(fn(m : BagAppModel) { Some(m.env_ref) }),
    ],
    view=fn(h, model) {
      let log = model.log
      let entry = match model.env_ref.env() {
        Some(env) => env.registry.get(name).unwrap()
        None => abort("no env")
      }
      h
      .el("ui:vstack")
      .children([
        @UiKitAuthoring.mount_bag(
          h,
          entry,
          @UiKitAuthoring.BagProps::new(
            model.bag,
            emit=fn(ev, args) {
              log.val.push("emit:" + ev + @debug.to_string(args))
            },
            sync=fn(k, v) {
              log.val.push("sync:" + k + "=" + @debug.to_string(v))
            },
            refresh=fn() { log.val.push("refresh") },
          ),
        ),
      ])
    },
  )
}

///|
async test "P4c bag entry: Chip click and agent toggle share one channel (sync, emit, refresh)" {
  let env = @UiKitComponents.catalog_env(@skins.default_skin())
  let model : BagAppModel = {
    env_ref: @UiKitAuthoring.KitEnvRef::new(env),
    bag: @spec.PropBag::of([
      ("label", Str("Notify")),
      ("selected", Bool(false)),
      ("testid", Str("cb")),
    ]),
    log: Ref([]),
  }
  let root = @UiTesting.mount_test_root(bag_app("Chip", model), ())
  root.settle()
  assert_true(root.text().contains("Notify"))
  root.fire(@UiTesting.Locator::test_id("cb"), "click")
  root.settle()
  assert_eq(model.log.val, [
    "sync:selected=Bool(true)", "emit:press[]", "emit:change[Bool(true)]", "refresh",
  ])
  model.log.val.clear()
  let snap = env.agents.snapshot()[0]
  assert_eq(snap.component, "Chip")
  assert_eq(snap.state.get("label"), Some(Json::string("Notify")))
  assert_eq(env.agents.act(snap.id, "toggle"), Ok(Json::string("true")))
  assert_eq(model.log.val, [
    "sync:selected=Bool(true)", "emit:change[Bool(true)]", "refresh",
  ])
  // Owner applies the state; the same instance re-renders with it.
  model.log.val.clear()
  root.send(BagAppMsg::Set(model.bag.set("selected", Bool(true))))
  root.settle()
  assert_eq(env.agents.act(snap.id, "toggle"), Ok(Json::string("false")))
  assert_eq(env.agents.snapshot().map(fn(s) { s.id }), [snap.id])
  root.dispose()
}

///|
async test "P4c bag entry: Input typing syncs and emits without refresh" {
  let env = @UiKitComponents.catalog_env(@skins.default_skin())
  let model : BagAppModel = {
    env_ref: @UiKitAuthoring.KitEnvRef::new(env),
    bag: @spec.PropBag::of([("value", Str("a")), ("testid", Str("in"))]),
    log: Ref([]),
  }
  let root = @UiTesting.mount_test_root(bag_app("Input", model), ())
  root.settle()
  root.fire_value(@UiTesting.Locator::test_id("in"), "input", "ab")
  root.settle()
  assert_eq(model.log.val, ["sync:value=Str(\"ab\")", "emit:input[Str(\"ab\")]"])
  root.dispose()
}

///|
pub struct ThinAppModel {
  checked : Bool
  log : Ref[Array[String]]
}

///|
fn thin_app(
  init_model : ThinAppModel,
  env : @UiKitAuthoring.KitEnv?,
) -> @Ui.UiComp[Unit, ThinAppModel, Bool, @Ui.NoEnv] {
  let env_ref = env.map(@UiKitAuthoring.KitEnvRef::new)
  @Ui.UiComp::make(
    "ThinApp",
    init=fn(ctx) { ctx.set(init_model) },
    update=fn(ctx, next) { ctx.set({ ..ctx.model(), checked: next, }) },
    shares=match env_ref {
      Some(r) =>
        [@UiKitAuthoring.kit_env_share(fn(_m : ThinAppModel) { Some(r) })]
      None => []
    },
    view=fn(h, model) {
      let log = model.log
      h
      .el("ui:vstack")
      .children([
        @UiKitComponents.checkbox(
          h,
          checked=model.checked,
          label="Wi-Fi",
          on_change=fn(v) { log.val.push("change:" + v.to_string()) },
          testid="thin-cb",
        ),
        @UiKitComponents.tabs(
          h,
          items=[("a", "Alpha"), ("b", "Beta")],
          active="a",
          on_select=fn(id) { log.val.push("select:" + id) },
          testid="thin-tabs",
        ),
        @UiKitComponents.button(
          h,
          "Go",
          on_press=fn(_) { log.val.push("press") },
          testid="thin-btn",
        ),
      ])
    },
  )
}

///|
async test "P4b thin functions: prefix-free facade mounts catalog entries with typed callbacks (no provider)" {
  let model : ThinAppModel = { checked: false, log: Ref([]), }
  let root = @UiTesting.mount_test_root(thin_app(model, None), ())
  root.settle()
  assert_true(root.text().contains("Wi-Fi"))
  assert_true(root.text().contains("Beta"))
  root.fire(@UiTesting.Locator::test_id("thin-cb"), "click")
  root.fire(@UiTesting.Locator::test_id("thin-btn"), "click")
  root.settle()
  assert_eq(model.log.val, ["change:true", "press"])
  root.dispose()
}

///|
async test "P4b thin functions: with a catalog env every instance is an agent with one channel" {
  let env = @UiKitComponents.catalog_env(@skins.default_skin())
  let model : ThinAppModel = { checked: false, log: Ref([]), }
  let root = @UiTesting.mount_test_root(thin_app(model, Some(env)), ())
  root.settle()
  let comps = env.agents.snapshot().map(fn(s) { s.component })
  assert_eq(comps, ["Checkbox", "Tabs", "Button"])
  let tabs = env.agents.snapshot()[1]
  assert_eq(
    env.agents.act(tabs.id, "select", payload=Json::string("b")),
    Ok(Json::string("b")),
  )
  root.dispose()
}

///|
pub struct PerfModel {
  checked : Array[Bool]
}

///|
fn perf_app(n : Int32) -> @Ui.UiComp[Unit, PerfModel, (Int32, Bool), @Ui.NoEnv] {
  @Ui.UiComp::make(
    "PerfApp",
    init=fn(ctx) { ctx.set({ checked: Array::make(n, false), }) },
    update=fn(ctx, msg) {
      let next = ctx.model().checked.copy()
      if msg.0 >= 0 {
        next[msg.0] = msg.1
      }
      ctx.set({ checked: next, })
    },
    view=fn(h, model) {
      let rows : Array[@Ui.ViewNode[(Int32, Bool), @Ui.NoEnv]] = []
      for i, c in model.checked {
        rows.push(
          @UiKitComponents.chip(h, "Row \{i}", selected=c, key="row-\{i}"),
        )
      }
      h.el("ui:vstack").children(rows)
    },
  )
}

///|
async test "P5 perf baseline: one setup per instance; a props change re-renders only that instance" {
  let n = 50
  let s0 = @UiKitAuthoring.bag_setup_count()
  let r0 = @UiKitAuthoring.bag_render_count()
  let root = @UiTesting.mount_test_root(perf_app(n), ())
  root.settle()
  // Baseline (0.7.23): one setup per instance; single render per
  // instance at mount (sync via in_view_sync, no redundant Tick).
  assert_eq(@UiKitAuthoring.bag_setup_count() - s0, n)
  assert_eq(@UiKitAuthoring.bag_render_count() - r0, n)
  // An idle settle renders nothing.
  let rr = @UiKitAuthoring.bag_render_count()
  root.settle()
  assert_eq(@UiKitAuthoring.bag_render_count() - rr, 0)
  // One instance's props change: only that instance renders once,
  // no new setups.
  let r1 = @UiKitAuthoring.bag_render_count()
  root.send((7, true))
  root.settle()
  assert_eq(@UiKitAuthoring.bag_render_count() - r1, 1)
  assert_eq(@UiKitAuthoring.bag_setup_count() - s0, n)
  // Parent re-render with equal props: zero entry renders (props_eq short-circuit).
  let r2 = @UiKitAuthoring.bag_render_count()
  root.send((-1, false))
  root.settle()
  assert_eq(@UiKitAuthoring.bag_render_count() - r2, 0)
  root.dispose()
}
