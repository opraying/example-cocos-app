///|
/// P1 verification gates (Component Authoring Spec §3.8/§8):
/// ① static host mounts via `child_on`+`relax` into an app `Msg` and a click
///   reaches the app callback; ② props updates keep the same instance
///   (internal state preserved, latest callback, Signal-instance swap
///   retracks); ③ `kit_env_share` propagation (model env swap, design signal
///   mutation, subtree override); agent snapshot presence + disposal.
/// Gate ④ (Switch Styled/System snapshot parity + agent `act`) and
/// gate ⑤ (`Dialog` content slot across parent re-renders, relying on
/// the `on_emit`-refresh + `forget_env` fixes in `opraying/ui@0.5.5`).

///|
pub enum AppMsg {
  Bump
  SwapChecked
  SetEnv(KitEnvRef)
}

///|
pub struct PanelModel {
  env_ref : KitEnvRef
  sig : @Reactive.Signal[Bool]
}

///|
pub struct AppModel {
  env_ref : KitEnvRef
  checked_sig : @Reactive.Signal[Bool]
  alt_sig : @Reactive.Signal[Bool]
  use_alt : Bool
  controlled : Bool
  count : Int32
  last_change : Ref[Bool?]
  last_source : Ref[String?]
  tags : Ref[Array[String]]
  panel : @Ui.UiComp[Unit, PanelModel, Unit, @Ui.NoEnv]?
}

///|
fn app_model(
  env_ref : KitEnvRef,
  checked_sig : @Reactive.Signal[Bool],
  alt_sig : @Reactive.Signal[Bool],
) -> AppModel {
  {
    env_ref,
    checked_sig,
    alt_sig,
    use_alt: false,
    controlled: true,
    count: 0,
    last_change: Ref(None),
    last_source: Ref(None),
    tags: Ref([]),
    panel: None,
  }
}

///|
fn make_app_comp(
  init_model : AppModel,
  share~ : Bool = true,
) -> @Ui.UiComp[Unit, AppModel, AppMsg, @Ui.NoEnv] {
  let shares : Array[@Ui.SharedBinding[AppModel, AppMsg]] = if share {
    [kit_env_share(fn(m : AppModel) { Some(m.env_ref) })]
  } else {
    []
  }
  @Ui.UiComp::make(
    "AuthoringTestApp",
    init=fn(ctx) { ctx.set(init_model) },
    update=fn(ctx, msg) {
      match msg {
        Bump => ctx.set({ ..ctx.model(), count: ctx.model().count + 1, })
        SwapChecked => ctx.set({ ..ctx.model(), use_alt: true, })
        SetEnv(r) => ctx.set({ ..ctx.model(), env_ref: r, })
      }
    },
    shares~,
    view=fn(h, model) {
      let active = if model.use_alt { model.alt_sig } else { model.checked_sig }
      let kids : Array[@Ui.ViewNode[AppMsg, @Ui.NoEnv]] = [
        h.text("count=\{model.count}"),
      ]
      if model.controlled {
        kids.push(
          switch(
            h,
            checked?=Some(active),
            on_change=fn(next, src) {
              model.last_change.val = Some(next)
              model.last_source.val = Some(src.name())
              model.tags.val.push("v\{model.count}")
              ignore(active.set(next))
            },
            testid="sw",
          ),
        )
      } else {
        kids.push(
          switch(
            h,
            default_checked=false,
            on_change=fn(next, src) {
              model.last_change.val = Some(next)
              model.last_source.val = Some(src.name())
              model.tags.val.push("v\{model.count}")
            },
            testid="sw",
          ),
        )
      }
      match model.panel {
        Some(panel) => kids.push(h.child(panel, ()))
        None => ()
      }
      h.el("ui:vstack").children(kids)
    },
  )
}

///|
fn make_panel(
  env_ref : KitEnvRef,
  sig : @Reactive.Signal[Bool],
) -> @Ui.UiComp[Unit, PanelModel, Unit, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "Panel",
    init=fn(ctx) { ctx.set({ env_ref, sig, }) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    shares=[kit_env_share(fn(m : PanelModel) { Some(m.env_ref) })],
    view=fn(h, model) {
      switch(
        h,
        checked?=Some(model.sig),
        on_change=fn(next, _) { ignore(model.sig.set(next)) },
        testid="panel-switch",
      )
    },
  )
}

///|
fn custom_design(name : String, track : String) -> @skin.Skin {
  @skin.Skin::new(
    name,
    base=@tw.default_design_system(),
    parts=Map([("switch.track", track)]),
    palette=@skin.family_palette(@tw.SemanticFamily::Apple),
  )
}

///|
test "registry: builtin Switch registered once, duplicate and missing impl are Result errors (gate ③ validation)" {
  let registry = builtin_registry()
  assert_eq(registry.names(), [
    "Button", "Switch", "Dialog", "SegmentedControl", "StepperControl", "NumberInput",
    "SecureField", "OtpInput", "CalendarGrid", "DatePicker", "TimeField", "ColorPicker",
    "EmojiPicker", "AlertDialog", "TerminalView", "Carousel", "CollapsingHeader",
    "HoverCard", "MenuBar", "ObjectInspector", "Collapsible", "NumberRoller", "Card",
    "AspectRatioBox", "Popover", "Tooltip", "Checkbox", "RadioGroup", "TextArea",
    "ToggleGroup", "Pagination", "Combobox", "CommandPalette", "DataTable", "TreeView",
  ])
  assert_eq(registry.specs().length(), 35)
  assert_true(registry.get("Switch").is_some())
  // Slot part keys resolve against the Default design (spec §3.6).
  let design = @skin.default_skin()
  for slot in registry.specs()[0].slots {
    assert_true(!@skin.part_class(design.design(), slot.part_key).is_empty())
  }
  assert_eq(registry.add(switch_def()), Err(DuplicateName("Switch")))
  let env = KitEnv::new(design, registry, @spec.AgentRegistry::new())
  assert_eq(env.binding_of("Switch"), Styled)
  match env.with_binding("Switch", System) {
    Ok(_) => ()
    Err(_) => abort("expected Ok for System Switch (P1 System impl)")
  }
  match env.with_binding("Dialog", System) {
    Err(e) => assert_eq(e, MissingImpl("Dialog", System))
    Ok(_) => abort("expected MissingImpl for System Dialog (Styled only)")
  }
  match env.with_binding("Switch", Styled) {
    Ok(_) => ()
    Err(_) => abort("expected Ok for Styled Switch")
  }
  match env.with_binding("Nope", Styled) {
    Err(e) => assert_eq(e, UnknownComponent("Nope"))
    Ok(_) => abort("expected UnknownComponent")
  }
  let bad = { ..env, binding: BindingPolicy::system(), }
  // Switch declares System (passes); Dialog is Styled-only (fails).
  assert_eq(bad.validate_bindings(), Err(MissingImpl("Dialog", System)))
}

///|
test "binding policy: default plus per-name override, KitEnvRef physical Eq/Show" {
  let policy = BindingPolicy::styled().with_override("Switch", System)
  assert_eq(policy.binding_of("Switch"), System)
  assert_eq(policy.binding_of("Button"), Styled)
  let env = builtin_env(@skin.default_skin())
  let a = KitEnvRef::new(env)
  let b = KitEnvRef::new(env)
  assert_true(a == a)
  assert_false(a == b)
  assert_true("\{a}".contains("KitEnvRef(Some)"))
  assert_true("\{KitEnvRef::empty()}".contains("KitEnvRef(None)"))
}

///|
async test "gate 1+2: click reaches app callback; controlled Signal swap retracks (old signal dead)" {
  let sig_a = @Reactive.Signal::new(false)
  let sig_b = @Reactive.Signal::new(true)
  let env = builtin_env(@skin.default_skin())
  let model = app_model(KitEnvRef::new(env), sig_a, sig_b)
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  assert_true(root.html().contains("data-state=\"unchecked\""))
  root.fire(@UiTesting.Locator::test_id("sw"), "click")
  root.settle()
  assert_eq(model.last_change.val, Some(true))
  assert_true(sig_a.peek())
  assert_true(root.html().contains("data-state=\"checked\""))
  // Swap the controlled Signal instance; state follows the new signal.
  root.send(AppMsg::SwapChecked)
  root.settle()
  assert_true(root.html().contains("data-state=\"checked\""))
  // The old signal is no longer tracked...
  ignore(sig_a.set(false))
  root.settle()
  assert_true(root.html().contains("data-state=\"checked\""))
  // ...and the new one is.
  ignore(sig_b.set(false))
  root.settle()
  assert_true(root.html().contains("data-state=\"unchecked\""))
  root.dispose()
}

///|
async test "gate 2: uncontrolled internal state survives props updates; latest callback wins" {
  let sig = @Reactive.Signal::new(false)
  let env = builtin_env(@skin.default_skin())
  let model = { ..app_model(KitEnvRef::new(env), sig, sig), controlled: false, }
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  assert_true(root.html().contains("data-state=\"unchecked\""))
  root.fire(@UiTesting.Locator::test_id("sw"), "click")
  root.settle()
  assert_eq(model.last_change.val, Some(true))
  assert_true(root.html().contains("data-state=\"checked\""))
  let agent_ids_before = env.agents.snapshot().map(fn(s) { s.id })
  // Props update (parent re-render with a fresh on_change closure): same
  // host instance, internal state preserved, agent id stable.
  root.send(AppMsg::Bump)
  root.send(AppMsg::Bump)
  root.settle()
  assert_true(root.text().contains("count=2"))
  assert_true(root.html().contains("data-state=\"checked\""))
  assert_eq(env.agents.snapshot().map(fn(s) { s.id }), agent_ids_before)
  // Latest callback (rendered at count=2) is the one invoked now.
  root.fire(@UiTesting.Locator::test_id("sw"), "click")
  root.settle()
  assert_eq(model.last_change.val, Some(false))
  assert_eq(model.tags.val, ["v0", "v2"])
  assert_true(root.html().contains("data-state=\"unchecked\""))
  root.dispose()
}

