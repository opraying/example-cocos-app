///|
/// Pilot component: `Switch` (Styled + System impls), following the controlled /
/// uncontrolled pattern of spec §3.2. The internal signal for the
/// uncontrolled case is created once in setup (inside the instance owner),
/// never in render (§4 N9).

///|
/// Props of the pilot `Switch`. `checked` is the controlled signal;
/// `default_checked` seeds the internal signal used when `checked` is
/// absent. `on_change` is the single callback channel (§3.4).
pub(all) struct SwitchProps {
  checked : @Reactive.Signal[Bool]?
  default_checked : Bool
  on_change : ((Bool, @spec.ActionSource) -> Unit)?
  disabled : Bool
  testid : String
}

///|
/// The one static props key for `Switch` (the codegen shape: a
/// module-level `pub let` per component). `switch_def` packs/unpacks
/// through this key, and so does the thin `switch` mount function.
pub let switch_props_key : @Ui.SlotKey[SwitchProps] = @Ui.SlotKey::new()

///|
/// `Switch` props equality: `Signal` by physical identity, config by `==`,
/// callback excluded (spec §3.2 generation rule).
fn switch_props_eq(a : SwitchProps, b : SwitchProps) -> Bool {
  let checked_eq = match (a.checked, b.checked) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  checked_eq &&
  a.default_checked == b.default_checked &&
  a.disabled == b.disabled &&
  a.testid == b.testid
}

///|
/// Current effective checked value from the latest props (controlled
/// signal when present, otherwise the uncontrolled internal signal).
fn switch_current(
  props_of : () -> SwitchProps,
  internal : @Reactive.Signal[Bool],
) -> Bool {
  let p = props_of()
  p.checked.unwrap_or(internal).peek()
}

///|
/// Drive a new checked value through the single change channel (§3.4):
/// updates the internal signal only when uncontrolled, then invokes the
/// latest `on_change` with `source`. Returns `false` (no change, no
/// callback) when disabled. User clicks and agent `act()` both go through
/// here, so their behavior cannot drift apart.
///
/// Same-value short-circuit: when `next` equals the current effective
/// checked value, nothing fires — no internal set and no `on_change`
/// invocation (`switch_apply` returns `true`, i.e. the requested value
/// already holds and agent `set_checked` reports `Ok(current)` as an
/// idempotent no-op rather than a denial). This matters on the System
/// path, where the native element reports its value on `"change"` and
/// may report the value already held, and for agent `set_checked` with
/// the current value; the Styled click path toggles, so it never
/// produces a same-value application.
fn switch_apply(
  props_of : () -> SwitchProps,
  internal : @Reactive.Signal[Bool],
  next : Bool,
  source : @spec.ActionSource,
) -> Bool {
  let latest = props_of()
  if latest.disabled {
    return false
  }
  if next == switch_current(props_of, internal) {
    return true
  }
  match latest.checked {
    Some(_) => ()
    None => ignore(internal.set(next))
  }
  match latest.on_change {
    Some(cb) => cb(next, source)
    None => ()
  }
  true
}

///|
/// Agent hooks for `Switch` (spec actions `toggle` / `set_checked`, declared
/// as typed `ActionSpec`s on the spec; the host validates the action name
/// via `ComponentSpec::action_spec` before delegating).
fn switch_agent_hooks(
  props_of : () -> SwitchProps,
  internal : @Reactive.Signal[Bool],
) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("checked", Json::boolean(switch_current(props_of, internal))),
        ("disabled", Json::boolean(p.disabled)),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "set_checked" => {
          let target : Bool? = match payload {
            True => Some(true)
            False => Some(false)
            _ => None
          }
          match target {
            Some(next) =>
              if switch_apply(props_of, internal, next, source) {
                Ok(Json::boolean(switch_current(props_of, internal)))
              } else {
                Denied("Switch is disabled")
              }
            None =>
              InvalidAction("set_checked expects a bool payload for Switch")
          }
        }
        "toggle" => {
          let next = !switch_current(props_of, internal)
          if switch_apply(props_of, internal, next, source) {
            Ok(Json::boolean(switch_current(props_of, internal)))
          } else {
            Denied("Switch is disabled")
          }
        }
        _ => InvalidAction("unsupported Switch action: " + action)
      }
    },
  )
}

