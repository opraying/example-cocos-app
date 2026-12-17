///|
/// Pilot component: `Button` (Styled + System impls; P2 §8). Stateless apart
/// from the press channel: `on_press` is the single callback (§3.4) shared by
/// user clicks and agent `act("press")`.

///|
/// Props of the pilot `Button`. `variant`: `"primary" | "secondary" |
/// "outline" | "ghost" | "destructive" | "danger" | "success" | "warning" |
/// "info"`; `size`: `"sm" | "md" | "lg" | "icon"`.
pub(all) struct ButtonProps {
  label : String
  variant : String
  size : String
  disabled : Bool
  class : String
  on_press : ((@spec.ActionSource) -> Unit)?
  press_msg : @Ui.Dyn?
  testid : String
}

///|
/// The one static props key for `Button`.
pub let button_props_key : @Ui.SlotKey[ButtonProps] = @Ui.SlotKey::new()

///|
/// `Button` props equality: config by `==`, callback/message excluded (§3.2).
fn button_props_eq(a : ButtonProps, b : ButtonProps) -> Bool {
  a.label == b.label &&
  a.variant == b.variant &&
  a.size == b.size &&
  a.disabled == b.disabled &&
  a.class == b.class &&
  a.testid == b.testid
}

///|
/// Drive one press through the single channel with the latest props.
/// Returns `false` (no callback) when disabled.
fn button_press(
  props_of : () -> ButtonProps,
  source : @spec.ActionSource,
) -> Bool {
  let p = props_of()
  if p.disabled {
    return false
  }
  match p.on_press {
    Some(cb) => cb(source)
    None => ()
  }
  true
}

///|
fn button_agent_hooks(props_of : () -> ButtonProps) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("label", Json::string(p.label)),
        ("variant", Json::string(p.variant)),
        ("disabled", Json::boolean(p.disabled)),
      ])
    },
    invoke=fn(action, _payload, source) {
      match action {
        "press" =>
          if button_press(props_of, source) {
            Ok(Json::null())
          } else {
            Denied("Button is disabled")
          }
        _ => InvalidAction("unsupported Button action: " + action)
      }
    },
  )
}

///|
/// Hover/press motion utilities applied to enabled Styled buttons (same as
/// the legacy `UiKit.button`).
let button_motion : String = "hover:[translate:var(--lift-x)_var(--lift-y)] active:[translate:var(--press-x)_var(--press-y)] active:[scale:var(--press-scale)]"

///|
fn button_label_key(variant : String, size : String) -> String {
  match size {
    "sm" | "lg" | "icon" => "button.label.\{variant}.\{size}"
    _ => "button.label.\{variant}"
  }
}

///|
/// `Button` setup (Styled): `row_button` root + label from the env design's
/// `button.root.<variant>.<size>` / `button.label.*` parts.
fn button_setup(
  _env : KitEnv,
  props_of : () -> ButtonProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, ButtonProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(button_agent_hooks(props_of))
  fn(_h, env2, _props) {
    let p = props_of()
    let design = env2.design()
    let base_extra = if p.disabled { "" } else { button_motion }
    let extra = if p.class.is_empty() {
      base_extra
    } else if base_extra.is_empty() {
      p.class
    } else {
      "\{base_extra} \{p.class}"
    }
    let root_cls = @skin.part_class(
      design,
      "button.root.\{p.variant}.\{p.size}",
      extra~,
    )
    let label_cls = @skin.part_class(
      design,
      button_label_key(p.variant, p.size),
    )
    let tid = if p.testid.is_empty() { None } else { Some(p.testid) }
    let mut b = slot_el(
      "ui:row_button",
      "button-root",
      root_cls,
      role="button",
      state=if p.disabled { "disabled" } else { "idle" },
      disabled=p.disabled,
      testid?=tid,
    )
    if !p.disabled {
      b = b.on_ex("click", fn(_) {
        if button_press(props_of, @spec.ActionSource::User) {
          match props_of().press_msg {
            Some(d) => Some({ fwd: Some(d), })
            None => None
          }
        } else {
          None
        }
      })
    }
    b.children([
      slot_el("ui:label", "button-label", label_cls)
      .prop_str("text", p.label)
      .text_child(p.label),
    ])
  }
}

///|
/// Kit variant -> native bezel variant token understood by the host's
/// `ui:button` (`None` = default push button).
fn button_system_variant(variant : String) -> String? {
  match variant {
    "primary" | "success" | "info" => Some("accent")
    "destructive" | "danger" | "warning" => Some("destructive")
    "ghost" => Some("borderless")
    "secondary" | "outline" => Some("secondary")
    _ => None
  }
}

///|
/// `Button` setup (System): the native `ui:button` element (NSButton on
/// AppKit). Label, variant token and disabled travel as props; the native
/// control reports `click`, which goes through the same press channel.
fn button_system_setup(
  _env : KitEnv,
  props_of : () -> ButtonProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, ButtonProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(button_agent_hooks(props_of))
  fn(_h, _env2, _props) {
    let p = props_of()
    let tid = if p.testid.is_empty() { None } else { Some(p.testid) }
    let mut b = slot_el(
        "ui:button",
        "button-root",
        "",
        role="button",
        state=if p.disabled { "disabled" } else { "idle" },
        disabled=p.disabled,
        testid?=tid,
      )
      .attr("aria-label", p.label)
      .prop_str("title", p.label)
      .prop_bool("disabled", p.disabled)
    match button_system_variant(p.variant) {
      Some(v) => b = b.prop_str("variant", v)
      None => ()
    }
    if !p.disabled {
      b = b.on_ex("click", fn(_) {
        if button_press(props_of, @spec.ActionSource::User) {
          match props_of().press_msg {
            Some(d) => Some({ fwd: Some(d), })
            None => None
          }
        } else {
          None
        }
      })
    }
    b.text_child(p.label)
  }
}

///|
/// The `Button` component definition (Styled + System).
pub fn button_def() -> ComponentDef[ButtonProps] {
  define_component_with_key(
    @spec.button_spec(),
    button_setup,
    button_props_key,
    impls=[Styled, System],
    props_eq=button_props_eq,
    system_setup=button_system_setup,
    cache_view=true,
  )
}

///|
/// Thin mount function for `Button` (codegen shape, §4).
pub fn[PProps, Msg, R] button(
  h : @Ui.ViewCtx[PProps],
  label : String,
  variant~ : String = "primary",
  size~ : String = "md",
  disabled~ : Bool = false,
  on_press? : (@spec.ActionSource) -> Unit,
  on_press_msg? : Msg,
  msg_key? : @Ui.SlotKey[Msg],
  class~ : String = "",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mk = match msg_key {
    Some(k) => k
    None => @Ui.SlotKey::new()
  }
  let press_msg = match on_press_msg {
    Some(m) => Some(mk.pack(m))
    None => None
  }
  let props : ButtonProps = {
    label,
    variant,
    size,
    disabled,
    class,
    on_press,
    press_msg,
    testid,
  }
  let on_emit = if on_press_msg is Some(_) {
    Some(content_on_emit(mk))
  } else {
    None
  }
  mount_builtin(h, "Button", button_props_key, props, key?, on_emit?)
}
