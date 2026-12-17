///|
/// The built-in component catalog as registry entries (§4, P4c): every
/// built-in core component is a `define_component` entry here (prop-bag
/// entries for the data-driven catalog, plus the typed pilots `Button`,
/// `Switch` and `Dialog` from `UiKitAuthoring`). Guest hosts dispatch to
/// these entries by name, so the guest and MoonBit-native paths share one
/// implementation. Layer-3 widget entries live in `UiKitWidgets`.

///|
type BagCtx = @UiKitAuthoring.BagCtx

///|
type KitNode = @Ui.ViewNode[@UiKitAuthoring.Silent, @Ui.NoEnv]

///|
/// The catalog spec named `name` (aborts on an unknown name: catalog
/// entries are declared against `@spec.all_component_specs()`).
pub fn catalog_spec(name : String) -> @spec.ComponentSpec {
  for s in @spec.all_component_specs() {
    if s.js_name == name {
      return s
    }
  }
  abort("UiKitComponents: no ComponentSpec named " + name)
}

///|
fn bag(
  name : String,
  render : (BagCtx) -> KitNode,
) -> @UiKitAuthoring.ComponentDef[@UiKitAuthoring.BagProps] {
  @UiKitAuthoring.define_bag_component(catalog_spec(name), render)
}

///|
fn json_menu_items(
  b : @spec.PropBag,
  key : String,
) -> (Array[BagMenuItem], Map[String, String]) {
  let out : Array[BagMenuItem] = []
  let subtitles : Map[String, String] = Map([])
  guard b.json(key) is Some(Array(arr)) else { return (out, subtitles) }
  for item in arr {
    match item {
      Object(obj) => {
        let id = match obj.get("id") {
          Some(String(s)) => s
          _ => ""
        }
        let label = match obj.get("label") {
          Some(String(s)) => s
          _ =>
            match obj.get("title") {
              Some(String(s)) => s
              _ => id
            }
        }
        let disabled = match obj.get("disabled") {
          Some(True) => true
          _ => false
        }
        let shortcut = match obj.get("shortcut") {
          Some(String(s)) => s
          _ => ""
        }
        match obj.get("subtitle") {
          Some(String(sub)) if !sub.is_empty() => subtitles.set(id, sub)
          _ => ()
        }
        out.push(BagMenuItem::new(id, label, disabled~, shortcut~))
      }
      String(s) => out.push(BagMenuItem::new(s, s))
      _ => ()
    }
  }
  (out, subtitles)
}

///|
fn avatar_hex6(hex : UInt32) -> String {
  let rgb = hex & 0xFFFFFFU
  let chars = "0123456789abcdef".to_array()
  let sb = StringBuilder()
  sb.write_char('#')
  for shift = 20; shift >= 0; shift = shift - 4 {
    let nib = ((rgb >> shift) & 0xFU).reinterpret_as_int()
    sb.write_char(chars[nib])
  }
  sb.to_string()
}

///|
fn suffix_testid(t : String?, suffix : String) -> String? {
  match t {
    Some(t) => Some(t + suffix)
    None => None
  }
}

