///|
test "generate_agent_skill_md covers all 33 specs and host tags" {
  let md = @UiKitCodegen.generate_agent_skill_md()
  assert_true(md.contains("## `Button`"))
  assert_true(md.contains("## `Dialog`"))
  assert_true(md.contains("## `Select`"))
  assert_true(md.contains("## `DataTable`"))
  assert_true(md.contains("- **Host Tag**: `Select`"))
  assert_true(md.contains("Agent Actions"))
}

///|
test "generate_ts_recipe_pack emits valid TS preset export" {
  let ts = @UiKitCodegen.generate_ts_recipe_pack(@skins.cartridge())
  assert_true(ts.contains("SKIN_NAME = \"@ui-kit/cartridge\""))
  assert_true(ts.contains("DESIGN_SYSTEM = {"))
  assert_true(ts.contains("button.root.primary.md"))
}

///|
test "generate_ts_jsx_ui emits deterministic @holt/jsx/ui-host bindings for all 50 specs" {
  let a = @UiKitCodegen.generate_ts_jsx_ui()
  let b = @UiKitCodegen.generate_ts_jsx_ui()
  assert_eq(a, b)
  assert_true(a.contains("from \"@holt/jsx/ui-host\""))
  assert_true(a.contains("from \"@holt/jsx/ui-tree\""))
  assert_true(a.contains("export function Button(props: ButtonProps): UiNode"))
  assert_true(a.contains("createElement(\"Select\")"))
  assert_true(a.contains("createElement(\"DataTable\")"))
  assert_true(a.contains("createElement(\"CommandPalette\")"))
  assert_true(a.contains("createElement(\"NavStack\")"))
  assert_true(a.contains("createElement(\"NavScreen\")"))
  assert_true(a.contains("createElement(\"NavTabs\")"))
  assert_true(a.contains("createElement(\"NavSplit\")"))
  assert_true(a.contains("createElement(\"Icon\")"))
  assert_true(a.contains("createElement(\"BarChart\")"))
  assert_true(a.contains("JSON_WIRE_BarChart"))
  assert_true(a.contains("JSON_WIRE_StackedBar"))
  assert_true(a.contains("bindNavStackHandle"))
  assert_true(a.contains("bindNavSplitHandle"))
  assert_true(a.contains("serializeKitProps"))
  assert_true(a.contains("Object.getOwnPropertyDescriptor"))
  assert_true(a.contains("class?: string;"))
  assert_true(a.contains("children?: unknown;"))
  assert_true(a.contains("ref?: (node: UiNode) => void;"))
  assert_true(a.contains("handleRef?: (handle: SelectHandle) => void;"))
  assert_false(a.contains("Object.entries(props)"))
  assert_true(
    a.contains("export function bindSelectHandle(node: UiNode): SelectHandle"),
  )
}

///|
test "B-P0-07 generate_ts_jsx_ui emits JSON.stringify for all is_json_wire props" {
  let ts = @UiKitCodegen.generate_ts_jsx_ui()
  assert_true(ts.contains("JSON.stringify(value)"))
  assert_true(ts.contains("typeof value === \"string\""))
  assert_true(
    ts.contains(
      "const JSON_WIRE_Accordion: ReadonlySet<string> = new Set([\"open_ids\"]);",
    ),
  )
  assert_true(
    ts.contains(
      "const JSON_WIRE_Breadcrumb: ReadonlySet<string> = new Set([\"items\"]);",
    ),
  )
  assert_true(
    ts.contains(
      "const JSON_WIRE_Combobox: ReadonlySet<string> = new Set([\"options\"]);",
    ),
  )
  assert_true(
    ts.contains(
      "const JSON_WIRE_CommandPalette: ReadonlySet<string> = new Set([\"commands\"]);",
    ),
  )
  assert_true(
    ts.contains(
      "const JSON_WIRE_DataTable: ReadonlySet<string> = new Set([\"columns\", \"rows\"]);",
    ),
  )
  assert_true(
    ts.contains(
      "const JSON_WIRE_NavTabs: ReadonlySet<string> = new Set([\"items\"]);",
    ),
  )
  assert_true(
    ts.contains(
      "const JSON_WIRE_TreeView: ReadonlySet<string> = new Set([\"rows\"]);",
    ),
  )
  // Breadcrumb has no WIRE_MAP and no actions, yet must still serialize JSON_WIRE_Breadcrumb.
  assert_true(
    ts.contains(
      "serializeKitProps(props as Record<string, unknown>, EMPTY_WIRE_MAP, JSON_WIRE_Breadcrumb)",
    ),
  )
  // Accordion has both WIRE_MAP_Accordion ("openIds" -> "open_ids") and JSON_WIRE_Accordion.
  assert_true(
    ts.contains(
      "serializeKitProps(props as Record<string, unknown>, WIRE_MAP_Accordion, JSON_WIRE_Accordion)",
    ),
  )
  // DataTable has both WIRE_MAP_DataTable and JSON_WIRE_DataTable.
  assert_true(
    ts.contains(
      "serializeKitProps(props as Record<string, unknown>, WIRE_MAP_DataTable, JSON_WIRE_DataTable)",
    ),
  )
}