///|
/// `Switch` setup (Styled): creates the uncontrolled internal signal once,
/// then renders track+thumb via `slot_el` with classes from the current
/// env design. The click handler reads the latest props through
/// `props_of()` at invocation time (never a render-captured copy).
fn switch_setup(
  _env : KitEnv,
  props_of : () -> SwitchProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, SwitchProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let initial = props_of()
  let internal = @Reactive.Graph::default_graph().signal(
    initial.default_checked,
  )
  registrar.register(switch_agent_hooks(props_of, internal))
  fn(_h, env2, _props) {
    let p = props_of()
    let design = env2.design()
    let effective = p.checked.unwrap_or(internal)
    let cur = effective.get()
    let state = if cur { "checked" } else { "unchecked" }
    let tid = if p.testid.is_empty() { None } else { Some(p.testid) }
    let track_cls = @skin.part_class(design, "switch.track") +
      (if cur { " justify-end" } else { " justify-start" })
    let thumb_cls = @skin.part_class(design, "switch.thumb")
    let a11y_label = if !p.testid.is_empty() {
      p.testid
    } else {
      "Toggle switch"
    }
    let mut b = slot_el(
        "ui:row_button",
        "switch-track",
        track_cls,
        role="switch",
        state~,
        disabled=p.disabled,
        checked=cur,
        testid?=tid,
      )
      .attr("aria-checked", if cur { "true" } else { "false" })
      .attr("aria-label", a11y_label)
    if !p.disabled {
      b = b.on_ex("click", fn(_) {
        let next = !switch_current(props_of, internal)
        ignore(switch_apply(props_of, internal, next, @spec.ActionSource::User))
        None
      })
    }
    b.children([
      slot_el("ui:vstack", "switch-thumb", thumb_cls, state~, checked=cur).to_node(),
    ])
  }
}

///|
/// `Switch` setup (System): emits the single native element
/// `ui:custom:switch` (the macOS `NSSwitch` registration behind
/// `Custom("switch")` lives in `opraying/ui-native` — a later integration
/// step; here the System impl is the element-emitting setup). Checked /
/// disabled travel as explicit bool props, and the change and agent paths
/// share `switch_apply` with the Styled impl. The native element reports
/// its new value on the single `"change"` channel (payload `checked`),
/// rather than a click-toggle derivation — required for the ui-native
/// single-channel convergence, where the native control owns the gesture
/// and reports the resulting value.
fn switch_system_setup(
  _env : KitEnv,
  props_of : () -> SwitchProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, SwitchProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let initial = props_of()
  let internal = @Reactive.Graph::default_graph().signal(
    initial.default_checked,
  )
  registrar.register(switch_agent_hooks(props_of, internal))
  fn(_h, _env2, _props) {
    let p = props_of()
    let cur = p.checked.unwrap_or(internal).get()
    let state = if cur { "checked" } else { "unchecked" }
    let tid = if p.testid.is_empty() { None } else { Some(p.testid) }
    let a11y_label = if !p.testid.is_empty() {
      p.testid
    } else {
      "Toggle switch"
    }
    let mut b = slot_el(
        "ui:custom:switch",
        "switch-track",
        "",
        role="switch",
        state~,
        disabled=p.disabled,
        checked=cur,
        testid?=tid,
      )
      .attr("aria-checked", if cur { "true" } else { "false" })
      .attr("aria-label", a11y_label)
      .prop_bool("checked", cur)
      .prop_bool("disabled", p.disabled)
    if !p.disabled {
      b = b.on_ex("change", fn(payload) {
        ignore(
          switch_apply(
            props_of,
            internal,
            payload.checked(),
            @spec.ActionSource::User,
          ),
        )
        None
      })
    }
    b.to_node()
  }
}

///|
/// The `Switch` component definition (Styled + System impls; the binding
/// in `KitEnv` selects between them without changing the component name).
pub fn switch_def() -> ComponentDef[SwitchProps] {
  define_component_with_key(
    @spec.switch_spec(),
    switch_setup,
    switch_props_key,
    impls=[Styled, System],
    props_eq=switch_props_eq,
    system_setup=switch_system_setup,
    cache_view=true,
  )
}

