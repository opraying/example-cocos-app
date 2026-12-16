///|
/// Native HTML mappings for the 6 system extended views
/// (`ui:custom:text_area`, `radio`, `stepper`, `date_picker`, `color_well`,
/// `glass_view`). Props and events keep `HostAppKit/appkit_system_views.mbt`'s
/// wire shape (`Edit`, `Press`, `ChangeNum`, `ChangeNum(epoch_ms)`,
/// `ChangeStr("#rrggbb")`). Every `DomNativeSurface` registers them; a
/// host-supplied `define_view` (before or after) always wins.

///|
priv struct DomSystemView {
  input : @Dom.Element
  label : @Dom.Element?
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut checked : Bool
  mut controlled : Bool
  mut num : Double
  mut min : Double
  mut max : Double
  mut date_mode : String
  mut syncing : Bool
  mut is_composing : Bool
  doc : @Dom.Document
}

///|
fn new_dom_system_view(
  doc : @Dom.Document,
  input : @Dom.Element,
  label? : @Dom.Element,
) -> DomSystemView {
  {
    input,
    label,
    emit: None,
    disabled: false,
    checked: false,
    controlled: false,
    num: 0.0,
    min: -1.0e300,
    max: 1.0e300,
    date_mode: "date",
    syncing: false,
    is_composing: false,
    doc,
  }
}

///|
fn DomSystemView::fire(
  self : DomSystemView,
  ev : @UiHostCore.HostEvent,
) -> Unit {
  if self.syncing || self.disabled {
    return
  }
  match self.emit {
    Some(f) => f(ev)
    None => ()
  }
}

///|
fn dom_input_value(el : @Dom.Element) -> String {
  let v = el.as_any().get_prop("value")
  if @JsRuntime.is_nullish(v) {
    ""
  } else {
    v.to_string()
  }
}

///|
fn DomSystemView::write_value(self : DomSystemView, v : String) -> Unit {
  if self.is_composing {
    return
  }
  let prev = self.syncing
  self.syncing = true
  ignore(set_dom_input_value_preserving_selection(self.doc, self.input, v))
  self.syncing = prev
}

///|
fn DomSystemView::set_disabled(self : DomSystemView, b : Bool) -> Unit {
  self.disabled = b
  self.input.as_any().set_prop("disabled", @JsRuntime.any(b))
  if b {
    set_attr_safe(self.input, "disabled", "")
  } else {
    remove_attr_safe(self.input, "disabled")
  }
}

///|
/// HTML `<input type>` for a `date_picker` `dateMode`.
fn dom_date_input_type(mode : String) -> String {
  match mode {
    "time" => "time"
    "datetime" => "datetime-local"
    _ => "date"
  }
}

///|
fn DomSystemView::sync_date(self : DomSystemView) -> Unit {
  set_attr_safe(self.input, "type", dom_date_input_type(self.date_mode))
  self.write_value(@UiHostCore.format_date_wire(self.num, self.date_mode))
}

///|
/// Build a `HostCustomViewSpec` whose `create` registers `build()`'s outer
/// element, wires `listen` (subscriptions are owned by the DOM node so
/// `destroy_node` / `close` cancel them) and routes `set_prop` to `apply`.
fn DomNativeSurface::system_view_spec(
  self : DomNativeSurface,
  build : () -> (@Dom.Element, DomSystemView),
  listen : (DomSystemView) -> Array[@JsRuntime.Subscription],
  apply : (DomSystemView, @UiHostCore.HostProp) -> Unit,
  run_command? : (DomSystemView, String, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    String,
  ],
  controlled_props~ : Array[String] = [],
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, DomSystemView] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let (outer, st) = build()
      let id = self.register_view(outer)
      match self.nodes.get(id) {
        Some(node) => node.subs.push_iter(listen(st).iter())
        None => ()
      }
      states[id] = st
      id
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        Disabled(b) => st.set_disabled(b)
        _ => apply(st, prop)
      }
    },
    run_command?=run_command.map(fn(cmd_fn) {
      fn(id, name, arg) {
        match states.get(id) {
          Some(st) => cmd_fn(st, name, arg)
          None => Err("system_view: unknown view id \{id}")
        }
      }
    }),
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
    controlled_props~,
  )
}

///|
fn DomNativeSurface::make_dom_text_area_spec(
  self : DomNativeSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let ta = self.take_adopted_or_create_el("textarea")
      add_class(ta, "uin-input")
      add_class(ta, "uin-text-area")
      set_attr_safe(ta, "role", "textbox")
      set_attr_safe(ta, "aria-multiline", "true")
      (ta, new_dom_system_view(self.doc, ta))
    },
    fn(st) {
      attach_dom_ime_listeners(
        st.input,
        fn() { st.is_composing },
        fn(v) { st.is_composing = v },
        fn(v) { st.fire(Edit(v)) },
      )
    },
    fn(st, prop) {
      match prop {
        Value(s) => st.write_value(s)
        Placeholder(s) =>
          if s.is_empty() {
            remove_attr_safe(st.input, "placeholder")
          } else {
            set_attr_safe(st.input, "placeholder", s)
          }
        _ => ()
      }
    },
  )
}