///|
test "B-P0-07 generate_ts_effect_ui emits deterministic vocabulary with wire_key mapping and JSON.stringify" {
  let a = @UiKitCodegen.generate_ts_effect_ui()
  let b = @UiKitCodegen.generate_ts_effect_ui()
  assert_eq(a, b)
  assert_false(a.contains("@holt/core/host-tree"))
  assert_true(a.contains("View.Vocabulary<Elements>"))
  assert_true(a.contains("\"Button\""))
  assert_true(a.contains("\"TreeView\""))
  assert_true(a.contains("export const vocabulary: View.Vocabulary<Elements>"))
  // WIRE_MAP_* camelCase -> snake_case remapping + JSON_WIRE_* serialization
  assert_true(a.contains("const WIRE_MAP_Accordion"))
  assert_true(a.contains("const WIRE_MAP_DataTable"))
  assert_true(a.contains("const WIRE_MAP_Pagination"))
  assert_true(a.contains("const WIRE_MAP_NavStack"))
  assert_true(a.contains("const WIRE_MAP_NavScreen"))
  assert_true(a.contains("const WIRE_MAP_NavSplit"))
  assert_true(a.contains("const WIRE_MAP_TreeView"))
  assert_true(a.contains("\"DataTable\": WIRE_MAP_DataTable"))
  assert_true(a.contains("const JSON_WIRE_DataTable"))
  assert_true(a.contains("const JSON_WIRE_Breadcrumb"))
  assert_true(a.contains("\"DataTable\": JSON_WIRE_DataTable"))
  assert_true(a.contains("JSON.stringify(value)"))
  assert_true(a.contains("encodeKitProp(this.tag, name, value)"))
  assert_true(a.contains("encodeKitProp(this.tag, k, v)"))
  assert_false(a.contains("return this.prop(name, value);"))
}

///|
test "B-P0-08 generate_ts_jsx_ui derives typed handle methods from ActionSpec with zero camelCase drift" {
  let ts = @UiKitCodegen.generate_ts_jsx_ui()
  assert_false(ts.contains("command(\"setValue\""))
  assert_false(ts.contains("command(\"setChecked\""))
  assert_false(ts.contains("arg: string | number | boolean"))
  // Switch & Checkbox: no-arg toggle() + typed boolean setChecked -> "set_checked"
  assert_true(ts.contains("setChecked(value: boolean): void;"))
  assert_true(
    ts.contains(
      "setChecked: (value: boolean) => { command(\"set_checked\", node, String(value)); },",
    ),
  )
  // Input & TextArea: typed string setValue -> "set_value"
  assert_true(ts.contains("setValue(value: string): void;"))
  assert_true(
    ts.contains(
      "setValue: (value: string) => { command(\"set_value\", node, value); },",
    ),
  )
  // Slider: typed number setValue -> "set_value" + increment/decrement
  assert_true(ts.contains("setValue(value: number): void;"))
  assert_true(
    ts.contains(
      "setValue: (value: number) => { command(\"set_value\", node, String(value)); },",
    ),
  )
  assert_true(
    ts.contains("increment: () => { command(\"increment\", node, \"\"); },"),
  )
  assert_true(
    ts.contains("decrement: () => { command(\"decrement\", node, \"\"); },"),
  )
  // Item-targeted toggle (Accordion / ToggleGroup / TreeView) takes string id
  assert_true(ts.contains("toggle(value: string): void;"))
  assert_true(
    ts.contains(
      "toggle: (value: string) => { command(\"toggle\", node, value); },",
    ),
  )
  // Zero-arg actions
  assert_true(ts.contains("press: () => { command(\"press\", node, \"\"); },"))
  assert_true(ts.contains("clear: () => { command(\"clear\", node, \"\"); },"))
  assert_true(
    ts.contains("dismiss: () => { command(\"dismiss\", node, \"\"); },"),
  )
}