///|
async test "gate 3: kit_env_share propagation — model env swap and design Signal mutation" {
  let sig = @Reactive.Signal::new(false)
  let env = builtin_env(@skin.default_skin())
  let model = app_model(KitEnvRef::new(env), sig, sig)
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  assert_false(root.html().contains("track-marker-dark"))
  // Design Signal mutation (same KitEnv object): effect re-render picks it up.
  ignore(
    env.skin.set(custom_design("authoring-test-dark", "track-marker-dark")),
  )
  root.settle()
  assert_true(root.html().contains("track-marker-dark"))
  // Env swap through the app model + share sync: descendants see the new env.
  // (Derived envs share the registry/host identity, as with_binding does.)
  let env2 = {
    ..env,
    skin: @Reactive.Signal::new_with(
      custom_design("authoring-test-light", "track-marker-light"),
      same=fn(a, b) { a.name == b.name },
    ),
  }
  root.send(AppMsg::SetEnv(KitEnvRef::new(env2)))
  root.settle()
  assert_true(root.html().contains("track-marker-light"))
  root.dispose()
}

///|
async test "gate 3 (no settle): env swap retracks effect to new design Signal; agent moves to new registry only" {
  let sig = @Reactive.Signal::new(false)
  let env_old = builtin_env(custom_design("authoring-old", "track-old"))
  let model = app_model(KitEnvRef::new(env_old), sig, sig)
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  assert_true(root.html().contains("track-old"))
  let id_before = env_old.agents.snapshot()[0].id
  // Derived env: new design Signal + NEW agents registry, same component
  // registry/host (so this is the same host instance, not a remount).
  let new_design = @Reactive.Signal::new_with(
    custom_design("authoring-new0", "track-new0"),
    same=fn(a, b) { a.name == b.name },
  )
  let env_new = {
    ..env_old,
    skin: new_design,
    agents: @spec.AgentRegistry::new(),
  }
  root.send(AppMsg::SetEnv(KitEnvRef::new(env_new)))
  // No settle from here: `send` rendered once with the new env, but the
  // checks below mutate Signals only — a stale effect subscription to
  // the OLD env would show up immediately (settle would mask it by
  // re-rendering the parent, re-passing the new env through view).
  assert_true(root.html().contains("track-new0"))
  assert_eq(env_old.agents.snapshot().length(), 0)
  assert_eq(env_new.agents.snapshot().length(), 1)
  assert_eq(env_new.agents.snapshot()[0].id, id_before)
  // Mutating the OLD design Signal must have no effect on this instance.
  ignore(env_old.skin.set(custom_design("authoring-old2", "track-old2")))
  assert_false(root.html().contains("track-old2"))
  assert_true(root.html().contains("track-new0"))
  // Mutating the NEW design Signal re-renders via the retracked effect.
  ignore(new_design.set(custom_design("authoring-new1", "track-new1")))
  assert_true(root.html().contains("track-new1"))
  root.dispose()
  assert_eq(env_new.agents.snapshot().length(), 0)
}

///|
async test "fresh-registry env swap remounts host via ui unpack-failure remount; new design visible (no silent prop drop)" {
  let sig = @Reactive.Signal::new(false)
  let env1 = builtin_env(custom_design("authoring-fresh1", "track-fresh1"))
  let model = app_model(KitEnvRef::new(env1), sig, sig)
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  assert_true(root.html().contains("track-fresh1"))
  assert_eq(env1.agents.snapshot().length(), 1)
  // A whole fresh env (fresh builtin registry + agents + design): its
  // host is a distinct UiEmitComp with a fresh props slot, so props
  // packed by the new host cannot unpack in the old instance and
  // opraying/ui@0.5.7 disposes + remounts it when the host opts in with
  // remount_on_props_mismatch=true (mount key is now just
  // "<key>|<Realization>") instead of silently dropping the new props
  // or keeping the stale host. The inner HostProps/props_key unpacks
  // are module-level shared and succeed across registries — the outer
  // per-host props slot is the remount trigger (see the uncontrolled
  // reseed test below for the observable remount proof).
  let env2 = builtin_env(custom_design("authoring-fresh2", "track-fresh2"))
  root.send(AppMsg::SetEnv(KitEnvRef::new(env2)))
  root.settle()
  assert_true(root.html().contains("track-fresh2"))
  assert_false(root.html().contains("track-fresh1"))
  assert_eq(env1.agents.snapshot().length(), 0)
  assert_eq(env2.agents.snapshot().length(), 1)
  // The remounted instance is live: agent act drives the app callback.
  let snap2 = env2.agents.snapshot()[0]
  assert_false(snap2.id.contains("@h"))
  assert_eq(
    env2.agents.act(snap2.id, "set_checked", payload=Json::boolean(true)),
    Ok(Json::boolean(true)),
  )
  root.settle()
  assert_eq(model.last_change.val, Some(true))
  root.dispose()
  assert_eq(env2.agents.snapshot().length(), 0)
}

///|
async test "fresh-registry swap truly remounts: uncontrolled state reseeds (in-place env retarget would preserve it)" {
  let sig = @Reactive.Signal::new(false)
  let env1 = builtin_env(custom_design("authoring-reseed1", "track-reseed1"))
  let model = {
    ..app_model(KitEnvRef::new(env1), sig, sig),
    controlled: false,
  }
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  // Drive the uncontrolled internal signal to checked=true.
  root.fire(@UiTesting.Locator::test_id("sw"), "click")
  root.settle()
  assert_true(root.html().contains("data-state=\"checked\""))
  assert_eq(env1.agents.snapshot().length(), 1)
  let id1 = env1.agents.snapshot()[0].id
  assert_false(id1.contains("@h"))
  // Fresh registry env swap. If the old host instance were merely
  // retargeted in place (env_changed branch), its internal signal
  // would stay checked=true under the new design. A real remount
  // (ui@0.5.7 opt-in unpack-failure dispose + remount) recreates the setup,
  // reseeding internal state from default_checked=false.
  let env2 = builtin_env(custom_design("authoring-reseed2", "track-reseed2"))
  root.send(AppMsg::SetEnv(KitEnvRef::new(env2)))
  root.settle()
  assert_true(root.html().contains("track-reseed2"))
  assert_false(root.html().contains("track-reseed1"))
  assert_true(root.html().contains("data-state=\"unchecked\""))
  // Agent registration migrated to the new registry only, same id
  // (no @h/host_seq segment, no realization segment).
  assert_eq(env1.agents.snapshot().length(), 0)
  assert_eq(env2.agents.snapshot().length(), 1)
  let snap2 = env2.agents.snapshot()[0]
  assert_eq(snap2.id, id1)
  // The remounted instance is the live one in the new registry:
  // agent act drives the app callback from the reseeded state.
  assert_eq(
    env2.agents.act(snap2.id, "set_checked", payload=Json::boolean(true)),
    Ok(Json::boolean(true)),
  )
  root.settle()
  assert_eq(model.last_change.val, Some(true))
  assert_true(root.html().contains("data-state=\"checked\""))
  root.dispose()
  assert_eq(env2.agents.snapshot().length(), 0)
}

///|
async test "gate 3: subtree kit_env_share override shadows the root env" {
  let root_sig = @Reactive.Signal::new(false)
  let panel_sig = @Reactive.Signal::new(true)
  let env = builtin_env(@skin.default_skin())
  let panel_env = builtin_env(
    custom_design("authoring-panel", "track-marker-panel"),
  )
  let model = {
    ..app_model(KitEnvRef::new(env), root_sig, root_sig),
    panel: Some(make_panel(KitEnvRef::new(panel_env), panel_sig)),
  }
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  let html = root.html()
  assert_true(html.contains("track-marker-panel"))
  assert_true(html.contains("panel-switch"))
  assert_true(html.contains("data-state=\"checked\""))
  assert_true(html.contains("data-state=\"unchecked\""))
  root.dispose()
}

///|
async test "agent: snapshot present on first view, id without realization segment, unregistered on dispose" {
  let sig = @Reactive.Signal::new(false)
  let env = builtin_env(@skin.default_skin())
  let model = app_model(KitEnvRef::new(env), sig, sig)
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  let snaps = env.agents.snapshot()
  assert_eq(snaps.length(), 1)
  assert_eq(snaps[0].component, "Switch")
  assert_eq(snaps[0].role, "switch")
  assert_true(snaps[0].id.contains("Switch"))
  assert_false(snaps[0].id.contains("Styled"))
  assert_false(snaps[0].id.contains("System"))
  assert_true(snaps[0].actions.contains("toggle"))
  root.dispose()
  assert_eq(env.agents.snapshot().length(), 0)
}

///|
pub enum TwoSwitchMsg {
  HideSecond
}

///|
pub struct TwoSwitchModel {
  env_ref : KitEnvRef
  show_second : Bool
}

///|
fn make_two_switch_app(
  model : TwoSwitchModel,
) -> @Ui.UiComp[Unit, TwoSwitchModel, TwoSwitchMsg, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "TwoSwitchApp",
    init=fn(ctx) { ctx.set(model) },
    update=fn(ctx, msg) {
      match msg {
        HideSecond => ctx.set({ ..ctx.model(), show_second: false, })
      }
    },
    shares=[kit_env_share(fn(m : TwoSwitchModel) { Some(m.env_ref) })],
    view=fn(h, model) {
      // Both Switches are unkeyed: reconciliation appends "#2" to the
      // second sibling's mount key.
      let kids : Array[@Ui.ViewNode[TwoSwitchMsg, @Ui.NoEnv]] = [
        switch(h, default_checked=false, testid="sw-first"),
      ]
      if model.show_second {
        kids.push(switch(h, default_checked=true, testid="sw-second"))
      }
      h.el("ui:vstack").children(kids)
    },
  )
}

