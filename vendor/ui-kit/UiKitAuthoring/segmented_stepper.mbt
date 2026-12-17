///|
/// Stateful controlled-input entries (P6a batch 1): `SegmentedControl`
/// and `StepperControl`, migrated from `UiKitReactive` as typed registry
/// entries. Both follow the `Switch` pilot shape (§3.2): the value is a
/// caller-owned `Signal` prop, changes (user and agent) go through one
/// `apply` funnel that sets the signal and fires the single `on_change`
/// channel with its `ActionSource`, and renders re-read the latest props
/// through `props_of()` instead of render-captured copies. Visual
/// output (tags, part keys, classes, identity attrs) mirrors the
/// `UiKitReactive` originals; the difference is that classes now resolve
/// against the bound `KitEnv` design instead of the Default fallback.

///|
/// Identity used for an entry root: explicit `testid` wins, otherwise
/// the legacy `id` doubles as the testid (the `UiKitReactive`
/// `comp_with_identity` fallback the originals relied on).
fn eff_testid(id : String, testid : String) -> String {
  if !testid.is_empty() {
    testid
  } else {
    id
  }
}

///|
fn slot_testid(id : String, testid : String) -> String? {
  let eff = eff_testid(id, testid)
  if eff.is_empty() {
    None
  } else {
    Some(eff)
  }
}

///|
/// Stamp `id` (+ derived testid) on a plain builder, mirroring
/// `comp_with_identity(builder, id, None, None)`.
fn[Msg, R] with_identity(
  builder : @Ui.ViewBuilder[Msg, R],
  id : String,
) -> @Ui.ViewBuilder[Msg, R] {
  if id.is_empty() {
    builder
  } else {
    builder.attr("id", id).attr("data-testid", id).prop_str("testid", id)
  }
}

///|
fn[Msg, R] plain_row(
  class~ : String = "",
  id~ : String = "",
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = with_identity(@Ui.ViewBuilder::make("ui:hstack"), id)
  if !class.is_empty() {
    b = b.prop_str("class", class)
  }
  b.children(children)
}

///|
fn[Msg, R] plain_col(
  class~ : String = "",
  id~ : String = "",
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = with_identity(@Ui.ViewBuilder::make("ui:vstack"), id)
  if !class.is_empty() {
    b = b.prop_str("class", class)
  }
  b.children(children)
}

///|
fn[Msg, R] text_el(
  content : String,
  class~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make("ui:label").prop_str("text", content)
  if !class.is_empty() {
    b = b.prop_str("class", class)
  }
  b.text_child(content)
}

///|
fn[Msg, R] dyn_text_el(
  compute : () -> String,
  class~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make("ui:label").dyn_attr(
    "ui_prop:text", compute,
  )
  if !class.is_empty() {
    b = b.prop_str("class", class)
  }
  b.dyn_text_child(compute)
}

///|
/// `SegmentedControl` props. `selected` is the caller-owned value
/// signal (the store, as in the `UiKitReactive` original);
/// `on_change` is the single change channel.
pub(all) struct SegmentedControlProps {
  segments : Array[(String, String)]
  selected : @Reactive.Signal[String]
  on_change : ((String, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let segmented_control_props_key : @Ui.SlotKey[SegmentedControlProps] = @Ui.SlotKey::new()

///|
fn segmented_control_props_eq(
  a : SegmentedControlProps,
  b : SegmentedControlProps,
) -> Bool {
  a.segments == b.segments &&
  physical_equal(a.selected, b.selected) &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
/// The single change funnel: set the caller signal, then fire the
/// latest `on_change`. User clicks always fire (parity with the
/// `UiKitReactive` original); the agent path passes `false` for
/// `fire_same` so re-selecting the current segment is an idempotent
/// no-op that reports the current value.
fn segmented_apply(
  props_of : () -> SegmentedControlProps,
  key : String,
  source : @spec.ActionSource,
  fire_same~ : Bool,
) -> String {
  let p = props_of()
  let cur = p.selected.peek()
  if cur == key && !fire_same {
    return cur
  }
  ignore(p.selected.set(key))
  match p.on_change {
    Some(cb) => cb(key, source)
    None => ()
  }
  key
}

///|
fn segmented_agent_hooks(props_of : () -> SegmentedControlProps) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("selected", Json::string(p.selected.peek())),
        (
          "segments",
          Json::array(
            p.segments.map(fn(pair) {
              Json::array([Json::string(pair.0), Json::string(pair.1)])
            }),
          ),
        ),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "select" => {
          let target : String? = match payload {
            String(s) => Some(s)
            _ => None
          }
          match target {
            Some(key) => {
              let known = props_of().segments.any(fn(pair) { pair.0 == key })
              if !known {
                InvalidAction("unknown segment for SegmentedControl: " + key)
              } else {
                let now = segmented_apply(
                  props_of,
                  key,
                  source,
                  fire_same=false,
                )
                Ok(Json::string(now))
              }
            }
            None =>
              InvalidAction(
                "select expects a string payload for SegmentedControl",
              )
          }
        }
        _ => InvalidAction("unsupported SegmentedControl action: " + action)
      }
    },
  )
}

