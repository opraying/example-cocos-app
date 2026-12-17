///|
/// AlertDialog typed registry entry (P6a batch 3).

///|
pub(all) struct AlertDialogProps {
  open : @Reactive.Signal[Bool]?
  title : String
  description : String
  confirm_label : String
  cancel_label : String
  destructive : Bool
  close_on_backdrop : Bool
  on_confirm : ((@spec.ActionSource) -> Unit)?
  on_cancel : ((@spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let alert_dialog_props_key : @Ui.SlotKey[AlertDialogProps] = @Ui.SlotKey::new()

///|
fn alert_dialog_props_eq(a : AlertDialogProps, b : AlertDialogProps) -> Bool {
  let open_eq = match (a.open, b.open) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  open_eq &&
  a.title == b.title &&
  a.description == b.description &&
  a.confirm_label == b.confirm_label &&
  a.cancel_label == b.cancel_label &&
  a.destructive == b.destructive &&
  a.close_on_backdrop == b.close_on_backdrop &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn alert_dialog_is_open(
  props_of : () -> AlertDialogProps,
  internal : @Reactive.Signal[Bool],
) -> Bool {
  props_of().open.unwrap_or(internal).peek()
}

///|
fn alert_dialog_set_open(
  props_of : () -> AlertDialogProps,
  internal : @Reactive.Signal[Bool],
  next : Bool,
) -> Unit {
  let sig = props_of().open.unwrap_or(internal)
  ignore(sig.set(next))
}

///|
fn alert_dialog_cancel(
  props_of : () -> AlertDialogProps,
  internal : @Reactive.Signal[Bool],
  source : @spec.ActionSource,
) -> Bool {
  let was_open = alert_dialog_is_open(props_of, internal)
  alert_dialog_set_open(props_of, internal, false)
  if was_open {
    match props_of().on_cancel {
      Some(cb) => cb(source)
      None => ()
    }
  }
  was_open
}

///|
fn alert_dialog_confirm(
  props_of : () -> AlertDialogProps,
  internal : @Reactive.Signal[Bool],
  source : @spec.ActionSource,
) -> Bool {
  let was_open = alert_dialog_is_open(props_of, internal)
  alert_dialog_set_open(props_of, internal, false)
  if was_open {
    match props_of().on_confirm {
      Some(cb) => cb(source)
      None => ()
    }
  }
  was_open
}

///|
fn alert_dialog_setup(
  _env : KitEnv,
  props_of : () -> AlertDialogProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, AlertDialogProps) -> @Ui.ViewNode[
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
          ("open", Json::boolean(alert_dialog_is_open(props_of, internal))),
          ("title", Json::string(p.title)),
          ("destructive", Json::boolean(p.destructive)),
        ])
      },
      invoke=fn(action, _payload, source) {
        match action {
          "open" => {
            alert_dialog_set_open(props_of, internal, true)
            Ok(Json::boolean(alert_dialog_is_open(props_of, internal)))
          }
          "close" | "cancel" => {
            ignore(alert_dialog_cancel(props_of, internal, source))
            Ok(Json::boolean(alert_dialog_is_open(props_of, internal)))
          }
          "confirm" => {
            ignore(alert_dialog_confirm(props_of, internal, source))
            Ok(Json::boolean(alert_dialog_is_open(props_of, internal)))
          }
          _ => InvalidAction("unsupported AlertDialog action: " + action)
        }
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let is_open = p.open.unwrap_or(internal).get()
    if !is_open {
      return slot_el("ui:fragment", "alertdialog-root", "", state="closed").to_node()
    }
    let eff_id = eff_testid(p.id, p.testid)
    let panel_cls = @skin.part_class(
      design,
      "alertdialog.panel",
      extra=if p.destructive { "border-destructive" } else { "" },
    )
    let backdrop_cls = @skin.part_class(design, "alertdialog.backdrop")
    let title_cls = if p.destructive {
      "text-base font-bold text-destructive"
    } else {
      "text-base font-bold text-foreground"
    }
    let body : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [
      text_el(p.title, class=title_cls),
    ]
    if !p.description.is_empty() {
      body.push(
        text_el(
          p.description,
          class="text-[12px] text-muted-foreground leading-5",
        ),
      )
    }
    let cancel_btn = slot_el(
        "ui:row_button",
        "alertdialog-cancel",
        @skin.part_class(design, "button.root.secondary.sm"),
        role="button",
        testid="\{eff_id}-cancel",
      )
      .on_ex("click", fn(_) {
        ignore(
          alert_dialog_cancel(props_of, internal, @spec.ActionSource::User),
        )
        None
      })
      .children([
        slot_el(
          "ui:label",
          "alertdialog-cancel-label",
          @skin.part_class(design, "button.label.secondary.sm"),
        )
        .prop_str("text", p.cancel_label)
        .text_child(p.cancel_label),
      ])
    let confirm_variant = if p.destructive { "destructive" } else { "primary" }
    let confirm_btn = slot_el(
        "ui:row_button",
        "alertdialog-confirm",
        @skin.part_class(design, "button.root.\{confirm_variant}.sm"),
        role="button",
        testid="\{eff_id}-confirm",
      )
      .on_ex("click", fn(_) {
        ignore(
          alert_dialog_confirm(props_of, internal, @spec.ActionSource::User),
        )
        None
      })
      .children([
        slot_el(
          "ui:label",
          "alertdialog-confirm-label",
          @skin.part_class(design, "button.label.\{confirm_variant}.sm"),
        )
        .prop_str("text", p.confirm_label)
        .text_child(p.confirm_label),
      ])
    body.push(
      plain_row(class="w-full items-center justify-end gap-2 pt-2", children=[
        cancel_btn, confirm_btn,
      ]),
    )
    let panel = slot_el(
      "ui:vstack",
      "alertdialog-panel",
      panel_cls,
      role="alertdialog",
      state="open",
      testid=eff_id,
    ).children(body)
    let mut backdrop = slot_el(
      "ui:vstack",
      "alertdialog-backdrop",
      backdrop_cls,
      role="presentation",
      state="open",
      testid="\{eff_id}-backdrop",
    )
    if p.close_on_backdrop {
      backdrop = backdrop.on_ex("click", fn(_) {
        ignore(
          alert_dialog_cancel(props_of, internal, @spec.ActionSource::User),
        )
        None
      })
    }
    backdrop.children([panel])
  }
}

///|
pub fn alert_dialog_def() -> ComponentDef[AlertDialogProps] {
  define_component_with_key(
    @spec.alert_dialog_spec(),
    alert_dialog_setup,
    alert_dialog_props_key,
    impls=[Styled],
    props_eq=alert_dialog_props_eq,
    cache_view=true,
  )
}

///|
pub fn[PProps, Msg, R] alert_dialog(
  h : @Ui.ViewCtx[PProps],
  open? : @Reactive.Signal[Bool],
  title~ : String = "Alert",
  description~ : String = "",
  confirm_label~ : String = "Confirm",
  cancel_label~ : String = "Cancel",
  destructive~ : Bool = true,
  close_on_backdrop~ : Bool = false,
  on_confirm? : (@spec.ActionSource) -> Unit,
  on_cancel? : (@spec.ActionSource) -> Unit,
  id~ : String = "kit-alert-dialog",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : AlertDialogProps = {
    open,
    title,
    description,
    confirm_label,
    cancel_label,
    destructive,
    close_on_backdrop,
    on_confirm,
    on_cancel,
    id,
    testid,
  }
  mount_builtin(h, "AlertDialog", alert_dialog_props_key, props, key?)
}
