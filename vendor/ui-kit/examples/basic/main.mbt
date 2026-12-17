///|
/// Minimal runnable `opraying/ui-kit` showcase:
/// builds a real multi-component `@ui.ViewNode` tree across `UiKit` Tier 1–3 components,
/// collects every emitted Tailwind class into a `TailwindSheet`, and renders a self-contained
/// HTML preview document (verified on both `native` and `js` targets).

///|
fn map_ui_tag_to_html(tag : String) -> String {
  match tag {
    "ui:row_button" => "button"
    "ui:label" => "span"
    "ui:text_field" => "input"
    "ui:slider" => "input"
    "ui:progress" => "progress"
    "ui:divider" => "hr"
    "ui:scroll" | "ui:vstack" | "ui:hstack" => "div"
    _ => tag
  }
}

///|
fn render_vnode_html(
  node : @ui.VNode[String],
  sheet : @tw.TailwindSheet,
  sb : StringBuilder,
) -> Unit {
  match node {
    Empty => ()
    Text(s) => sb.write_string(s)
    DynText(f) => sb.write_string(f())
    Fragment(items) =>
      for child in items {
        render_vnode_html(child, sheet, sb)
      }
    Element(tag~, attrs~, children~, ..) => {
      let html_tag = map_ui_tag_to_html(tag)
      sb.write_string("<\{html_tag}")
      if tag == "ui:slider" {
        sb.write_string(" type=\"range\"")
      }
      for pair in attrs {
        let (k, v) = pair
        if k == "class" && !v.is_empty() {
          sheet.add_classes(v)
        }
        sb.write_string(" \{k}=\"\{v}\"")
      }
      if html_tag == "input" || html_tag == "hr" {
        sb.write_string(" />")
      } else {
        sb.write_string(">")
        for child in children {
          render_vnode_html(child, sheet, sb)
        }
        sb.write_string("</\{html_tag}>")
      }
    }
    _ => ()
  }
}

///|
fn build_demo_page(
  design : @tw_tokens.DesignSystemSpec,
) -> @ui.ViewNode[String, @ui.NoEnv] {
  let main_content : @ui.ViewNode[String, @ui.NoEnv] = @ui.ViewBuilder::make(
      "ui:vstack",
    )
    .class_name("flex flex-col gap-4 max-w-3xl")
    .prop_str("chrome", "styled")
    .children([
      @kit.breadcrumb(
        [("home", "UiKit"), ("gallery", "Basic Example")],
        design~,
      ),
      @kit.tabs(
        [
          ("controls", "Controls"),
          ("overlays", "Overlays"),
          ("data", "Workbench"),
        ],
        active="controls",
        design~,
      ),
      @kit.card(
        [
          @ui.ViewBuilder::make("ui:hstack")
          .class_name("flex flex-row flex-wrap items-center gap-2")
          .prop_str("chrome", "styled")
          .children([
            @kit.button("Primary", design~, variant="primary"),
            @kit.button("Secondary", design~, variant="secondary"),
            @kit.button("Outline", design~, variant="outline"),
            @kit.button("Danger", design~, variant="danger"),
            @kit.badge("v\{@kit.version()}", design~, tone="info"),
            @kit.badge("PASS", design~, tone="success"),
            @kit.kbd("⌘K", design~),
          ]),
          @kit.separator(design~),
          @kit.field(
            @kit.input(
              value="opraying/ui-kit",
              placeholder="Package name",
              design~,
            ),
            label="Module",
            hint="Zero-FFI native + js component kit",
            design~,
          ),
          @ui.ViewBuilder::make("ui:hstack")
          .class_name("flex flex-row items-center gap-4")
          .prop_str("chrome", "styled")
          .children([
            @kit.switch_toggle(checked=true, label="Dark mode", design~),
            @kit.checkbox(checked=true, label="Enable AgentBridge", design~),
            @kit.avatar("UK", design~, size="md", tone="accent"),
          ]),
          @kit.slider(value=68.0, min=0.0, max=100.0, label="Opacity", design~),
          @kit.progress(value=0.72, label="Migration progress", design~),
          @kit.callout(
            [@ui.ViewNode::text("All styles resolved from DesignSystemSpec.")],
            title="Zero Hardcoded Colors",
            tone="info",
            design~,
          ),
        ],
        title="UiKit Core Controls",
        detail="Preset: \{design.name}",
        design~,
      ),
      @kit.data_table(
        [
          { id: "pkg", label: "Package", },
          { id: "tier", label: "Layer", },
          { id: "status", label: "Status", },
        ],
        [
          { id: "1", cells: ["UiKitBehaviors", "L0", "23 primitives"], },
          { id: "2", cells: ["UiKitSpec", "L1", "26 specs + AgentBridge"], },
          { id: "3", cells: ["UiKitSkinBuiltin", "L3", "8 skins"], },
          { id: "4", cells: ["UiKit", "L4", "34 components"], },
        ],
        selected_id="4",
        design~,
      ),
      @kit.pagination(page=1, total_pages=3, design~),
    ])

  @kit.sidebar_shell(
    [
      {
        title: "Design System",
        items: [
          ("default", "Default"),
          ("cartridge", "Cartridge"),
          ("apple-hig", "Apple HIG"),
          ("material3", "Material 3"),
          ("winui3", "WinUI 3"),
        ],
      },
    ],
    main_content,
    active_id="apple-hig",
    design~,
  )
}

///|
fn main {
  let design = @skins.apple_hig().design()
  let page = build_demo_page(design)
  let sheet = @tw.TailwindSheet::new(design~)
  let body = StringBuilder()
  render_vnode_html(page.to_vnode(), sheet, body)
  let vars_css = design.to_css_variables_stylesheet()
  let tw_css = sheet.to_css()
  let html = "<!doctype html><html><head><meta charset=\"utf-8\"><style>\n" +
    vars_css +
    "\n" +
    tw_css +
    "\n</style></head><body class=\"bg-canvas text-label p-6\">\n" +
    body.to_string() +
    "\n</body></html>"
  let skill_md = @codegen.generate_agent_skill_md()
  println(
    "mbt-ui-kit basic example: ok (version=\{@kit.version()}, preset=\{design.name}, specs=\{@kit.all_component_specs().length()}, html=\{html.length()}B, css=\{tw_css.length()}B, skill_md=\{skill_md.length()}B)",
  )
}
