///|
/// Portable fallbacks for the OS-native system extended views
/// (`@UiHostCore.system_view_names()`). When a backend registers no native
/// `define_view` for one of them, `UiHostSession` installs the matching spec
/// on first use instead of rendering an empty host view.
///
/// Every fallback is composed only from standard `NativeKind`s the backend
/// already implements (`HStack`/`VStack`/`ZStack`, `Button`, `Label`,
/// `Checkbox`, `TextField`). The session-visible node is a plain container;
/// the inner parts are owned by the spec (the session never sees them), so the
/// spec translates their native events into the SAME wire shape as
/// `HostAppKit/appkit_system_views.mbt`:
///
/// | view | parts | emits |
/// | --- | --- | --- |
/// | `text_area` | `TextField` | `Edit(text)` |
/// | `radio` | `Checkbox` (radio semantics: stays controlled by `checked`) | `Press` |
/// | `stepper` | `Button("−")`, `Label(value)`, `Button("+")` | `ChangeNum(value)` |
/// | `date_picker` | `TextField` with ISO `format_date_wire` validation | `ChangeNum(epoch_ms)` |
/// | `color_well` | swatch `ZStack` + hex `TextField` | `ChangeStr("#rrggbb")` |
/// | `glass_view` | none: `VStack` with a `SubtleCard` surface | — |

///|
priv struct SystemFallbackState[Node] {
  outer : Node
  parts : Array[Node]
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut checked : Bool
  mut num : Double
  mut min : Double
  mut max : Double
  mut step : Double
  mut text : String
  mut date_mode : String
  mut applying : Bool
  mut pad_w : Double
  mut pad_h : Double
  mut cached_part_sizes : Array[(Double, Double)]?
}

///|
const SYSTEM_FALLBACK_GAP : Double = 4.0

///|
const SYSTEM_FALLBACK_SWATCH : Double = 20.0

///|
fn[Node] find_system_fallback(
  entries : Array[SystemFallbackState[Node]],
  node : Node,
) -> SystemFallbackState[Node]? {
  // `Node` carries no `Eq` bound on `UiHostSession`; backend node handles are
  // value ids (or unique objects), so identity is the right comparison.
  for st in entries {
    if physical_equal(st.outer, node) {
      return Some(st)
    }
  }
  None
}

///|
fn[Node] find_system_fallback_cached(
  entries : Array[SystemFallbackState[Node]],
  last : Ref[SystemFallbackState[Node]?],
  node : Node,
) -> SystemFallbackState[Node]? {
  match last.val {
    Some(st) if physical_equal(st.outer, node) => return Some(st)
    _ => ()
  }
  match find_system_fallback(entries, node) {
    Some(st) => {
      last.val = Some(st)
      Some(st)
    }
    None => None
  }
}

///|
/// Write `prop` onto a spec-owned part while suppressing any synchronous
/// echo event the backend fires from `set_prop` (controlled widgets).
fn[Node] set_fallback_part(
  host : @HostDriverCore.HostOps[Node],
  st : SystemFallbackState[Node],
  part : Node,
  prop : @UiHostCore.HostProp,
) -> Unit {
  let prev = st.applying
  st.applying = true
  (host.set_prop)(part, prop)
  st.applying = prev
}

///|
fn[Node] emit_fallback_event(
  st : SystemFallbackState[Node],
  ev : @UiHostCore.HostEvent,
) -> Unit {
  if st.disabled {
    return
  }
  match st.emit {
    Some(f) => f(ev)
    None => ()
  }
}

///|
fn format_stepper_value(v : Double) -> String {
  if v == v.floor() && v.abs() < 1.0e15 {
    v.to_int64().to_string()
  } else {
    v.to_string()
  }
}

///|
fn date_placeholder(mode : String) -> String {
  match mode {
    "time" => "HH:MM"
    "datetime" => "YYYY-MM-DDTHH:MM"
    _ => "YYYY-MM-DD"
  }
}

///|
fn[Node] refresh_date_field(
  host : @HostDriverCore.HostOps[Node],
  st : SystemFallbackState[Node],
) -> Unit {
  guard st.parts.get(0) is Some(field) else { return }
  set_fallback_part(
    host,
    st,
    field,
    Value(@UiHostCore.format_date_wire(st.num, st.date_mode)),
  )
  set_fallback_part(
    host,
    st,
    field,
    Placeholder(date_placeholder(st.date_mode)),
  )
}