///|
fn segmented_control_setup(
  _env : KitEnv,
  props_of : () -> SegmentedControlProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, SegmentedControlProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(segmented_agent_hooks(props_of))
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let cur = p.selected.get()
    let nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for seg in p.segments {
      let (key, label) = seg
      let on = cur == key
      let lbl_cls = if on {
        @skin.part_class(
          design,
          "segment.label",
          extra="font-bold text-primary-foreground",
        )
      } else {
        @skin.part_class(design, "segment.label", extra="text-foreground")
      }
      let btn_cls = if on {
        @skin.part_class(
          design,
          "segment.root",
          extra="bg-primary hover:bg-primary selected:bg-primary shadow-sm",
        )
      } else {
        @skin.part_class(design, "segment.root")
      }
      let lbl = slot_el("ui:label", "segment-label", lbl_cls)
        .prop_str("text", label)
        .text_child(label)
      nodes.push(
        slot_el(
          "ui:row_button",
          "segment-root",
          btn_cls,
          role="tab",
          state=if on { "selected" } else { "idle" },
          testid="\{p.id}-\{key}",
        )
        .attr("aria-selected", if on { "true" } else { "false" })
        .on_ex("click", fn(_) {
          ignore(
            segmented_apply(
              props_of,
              key,
              @spec.ActionSource::User,
              fire_same=true,
            ),
          )
          None
        })
        .children([lbl]),
      )
    }
    slot_el(
      "ui:hstack",
      "segment-track",
      @skin.part_class(design, "segment.track"),
      role="tablist",
      testid?=slot_testid(p.id, p.testid),
    ).children(nodes)
  }
}

