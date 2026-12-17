///|
/// Date/time entries (P6a batch 2): `CalendarGrid`, `DatePicker`, and
/// `TimeField`, migrated from `UiKitReactive` as typed registry entries.
/// The calendar body is one shared render function used by both the
/// standalone grid and the date picker's popover panel (same tags, part
/// keys, classes, and identity attrs as the originals); `DatePicker`
/// adds the trigger + `ui:popover` shell that the original built with
/// its internal `build_overlay_box` helper. Values are caller-owned
/// signals; user and agent changes share one apply funnel per entry.

///|
fn month_name(m : Int32) -> String {
  match m {
    1 => "January"
    2 => "February"
    3 => "March"
    4 => "April"
    5 => "May"
    6 => "June"
    7 => "July"
    8 => "August"
    9 => "September"
    10 => "October"
    11 => "November"
    12 => "December"
    _ => ""
  }
}

///|
/// Small ghost button matching the `UiKitReactive` `styled_button`
/// output (`ui:row_button`, ghost/sm part keys) without mounting a
/// nested `Button` entry.
fn ghost_button(
  design : @tw.DesignSystemSpec,
  label : String,
  id : String,
  on_click : () -> Unit,
) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
  slot_el(
    "ui:row_button",
    "button-root",
    @skin.part_class(design, "button.root.ghost.sm"),
    role="button",
    testid=id,
  )
  .on_ex("click", fn(_) {
    on_click()
    None
  })
  .children([
    slot_el(
      "ui:label",
      "button-label",
      @skin.part_class(design, "button.label.ghost"),
    )
    .prop_str("text", label)
    .text_child(label),
  ])
}

///|
/// The popover shell `DatePicker` opens its panel in (the
/// `build_overlay_box` shape: `ui:popover`, open, bottom/start,
/// dismiss + Escape close).
fn overlay_popover(
  panel : @Ui.ViewNode[Silent, @Ui.NoEnv],
  id : String,
  on_close : () -> Unit,
) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
  @Ui.ViewBuilder::make("ui:popover")
  .attr("id", id)
  .attr("data-testid", id)
  .prop_str("testid", id)
  .prop_bool("open", true)
  .prop_str("placement", "bottom")
  .prop_str("align", "start")
  .prop_num("offset", 4.0)
  .on_ex("dismiss", fn(_) {
    on_close()
    None
  })
  .on_ex("keydown", fn(ev) {
    if ev.key() == "Escape" {
      on_close()
    }
    None
  })
  .children([panel])
}

///|
/// Shared calendar body. `get_selected` is read during render (tracked
/// by the host), `view_month` is the entry-owned visible-month signal,
/// and `on_day` is the entry's apply funnel (set + fire, with the
/// entry's source).
fn render_calendar(
  design : @tw.DesignSystemSpec,
  id : String,
  view_month : @Reactive.Signal[@behaviors.CalDate],
  selected : @Reactive.Signal[@behaviors.CalDate],
  on_day : (@behaviors.CalDate) -> Unit,
) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
  let vm = view_month.get()
  let cur = selected.get()
  let weekdays = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
  let header_days : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
  for wd in weekdays {
    header_days.push(
      plain_col(
        class="flex-1 min-w-[40px] h-[28px] items-center justify-center shrink-0",
        children=[
          text_el(
            wd,
            class="w-[40px] text-[11px] font-semibold text-muted-foreground text-center",
          ),
        ],
      ),
    )
  }
  let cells = @behaviors.month_grid(vm.year, vm.month)
  let rows : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
  for r in 0..<6 {
    let row_cells : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for c in 0..<7 {
      let cell = cells[r * 7 + c]
      match cell {
        Some(d) => {
          let is_sel = cur == d
          let lbl_cls = if is_sel {
            "w-[40px] text-[12px] text-center font-bold text-primary-foreground"
          } else {
            "w-[40px] text-[12px] text-center font-medium text-foreground"
          }
          let cell_cls = @skin.part_class(
            design,
            "calendar.day",
            extra=if is_sel {
              "bg-primary"
            } else {
              "bg-transparent hover:bg-hover"
            },
          )
          row_cells.push(
            slot_el(
              "ui:row_button",
              "calendar-day",
              cell_cls,
              role="gridcell",
              testid="\{id}-day-\{d.day}",
            )
            .on_ex("click", fn(_) {
              on_day(d)
              None
            })
            .children([
              @Ui.ViewBuilder::make("ui:label")
              .prop_str("text", "\{d.day}")
              .prop_str("class", lbl_cls)
              .text_child("\{d.day}"),
            ]),
          )
        }
        None =>
          row_cells.push(
            plain_col(class="flex-1 min-w-[40px] h-[32px] shrink-0"),
          )
      }
    }
    rows.push(plain_row(class="w-full gap-1", children=row_cells))
  }
  plain_col(
    id=eff_testid(id, ""),
    class=@skin.part_class(
      design,
      "calendar.root",
      extra="w-[328px] min-w-[328px] shrink-0 self-start",
    ),
    children=[
      plain_row(class="w-full items-center justify-between", children=[
        ghost_button(design, "‹", "\{id}-prev", fn() {
          ignore(view_month.set(view_month.peek().add_months(-1)))
        }),
        text_el(
          "\{month_name(vm.month)} \{vm.year}",
          class="text-[13px] font-semibold tracking-tight text-foreground",
        ),
        ghost_button(design, "›", "\{id}-next", fn() {
          ignore(view_month.set(view_month.peek().add_months(1)))
        }),
      ]),
      plain_row(class="w-full gap-1", children=header_days),
      plain_col(class="w-full gap-1", children=rows),
    ],
  )
}

