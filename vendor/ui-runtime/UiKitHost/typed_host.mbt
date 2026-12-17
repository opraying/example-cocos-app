///|
/// Guest host dispatch (`render_typed_instance` + `typed_command`) for all
/// P6a Batch 1–3 typed `UiKitAuthoring` entries (`SegmentedControl`,
/// `StepperControl`, `NumberInput`, `SecureField`, `OtpInput`, `CalendarGrid`,
/// `DatePicker`, `TimeField`, `ColorPicker`, `EmojiPicker`, `AlertDialog`,
/// `TerminalView`, `Carousel`, `CollapsingHeader`, `HoverCard`, `MenuBar`,
/// `ObjectInspector`, `Collapsible`, `NumberRoller`).
let empty_object_value : @UiKitBehaviors.ObjectValue = VObj([])

///|
fn parse_int_wire(s : String) -> Int32? {
  match parse_json_safe(s.trim().to_owned()) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
fn parse_num_wire(s : String) -> Double? {
  @UiHostCore.parse_double_wire(s.trim())
}

///|
fn parse_u32_wire(s : String) -> UInt32? {
  match parse_json_safe(s.trim().to_owned()) {
    Some(Number(n, ..)) => Some(n.to_int().reinterpret_as_uint() & 0xFFFFFFU)
    _ => None
  }
}

///|
fn prop_int(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
  default~ : Int32 = 0,
) -> Int32 {
  match props.get(key) {
    Some(Num(n)) => n.to_int()
    Some(Str(s)) => parse_int_wire(s).unwrap_or(default)
    _ => default
  }
}

///|
fn prop_num_opt(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
) -> Double? {
  match props.get(key) {
    Some(Num(n)) => Some(n)
    Some(Str(s)) => parse_num_wire(s)
    _ => None
  }
}

///|
fn prop_u32(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
  default~ : UInt32 = 0x3b82f6U,
) -> UInt32 {
  match props.get(key) {
    Some(Num(n)) => n.to_int().reinterpret_as_uint() & 0xFFFFFFU
    Some(Str(s)) => parse_u32_wire(s).unwrap_or(default)
    _ => default
  }
}

///|
fn prop_str_array(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
  default~ : Array[String] = [],
) -> Array[String] {
  guard prop_str_opt(props, key) is Some(raw) else { return default }
  guard parse_json_safe(raw) is Some(Array(arr)) else { return default }
  let out : Array[String] = []
  for item in arr {
    match item {
      String(s) => out.push(s)
      _ => ()
    }
  }
  out
}

///|
fn prop_swatches(
  props : Map[String, @UiHostCore.HostPropValue],
) -> Array[UInt32] {
  guard prop_str_opt(props, "swatches") is Some(raw) else {
    return [0xef4444U, 0xf97316U, 0x22c55eU, 0x3b82f6U, 0xa855f7U, 0xec4899U]
  }
  guard parse_json_safe(raw) is Some(Array(arr)) else {
    return [0xef4444U, 0xf97316U, 0x22c55eU, 0x3b82f6U, 0xa855f7U, 0xec4899U]
  }
  let out : Array[UInt32] = []
  for item in arr {
    match item {
      Number(n, ..) => out.push(n.to_int().reinterpret_as_uint() & 0xFFFFFFU)
      _ => ()
    }
  }
  if out.is_empty() {
    [0xef4444U, 0xf97316U, 0x22c55eU, 0x3b82f6U, 0xa855f7U, 0xec4899U]
  } else {
    out
  }
}

///|
fn prop_cal_date(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
) -> @UiKitBehaviors.CalDate {
  match prop_str_opt(props, key) {
    Some(s) =>
      match @UiKitBehaviors.CalDate::parse_iso(s) {
        Some(d) => d
        None => @UiKitBehaviors.CalDate::new(2026, 1, 1)
      }
    None => @UiKitBehaviors.CalDate::new(2026, 1, 1)
  }
}

///|
fn prop_time_of_day(
  props : Map[String, @UiHostCore.HostPropValue],
  key : String,
) -> @UiKitBehaviors.TimeOfDay {
  match prop_str_opt(props, key) {
    Some(s) =>
      match @UiKitBehaviors.TimeOfDay::parse(s) {
        Some(t) => t
        None => @UiKitBehaviors.TimeOfDay::new(9, 0)
      }
    None => @UiKitBehaviors.TimeOfDay::new(9, 0)
  }
}

///|
fn prop_terminal_lines(
  props : Map[String, @UiHostCore.HostPropValue],
) -> Array[@UiKitBehaviors.TerminalLine] {
  let out : Array[@UiKitBehaviors.TerminalLine] = []
  guard prop_str_opt(props, "lines") is Some(raw) else { return out }
  guard parse_json_safe(raw) is Some(Array(arr)) else { return out }
  for item in arr {
    match item {
      String(s) => out.push(@UiKitBehaviors.TerminalLine::new(s))
      Object(obj) => {
        let text = match obj.get("text") {
          Some(String(s)) => s
          _ => ""
        }
        let tone : @UiKitBehaviors.TerminalTone = match obj.get("tone") {
          Some(String("success")) => Success
          Some(String("warn")) => Warn
          Some(String("error")) => Error
          Some(String("dim")) => Dim
          _ => Info
        }
        out.push(@UiKitBehaviors.TerminalLine::new(text, tone~))
      }
      _ => ()
    }
  }
  out
}

///|
fn json_menu_entries(arr : Array[Json]) -> Array[@UiKitBehaviors.MenuEntry] {
  let out : Array[@UiKitBehaviors.MenuEntry] = []
  for item in arr {
    match item {
      Object(obj) => {
        let id = match obj.get("id") {
          Some(String(s)) => s
          _ => ""
        }
        let label = match obj.get("label") {
          Some(String(s)) => s
          _ => id
        }
        let shortcut = match obj.get("shortcut") {
          Some(String(s)) => s
          _ => ""
        }
        let checked = match obj.get("checked") {
          Some(True) => true
          _ => false
        }
        let disabled = match obj.get("disabled") {
          Some(True) => true
          _ => false
        }
        out.push(
          @UiKitBehaviors.menu_item(id, label, shortcut~, checked~, disabled~),
        )
      }
      String(s) => out.push(@UiKitBehaviors.menu_item(s, s))
      _ => ()
    }
  }
  out
}

///|
fn prop_menubar_menus(
  props : Map[String, @UiHostCore.HostPropValue],
) -> Array[@UiKitBehaviors.MenubarMenu] {
  let out : Array[@UiKitBehaviors.MenubarMenu] = []
  guard prop_str_opt(props, "menus") is Some(raw) else { return out }
  guard parse_json_safe(raw) is Some(Array(arr)) else { return out }
  for m in arr {
    match m {
      Object(obj) => {
        let id = match obj.get("id") {
          Some(String(s)) => s
          _ => ""
        }
        let label = match obj.get("label") {
          Some(String(s)) => s
          _ => id
        }
        let items = match obj.get("items") {
          Some(Array(xs)) => json_menu_entries(xs)
          _ => []
        }
        out.push(@UiKitBehaviors.MenubarMenu::new(id, label, items))
      }
      _ => ()
    }
  }
  out
}

///|
fn prop_command_items(
  props : Map[String, @UiHostCore.HostPropValue],
) -> Array[@UiKitBehaviors.CommandItem] {
  let out : Array[@UiKitBehaviors.CommandItem] = []
  guard prop_str_opt(props, "commands") is Some(raw) else { return out }
  guard parse_json_safe(raw) is Some(Array(arr)) else { return out }
  for item in arr {
    match item {
      Object(obj) => {
        let id = match obj.get("id") {
          Some(String(s)) => s
          _ => ""
        }
        let title = match obj.get("label") {
          Some(String(s)) => s
          _ =>
            match obj.get("title") {
              Some(String(s)) => s
              _ => id
            }
        }
        let subtitle = match obj.get("subtitle") {
          Some(String(s)) => s
          _ => ""
        }
        let shortcut = match obj.get("shortcut") {
          Some(String(s)) => s
          _ => ""
        }
        let disabled = match obj.get("disabled") {
          Some(True) => true
          _ => false
        }
        out.push(
          @UiKitBehaviors.CommandItem::new(
            id,
            title,
            subtitle~,
            shortcut~,
            disabled~,
          ),
        )
      }
      String(s) => out.push(@UiKitBehaviors.CommandItem::new(s, s))
      _ => ()
    }
  }
  out
}

///|
fn prop_data_table(
  props : Map[String, @UiHostCore.HostPropValue],
) -> (Array[(String, String)], Array[@UiKitBehaviors.DataTableRow]) {
  let cols = prop_json_pairs(props, "columns")
  let rows : Array[@UiKitBehaviors.DataTableRow] = []
  guard prop_str_opt(props, "rows") is Some(raw) else { return (cols, rows) }
  guard parse_json_safe(raw) is Some(Array(arr)) else { return (cols, rows) }
  for r in arr {
    match r {
      Object(obj) => {
        let id = match obj.get("id") {
          Some(String(s)) => s
          _ => ""
        }
        let cells : Array[String] = []
        match obj.get("cells") {
          Some(Array(cs)) =>
            for cell in cs {
              match cell {
                String(s) => cells.push(s)
                Number(n, ..) => cells.push(n.to_string())
                True => cells.push("true")
                False => cells.push("false")
                _ => ()
              }
            }
          _ => ()
        }
        rows.push(@UiKitBehaviors.DataTableRow::new(id, cells))
      }
      _ => ()
    }
  }
  (cols, rows)
}

///|
fn prop_tree_rows(
  props : Map[String, @UiHostCore.HostPropValue],
) -> Array[@UiKitBehaviors.TreeViewRow] {
  let out : Array[@UiKitBehaviors.TreeViewRow] = []
  guard prop_str_opt(props, "rows") is Some(raw) else { return out }
  guard parse_json_safe(raw) is Some(Array(arr)) else { return out }
  for r in arr {
    match r {
      Object(obj) => {
        let id = match obj.get("id") {
          Some(String(s)) => s
          _ => ""
        }
        let label = match obj.get("label") {
          Some(String(s)) => s
          _ => id
        }
        let depth = match obj.get("depth") {
          Some(Number(n, ..)) => n.to_int()
          _ => 0
        }
        let has_children = match obj.get("has_children") {
          Some(True) => true
          _ => false
        }
        let expanded = match obj.get("expanded") {
          Some(True) => true
          _ => false
        }
        let disabled = match obj.get("disabled") {
          Some(True) => true
          _ => false
        }
        out.push(
          @UiKitBehaviors.TreeViewRow::new(
            id,
            label,
            depth~,
            has_children~,
            expanded~,
            disabled~,
          ),
        )
      }
      _ => ()
    }
  }
  out
}

///|
fn[Node] ensure_typed(inst : KitInstance[Node]) -> TypedSignals {
  match inst.typed {
    Some(t) => t
    None => {
      let t : TypedSignals = {
        str_sigs: Map([]),
        int_sigs: Map([]),
        num_sigs: Map([]),
        u32_sigs: Map([]),
        date_sigs: Map([]),
        time_sigs: Map([]),
        str_arr_sigs: Map([]),
        otp_states: Map([]),
        term_sigs: Map([]),
      }
      inst.typed = Some(t)
      t
    }
  }
}

///|
fn[Node] inst_str_sig(
  inst : KitInstance[Node],
  key : String,
  default~ : String = "",
) -> @Reactive.Signal[String] {
  let t = ensure_typed(inst)
  match t.str_sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_str(inst.props, key, default~))
      t.str_sigs.set(key, s)
      s
    }
  }
}