///|
/// A registry containing the built-in typed entries: the pilots
/// (`Button`, `Switch`, `Dialog`) plus the P6a stateful batches
/// (batch 1 inputs; batch 2 calendar/time/color/emoji).
pub fn builtin_registry() -> ComponentRegistry {
  let registry = ComponentRegistry::new()
  match registry.add(button_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Button")
  }
  match registry.add(switch_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Switch")
  }
  match registry.add(dialog_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Dialog")
  }
  match registry.add(segmented_control_def()) {
    Ok(_) => ()
    Err(_) =>
      abort(
        "UiKitAuthoring: builtin_registry failed to register SegmentedControl",
      )
  }
  match registry.add(stepper_control_def()) {
    Ok(_) => ()
    Err(_) =>
      abort(
        "UiKitAuthoring: builtin_registry failed to register StepperControl",
      )
  }
  match registry.add(number_input_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register NumberInput")
  }
  match registry.add(secure_field_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register SecureField")
  }
  match registry.add(otp_input_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register OtpInput")
  }
  match registry.add(calendar_grid_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register CalendarGrid")
  }
  match registry.add(date_picker_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register DatePicker")
  }
  match registry.add(time_field_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register TimeField")
  }
  match registry.add(color_picker_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register ColorPicker")
  }
  match registry.add(emoji_picker_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register EmojiPicker")
  }
  match registry.add(alert_dialog_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register AlertDialog")
  }
  match registry.add(terminal_view_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register TerminalView")
  }
  match registry.add(carousel_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Carousel")
  }
  match registry.add(collapsing_header_def()) {
    Ok(_) => ()
    Err(_) =>
      abort(
        "UiKitAuthoring: builtin_registry failed to register CollapsingHeader",
      )
  }
  match registry.add(hover_card_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register HoverCard")
  }
  match registry.add(menu_bar_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register MenuBar")
  }
  match registry.add(object_inspector_def()) {
    Ok(_) => ()
    Err(_) =>
      abort(
        "UiKitAuthoring: builtin_registry failed to register ObjectInspector",
      )
  }
  match registry.add(collapsible_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Collapsible")
  }
  match registry.add(number_roller_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register NumberRoller")
  }
  match registry.add(card_def()) {
    Ok(_) => ()
    Err(_) => abort("UiKitAuthoring: builtin_registry failed to register Card")
  }
  match registry.add(aspect_ratio_box_def()) {
    Ok(_) => ()
    Err(_) =>
      abort(
        "UiKitAuthoring: builtin_registry failed to register AspectRatioBox",
      )
  }
  match registry.add(popover_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Popover")
  }
  match registry.add(tooltip_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Tooltip")
  }
  match registry.add(checkbox_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Checkbox")
  }
  match registry.add(radio_group_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register RadioGroup")
  }
  match registry.add(text_area_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register TextArea")
  }
  match registry.add(toggle_group_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register ToggleGroup")
  }
  match registry.add(pagination_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Pagination")
  }
  match registry.add(combobox_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register Combobox")
  }
  match registry.add(command_palette_def()) {
    Ok(_) => ()
    Err(_) =>
      abort(
        "UiKitAuthoring: builtin_registry failed to register CommandPalette",
      )
  }
  match registry.add(data_table_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register DataTable")
  }
  match registry.add(tree_view_def()) {
    Ok(_) => ()
    Err(_) =>
      abort("UiKitAuthoring: builtin_registry failed to register TreeView")
  }
  registry
}

///|
let default_kit_env_cache : Ref[KitEnv?] = Ref(None)

///|
/// The slot-default env (§3.7 v2 "slot default = SkinCore Default base
/// env"): `builtin_env(@skin.default_skin())`, built lazily on the first
/// unprovided mount and shared afterwards. Apps that bind `kit_env_share`
/// never construct it.
pub fn default_kit_env() -> KitEnv {
  match default_kit_env_cache.val {
    Some(e) => e
    None => {
      let e = builtin_env(@skin.default_skin())
      default_kit_env_cache.val = Some(e)
      e
    }
  }
}

///|
/// A `KitEnv` over `builtin_registry()` with fresh signals/agent registry.
pub fn builtin_env(skin : @skin.Skin) -> KitEnv {
  KitEnv::new(skin, builtin_registry(), @spec.AgentRegistry::new())
}

///|
/// Thin mount function for `Switch` (the codegen shape, §4): assembles
/// `SwitchProps` from labelled arguments and mounts the registered entry.
/// Reads the env (and thus the registry + binding) from `kit_env_slot`.
pub fn[PProps, Msg, R] switch(
  h : @Ui.ViewCtx[PProps],
  checked? : @Reactive.Signal[Bool],
  default_checked~ : Bool = false,
  on_change? : (Bool, @spec.ActionSource) -> Unit,
  disabled~ : Bool = false,
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : SwitchProps = {
    checked,
    default_checked,
    on_change,
    disabled,
    testid,
  }
  mount_builtin(h, "Switch", switch_props_key, props, key?)
}
