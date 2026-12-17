///|
fn dup_counter_comp() -> @Ui.UiEmitComp[Unit, Int32, String, String, @Ui.NoEnv] {
  @Ui.UiEmitComp::make(
    "DupCounter",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _msg) { ctx.set(ctx.model() + 1).emit("clicked") },
    view=fn(h, count) {
      h
      .el("button")
      .on_click("inc")
      .text_child(h.id("c") + ":" + count.to_string())
    },
  )
}

///|
test "duplicate unkeyed child_on siblings get distinct instance_paths and independent state" {
  let counter = dup_counter_comp()
  let parent : @Ui.UiComp[Unit, Unit, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "DupParent",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(ctx.model()) },
    view=fn(h, _) {
      h
      .el("div")
      .children([
        h.child_on(counter, (), on_emit=fn(ev) { Some(ev) }),
        h.child_on(counter, (), on_emit=fn(ev) { Some(ev) }),
      ])
    },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  let before = extract_text(tree.render())
  // First occurrence keeps the declared (empty) key; the duplicate receives
  // the positional `#2` suffix in its instance_path (observable via h.id()).
  assert_true(before.contains("root/DupCounter[]-c:0"))
  assert_true(before.contains("root/DupCounter[#2]-c:0"))
  // Clicking the first child increments only its own model.
  assert_true(fire_first_button(tree.render()))
  let after_first = extract_text(tree.render())
  assert_true(after_first.contains("root/DupCounter[]-c:1"))
  assert_true(after_first.contains("root/DupCounter[#2]-c:0"))
  assert_false(after_first.contains("root/DupCounter[#2]-c:1"))
  // Positional identity is stable across re-renders (no remount/reset).
  assert_eq(extract_text(tree.render()), after_first)
  tree.dispose()
}