///|
fn[Node] inst_int_sig(
  inst : KitInstance[Node],
  key : String,
  default~ : Int32 = 0,
) -> @Reactive.Signal[Int32] {
  let t = ensure_typed(inst)
  match t.int_sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_int(inst.props, key, default~))
      t.int_sigs.set(key, s)
      s
    }
  }
}

///|
fn[Node] inst_num_sig(
  inst : KitInstance[Node],
  key : String,
  default~ : Double = 0.0,
) -> @Reactive.Signal[Double] {
  let t = ensure_typed(inst)
  match t.num_sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_num(inst.props, key, default~))
      t.num_sigs.set(key, s)
      s
    }
  }
}

///|
fn[Node] inst_u32_sig(
  inst : KitInstance[Node],
  key : String,
  default~ : UInt32 = 0x3b82f6U,
) -> @Reactive.Signal[UInt32] {
  let t = ensure_typed(inst)
  match t.u32_sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_u32(inst.props, key, default~))
      t.u32_sigs.set(key, s)
      s
    }
  }
}

///|
fn[Node] inst_date_sig(
  inst : KitInstance[Node],
  key : String,
) -> @Reactive.Signal[@UiKitBehaviors.CalDate] {
  let t = ensure_typed(inst)
  match t.date_sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_cal_date(inst.props, key))
      t.date_sigs.set(key, s)
      s
    }
  }
}