///|
pub fn segmented_control_def() -> ComponentDef[SegmentedControlProps] {
  define_component_with_key(
    @spec.segmented_control_spec(),
    segmented_control_setup,
    segmented_control_props_key,
    props_eq=segmented_control_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `SegmentedControl` (the codegen shape, §4).
pub fn[PProps, Msg, R] segmented_control(
  h : @Ui.ViewCtx[PProps],
  segments : Array[(String, String)],
  selected : @Reactive.Signal[String],
  on_change? : (String) -> Unit,
  id~ : String = "kit-segmented",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : SegmentedControlProps = {
    segments,
    selected,
    on_change: match on_change {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "SegmentedControl", segmented_control_props_key, props, key?)
}

///|
/// `StepperControl` props: caller-owned `value` signal plus static
/// `[min, max]`/`step` configuration and an optional leading label.
pub(all) struct StepperControlProps {
  value : @Reactive.Signal[Int32]
  min : Int32
  max : Int32
  step : Int32
  label : String
  on_change : ((Int32, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let stepper_control_props_key : @Ui.SlotKey[StepperControlProps] = @Ui.SlotKey::new()

///|
fn stepper_control_props_eq(
  a : StepperControlProps,
  b : StepperControlProps,
) -> Bool {
  physical_equal(a.value, b.value) &&
  a.min == b.min &&
  a.max == b.max &&
  a.step == b.step &&
  a.label == b.label &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
/// Clamp and apply through the single change funnel; returns the
/// clamped value now held. User clicks always fire (parity with the
/// `UiKitReactive` original, including at the bounds); the agent path
/// passes `false` for `fire_same` so an idempotent `set_value` reports
/// the current value without firing.
fn stepper_apply(
  props_of : () -> StepperControlProps,
  raw : Int32,
  source : @spec.ActionSource,
  fire_same~ : Bool,
) -> Int32 {
  let p = props_of()
  let clamped = raw.max(p.min).min(p.max)
  if clamped == p.value.peek() && !fire_same {
    return clamped
  }
  ignore(p.value.set(clamped))
  match p.on_change {
    Some(cb) => cb(clamped, source)
    None => ()
  }
  clamped
}

///|
fn stepper_agent_hooks(props_of : () -> StepperControlProps) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("value", Json::number(p.value.peek().to_double())),
        ("min", Json::number(p.min.to_double())),
        ("max", Json::number(p.max.to_double())),
        ("step", Json::number(p.step.to_double())),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "increment" => {
          let p = props_of()
          let now = stepper_apply(
            props_of,
            p.value.peek() + p.step,
            source,
            fire_same=true,
          )
          Ok(Json::number(now.to_double()))
        }
        "decrement" => {
          let p = props_of()
          let now = stepper_apply(
            props_of,
            p.value.peek() - p.step,
            source,
            fire_same=true,
          )
          Ok(Json::number(now.to_double()))
        }
        "set_value" => {
          let target : Int32? = match payload {
            Number(n, ..) => Some(n.to_int())
            _ => None
          }
          match target {
            Some(v) => {
              let now = stepper_apply(props_of, v, source, fire_same=false)
              Ok(Json::number(now.to_double()))
            }
            None =>
              InvalidAction(
                "set_value expects a number payload for StepperControl",
              )
          }
        }
        _ => InvalidAction("unsupported StepperControl action: " + action)
      }
    },
  )
}

///|
fn stepper_control_setup(
  _env : KitEnv,
  props_of : () -> StepperControlProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, StepperControlProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(stepper_agent_hooks(props_of))
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let btn_cls = @skin.part_class(design, "stepper.button")
    let dec = slot_el(
        "ui:row_button",
        "stepper-button",
        btn_cls,
        role="button",
        testid="\{p.id}-dec",
      )
      .on_ex("click", fn(_) {
        let cur = props_of()
        ignore(
          stepper_apply(
            props_of,
            cur.value.peek() - cur.step,
            @spec.ActionSource::User,
            fire_same=true,
          ),
        )
        None
      })
      .children([text_el("-", class="text-[12px] font-bold text-foreground")])
    let inc = slot_el(
        "ui:row_button",
        "stepper-button",
        btn_cls,
        role="button",
        testid="\{p.id}-inc",
      )
      .on_ex("click", fn(_) {
        let cur = props_of()
        ignore(
          stepper_apply(
            props_of,
            cur.value.peek() + cur.step,
            @spec.ActionSource::User,
            fire_same=true,
          ),
        )
        None
      })
      .children([text_el("+", class="text-[12px] font-bold text-foreground")])
    let control = slot_el(
      "ui:hstack",
      "stepper-control",
      @skin.part_class(
        design,
        "stepper.control",
        extra="items-center self-start",
      ),
      role="spinbutton",
    ).children([
      dec,
      plain_col(class="w-[1px] h-[28px] bg-border"),
      slot_el(
        "ui:vstack",
        "stepper-value-box",
        @skin.part_class(
          design,
          "stepper.valueBox",
          extra="min-w-[36px] shrink-0",
        ),
      ).children([
        slot_el(
          "ui:label",
          "stepper-value-text",
          @skin.part_class(design, "stepper.valueText"),
        )
        .dyn_attr("ui_prop:text", fn() { "\{props_of().value.get()}" })
        .dyn_text_child(fn() { "\{props_of().value.get()}" }),
      ]),
      plain_col(class="w-[1px] h-[28px] bg-border"),
      inc,
    ])
    if p.label == "" {
      slot_el(
        "ui:hstack",
        "stepper-root",
        "items-center self-start",
        testid?=slot_testid(p.id, p.testid),
      ).children([control])
    } else {
      slot_el(
        "ui:hstack",
        "stepper-root",
        "items-center gap-3 self-start",
        testid?=slot_testid(p.id, p.testid),
      ).children([
        text_el(p.label, class="text-[12px] font-semibold text-foreground"),
        control,
      ])
    }
  }
}

///|
pub fn stepper_control_def() -> ComponentDef[StepperControlProps] {
  define_component_with_key(
    @spec.stepper_control_spec(),
    stepper_control_setup,
    stepper_control_props_key,
    props_eq=stepper_control_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `StepperControl` (the codegen shape, §4).
pub fn[PProps, Msg, R] stepper_control(
  h : @Ui.ViewCtx[PProps],
  value : @Reactive.Signal[Int32],
  min~ : Int32 = 0,
  max~ : Int32 = 100,
  step~ : Int32 = 1,
  label~ : String = "",
  on_change? : (Int32) -> Unit,
  id~ : String = "kit-stepper",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : StepperControlProps = {
    value,
    min,
    max,
    step,
    label,
    on_change: match on_change {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "StepperControl", stepper_control_props_key, props, key?)
}
