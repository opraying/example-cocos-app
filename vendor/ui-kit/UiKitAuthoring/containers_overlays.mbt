///|
/// Container and overlay typed registry entries (Phase B): `Card`,
/// `AspectRatioBox`, `Popover`, and `Tooltip`. All four carry erased
/// `@Ui.ViewNode` child/trigger/content slots so they keep `cache_view=false`.

///|
/// `Card` props. Supports both slotless bag/title+detail usage and
/// `UiKitReactive`-style `children` slots + `subtitle` alias.
pub(all) struct CardProps {
  title : String?
  detail : String?
  children : Array[@Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]]
  extra_class : String
  id : String
  testid : String
}

///|
pub let card_props_key : @Ui.SlotKey[CardProps] = @Ui.SlotKey::new()

///|
fn card_props_eq(a : CardProps, b : CardProps) -> Bool {
  a.title == b.title &&
  a.detail == b.detail &&
  a.extra_class == b.extra_class &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn card_setup(
  _env : KitEnv,
  props_of : () -> CardProps,
  _registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, CardProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    let tid = if eff_id.is_empty() { None } else { Some(eff_id) }
    let root_cls = @skin.part_class(design, "card.root", extra=p.extra_class)
    let items : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    match p.title {
      Some(t) if !t.is_empty() =>
        items.push(
          slot_el(
            "ui:label",
            "card-title",
            @skin.part_class(design, "card.title"),
          )
          .prop_str("text", t)
          .text_child(t),
        )
      _ => ()
    }
    match p.detail {
      Some(d) if !d.is_empty() =>
        items.push(
          slot_el(
            "ui:label",
            "card-description",
            @skin.part_class(design, "card.description"),
          )
          .prop_str("text", d)
          .text_child(d),
        )
      _ => ()
    }
    for ch in p.children {
      items.push(content_slot(ch))
    }
    slot_el("ui:vstack", "card-root", root_cls, role="region", testid?=tid).children(
      items,
    )
  }
}

///|
pub fn card_def() -> ComponentDef[CardProps] {
  define_component_with_key(
    @spec.card_spec(),
    card_setup,
    card_props_key,
    impls=[Styled],
    props_eq=card_props_eq,
  )
}

///|
/// Render a styled `Card` surface with optional header and erased child nodes.
pub fn[PProps, Msg, R] card(
  h : @Ui.ViewCtx[PProps],
  title? : String,
  detail? : String,
  subtitle? : String,
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  id~ : String = "",
  testid~ : String = "",
  key? : String,
  content_key? : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[Msg, R] {
  let ck = match content_key {
    Some(k) => k
    None => @Ui.SlotKey::new()
  }
  let eff_detail = match detail {
    Some(_) => detail
    None => subtitle
  }
  let packed : Array[@Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]] = []
  for ch in children {
    packed.push(pack_content(ch, ck))
  }
  let props : CardProps = {
    title,
    detail: eff_detail,
    children: packed,
    extra_class: class,
    id,
    testid,
  }
  mount_builtin(
    h,
    "Card",
    card_props_key,
    props,
    key?,
    on_emit=content_on_emit(ck),
  )
}

///|
/// `AspectRatioBox` props.
pub(all) struct AspectRatioBoxProps {
  ratio : Double
  width : Double
  children : Array[@Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]]
  extra_class : String
  id : String
  testid : String
}

///|
pub let aspect_ratio_box_props_key : @Ui.SlotKey[AspectRatioBoxProps] = @Ui.SlotKey::new()

///|
fn aspect_ratio_box_props_eq(
  a : AspectRatioBoxProps,
  b : AspectRatioBoxProps,
) -> Bool {
  a.ratio == b.ratio &&
  a.width == b.width &&
  a.extra_class == b.extra_class &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn aspect_ratio_box_setup(
  _env : KitEnv,
  props_of : () -> AspectRatioBoxProps,
  _registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, AspectRatioBoxProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let r = if p.ratio > 0.01 { p.ratio } else { 1.0 }
    let w = p.width.max(16.0)
    let h = (w / r).round().max(16.0)
    let wi = w.round().to_int()
    let hi = h.round().to_int()
    let extra = if p.extra_class.is_empty() {
      "w-[\{wi}px] h-[\{hi}px]"
    } else {
      "w-[\{wi}px] h-[\{hi}px] \{p.extra_class}"
    }
    let cls = @skin.part_class(design, "aspectratio.root", extra~)
    let tid = slot_testid(p.id, p.testid)
    let kids : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for ch in p.children {
      kids.push(content_slot(ch))
    }
    slot_el("ui:vstack", "aspectratio-root", cls, role="region", testid?=tid).children(
      kids,
    )
  }
}

