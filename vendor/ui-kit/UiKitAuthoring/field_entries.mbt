///|
/// Stateful field entries (P6a batch 1, continued): `NumberInput`,
/// `SecureField`, and `OtpInput`, migrated from `UiKitReactive` as
/// typed registry entries following the `Switch` pilot shape (§3.2/§3.4).
/// The numeric helpers below are local copies of the `UiKitReactive`
/// field-input utilities (same semantics): this kernel package must not
/// import `UiKitReactive`.

///|
/// Clamp a numeric value within optional `[min, max]` bounds.
fn clamp_value(
  v : Double,
  min~ : Double? = None,
  max~ : Double? = None,
) -> Double {
  let lo = match min {
    Some(m) => if v < m { m } else { v }
    None => v
  }
  match max {
    Some(m) => if lo > m { m } else { lo }
    None => lo
  }
}

///|
/// Parse a trimmed decimal number string (optional leading `-`, digits, optional `.`).
fn parse_value_text(raw : String) -> Double? {
  let s = raw.trim().to_owned()
  if s == "" {
    return None
  }
  let mut neg = false
  let mut idx = 0
  let chars = s.to_array()
  if chars[0] == '-' {
    neg = true
    idx = 1
  } else if chars[0] == '+' {
    idx = 1
  }
  if idx >= chars.length() {
    return None
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_scale = 0.1
  let mut seen_dot = false
  let mut seen_digit = false
  while idx < chars.length() {
    let ch = chars[idx]
    if ch == '.' {
      if seen_dot {
        return None
      }
      seen_dot = true
    } else if ch >= '0' && ch <= '9' {
      seen_digit = true
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if seen_dot {
        frac_part = frac_part + d * frac_scale
        frac_scale = frac_scale * 0.1
      } else {
        int_part = int_part * 10.0 + d
      }
    } else {
      return None
    }
    idx += 1
  }
  if !seen_digit {
    return None
  }
  let total = int_part + frac_part
  Some(if neg { -total } else { total })
}

///|
/// Format a numeric value cleanly (integer form when whole, otherwise 2-decimal rounded).
fn format_value_text(v : Double) -> String {
  let rounded = v.round()
  if (v - rounded).abs() < 0.000001 {
    "\{rounded.to_int()}"
  } else {
    let scaled = (v * 100.0).round() / 100.0
    "\{scaled}"
  }
}

///|
/// `NumberInput` props: caller-owned `value` signal, optional clamp
/// bounds, step, and disabled state.
pub(all) struct NumberInputProps {
  value : @Reactive.Signal[Double]
  min : Double?
  max : Double?
  step : Double
  label : String
  disabled : Bool
  on_change : ((Double, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let number_input_props_key : @Ui.SlotKey[NumberInputProps] = @Ui.SlotKey::new()

///|
fn number_input_props_eq(a : NumberInputProps, b : NumberInputProps) -> Bool {
  physical_equal(a.value, b.value) &&
  a.min == b.min &&
  a.max == b.max &&
  a.step == b.step &&
  a.label == b.label &&
  a.disabled == b.disabled &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
/// The single change funnel: clamp, set the caller signal, fire the
/// latest `on_change`; returns the clamped value now held. Mirrors
/// `stepper_apply`'s firing rule (see `segmented_stepper.mbt`).
fn number_apply(
  props_of : () -> NumberInputProps,
  raw : Double,
  source : @spec.ActionSource,
  fire_same~ : Bool,
) -> Double {
  let p = props_of()
  let clamped = clamp_value(raw, min=p.min, max=p.max)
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
fn number_agent_hooks(props_of : () -> NumberInputProps) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("value", Json::number(p.value.peek())),
        ("disabled", Json::boolean(p.disabled)),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "increment" => {
          let p = props_of()
          if p.disabled {
            Denied("NumberInput is disabled")
          } else {
            let eff = if p.step > 0.0 { p.step } else { 1.0 }
            let now = number_apply(
              props_of,
              p.value.peek() + eff,
              source,
              fire_same=true,
            )
            Ok(Json::number(now))
          }
        }
        "decrement" => {
          let p = props_of()
          if p.disabled {
            Denied("NumberInput is disabled")
          } else {
            let eff = if p.step > 0.0 { p.step } else { 1.0 }
            let now = number_apply(
              props_of,
              p.value.peek() - eff,
              source,
              fire_same=true,
            )
            Ok(Json::number(now))
          }
        }
        "set_value" => {
          let target : Double? = match payload {
            Number(n, ..) => Some(n)
            _ => None
          }
          match target {
            Some(v) =>
              if props_of().disabled {
                Denied("NumberInput is disabled")
              } else {
                let now = number_apply(props_of, v, source, fire_same=false)
                Ok(Json::number(now))
              }
            None =>
              InvalidAction(
                "set_value expects a number payload for NumberInput",
              )
          }
        }
        _ => InvalidAction("unsupported NumberInput action: " + action)
      }
    },
  )
}

///|
fn number_input_setup(
  _env : KitEnv,
  props_of : () -> NumberInputProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, NumberInputProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(number_agent_hooks(props_of))
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let control_cls = if p.disabled {
      @skin.part_class(
        design,
        "stepper.control",
        extra="flex-row items-center w-[148px] min-w-[148px] h-[32px] rounded-(--radius-control) border border-input bg-field self-start shrink-0 opacity-40 shadow-(--shadow-raised)",
      )
    } else {
      @skin.part_class(
        design,
        "stepper.control",
        extra="flex-row items-center w-[148px] min-w-[148px] h-[32px] rounded-(--radius-control) border border-input bg-field self-start shrink-0 shadow-(--shadow-raised)",
      )
    }
    let btn_cls = @skin.part_class(
      design,
      "stepper.button",
      extra="w-[32px] h-[32px] shrink-0 bg-card hover:bg-hover items-center justify-center",
    )
    let dec = slot_el(
        "ui:row_button",
        "number-button",
        btn_cls,
        role="button",
        disabled=p.disabled,
        testid="\{p.id}-dec",
      )
      .attr("aria-label", "Decrement")
      .on_ex("click", fn(_) {
        let cur = props_of()
        let eff = if cur.step > 0.0 { cur.step } else { 1.0 }
        ignore(
          number_apply(
            props_of,
            cur.value.peek() - eff,
            @spec.ActionSource::User,
            fire_same=true,
          ),
        )
        None
      })
      .children([text_el("-", class="text-[12px] font-bold text-foreground")])
    let inc = slot_el(
        "ui:row_button",
        "number-button",
        btn_cls,
        role="button",
        disabled=p.disabled,
        testid="\{p.id}-inc",
      )
      .attr("aria-label", "Increment")
      .on_ex("click", fn(_) {
        let cur = props_of()
        let eff = if cur.step > 0.0 { cur.step } else { 1.0 }
        ignore(
          number_apply(
            props_of,
            cur.value.peek() + eff,
            @spec.ActionSource::User,
            fire_same=true,
          ),
        )
        None
      })
      .children([text_el("+", class="text-[12px] font-bold text-foreground")])
    let mut inp = with_identity(
        @Ui.ViewBuilder::make("ui:text_field"),
        "\{p.id}-input",
      )
      .attr("role", "textbox")
      .prop_str("value", format_value_text(p.value.peek()))
      .attr("placeholder", "0")
      .prop_str("placeholder", "0")
      .prop_str(
        "class", "w-[80px] h-[32px] shrink-0 px-2 bg-field text-[13px] font-mono font-semibold text-foreground text-center",
      )
    if p.disabled {
      inp = inp.prop_bool("disabled", true).attr("aria-disabled", "true")
    } else {
      inp = inp.on_ex("input", fn(ev) {
        match parse_value_text(ev.value()) {
          Some(n) =>
            ignore(
              number_apply(
                props_of,
                n,
                @spec.ActionSource::User,
                fire_same=true,
              ),
            )
          None => ()
        }
        None
      })
    }
    inp = inp.dyn_attr("ui_prop:value", fn() {
      format_value_text(props_of().value.get())
    })
    let control = slot_el(
      "ui:hstack",
      "number-control",
      control_cls,
      role="spinbutton",
    ).children([
      dec,
      plain_col(class="w-[1px] h-[32px] shrink-0 bg-border"),
      inp.to_node(),
      plain_col(class="w-[1px] h-[32px] shrink-0 bg-border"),
      inc,
    ])
    if p.label == "" {
      plain_row(
        id=eff_testid(p.id, p.testid),
        class="items-center self-start shrink-0",
        children=[control],
      )
    } else {
      plain_col(
        id=eff_testid(p.id, p.testid),
        class="gap-1.5 self-start min-w-0",
        children=[
          text_el(p.label, class="text-[12px] font-semibold text-foreground"),
          plain_row(class="items-center shrink-0", children=[control]),
        ],
      )
    }
  }
}

///|
pub fn number_input_def() -> ComponentDef[NumberInputProps] {
  define_component_with_key(
    @spec.number_input_spec(),
    number_input_setup,
    number_input_props_key,
    props_eq=number_input_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `NumberInput` (the codegen shape, §4).
pub fn[PProps, Msg, R] number_input(
  h : @Ui.ViewCtx[PProps],
  value : @Reactive.Signal[Double],
  min~ : Double? = None,
  max~ : Double? = None,
  step~ : Double = 1.0,
  label~ : String = "",
  disabled~ : Bool = false,
  on_change? : (Double) -> Unit,
  id~ : String = "kit-number-input",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : NumberInputProps = {
    value,
    min,
    max,
    step,
    label,
    disabled,
    on_change: match on_change {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "NumberInput", number_input_props_key, props, key?)
}

///|
/// `SecureField` props: caller-owned `value` signal; `revealed` is an
/// optional caller-owned visibility signal (an internal one is created
/// in setup when absent, as in the `UiKitReactive` original).
pub(all) struct SecureFieldProps {
  value : @Reactive.Signal[String]
  label : String
  placeholder : String
  disabled : Bool
  revealed : @Reactive.Signal[Bool]?
  on_change : ((String, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let secure_field_props_key : @Ui.SlotKey[SecureFieldProps] = @Ui.SlotKey::new()

///|
fn secure_field_props_eq(a : SecureFieldProps, b : SecureFieldProps) -> Bool {
  let revealed_eq = match (a.revealed, b.revealed) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  physical_equal(a.value, b.value) &&
  revealed_eq &&
  a.label == b.label &&
  a.placeholder == b.placeholder &&
  a.disabled == b.disabled &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn secure_apply(
  props_of : () -> SecureFieldProps,
  next : String,
  source : @spec.ActionSource,
) -> String {
  let p = props_of()
  ignore(p.value.set(next))
  match p.on_change {
    Some(cb) => cb(next, source)
    None => ()
  }
  next
}

///|
fn secure_agent_hooks(
  props_of : () -> SecureFieldProps,
  internal : @Reactive.Signal[Bool],
) -> AgentHooks {
  let eff_rev = fn() -> @Reactive.Signal[Bool] {
    match props_of().revealed {
      Some(s) => s
      None => internal
    }
  }
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("value", Json::string(p.value.peek())),
        ("revealed", Json::boolean(eff_rev().peek())),
        ("disabled", Json::boolean(p.disabled)),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "toggle_visibility" => {
          let sig = eff_rev()
          let now = !sig.peek()
          ignore(sig.set(now))
          Ok(Json::boolean(now))
        }
        "set_value" => {
          let target : String? = match payload {
            String(s) => Some(s)
            _ => None
          }
          match target {
            Some(v) =>
              if props_of().disabled {
                Denied("SecureField is disabled")
              } else {
                Ok(Json::string(secure_apply(props_of, v, source)))
              }
            None =>
              InvalidAction(
                "set_value expects a string payload for SecureField",
              )
          }
        }
        _ => InvalidAction("unsupported SecureField action: " + action)
      }
    },
  )
}

///|
fn secure_field_setup(
  _env : KitEnv,
  props_of : () -> SecureFieldProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, SecureFieldProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let internal_rev = @Reactive.Graph::default_graph().signal(false)
  registrar.register(secure_agent_hooks(props_of, internal_rev))
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let rev_sig = match p.revealed {
      Some(s) => s
      None => internal_rev
    }
    let revealed_now = rev_sig.get()
    let mut inp = slot_el(
        "ui:text_field",
        "secure-field",
        @skin.part_class(design, "input.root", extra="flex-1 min-w-0"),
        role="textbox",
        disabled=p.disabled,
        testid="\{p.id}-input",
      )
      .prop_str("value", p.value.peek())
      .attr("placeholder", p.placeholder)
      .prop_str("placeholder", p.placeholder)
      .attr("data-revealed", if revealed_now { "true" } else { "false" })
      .attr("type", if revealed_now { "text" } else { "password" })
      .dyn_attr("ui_prop:value", fn() { props_of().value.get() })
    if !p.disabled {
      inp = inp.on_ex("input", fn(ev) {
        ignore(secure_apply(props_of, ev.value(), @spec.ActionSource::User))
        None
      })
    }
    let toggle = slot_el(
        "ui:row_button",
        "secure-toggle",
        @skin.part_class(
          design,
          "button.root.secondary.sm",
          extra="h-[32px] px-2.5 shrink-0",
        ),
        role="button",
        disabled=p.disabled,
        testid="\{p.id}-toggle",
      )
      .attr("aria-label", "Toggle password visibility")
      .on_ex("click", fn(_) {
        let cur = props_of()
        let sig = match cur.revealed {
          Some(s) => s
          None => internal_rev
        }
        ignore(sig.set(!sig.peek()))
        None
      })
      .children([
        dyn_text_el(
          fn() {
            let cur = props_of()
            let sig = match cur.revealed {
              Some(s) => s
              None => internal_rev
            }
            if sig.get() {
              "Hide"
            } else {
              "Show"
            }
          },
          class="text-[12px] font-semibold text-foreground",
        ),
      ])
    let row_cls = if p.disabled {
      "w-full items-center gap-2 opacity-40"
    } else {
      "w-full items-center gap-2"
    }
    let field_row = plain_row(class=row_cls, children=[inp.to_node(), toggle])
    if p.label == "" {
      plain_col(
        id=eff_testid(p.id, p.testid),
        class="w-full max-w-[320px] gap-1",
        children=[field_row],
      )
    } else {
      plain_col(
        id=eff_testid(p.id, p.testid),
        class="w-full max-w-[320px] gap-1",
        children=[
          text_el(p.label, class="text-[12px] font-semibold text-foreground"),
          field_row,
        ],
      )
    }
  }
}

///|
pub fn secure_field_def() -> ComponentDef[SecureFieldProps] {
  define_component_with_key(
    @spec.secure_field_spec(),
    secure_field_setup,
    secure_field_props_key,
    props_eq=secure_field_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `SecureField` (the codegen shape, §4).
pub fn[PProps, Msg, R] secure_field(
  h : @Ui.ViewCtx[PProps],
  value : @Reactive.Signal[String],
  label~ : String = "",
  placeholder~ : String = "Enter password...",
  disabled~ : Bool = false,
  revealed? : @Reactive.Signal[Bool],
  on_change? : (String) -> Unit,
  id~ : String = "kit-secure-field",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : SecureFieldProps = {
    value,
    label,
    placeholder,
    disabled,
    revealed,
    on_change: match on_change {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "SecureField", secure_field_props_key, props, key?)
}

///|
/// `OtpInput` props: the caller-owned `OtpState` behavior object (the
/// store, mutated in place as in the `UiKitReactive` original) plus the
/// completion callback.
pub(all) struct OtpInputProps {
  state : @behaviors.OtpState
  on_complete : ((String, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let otp_input_props_key : @Ui.SlotKey[OtpInputProps] = @Ui.SlotKey::new()

///|
fn otp_input_props_eq(a : OtpInputProps, b : OtpInputProps) -> Bool {
  physical_equal(a.state, b.state) && a.id == b.id && a.testid == b.testid
}

///|
fn otp_input_setup(
  _env : KitEnv,
  props_of : () -> OtpInputProps,
  _registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, OtpInputProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  // Internal revision signal: digit edits mutate the caller's `OtpState`
  // in place, so the render bumps `rev` to re-read its digits (the
  // `UiKitReactive` original's `owned_signal` scoped to the instance).
  let rev = @Reactive.Graph::default_graph().signal(0)
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    ignore(rev.get())
    let state = p.state
    let slots : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for i in 0..<state.length {
      let idx = i
      let focused = state.focused_idx == idx
      let cls = if focused {
        @skin.part_class(design, "otp.slot", extra="border-primary bg-card")
      } else {
        @skin.part_class(
          design,
          "otp.slot",
          extra="border-border bg-background",
        )
      }
      slots.push(
        slot_el(
          "ui:text_field",
          "otp-slot",
          cls,
          role="textbox",
          testid="\{p.id}-slot-\{idx}",
        )
        .prop_str("value", state.digits[idx])
        .attr("placeholder", "•")
        .prop_str("placeholder", "•")
        .on_ex("input", fn(ev) {
          let cur = props_of()
          let st = cur.state
          let v = ev.value()
          if v == "" {
            ignore(st.backspace_at(idx))
          } else {
            ignore(st.input_at(idx, v))
          }
          ignore(rev.set(rev.peek() + 1))
          if st.is_complete() {
            match cur.on_complete {
              Some(cb) => cb(st.value(), @spec.ActionSource::User)
              None => ()
            }
          }
          None
        })
        .to_node(),
      )
    }
    plain_row(
      id=eff_testid(p.id, p.testid),
      class="items-center gap-2 self-start",
      children=slots,
    )
  }
}

///|
pub fn otp_input_def() -> ComponentDef[OtpInputProps] {
  define_component_with_key(
    @spec.otp_input_spec(),
    otp_input_setup,
    otp_input_props_key,
    props_eq=otp_input_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `OtpInput` (the codegen shape, §4).
pub fn[PProps, Msg, R] otp_input(
  h : @Ui.ViewCtx[PProps],
  state : @behaviors.OtpState,
  on_complete? : (String) -> Unit,
  id~ : String = "kit-otp",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : OtpInputProps = {
    state,
    on_complete: match on_complete {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "OtpInput", otp_input_props_key, props, key?)
}