///|
fn[Node] paint_color_swatch(
  paint_swatch : ((Node, String) -> Unit)?,
  st : SystemFallbackState[Node],
) -> Unit {
  guard paint_swatch is Some(f) else { return }
  guard st.parts.get(0) is Some(swatch) else { return }
  f(swatch, st.text)
}

///|
fn[Node] nudge_fallback_stepper(
  host : @HostDriverCore.HostOps[Node],
  st : SystemFallbackState[Node],
  dir : Double,
) -> Unit {
  if st.disabled {
    return
  }
  let raw = st.num + dir * st.step
  let next = if raw < st.min {
    st.min
  } else if raw > st.max {
    st.max
  } else {
    raw
  }
  if next == st.num {
    return
  }
  st.num = next
  match st.parts.get(1) {
    Some(label) =>
      set_fallback_part(host, st, label, Text(format_stepper_value(next)))
    None => ()
  }
  emit_fallback_event(st, ChangeNum(next))
}

///|
fn[Node] create_system_fallback(
  host : @HostDriverCore.HostOps[Node],
  name : String,
  entries : Array[SystemFallbackState[Node]],
  paint_swatch : ((Node, String) -> Unit)?,
) -> Node {
  let outer_kind : @UiHostCore.NativeKind = match name {
    "text_area" | "glass_view" => VStack
    _ => HStack
  }
  let outer = (host.create_node)(outer_kind)
  let st : SystemFallbackState[Node] = {
    outer,
    parts: [],
    emit: None,
    disabled: false,
    checked: false,
    num: 0.0,
    min: 0.0,
    max: 100.0,
    step: 1.0,
    text: "",
    date_mode: "date",
    applying: false,
    pad_w: 0.0,
    pad_h: 0.0,
    cached_part_sizes: None,
  }
  entries.push(st)
  fn add_part(
    kind : @UiHostCore.NativeKind,
    on_event : (Node, @UiHostCore.HostEvent) -> Unit,
  ) -> Node {
    let part = (host.create_node)(kind)
    (host.insert_before)(outer, part, None)
    (host.set_listener)(
      part,
      Some(fn(ev) { if !st.applying { on_event(part, ev) } }),
    )
    st.parts.push(part)
    part
  }

  match name {
    "radio" => {
      let cb = add_part(Checkbox, fn(part, ev) {
        if ev is ChangeBool(_) {
          // Radio semantics: a click never toggles locally; the app owns
          // `checked` and re-renders it from the emitted `Press`.
          set_fallback_part(host, st, part, Checked(st.checked))
          emit_fallback_event(st, Press)
        }
      })
      set_fallback_part(host, st, cb, CustomProp("role", Str("radio")))
    }
    "stepper" => {
      let minus = add_part(Button, fn(_, ev) {
        if ev is Press {
          nudge_fallback_stepper(host, st, -1.0)
        }
      })
      let value_label = add_part(Label, fn(_, _) { () })
      let plus = add_part(Button, fn(_, ev) {
        if ev is Press {
          nudge_fallback_stepper(host, st, 1.0)
        }
      })
      set_fallback_part(host, st, minus, Title("\u{2212}"))
      set_fallback_part(
        host,
        st,
        value_label,
        Text(format_stepper_value(st.num)),
      )
      set_fallback_part(host, st, plus, Title("+"))
      (host.set_prop)(outer, Spacing(SYSTEM_FALLBACK_GAP))
    }
    "text_area" =>
      ignore(
        add_part(TextField, fn(_, ev) {
          if ev is Edit(s) {
            st.text = s
            emit_fallback_event(st, Edit(s))
          }
        }),
      )
    "date_picker" => {
      ignore(
        add_part(TextField, fn(_, ev) {
          if ev is Edit(s) {
            match @UiHostCore.parse_date_wire(s, st.date_mode, base_ms=st.num) {
              Some(ms) => {
                st.num = ms
                emit_fallback_event(st, ChangeNum(ms))
              }
              None => ()
            }
          }
        }),
      )
      refresh_date_field(host, st)
    }
    "color_well" => {
      let swatch = add_part(ZStack, fn(_, _) { () })
      set_fallback_part(host, st, swatch, Width(SYSTEM_FALLBACK_SWATCH))
      set_fallback_part(host, st, swatch, Height(SYSTEM_FALLBACK_SWATCH))
      let field = add_part(TextField, fn(_, ev) {
        if ev is Edit(s) {
          match @UiHostCore.normalize_hex_color(s) {
            Some(hex) => {
              st.text = hex
              paint_color_swatch(paint_swatch, st)
              emit_fallback_event(st, ChangeStr(hex))
            }
            None => ()
          }
        }
      })
      set_fallback_part(host, st, field, Placeholder("#rrggbb"))
      (host.set_prop)(outer, Spacing(SYSTEM_FALLBACK_GAP))
    }
    "glass_view" => (host.set_prop)(outer, Surface(SubtleCard))
    _ => ()
  }
  outer
}