///|
/// `CalendarGrid` props.
pub(all) struct CalendarGridProps {
  selected : @Reactive.Signal[@behaviors.CalDate]
  on_change : ((@behaviors.CalDate, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let calendar_grid_props_key : @Ui.SlotKey[CalendarGridProps] = @Ui.SlotKey::new()

///|
fn calendar_grid_props_eq(a : CalendarGridProps, b : CalendarGridProps) -> Bool {
  physical_equal(a.selected, b.selected) && a.id == b.id && a.testid == b.testid
}

///|
fn calendar_apply(
  props_of : () -> CalendarGridProps,
  day : @behaviors.CalDate,
  source : @spec.ActionSource,
  fire_same~ : Bool,
) -> @behaviors.CalDate {
  let p = props_of()
  if p.selected.peek() == day && !fire_same {
    return day
  }
  ignore(p.selected.set(day))
  match p.on_change {
    Some(cb) => cb(day, source)
    None => ()
  }
  day
}

///|
fn calendar_agent_hooks(
  props_of : () -> CalendarGridProps,
  view_month : @Reactive.Signal[@behaviors.CalDate],
) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("selected", Json::string(p.selected.peek().format_iso())),
        ("view_month", Json::string(view_month.peek().format_iso())),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "prev_month" => {
          ignore(view_month.set(view_month.peek().add_months(-1)))
          Ok(Json::string(view_month.peek().format_iso()))
        }
        "next_month" => {
          ignore(view_month.set(view_month.peek().add_months(1)))
          Ok(Json::string(view_month.peek().format_iso()))
        }
        "select_day" => {
          let target : @behaviors.CalDate? = match payload {
            String(s) => @behaviors.CalDate::parse_iso(s)
            _ => None
          }
          match target {
            Some(day) => {
              ignore(view_month.set(day.first_of_month()))
              let now = calendar_apply(props_of, day, source, fire_same=false)
              Ok(Json::string(now.format_iso()))
            }
            None =>
              InvalidAction(
                "select_day expects an ISO date payload for CalendarGrid",
              )
          }
        }
        _ => InvalidAction("unsupported CalendarGrid action: " + action)
      }
    },
  )
}

///|
fn calendar_grid_setup(
  _env : KitEnv,
  props_of : () -> CalendarGridProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, CalendarGridProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let initial = props_of().selected.peek()
  let view_month = @Reactive.Graph::default_graph().signal(
    @behaviors.CalDate::new(initial.year, initial.month, 1),
  )
  registrar.register(calendar_agent_hooks(props_of, view_month))
  fn(_h, env, _props) {
    let p = props_of()
    render_calendar(env.design(), p.id, view_month, p.selected, fn(day) {
      ignore(
        calendar_apply(props_of, day, @spec.ActionSource::User, fire_same=true),
      )
    })
  }
}

