///|
/// Layer-3 widget catalog entries (§4, P4c): `Icon`, `MetricCard`, and `BarChart` / `StackedBar`
/// as prop-bag registry entries, so guest hosts and MoonBit callers share one implementation.

///|
fn bag_series_tone(raw : String) -> SeriesTone {
  match raw {
    "success" => SeriesSuccess
    "warning" => SeriesWarning
    "danger" => SeriesDanger
    "info" => SeriesInfo
    "muted" => SeriesMuted
    _ => SeriesAccent
  }
}

///|
fn bag_hex_nibble(c : Char) -> UInt32? {
  if c >= '0' && c <= '9' {
    Some((c.to_int() - '0'.to_int()).reinterpret_as_uint())
  } else if c >= 'a' && c <= 'f' {
    Some((c.to_int() - 'a'.to_int() + 10).reinterpret_as_uint())
  } else if c >= 'A' && c <= 'F' {
    Some((c.to_int() - 'A'.to_int() + 10).reinterpret_as_uint())
  } else {
    None
  }
}

///|
fn bag_hex_u32_opt(raw : String) -> UInt32? {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  let body = match trimmed.strip_prefix("#") {
    Some(r) => r.to_owned()
    None =>
      match trimmed.strip_prefix("0x") {
        Some(r) => r.to_owned()
        None => trimmed
      }
  }
  if body.is_empty() || body.length() > 8 {
    return None
  }
  let mut acc : UInt32 = 0U
  for ch in body {
    match bag_hex_nibble(ch) {
      Some(d) => acc = (acc << 4) | d
      None => return None
    }
  }
  Some(acc)
}

///|
fn bag_json_opt_numbers(
  props : @UiKitSpec.PropBag,
  key : String,
) -> Array[Double?] {
  let out : Array[Double?] = []
  guard props.json(key) is Some(Array(arr)) else { return out }
  for item in arr {
    match item {
      Number(n, ..) => out.push(Some(n))
      Null => out.push(None)
      _ => ()
    }
  }
  out
}

///|
fn bag_json_stacked_segments(
  props : @UiKitSpec.PropBag,
  key : String,
) -> Array[StackedSegment] {
  let out : Array[StackedSegment] = []
  guard props.json(key) is Some(Array(arr)) else { return out }
  for item in arr {
    match item {
      Object(obj) => {
        let lbl = match obj.get("label") {
          Some(String(s)) => s
          _ => ""
        }
        let val = match obj.get("value") {
          Some(Number(n, ..)) => n
          _ => 0.0
        }
        let tone_str = match obj.get("tone") {
          Some(String(s)) => s
          _ => "accent"
        }
        let txt = match obj.get("text") {
          Some(String(s)) => s
          _ => ""
        }
        out.push(
          StackedSegment::new(lbl, val, bag_series_tone(tone_str), text=txt),
        )
      }
      _ => ()
    }
  }
  out
}

///|
fn widget_bag(
  name : String,
  render : (@UiKitAuthoring.BagCtx) -> @Ui.ViewNode[
    @UiKitAuthoring.Silent,
    @Ui.NoEnv,
  ],
) -> @UiKitAuthoring.ComponentDef[@UiKitAuthoring.BagProps] {
  let spec = @UiKitSpec.all_component_specs().search_by(fn(s) {
    s.js_name == name
  })
  guard spec is Some(i) else {
    abort("UiKitWidgets: no ComponentSpec named " + name)
  }
  @UiKitAuthoring.define_bag_component(
    @UiKitSpec.all_component_specs()[i],
    render,
  )
}

///|
/// The widget prop-bag definitions (catalog order).
pub fn widget_bag_defs() -> Array[
  @UiKitAuthoring.ComponentDef[@UiKitAuthoring.BagProps],
] {
  [
    widget_bag("Icon", fn(c) {
      icon_by_name(
        c.str("name", default="star"),
        size=c.num("size", default=20.0),
        color=bag_hex_u32_opt(c.str("color")),
        prefer_native_symbol=c.bool("prefer_native_symbol"),
        on_click=Some(fn() { c.emit("press", []) }),
        id=c.str("testid"),
      )
    }),
    widget_bag("MetricCard", fn(c) {
      let val = c.str("value")
      metric_card(
        c.str("title"),
        fn() { val },
        detail=c.str("detail"),
        tone=bag_series_tone(c.str("tone")),
        selected=c.bool("selected"),
        on_press=Some(fn() { c.emit("press", []) }),
        id=c.str("testid"),
      )
    }),
    widget_bag("BarChart", fn(c) {
      bar_chart(
        bag_json_opt_numbers(c.props, "values"),
        max_val=c.props.num_opt("max_val"),
        height=c.num("height", default=64.0),
        slots=c.num("slots", default=16.0).to_int().max(1),
        tone=bag_series_tone(c.str("tone")),
        log_scale=c.bool("log_scale"),
        id=c.str("testid"),
      )
    }),
    widget_bag("StackedBar", fn(c) {
      stacked_bar(
        bag_json_stacked_segments(c.props, "segments"),
        max_val=c.props.num_opt("max_val"),
        legend=c.bool("legend", default=true),
        id=c.str("testid"),
      )
    }),
  ]
}