///|
test "child_on reconciliation updates on_emit to the latest closure" {
  let counter = dup_counter_comp()
  // Model: (generation captured by the on_emit closure, received log)
  let parent : @Ui.UiComp[Unit, (Int32, Array[String]), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "EmitParent",
    init=fn(ctx) { ctx.set((0, [])) },
    update=fn(ctx, msg) {
      let (gen, log) = ctx.model()
      if msg == "bump" {
        ctx.set((gen + 1, log))
      } else if msg.has_prefix("child:") {
        let next_log = log.copy()
        next_log.push(msg)
        ctx.set((gen, next_log))
      } else {
        ctx.set((gen, log))
      }
    },
    view=fn(h, st) {
      let gen = st.0
      h.child_on(counter, (), on_emit=fn(ev) {
        Some("child:g" + gen.to_string() + ":" + ev)
      })
    },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  // First mount captures the generation-0 closure.
  assert_true(fire_first_button(tree.render()))
  assert_eq(tree.model().1, ["child:g0:clicked"])
  // Parent re-renders with a NEW on_emit closure (generation 1); the existing
  // child instance must receive the updated handler, not the mount-time one.
  tree.send("bump")
  let rerendered = tree.render()
  assert_true(fire_first_button(rerendered))
  assert_eq(tree.model().1, ["child:g0:clicked", "child:g1:clicked"])
  tree.dispose()
}

///|
test "ViewNode::forget_env erases the phantom requirement with output unchanged" {
  let node : @Ui.ViewNode[String, @Ui.Provided[String]] = @Ui.ViewNode::text(
    "hello",
  )
  let erased : @Ui.ViewNode[String, @Ui.NoEnv] = node.forget_env()
  assert_eq(erased.text_of(), "hello")
  assert_eq(erased.text_of(), node.text_of())
  let rich : @Ui.ViewNode[String, @Ui.Provided[String]] = @Ui.ViewNode::fragment([
      @Ui.ViewNode::text("a"),
      @Ui.ViewNode::text("b"),
    ],
  )
  assert_eq(rich.forget_env().text_of(), "ab")
}

///|
test "bound child emissions during mounting are deferred until all bound children mount" {
  let inits = Ref(0)
  let emitter : @Ui.UiEmitComp[String, Int32, String, String, @Ui.NoEnv] = @Ui.UiEmitComp::make(
    "DeferredEmitter",
    init=fn(ctx) {
      inits.val += 1
      ctx.set(0).emit("init:" + ctx.props())
    },
    update=fn(ctx, _msg) { ctx.set(ctx.model() + 1) },
    view=fn(h, m) {
      h
      .el("button")
      .on_click("click")
      .text_child(h.props() + "=" + m.to_string())
    },
  )
  // Model: (bound keys, received log) — keys must stay separate from the
  // log, or every dispatched init message would look like a new bound key.
  let many_slot : @Ui.BoundChildManySlot[
    Unit,
    (Array[String], Array[String]),
    String,
    @Ui.NoEnv,
  ] = emitter.bind_child_many(
    "deferred-panes",
    keys=fn(st, _p) { st.0 },
    props=fn(_st, _p, k) { k },
    on_emit=fn(ev, key) { Some(key + "->" + ev) },
  )
  let host : @Ui.UiComp[Unit, (Array[String], Array[String]), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "DeferredHost",
    init=fn(ctx) { ctx.set((["a", "b"], [])) },
    update=fn(ctx, msg) {
      let (keys, log0) = ctx.model()
      let log = log0.copy()
      // Record how many bound children had mounted when this message was
      // dispatched: deferred init emissions flush only after the whole
      // `sync_bound_children` pass, so both must already be mounted (@2).
      log.push(msg + "@" + inits.val.to_string())
      ctx.set((keys, log))
    },
    children=[many_slot.decl()],
    view=fn(h, st) { many_slot.place(h, st.0[0]) },
  )
  let tree = @Ui.MountedTree::mount(host, (), @Ui.RuntimeContext::new())
  assert_eq(inits.val, 2)
  assert_eq(tree.model().1, ["a->init:a@2", "b->init:b@2"])
  assert_eq(extract_text(tree.render()), "a=0")
  tree.dispose()
}

///|
test "feature_on reconciliation updates on_emit through to_emit_layer re-bridging" {
  let picker_feat : @Ui.Feature[Unit, String] = @Ui.Feature::make(
    "RefreshPicker",
  )
  let picker_impl = dup_counter_comp()
  // Model: (generation captured by the on_emit closure, received log)
  let parent : @Ui.UiComp[Unit, (Int32, Array[String]), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "FeatureEmitParent",
    init=fn(ctx) { ctx.set((0, [])) },
    update=fn(ctx, msg) {
      let (gen, log) = ctx.model()
      if msg == "bump" {
        ctx.set((gen + 1, log))
      } else {
        let next_log = log.copy()
        next_log.push(msg)
        ctx.set((gen, next_log))
      }
    },
    view=fn(h, st) {
      let gen = st.0
      h.feature_on(picker_feat, (), on_emit=fn(ev) {
        Some("child:g" + gen.to_string() + ":" + ev)
      })
    },
  )
  let provided = parent.provide(picker_feat.to_emit_layer(picker_impl))
  let tree = @Ui.MountedTree::mount(provided, (), @Ui.RuntimeContext::new())
  assert_true(fire_first_button(tree.render()))
  assert_eq(tree.model().1, ["child:g0:clicked"])
  // Parent re-renders with a NEW on_emit closure (generation 1); the feature
  // instance must be re-bridged onto it, not keep the mount-time handler.
  tree.send("bump")
  let rerendered = tree.render()
  assert_true(fire_first_button(rerendered))
  assert_eq(tree.model().1, ["child:g0:clicked", "child:g1:clicked"])
  tree.dispose()
}

///|
test "forget_env subtree still resolves ancestor feature capability under the same ancestors" {
  let erase_feat : @Ui.Feature[String, String] = @Ui.Feature::make(
    "ErasePicker",
  )
  let erase_impl : @Ui.UiEmitComp[String, Int32, String, String, @Ui.NoEnv] = @Ui.UiEmitComp::make(
    "EraseImpl",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _msg) { ctx.emit("picked:" + ctx.props()) },
    view=fn(h, _m) {
      h.el("button").on_click("pick").text_child("pick-" + h.props())
    },
  )
  let parent : @Ui.UiComp[Unit, Array[String], String, @Ui.NoEnv] = @Ui.UiComp::make(
    "EraseParent",
    init=fn(ctx) { ctx.set([]) },
    update=fn(ctx, msg) {
      let log = ctx.model().copy()
      log.push(msg)
      ctx.set(log)
    },
    view=fn(h, _) {
      // Erase the feature requirement, then place the subtree back under
      // the same ancestors (same parent mount / RuntimeContext layer) that
      // provide the feature implementation.
      let feat_node : @Ui.ViewNode[String, @Ui.Provided[String]] = h.feature_on(
        erase_feat,
        "hello",
        on_emit=fn(ev) { Some(ev) },
        fallback=() => h.text("NO_FEAT"),
      )
      let erased : @Ui.ViewNode[String, @Ui.NoEnv] = feat_node.forget_env()
      erased.relax()
    },
  )
  let provided = parent.provide(erase_feat.to_emit_layer(erase_impl))
  let tree = @Ui.MountedTree::mount(provided, (), @Ui.RuntimeContext::new())
  let rendered = tree.render()
  // Real capability resolution: the feature handler from the ancestor layer
  // mounts the impl (button), rather than rendering the fallback.
  let rendered_text = extract_text(rendered)
  assert_true(rendered_text.contains("pick-hello"))
  assert_false(rendered_text.contains("NO_FEAT"))
  assert_true(fire_first_button(rendered))
  assert_eq(tree.model(), ["picked:hello"])
  tree.dispose()
}