///|
fn[Node] apply_system_fallback_prop(
  host : @HostDriverCore.HostOps[Node],
  name : String,
  st : SystemFallbackState[Node],
  prop : @UiHostCore.HostProp,
  paint_swatch : ((Node, String) -> Unit)?,
) -> Unit {
  st.cached_part_sizes = None
  match (name, prop) {
    (_, Disabled(b)) => {
      st.disabled = b
      for part in st.parts {
        set_fallback_part(host, st, part, Disabled(b))
      }
    }
    ("radio", Title(_) | Color(_)) =>
      for part in st.parts {
        set_fallback_part(host, st, part, prop)
      }
    ("radio", Checked(b)) => {
      st.checked = b
      for part in st.parts {
        set_fallback_part(host, st, part, Checked(b))
      }
    }
    ("stepper", NumValue(v)) => {
      st.num = v
      match st.parts.get(1) {
        Some(label) =>
          set_fallback_part(host, st, label, Text(format_stepper_value(v)))
        None => ()
      }
    }
    ("stepper", Min(v)) => st.min = v
    ("stepper", Max(v)) => st.max = v
    ("stepper", Step(v)) => if v > 0.0 { st.step = v }
    ("text_area", Value(s)) => {
      st.text = s
      for part in st.parts {
        set_fallback_part(host, st, part, Value(s))
      }
    }
    ("text_area", Placeholder(_)) =>
      for part in st.parts {
        set_fallback_part(host, st, part, prop)
      }
    ("date_picker", NumValue(ms)) => {
      st.num = ms
      refresh_date_field(host, st)
    }
    ("date_picker", CustomProp("dateMode", Str(mode))) => {
      st.date_mode = mode
      refresh_date_field(host, st)
    }
    ("date_picker", CustomProp("dateModeCode", Num(code))) => {
      st.date_mode = @UiHostCore.date_mode_from_code(code)
      refresh_date_field(host, st)
    }
    ("color_well", Value(raw)) =>
      match @UiHostCore.normalize_hex_color(raw) {
        Some(hex) => {
          st.text = hex
          match st.parts.get(1) {
            Some(field) => set_fallback_part(host, st, field, Value(hex))
            None => ()
          }
          paint_color_swatch(paint_swatch, st)
        }
        None => ()
      }
    ("glass_view", Padding(ins)) => {
      st.pad_w = ins.left + ins.right
      st.pad_h = ins.top + ins.bottom
    }
    _ => ()
  }
}

///|
fn[Node] fallback_part_size(
  host : @HostDriverCore.HostOps[Node],
  name : String,
  index : Int32,
  part : Node,
) -> (Double, Double) {
  match (name, index) {
    ("color_well", 0) => (SYSTEM_FALLBACK_SWATCH, SYSTEM_FALLBACK_SWATCH)
    _ => {
      let (w, h) = (host.measure_leaf)(part, None, None)
      match (name, index) {
        ("color_well", 1) =>
          (w.max(72.0).min(120.0), h.max(SYSTEM_FALLBACK_SWATCH))
        ("date_picker", 0) => (w.max(110.0), h.max(24.0))
        ("stepper", 1) => (w.max(16.0), h)
        _ => (w, h)
      }
    }
  }
}

///|
fn[Node] measure_system_fallback(
  host : @HostDriverCore.HostOps[Node],
  name : String,
  st : SystemFallbackState[Node],
  avail_w : Double?,
  avail_h : Double?,
) -> (Double, Double) {
  match name {
    "glass_view" => (st.pad_w.max(48.0), st.pad_h.max(48.0))
    "text_area" => {
      // Same intrinsic box as AppKit's NSTextView-in-NSScrollView.
      let w = match avail_w {
        Some(aw) if aw > 0.0 => aw.min(240.0).max(120.0)
        _ => 240.0
      }
      let h = match avail_h {
        Some(ah) if ah > 0.0 => ah.min(96.0).max(60.0)
        _ => 96.0
      }
      (w, h)
    }
    _ => {
      let mut w = 0.0
      let mut h = 0.0
      let sizes : Array[(Double, Double)] = []
      for i, part in st.parts {
        let (pw, ph) = fallback_part_size(host, name, i, part)
        sizes.push((pw, ph))
        if i > 0 {
          w += SYSTEM_FALLBACK_GAP
        }
        w += pw
        h = h.max(ph)
      }
      st.cached_part_sizes = Some(sizes)
      (w, h)
    }
  }
}