///|
pub fn aspect_ratio_box_def() -> ComponentDef[AspectRatioBoxProps] {
  define_component_with_key(
    @spec.aspect_ratio_box_spec(),
    aspect_ratio_box_setup,
    aspect_ratio_box_props_key,
    impls=[Styled],
    props_eq=aspect_ratio_box_props_eq,
  )
}

///|
/// Fixed aspect-ratio container (`ratio` numeric or `aspect : AspectRatio`).
pub fn[PProps, Msg, R] aspect_ratio_box(
  h : @Ui.ViewCtx[PProps],
  ratio~ : Double = 16.0 / 9.0,
  aspect? : @behaviors.AspectRatio,
  width~ : Double = 240.0,
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  id~ : String = "",
  testid~ : String = "",
  key? : String,
  content_key? : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[Msg, R] {
  let ck = match content_key {
    Some(k) => k
    None => @Ui.SlotKey::new()
  }
  let eff_ratio = match aspect {
    Some(a) => a.value()
    None => ratio
  }
  let packed : Array[@Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]] = []
  for ch in children {
    packed.push(pack_content(ch, ck))
  }
  let props : AspectRatioBoxProps = {
    ratio: eff_ratio,
    width,
    children: packed,
    extra_class: class,
    id,
    testid,
  }
  mount_builtin(
    h,
    "AspectRatioBox",
    aspect_ratio_box_props_key,
    props,
    key?,
    on_emit=content_on_emit(ck),
  )
}

///|
/// `Popover` props. Supports both trigger+content anchored mode and
/// standalone panel (`open`) mode for guest hosts.
pub(all) struct PopoverProps {
  open : Bool
  open_sig : @Reactive.Signal[Bool]?
  trigger : @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]?
  content : @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]?
  placement : @behaviors.OverlaySide
  align : @behaviors.OverlayAlign
  offset : Double
  on_open_change : ((Bool, @spec.ActionSource) -> Unit)?
  extra_class : String
  id : String
  testid : String
}

///|
pub let popover_props_key : @Ui.SlotKey[PopoverProps] = @Ui.SlotKey::new()