///|
async test "agent ids: two unkeyed Switches get distinct ids (#2 preserved); disposing one leaves the other registered" {
  let env = builtin_env(@skin.default_skin())
  let model : TwoSwitchModel = {
    env_ref: KitEnvRef::new(env),
    show_second: true,
  }
  let root = @UiTesting.mount_test_root(make_two_switch_app(model), ())
  root.settle()
  let snap_ids = env.agents.snapshot().map(fn(s) { s.id })
  assert_eq(snap_ids.length(), 2)
  assert_false(snap_ids[0] == snap_ids[1])
  for id in snap_ids {
    assert_true(id.contains("Switch["))
    assert_false(id.contains("Styled"))
    assert_false(id.contains("@h"))
  }
  // The positional "#2" suffix survived exact-segment stripping on the
  // second duplicate (and only the second).
  assert_false(snap_ids[0].contains("#2"))
  assert_true(snap_ids[1].contains("#2"))
  let first_id = snap_ids[0]
  // Dispose the second instance only: the first stays registered (with
  // the old buggy derivation both shared one id, so disposing either
  // unregistered the survivor too).
  root.send(TwoSwitchMsg::HideSecond)
  root.settle()
  let remaining = env.agents.snapshot()
  assert_eq(remaining.length(), 1)
  assert_eq(remaining[0].id, first_id)
  // And the survivor is still actionable (default false -> toggle true).
  assert_eq(env.agents.act(first_id, "toggle"), Ok(Json::boolean(true)))
  root.dispose()
  assert_eq(env.agents.snapshot().length(), 0)
}

///|
test "no provider: the slot default (Default base env) renders styled; empty provider is a diagnostic" {
  let sig = @Reactive.Signal::new(false)
  let model = app_model(KitEnvRef::empty(), sig, sig)
  let root = @UiTesting.mount_test_root(make_app_comp(model, share=false), ())
  let html = root.html()
  assert_false(html.contains("data-kit-diagnostic"))
  let track = @skin.part_class(@skin.default_design(), "switch.track")
  assert_true(html.contains(track.split(" ").next().unwrap().to_owned()))
  root.dispose()
  // The default env is built lazily once and shared.
  assert_true(
    physical_equal(
      @UiKitAuthoring.default_kit_env(),
      @UiKitAuthoring.default_kit_env(),
    ),
  )
  // A provider bound to an empty ref is an app bug: explicit diagnostic.
  let model2 = app_model(KitEnvRef::empty(), sig, sig)
  let root2 = @UiTesting.mount_test_root(make_app_comp(model2), ())
  let html2 = root2.html()
  assert_true(html2.contains("data-kit-diagnostic"))
  assert_true(html2.contains("present but empty"))
  root2.dispose()
}

///|
async test "gate 4: Switch snapshot identical across Styled/System bindings; element layer differs; agent act drives on_change" {
  let design = @skin.default_skin()
  // --- Styled binding ---
  let sig_s = @Reactive.Signal::new(false)
  let env_s = builtin_env(design)
  let model_s = app_model(KitEnvRef::new(env_s), sig_s, sig_s)
  let root_s = @UiTesting.mount_test_root(make_app_comp(model_s), ())
  root_s.settle()
  let snap_s = env_s.agents.snapshot()[0]
  let html_s = root_s.html()
  assert_true(html_s.contains("switch-thumb"))
  assert_false(html_s.contains("ui:custom:switch"))
  // Agent set_checked(true) must drive the same channel as a click.
  assert_eq(
    env_s.agents.act(snap_s.id, "set_checked", payload=Json::boolean(true)),
    Ok(Json::boolean(true)),
  )
  root_s.settle()
  assert_eq(model_s.last_change.val, Some(true))
  assert_eq(model_s.last_source.val, Some("agent"))
  assert_true(sig_s.peek())
  assert_eq(env_s.agents.act(snap_s.id, "toggle"), Ok(Json::boolean(false)))
  root_s.settle()
  assert_eq(model_s.last_change.val, Some(false))
  assert_eq(model_s.last_source.val, Some("agent"))
  // Same-value short-circuit (agent path): set_checked(false) while
  // already false is an idempotent Ok(current) — on_change does not
  // fire again (tags is the firing counter; source would also flip).
  assert_eq(model_s.tags.val.length(), 2)
  assert_eq(
    env_s.agents.act(snap_s.id, "set_checked", payload=Json::boolean(false)),
    Ok(Json::boolean(false)),
  )
  root_s.settle()
  assert_eq(model_s.tags.val.length(), 2)
  assert_eq(model_s.last_change.val, Some(false))
  assert_false(sig_s.peek())
  assert_true(env_s.agents.act(snap_s.id, "bogus") is InvalidAction(_))
  assert_true(
    env_s.agents.act(snap_s.id, "set_checked", payload=Json::string("yes"))
    is InvalidAction(_),
  )
  let snap_s2 = env_s.agents.snapshot()[0]
  root_s.dispose()
  // --- System binding (env.with_binding override) ---
  let sig_m = @Reactive.Signal::new(false)
  let env_m0 = builtin_env(design)
  let env_m = match env_m0.with_binding("Switch", System) {
    Ok(e) => e
    Err(_) => abort("expected Ok binding Switch to System")
  }
  let model_m = app_model(KitEnvRef::new(env_m), sig_m, sig_m)
  let root_m = @UiTesting.mount_test_root(make_app_comp(model_m), ())
  root_m.settle()
  let snap_m = env_m.agents.snapshot()[0]
  let html_m = root_m.html()
  assert_true(html_m.contains("ui:custom:switch"))
  assert_false(html_m.contains("switch-thumb"))
  // Snapshot above the element layer is identical across bindings
  // (id has no realization segment, so it matches too).
  assert_eq(snap_m.id, snap_s2.id)
  assert_eq(snap_m.component, snap_s2.component)
  assert_eq(snap_m.role, snap_s2.role)
  assert_eq(snap_m.label, snap_s2.label)
  assert_eq(snap_m.disabled, snap_s2.disabled)
  assert_eq(snap_m.state, snap_s2.state)
  assert_eq(snap_m.actions, snap_s2.actions)
  assert_eq(snap_m.state.get("checked"), Some(Json::boolean(false)))
  // System realization reports the new value on the single "change"
  // channel (payload), not a click-toggle derivation: a change event
  // carrying checked=true drives on_change(true, user) even though the
  // current value is also the payload's to decide.
  root_m.fire_payload(
    @UiTesting.Locator::test_id("sw"),
    "change",
    @Ui.DomEventPayload::make(checked=true),
  )
  root_m.settle()
  assert_eq(model_m.last_change.val, Some(true))
  assert_eq(model_m.last_source.val, Some("user"))
  assert_true(sig_m.peek())
  // Same-value short-circuit (user/change path): a native "change"
  // reporting the already-held checked=true must not fire on_change
  // again (tags counter unchanged, source not overwritten).
  assert_eq(model_m.tags.val.length(), 1)
  root_m.fire_payload(
    @UiTesting.Locator::test_id("sw"),
    "change",
    @Ui.DomEventPayload::make(checked=true),
  )
  root_m.settle()
  assert_eq(model_m.tags.val.length(), 1)
  assert_eq(model_m.last_source.val, Some("user"))
  assert_true(sig_m.peek())
  // Same-value short-circuit (agent path, System binding):
  // set_checked(true) while already true is Ok(true) with no firing —
  // last_source staying "user" proves the agent channel did not fire.
  assert_eq(
    env_m.agents.act(snap_m.id, "set_checked", payload=Json::boolean(true)),
    Ok(Json::boolean(true)),
  )
  root_m.settle()
  assert_eq(model_m.tags.val.length(), 1)
  assert_eq(model_m.last_source.val, Some("user"))
  // A click carries no handler under the System realization: the native
  // element owns the gesture and reports via "change" only.
  root_m.fire_payload(
    @UiTesting.Locator::test_id("sw"),
    "click",
    @Ui.DomEventPayload::make(checked=false),
  )
  root_m.settle()
  assert_true(sig_m.peek())
  assert_eq(model_m.last_change.val, Some(true))
  // Agent act works identically under the System realization.
  assert_eq(env_m.agents.act(snap_m.id, "toggle"), Ok(Json::boolean(false)))
  root_m.settle()
  assert_eq(model_m.last_change.val, Some(false))
  assert_eq(model_m.last_source.val, Some("agent"))
  assert_false(sig_m.peek())
  root_m.dispose()
}

///|
pub enum DialogTestMsg {
  DBump
  ContentClicked(String)
}

///|
pub struct DialogTestModel {
  env_ref : KitEnvRef
  open_sig : @Reactive.Signal[Bool]
  count : Int32
  clicks : Ref[Array[String]]
}

///|

///|
/// Capability feature for gate ⑤: `CapReader` (below) is a real
/// subcomponent whose rendering depends on resolving this feature from
/// the runtime layer provided at the app root. If `forget_env` erasure +
/// static-host nesting broke runtime capability resolution, the reader
/// would fall back to NO_BANNER inside the Dialog content.
pub let dialog_banner_feat : @Ui.Feature[String, Unit] = @Ui.Feature::make(
  "DialogBanner",
)

///|
fn make_prod_banner() -> @Ui.UiComp[String, Unit, Unit, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "ProdBanner",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) { h.text("PROD:" + h.props()) },
  )
}