///|
fn switch_like_comp() -> @Ui.UiEmitComp[Unit, Int32, String, String, @Ui.NoEnv] {
  @Ui.UiEmitComp::make(
    "Switch",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _msg) { ctx.set(ctx.model() + 1) },
    view=fn(h, count) {
      h
      .el("button")
      .on_click("toggle")
      .text_child(h.id("s") + ":" + count.to_string())
    },
  )
}

///|
test "content-slot children get instance_paths under the reconciling host, not the constructing outer h" {
  let switch_comp = switch_like_comp()
  // Host-like wrapper (Dialog stand-in): renders its content prop verbatim.
  // The content subtree is built by the OUTER component's view with the
  // outer `h` (simulating `content_slot` packing), so at construction time
  // the Switch nodes capture `root` as their parent path. Reconciliation
  // happens inside the host's render pass, and the host's path must win.
  let dialog : @Ui.UiComp[
    @Ui.ViewNode[String, @Ui.NoEnv],
    Unit,
    String,
    @Ui.NoEnv,
  ] = @Ui.UiComp::make(
    "Dialog",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(ctx.model()) },
    view=fn(h, _) { h.el("section").children([h.props()]) },
  )
  let parent : @Ui.UiComp[Unit, Unit, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "OuterParent",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(ctx.model()) },
    view=fn(h, _) {
      let content = @Ui.ViewNode::fragment([
        h.child_on(switch_comp, (), on_emit=fn(ev) { Some(ev) }),
        h.child_on(switch_comp, (), on_emit=fn(ev) { Some(ev) }),
      ])
      h
      .el("div")
      .children([
        h.child_on(switch_comp, (), on_emit=fn(ev) { Some(ev) }),
        h.child_on(switch_comp, (), on_emit=fn(ev) { Some(ev) }),
        h.child(dialog, content),
      ])
    },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  let text = extract_text(tree.render())
  // Outer two at root scope (`#2` positional suffix on the duplicate)...
  assert_true(text.contains("root/Switch[]-s:0"))
  assert_true(text.contains("root/Switch[#2]-s:0"))
  // ...inner two nested under the reconciling host's path, with their own
  // positional suffixes — no collision with the outer pair.
  assert_true(text.contains("root/Dialog[]/Switch[]-s:0"))
  assert_true(text.contains("root/Dialog[]/Switch[#2]-s:0"))
  assert_false(text.contains("root/Switch[#3]"))
  tree.dispose()
}