///|
fn popover_props_eq(a : PopoverProps, b : PopoverProps) -> Bool {
  let sig_eq = match (a.open_sig, b.open_sig) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  a.open == b.open &&
  sig_eq &&
  a.placement == b.placement &&
  a.align == b.align &&
  a.offset == b.offset &&
  a.extra_class == b.extra_class &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn side_wire(s : @behaviors.OverlaySide) -> String {
  match s {
    Top => "top"
    Right => "right"
    Bottom => "bottom"
    Left => "left"
  }
}

///|
fn align_wire(a : @behaviors.OverlayAlign) -> String {
  match a {
    Start => "start"
    Center => "center"
    End => "end"
  }
}

///|
fn popover_set_open(
  props_of : () -> PopoverProps,
  next : Bool,
  source : @spec.ActionSource,
) -> Bool {
  let p = props_of()
  match p.open_sig {
    Some(sig) => ignore(sig.set(next))
    None => ()
  }
  match p.on_open_change {
    Some(cb) => cb(next, source)
    None => ()
  }
  next
}

///|
fn popover_setup(
  _env : KitEnv,
  props_of : () -> PopoverProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, PopoverProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(
    AgentHooks::new(
      state=fn() {
        let p = props_of()
        let is_open = match p.open_sig {
          Some(s) => s.peek()
          None => p.open
        }
        Map([("open", Json::boolean(is_open))])
      },
      invoke=fn(action, _payload, source) {
        match action {
          "open" => Ok(Json::boolean(popover_set_open(props_of, true, source)))
          "close" | "dismiss" =>
            Ok(Json::boolean(popover_set_open(props_of, false, source)))
          _ => InvalidAction("unsupported Popover action: " + action)
        }
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    let tid = if eff_id.is_empty() { None } else { Some(eff_id) }
    let is_open = match p.open_sig {
      Some(s) => s.get()
      None => p.open
    }
    let panel_node = if is_open {
      let cls = @skin.part_class(design, "popover.panel", extra=p.extra_class)
      let body : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = match p.content {
        Some(c) => [content_slot(c)]
        None => []
      }
      Some(
        slot_el(
          "ui:vstack",
          "popover-panel",
          cls,
          role="dialog",
          state="open",
          testid?=tid,
        )
        .attr("data-open", "true")
        .children(body),
      )
    } else {
      None
    }
    match p.trigger {
      Some(trig) => {
        let kids : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [content_slot(trig)]
        match panel_node {
          Some(panel) => {
            let pop_id = if eff_id.is_empty() {
              "kit-popover-overlay"
            } else {
              "\{eff_id}-overlay"
            }
            kids.push(
              @Ui.ViewBuilder::make("ui:popover")
              .attr("id", pop_id)
              .attr("data-testid", pop_id)
              .prop_str("testid", pop_id)
              .prop_bool("open", true)
              .prop_str("placement", side_wire(p.placement))
              .prop_str("align", align_wire(p.align))
              .prop_num("offset", p.offset)
              .on_ex("dismiss", fn(_) {
                ignore(
                  popover_set_open(props_of, false, @spec.ActionSource::User),
                )
                None
              })
              .on_ex("keydown", fn(ev) {
                if ev.key() == "Escape" {
                  ignore(
                    popover_set_open(props_of, false, @spec.ActionSource::User),
                  )
                }
                None
              })
              .children([panel]),
            )
          }
          None => ()
        }
        plain_col(children=kids)
      }
      None => panel_node.unwrap_or(@Ui.ViewNode::empty())
    }
  }
}

///|
pub fn popover_def() -> ComponentDef[PopoverProps] {
  define_component_with_key(
    @spec.popover_spec(),
    popover_setup,
    popover_props_key,
    impls=[Styled],
    props_eq=popover_props_eq,
  )
}

///|
/// Anchored or standalone `Popover` entry.
pub fn[PProps, Msg, R] popover(
  h : @Ui.ViewCtx[PProps],
  open~ : Bool = false,
  open_sig? : @Reactive.Signal[Bool],
  trigger? : @Ui.ViewNode[Msg, R],
  content? : @Ui.ViewNode[Msg, R],
  placement~ : @behaviors.OverlaySide = Bottom,
  align~ : @behaviors.OverlayAlign = Start,
  offset~ : Double = 6.0,
  on_open_change? : (Bool, @spec.ActionSource) -> Unit,
  class~ : String = "",
  id~ : String = "",
  testid~ : String = "",
  key? : String,
  content_key? : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[Msg, R] {
  let ck = match content_key {
    Some(k) => k
    None => @Ui.SlotKey::new()
  }
  let packed_trigger = trigger.map(fn(t) { pack_content(t, ck) })
  let packed_content = content.map(fn(c) { pack_content(c, ck) })
  let props : PopoverProps = {
    open,
    open_sig,
    trigger: packed_trigger,
    content: packed_content,
    placement,
    align,
    offset,
    on_open_change,
    extra_class: class,
    id,
    testid,
  }
  mount_builtin(
    h,
    "Popover",
    popover_props_key,
    props,
    key?,
    on_emit=content_on_emit(ck),
  )
}

///|
/// `Tooltip` props.
pub(all) struct TooltipProps {
  text : String
  open : Bool?
  open_sig : @Reactive.Signal[Bool]?
  trigger : @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]?
  placement : @behaviors.OverlaySide
  extra_class : String
  id : String
  testid : String
}

///|
pub let tooltip_props_key : @Ui.SlotKey[TooltipProps] = @Ui.SlotKey::new()

///|
fn tooltip_props_eq(a : TooltipProps, b : TooltipProps) -> Bool {
  let sig_eq = match (a.open_sig, b.open_sig) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  a.text == b.text &&
  a.open == b.open &&
  sig_eq &&
  a.placement == b.placement &&
  a.extra_class == b.extra_class &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn tooltip_setup(
  _env : KitEnv,
  props_of : () -> TooltipProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, TooltipProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let graph = @Reactive.Graph::default_graph()
  let internal = graph.signal(false)
  let current_open = fn() -> Bool {
    let p = props_of()
    match p.open_sig {
      Some(s) => s.peek()
      None =>
        match p.trigger {
          Some(_) =>
            match p.open {
              Some(v) => v
              None => internal.peek()
            }
          None => p.open.unwrap_or(true)
        }
    }
  }
  registrar.register(
    AgentHooks::new(
      state=fn() {
        let p = props_of()
        Map([
          ("open", Json::boolean(current_open())),
          ("text", Json::string(p.text)),
        ])
      },
      invoke=fn(_action, _payload, _source) {
        InvalidAction("Tooltip has no canonical actions")
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    let tid = if eff_id.is_empty() { None } else { Some(eff_id) }
    let is_open = match p.open_sig {
      Some(s) => s.get()
      None =>
        match p.trigger {
          Some(_) =>
            match p.open {
              Some(v) => v
              None => internal.get()
            }
          None => p.open.unwrap_or(true)
        }
    }
    let panel = if is_open {
      let panel_cls = @skin.part_class(
        design,
        "tooltip.panel",
        extra=p.extra_class,
      )
      let lbl_cls = @skin.part_class(design, "tooltip.label")
      Some(
        slot_el(
          "ui:hstack",
          "tooltip-panel",
          panel_cls,
          role="tooltip",
          state="open",
          testid?=tid,
        ).children([
          slot_el("ui:label", "tooltip-label", lbl_cls)
          .prop_str("text", p.text)
          .text_child(p.text),
        ]),
      )
    } else {
      None
    }
    match p.trigger {
      Some(trig) => {
        let eff_trig = if p.open_sig is None && p.open is None {
          let wrap_id = if eff_id.is_empty() {
            "kit-tooltip-trigger"
          } else {
            "\{eff_id}-trigger-wrap"
          }
          with_identity(@Ui.ViewBuilder::make("ui:pressable"), wrap_id)
          .prop_str("class", "self-start")
          .on_ex("click", fn(_) {
            ignore(internal.set(!internal.peek()))
            None
          })
          .children([content_slot(trig)])
        } else {
          content_slot(trig)
        }
        let kids : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [eff_trig]
        match panel {
          Some(pnl) => {
            let pop_id = if eff_id.is_empty() {
              "kit-tooltip-overlay"
            } else {
              "\{eff_id}-overlay"
            }
            kids.push(
              @Ui.ViewBuilder::make("ui:popover")
              .attr("id", pop_id)
              .attr("data-testid", pop_id)
              .prop_str("testid", pop_id)
              .prop_bool("open", true)
              .prop_str("placement", side_wire(p.placement))
              .prop_str("align", "center")
              .prop_num("offset", 6.0)
              .on_ex("dismiss", fn(_) {
                match props_of().open_sig {
                  Some(s) => ignore(s.set(false))
                  None => ignore(internal.set(false))
                }
                None
              })
              .children([pnl]),
            )
          }
          None => ()
        }
        plain_col(children=kids)
      }
      None => panel.unwrap_or(@Ui.ViewNode::empty())
    }
  }
}

///|
pub fn tooltip_def() -> ComponentDef[TooltipProps] {
  define_component_with_key(
    @spec.tooltip_spec(),
    tooltip_setup,
    tooltip_props_key,
    impls=[Styled],
    props_eq=tooltip_props_eq,
  )
}

///|
/// Anchored or standalone `Tooltip` entry.
pub fn[PProps, Msg, R] tooltip(
  h : @Ui.ViewCtx[PProps],
  text~ : String = "",
  open? : Bool,
  open_sig? : @Reactive.Signal[Bool],
  trigger? : @Ui.ViewNode[Msg, R],
  placement~ : @behaviors.OverlaySide = Top,
  class~ : String = "",
  id~ : String = "",
  testid~ : String = "",
  key? : String,
  content_key? : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[Msg, R] {
  let ck = match content_key {
    Some(k) => k
    None => @Ui.SlotKey::new()
  }
  let packed_trigger = trigger.map(fn(t) { pack_content(t, ck) })
  let props : TooltipProps = {
    text,
    open,
    open_sig,
    trigger: packed_trigger,
    placement,
    extra_class: class,
    id,
    testid,
  }
  mount_builtin(
    h,
    "Tooltip",
    tooltip_props_key,
    props,
    key?,
    on_emit=content_on_emit(ck),
  )
}