///|
fn make_cap_reader() -> @Ui.UiComp[Unit, Unit, DialogTestMsg, String] {
  @Ui.UiComp::make(
    "CapReader",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      h.feature(dialog_banner_feat, "cap-ok", fallback=() => h.text("NO_BANNER"))
    },
  )
}

///|
fn make_dialog_app(
  model : DialogTestModel,
) -> @Ui.UiComp[Unit, DialogTestModel, DialogTestMsg, String] {
  @Ui.UiComp::make(
    "DialogTestApp",
    init=fn(ctx) { ctx.set(model) },
    update=fn(ctx, msg) {
      match msg {
        DBump => ctx.set({ ..ctx.model(), count: ctx.model().count + 1, })
        ContentClicked(tag) => {
          model.clicks.val.push(tag)
          ctx.set(ctx.model())
        }
      }
    },
    shares=[kit_env_share(fn(m : DialogTestModel) { Some(m.env_ref) })],
    view=fn(h, model) {
      // Content button captures the render-time count; after bumps the
      // freshly packed content must deliver the LATEST tag (on_emit
      // coordination refresh in opraying/ui@0.5.5). The whole app view is
      // typed R=String and the content embeds CapReader, a real
      // capability-dependent subcomponent (feature resolution from the
      // root layer): it proves the capability still resolves after
      // Authoring's internal pack_content forget_env erasure + static
      // host nesting. The app layer must NOT call forget_env itself —
      // only pack_content (Authoring-internal) may.
      let tag = "clicked-at-\{model.count}"
      let btn_inner : @Ui.ViewNode[DialogTestMsg, @Ui.NoEnv] = slot_el(
          "ui:row_button",
          "content-button",
          "",
          testid="content-btn",
        )
        .on_ex("click", fn(_) { Some(ContentClicked(tag)) })
        .to_node()
      let nested = switch(
        h,
        default_checked=false,
        on_change=fn(next, _) { model.clicks.val.push("nested:\{next}") },
        testid="nested-sw",
      )
      let cap = h.child(make_cap_reader(), ())
      let content : @Ui.ViewNode[DialogTestMsg, String] = @Ui.ViewNode::fragment([
          btn_inner.relax(),
          nested.relax(),
          cap,
        ],
      )
      let dlg : @Ui.ViewNode[DialogTestMsg, String] = dialog(
        h,
        content,
        open?=Some(model.open_sig),
        on_close=fn(src) { model.clicks.val.push("closed:\{src.name()}") },
        testid="dlg",
      )
      // No forget_env at the app layer: dlg's R=String matches this
      // view's R directly (the root discharges it via provide(layer)).
      h.el("ui:vstack").children([h.text("count=\{model.count}"), dlg])
    },
  )
}

///|
async test "gate 5: Dialog content slot survives multiple parent re-renders; latest on_emit wins; nested component + agent close work" {
  let env = builtin_env(@skin.default_skin())
  let model : DialogTestModel = {
    env_ref: KitEnvRef::new(env),
    open_sig: @Reactive.Signal::new(true),
    count: 0,
    clicks: Ref([]),
  }
  let banner_layer : @Ui.Layer[String] = dialog_banner_feat.to_layer(
    make_prod_banner(),
  )
  let root = @UiTesting.mount_test_root(
    make_dialog_app(model).provide(banner_layer),
    (),
  )
  root.settle()
  let html0 = root.html()
  assert_true(html0.contains("content-btn"))
  assert_true(html0.contains("dialog-panel"))
  assert_true(html0.contains("data-testid=\"dlg\""))
  // The capability-dependent CapReader inside the erased Dialog content
  // resolved the root-provided feature implementation at runtime.
  assert_true(html0.contains("PROD:cap-ok"))
  assert_false(html0.contains("NO_BANNER"))
  // Multiple parent re-renders (fresh SlotKey + closures each time).
  root.send(DialogTestMsg::DBump)
  root.send(DialogTestMsg::DBump)
  root.settle()
  assert_true(root.text().contains("count=2"))
  assert_true(root.html().contains("PROD:cap-ok"))
  root.fire(@UiTesting.Locator::test_id("content-btn"), "click")
  root.settle()
  assert_eq(model.clicks.val, ["clicked-at-2"])
  // A nested authoring component inside the erased content also works.
  root.fire(@UiTesting.Locator::test_id("nested-sw"), "click")
  root.settle()
  assert_eq(model.clicks.val, ["clicked-at-2", "nested:true"])
  // Agent close drives the same on_close channel (controlled: the
  // parent-owned signal is untouched, the callback observes "agent").
  let dlg = env.agents.query(component="Dialog")
  assert_eq(dlg.length(), 1)
  assert_eq(dlg[0].state.get("open"), Some(Json::boolean(true)))
  assert_eq(env.agents.act(dlg[0].id, "close"), Ok(Json::boolean(true)))
  assert_eq(model.clicks.val, ["clicked-at-2", "nested:true", "closed:agent"])
  assert_true(model.open_sig.peek())
  // Presence-lite: closing the signal removes the content entirely.
  ignore(model.open_sig.set(false))
  root.settle()
  assert_false(root.html().contains("content-btn"))
  root.dispose()
  assert_eq(env.agents.snapshot().length(), 0)
}

///|
pub enum NestedMsg {
  NNop
}

///|
pub struct NestedModel {
  env_ref : KitEnvRef
  open_sig : @Reactive.Signal[Bool]
}

///|
fn make_nested_switch_app(
  model : NestedModel,
) -> @Ui.UiComp[Unit, NestedModel, NestedMsg, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "NestedSwitchApp",
    init=fn(ctx) { ctx.set(model) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    shares=[kit_env_share(fn(m : NestedModel) { Some(m.env_ref) })],
    view=fn(h, model) {
      // Outer Switch (sibling of the Dialog) and a same-name Switch
      // nested in the Dialog's content slot. With ui@0.5.7 the nested
      // instance path is nested under the reconciling Dialog host
      // (`…/Dialog[…]/Switch[…]`), so the two derive distinct agent
      // ids even though realization stripping removes `|Styled` /
      // `|System` from every path segment.
      let outer = switch(h, default_checked=false, testid="outer-sw")
      let nested = switch(h, default_checked=false, testid="nested-sw2")
      let dlg = dialog(h, nested, open?=Some(model.open_sig), testid="dlg2")
      h.el("ui:vstack").children([outer, dlg])
    },
  )
}

///|
async test "agent ids: Dialog-content Switch and outer Switch are distinct, host-nested, no realization segment anywhere (I3)" {
  let env = builtin_env(@skin.default_skin())
  let model : NestedModel = {
    env_ref: KitEnvRef::new(env),
    open_sig: @Reactive.Signal::new(true),
  }
  let root = @UiTesting.mount_test_root(make_nested_switch_app(model), ())
  root.settle()
  let sw_ids = env.agents.query(component="Switch").map(fn(s) { s.id })
  assert_eq(sw_ids.length(), 2)
  assert_false(sw_ids[0] == sw_ids[1])
  let mut nested_id = ""
  let mut outer_id = ""
  for id in sw_ids {
    if id.contains("/Dialog[") {
      nested_id = id
    } else {
      outer_id = id
    }
    assert_true(id.contains("/Switch["))
    assert_false(id.contains("@h"))
  }
  // Both instances registered — neither was overwritten by the other.
  assert_false(nested_id.is_empty())
  assert_false(outer_id.is_empty())
  // I3: realization segments are stripped from ALL path segments, so
  // the nested id has the consistent `…/Dialog[]/Switch[]` shape and
  // neither `|Styled` nor `|System` appears anywhere in either id.
  assert_true(nested_id.contains("/Dialog[]/Switch[]"))
  assert_false(nested_id.contains("|Styled"))
  assert_false(nested_id.contains("|System"))
  assert_false(outer_id.contains("Dialog["))
  assert_false(outer_id.contains("|Styled"))
  assert_false(outer_id.contains("|System"))
  root.dispose()
  assert_eq(env.agents.snapshot().length(), 0)
}

///|
pub enum WrapProbeMsg {
  HidePlainWrap
}

///|
pub struct WrapProbeModel {
  env_ref : KitEnvRef
  wrap : @Ui.UiComp[String, Unit, WrapProbeMsg, @Ui.NoEnv]
  show_plain : Bool
}

///|
/// A NON-kit wrapper component (never added to the `ComponentRegistry`)
/// whose single child is a kit `Switch`. Its props are the inner
/// Switch's testid, so one stored comp value serves both probe
/// instances (distinguished by the mount `key` at the call site).
fn make_wrap_probe() -> @Ui.UiComp[String, Unit, WrapProbeMsg, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "Wrap",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) { switch(h, default_checked=false, testid=h.props()) },
  )
}

///|
fn make_wrap_probe_app(
  model : WrapProbeModel,
) -> @Ui.UiComp[Unit, WrapProbeModel, WrapProbeMsg, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "WrapProbeApp",
    init=fn(ctx) { ctx.set(model) },
    update=fn(ctx, msg) {
      match msg {
        HidePlainWrap => ctx.set({ ..ctx.model(), show_plain: false, })
      }
    },
    shares=[kit_env_share(fn(m : WrapProbeModel) { Some(m.env_ref) })],
    view=fn(h, model) {
      // I4 probe: two instances of the SAME non-registered wrapper,
      // keyed "x|System" and "x". The first key merely ENDS with the
      // literal text of a realization suffix; only registered hosts
      // get their `|<Realization>` mount-key suffix stripped when
      // deriving agent ids, so both Switches must keep distinct ids.
      let kids : Array[@Ui.ViewNode[WrapProbeMsg, @Ui.NoEnv]] = [
        h.child(model.wrap, "sw-in-system-wrap", key="x|System"),
      ]
      if model.show_plain {
        kids.push(h.child(model.wrap, "sw-in-plain-wrap", key="x"))
      }
      kids.push(switch(h, default_checked=false, testid="sw-outer-probe"))
      h.el("ui:vstack").children(kids)
    },
  )
}