///|
fn DomNativeSurface::make_dom_radio_spec(
  self : DomNativeSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let lbl = create_el_or_abort(self.doc, "label")
      lbl.set_class_name("uin-radio")
      let inp = create_el_or_abort(self.doc, "input")
      set_attr_safe(inp, "type", "radio")
      let text = create_el_or_abort(self.doc, "span")
      ignore(lbl.append_child(inp.as_node())) catch {
        _ => ()
      }
      ignore(lbl.append_child(text.as_node())) catch {
        _ => ()
      }
      (lbl, new_dom_system_view(self.doc, inp, label=text))
    },
    fn(st) {
      [
        st.input.on("click", fn(_ev) {
          // Controlled: the app owns `checked`; revert the browser's local
          // toggle and report the click as `Press` (AppKit NSButton radio).
          st.input.as_any().set_prop("checked", @JsRuntime.any(st.checked))
          st.fire(Press)
        }),
      ]
    },
    fn(st, prop) {
      match prop {
        Title(t) =>
          match st.label {
            Some(span) => span.set_text_content(t)
            None => ()
          }
        Checked(b) => {
          st.checked = b
          st.input.as_any().set_prop("checked", @JsRuntime.any(b))
          set_attr_safe(
            st.input,
            "aria-checked",
            if b {
              "true"
            } else {
              "false"
            },
          )
        }
        _ => ()
      }
    },
  )
}

///|
fn DomNativeSurface::make_dom_stepper_spec(
  self : DomNativeSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let inp = create_el_or_abort(self.doc, "input")
      inp.set_class_name("uin-input uin-stepper")
      set_attr_safe(inp, "type", "number")
      set_attr_safe(inp, "role", "spinbutton")
      set_attr_safe(inp, "min", "0")
      set_attr_safe(inp, "max", "100")
      set_attr_safe(inp, "step", "1")
      let st = new_dom_system_view(self.doc, inp)
      st.min = 0.0
      st.max = 100.0
      (inp, st)
    },
    fn(st) {
      [
        st.input.on("input", fn(_ev) {
          let raw = st.input.as_any().get_prop("valueAsNumber")
          if @JsRuntime.is_nullish(raw) {
            return
          }
          let v : Double = @JsRuntime.from_any(raw)
          if v != v {
            return // NaN: empty / partial input
          }
          let clamped = v.max(st.min).min(st.max)
          if clamped != st.num {
            st.num = clamped
            st.fire(ChangeNum(clamped))
          }
        }),
      ]
    },
    fn(st, prop) {
      match prop {
        NumValue(v) => {
          st.num = v
          st.write_value(v.to_string())
        }
        Min(v) => {
          st.min = v
          set_attr_safe(st.input, "min", v.to_string())
        }
        Max(v) => {
          st.max = v
          set_attr_safe(st.input, "max", v.to_string())
        }
        Step(v) => if v > 0.0 { set_attr_safe(st.input, "step", v.to_string()) }
        _ => ()
      }
    },
  )
}

///|
fn DomNativeSurface::make_dom_date_picker_spec(
  self : DomNativeSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let inp = create_el_or_abort(self.doc, "input")
      inp.set_class_name("uin-input uin-date-picker")
      let st = new_dom_system_view(self.doc, inp)
      st.sync_date()
      (inp, st)
    },
    fn(st) {
      [
        st.input.on("change", fn(_ev) {
          match
            @UiHostCore.parse_date_wire(
              dom_input_value(st.input),
              st.date_mode,
              base_ms=st.num,
            ) {
            Some(ms) => {
              st.num = ms
              st.fire(ChangeNum(ms))
            }
            None => ()
          }
        }),
      ]
    },
    fn(st, prop) {
      match prop {
        NumValue(ms) => {
          st.num = ms
          st.sync_date()
        }
        CustomProp("dateMode", Str(mode)) => {
          st.date_mode = mode
          st.sync_date()
        }
        CustomProp("dateModeCode", Num(code)) => {
          st.date_mode = @UiHostCore.date_mode_from_code(code)
          st.sync_date()
        }
        _ => ()
      }
    },
  )
}