///|
fn[Node] inst_time_sig(
  inst : KitInstance[Node],
  key : String,
) -> @Reactive.Signal[@UiKitBehaviors.TimeOfDay] {
  let t = ensure_typed(inst)
  match t.time_sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_time_of_day(inst.props, key))
      t.time_sigs.set(key, s)
      s
    }
  }
}

///|
fn[Node] inst_str_arr_sig(
  inst : KitInstance[Node],
  key : String,
  default~ : Array[String] = ["$"],
) -> @Reactive.Signal[Array[String]] {
  let t = ensure_typed(inst)
  match t.str_arr_sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_str_array(inst.props, key, default~))
      t.str_arr_sigs.set(key, s)
      s
    }
  }
}

///|
fn[Node] inst_term_sig(
  inst : KitInstance[Node],
  key : String,
) -> @Reactive.Signal[Array[@UiKitBehaviors.TerminalLine]] {
  let t = ensure_typed(inst)
  match t.term_sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_terminal_lines(inst.props))
      t.term_sigs.set(key, s)
      s
    }
  }
}

///|
fn[Node] inst_otp_state(inst : KitInstance[Node]) -> @UiKitBehaviors.OtpState {
  let len = prop_int(inst.props, "length", default=6).max(1)
  let alnum = prop_bool(inst.props, "alphanumeric")
  let t = ensure_typed(inst)
  match t.otp_states.get("otp") {
    Some(st) if st.length == len && st.alphanumeric == alnum => st
    _ => {
      let st = @UiKitBehaviors.OtpState::new(length=len, alphanumeric=alnum)
      t.otp_states.set("otp", st)
      st
    }
  }
}

///|
fn[Node] sync_typed_instance_signals(inst : KitInstance[Node]) -> Unit {
  guard inst.typed is Some(t) else { return }
  for key, sig in t.str_sigs {
    if inst.props.contains(key) {
      ignore(sig.set(prop_str(inst.props, key)))
    }
  }
  for key, sig in t.int_sigs {
    if inst.props.contains(key) {
      ignore(sig.set(prop_int(inst.props, key)))
    }
  }
  for key, sig in t.num_sigs {
    if inst.props.contains(key) {
      ignore(sig.set(prop_num(inst.props, key)))
    }
  }
  for key, sig in t.u32_sigs {
    if inst.props.contains(key) {
      ignore(sig.set(prop_u32(inst.props, key)))
    }
  }
  for key, sig in t.date_sigs {
    if inst.props.contains(key) {
      ignore(sig.set(prop_cal_date(inst.props, key)))
    }
  }
  for key, sig in t.time_sigs {
    if inst.props.contains(key) {
      ignore(sig.set(prop_time_of_day(inst.props, key)))
    }
  }
  for key, sig in t.str_arr_sigs {
    if inst.props.contains(key) {
      ignore(sig.set(prop_str_array(inst.props, key)))
    }
  }
  for key, sig in t.term_sigs {
    if inst.props.contains(key) {
      ignore(sig.set(prop_terminal_lines(inst.props)))
    }
  }
}