///|
async test "agent ids (I4): non-kit Wrap keyed x|System vs x keep distinct Switch ids; disposing the plain wrap keeps the others" {
  let env = builtin_env(@skin.default_skin())
  let model : WrapProbeModel = {
    env_ref: KitEnvRef::new(env),
    wrap: make_wrap_probe(),
    show_plain: true,
  }
  let root = @UiTesting.mount_test_root(make_wrap_probe_app(model), ())
  root.settle()
  // All three Switches render.
  assert_true(root.html().contains("data-testid=\"sw-in-system-wrap\""))
  assert_true(root.html().contains("data-testid=\"sw-in-plain-wrap\""))
  assert_true(root.html().contains("data-testid=\"sw-outer-probe\""))
  let sw_ids = env.agents.query(component="Switch").map(fn(s) { s.id })
  // Count is exact: with the pre-I4 all-segment strip, the two wrapped
  // Switches collided on one id and only 2 registrations survived.
  assert_eq(sw_ids.length(), 3)
  assert_false(sw_ids[0] == sw_ids[1])
  assert_false(sw_ids[0] == sw_ids[2])
  assert_false(sw_ids[1] == sw_ids[2])
  let mut system_wrap_id = ""
  let mut plain_wrap_id = ""
  let mut outer_id = ""
  for id in sw_ids {
    if id.contains("Wrap[x|System]") {
      system_wrap_id = id
    } else if id.contains("Wrap[x]") {
      plain_wrap_id = id
    } else {
      outer_id = id
    }
  }
  assert_false(system_wrap_id.is_empty())
  assert_false(plain_wrap_id.is_empty())
  assert_false(outer_id.is_empty())
  // The non-registered wrapper's user key survives verbatim...
  assert_true(system_wrap_id.contains("Wrap[x|System]/Switch[]"))
  assert_true(plain_wrap_id.contains("Wrap[x]/Switch[]"))
  // ...while the registered Switch segment still strips |Styled.
  assert_false(system_wrap_id.contains("|Styled"))
  assert_false(plain_wrap_id.contains("|Styled"))
  assert_false(outer_id.contains("Wrap["))
  assert_true(outer_id.contains("/Switch[]"))
  assert_false(outer_id.contains("|Styled"))
  assert_false(outer_id.contains("|System"))
  // Dispose the plain-key wrapper only: the x|System-wrapped Switch
  // and the outer Switch stay registered and actionable.
  root.send(WrapProbeMsg::HidePlainWrap)
  root.settle()
  let remaining = env.agents.query(component="Switch").map(fn(s) { s.id })
  assert_eq(remaining.length(), 2)
  assert_true(remaining.contains(system_wrap_id))
  assert_true(remaining.contains(outer_id))
  assert_false(remaining.contains(plain_wrap_id))
  assert_eq(env.agents.act(system_wrap_id, "toggle"), Ok(Json::boolean(true)))
  root.dispose()
  assert_eq(env.agents.snapshot().length(), 0)
}

///|
async test "B3/I3: same-root binding switch Styled->System->Styled keeps exactly one Switch agent at each step, act works" {
  let sig = @Reactive.Signal::new(false)
  let env_styled0 = builtin_env(@skin.default_skin())
  let env_system = match env_styled0.with_binding("Switch", System) {
    Ok(e) => e
    Err(_) => abort("expected Ok binding Switch to System")
  }
  let model = app_model(KitEnvRef::new(env_styled0), sig, sig)
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  // Step 1: Styled (initial binding).
  let snaps1 = env_styled0.agents.query(component="Switch")
  assert_eq(snaps1.length(), 1)
  assert_eq(env_styled0.agents.snapshot().length(), 1)
  let id1 = snaps1[0].id
  assert_false(id1.contains("|Styled"))
  assert_false(id1.contains("|System"))
  assert_true(root.html().contains("switch-thumb"))
  assert_eq(env_styled0.agents.act(id1, "toggle"), Ok(Json::boolean(true)))
  root.settle()
  assert_true(sig.peek())
  // Step 2: System (same root, derived env sharing registry+agents).
  root.send(AppMsg::SetEnv(KitEnvRef::new(env_system)))
  root.settle()
  assert_true(root.html().contains("ui:custom:switch"))
  let snaps2 = env_system.agents.query(component="Switch")
  assert_eq(snaps2.length(), 1)
  assert_eq(env_system.agents.snapshot().length(), 1)
  assert_eq(snaps2[0].id, id1)
  assert_eq(env_system.agents.act(id1, "toggle"), Ok(Json::boolean(false)))
  root.settle()
  assert_false(sig.peek())
  assert_eq(model.last_source.val, Some("agent"))
  // Step 3: back to Styled (the original env value).
  root.send(AppMsg::SetEnv(KitEnvRef::new(env_styled0)))
  root.settle()
  assert_true(root.html().contains("switch-thumb"))
  let snaps3 = env_styled0.agents.query(component="Switch")
  assert_eq(snaps3.length(), 1)
  assert_eq(env_styled0.agents.snapshot().length(), 1)
  assert_eq(snaps3[0].id, id1)
  assert_eq(env_styled0.agents.act(id1, "toggle"), Ok(Json::boolean(true)))
  root.settle()
  assert_true(sig.peek())
  assert_eq(model.last_source.val, Some("agent"))
  root.dispose()
  assert_eq(env_styled0.agents.snapshot().length(), 0)
}

///|
async test "B3: env swap away and back to the original env leaves no duplicate agent snapshots (order clean)" {
  let sig = @Reactive.Signal::new(false)
  let env_orig = builtin_env(custom_design("authoring-back1", "track-back1"))
  let model = app_model(KitEnvRef::new(env_orig), sig, sig)
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  assert_eq(env_orig.agents.snapshot().length(), 1)
  let id_orig = env_orig.agents.snapshot()[0].id
  // Away: derived env with a NEW agents registry (same component
  // registry/host, so the live instance migrates its registration).
  let env_away = { ..env_orig, agents: @spec.AgentRegistry::new(), }
  root.send(AppMsg::SetEnv(KitEnvRef::new(env_away)))
  root.settle()
  assert_eq(env_orig.agents.snapshot().length(), 0)
  assert_eq(env_away.agents.snapshot().length(), 1)
  assert_eq(env_away.agents.snapshot()[0].id, id_orig)
  // Back to the original env value: registration migrates back.
  // With the order-purge bug this re-register duplicated the order
  // entry and the snapshot listed the Switch twice.
  root.send(AppMsg::SetEnv(KitEnvRef::new(env_orig)))
  root.settle()
  assert_eq(env_away.agents.snapshot().length(), 0)
  assert_eq(env_orig.agents.snapshot().length(), 1)
  let back_ids = env_orig.agents.snapshot().map(fn(s) { s.id })
  assert_eq(back_ids, [id_orig])
  // The migrated-back registration is the live one.
  assert_eq(env_orig.agents.act(id_orig, "toggle"), Ok(Json::boolean(true)))
  root.settle()
  assert_true(sig.peek())
  root.dispose()
  assert_eq(env_orig.agents.snapshot().length(), 0)
  assert_eq(env_away.agents.snapshot().length(), 0)
}

///|
/// Module-level content key for the per-render content test: one stable
/// `SlotKey` per application `Msg` type, shared across renders.
let per_render_content_key : @Ui.SlotKey[String] = @Ui.SlotKey::new()

///|
/// A component created fresh on every call (the `reactive_dyn` /
/// `reactive_scoped` shape): each call mints a new `UiEmitComp` (new props
/// and event slots), so reconciliation retains the first instance with its
/// mount-time emit chain. `inits` counts how often it actually mounts.
fn per_render_button(
  tid : String,
  msg : String,
  inits : Ref[Int32],
) -> @Ui.ViewNode[String, @Ui.NoEnv] {
  let comp : @Ui.UiEmitComp[Unit, Unit, String, String, @Ui.NoEnv] = @Ui.UiEmitComp::make(
    "PerRenderButton",
    init=fn(ctx) {
      inits.val += 1
      ctx.set(())
    },
    update=fn(ctx, m) { ctx.emit(m) },
    view=fn(_, _) {
      slot_el("ui:row_button", "per-render", "", testid=tid)
      .on_ex("click", fn(_) { Some(msg) })
      .text_child(tid)
    },
  )
  @Ui.ViewCtx::make(()).child_on(comp, (), on_emit=fn(m) { Some(m) }, key=tid)
}