///|
test "same comp_name+key with a different props type remounts fresh when the existing comp opted in (remount_on_props_mismatch)" {
  let comp_a : @Ui.UiComp[String, Int32, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "SwapComp",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _msg) { ctx.set(ctx.model() + 1) },
    view=fn(h, count) {
      h
      .el("button")
      .on_click("inc")
      .text_child("A:" + h.props() + "=" + count.to_string())
    },
    remount_on_props_mismatch=true,
  )
  let comp_b : @Ui.UiComp[Int32, Int32, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "SwapComp",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _msg) { ctx.set(ctx.model() + 1) },
    view=fn(h, count) {
      h
      .el("button")
      .on_click("inc")
      .text_child("B:" + h.props().to_string() + "=" + count.to_string())
    },
    remount_on_props_mismatch=true,
  )
  let parent : @Ui.UiComp[Unit, Bool, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "SwapParent",
    init=fn(ctx) { ctx.set(false) },
    update=fn(ctx, msg) {
      ctx.set(if msg == "swap" { true } else { ctx.model() })
    },
    view=fn(h, swapped) {
      if swapped {
        h.child(comp_b, 42)
      } else {
        h.child(comp_a, "hello")
      }
    },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  assert_true(extract_text(tree.render()).contains("A:hello=0"))
  // Give the A instance observable state that a stale keep-alive would retain.
  assert_true(fire_first_button(tree.render()))
  assert_true(extract_text(tree.render()).contains("A:hello=1"))
  // Same comp_name ("SwapComp") + same key (""), different props type/slot:
  // unpack into the old instance fails, so it must be disposed and B mounted
  // fresh with the new props and its own initial model.
  tree.send("swap")
  let after = extract_text(tree.render())
  assert_true(after.contains("B:42=0"))
  assert_false(after.contains("A:hello"))
  assert_true(fire_first_button(tree.render()))
  assert_true(extract_text(tree.render()).contains("B:42=1"))
  tree.dispose()
}

///|
/// `reactive_dyn`/`reactive_scoped`-style helper: mints a brand-new
/// `UiEmitComp` (hence a brand-new `props_slot`) on every call, exactly
/// like `UiKitReactive`'s helpers do per parent render. `builds` counts
/// how many times a mounted instance's `init` has run.
fn fresh_dyn_comp(
  builds : Ref[Int32],
  opt_in : Bool,
) -> @Ui.UiEmitComp[Unit, Int32, String, String, @Ui.NoEnv] {
  @Ui.UiEmitComp::make(
    "FreshDyn",
    init=fn(ctx) {
      builds.val += 1
      ctx.set(0)
    },
    update=fn(ctx, _msg) { ctx.set(ctx.model() + 1) },
    view=fn(h, count) {
      h.el("button").on_click("inc").text_child("freshdyn=" + count.to_string())
    },
    remount_on_props_mismatch=opt_in,
  )
}

///|
fn fresh_dyn_parent(
  builds : Ref[Int32],
  opt_in : Bool,
) -> @Ui.UiComp[Unit, Int32, String, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "FreshDynParent",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) {
      if msg == "tick" {
        ctx.set(ctx.model() + 1)
      } else {
        ctx.set(ctx.model())
      }
    },
    view=fn(h, _tick) {
      // A fresh comp (new props_slot) on every parent render.
      let comp = fresh_dyn_comp(builds, opt_in)
      h.child_on(comp, (), on_emit=fn(_ev) { None })
    },
  )
}

///|
test "create-component-per-render pattern stays stable by default: init runs once, state preserved across parent re-renders" {
  let builds : Ref[Int32] = Ref(0)
  let parent = fresh_dyn_parent(builds, false)
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  assert_true(extract_text(tree.render()).contains("freshdyn=0"))
  assert_eq(builds.val, 1)
  // Give the child internal state a remount would lose.
  assert_true(fire_first_button(tree.render()))
  assert_true(extract_text(tree.render()).contains("freshdyn=1"))
  // Three parent re-renders, each minting a fresh comp/props_slot. With
  // the default (no opt-in), unpack failure must keep the existing
  // instance: init does not re-run and internal state survives.
  for _ in 0..<3 {
    tree.send("tick")
    ignore(extract_text(tree.render()))
  }
  assert_eq(builds.val, 1)
  assert_true(extract_text(tree.render()).contains("freshdyn=1"))
  tree.dispose()
}