///|
pub fn calendar_grid_def() -> ComponentDef[CalendarGridProps] {
  define_component_with_key(
    @spec.calendar_grid_spec(),
    calendar_grid_setup,
    calendar_grid_props_key,
    props_eq=calendar_grid_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `CalendarGrid` (the codegen shape, §4).
pub fn[PProps, Msg, R] calendar_grid(
  h : @Ui.ViewCtx[PProps],
  selected : @Reactive.Signal[@behaviors.CalDate],
  on_change? : (@behaviors.CalDate) -> Unit,
  id~ : String = "kit-calendar",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : CalendarGridProps = {
    selected,
    on_change: match on_change {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "CalendarGrid", calendar_grid_props_key, props, key?)
}

///|
/// `DatePicker` props.
pub(all) struct DatePickerProps {
  selected : @Reactive.Signal[@behaviors.CalDate]
  on_change : ((@behaviors.CalDate, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let date_picker_props_key : @Ui.SlotKey[DatePickerProps] = @Ui.SlotKey::new()

///|
fn date_picker_props_eq(a : DatePickerProps, b : DatePickerProps) -> Bool {
  physical_equal(a.selected, b.selected) && a.id == b.id && a.testid == b.testid
}

///|
fn date_apply(
  props_of : () -> DatePickerProps,
  open_sig : @Reactive.Signal[Bool],
  day : @behaviors.CalDate,
  source : @spec.ActionSource,
) -> @behaviors.CalDate {
  let p = props_of()
  ignore(p.selected.set(day))
  ignore(open_sig.set(false))
  match p.on_change {
    Some(cb) => cb(day, source)
    None => ()
  }
  day
}

///|
fn date_agent_hooks(
  props_of : () -> DatePickerProps,
  open_sig : @Reactive.Signal[Bool],
  view_month : @Reactive.Signal[@behaviors.CalDate],
) -> AgentHooks {
  let open_now = fn() -> Bool {
    let sel = props_of().selected.peek()
    ignore(view_month.set(sel.first_of_month()))
    ignore(open_sig.set(true))
    true
  }
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("selected", Json::string(p.selected.peek().format_iso())),
        ("open", Json::boolean(open_sig.peek())),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "open" => Ok(Json::boolean(open_now()))
        "close" => {
          ignore(open_sig.set(false))
          Ok(Json::boolean(false))
        }
        "select_day" => {
          let target : @behaviors.CalDate? = match payload {
            String(s) => @behaviors.CalDate::parse_iso(s)
            _ => None
          }
          match target {
            Some(day) => {
              let now = date_apply(props_of, open_sig, day, source)
              Ok(Json::string(now.format_iso()))
            }
            None =>
              InvalidAction(
                "select_day expects an ISO date payload for DatePicker",
              )
          }
        }
        _ => InvalidAction("unsupported DatePicker action: " + action)
      }
    },
  )
}

///|
fn date_picker_setup(
  _env : KitEnv,
  props_of : () -> DatePickerProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, DatePickerProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let open_sig = @Reactive.Graph::default_graph().signal(false)
  let initial = props_of().selected.peek()
  let view_month = @Reactive.Graph::default_graph().signal(
    @behaviors.CalDate::new(initial.year, initial.month, 1),
  )
  registrar.register(date_agent_hooks(props_of, open_sig, view_month))
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let trigger = slot_el(
        "ui:row_button",
        "date-trigger",
        @skin.part_class(
          design,
          "select.trigger",
          extra="h-(--control-h-md) min-w-0 px-3 self-start",
        ),
        role="button",
        testid=eff_testid(p.id, p.testid),
      )
      .on_ex("click", fn(_) {
        let cur = props_of()
        let opening = !open_sig.peek()
        if opening {
          let sel = cur.selected.peek()
          ignore(view_month.set(sel.first_of_month()))
        }
        ignore(open_sig.set(opening))
        None
      })
      .children([
        dyn_text_el(
          fn() { props_of().selected.get().format_iso() },
          class="text-[12px] font-mono font-semibold text-foreground",
        ),
        text_el("📅", class="text-[12px]"),
      ])
    let panel : @Ui.ViewNode[Silent, @Ui.NoEnv] = if open_sig.get() {
      overlay_popover(
        render_calendar(design, "\{p.id}-cal", view_month, p.selected, fn(day) {
          ignore(date_apply(props_of, open_sig, day, @spec.ActionSource::User))
        }),
        "\{p.id}-overlay",
        fn() { ignore(open_sig.set(false)) },
      )
    } else {
      @Ui.ViewNode::empty()
    }
    plain_col(children=[trigger, panel])
  }
}

///|
pub fn date_picker_def() -> ComponentDef[DatePickerProps] {
  define_component_with_key(
    @spec.date_picker_spec(),
    date_picker_setup,
    date_picker_props_key,
    props_eq=date_picker_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `DatePicker` (the codegen shape, §4).
pub fn[PProps, Msg, R] date_picker(
  h : @Ui.ViewCtx[PProps],
  selected : @Reactive.Signal[@behaviors.CalDate],
  on_change? : (@behaviors.CalDate) -> Unit,
  id~ : String = "kit-date-picker",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : DatePickerProps = {
    selected,
    on_change: match on_change {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "DatePicker", date_picker_props_key, props, key?)
}

///|
/// `TimeField` props.
pub(all) struct TimeFieldProps {
  time : @Reactive.Signal[@behaviors.TimeOfDay]
  use_24h : Bool
  on_change : ((@behaviors.TimeOfDay, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let time_field_props_key : @Ui.SlotKey[TimeFieldProps] = @Ui.SlotKey::new()

///|
fn time_field_props_eq(a : TimeFieldProps, b : TimeFieldProps) -> Bool {
  physical_equal(a.time, b.time) &&
  a.use_24h == b.use_24h &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn time_apply(
  props_of : () -> TimeFieldProps,
  next : @behaviors.TimeOfDay,
  source : @spec.ActionSource,
) -> @behaviors.TimeOfDay {
  let p = props_of()
  ignore(p.time.set(next))
  match p.on_change {
    Some(cb) => cb(next, source)
    None => ()
  }
  next
}

///|
fn time_agent_hooks(props_of : () -> TimeFieldProps) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      Map([
        ("value", Json::string(p.time.peek().format_24h())),
        ("use_24h", Json::boolean(p.use_24h)),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "step_hour" | "step_minute" => {
          let delta : Int32? = match payload {
            Number(n, ..) => Some(n.to_int())
            _ => None
          }
          match delta {
            Some(d) => {
              let cur = props_of().time.peek()
              let next = if action == "step_hour" {
                cur.step_hour(d)
              } else {
                cur.step_minute(d)
              }
              let now = time_apply(props_of, next, source)
              Ok(Json::string(now.format_24h()))
            }
            None =>
              InvalidAction(
                "step actions expect a number payload for TimeField",
              )
          }
        }
        "set_value" => {
          let target : @behaviors.TimeOfDay? = match payload {
            String(s) => @behaviors.TimeOfDay::parse(s)
            _ => None
          }
          match target {
            Some(t) => {
              let now = time_apply(props_of, t, source)
              Ok(Json::string(now.format_24h()))
            }
            None =>
              InvalidAction("set_value expects an HH:MM payload for TimeField")
          }
        }
        _ => InvalidAction("unsupported TimeField action: " + action)
      }
    },
  )
}

///|
fn time_field_setup(
  _env : KitEnv,
  props_of : () -> TimeFieldProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, TimeFieldProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(time_agent_hooks(props_of))
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let t = p.time.get()
    let value_cls = @skin.part_class(design, "timefield.value")
    let seg_row = fn(
      dec_id : String,
      inc_id : String,
      text : String,
      on_dec : () -> Unit,
      on_inc : () -> Unit,
    ) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
      plain_row(class="items-center gap-1", children=[
        ghost_button(design, "-", dec_id, on_dec),
        slot_el("ui:label", "time-value", value_cls)
        .prop_str("text", text)
        .text_child(text),
        ghost_button(design, "+", inc_id, on_inc),
      ])
    }
    let hour_text = if p.use_24h {
      "\{t.hour}"
    } else {
      let h12 = if t.hour % 12 == 0 { 12 } else { t.hour % 12 }
      "\{h12}"
    }
    let minute_text = if t.minute < 10 { "0\{t.minute}" } else { "\{t.minute}" }
    let children : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [
      seg_row(
        "\{p.id}-h-dec",
        "\{p.id}-h-inc",
        hour_text,
        fn() {
          let cur = props_of().time.peek()
          ignore(
            time_apply(props_of, cur.step_hour(-1), @spec.ActionSource::User),
          )
        },
        fn() {
          let cur = props_of().time.peek()
          ignore(
            time_apply(props_of, cur.step_hour(1), @spec.ActionSource::User),
          )
        },
      ),
      text_el(":", class="text-[13px] font-semibold text-muted-foreground"),
      seg_row(
        "\{p.id}-m-dec",
        "\{p.id}-m-inc",
        minute_text,
        fn() {
          let cur = props_of().time.peek()
          ignore(
            time_apply(props_of, cur.step_minute(-5), @spec.ActionSource::User),
          )
        },
        fn() {
          let cur = props_of().time.peek()
          ignore(
            time_apply(props_of, cur.step_minute(5), @spec.ActionSource::User),
          )
        },
      ),
    ]
    if !p.use_24h {
      children.push(
        text_el(
          if t.hour < 12 {
            "AM"
          } else {
            "PM"
          },
          class="text-[11px] font-semibold text-muted-foreground pl-1",
        ),
      )
    }
    slot_el(
      "ui:hstack",
      "time-root",
      @skin.part_class(design, "timefield.root"),
      role="spinbutton",
      testid?=slot_testid(p.id, p.testid),
    ).children(children)
  }
}

///|
pub fn time_field_def() -> ComponentDef[TimeFieldProps] {
  define_component_with_key(
    @spec.time_field_spec(),
    time_field_setup,
    time_field_props_key,
    props_eq=time_field_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `TimeField` (the codegen shape, §4).
pub fn[PProps, Msg, R] time_field(
  h : @Ui.ViewCtx[PProps],
  time : @Reactive.Signal[@behaviors.TimeOfDay],
  use_24h~ : Bool = true,
  on_change? : (@behaviors.TimeOfDay) -> Unit,
  id~ : String = "kit-time-field",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : TimeFieldProps = {
    time,
    use_24h,
    on_change: match on_change {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "TimeField", time_field_props_key, props, key?)
}