///|
async test "gate 5: per-render components inside Dialog content deliver across parent re-renders with a stable content_key" {
  let env = builtin_env(@skin.default_skin())
  let open = @Reactive.Signal::new(true)
  let inits = Ref(0)
  let scoped_builds = Ref(0)
  let log : Ref[Array[String]] = Ref([])
  let app : @Ui.UiComp[Unit, (KitEnvRef, Int32), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "PerRenderContentApp",
    init=fn(ctx) { ctx.set((KitEnvRef::new(env), 0)) },
    update=fn(ctx, msg) {
      let (r, n) = ctx.model()
      if msg == "bump" {
        ctx.set((r, n + 1))
      } else {
        log.val.push(msg)
        ctx.set((r, n))
      }
    },
    shares=[kit_env_share(fn(m : (KitEnvRef, Int32)) { Some(m.0) })],
    view=fn(h, m) {
      let plain = fn(
        tid : String,
        msg : String,
      ) -> @Ui.ViewNode[String, @Ui.NoEnv] {
        slot_el("ui:row_button", "plain", "", testid=tid)
        .on_ex("click", fn(_) { Some(msg) })
        .text_child(tid)
      }
      let content : @Ui.ViewNode[String, @Ui.NoEnv] = @Ui.ViewNode::fragment([
        plain("c-plain", "plain"),
        per_render_button("c-fresh", "fresh", inits),
        @UiKitReactive.reactive_scoped(
          fn() {
            scoped_builds.val += 1
            plain("c-scoped", "scoped")
          },
          key="c-scoped",
        ),
        @UiKitReactive.reactive_dyn(fn() { plain("c-dyn", "dyn") }, key="c-dyn"),
      ])
      h
      .el("ui:vstack")
      .children([
        h.text("n=\{m.1}"),
        plain("bump", "bump"),
        dialog(h, content, open?=Some(open), content_key=per_render_content_key),
      ])
    },
  )
  let root = @UiTesting.mount_test_root(app, ())
  root.settle()
  let targets = ["c-plain", "c-fresh", "c-scoped", "c-dyn"]
  for t in targets {
    root.fire(@UiTesting.Locator::test_id(t), "click")
    root.settle()
  }
  assert_eq(log.val, ["plain", "fresh", "scoped", "dyn"])
  log.val = []
  for _ in 0..<3 {
    root.fire(@UiTesting.Locator::test_id("bump"), "click")
    root.settle()
  }
  assert_true(root.text().contains("n=3"))
  for t in targets {
    root.fire(@UiTesting.Locator::test_id(t), "click")
    root.settle()
  }
  assert_eq(log.val, ["plain", "fresh", "scoped", "dyn"])
  // Retained, not remounted: per-render instances mounted exactly once.
  assert_eq(inits.val, 1)
  assert_eq(scoped_builds.val, 1)
  root.dispose()
}

///|
test "P1 naming map: catalog names <-> thin-function names are a bijection" {
  let specs = @spec.all_component_specs()
  let seen : Map[String, String] = Map([])
  for s in specs {
    let (ns, f) = @UiKitAuthoring.component_fn_name(s.js_name)
    assert_eq(ns, "")
    assert_eq(f, @spec.to_snake_case(s.js_name))
    assert_true(seen.get(f) is None)
    seen[f] = s.js_name
    assert_true(@UiKitAuthoring.validate_component_name(s.js_name) is Ok(_))
  }
  assert_eq(
    @UiKitAuthoring.component_fn_name("DatePicker"),
    ("", "date_picker"),
  )
  assert_eq(
    @UiKitAuthoring.component_fn_name("acme:CounterCard"),
    ("acme", "counter_card"),
  )
  let reg = @UiKitAuthoring.builtin_registry()
  for name in reg.names() {
    let (ns, f) = @UiKitAuthoring.component_fn_name(name)
    match reg.find_by_fn_name(f, ns~) {
      Some(e) => assert_eq(e.spec.js_name, name)
      None => fail("no reverse mapping for " + name)
    }
  }
  assert_true(reg.find_by_fn_name("switch") is Some(_))
  assert_true(reg.find_by_fn_name("nope") is None)
}

///|
test "P1 naming rules: bare names reserved for built-ins, third parties namespaced" {
  let v = @UiKitAuthoring.validate_component_name
  assert_true(v("Switch") is Ok(_))
  assert_true(v("acme:Counter") is Ok(_))
  assert_true(v("my-co:FancyCard2") is Ok(_))
  assert_true(v("acme_camera_ai:CameraScanner") is Ok(_))
  assert_true(v("Counter") is Err(InvalidName(_)))
  assert_true(v("kit:Button") is Err(InvalidName(_)))
  assert_true(v("ui:Button") is Err(InvalidName(_)))
  assert_true(v("Acme:Counter") is Err(InvalidName(_)))
  assert_true(v("acme:counter") is Err(InvalidName(_)))
  assert_true(v("acme:") is Err(InvalidName(_)))
  assert_true(v("") is Err(InvalidName(_)))
}

///|
test "P1 KitEnv::validate checks bindings and slot part keys against the design" {
  let design = @skin.default_skin()
  let env = @UiKitAuthoring.builtin_env(design)
  assert_true(env.validate() is Ok(_))
  // A misspelt part key is caught at env validation, not rendered unstyled.
  let bad_spec = {
    ..@spec.switch_spec(),
    js_name: "acme:BadSwitch",
    slots: [@spec.SlotSpec::new("root", part_key="swtich.root")],
  }
  let reg = @UiKitAuthoring.ComponentRegistry::new()
  let def = @UiKitAuthoring.define_component(bad_spec, fn(_, _, _) {
    fn(_, _, _) { @UiKitAuthoring.slot_el("ui:vstack", "root", "").to_node() }
  })
  assert_true(reg.add(def) is Ok(_))
  let env2 = @UiKitAuthoring.KitEnv::new(
    design,
    reg,
    @spec.AgentRegistry::new(),
  )
  match env2.validate() {
    Err(UnknownPartKey(msg)) => assert_true(msg.contains("swtich.root"))
    _ => fail("expected UnknownPartKey")
  }
  // System binding without a System impl fails the same check.
  let env3 = @UiKitAuthoring.KitEnv::new(
    design,
    @UiKitAuthoring.builtin_registry(),
    @spec.AgentRegistry::new(),
    binding=@UiKitAuthoring.BindingPolicy::system(),
  )
  assert_true(env3.validate() is Err(MissingImpl(_, _)))
}

///|
pub enum ButtonAppMsg {
  Relabel(String)
  SetDisabled(Bool)
}

///|
pub struct ButtonAppModel {
  env_ref : KitEnvRef
  label : String
  disabled : Bool
  log : Ref[Array[String]]
}

///|
fn button_app(
  init_model : ButtonAppModel,
) -> @Ui.UiComp[Unit, ButtonAppModel, ButtonAppMsg, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "ButtonPilotApp",
    init=fn(ctx) { ctx.set(init_model) },
    update=fn(ctx, msg) {
      match msg {
        Relabel(l) => ctx.set({ ..ctx.model(), label: l, })
        SetDisabled(d) => ctx.set({ ..ctx.model(), disabled: d, })
      }
    },
    shares=[kit_env_share(fn(m : ButtonAppModel) { Some(m.env_ref) })],
    view=fn(h, model) {
      let log = model.log
      h
      .el("ui:vstack")
      .children([
        @UiKitAuthoring.button(
          h,
          model.label,
          variant="primary",
          disabled=model.disabled,
          on_press=fn(src) { log.val.push(model.label + ":" + src.name()) },
          testid="btn",
        ),
      ])
    },
  )
}

///|
async test "P2 Button pilot: Styled press via click and agent share one channel; props update keeps the instance" {
  let env = builtin_env(@skin.default_skin())
  assert_true(env.validate() is Ok(_))
  let model : ButtonAppModel = {
    env_ref: KitEnvRef::new(env),
    label: "Save",
    disabled: false,
    log: Ref([]),
  }
  let root = @UiTesting.mount_test_root(button_app(model), ())
  root.settle()
  let html = root.html()
  assert_true(html.contains("button-root"))
  assert_true(html.contains("button-label"))
  assert_true(root.text().contains("Save"))
  root.fire(@UiTesting.Locator::test_id("btn"), "click")
  root.settle()
  let snap = env.agents.snapshot()[0]
  assert_eq(snap.component, "Button")
  assert_eq(snap.actions, ["press"])
  assert_eq(snap.state.get("label"), Some(Json::string("Save")))
  assert_eq(env.agents.act(snap.id, "press"), Ok(Json::null()))
  assert_eq(model.log.val, ["Save:user", "Save:agent"])
  // Props update: new label + fresh callback on the same instance.
  root.send(ButtonAppMsg::Relabel("Store"))
  root.settle()
  assert_true(root.text().contains("Store"))
  assert_eq(env.agents.snapshot().map(fn(s) { s.id }), [snap.id])
  root.fire(@UiTesting.Locator::test_id("btn"), "click")
  root.settle()
  assert_eq(model.log.val, ["Save:user", "Save:agent", "Store:user"])
  // Disabled: no click handler, agent press denied, no callback.
  root.send(ButtonAppMsg::SetDisabled(true))
  root.settle()
  assert_true(root.html().contains("data-state=\"disabled\""))
  assert_true(env.agents.act(snap.id, "press") is Denied(_))
  assert_true(env.agents.act(snap.id, "toggle") is InvalidAction(_))
  assert_eq(model.log.val.length(), 3)
  root.dispose()
}

///|
async test "P2 Button pilot: System binding emits ui:button with the same snapshot" {
  let design = @skin.default_skin()
  let env_s = builtin_env(design)
  let env_m = match builtin_env(design).with_binding("Button", System) {
    Ok(e) => e
    Err(_) => abort("expected Button to declare a System impl")
  }
  let mk = fn(env : KitEnv) -> ButtonAppModel {
    {
      env_ref: KitEnvRef::new(env),
      label: "Go",
      disabled: false,
      log: Ref([]),
    }
  }
  let model_s = mk(env_s)
  let root_s = @UiTesting.mount_test_root(button_app(model_s), ())
  root_s.settle()
  let snap_s = env_s.agents.snapshot()[0]
  assert_false(root_s.html().contains("ui:button"))
  root_s.dispose()
  let model_m = mk(env_m)
  let root_m = @UiTesting.mount_test_root(button_app(model_m), ())
  root_m.settle()
  let html_m = root_m.html()
  assert_true(html_m.contains("ui:button"))
  assert_false(html_m.contains("button-label"))
  let snap_m = env_m.agents.snapshot()[0]
  assert_eq(snap_m.id, snap_s.id)
  assert_eq(snap_m.component, snap_s.component)
  assert_eq(snap_m.role, snap_s.role)
  assert_eq(snap_m.state, snap_s.state)
  assert_eq(snap_m.actions, snap_s.actions)
  root_m.fire(@UiTesting.Locator::test_id("btn"), "click")
  root_m.settle()
  assert_eq(env_m.agents.act(snap_m.id, "press"), Ok(Json::null()))
  assert_eq(model_m.log.val, ["Go:user", "Go:agent"])
  root_m.dispose()
}

