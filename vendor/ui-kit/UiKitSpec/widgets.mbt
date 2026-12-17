///|
/// Layer 3 Composite Widget `ComponentSpec` definitions (`layer: Widget`).
/// Covers the 9 composite visualization, icon, code, math, and rich-document
/// widgets implemented in `UiKitWidgets` and hosted via `UiKitHostRegistry`.

///|
pub fn icon_spec() -> ComponentSpec {
  {
    name: "ui-kit::Icon",
    js_name: "Icon",
    layer: Widget,
    meta: ComponentMeta::new(role="img", states=["disabled"]),
    slots: [SlotSpec::new("icon-canvas", part_key="icon.root", role="img")],
    props: [
      PropSpec::value("name", ty=Text),
      PropSpec::value("size", ty=Float),
      PropSpec::value("color", ty=Text),
      PropSpec::value("stroke_width", ty=Float),
      PropSpec::value("prefer_native_symbol", ty=Bool),
    ],
    events: [EventSpec::new("press")],
    actions: [ActionSpec::new("press")],
  }
}

///|
pub fn metric_card_spec() -> ComponentSpec {
  {
    name: "ui-kit::MetricCard",
    js_name: "MetricCard",
    layer: Widget,
    meta: ComponentMeta::new(role="region", states=["selected"]),
    slots: [
      SlotSpec::new("metric-root", part_key="card.root", role="region"),
      SlotSpec::new("metric-title", part_key="card.title"),
      SlotSpec::new("metric-detail", part_key="card.description"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("value", ty=Text),
      PropSpec::value("detail", ty=Text),
      PropSpec::value("tone", ty=Text),
      PropSpec::value("selected", ty=Bool),
      PropSpec::slot("children"),
    ],
    events: [EventSpec::new("press")],
    actions: [ActionSpec::new("press")],
  }
}

///|
pub fn bar_chart_spec() -> ComponentSpec {
  {
    name: "ui-kit::BarChart",
    js_name: "BarChart",
    layer: Widget,
    meta: ComponentMeta::new(role="img"),
    slots: [SlotSpec::new("chart-root", part_key="chart.root", role="img")],
    props: [
      PropSpec::value("values", ty=Structured("Array<number | null>")),
      PropSpec::value("max_val", ty=Float),
      PropSpec::value("height", ty=Float),
      PropSpec::value("slots", ty=Int),
      PropSpec::value("tone", ty=Text),
      PropSpec::value("log_scale", ty=Bool),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn stacked_bar_spec() -> ComponentSpec {
  {
    name: "ui-kit::StackedBar",
    js_name: "StackedBar",
    layer: Widget,
    meta: ComponentMeta::new(role="img"),
    slots: [SlotSpec::new("chart-root", part_key="chart.root", role="img")],
    props: [
      PropSpec::value("segments", ty=Structured("StackedSegmentItem[]")),
      PropSpec::value("max_val", ty=Float),
      PropSpec::value("legend", ty=Bool),
    ],
    events: [],
    actions: [],
  }
}

///|
/// Return all 4 Layer 3 composite widget specs (`layer: Widget`).
pub fn widget_component_specs() -> Array[ComponentSpec] {
  [icon_spec(), metric_card_spec(), bar_chart_spec(), stacked_bar_spec()]
}
