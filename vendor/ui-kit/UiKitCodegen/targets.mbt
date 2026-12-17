///|
/// Deterministic multi-target TypeScript emitters generated directly from
/// `@UiKitSpec.all_component_specs()` (sorted by `js_name` code-point order):
/// - `generate_ts_jsx_ui()` -> `@holt/ui` over `@holt/jsx/ui-host`
/// - `generate_ts_effect_ui()` -> `effect/ui` `View.Vocabulary` over `ui:*` elements and bare component names

///|
fn sort_specs(specs : Array[@spec.ComponentSpec]) -> Array[@spec.ComponentSpec] {
  let out = specs.copy()
  out.sort_by(fn(a, b) { a.js_name.compare(b.js_name) })
  out
}

///|
fn sorted_specs() -> Array[@spec.ComponentSpec] {
  sort_specs(@spec.all_component_specs())
}

///|
fn ts_component_ident(js_name : String) -> String {
  let mut has_sep = false
  for ch in js_name {
    if ch == ':' || ch == '-' || ch == '_' || ch == '/' || ch == '.' {
      has_sep = true
      break
    }
  }
  if !has_sep {
    return js_name
  }
  let sb = StringBuilder()
  let mut cap_next = true
  for ch in js_name {
    if ch == ':' || ch == '-' || ch == '_' || ch == '/' || ch == '.' {
      cap_next = true
    } else if cap_next {
      if ch >= 'a' && ch <= 'z' {
        sb.write_char(Int32::unsafe_to_char(ch.to_int() - 32))
      } else {
        sb.write_char(ch)
      }
      cap_next = false
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn write_shared_ts_types(sb : StringBuilder) -> Unit {
  sb.write_string(
    (
      #|export interface SelectOption {
      #|  value: string;
      #|  label: string;
      #|  disabled?: boolean;
      #|}
      #|
      #|export interface BreadcrumbItem {
      #|  id: string;
      #|  label: string;
      #|}
      #|
      #|export interface CommandItem {
      #|  id: string;
      #|  label: string;
      #|  subtitle?: string;
      #|  disabled?: boolean;
      #|}
      #|
      #|export interface DataTableColumn {
      #|  id: string;
      #|  label: string;
      #|}
      #|
      #|export interface DataTableRow {
      #|  id: string;
      #|  cells: string[];
      #|}
      #|
      #|export interface TreeRowItem {
      #|  id: string;
      #|  label: string;
      #|  depth: number;
      #|  hasChildren?: boolean;
      #|  expanded?: boolean;
      #|}
      #|
      #|export interface StackedSegmentItem {
      #|  label: string;
      #|  value: number;
      #|  tone?: string;
      #|  text?: string;
      #|}
      #|
      #|export interface ChartSliceItem {
      #|  label: string;
      #|  value: number;
      #|  tone?: string;
      #|}
      #|
      #|
    ),
  )
}

///|
fn event_handler_sig(ev : @spec.EventSpec) -> String {
  match ev.payload {
    Void => "() => void"
    other => "(value: \{other.ts_type()}) => void"
  }
}

///|
fn effect_ui_event_payload(ty : @spec.ValueType) -> String {
  match ty {
    Void => "Record<string, never>"
    Bool => "{ readonly value: boolean }"
    Int | Float => "{ readonly value: number }"
    Text => "{ readonly value: string }"
    Json => "unknown"
    Structured(ts) => ts
  }
}

///|
fn action_method_decl(action : @spec.ActionSpec) -> (String, String, String) {
  let method_name = @spec.to_camel_case(action.name)
  match action.arg {
    Void => (method_name, "", "\"\"")
    Text => (method_name, "value: string", "value")
    Bool => (method_name, "value: boolean", "String(value)")
    Int | Float => (method_name, "value: number", "String(value)")
    Json | Structured(_) =>
      (
        method_name,
        "value: \{action.arg.ts_type()}",
        "typeof value === \"string\" ? value : JSON.stringify(value)",
      )
  }
}

///|
fn collect_wire_metadata(
  s : @spec.ComponentSpec,
) -> (Array[(String, String)], Array[String]) {
  let seen : Array[String] = []
  let wire_pairs : Array[(String, String)] = []
  let json_wire_keys : Array[String] = []
  for p in s.props {
    if !p.is_slot {
      let ts_prop = p.ts_name()
      let wire_key = p.wire_key()
      if !seen.contains(ts_prop) {
        seen.push(ts_prop)
        if ts_prop != wire_key {
          wire_pairs.push((ts_prop, wire_key))
        }
      }
      if p.ty.is_json_wire() && !json_wire_keys.contains(wire_key) {
        json_wire_keys.push(wire_key)
      }
    }
  }
  (wire_pairs, json_wire_keys)
}

///|
fn write_wire_map_const(
  sb : StringBuilder,
  js_name : String,
  wire_pairs : Array[(String, String)],
) -> Unit {
  if wire_pairs.is_empty() {
    return
  }
  sb.write_string(
    "const WIRE_MAP_\{js_name}: Readonly<Record<string, string>> = {",
  )
  for i in 0..<wire_pairs.length() {
    let (ts_prop, wire_key) = wire_pairs[i]
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string("\"\{ts_prop}\": \"\{wire_key}\"")
  }
  sb.write_string("};\n\n")
}

///|
fn write_json_wire_const(
  sb : StringBuilder,
  js_name : String,
  json_wire_keys : Array[String],
) -> Unit {
  if json_wire_keys.is_empty() {
    return
  }
  sb.write_string("const JSON_WIRE_\{js_name}: ReadonlySet<string> = new Set([")
  for i in 0..<json_wire_keys.length() {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string("\"\{json_wire_keys[i]}\"")
  }
  sb.write_string("]);\n\n")
}

///|
/// Generate TypeScript JSX components (`@holt/ui`) targeting `@holt/jsx/ui-host`
/// (`createElement("<Name>")` + `spread` + typed `ComponentHandle`).
pub fn generate_ts_jsx_ui() -> String {
  generate_ts_jsx_ui_for_specs(sorted_specs())
}

///|
/// Generate TypeScript JSX components for an arbitrary list of `ComponentSpec`s
/// (e.g. third-party `PluginBundle::component_specs()`).
pub fn generate_ts_jsx_ui_for_specs(
  raw_specs : Array[@spec.ComponentSpec],
  jsx_import_from~ : String = "@holt/jsx/ui-host",
  tree_import_from~ : String = "@holt/jsx/ui-tree",
) -> String {
  let specs = sort_specs(raw_specs)
  let sb = StringBuilder()
  sb.write_string(
    (
      #|// Generated by opraying/ui-kit/UiKitCodegen — DO NOT EDIT
      #|
      #|
    ),
  )
  sb.write_string(
    "import { command, createElement, spread } from \"\{jsx_import_from}\";\n",
  )
  sb.write_string("import type { UiNode } from \"\{tree_import_from}\";\n\n")
  write_shared_ts_types(sb)
  sb.write_string(
    (
      #|const EMPTY_WIRE_MAP: Readonly<Record<string, string>> = {};
      #|const EMPTY_JSON_WIRE: ReadonlySet<string> = new Set();
      #|
      #|function encodeJsonWireValue(value: unknown): unknown {
      #|  if (value === undefined || value === null || typeof value === "string") {
      #|    return value;
      #|  }
      #|  return JSON.stringify(value);
      #|}
      #|
      #|function serializeKitProps(
      #|  props: Record<string, unknown>,
      #|  wireKeyMap: Readonly<Record<string, string>>,
      #|  jsonWireKeys: ReadonlySet<string>,
      #|): Record<string, unknown> {
      #|  const keys = Object.keys(props);
      #|  let needsTransform = false;
      #|  for (let i = 0; i < keys.length; i++) {
      #|    const key = keys[i];
      #|    if (key === undefined) continue;
      #|    const wireKey = wireKeyMap[key] ?? key;
      #|    if (key === "handleRef" || wireKey !== key || jsonWireKeys.has(wireKey)) {
      #|      needsTransform = true;
      #|      break;
      #|    }
      #|  }
      #|  if (!needsTransform) return props;
      #|  const out: Record<string, unknown> = {};
      #|  for (let i = 0; i < keys.length; i++) {
      #|    const key = keys[i];
      #|    if (key === undefined || key === "handleRef") continue;
      #|    const wireKey = wireKeyMap[key] ?? key;
      #|    const desc = Object.getOwnPropertyDescriptor(props, key);
      #|    if (desc === undefined) continue;
      #|    if (jsonWireKeys.has(wireKey)) {
      #|      if (typeof desc.get === "function") {
      #|        const getter = desc.get;
      #|        Object.defineProperty(out, wireKey, {
      #|          enumerable: desc.enumerable ?? true,
      #|          configurable: true,
      #|          get() {
      #|            return encodeJsonWireValue(getter.call(props));
      #|          },
      #|        });
      #|      } else {
      #|        Object.defineProperty(out, wireKey, {
      #|          enumerable: desc.enumerable ?? true,
      #|          configurable: true,
      #|          writable: true,
      #|          value: encodeJsonWireValue(desc.value),
      #|        });
      #|      }
      #|    } else {
      #|      Object.defineProperty(out, wireKey, desc);
      #|    }
      #|  }
      #|  return out;
      #|}
      #|
      #|export const KIT_COMPONENT_TAGS = [
      #|
    ),
  )
  for s in specs {
    sb.write_string("  \"\{s.host_tag()}\",\n")
  }
  sb.write_string("] as const;\n\n")
  for s in specs {
    let ident = ts_component_ident(s.js_name)
    let action_specs = s.action_specs()
    let (wire_pairs, json_wire_keys) = collect_wire_metadata(s)
    sb.write_string("export interface \{ident}Props {\n")
    sb.write_string("  class?: string;\n")
    sb.write_string("  className?: string;\n")
    sb.write_string("  testID?: string;\n")
    sb.write_string("  slot?: string;\n")
    sb.write_string("  children?: unknown;\n")
    sb.write_string("  ref?: (node: UiNode) => void;\n")
    if !action_specs.is_empty() {
      sb.write_string("  handleRef?: (handle: \{ident}Handle) => void;\n")
    }
    let seen : Array[String] = [
      "class", "className", "testID", "slot", "children", "ref", "handleRef",
    ]
    for p in s.props {
      if p.is_slot {
        if !seen.contains(p.name) {
          seen.push(p.name)
          sb.write_string("  \{p.name}?: unknown;\n")
        }
      } else {
        let ts_prop = p.ts_name()
        if !seen.contains(ts_prop) {
          seen.push(ts_prop)
          sb.write_string("  \{ts_prop}?: \{p.ty.ts_type()};\n")
        }
      }
    }
    for ev in s.events {
      let ev_prop = "on\{@spec.to_pascal_case(ev.name)}"
      if !seen.contains(ev_prop) {
        seen.push(ev_prop)
        sb.write_string("  \{ev_prop}?: \{event_handler_sig(ev)};\n")
      }
    }
    sb.write_string("}\n\n")
    if !action_specs.is_empty() {
      sb.write_string("export interface \{ident}Handle {\n")
      for action in action_specs {
        let (m, param_sig, _) = action_method_decl(action)
        sb.write_string("  \{m}(\{param_sig}): void;\n")
      }
      sb.write_string("}\n\n")
    }
    write_wire_map_const(sb, ident, wire_pairs)
    write_json_wire_const(sb, ident, json_wire_keys)
    sb.write_string(
      "export function \{ident}(props: \{ident}Props): UiNode {\n",
    )
    sb.write_string("  const node = createElement(\"\{s.host_tag()}\");\n")
    if !action_specs.is_empty() {
      sb.write_string("  const handleRef = props.handleRef;\n")
      sb.write_string("  if (typeof handleRef === \"function\") {\n")
      sb.write_string("    handleRef(bind\{ident}Handle(node));\n")
      sb.write_string("  }\n")
    }
    if !wire_pairs.is_empty() ||
      !json_wire_keys.is_empty() ||
      !action_specs.is_empty() {
      let wire_arg = if wire_pairs.is_empty() {
        "EMPTY_WIRE_MAP"
      } else {
        "WIRE_MAP_\{ident}"
      }
      let json_arg = if json_wire_keys.is_empty() {
        "EMPTY_JSON_WIRE"
      } else {
        "JSON_WIRE_\{ident}"
      }
      sb.write_string(
        "  spread(node, serializeKitProps(props as Record<string, unknown>, \{wire_arg}, \{json_arg}), false);\n",
      )
    } else {
      sb.write_string(
        "  spread(node, props as Record<string, unknown>, false);\n",
      )
    }
    sb.write_string("  return node;\n")
    sb.write_string("}\n\n")
    if !action_specs.is_empty() {
      sb.write_string(
        "export function bind\{ident}Handle(node: UiNode): \{ident}Handle {\n",
      )
      sb.write_string("  return {\n")
      for action in action_specs {
        let (m, param_sig, arg_expr) = action_method_decl(action)
        sb.write_string(
          "    \{m}: (\{param_sig}) => { command(\"\{action.name}\", node, \{arg_expr}); },\n",
        )
      }
      sb.write_string("  };\n")
      sb.write_string("}\n\n")
    }
  }
  sb.to_string()
}

///|
/// Generate a typed `effect/ui` `View.Vocabulary` module directly over `ui:*`
/// and `<Name>` kernel tags without depending on `@holt/core/host-tree`.
pub fn generate_ts_effect_ui() -> String {
  generate_ts_effect_ui_for_specs(sorted_specs())
}

///|
/// Generate a typed `effect/ui` `View.Vocabulary` module for an arbitrary list
/// of `ComponentSpec`s (e.g. third-party `PluginBundle::component_specs()`).
pub fn generate_ts_effect_ui_for_specs(
  raw_specs : Array[@spec.ComponentSpec],
  vocabulary_name~ : String = "ui-kit",
) -> String {
  let specs = sort_specs(raw_specs)
  let sb = StringBuilder()
  sb.write_string(
    (
      #|// Generated by opraying/ui-kit/UiKitCodegen — DO NOT EDIT
      #|
      #|import * as Component from "effect/ui/Component";
      #|import * as View from "effect/ui/View";
      #|
      #|
    ),
  )
  write_shared_ts_types(sb)
  let wired_tags : Array[(String, String)] = []
  let json_tags : Array[(String, String)] = []
  for s in specs {
    let ident = ts_component_ident(s.js_name)
    let (wire_pairs, json_wire_keys) = collect_wire_metadata(s)
    if !wire_pairs.is_empty() {
      write_wire_map_const(sb, ident, wire_pairs)
      wired_tags.push((s.host_tag(), "WIRE_MAP_\{ident}"))
    }
    if !json_wire_keys.is_empty() {
      write_json_wire_const(sb, ident, json_wire_keys)
      json_tags.push((s.host_tag(), "JSON_WIRE_\{ident}"))
    }
  }
  sb.write_string(
    "const WIRE_MAPS_BY_TAG: Readonly<Record<string, Readonly<Record<string, string>>>> = {\n",
  )
  for pair in wired_tags {
    sb.write_string("  \"\{pair.0}\": \{pair.1},\n")
  }
  sb.write_string("};\n\n")
  sb.write_string(
    "const JSON_WIRE_BY_TAG: Readonly<Record<string, ReadonlySet<string>>> = {\n",
  )
  for pair in json_tags {
    sb.write_string("  \"\{pair.0}\": \{pair.1},\n")
  }
  sb.write_string("};\n\n")
  sb.write_string(
    (
      #|function encodeKitProp(
      #|  tag: string,
      #|  name: string,
      #|  value: unknown,
      #|): readonly [string, unknown] {
      #|  const wireMap = WIRE_MAPS_BY_TAG[tag];
      #|  const wireKey = wireMap !== undefined ? (wireMap[name] ?? name) : name;
      #|  const jsonKeys = JSON_WIRE_BY_TAG[tag];
      #|  if (
      #|    jsonKeys !== undefined &&
      #|    jsonKeys.has(wireKey) &&
      #|    value !== undefined &&
      #|    value !== null &&
      #|    typeof value !== "string"
      #|  ) {
      #|    return [wireKey, JSON.stringify(value)];
      #|  }
      #|  return [wireKey, value];
      #|}
      #|
      #|export class KitElement<
      #|  out Msg,
      #|  out R = never,
      #|  in out Props = Record<string, unknown>,
      #|  in out Events = Record<string, unknown>,
      #|  out Tag extends string = string,
      #|> extends View.ContainerBuilder<Msg, R, Events, number, Tag> {
      #|  declare readonly "~Props"?: Props;
      #|  declare readonly "~With"?: KitElement<Msg, R | this["~Add"], Props, Events, Tag>;
      #|
      #|  cls(value: string | false | null | undefined): this {
      #|    if (!value) return this;
      #|    const cur = (this as unknown as { readonly props?: Readonly<Record<string, unknown>> }).props?.class;
      #|    const prev = typeof cur === "string" ? cur : "";
      #|    const next = prev ? `${prev} ${value}` : value;
      #|    return this.prop("class", next);
      #|  }
      #|
      #|  slot(name: string): this {
      #|    return this.attr("slot", name);
      #|  }
      #|
      #|  set<K extends keyof Props & string>(name: K, value: Props[K]): this {
      #|    const [wireKey, wireValue] = encodeKitProp(this.tag, name, value);
      #|    return this.prop(wireKey, wireValue);
      #|  }
      #|
      #|  withProps(next: Partial<Props>): this {
      #|    let out: this = this;
      #|    for (const [k, v] of Object.entries(next)) {
      #|      const [wireKey, wireValue] = encodeKitProp(this.tag, k, v);
      #|      out = out.prop(wireKey, wireValue);
      #|    }
      #|    return out;
      #|  }
      #|}
      #|
      #|
    ),
  )
  for s in specs {
    let ident = ts_component_ident(s.js_name)
    sb.write_string("export interface \{ident}Props {\n")
    sb.write_string("  class?: string | undefined;\n")
    sb.write_string("  testid?: string | undefined;\n")
    sb.write_string("  slot?: string | undefined;\n")
    let seen : Array[String] = ["class", "testid", "slot"]
    for p in s.props {
      if !p.is_slot {
        let ts_prop = p.ts_name()
        if !seen.contains(ts_prop) {
          seen.push(ts_prop)
          sb.write_string("  \{ts_prop}?: \{p.ty.ts_type()} | undefined;\n")
        }
      }
    }
    sb.write_string("}\n\n")
    sb.write_string("export interface \{ident}Events {\n")
    let ev_seen : Array[String] = []
    for ev in s.events {
      let payload = effect_ui_event_payload(ev.payload)
      if !ev_seen.contains(ev.name) {
        ev_seen.push(ev.name)
        sb.write_string("  readonly \"\{ev.name}\": \{payload};\n")
      }
      let camel = @spec.to_camel_case(ev.name)
      if camel != ev.name && !ev_seen.contains(camel) {
        ev_seen.push(camel)
        sb.write_string("  readonly \"\{camel}\": \{payload};\n")
      }
    }
    sb.write_string("}\n\n")
  }
  sb.write_string("export const kitTagByComponent = {\n")
  for s in specs {
    let ident = ts_component_ident(s.js_name)
    sb.write_string("  \{ident}: \"\{s.host_tag()}\",\n")
  }
  sb.write_string("} as const;\n\n")
  sb.write_string("export const kitElements = [\n")
  for s in specs {
    let ident = ts_component_ident(s.js_name)
    sb.write_string("  \"\{ident}\",\n")
  }
  sb.write_string("] as const;\n\n")
  sb.write_string("export interface Tags<out Msg> {\n")
  for s in specs {
    let ident = ts_component_ident(s.js_name)
    sb.write_string(
      "  readonly \{ident}: View.Shorthand<KitElement<Msg, never, \{ident}Props, \{ident}Events>>;\n",
    )
  }
  sb.write_string("}\n\n")
  sb.write_string(
    (
      #|export interface Elements extends View.Elements {
      #|  readonly Tags: Tags<this["Msg"]>;
      #|  readonly Host: never;
      #|}
      #|
      #|export const Elements: Elements | undefined = undefined;
      #|
    ),
  )
  sb.write_string("export const name = \"\{vocabulary_name}\";\n\n")
  sb.write_string(
    (
      #|const makeTags = (): Readonly<Record<string, View.ElementBuilder<any, any, any, any>>> => {
      #|  const out: Record<string, View.ElementBuilder<any, any, any, any>> = {};
      #|  for (const key of kitElements) {
      #|    out[key] = View.shorthand(new KitElement(kitTagByComponent[key]));
      #|  }
      #|  return out;
      #|};
      #|
      #|export const tags: Readonly<Record<string, View.ElementBuilder<any, any, any, any>>> = makeTags();
      #|export const vocabulary: View.Vocabulary<Elements> = { name, tags, Elements };
      #|export const component: Component.Define<Elements> = Component.withElements(vocabulary);
      #|
    ),
  )
  sb.to_string()
}

///|
fn emit_native_control_body(
  sb : StringBuilder,
  s : @spec.NativeControlSpec,
) -> Unit {
  if s.native_kind == "glass" {
    sb.write_string("  const base = layoutStyle(props);\n")
    sb.write_string("  return View({\n")
    sb.write_string("    native: \"glass\",\n")
    sb.write_string(
      "    style: props.style ? { ...base, ...props.style } : base,\n",
    )
    sb.write_string("    accessibilityLabel: props.accessibilityLabel,\n")
    sb.write_string("    testID: props.testID,\n")
    sb.write_string("    children: props.children,\n")
    sb.write_string("  });\n")
    return
  }
  sb.write_string("  return View({\n")
  sb.write_string("    native: \"\{s.native_kind}\",\n")
  sb.write_string("    style: layoutStyle(props),\n")
  for p in s.props {
    match p.name {
      "controlSize" =>
        sb.write_string("    nativeControlSize: props.controlSize,\n")
      "bezel" => sb.write_string("    nativeBezel: props.bezel,\n")
      "tint" => sb.write_string("    nativeTint: props.tint,\n")
      "checked" => sb.write_string("    value: props.checked,\n")
      "selected" => sb.write_string("    value: props.selected,\n")
      "selectedIndex" => sb.write_string("    value: props.selectedIndex,\n")
      "options" =>
        sb.write_string("    nativeOptions: props.options.join(\"|\"),\n")
      "value" =>
        if s.native_kind == "progress" {
          sb.write_string(
            "    value: props.indeterminate ? -1 : props.value,\n",
          )
        } else {
          sb.write_string("    value: props.value,\n")
        }
      "min" =>
        if s.native_kind == "progress" {
          sb.write_string("    min: props.min ?? 0,\n")
        } else {
          sb.write_string("    min: props.min ?? 0,\n")
        }
      "max" =>
        if s.native_kind == "progress" {
          sb.write_string("    max: props.max ?? 1,\n")
        } else {
          sb.write_string("    max: props.max ?? 100,\n")
        }
      "placeholder" => sb.write_string("    placeholder: props.placeholder,\n")
      "autocorrect" => sb.write_string("    autocorrect: props.autocorrect,\n")
      "dateMode" =>
        sb.write_string("    dateMode: props.dateMode ?? \"date\",\n")
      _ => ()
    }
  }
  if s.native_kind == "secure" {
    sb.write_string("    autocorrect: false,\n")
  }
  if s.native_kind != "progress" {
    sb.write_string("    disabled: props.disabled,\n")
  }
  if s.native_kind == "button" ||
    s.native_kind == "switch" ||
    s.native_kind == "check" ||
    s.native_kind == "radio" {
    sb.write_string("    focusable: !props.disabled,\n")
  }
  let a11y_expr = if s.native_kind == "button" ||
    s.native_kind == "check" ||
    s.native_kind == "radio" {
    "props.accessibilityLabel ?? props.label"
  } else if s.native_kind == "field" ||
    s.native_kind == "search" ||
    s.native_kind == "secure" ||
    s.native_kind == "textarea" {
    "props.accessibilityLabel ?? props.placeholder"
  } else {
    "props.accessibilityLabel"
  }
  sb.write_string("    accessibilityLabel: \{a11y_expr},\n")
  sb.write_string("    testID: props.testID,\n")
  for ev in s.events {
    match ev.name {
      "press" => sb.write_string("    onPress: props.onPress,\n")
      "select" => sb.write_string("    onPress: props.onSelect,\n")
      "change" =>
        if s.native_kind == "switch" || s.native_kind == "check" {
          sb.write_string(
            "    onPress: () => props.onChange?.(!props.checked),\n",
          )
        } else if s.native_kind == "segmented" || s.native_kind == "popup" {
          sb.write_string(
            "    onChange: (v) => { const n = Math.trunc(Number(v)); if (Number.isFinite(n)) props.onChange?.(n); },\n",
          )
        } else {
          match ev.payload {
            Float =>
              sb.write_string(
                "    onChange: (v) => { const n = Number(v); if (Number.isFinite(n)) props.onChange?.(n); },\n",
              )
            _ =>
              sb.write_string(
                "    onChange: (v) => props.onChange?.(String(v)),\n",
              )
          }
        }
      "submit" =>
        sb.write_string(
          "    onSubmit: (v) => props.onSubmit?.(v ?? props.value),\n",
        )
      _ => ()
    }
  }
  if s.native_kind == "button" {
    sb.write_string("    children: Text({ children: props.label }),\n")
  } else if s.native_kind == "check" || s.native_kind == "radio" {
    sb.write_string(
      "    children: props.label ? Text({ children: props.label }) : undefined,\n",
    )
  }
  sb.write_string("  });\n")
}

///|
/// Generate Layer 4 OS-native UI control shims (`verx/native`) from
/// `@UiKitSpec.native_control_specs()`.
pub fn generate_ts_native_controls() -> String {
  let sb = StringBuilder()
  sb.write_string(
    (
      #|// Generated by opraying/ui-kit/UiKitCodegen — DO NOT EDIT
      #|
      #|import { Text, View, type StyleObject } from "../ui-host-compat.ts";
      #|
      #|export type NativeControlSize = "mini" | "small" | "regular" | "large" | "extraLarge";
      #|export type NativeBezel =
      #|  | "push"
      #|  | "rounded"
      #|  | "glass"
      #|  | "inline"
      #|  | "borderless"
      #|  | "textured"
      #|  | "recessed";
      #|export type NativeDateMode = "date" | "time" | "datetime";
      #|
      #|export interface NativeLayoutProps {
      #|  width?: number | undefined;
      #|  height?: number | undefined;
      #|  flexGrow?: number | undefined;
      #|  disabled?: boolean | undefined;
      #|  accessibilityLabel?: string | undefined;
      #|  testID?: string | undefined;
      #|}
      #|
      #|function layoutStyle(props: NativeLayoutProps): StyleObject | undefined {
      #|  const style: StyleObject = {};
      #|  let any = false;
      #|  if (props.width !== undefined) {
      #|    style.width = props.width;
      #|    any = true;
      #|  }
      #|  if (props.height !== undefined) {
      #|    style.height = props.height;
      #|    any = true;
      #|  }
      #|  if (props.flexGrow !== undefined) {
      #|    style.grow = props.flexGrow;
      #|    any = true;
      #|  }
      #|  return any ? style : undefined;
      #|}
      #|
      #|
    ),
  )
  for s in @spec.native_control_specs() {
    sb.write_string(
      "export interface \{s.js_name}Props extends NativeLayoutProps {\n",
    )
    for p in s.props {
      if p.is_slot {
        sb.write_string("  \{p.name}?: JSX.Element | undefined;\n")
      } else if p.optional {
        sb.write_string("  \{p.name}?: \{p.ty.ts_type()} | undefined;\n")
      } else {
        sb.write_string("  \{p.name}: \{p.ty.ts_type()};\n")
      }
    }
    for ev in s.events {
      let ev_prop = "on\{@spec.to_pascal_case(ev.name)}"
      let sig = match ev.payload {
        Void => "() => void"
        other => "(value: \{other.ts_type()}) => void"
      }
      sb.write_string("  \{ev_prop}?: (\{sig}) | undefined;\n")
    }
    sb.write_string("}\n\n")
    sb.write_string(
      "export function \{s.js_name}(props: \{s.js_name}Props): JSX.Element {\n",
    )
    emit_native_control_body(sb, s)
    sb.write_string("}\n\n")
  }
  sb.to_string()
}