///|
fn[Node] render_typed_instance(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
  h : @Ui.ViewCtx[Unit],
  id : Int32,
  testid : String,
) -> @Ui.ViewNode[Int32, @Ui.NoEnv]? {
  let props = inst.props
  let eff_id = if !testid.is_empty() { testid } else { "kit-\{id}" }
  match inst.tag {
    "SegmentedControl" => {
      let sig = inst_str_sig(inst, "selected")
      let segs = prop_json_pairs(props, "segments")
      Some(
        @UiKitAuthoring.segmented_control(
          h,
          segs,
          sig,
          on_change=fn(next) {
            props.set("selected", Str(next))
            reg.emit(id, "change", [Str(next)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "StepperControl" => {
      let sig = inst_int_sig(inst, "value")
      Some(
        @UiKitAuthoring.stepper_control(
          h,
          sig,
          min=prop_int(props, "min", default=0),
          max=prop_int(props, "max", default=100),
          step=prop_int(props, "step", default=1),
          label=prop_str(props, "label"),
          on_change=fn(next) {
            props.set("value", Num(next.to_double()))
            reg.emit(id, "change", [Num(next.to_double())])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "NumberInput" => {
      let sig = inst_num_sig(inst, "value")
      Some(
        @UiKitAuthoring.number_input(
          h,
          sig,
          min=prop_num_opt(props, "min"),
          max=prop_num_opt(props, "max"),
          step=prop_num(props, "step", default=1.0),
          label=prop_str(props, "label"),
          disabled=prop_bool(props, "disabled"),
          on_change=fn(next) {
            props.set("value", Num(next))
            reg.emit(id, "change", [Num(next)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "SecureField" => {
      let sig = inst_str_sig(inst, "value")
      let rev_sig = inst_bool_sig(inst, "revealed")
      Some(
        @UiKitAuthoring.secure_field(
          h,
          sig,
          label=prop_str(props, "label"),
          placeholder=prop_str(props, "placeholder"),
          disabled=prop_bool(props, "disabled"),
          revealed=rev_sig,
          on_change=fn(next) {
            props.set("value", Str(next))
            reg.emit(id, "change", [Str(next)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "OtpInput" => {
      let st = inst_otp_state(inst)
      Some(
        @UiKitAuthoring.otp_input(
          h,
          st,
          on_complete=fn(code) {
            props.set("value", Str(code))
            reg.emit(id, "complete", [Str(code)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "CalendarGrid" => {
      let sig = inst_date_sig(inst, "selected")
      Some(
        @UiKitAuthoring.calendar_grid(
          h,
          sig,
          on_change=fn(d) {
            let iso = d.format_iso()
            props.set("selected", Str(iso))
            reg.emit(id, "change", [Str(iso)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "DatePicker" => {
      let sig = inst_date_sig(inst, "selected")
      Some(
        @UiKitAuthoring.date_picker(
          h,
          sig,
          on_change=fn(d) {
            let iso = d.format_iso()
            props.set("selected", Str(iso))
            props.set("open", Bool(false))
            reg.emit(id, "change", [Str(iso)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "TimeField" => {
      let sig = inst_time_sig(inst, "value")
      Some(
        @UiKitAuthoring.time_field(
          h,
          sig,
          use_24h=prop_bool(props, "use_24h", default=true),
          on_change=fn(t) {
            let s = t.format_24h()
            props.set("value", Str(s))
            reg.emit(id, "change", [Str(s)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "ColorPicker" => {
      let sig = inst_u32_sig(inst, "value")
      Some(
        @UiKitAuthoring.color_picker(
          h,
          sig,
          swatches=prop_swatches(props),
          on_change=fn(u) {
            props.set("value", Num(u.to_double()))
            reg.emit(id, "change", [Num(u.to_double())])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "EmojiPicker" => {
      let sig = inst_str_sig(inst, "selected")
      Some(
        @UiKitAuthoring.emoji_picker(
          h,
          selected=sig,
          placeholder=prop_str(props, "placeholder", default="Search emoji..."),
          on_select=fn(g) {
            props.set("selected", Str(g))
            reg.emit(id, "select", [Str(g)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "AlertDialog" => {
      let sig = inst_bool_sig(inst, "open")
      Some(
        @UiKitAuthoring.alert_dialog(
          h,
          open=sig,
          title=prop_str(props, "title", default="Alert"),
          description=prop_str(props, "description"),
          confirm_label=prop_str(props, "confirm_label", default="Confirm"),
          cancel_label=prop_str(props, "cancel_label", default="Cancel"),
          destructive=prop_bool(props, "destructive", default=true),
          close_on_backdrop=prop_bool(props, "close_on_backdrop"),
          on_confirm=fn(_) {
            props.set("open", Bool(false))
            reg.emit(id, "confirm", [])
            refresh_instance(reg, inst)
          },
          on_cancel=fn(_) {
            props.set("open", Bool(false))
            reg.emit(id, "cancel", [])
            refresh_instance(reg, inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "TerminalView" => {
      let sig = inst_term_sig(inst, "lines")
      Some(
        @UiKitAuthoring.terminal_view(
          h,
          sig,
          title=prop_str(props, "title", default="Terminal"),
          prompt=prop_str(props, "prompt", default="$"),
          placeholder=prop_str(props, "placeholder", default="Enter command..."),
          max_lines=prop_int(props, "max_lines", default=200),
          on_command=fn(cmd, _) {
            reg.emit(id, "command", [Str(cmd)])
            bump_instance(inst)
          },
          on_clear=fn(_) {
            props.set("lines", Str("[]"))
            reg.emit(id, "clear", [])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "Carousel" => {
      let sig = inst_int_sig(inst, "active_index")
      let slides : Array[@Ui.ViewNode[Int32, @Ui.NoEnv]] = [
        h.el("ui:vstack").to_node(),
      ]
      Some(
        @UiKitAuthoring.carousel(
          h,
          slides,
          active_index=sig,
          looping=prop_bool(props, "looping", default=true),
          show_dots=prop_bool(props, "show_dots", default=true),
          on_change=fn(idx, _) {
            props.set("active_index", Num(idx.to_double()))
            reg.emit(id, "change", [Num(idx.to_double())])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "CollapsingHeader" => {
      let sig = inst_num_sig(inst, "scroll_offset")
      Some(
        @UiKitAuthoring.collapsing_header(
          h,
          prop_str(props, "title"),
          sig,
          subtitle=prop_str(props, "subtitle"),
          expanded_height=prop_num(props, "expanded_height", default=96.0),
          collapsed_height=prop_num(props, "collapsed_height", default=48.0),
          collapse_range=prop_num(props, "collapse_range", default=80.0),
          id=eff_id,
          testid~,
        ),
      )
    }
    "HoverCard" => {
      let sig = inst_bool_sig(inst, "open")
      let placement : @UiKitBehaviors.OverlaySide = match
        prop_str(props, "placement", default="bottom") {
        "top" => Top
        "left" => Left
        "right" => Right
        _ => Bottom
      }
      Some(
        @UiKitAuthoring.hover_card(
          h,
          open=sig,
          trigger=h.el("ui:vstack").to_node(),
          title=prop_str(props, "title"),
          description=prop_str(props, "description"),
          placement~,
          on_open_change=fn(v, _) {
            props.set("open", Bool(v))
            reg.emit(id, "open_change", [Bool(v)])
            refresh_instance(reg, inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "MenuBar" => {
      let sig = inst_str_sig(inst, "active_menu")
      Some(
        @UiKitAuthoring.menu_bar(
          h,
          prop_menubar_menus(props),
          active_menu=sig,
          on_select=fn(item_id, _) {
            reg.emit(id, "select", [Str(item_id)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "ObjectInspector" => {
      let sig = inst_str_arr_sig(inst, "expanded_ids")
      Some(
        @UiKitAuthoring.object_inspector(
          h,
          empty_object_value,
          expanded=sig,
          query=prop_str(props, "query"),
          limit=prop_int(props, "limit", default=200),
          hide_root=prop_bool(props, "hide_root"),
          on_copy_path=fn(p, _) { reg.emit(id, "copy_path", [Str(p)]) },
          on_load_lazy=fn(p, _) { reg.emit(id, "load_lazy", [Str(p)]) },
          id=eff_id,
          testid~,
        ),
      )
    }
    "Collapsible" => {
      let sig = inst_bool_sig(inst, "open")
      Some(
        @UiKitAuthoring.collapsible(
          h,
          prop_str(props, "title"),
          open=sig,
          content=h.el("ui:vstack").to_node(),
          subtitle=prop_str(props, "subtitle"),
          disabled=prop_bool(props, "disabled"),
          on_change=fn(v, _) {
            props.set("open", Bool(v))
            reg.emit(id, "change", [Bool(v)])
            bump_instance(inst)
          },
          id=eff_id,
          testid~,
        ),
      )
    }
    "NumberRoller" => {
      let sig = inst_int_sig(inst, "value")
      Some(
        @UiKitAuthoring.number_roller(
          h,
          sig,
          prefix=prop_str(props, "prefix"),
          suffix=prop_str(props, "suffix"),
          grouping=prop_bool(props, "grouping", default=true),
          slot_height=prop_num(props, "slot_height", default=28.0),
          font_size=prop_num(props, "font_size", default=22.0),
          id=eff_id,
          testid~,
        ),
      )
    }
    "Card" =>
      Some(
        @UiKitAuthoring.card(
          h,
          title?=prop_str_opt(props, "title"),
          detail?=prop_str_opt(props, "detail"),
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "AspectRatioBox" =>
      Some(
        @UiKitAuthoring.aspect_ratio_box(
          h,
          ratio=prop_num(props, "ratio", default=16.0 / 9.0),
          width=prop_num(props, "width", default=240.0),
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "Popover" =>
      Some(
        @UiKitAuthoring.popover(
          h,
          open_sig=inst_bool_sig(inst, "open"),
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "Tooltip" =>
      Some(
        @UiKitAuthoring.tooltip(
          h,
          text=prop_str(props, "text", default=prop_str(props, "label")),
          open=prop_bool(props, "open", default=true),
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "Checkbox" =>
      Some(
        @UiKitAuthoring.checkbox(
          h,
          checked_sig=inst_bool_sig(inst, "checked"),
          label=prop_str(props, "label", default="Option"),
          disabled=prop_bool(props, "disabled"),
          on_change=fn(next) {
            props.set("checked", Bool(next))
            reg.emit(id, "change", [Bool(next)])
            bump_instance(inst)
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "RadioGroup" =>
      Some(
        @UiKitAuthoring.radio_group(
          h,
          options=prop_json_pairs(props, "options"),
          value_sig=inst_str_sig(inst, "value"),
          direction=prop_str(props, "direction", default="vertical"),
          disabled=prop_bool(props, "disabled"),
          on_change=fn(val) {
            props.set("value", Str(val))
            reg.emit(id, "change", [Str(val)])
            refresh_instance(reg, inst)
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "TextArea" =>
      Some(
        @UiKitAuthoring.text_area(
          h,
          value_sig=inst_str_sig(inst, "value"),
          placeholder=prop_str(props, "placeholder"),
          disabled=prop_bool(props, "disabled"),
          on_input=fn(val) {
            props.set("value", Str(val))
            reg.emit(id, "input", [Str(val)])
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "ToggleGroup" =>
      Some(
        @UiKitAuthoring.toggle_group(
          h,
          options=prop_json_pairs(props, "options"),
          active=prop_str(props, "active", default=prop_str(props, "value")),
          selected_ids=prop_str_array(props, "selected_ids"),
          disabled=prop_bool(props, "disabled"),
          fill=prop_bool(props, "fill"),
          on_toggle=fn(val) {
            props.set("active", Str(val))
            reg.emit(id, "toggle", [Str(val)])
            refresh_instance(reg, inst)
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "Pagination" =>
      Some(
        @UiKitAuthoring.pagination(
          h,
          page_sig=inst_int_sig(inst, "page", default=1),
          total_pages=prop_int(props, "total_pages", default=1),
          disabled=prop_bool(props, "disabled"),
          prev_label=prop_str(props, "prev_label", default="Prev"),
          next_label=prop_str(props, "next_label", default="Next"),
          on_change=fn(p) {
            props.set("page", Num(p.to_double()))
            reg.emit(id, "change", [Num(p.to_double())])
            refresh_instance(reg, inst)
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "Combobox" =>
      Some(
        @UiKitAuthoring.combobox(
          h,
          options=prop_json_pairs(props, "options"),
          query=prop_str(props, "query"),
          placeholder=prop_str(props, "placeholder", default="Search…"),
          open=prop_bool(props, "open"),
          selected=prop_str(props, "selected", default=prop_str(props, "value")),
          on_query=fn(q) {
            props.set("query", Str(q))
            reg.emit(id, "query", [Str(q)])
          },
          on_select=fn(val) {
            props.set("selected", Str(val))
            props.set("open", Bool(false))
            reg.emit(id, "select", [Str(val)])
            refresh_instance(reg, inst)
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "CommandPalette" =>
      Some(
        @UiKitAuthoring.command_palette(
          h,
          open=prop_bool(props, "open"),
          commands=prop_command_items(props),
          query=prop_str(props, "query"),
          placeholder=prop_str(
            props,
            "placeholder",
            default="Type a command…",
          ),
          highlighted=prop_str(props, "highlighted"),
          on_query=fn(q) {
            props.set("query", Str(q))
            reg.emit(id, "query", [Str(q)])
          },
          on_select=fn(cmd_id) {
            props.set("open", Bool(false))
            reg.emit(id, "select", [Str(cmd_id)])
            refresh_instance(reg, inst)
          },
          on_dismiss=fn() {
            props.set("open", Bool(false))
            reg.emit(id, "dismiss", [])
            refresh_instance(reg, inst)
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    "DataTable" => {
      let (cols, rows) = prop_data_table(props)
      Some(
        @UiKitAuthoring.data_table(
          h,
          columns=cols,
          rows~,
          selected_id=prop_str(props, "selected_id"),
          sort_column=prop_str(props, "sort_column"),
          sort_dir=prop_str(props, "sort_dir"),
          on_sort=fn(col_id) { reg.emit(id, "sort", [Str(col_id)]) },
          on_select=fn(row_id) {
            props.set("selected_id", Str(row_id))
            reg.emit(id, "select", [Str(row_id)])
            refresh_instance(reg, inst)
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    }
    "TreeView" =>
      Some(
        @UiKitAuthoring.tree_view(
          h,
          rows=prop_tree_rows(props),
          selected_id=prop_str(props, "selected_id"),
          on_toggle=fn(row_id) { reg.emit(id, "toggle", [Str(row_id)]) },
          on_select=fn(row_id) {
            props.set("selected_id", Str(row_id))
            reg.emit(id, "select", [Str(row_id)])
            refresh_instance(reg, inst)
          },
          class=prop_str(props, "class"),
          testid~,
        ),
      )
    _ => None
  }
}

///|
fn[Node] typed_command(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
  canon : String,
  arg : String,
) -> Result[String, KitHostError]? {
  let id = inst.anchor_id
  let props = inst.props
  match inst.tag {
    "SegmentedControl" =>
      match canon {
        "select" => {
          props.set("selected", Str(arg))
          ignore(inst_str_sig(inst, "selected").set(arg))
          reg.emit(id, "change", [Str(arg)])
          refresh_instance(reg, inst)
          Some(Ok(arg))
        }
        _ =>
          Some(
            Err(
              UnsupportedAction("unsupported SegmentedControl action: \{canon}"),
            ),
          )
      }
    "StepperControl" => {
      let lo = prop_int(props, "min", default=0)
      let hi = prop_int(props, "max", default=100)
      let raw_step = prop_int(props, "step", default=1)
      let step = if raw_step > 0 { raw_step } else { 1 }
      let sig = inst_int_sig(inst, "value")
      let cur = sig.peek()
      let next : Int32? = match canon {
        "increment" => Some((cur + step).max(lo).min(hi))
        "decrement" => Some((cur - step).max(lo).min(hi))
        "set_value" =>
          match parse_int_wire(arg) {
            Some(v) => Some(v.max(lo).min(hi))
            None =>
              return Some(
                Err(BadArgs("set_value expects integer arg, got: \{arg}")),
              )
          }
        _ =>
          return Some(
            Err(
              UnsupportedAction("unsupported StepperControl action: \{canon}"),
            ),
          )
      }
      let v = next.unwrap()
      props.set("value", Num(v.to_double()))
      ignore(sig.set(v))
      reg.emit(id, "change", [Num(v.to_double())])
      refresh_instance(reg, inst)
      Some(Ok(v.to_string()))
    }
    "NumberInput" => {
      if prop_bool(props, "disabled") {
        return Some(Err(UnsupportedAction("NumberInput is disabled")))
      }
      let min_v = prop_num_opt(props, "min")
      let max_v = prop_num_opt(props, "max")
      let raw_step = prop_num(props, "step", default=1.0)
      let step = if raw_step > 0.0 { raw_step } else { 1.0 }
      let sig = inst_num_sig(inst, "value")
      let cur = sig.peek()
      let raw_next = match canon {
        "increment" => cur + step
        "decrement" => cur - step
        "set_value" =>
          match parse_num_wire(arg) {
            Some(v) => v
            None =>
              return Some(
                Err(BadArgs("set_value expects numeric arg, got: \{arg}")),
              )
          }
        _ =>
          return Some(
            Err(UnsupportedAction("unsupported NumberInput action: \{canon}")),
          )
      }
      let lo = match min_v {
        Some(m) => if raw_next < m { m } else { raw_next }
        None => raw_next
      }
      let clamped = match max_v {
        Some(m) => if lo > m { m } else { lo }
        None => lo
      }
      props.set("value", Num(clamped))
      ignore(sig.set(clamped))
      reg.emit(id, "change", [Num(clamped)])
      refresh_instance(reg, inst)
      Some(Ok(clamped.to_string()))
    }
    "SecureField" =>
      match canon {
        "toggle_visibility" => {
          let sig = inst_bool_sig(inst, "revealed")
          let next = !sig.peek()
          props.set("revealed", Bool(next))
          ignore(sig.set(next))
          refresh_instance(reg, inst)
          Some(Ok(next.to_string()))
        }
        "set_value" => {
          props.set("value", Str(arg))
          ignore(inst_str_sig(inst, "value").set(arg))
          reg.emit(id, "change", [Str(arg)])
          refresh_instance(reg, inst)
          Some(Ok(arg))
        }
        _ =>
          Some(
            Err(UnsupportedAction("unsupported SecureField action: \{canon}")),
          )
      }
    "CalendarGrid" | "DatePicker" => {
      let sig = inst_date_sig(inst, "selected")
      let cur = sig.peek()
      match canon {
        "open" if inst.tag == "DatePicker" => {
          props.set("open", Bool(true))
          ignore(inst_bool_sig(inst, "open").set(true))
          refresh_instance(reg, inst)
          Some(Ok("true"))
        }
        "close" if inst.tag == "DatePicker" => {
          props.set("open", Bool(false))
          ignore(inst_bool_sig(inst, "open").set(false))
          refresh_instance(reg, inst)
          Some(Ok("false"))
        }
        "prev_month" if inst.tag == "CalendarGrid" => {
          let next = cur.first_of_month().add_months(-1)
          let iso = next.format_iso()
          props.set("selected", Str(iso))
          ignore(sig.set(next))
          refresh_instance(reg, inst)
          Some(Ok(iso))
        }
        "next_month" if inst.tag == "CalendarGrid" => {
          let next = cur.first_of_month().add_months(1)
          let iso = next.format_iso()
          props.set("selected", Str(iso))
          ignore(sig.set(next))
          refresh_instance(reg, inst)
          Some(Ok(iso))
        }
        "select_day" =>
          match @UiKitBehaviors.CalDate::parse_iso(arg) {
            Some(d) => {
              let iso = d.format_iso()
              props.set("selected", Str(iso))
              if inst.tag == "DatePicker" {
                props.set("open", Bool(false))
              }
              ignore(sig.set(d))
              reg.emit(id, "change", [Str(iso)])
              refresh_instance(reg, inst)
              Some(Ok(iso))
            }
            None =>
              Some(Err(BadArgs("select_day expects YYYY-MM-DD, got: \{arg}")))
          }
        _ =>
          Some(
            Err(UnsupportedAction("unsupported \{inst.tag} action: \{canon}")),
          )
      }
    }
    "TimeField" => {
      let sig = inst_time_sig(inst, "value")
      let cur = sig.peek()
      let next = match canon {
        "step_hour" => {
          let delta = parse_int_wire(arg).unwrap_or(1)
          cur.step_hour(delta)
        }
        "step_minute" => {
          let delta = parse_int_wire(arg).unwrap_or(1)
          cur.step_minute(delta)
        }
        "set_value" =>
          match @UiKitBehaviors.TimeOfDay::parse(arg) {
            Some(t) => t
            None =>
              return Some(Err(BadArgs("set_value expects HH:MM, got: \{arg}")))
          }
        _ =>
          return Some(
            Err(UnsupportedAction("unsupported TimeField action: \{canon}")),
          )
      }
      let s = next.format_24h()
      props.set("value", Str(s))
      ignore(sig.set(next))
      reg.emit(id, "change", [Str(s)])
      refresh_instance(reg, inst)
      Some(Ok(s))
    }
    "ColorPicker" =>
      match canon {
        "set_value" =>
          match parse_u32_wire(arg) {
            Some(u) => {
              props.set("value", Num(u.to_double()))
              ignore(inst_u32_sig(inst, "value").set(u))
              reg.emit(id, "change", [Num(u.to_double())])
              refresh_instance(reg, inst)
              Some(Ok(u.to_string()))
            }
            None =>
              Some(Err(BadArgs("set_value expects numeric color, got: \{arg}")))
          }
        _ =>
          Some(
            Err(UnsupportedAction("unsupported ColorPicker action: \{canon}")),
          )
      }
    "EmojiPicker" =>
      match canon {
        "select" => {
          props.set("selected", Str(arg))
          ignore(inst_str_sig(inst, "selected").set(arg))
          reg.emit(id, "select", [Str(arg)])
          refresh_instance(reg, inst)
          Some(Ok(arg))
        }
        "search" => {
          props.set("query", Str(arg))
          refresh_instance(reg, inst)
          Some(Ok("true"))
        }
        _ =>
          Some(
            Err(UnsupportedAction("unsupported EmojiPicker action: \{canon}")),
          )
      }
    "AlertDialog" => {
      let sig = inst_bool_sig(inst, "open")
      match canon {
        "open" => {
          props.set("open", Bool(true))
          ignore(sig.set(true))
          refresh_instance(reg, inst)
          Some(Ok("true"))
        }
        "close" | "cancel" => {
          let was = sig.peek()
          props.set("open", Bool(false))
          ignore(sig.set(false))
          if was {
            reg.emit(id, "cancel", [])
          }
          refresh_instance(reg, inst)
          Some(Ok("false"))
        }
        "confirm" => {
          let was = sig.peek()
          props.set("open", Bool(false))
          ignore(sig.set(false))
          if was {
            reg.emit(id, "confirm", [])
          }
          refresh_instance(reg, inst)
          Some(Ok("false"))
        }
        _ =>
          Some(
            Err(UnsupportedAction("unsupported AlertDialog action: \{canon}")),
          )
      }
    }
    "TerminalView" => {
      let sig = inst_term_sig(inst, "lines")
      match canon {
        "submit_command" => {
          let cmd = arg.trim().to_owned()
          if cmd.is_empty() {
            return Some(Ok("false"))
          }
          let prompt = prop_str(props, "prompt", default="$")
          let max_lines = prop_int(props, "max_lines", default=200)
          ignore(
            sig.set(
              @UiKitBehaviors.append_terminal_line(
                sig.peek(),
                @UiKitBehaviors.TerminalLine::new("\{prompt} \{cmd}", tone=Info),
                max_lines~,
              ),
            ),
          )
          reg.emit(id, "command", [Str(cmd)])
          refresh_instance(reg, inst)
          Some(Ok("true"))
        }
        "clear" => {
          props.set("lines", Str("[]"))
          ignore(sig.set([]))
          reg.emit(id, "clear", [])
          refresh_instance(reg, inst)
          Some(Ok("true"))
        }
        _ =>
          Some(
            Err(UnsupportedAction("unsupported TerminalView action: \{canon}")),
          )
      }
    }
    "Carousel" => {
      let sig = inst_int_sig(inst, "active_index")
      let cur = sig.peek()
      let looping = prop_bool(props, "looping", default=true)
      let next = match canon {
        "next" => @UiKitBehaviors.carousel_step_index(cur, 1, 3, looping~)
        "prev" => @UiKitBehaviors.carousel_step_index(cur, -1, 3, looping~)
        "select" =>
          match parse_int_wire(arg) {
            Some(v) => v.max(0)
            None =>
              return Some(
                Err(BadArgs("select expects integer index, got: \{arg}")),
              )
          }
        _ =>
          return Some(
            Err(UnsupportedAction("unsupported Carousel action: \{canon}")),
          )
      }
      props.set("active_index", Num(next.to_double()))
      ignore(sig.set(next))
      reg.emit(id, "change", [Num(next.to_double())])
      refresh_instance(reg, inst)
      Some(Ok(next.to_string()))
    }
    "HoverCard" => {
      let sig = inst_bool_sig(inst, "open")
      let want = match canon {
        "open" => true
        "close" => false
        _ =>
          return Some(
            Err(UnsupportedAction("unsupported HoverCard action: \{canon}")),
          )
      }
      if sig.peek() != want {
        props.set("open", Bool(want))
        ignore(sig.set(want))
        reg.emit(id, "open_change", [Bool(want)])
        refresh_instance(reg, inst)
      }
      Some(Ok(want.to_string()))
    }
    "MenuBar" => {
      let sig = inst_str_sig(inst, "active_menu")
      match canon {
        "open_menu" => {
          props.set("active_menu", Str(arg))
          ignore(sig.set(arg))
          refresh_instance(reg, inst)
          Some(Ok(arg))
        }
        "close" => {
          props.set("active_menu", Str(""))
          ignore(sig.set(""))
          refresh_instance(reg, inst)
          Some(Ok("true"))
        }
        "select" => {
          props.set("active_menu", Str(""))
          ignore(sig.set(""))
          reg.emit(id, "select", [Str(arg)])
          refresh_instance(reg, inst)
          Some(Ok(arg))
        }
        _ =>
          Some(Err(UnsupportedAction("unsupported MenuBar action: \{canon}")))
      }
    }
    "ObjectInspector" => {
      let sig = inst_str_arr_sig(inst, "expanded_ids")
      let next = sig.peek().copy()
      let was = next.contains(arg)
      let want = match canon {
        "toggle" => !was
        "expand" => true
        "collapse" => false
        _ =>
          return Some(
            Err(
              UnsupportedAction("unsupported ObjectInspector action: \{canon}"),
            ),
          )
      }
      if want && !was {
        next.push(arg)
      } else if !want && was {
        next.retain(fn(x) { x != arg })
      }
      ignore(sig.set(next))
      props.set(
        "expanded_ids",
        Str(Json::array(next.map(Json::string)).stringify()),
      )
      refresh_instance(reg, inst)
      Some(Ok(want.to_string()))
    }
    "Collapsible" => {
      if prop_bool(props, "disabled") {
        return Some(Err(UnsupportedAction("Collapsible is disabled")))
      }
      let sig = inst_bool_sig(inst, "open")
      let next = match canon {
        "toggle" => !sig.peek()
        "open" => true
        "close" => false
        _ =>
          return Some(
            Err(UnsupportedAction("unsupported Collapsible action: \{canon}")),
          )
      }
      props.set("open", Bool(next))
      ignore(sig.set(next))
      reg.emit(id, "change", [Bool(next)])
      refresh_instance(reg, inst)
      Some(Ok(next.to_string()))
    }
    "NumberRoller" =>
      match canon {
        "set_value" =>
          match parse_int_wire(arg) {
            Some(v) => {
              props.set("value", Num(v.to_double()))
              ignore(inst_int_sig(inst, "value").set(v))
              refresh_instance(reg, inst)
              Some(Ok(v.to_string()))
            }
            None =>
              Some(Err(BadArgs("set_value expects integer value, got: \{arg}")))
          }
        _ =>
          Some(
            Err(UnsupportedAction("unsupported NumberRoller action: \{canon}")),
          )
      }
    _ => None
  }
}