///|
fn render_badge(c : BagCtx) -> KitNode {
  prim_badge(
    c.str("label", default=c.str("text", default="Badge")),
    design=c.design,
    tone=c.str("tone", default="neutral"),
    dot=c.bool("dot"),
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_input(c : BagCtx) -> KitNode {
  prim_input(
    value=c.str("value"),
    placeholder=c.str("placeholder"),
    input_type=c.str("input_type", default="text"),
    design=c.design,
    disabled=c.bool("disabled"),
    invalid=c.bool("invalid"),
    on_input=fn(val) {
      c.sync("value", Str(val))
      c.emit("input", [Str(val)])
      c.inert()
    },
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_slider(c : BagCtx) -> KitNode {
  prim_slider(
    value=c.num("value", default=c.num("num_value")),
    min=c.num("min"),
    max=c.num("max", default=100.0),
    design=c.design,
    disabled=c.bool("disabled"),
    label=c.str("label"),
    on_change=fn(val) {
      c.sync("value", Num(val))
      c.emit("change", [Num(val)])
      c.inert()
    },
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_progress(c : BagCtx) -> KitNode {
  prim_progress(
    value=c.num("value"),
    indeterminate=c.bool("indeterminate"),
    label=c.str("label"),
    design=c.design,
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_callout(c : BagCtx) -> KitNode {
  let body = c.str("body", default=c.str("detail"))
  let kids : Array[KitNode] = if body.is_empty() {
    []
  } else {
    let body_cls = @skin.part_class(c.design, "callout.detail")
    [
      @Ui.ViewBuilder::make("ui:label")
      .attr("data-slot", "callout-detail")
      .prop_str("class", body_cls)
      .prop_str("text", body)
      .text_child(body),
    ]
  }
  prim_callout(
    kids[:],
    title=c.str("title"),
    tone=c.str("tone", default="neutral"),
    design=c.design,
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_separator(c : BagCtx) -> KitNode {
  prim_separator(
    vertical=c.bool("vertical"),
    design=c.design,
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_avatar(c : BagCtx) -> KitNode {
  let initials = c.str("initials", default=c.str("label", default="?"))
  let eff_initials = if initials.is_empty() { "?" } else { initials }
  match c.props.num_opt("bg") {
    Some(bg_num) => {
      let sz = match c.props.num_opt("size_px") {
        Some(px) => px.round().to_int().max(16)
        None => 36
      }
      let hex = avatar_hex6(bg_num.to_int().reinterpret_as_uint() & 0xFFFFFFU)
      let base_cls = "w-[\{sz}px] h-[\{sz}px] rounded-full items-center justify-center shrink-0 bg-[\{hex}]"
      let root_cls = if c.extra_class().is_empty() {
        base_cls
      } else {
        "\{base_cls} \{c.extra_class()}"
      }
      let mut b = @Ui.ViewBuilder::make("ui:hstack")
        .attr("data-slot", "avatar-root")
        .attr("role", "img")
        .prop_str("class", root_cls)
      match c.testid() {
        Some(tid) =>
          b = b.attr("id", tid).attr("data-testid", tid).prop_str("testid", tid)
        None => ()
      }
      b.children([
        @Ui.ViewBuilder::make("ui:label")
        .attr("data-slot", "avatar-initials")
        .prop_str("class", "text-[12px] font-bold text-primary-foreground")
        .prop_str("text", eff_initials)
        .text_child(eff_initials),
      ])
    }
    None => {
      let extra = match c.props.num_opt("size_px") {
        Some(px) => {
          let sz = px.round().to_int().max(16)
          if c.extra_class().is_empty() {
            "w-[\{sz}px] h-[\{sz}px] shrink-0"
          } else {
            "w-[\{sz}px] h-[\{sz}px] shrink-0 \{c.extra_class()}"
          }
        }
        None => c.extra_class()
      }
      prim_avatar(
        eff_initials,
        size=c.str("size", default="md"),
        tone=c.str("tone", default="accent"),
        design=c.design,
        extra_class=extra,
        testid?=c.testid(),
      )
    }
  }
}

///|
fn render_kbd(c : BagCtx) -> KitNode {
  prim_kbd(
    c.str("text", default=c.str("label", default="⌘K")),
    design=c.design,
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_skeleton(c : BagCtx) -> KitNode {
  prim_skeleton(
    variant=c.str("variant", default="block"),
    design=c.design,
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_tabs(c : BagCtx) -> KitNode {
  let items = @UiKitAuthoring.bag_pairs(c.props, "items")
  let active = c.str(
    "active",
    default=if items.is_empty() { "" } else { items[0].0 },
  )
  prim_tabs(
    items[:],
    active~,
    design=c.design,
    on_select_cb=fn(tab_id) {
      c.commit("active", Str(tab_id), "select", [Str(tab_id)])
    },
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_accordion(c : BagCtx) -> KitNode {
  let raw_items = @UiKitAuthoring.bag_pairs(c.props, "items")
  let active = c.str("active")
  let open_ids = @UiKitAuthoring.bag_str_array(c.props, "open_ids")
  let items : Array[BagAccordionItem[@UiKitAuthoring.Silent, @Ui.NoEnv]] = []
  for pair in raw_items {
    let is_open = pair.0 == active || open_ids.contains(pair.0)
    items.push({
      id: pair.0,
      title: pair.1,
      open: is_open,
      body: @Ui.ViewNode::empty(),
    })
  }
  prim_accordion(
    items[:],
    design=c.design,
    on_toggle_cb=fn(item_id) {
      let next = if c.str("active") == item_id { "" } else { item_id }
      c.commit("active", Str(next), "toggle", [Str(item_id)])
    },
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_sheet(c : BagCtx) -> KitNode {
  prim_sheet(
    [],
    open=c.bool("open"),
    side=c.str("side", default="right"),
    design=c.design,
    close_on_backdrop=c.bool("close_on_backdrop", default=true),
    on_dismiss_cb=fn() { c.commit("open", Bool(false), "dismiss", []) },
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_menu(c : BagCtx) -> KitNode {
  let (items, subtitles) = json_menu_items(c.props, "items")
  prim_menu(
    items[:],
    open=c.bool("open", default=true),
    highlighted=c.str("highlighted"),
    subtitles~,
    design=c.design,
    on_select_cb=fn(item_id) { c.emit("select", [Str(item_id)]) },
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_select(c : BagCtx) -> KitNode {
  let opts = @UiKitAuthoring.bag_pairs(c.props, "options")
  prim_select(
    opts[:],
    value=c.str("value"),
    placeholder=c.str("placeholder", default="Select…"),
    open=c.bool("open"),
    highlighted=c.str("highlighted"),
    design=c.design,
    disabled=c.bool("disabled"),
    on_toggle_cb=fn() {
      let next = !c.bool("open")
      c.commit("open", Bool(next), "open_change", [Bool(next)])
    },
    on_select_cb=fn(val) {
      c.sync("value", Str(val))
      c.sync("open", Bool(false))
      c.emit("select", [Str(val)])
      c.refresh()
    },
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_toast(c : BagCtx) -> KitNode {
  if !c.bool("open", default=true) {
    return @Ui.ViewNode::empty()
  }
  prim_toast(
    title=c.str("title", default="Notification"),
    body=c.str("body"),
    design=c.design,
    on_dismiss_cb=fn() { c.commit("open", Bool(false), "dismiss", []) },
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_breadcrumb(c : BagCtx) -> KitNode {
  let items = @UiKitAuthoring.bag_pairs(c.props, "items")
  prim_breadcrumb(
    items[:],
    design=c.design,
    on_navigate_cb=fn(item_id) { c.emit("navigate", [Str(item_id)]) },
    separator_text=c.str("separator", default="/"),
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_empty_state(c : BagCtx) -> KitNode {
  prim_empty_state(
    title=c.str("title", default="Empty"),
    detail=c.str("detail"),
    design=c.design,
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
fn render_field(c : BagCtx) -> KitNode {
  prim_field(
    @Ui.ViewNode::empty(),
    label=c.str("label"),
    hint=c.str("hint"),
    error=c.str("error"),
    design=c.design,
    extra_class=c.extra_class(),
    testid?=c.testid(),
  )
}

///|
/// `NavStack` header. Hosts resolve the effective header props (title,
/// subtitle, `header_hidden`, `can_back`) from the active screen into the
/// bag before rendering.
fn render_nav_stack(c : BagCtx) -> KitNode {
  if c.bool("header_hidden") {
    return @Ui.ViewNode::empty()
  }
  let testid = c.testid()
  prim_nav_header_bar(
    title=c.str("title"),
    subtitle=c.str("subtitle"),
    back_label=c.str("back_label", default="Back"),
    can_back=c.bool("can_back"),
    large_title=c.bool("large_title"),
    design=c.design,
    on_back_cb=fn() { c.emit("back", []) },
    back_testid?=suffix_testid(testid, "-back"),
    testid?=suffix_testid(testid, "-header"),
  )
}

///|
fn render_nav_tabs(c : BagCtx) -> KitNode {
  let pairs = @UiKitAuthoring.bag_pairs(c.props, "items")
  let testid = c.testid()
  prim_nav_tabs_bar(
    pairs[:],
    active=c.str("active"),
    placement=c.str("placement", default="top"),
    design=c.design,
    on_change_cb=fn(val) { c.commit("active", Str(val), "change", [Str(val)]) },
    item_testid_prefix?=testid,
    testid?=suffix_testid(testid, "-bar"),
  )
}

///|
/// Structural navigation containers render nothing themselves (their
/// children live in host slots).
fn render_nothing(_c : BagCtx) -> KitNode {
  @Ui.ViewNode::empty()
}

///|
fn render_chip(c : BagCtx) -> KitNode {
  let selected = c.bool("selected")
  let label = c.str("label", default=c.str("text", default="Chip"))
  let root_cls = if selected {
    @skin.part_class(
      c.design,
      "chip.root",
      extra="self-start bg-primary border-primary \{c.extra_class()}",
    )
  } else {
    @skin.part_class(
      c.design,
      "chip.root",
      extra="self-start \{c.extra_class()}",
    )
  }
  let lbl_cls = if selected {
    @skin.part_class(c.design, "chip.labelOn")
  } else {
    @skin.part_class(c.design, "chip.label")
  }
  let mut b = @Ui.ViewBuilder::make("ui:row_button")
    .attr("data-slot", "chip-root")
    .attr("role", "button")
    .attr("aria-pressed", if selected { "true" } else { "false" })
    .class_name(root_cls)
    .prop_str("class", root_cls)
    .prop_bool("selected", selected)
    .on_ex("click", fn(_) {
      let next = !c.bool("selected")
      c.sync("selected", Bool(next))
      c.emit("press", [])
      c.emit("change", [Bool(next)])
      c.refresh()
      None
    })
  match c.testid() {
    Some(tid) =>
      b = b.attr("id", tid).attr("data-testid", tid).prop_str("testid", tid)
    None => ()
  }
  b.children([
    @Ui.ViewBuilder::make("ui:label")
    .attr("data-slot", "chip-label")
    .class_name(lbl_cls)
    .prop_str("class", lbl_cls)
    .prop_str("text", label)
    .text_child(label),
  ])
}

///|
fn render_spinner(c : BagCtx) -> KitNode {
  let label = c.str("label")
  let sz = c.num("size", default=24.0).to_int().max(12)
  let indicator = @Ui.ViewBuilder::make("ui:vstack")
    .attr("data-slot", "spinner-indicator")
    .class_name(@skin.part_class(c.design, "spinner.md"))
    .prop_str("class", @skin.part_class(c.design, "spinner.md"))
    .prop_num("width", sz.to_double())
    .prop_num("height", sz.to_double())
    .children([
      @UiKitWidgets.icon_view(
        @UiKitIcons.IconId::Loader,
        size=sz.to_double(),
        palette=Some(c.palette()),
      ),
    ])
  let mut row = @Ui.ViewBuilder::make("ui:hstack")
    .attr("data-slot", "spinner-row")
    .attr("role", "status")
    .class_name(
      @skin.part_class(c.design, "spinner.row", extra=c.extra_class()),
    )
    .prop_str(
      "class",
      @skin.part_class(c.design, "spinner.row", extra=c.extra_class()),
    )
  match c.testid() {
    Some(tid) =>
      row = row.attr("id", tid).attr("data-testid", tid).prop_str("testid", tid)
    None => ()
  }
  let kids : Array[KitNode] = [indicator]
  if !label.is_empty() {
    kids.push(
      @Ui.ViewBuilder::make("ui:label")
      .class_name("text-[12px] text-muted-foreground")
      .prop_str("class", "text-[12px] text-muted-foreground")
      .prop_str("text", label)
      .text_child(label),
    )
  }
  row.children(kids)
}

///|
fn render_stat_card(c : BagCtx) -> KitNode {
  let title = c.str("title")
  let value = c.str("value")
  let mut root = @Ui.ViewBuilder::make("ui:vstack")
    .attr("data-slot", "statcard-root")
    .attr("role", "region")
    .class_name(
      @skin.part_class(c.design, "statcard.root", extra=c.extra_class()),
    )
    .prop_str(
      "class",
      @skin.part_class(c.design, "statcard.root", extra=c.extra_class()),
    )
  match c.testid() {
    Some(tid) =>
      root = root
        .attr("id", tid)
        .attr("data-testid", tid)
        .prop_str("testid", tid)
    None => ()
  }
  root.children([
    @Ui.ViewBuilder::make("ui:label")
    .attr("data-slot", "statcard-title")
    .class_name(@skin.part_class(c.design, "statcard.title"))
    .prop_str("class", @skin.part_class(c.design, "statcard.title"))
    .prop_str("text", title)
    .text_child(title),
    @Ui.ViewBuilder::make("ui:label")
    .attr("data-slot", "statcard-value")
    .class_name(@skin.part_class(c.design, "statcard.value"))
    .prop_str("class", @skin.part_class(c.design, "statcard.value"))
    .prop_str("text", value)
    .text_child(value),
  ])
}

///|
fn render_key_value_table(c : BagCtx) -> KitNode {
  let pairs = @UiKitAuthoring.bag_pairs(c.props, "rows")
  let row_cls = @skin.part_class(c.design, "kvtable.row")
  let rows : Array[KitNode] = []
  for r in pairs {
    rows.push(
      @Ui.ViewBuilder::make("ui:hstack")
      .attr("data-slot", "kvtable-row")
      .attr("role", "row")
      .class_name(row_cls)
      .prop_str("class", row_cls)
      .children([
        @Ui.ViewBuilder::make("ui:label")
        .prop_str("class", "text-[12px] text-muted-foreground font-semibold")
        .prop_str("text", r.0)
        .text_child(r.0),
        @Ui.ViewBuilder::make("ui:label")
        .prop_str("class", "text-[12px] text-foreground font-mono")
        .prop_str("text", r.1)
        .text_child(r.1),
      ]),
    )
  }
  let mut root = @Ui.ViewBuilder::make("ui:vstack")
    .attr("data-slot", "kvtable-root")
    .attr("role", "table")
    .class_name(
      @skin.part_class(c.design, "kvtable.root", extra=c.extra_class()),
    )
    .prop_str(
      "class",
      @skin.part_class(c.design, "kvtable.root", extra=c.extra_class()),
    )
  match c.testid() {
    Some(tid) =>
      root = root
        .attr("id", tid)
        .attr("data-testid", tid)
        .prop_str("testid", tid)
    None => ()
  }
  root.children(rows)
}

///|
fn render_link_view(c : BagCtx) -> KitNode {
  let label = c.str("label")
  let kind = c.str("kind", default="inline")
  let disabled = c.bool("disabled")
  let current = c.bool("current")
  let suffix = match kind {
    "external" => " ↗"
    "route" => " ›"
    _ => ""
  }
  let text_cls = if disabled {
    "text-[12px] text-muted-foreground opacity-40"
  } else if current {
    "text-[12px] font-bold text-foreground"
  } else {
    @skin.part_class(c.design, "link.label")
  }
  let root_cls = @skin.part_class(
    c.design,
    "link.root",
    extra=if disabled {
      "opacity-40 \{c.extra_class()}"
    } else {
      c.extra_class()
    },
  )
  let mut b = @Ui.ViewBuilder::make("ui:row_button")
    .attr("data-slot", "link-root")
    .attr("role", "link")
    .class_name(root_cls)
    .prop_str("class", root_cls)
    .prop_str("href", c.str("href"))
  match c.testid() {
    Some(tid) =>
      b = b.attr("id", tid).attr("data-testid", tid).prop_str("testid", tid)
    None => ()
  }
  if disabled {
    b = b.bool_attr("disabled", true).prop_bool("disabled", true)
  } else {
    b = b.on_ex("click", fn(_) {
      c.emit("press", [])
      None
    })
  }
  b.children([
    @Ui.ViewBuilder::make("ui:label")
    .attr("data-slot", "link-label")
    .class_name(text_cls)
    .prop_str("class", text_cls)
    .prop_str("text", label + suffix)
    .text_child(label + suffix),
  ])
}

///|
fn render_avatar_group(c : BagCtx) -> KitNode {
  let pairs = @UiKitAuthoring.bag_pairs(c.props, "items")
  let max_visible = c.num("max_visible", default=3.0).to_int().max(1)
  let limit = if pairs.length() > max_visible {
    max_visible
  } else {
    pairs.length()
  }
  let overflow = pairs.length() - limit
  let nodes : Array[KitNode] = []
  for i in 0..<limit {
    nodes.push(prim_avatar(pairs[i].0, design=c.design))
  }
  if overflow > 0 {
    nodes.push(
      @Ui.ViewBuilder::make("ui:vstack")
      .attr("data-slot", "avatargroup-overflow")
      .class_name(@skin.part_class(c.design, "avatargroup.overflow"))
      .prop_str("class", @skin.part_class(c.design, "avatargroup.overflow"))
      .children([
        @Ui.ViewBuilder::make("ui:label")
        .prop_str("class", "text-[12px] font-bold text-foreground")
        .prop_str("text", "+\{overflow}")
        .text_child("+\{overflow}"),
      ]),
    )
  }
  let mut root = @Ui.ViewBuilder::make("ui:hstack")
    .attr("data-slot", "avatargroup-root")
    .attr("role", "group")
    .class_name(
      @skin.part_class(c.design, "avatargroup.root", extra=c.extra_class()),
    )
    .prop_str(
      "class",
      @skin.part_class(c.design, "avatargroup.root", extra=c.extra_class()),
    )
  match c.testid() {
    Some(tid) =>
      root = root
        .attr("id", tid)
        .attr("data-testid", tid)
        .prop_str("testid", tid)
    None => ()
  }
  root.children(nodes)
}

///|
fn render_glass_card(c : BagCtx) -> KitNode {
  let body : Array[KitNode] = []
  match c.text_opt("title") {
    Some(t) =>
      body.push(
        @Ui.ViewBuilder::make("ui:label")
        .attr("data-slot", "glasscard-title")
        .class_name(@skin.part_class(c.design, "glasscard.title"))
        .prop_str("class", @skin.part_class(c.design, "glasscard.title"))
        .prop_str("text", t)
        .text_child(t),
      )
    None => ()
  }
  match c.text_opt("subtitle") {
    Some(sub) =>
      body.push(
        @Ui.ViewBuilder::make("ui:label")
        .prop_str("class", "text-[12px] text-muted-foreground")
        .prop_str("text", sub)
        .text_child(sub),
      )
    None => ()
  }
  let mut root = @Ui.ViewBuilder::make("ui:vstack")
    .attr("data-slot", "glasscard-root")
    .attr("role", "region")
    .class_name(
      @skin.part_class(c.design, "glasscard.root", extra=c.extra_class()),
    )
    .prop_str(
      "class",
      @skin.part_class(c.design, "glasscard.root", extra=c.extra_class()),
    )
  match c.testid() {
    Some(tid) =>
      root = root
        .attr("id", tid)
        .attr("data-testid", tid)
        .prop_str("testid", tid)
    None => ()
  }
  root.children(body)
}

///|
fn render_shortcut_sheet(c : BagCtx) -> KitNode {
  if !c.bool("open") {
    return @Ui.ViewNode::empty()
  }
  let title = c.str("title", default="Keyboard Shortcuts")
  let rows : Array[KitNode] = []
  match c.props.json("entries") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(obj) => {
            let keys = match obj.get("keys") {
              Some(String(s)) => s
              _ => ""
            }
            let desc = match obj.get("description") {
              Some(String(s)) => s
              _ => ""
            }
            rows.push(
              @Ui.ViewBuilder::make("ui:hstack")
              .attr("data-slot", "shortcutsheet-row")
              .class_name(@skin.part_class(c.design, "shortcutsheet.row"))
              .prop_str(
                "class",
                @skin.part_class(c.design, "shortcutsheet.row"),
              )
              .children([
                @Ui.ViewBuilder::make("ui:label")
                .prop_str("class", "text-[12px] text-foreground")
                .prop_str("text", desc)
                .text_child(desc),
                prim_badge(keys, design=c.design, tone="info"),
              ]),
            )
          }
          _ => ()
        }
      }
    _ => ()
  }
  let panel = @Ui.ViewBuilder::make("ui:vstack")
    .attr("data-slot", "shortcutsheet-panel")
    .class_name(@skin.part_class(c.design, "shortcutsheet.panel"))
    .prop_str("class", @skin.part_class(c.design, "shortcutsheet.panel"))
    .children([
      @Ui.ViewBuilder::make("ui:label")
      .prop_str("class", "text-base font-bold text-foreground")
      .prop_str("text", title)
      .text_child(title),
      @Ui.ViewBuilder::make("ui:vstack")
      .prop_str("class", "w-full gap-1")
      .children(rows),
    ])
  prim_dialog(
    [panel],
    open=true,
    design=c.design,
    on_dismiss_cb=fn() { c.commit("open", Bool(false), "dismiss", []) },
    testid?=c.testid(),
  )
}

///|
/// The prop-bag catalog definitions, in catalog order.
pub fn catalog_bag_defs() -> Array[
  @UiKitAuthoring.ComponentDef[@UiKitAuthoring.BagProps],
] {
  [
    bag("Badge", render_badge),
    bag("Chip", render_chip),
    bag("Spinner", render_spinner),
    bag("StatCard", render_stat_card),
    bag("KeyValueTable", render_key_value_table),
    bag("LinkView", render_link_view),
    bag("AvatarGroup", render_avatar_group),
    bag("GlassCard", render_glass_card),
    bag("ShortcutSheet", render_shortcut_sheet),
    bag("Tabs", render_tabs),
    bag("Input", render_input),
    bag("Field", render_field),
    bag("Slider", render_slider),
    bag("Progress", render_progress),
    bag("Separator", render_separator),
    bag("Callout", render_callout),
    bag("Skeleton", render_skeleton),
    bag("Avatar", render_avatar),
    bag("Kbd", render_kbd),
    bag("Accordion", render_accordion),
    bag("Sheet", render_sheet),
    bag("Menu", render_menu),
    bag("Select", render_select),
    bag("Toast", render_toast),
    bag("Breadcrumb", render_breadcrumb),
    bag("EmptyState", render_empty_state),
    bag("NavStack", render_nav_stack),
    bag("NavScreen", render_nothing),
    bag("NavTabs", render_nav_tabs),
    bag("NavSplit", render_nothing),
  ]
}

///|
/// Add `defs` to `registry`, aborting on a registration error (catalog
/// definitions are static; a failure is a programming error).
pub fn add_all(
  registry : @UiKitAuthoring.ComponentRegistry,
  defs : Array[@UiKitAuthoring.ComponentDef[@UiKitAuthoring.BagProps]],
) -> Unit {
  for d in defs {
    match registry.add(d) {
      Ok(_) => ()
      Err(e) =>
        abort(
          "UiKitComponents: failed to register " +
          d.spec().js_name +
          ": " +
          @debug.to_string(e),
        )
    }
  }
}

///|
/// A registry with every core built-in: the typed pilots (`Button`,
/// `Switch`, `Dialog`) plus the prop-bag catalog entries.
pub fn catalog_registry() -> @UiKitAuthoring.ComponentRegistry {
  let registry = @UiKitAuthoring.builtin_registry()
  add_all(registry, catalog_bag_defs())
  registry
}

///|
/// A `KitEnv` over `catalog_registry()` for `skin`.
pub fn catalog_env(skin : @skin.Skin) -> @UiKitAuthoring.KitEnv {
  @UiKitAuthoring.KitEnv::new(
    skin,
    catalog_registry(),
    @spec.AgentRegistry::new(),
  )
}