///|
fn DomNativeSurface::make_dom_color_well_spec(
  self : DomNativeSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let inp = create_el_or_abort(self.doc, "input")
      inp.set_class_name("uin-color-well")
      set_attr_safe(inp, "type", "color")
      (inp, new_dom_system_view(self.doc, inp))
    },
    fn(st) {
      [
        st.input.on("input", fn(_ev) {
          match @UiHostCore.normalize_hex_color(dom_input_value(st.input)) {
            Some(hex) => st.fire(ChangeStr(hex))
            None => ()
          }
        }),
      ]
    },
    fn(st, prop) {
      match prop {
        Value(raw) =>
          match @UiHostCore.normalize_hex_color(raw) {
            Some(hex) => st.write_value(hex)
            None => ()
          }
        _ => ()
      }
    },
  )
}

///|
fn DomNativeSurface::make_dom_glass_view_spec(
  self : DomNativeSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let el = create_el_or_abort(self.doc, "div")
      el.set_class_name("uin-vstack uin-glass")
      (el, new_dom_system_view(self.doc, el))
    },
    fn(_) { [] },
    fn(st, prop) {
      match prop {
        CustomProp("material", Str(mat)) =>
          if mat == "clear" {
            add_class(st.input, "uin-glass-clear")
          } else {
            remove_class(st.input, "uin-glass-clear")
          }
        _ => ()
      }
    },
  )
}

///|
fn DomNativeSurface::make_dom_switch_spec(
  self : DomNativeSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let apply_checked = fn(st : DomSystemView, b : Bool) {
    st.checked = b
    st.input.as_any().set_prop("checked", @JsRuntime.any(b))
    set_attr_safe(st.input, "aria-checked", if b { "true" } else { "false" })
  }
  self.system_view_spec(
    fn() {
      let lbl = create_el_or_abort(self.doc, "label")
      lbl.set_class_name("uin-switch")
      let inp = create_el_or_abort(self.doc, "input")
      set_attr_safe(inp, "type", "checkbox")
      set_attr_safe(inp, "role", "switch")
      set_attr_safe(inp, "aria-checked", "false")
      let text = create_el_or_abort(self.doc, "span")
      ignore(lbl.append_child(inp.as_node())) catch {
        _ => ()
      }
      ignore(lbl.append_child(text.as_node())) catch {
        _ => ()
      }
      (lbl, new_dom_system_view(self.doc, inp, label=text))
    },
    fn(st) {
      [
        st.input.on("click", fn(_ev) {
          if st.disabled {
            st.input.as_any().set_prop("checked", @JsRuntime.any(st.checked))
            return
          }
          let next = !st.checked
          if st.controlled {
            // Controlled: revert any browser toggle until the app updates `checked`.
            st.input.as_any().set_prop("checked", @JsRuntime.any(st.checked))
          } else {
            apply_checked(st, next)
          }
          st.fire(ChangeBool(next))
        }),
      ]
    },
    fn(st, prop) {
      match prop {
        Checked(b) => {
          st.controlled = true
          apply_checked(st, b)
        }
        Title(t) => {
          match st.label {
            Some(span) => span.set_text_content(t)
            None => ()
          }
          if t.is_empty() {
            remove_attr_safe(st.input, "aria-label")
          } else {
            set_attr_safe(st.input, "aria-label", t)
          }
        }
        _ => ()
      }
    },
    run_command=fn(st, name, arg) {
      match name {
        "get_checked" => Ok(Bool(st.checked))
        "set_checked" => {
          let b = match arg {
            Bool(v) => v
            _ => return Err("switch: set_checked expects a Bool argument")
          }
          if st.disabled {
            return Ok(Bool(st.checked))
          }
          if !st.controlled {
            apply_checked(st, b)
          }
          st.fire(ChangeBool(b))
          Ok(Bool(st.checked))
        }
        _ => Err("switch: unknown command \{name}")
      }
    },
    controlled_props=["checked"],
  )
}

///|
/// Register the system extended views (plus `ui:custom:switch`) on `self`
/// (called by `DomNativeSurface::new`). Names already defined are left untouched.
pub fn DomNativeSurface::register_system_views(self : DomNativeSurface) -> Unit {
  let specs : Array[(String, () -> @UiHostCore.HostCustomViewSpec[Int32])] = [
    ("text_area", fn() { self.make_dom_text_area_spec() }),
    ("radio", fn() { self.make_dom_radio_spec() }),
    ("stepper", fn() { self.make_dom_stepper_spec() }),
    ("date_picker", fn() { self.make_dom_date_picker_spec() }),
    ("color_well", fn() { self.make_dom_color_well_spec() }),
    ("glass_view", fn() { self.make_dom_glass_view_spec() }),
    ("switch", fn() { self.make_dom_switch_spec() }),
  ]
  for entry in specs {
    if !self.custom_views.contains(entry.0) {
      self.custom_views[entry.0] = (entry.1)()
    }
  }
}