///|
test "create-component-per-render pattern with remount_on_props_mismatch=true remounts on every parent re-render" {
  let builds : Ref[Int32] = Ref(0)
  let parent = fresh_dyn_parent(builds, true)
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  let first = tree.render()
  assert_true(extract_text(first).contains("freshdyn=0"))
  assert_eq(builds.val, 1)
  // Give the child internal state. NOTE: under opt-in every further
  // `tree.render()` remounts, so reuse this captured render for the
  // click instead of rendering again.
  assert_true(fire_first_button(first))
  // Opted in: the next parent render mints a fresh comp whose props
  // fail to unpack into the existing instance, so it is disposed and
  // remounted — init re-runs and the internal count resets to 0
  // (a retained instance would still show freshdyn=1).
  tree.send("tick")
  let second = tree.render()
  assert_true(extract_text(second).contains("freshdyn=0"))
  assert_eq(builds.val, 2)
  tree.send("tick")
  ignore(extract_text(tree.render()))
  assert_eq(builds.val, 3)
  tree.dispose()
}

///|
/// Emitting variant of the create-component-per-render helper above: mints
/// a brand-new `UiEmitComp` (new `props_slot` AND `ev_slot`) on every call,
/// and emits `"clicked"` on click so parent `on_emit` delivery is observable.
fn fresh_dyn_emitter(
  builds : Ref[Int32],
  opt_in : Bool,
) -> @Ui.UiEmitComp[Unit, Int32, String, String, @Ui.NoEnv] {
  @Ui.UiEmitComp::make(
    "FreshDynEmitter",
    init=fn(ctx) {
      builds.val += 1
      ctx.set(0)
    },
    update=fn(ctx, _msg) { ctx.set(ctx.model() + 1).emit("clicked") },
    view=fn(h, count) {
      h
      .el("button")
      .on_click("inc")
      .text_child("freshdynemit=" + count.to_string())
    },
    remount_on_props_mismatch=opt_in,
  )
}