///|
pub struct PresenceAppModel {
  env_ref : KitEnvRef
  open : @Reactive.Signal[Bool]
  animated : Bool
}

///|
fn presence_app(
  m : PresenceAppModel,
) -> @Ui.UiComp[Unit, PresenceAppModel, Unit, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "PresenceApp",
    init=fn(ctx) { ctx.set(m) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    shares=[kit_env_share(fn(m : PresenceAppModel) { Some(m.env_ref) })],
    view=fn(h, model) {
      @UiKitAuthoring.dialog(
        h,
        h.text("dialog-body"),
        open=model.open,
        testid="dlg",
        animated=model.animated,
      )
    },
  )
}

///|
async test "P2 Dialog Presence: animated enter/exit phases advance on transition end" {
  let env = builtin_env(@skin.default_skin())
  let open = @Reactive.Signal::new(false)
  let root = @UiTesting.mount_test_root(
    presence_app({ env_ref: KitEnvRef::new(env), open, animated: true, }),
    (),
  )
  root.settle()
  let id = env.agents.snapshot()[0].id
  let phase = fn() { env.agents.snapshot()[0].state.get("phase") }
  assert_eq(phase(), Some(Json::string("closed")))
  assert_false(root.text().contains("dialog-body"))
  ignore(open.set(true))
  root.settle()
  assert_true(root.html().contains("data-starting"))
  assert_true(root.text().contains("dialog-body"))
  assert_eq(phase(), Some(Json::string("starting")))
  root.fire(@UiTesting.Locator::test_id("dlg"), "transitionend")
  root.settle()
  assert_false(root.html().contains("data-starting"))
  assert_eq(phase(), Some(Json::string("open")))
  // Closing keeps the panel mounted with data-ending until the exit ends.
  assert_eq(env.agents.act(id, "close"), Ok(Json::boolean(true)))
  ignore(open.set(false))
  root.settle()
  assert_true(root.html().contains("data-ending"))
  assert_true(root.text().contains("dialog-body"))
  assert_eq(phase(), Some(Json::string("ending")))
  root.fire(@UiTesting.Locator::test_id("dlg"), "animationend")
  root.settle()
  assert_false(root.text().contains("dialog-body"))
  assert_eq(phase(), Some(Json::string("closed")))
  // Re-open during nothing pending starts a fresh enter.
  ignore(open.set(true))
  root.settle()
  assert_eq(phase(), Some(Json::string("starting")))
  root.dispose()
}

///|
async test "P2 Dialog Presence: non-animated edges are immediate" {
  let env = builtin_env(@skin.default_skin())
  let open = @Reactive.Signal::new(false)
  let root = @UiTesting.mount_test_root(
    presence_app({ env_ref: KitEnvRef::new(env), open, animated: false, }),
    (),
  )
  root.settle()
  ignore(open.set(true))
  root.settle()
  assert_false(root.html().contains("data-starting"))
  assert_true(root.text().contains("dialog-body"))
  assert_eq(
    env.agents.snapshot()[0].state.get("phase"),
    Some(Json::string("open")),
  )
  ignore(open.set(false))
  root.settle()
  assert_false(root.text().contains("dialog-body"))
  assert_false(root.html().contains("data-ending"))
  root.dispose()
}

///|
test "P2 coverage matrix (§3.5): declared realizations per built-in; a missing System impl is a construction-time Err" {
  let reg = builtin_registry()
  let expected : Array[(String, Array[Realization])] = [
    ("Button", [Styled, System]),
    ("Switch", [Styled, System]),
    ("Dialog", [Styled]),
    ("SegmentedControl", [Styled]),
    ("StepperControl", [Styled]),
    ("NumberInput", [Styled]),
    ("SecureField", [Styled]),
    ("OtpInput", [Styled]),
    ("CalendarGrid", [Styled]),
    ("DatePicker", [Styled]),
    ("TimeField", [Styled]),
    ("ColorPicker", [Styled]),
    ("EmojiPicker", [Styled]),
    ("AlertDialog", [Styled]),
    ("TerminalView", [Styled]),
    ("Carousel", [Styled]),
    ("CollapsingHeader", [Styled]),
    ("HoverCard", [Styled]),
    ("MenuBar", [Styled]),
    ("ObjectInspector", [Styled]),
    ("Collapsible", [Styled]),
    ("NumberRoller", [Styled]),
    ("Card", [Styled]),
    ("AspectRatioBox", [Styled]),
    ("Popover", [Styled]),
    ("Tooltip", [Styled]),
    ("Checkbox", [Styled]),
    ("RadioGroup", [Styled]),
    ("TextArea", [Styled]),
    ("ToggleGroup", [Styled]),
    ("Pagination", [Styled]),
    ("Combobox", [Styled]),
    ("CommandPalette", [Styled]),
    ("DataTable", [Styled]),
    ("TreeView", [Styled]),
  ]
  for row in expected {
    let (name, impls) = row
    match reg.get(name) {
      Some(entry) => assert_eq(entry.impls.declared(), impls)
      None => fail("missing built-in " + name)
    }
  }
  let design = @skin.default_skin()
  let env = KitEnv::new(
    design,
    reg,
    @spec.AgentRegistry::new(),
    binding=BindingPolicy::system(),
  )
  assert_eq(env.validate(), Err(MissingImpl("Dialog", System)))
  let ok = KitEnv::new(
    design,
    reg,
    @spec.AgentRegistry::new(),
    binding=BindingPolicy::system()
      .with_override("Dialog", Styled)
      .with_override("SegmentedControl", Styled)
      .with_override("StepperControl", Styled)
      .with_override("NumberInput", Styled)
      .with_override("SecureField", Styled)
      .with_override("OtpInput", Styled)
      .with_override("CalendarGrid", Styled)
      .with_override("DatePicker", Styled)
      .with_override("TimeField", Styled)
      .with_override("ColorPicker", Styled)
      .with_override("EmojiPicker", Styled)
      .with_override("AlertDialog", Styled)
      .with_override("TerminalView", Styled)
      .with_override("Carousel", Styled)
      .with_override("CollapsingHeader", Styled)
      .with_override("HoverCard", Styled)
      .with_override("MenuBar", Styled)
      .with_override("ObjectInspector", Styled)
      .with_override("Collapsible", Styled)
      .with_override("NumberRoller", Styled)
      .with_override("Card", Styled)
      .with_override("AspectRatioBox", Styled)
      .with_override("Popover", Styled)
      .with_override("Tooltip", Styled)
      .with_override("Checkbox", Styled)
      .with_override("RadioGroup", Styled)
      .with_override("TextArea", Styled)
      .with_override("ToggleGroup", Styled)
      .with_override("Pagination", Styled)
      .with_override("Combobox", Styled)
      .with_override("CommandPalette", Styled)
      .with_override("DataTable", Styled)
      .with_override("TreeView", Styled),
  )
  assert_true(ok.validate() is Ok(_))
}

///|
test "P2.5: registry slot part keys are in the SkinCore required list" {
  for s in @UiKitAuthoring.builtin_registry().specs() {
    for slot in s.slots {
      if !@skin.is_required_part_key(slot.part_key) {
        fail(s.js_name + "." + slot.name + "=" + slot.part_key)
      }
    }
  }
}

///|
async test "P2.5: a minimal app constructs at most the Default skin (no ambient, no unused skins)" {
  let skins_before = @skin.skins_constructed_count()
  let designs_before = @skin.designs_composed_count()
  let sig = @Reactive.Signal::new(false)
  let env = @UiKitAuthoring.builtin_env(@skin.default_skin())
  let model = app_model(@UiKitAuthoring.KitEnvRef::new(env), sig, sig)
  let root = @UiTesting.mount_test_root(make_app_comp(model), ())
  root.settle()
  assert_true(root.html().contains("data-slot"))
  root.dispose()
  // Default is built once per process and cached; nothing else is built.
  assert_true(@skin.skins_constructed_count() - skins_before <= 1)
  assert_true(@skin.designs_composed_count() - designs_before <= 1)
}