///|
/// Position spec-owned parts inside the container (engine-layout hosts only;
/// CSS hosts lay them out through the container's flex class).
fn[Node] layout_system_fallback(
  host : @HostDriverCore.HostOps[Node],
  name : String,
  st : SystemFallbackState[Node],
  w : Double,
  h : Double,
) -> Unit {
  match name {
    "glass_view" => ()
    "stepper" | "color_well" => {
      // Part 1 (stepper value label / color hex field) absorbs the slack.
      let sizes = match st.cached_part_sizes {
        Some(cached) if cached.length() == st.parts.length() => cached
        _ => {
          let measured = st.parts.mapi(fn(i, part) {
            fallback_part_size(host, name, i, part)
          })
          st.cached_part_sizes = Some(measured)
          measured
        }
      }
      let mut fixed = 0.0
      for i, sz in sizes {
        if i != 1 {
          fixed += sz.0
        }
        if i > 0 {
          fixed += SYSTEM_FALLBACK_GAP
        }
      }
      let mut x = 0.0
      for i, part in st.parts {
        let pw = if i == 1 { (w - fixed).max(0.0) } else { sizes[i].0 }
        let ph = if name == "color_well" && i == 1 {
          h
        } else {
          sizes[i].1.min(h)
        }
        (host.set_frame)(part, x, ((h - ph) * 0.5).max(0.0), pw, ph)
        x += pw + SYSTEM_FALLBACK_GAP
      }
    }
    _ =>
      for part in st.parts {
        (host.set_frame)(part, 0.0, 0.0, w, h)
      }
  }
}

///|
/// Build the portable fallback `HostCustomViewSpec` for system view `name`
/// over `host`, or `None` when `name` is not a system view.
///
/// `UiHostSession` installs these automatically for system views the backend
/// did not `define_view`; backends may also register one explicitly.
pub fn[Node] system_view_fallback_spec(
  host : @HostDriverCore.HostOps[Node],
  name : String,
) -> @UiHostCore.HostCustomViewSpec[Node]? {
  make_system_view_fallback_spec(host, name, paint_swatch=fn(swatch, text) {
    paint_fabric_color_swatch(host, swatch, text)
  })
}

///|
fn[Node] make_system_view_fallback_spec(
  host : @HostDriverCore.HostOps[Node],
  name : String,
  paint_swatch? : (Node, String) -> Unit,
) -> @UiHostCore.HostCustomViewSpec[Node]? {
  guard @UiHostCore.is_system_view(name) else { return None }
  let entries : Array[SystemFallbackState[Node]] = []
  let last : Ref[SystemFallbackState[Node]?] = Ref(None)
  Some(
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { create_system_fallback(host, name, entries, paint_swatch) },
      attach=fn(node, emit) {
        match find_system_fallback_cached(entries, last, node) {
          Some(st) => st.emit = Some(emit)
          None => ()
        }
      },
      set_prop=fn(node, prop) {
        match find_system_fallback_cached(entries, last, node) {
          Some(st) =>
            apply_system_fallback_prop(host, name, st, prop, paint_swatch)
          None => ()
        }
      },
      measure_leaf=fn(node, avail_w, avail_h) {
        match find_system_fallback_cached(entries, last, node) {
          Some(st) => measure_system_fallback(host, name, st, avail_w, avail_h)
          None => (0.0, 0.0)
        }
      },
      set_frame=fn(node, _x, _y, w, h) {
        match find_system_fallback_cached(entries, last, node) {
          Some(st) => layout_system_fallback(host, name, st, w, h)
          None => ()
        }
      },
      destroy=fn(node) {
        match last.val {
          Some(l) if physical_equal(l.outer, node) => last.val = None
          _ => ()
        }
        for i, st in entries {
          if physical_equal(st.outer, node) {
            for part in st.parts {
              (host.set_listener)(part, None)
              (host.destroy_node)(part)
            }
            st.parts.clear()
            st.cached_part_sizes = None
            st.emit = None
            ignore(entries.remove(i))
            break
          }
        }
      },
      should_recycle=fn(_) { false },
    ),
  )
}