///|
/// B4 regression: a fresh emitting comp per parent render with DEFAULT
/// flags. Each fresh comp carries a new `props_slot`, so reconciliation
/// retains the mount-time instance; it must also retain the mount-time
/// emit handler. Installing the new wrapper (which unpacks with the new
/// comp's fresh `ev_slot`) on the retained instance — which packs events
/// with the mount-time `ev_slot` — silently dropped every event.
test "fresh-comp-per-render emitter (default flags) still delivers events after parent re-renders (B4)" {
  let builds : Ref[Int32] = Ref(0)
  // Model: (generation captured by the on_emit closure, received log)
  let parent : @Ui.UiComp[Unit, (Int32, Array[String]), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "FreshDynEmitParent",
    init=fn(ctx) { ctx.set((0, [])) },
    update=fn(ctx, msg) {
      let (gen, log) = ctx.model()
      if msg == "tick" {
        ctx.set((gen + 1, log))
      } else if msg.has_prefix("child:") {
        let next_log = log.copy()
        next_log.push(msg)
        ctx.set((gen, next_log))
      } else {
        ctx.set((gen, log))
      }
    },
    view=fn(h, st) {
      let gen = st.0
      // A fresh emitting comp (new props/ev slots) on every parent render.
      let comp = fresh_dyn_emitter(builds, false)
      h.child_on(comp, (), on_emit=fn(ev) {
        Some("child:g" + gen.to_string() + ":" + ev)
      })
    },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  assert_true(extract_text(tree.render()).contains("freshdynemit=0"))
  assert_eq(builds.val, 1)
  // Three parent re-renders, each minting a fresh comp. The retained
  // instance must keep init having run exactly once.
  let mut rendered = tree.render()
  for _ in 0..<3 {
    tree.send("tick")
    rendered = tree.render()
  }
  assert_eq(builds.val, 1)
  assert_true(extract_text(rendered).contains("freshdynemit=0"))
  // Click after the re-renders: the event MUST reach the parent (through
  // the mount-time on_emit closure, generation 0 — retained-emit semantics).
  assert_true(fire_first_button(rendered))
  assert_eq(tree.model().1, ["child:g0:clicked"])
  assert_eq(builds.val, 1)
  // Child internal state survived the re-renders (now incremented by click).
  assert_true(extract_text(tree.render()).contains("freshdynemit=1"))
  assert_eq(builds.val, 1)
  tree.dispose()
}

///|
/// B4 regression, spec-side opt-in: same fresh-comp-per-render emitter, but
/// only the NEW comps opt in (mount-time comp has default flags). The
/// remount decision is old-instance flag OR new-spec flag, so the tick
/// render must dispose/remount the retained instance and deliver the next
/// event through the LATEST on_emit closure.
test "fresh-comp-per-render emitter with opt-in on the new comp only remounts and reaches latest on_emit (B4)" {
  let builds : Ref[Int32] = Ref(0)
  // Model: (generation captured by the on_emit closure, received log)
  let parent : @Ui.UiComp[Unit, (Int32, Array[String]), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "FreshDynEmitOptInParent",
    init=fn(ctx) { ctx.set((0, [])) },
    update=fn(ctx, msg) {
      let (gen, log) = ctx.model()
      if msg == "tick" {
        ctx.set((gen + 1, log))
      } else if msg.has_prefix("child:") {
        let next_log = log.copy()
        next_log.push(msg)
        ctx.set((gen, next_log))
      } else {
        ctx.set((gen, log))
      }
    },
    view=fn(h, st) {
      let gen = st.0
      // Mount-time comp (gen 0) uses default flags; comps minted after the
      // first tick opt in via the spec flag only.
      let comp = fresh_dyn_emitter(builds, gen > 0)
      h.child_on(comp, (), on_emit=fn(ev) {
        Some("child:g" + gen.to_string() + ":" + ev)
      })
    },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  let first = tree.render()
  assert_true(extract_text(first).contains("freshdynemit=0"))
  assert_eq(builds.val, 1)
  // Sanity: before any tick the mount-time instance emits via gen-0 closure.
  assert_true(fire_first_button(first))
  assert_eq(tree.model().1, ["child:g0:clicked"])
  assert_true(extract_text(tree.render()).contains("freshdynemit=1"))
  // Tick: the new comp opts in (spec side only; retained instance flag is
  // false), props probe rejects, so the instance remounts fresh — init
  // re-runs and internal state resets to 0.
  tree.send("tick")
  let second = tree.render()
  assert_eq(builds.val, 2)
  assert_true(extract_text(second).contains("freshdynemit=0"))
  // The remounted instance emits through the latest (gen-1) on_emit closure.
  assert_true(fire_first_button(second))
  assert_eq(tree.model().1, ["child:g0:clicked", "child:g1:clicked"])
  assert_eq(builds.val, 2)
  tree.dispose()
}

///|
test "UiEmitComp ignores post-dispose dispatches and runs re-entrant dispatches FIFO" {
  let fire_ref : Ref[((String) -> Unit)?] = { val: None, }
  let updates : Array[String] = []
  let emits : Array[String] = []
  let fifo_child : @Ui.UiEmitComp[
    Unit,
    Array[String],
    String,
    String,
    @Ui.NoEnv,
  ] = @Ui.UiEmitComp::make(
    "FifoEmitter",
    init=fn(ctx) { ctx.set([]) },
    update=fn(ctx, msg) {
      updates.push(msg)
      let next = ctx.model().copy()
      next.push(msg)
      if msg == "outer" {
        match fire_ref.val {
          Some(fire) => fire("inner")
          None => ()
        }
      }
      ctx.set(next).emit("ev:" + msg)
    },
    view=fn(h, st) { h.el("div").text_child(st.join(",")) },
    subscriptions=fn(_m, _p) {
      [
        @Ui.SubItem::make_sync("external-fire", fn(dispatch) {
          fire_ref.val = Some(dispatch)
          fn() { () }
        }),
      ]
    },
  )
  let parent : @Ui.UiComp[Unit, Unit, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "EmitFifoParent",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, msg) {
      emits.push(msg)
      ctx.set(())
    },
    view=fn(h, _) { h.child_on(fifo_child, (), on_emit=fn(ev) { Some(ev) }) },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  ignore(tree.render())
  // Re-entrant dispatch inside update must run FIFO: "outer" finishes before "inner".
  match fire_ref.val {
    Some(fire) => fire("outer")
    None => fail("missing fire_ref")
  }
  assert_eq(updates, ["outer", "inner"])
  assert_eq(emits, ["ev:outer", "ev:inner"])
  // Stale callback invoked after dispose must not mutate or emit.
  tree.dispose()
  match fire_ref.val {
    Some(fire) => fire("after-dispose")
    None => ()
  }
  assert_eq(updates, ["outer", "inner"])
  assert_eq(emits, ["ev:outer", "ev:inner"])
}