///|
async test "0.7.23: cache_view typed component renders 1x on mount, 0x on equal props, 1x on changed props, and updates on Signal/skin" {
  let renders = Ref(0)
  let count_sig = @Reactive.Signal::new(0)
  let props_key : @Ui.SlotKey[String] = @Ui.SlotKey::new()
  let def = @UiKitAuthoring.define_component_with_key(
    @spec.badge_spec(),
    fn(_env, props_of, _reg) {
      fn(_h, env2, _props) {
        renders.val += 1
        let p = props_of()
        let v = count_sig.get()
        @Ui.ViewBuilder::make("ui:label").text_child(
          "\{env2.skin.get().name}:\{p}:\{v}",
        )
      }
    },
    props_key,
    props_eq=fn(a, b) { a == b },
    cache_view=true,
  )
  let reg = @UiKitAuthoring.ComponentRegistry::new()
  ignore(reg.add(def))
  let env_ref = @UiKitAuthoring.KitEnvRef::new(
    @UiKitAuthoring.KitEnv::new(
      @skin.default_skin(),
      reg,
      @spec.AgentRegistry::new(),
    ),
  )
  let comp : @Ui.UiComp[Unit, (String, Int32), (String, Int32), @Ui.NoEnv] = @Ui.UiComp::make(
    "TypedCacheHostApp",
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
    init=fn(ctx) { ctx.set(("A", 0)) },
    update=fn(ctx, msg) { ctx.set(msg) },
    view=fn(h, st) {
      @Ui.ViewBuilder::make("ui:vstack").children([
        h.text("parent:\{st.1}"),
        @UiKitAuthoring.mount_component(
          h,
          reg.get("Badge").unwrap(),
          props_key,
          st.0,
          key="b",
        ),
      ])
    },
  )
  let root = @UiTesting.mount_test_root(comp, ())
  root.settle()
  assert_eq(renders.val, 1)
  assert_true(root.text().contains(":A:0"))
  // Parent re-render with equal prop "A": 0 renders of typed entry.
  root.send(("A", 1))
  root.settle()
  assert_eq(renders.val, 1)
  // Parent re-render with changed prop "B": 1 render of typed entry.
  root.send(("B", 2))
  root.settle()
  assert_eq(renders.val, 2)
  assert_true(root.text().contains(":B:0"))
  // Internal Signal update: 1 render of typed entry, reflects latest value.
  ignore(count_sig.set(9))
  root.settle()
  assert_eq(renders.val, 3)
  assert_true(root.text().contains(":B:9"))
  // Skin update: 1 render of typed entry.
  ignore(
    env_ref.env().unwrap().skin.set(
      custom_design("custom-shadcn", "shadcn-marker"),
    ),
  )
  root.settle()
  assert_eq(renders.val, 4)
  assert_true(root.text().contains("custom-shadcn:B:9"))
  root.dispose()
}

///|
test "0.7.25: cache_view=false Dialog under synchronous on_dirty flush does not loop infinitely" {
  let open_sig = @Reactive.Signal::new(false)
  let env = @UiKitAuthoring.builtin_env(@skin.default_skin())
  let env_ref = @UiKitAuthoring.KitEnvRef::new(env)
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "SyncDirtyDialogHost",
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _ : Unit) { ctx.set(()) },
    view=fn(h, _) {
      h
      .el("ui:vstack")
      .children([
        @UiKitAuthoring.dialog(
          h,
          h.text("Hello"),
          open=open_sig,
          testid="sync-dlg",
        ),
      ])
    },
  )
  let rt = @Ui.RuntimeContext::new()
  let renders = Ref(0)
  let flushing = Ref(false)
  let tree_box : Ref[@Ui.MountedTree[Unit, Unit]?] = Ref(None)
  rt.set_on_dirty(fn() {
    if flushing.val {
      return
    }
    flushing.val = true
    match tree_box.val {
      Some(t) => {
        renders.val += 1
        if renders.val >= 20 {
          abort("render loop detected")
        }
        ignore(t.render())
      }
      None => ()
    }
    flushing.val = false
  })
  let tree = @Ui.MountedTree::mount(comp, (), rt)
  tree_box.val = Some(tree)
  ignore(tree.render())
  ignore(open_sig.set(true))
  ignore(open_sig.set(false))
  assert_true(renders.val <= 6)
  tree.dispose()
}

///|
priv enum HudSlotMsg {
  HudClicked
  SetBadge(String)
}

///|
async test "BagCtx::slot and mount_bag_named_slots project Mode 3 named slots with event bubbling and re-renders" {
  let spec : @spec.ComponentSpec = {
    name: "acme::SlotScanner",
    js_name: "acme:SlotScanner",
    meta: @spec.ComponentMeta::new(role="region"),
    layer: Core,
    slots: [@spec.SlotSpec::new("hud", part_key="dialog.panel")],
    props: [@spec.PropSpec::value("show_hud", ty=Bool)],
    events: [],
    actions: [],
  }
  let def = @UiKitAuthoring.define_bag_component(spec, fn(c) {
    let hud_nodes : Array[@Ui.ViewNode[@UiKitAuthoring.Silent, @Ui.NoEnv]] = if c.has_slot(
        "hud",
      ) &&
      c.bool("show_hud", default=true) {
      [c.slot_or_empty("hud")]
    } else {
      []
    }
    @Ui.ViewBuilder::make("ui:zstack")
    .prop_str("testid", "scanner-zstack")
    .children([
      @Ui.ViewBuilder::make("ui:custom:camera_preview").to_node(),
      @Ui.ViewBuilder::make("ui:vstack")
      .prop_str("testid", "scanner-hud-wrap")
      .children(hud_nodes),
    ])
  })
  let reg = @UiKitAuthoring.ComponentRegistry::new()
  assert_true(reg.add(def) is Ok(_))
  let entry = reg.get("acme:SlotScanner").unwrap()
  let env_ref = @UiKitAuthoring.KitEnvRef::new(
    @UiKitAuthoring.KitEnv::new(
      @skin.default_skin(),
      reg,
      @spec.AgentRegistry::new(),
    ),
  )
  let hud_clicks = Ref(0)
  let comp : @Ui.UiComp[Unit, String, HudSlotMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "HudSlotApp",
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
    init=fn(ctx) { ctx.set("HUD-v1") },
    update=fn(ctx, msg) {
      match msg {
        HudClicked => {
          hud_clicks.val += 1
          ctx.set(ctx.model())
        }
        SetBadge(next) => ctx.set(next)
      }
    },
    view=fn(h, label) {
      @UiKitAuthoring.mount_bag_named_slots(
        h,
        "acme:SlotScanner",
        entry,
        @UiKitAuthoring.BagProps::new(
          @spec.PropBag::of([("show_hud", Bool(true))]),
        ),
        [
          (
            "hud",
            @Ui.ViewBuilder::make("ui:button")
            .attr("data-testid", "hud-btn")
            .prop_str("testid", "hud-btn")
            .on_ex("click", fn(_) { Some(HudClicked) })
            .text_child(label),
          ),
        ],
      )
    },
  )
  let root = @UiTesting.mount_test_root(comp, ())
  root.settle()
  assert_true(root.text().contains("HUD-v1"))
  root.fire(@UiTesting.Locator::test_id("hud-btn"), "click")
  root.settle()
  assert_eq(hud_clicks.val, 1)
  root.send(SetBadge("HUD-v2"))
  root.settle()
  assert_true(root.text().contains("HUD-v2"))
  root.dispose()
}

///|
async test "SlotSpec::unstyled bypasses part_key validation and BagCtx typed extractors decode props" {
  let design = @skin.default_skin()
  let unstyled_spec : @spec.ComponentSpec = {
    name: "acme::CustomCanvas",
    js_name: "acme:CustomCanvas",
    meta: @spec.ComponentMeta::new(role="region"),
    layer: Core,
    slots: [@spec.SlotSpec::unstyled("canvas", role="img")],
    props: [
      @spec.PropSpec::value("fps", ty=Int),
      @spec.PropSpec::value("tags", ty=Text),
      @spec.PropSpec::value("opts", ty=Text),
      @spec.PropSpec::value("cfg", ty=Text),
    ],
    events: [],
    actions: [],
  }
  let seen = Ref("")
  let unstyled_def = @UiKitAuthoring.define_bag_component(unstyled_spec, fn(c) {
    let fps = c.int("fps", default=30)
    let tags = c.str_array("tags").join("|")
    let pairs = c.pairs("opts").map(fn(p) { "\{p.0}=\{p.1}" }).join(",")
    let cfg_ok = match c.json("cfg") {
      Some(Object(m)) =>
        match m.get("hi") {
          Some(True) => "true"
          _ => "false"
        }
      _ => "none"
    }
    seen.val = "\{fps};\{tags};\{pairs};\{cfg_ok}"
    @Ui.ViewBuilder::make("ui:label").prop_str("text", seen.val).to_node()
  })
  let reg = @UiKitAuthoring.ComponentRegistry::new()
  assert_true(reg.add(unstyled_def) is Ok(_))
  let env = @UiKitAuthoring.KitEnv::new(design, reg, @spec.AgentRegistry::new())
  assert_true(env.validate() is Ok(_))

  // SlotSpec::new("bad", part_key="") without unstyled=true still rejects UnknownPartKey.
  let empty_part_spec = {
    ..unstyled_spec,
    name: "acme::EmptyPart",
    js_name: "acme:EmptyPart",
    slots: [@spec.SlotSpec::new("bad", part_key="")],
  }
  let empty_def = @UiKitAuthoring.define_bag_component(empty_part_spec, fn(_) {
    @Ui.ViewNode::empty()
  })
  assert_true(reg.add(empty_def) is Err(UnknownPartKey(_)))

  let env_ref = @UiKitAuthoring.KitEnvRef::new(env)
  let entry = reg.get("acme:CustomCanvas").unwrap()
  let comp : @Ui.UiComp[Unit, Unit, @UiKitAuthoring.Silent, @Ui.NoEnv] = @Ui.UiComp::make(
    "UnstyledHost",
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _m) { ctx.set(()) },
    view=fn(h, _) {
      @UiKitAuthoring.mount_bag(
        h,
        entry,
        @UiKitAuthoring.BagProps::new(
          @spec.PropBag::of([
            ("fps", Str("60")),
            ("tags", Str("[\"hdr\",\"ai\"]")),
            ("opts", Str("[[\"a\",\"Alpha\"],[\"b\",\"Beta\"]]")),
            ("cfg", Str("{\"hi\":true}")),
          ]),
        ),
      )
    },
  )
  let root = @UiTesting.mount_test_root(comp, ())
  root.settle()
  assert_eq(seen.val, "60;hdr|ai;a=Alpha,b=Beta;true")
  root.dispose()
}
