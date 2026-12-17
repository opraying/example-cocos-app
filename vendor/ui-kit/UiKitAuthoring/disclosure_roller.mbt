///|
/// Collapsible and NumberRoller typed registry entries (P6a batch 3).

///|
pub(all) struct CollapsibleProps {
  title : String
  open : @Reactive.Signal[Bool]?
  content : @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]
  subtitle : String
  disabled : Bool
  on_change : ((Bool, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let collapsible_props_key : @Ui.SlotKey[CollapsibleProps] = @Ui.SlotKey::new()

///|
fn collapsible_props_eq(a : CollapsibleProps, b : CollapsibleProps) -> Bool {
  let open_eq = match (a.open, b.open) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  open_eq &&
  a.title == b.title &&
  a.subtitle == b.subtitle &&
  a.disabled == b.disabled &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn collapsible_set_open(
  props_of : () -> CollapsibleProps,
  internal : @Reactive.Signal[Bool],
  next : Bool,
  source : @spec.ActionSource,
) -> Bool {
  let p = props_of()
  let sig = p.open.unwrap_or(internal)
  if p.disabled {
    return sig.peek()
  }
  ignore(sig.set(next))
  match p.on_change {
    Some(cb) => cb(next, source)
    None => ()
  }
  next
}

///|
fn collapsible_setup(
  _env : KitEnv,
  props_of : () -> CollapsibleProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, CollapsibleProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let graph = @Reactive.Graph::default_graph()
  let internal = graph.signal(false)
  registrar.register(
    AgentHooks::new(
      state=fn() {
        let p = props_of()
        Map([
          ("title", Json::string(p.title)),
          ("open", Json::boolean(p.open.unwrap_or(internal).peek())),
          ("disabled", Json::boolean(p.disabled)),
        ])
      },
      invoke=fn(action, _payload, source) {
        let p = props_of()
        if p.disabled {
          return Denied("Collapsible is disabled")
        }
        let sig = p.open.unwrap_or(internal)
        match action {
          "toggle" =>
            Ok(
              Json::boolean(
                collapsible_set_open(props_of, internal, !sig.peek(), source),
              ),
            )
          "open" =>
            Ok(
              Json::boolean(
                collapsible_set_open(props_of, internal, true, source),
              ),
            )
          "close" =>
            Ok(
              Json::boolean(
                collapsible_set_open(props_of, internal, false, source),
              ),
            )
          _ => InvalidAction("unsupported Collapsible action: " + action)
        }
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    let is_open = p.open.unwrap_or(internal).get()
    let title_nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [
      text_el(p.title, class=@skin.part_class(design, "accordion.title")),
    ]
    if !p.subtitle.is_empty() {
      title_nodes.push(
        text_el(p.subtitle, class="text-[12px] text-muted-foreground"),
      )
    }
    let mut trigger_extra = if p.disabled {
      "w-full items-center justify-between px-3 py-2 rounded-(--radius-control) opacity-40"
    } else {
      "w-full items-center justify-between px-3 py-2 rounded-(--radius-control) hover:bg-hover"
    }
    if !p.subtitle.is_empty() {
      trigger_extra = trigger_extra + " h-auto min-h-9"
    }
    let mut trigger = slot_el(
      "ui:row_button",
      "collapsible-trigger",
      @skin.part_class(design, "accordion.trigger", extra=trigger_extra),
      role="button",
      state=if is_open { "open" } else { "closed" },
      disabled=p.disabled,
      testid="\{eff_id}-trigger",
    )
    if !p.disabled {
      trigger = trigger.on_ex("click", fn(_) {
        let cur = props_of().open.unwrap_or(internal).peek()
        ignore(
          collapsible_set_open(
            props_of,
            internal,
            !cur,
            @spec.ActionSource::User,
          ),
        )
        None
      })
    }
    let trigger_node = trigger.children([
      plain_col(class="gap-0.5 flex-1 min-w-0", children=title_nodes),
      text_el(
        if is_open {
          "▾"
        } else {
          "▸"
        },
        class=@skin.part_class(design, "accordion.mark"),
      ),
    ])
    let children : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [trigger_node]
    if is_open {
      children.push(
        slot_el(
          "ui:vstack",
          "collapsible-content",
          @skin.part_class(design, "collapsible.content"),
          testid="\{eff_id}-content",
        ).children([content_slot(p.content)]),
      )
    }
    slot_el(
      "ui:vstack",
      "collapsible-root",
      @skin.part_class(design, "collapsible.root"),
      role="region",
      state=if is_open { "open" } else { "closed" },
      testid=eff_id,
    ).children(children)
  }
}

///|
pub fn collapsible_def() -> ComponentDef[CollapsibleProps] {
  define_component_with_key(
    @spec.collapsible_spec(),
    collapsible_setup,
    collapsible_props_key,
    impls=[Styled],
    props_eq=collapsible_props_eq,
  )
}

///|
pub fn[PProps, Msg, R] collapsible(
  h : @Ui.ViewCtx[PProps],
  title : String,
  open? : @Reactive.Signal[Bool],
  content~ : @Ui.ViewNode[Msg, R],
  subtitle~ : String = "",
  disabled~ : Bool = false,
  on_change? : (Bool, @spec.ActionSource) -> Unit,
  id~ : String = "kit-collapsible",
  testid~ : String = "",
  key? : String,
  content_key? : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[Msg, R] {
  let ck = match content_key {
    Some(k) => k
    None => @Ui.SlotKey::new()
  }
  let props : CollapsibleProps = {
    title,
    open,
    content: pack_content(content, ck),
    subtitle,
    disabled,
    on_change,
    id,
    testid,
  }
  mount_builtin(
    h,
    "Collapsible",
    collapsible_props_key,
    props,
    key?,
    on_emit=content_on_emit(ck),
  )
}

///|
pub(all) struct NumberRollerProps {
  value : @Reactive.Signal[Int32]
  prefix : String
  suffix : String
  grouping : Bool
  slot_height : Double
  font_size : Double
  ease_cls : String
  id : String
  testid : String
}

///|
pub let number_roller_props_key : @Ui.SlotKey[NumberRollerProps] = @Ui.SlotKey::new()

///|
fn number_roller_props_eq(a : NumberRollerProps, b : NumberRollerProps) -> Bool {
  physical_equal(a.value, b.value) &&
  a.prefix == b.prefix &&
  a.suffix == b.suffix &&
  a.grouping == b.grouping &&
  a.slot_height == b.slot_height &&
  a.font_size == b.font_size &&
  a.ease_cls == b.ease_cls &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn parse_ascii_digit(s : String) -> Int32? {
  if s.length() != 1 {
    return None
  }
  let ch = s.to_array()[0]
  if ch >= '0' && ch <= '9' {
    Some(ch.to_int() - '0'.to_int())
  } else {
    None
  }
}

///|
fn render_digit_reel(
  design : @tw.DesignSystemSpec,
  digit : Int32,
  slot_height : Double,
  slot_width : Double,
  font_size : Double,
  ease_cls : String,
  slot_id : String,
  key : String,
) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
  let sh_i = slot_height.round().to_int().max(12)
  let sw_i = slot_width.round().to_int().max(8)
  let fs_i = font_size.round().to_int().max(10)
  let d = digit.max(0).min(9)
  let off = d * sh_i
  let translate_cls = if off == 0 {
    "translate-y-0"
  } else {
    "-translate-y-[\{off}px]"
  }
  let digits : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
  for idx in 0..<10 {
    digits.push(
      plain_col(
        class="w-[\{sw_i}] h-[\{sh_i}] items-center justify-center shrink-0",
        children=[
          text_el(
            idx.to_string(),
            class="text-[\{fs_i}] font-mono font-bold text-foreground",
          ),
        ],
      ),
    )
  }
  slot_el(
    "ui:vstack",
    "roller-digit",
    @skin.part_class(
      design,
      "roller.digit",
      extra="w-[\{sw_i}] h-[\{sh_i}] overflow-hidden shrink-0",
    ),
    testid=slot_id,
    key~,
  ).children([
    plain_col(
      class="w-[\{sw_i}] h-[\{sh_i * 10}] shrink-0 transition-transform " +
        ease_cls +
        " " +
        translate_cls,
      children=digits,
    ),
  ])
}

///|
fn number_roller_setup(
  _env : KitEnv,
  props_of : () -> NumberRollerProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, NumberRollerProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(
    AgentHooks::new(
      state=fn() {
        let p = props_of()
        Map([
          ("value", Json::number(p.value.peek().to_double())),
          (
            "formatted",
            Json::string(
              @behaviors.number_roller_format(
                p.value.peek(),
                prefix=p.prefix,
                suffix=p.suffix,
                grouping=p.grouping,
              ),
            ),
          ),
        ])
      },
      invoke=fn(action, payload, _source) {
        match action {
          "set_value" =>
            match payload {
              Number(n, ..) => {
                let v = n.to_int()
                ignore(props_of().value.set(v))
                Ok(Json::number(v.to_double()))
              }
              _ =>
                InvalidAction(
                  "set_value expects an integer payload for NumberRoller",
                )
            }
          _ => InvalidAction("unsupported NumberRoller action: " + action)
        }
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    let sh_i = p.slot_height.round().to_int().max(12)
    let fs_i = p.font_size.round().to_int().max(10)
    let sw = (p.font_size * 0.66).max(10.0)
    let formatted = @behaviors.number_roller_format(
      p.value.get(),
      prefix=p.prefix,
      suffix=p.suffix,
      grouping=p.grouping,
    )
    let slots = @behaviors.number_roller_slots(formatted)
    let n = slots.length()
    let nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for i in 0..<n {
      let s = slots[i]
      let place_from_right = n - 1 - i
      match parse_ascii_digit(s) {
        Some(d) =>
          nodes.push(
            render_digit_reel(
              design,
              d,
              p.slot_height,
              sw,
              p.font_size,
              p.ease_cls,
              "\{eff_id}-d\{place_from_right}",
              "d-\{place_from_right}",
            ),
          )
        None =>
          nodes.push(
            with_identity(@Ui.ViewBuilder::make("ui:vstack"), "")
            .key("s-\{i}-\{s}")
            .prop_str(
              "class",
              "h-[\{sh_i}] items-center justify-center shrink-0",
            )
            .children([
              text_el(
                s,
                class="text-[\{fs_i}] font-mono font-bold text-foreground",
              ),
            ]),
          )
      }
    }
    slot_el(
      "ui:hstack",
      "roller-root",
      @skin.part_class(design, "roller.root"),
      role="status",
      testid=eff_id,
    ).children(nodes)
  }
}

///|
pub fn number_roller_def() -> ComponentDef[NumberRollerProps] {
  define_component_with_key(
    @spec.number_roller_spec(),
    number_roller_setup,
    number_roller_props_key,
    impls=[Styled],
    props_eq=number_roller_props_eq,
    cache_view=true,
  )
}

///|
pub fn[PProps, Msg, R] number_roller(
  h : @Ui.ViewCtx[PProps],
  value : @Reactive.Signal[Int32],
  prefix~ : String = "",
  suffix~ : String = "",
  grouping~ : Bool = true,
  slot_height~ : Double = 28.0,
  font_size~ : Double = 22.0,
  ease_cls~ : String = "ease-spring-snappy",
  id~ : String = "kit-number-roller",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : NumberRollerProps = {
    value,
    prefix,
    suffix,
    grouping,
    slot_height,
    font_size,
    ease_cls,
    id,
    testid,
  }
  mount_builtin(h, "NumberRoller", number_roller_props_key, props, key?)
}