///|
test "Target-A host parity entries, generator, and drift checker" {
  let entries = @UiKitCodegen.host_parity_entries()
  assert_eq(entries.length(), 69)
  let tags = entries.map(fn(e) { e.host_tag })
  let all_actions = @UiKitCodegen.canonical_host_actions()
  assert_eq(
    @UiKitCodegen.check_host_parity(
      supported_tags=tags,
      supported_actions=all_actions,
    ),
    [],
  )
  let current_host_actions = [
    "open", "close", "toggle", "select", "set_value", "pop", "pop_to_root", "toggle_sidebar",
    "toggle_trailing",
  ]
  let drift = @UiKitCodegen.check_host_parity(
    supported_tags=tags,
    supported_actions=current_host_actions,
  )
  assert_eq(drift.length(), 21)
  for
    missing in [
      "press", "set_checked", "clear", "increment", "decrement", "dismiss", "toggle_visibility",
      "prev_month", "next_month", "select_day", "step_hour", "step_minute", "search",
      "confirm", "cancel", "submit_command", "next", "prev", "open_menu", "expand",
      "collapse",
    ] {
    assert_true(drift.contains("missing host action: \{missing}"))
  }
  let mbt_a = @UiKitCodegen.generate_mbt_host_parity_table()
  let mbt_b = @UiKitCodegen.generate_mbt_host_parity_table()
  assert_eq(mbt_a, mbt_b)
  assert_true(mbt_a.contains("pub(all) struct KitHostParityRow"))
  assert_true(mbt_a.contains("layer: \"widget\""))
  assert_true(mbt_a.contains("pub let kit_host_tags : Array[String]"))
  assert_true(
    mbt_a.contains("pub let kit_host_canonical_actions : Array[String]"),
  )
  assert_true(mbt_a.contains("host_tag: \"DataTable\""))
  assert_true(mbt_a.contains("host_tag: \"BarChart\""))
  assert_true(mbt_a.contains("json_wire_props: [\"columns\", \"rows\"]"))
  assert_true(mbt_a.contains("(\"set_checked\", \"bool\", \"bool\")"))
  assert_true(mbt_a.contains("(\"set_value\", \"float\", \"float\")"))
}

///|
test "generate_ts_native_controls emits deterministic Layer 4 bindings for 16 native controls" {
  let a = @UiKitCodegen.generate_ts_native_controls()
  let b = @UiKitCodegen.generate_ts_native_controls()
  assert_eq(a, b)
  assert_true(a.contains("export type NativeControlSize"))
  assert_true(a.contains("export type NativeBezel"))
  assert_true(
    a.contains("export function NativeButton(props: NativeButtonProps)"),
  )
  assert_true(
    a.contains("export function NativeSwitch(props: NativeSwitchProps)"),
  )
  assert_true(
    a.contains("export function NativeGlass(props: NativeGlassProps)"),
  )
  assert_true(a.contains("native: \"button\""))
  assert_true(a.contains("native: \"popup\""))
  assert_true(a.contains("native: \"glass\""))
}

///|
test "plugin codegen emitters support namespaced ComponentSpec entries" {
  let specs : Array[@spec.ComponentSpec] = [
    {
      name: "charts::BarChart",
      js_name: "charts:BarChart",
      meta: @spec.ComponentMeta::new(role="img"),
      layer: Core,
      slots: [],
      props: [
        @spec.PropSpec::value("entries", ty=Text),
        @spec.PropSpec::value("width", ty=Float),
      ],
      events: [],
      actions: [],
    },
  ]
  let jsx = @UiKitCodegen.generate_ts_jsx_ui_for_specs(
    specs,
    jsx_import_from="verx/jsx/ui-host",
    tree_import_from="verx/jsx/ui-tree",
  )
  assert_true(jsx.contains("from \"verx/jsx/ui-host\""))
  assert_true(jsx.contains("from \"verx/jsx/ui-tree\""))
  assert_true(
    jsx.contains(
      "export function ChartsBarChart(props: ChartsBarChartProps): UiNode",
    ),
  )
  assert_true(jsx.contains("createElement(\"charts:BarChart\")"))
  assert_true(jsx.contains("\"charts:BarChart\""))
  let eff = @UiKitCodegen.generate_ts_effect_ui_for_specs(
    specs,
    vocabulary_name="opraying-charts",
  )
  assert_true(eff.contains("export const name = \"opraying-charts\";"))
  assert_true(eff.contains("ChartsBarChart: \"charts:BarChart\""))
  assert_true(eff.contains("readonly ChartsBarChart:"))
  let md = @UiKitCodegen.generate_agent_skill_md_for_specs(
    specs,
    title="`opraying/charts` Components",
  )
  assert_true(md.contains("# `opraying/charts` Components"))
  assert_true(md.contains("## `charts:BarChart` (`charts::BarChart`)"))
  assert_true(md.contains("- **Host Tag**: `charts:BarChart`"))
}
