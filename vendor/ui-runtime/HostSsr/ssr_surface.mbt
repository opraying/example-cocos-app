///|
priv struct SsrNode {
  kind : @UiHostCore.NativeKind
  mut parent : Int32?
  children : Array[Int32]
  mut text : String
  mut title : String
  mut value : String
  mut placeholder : String
  mut symbol : String
  mut checked : Bool
  mut selected : String
  items : Array[(String, String)]
  mut open : Bool
  mut disabled : Bool
  mut horizontal : Bool
  mut vertical : Bool
  mut secure : Bool
  mut multiline : Bool
  mut min_val : Double
  mut max_val : Double
  mut num_val : Double
  mut step_val : Double
  mut anchor_width : Double
  mut html_tag : String?
  mut indeterminate : Bool
  mut testid : String
  mut tooltip : String
  mut class_raw : String
  user_classes : Array[String]
  mut surface_class : String?
  mut role_class : String?
  mut color_class : String?
  mut variant_class : String?
  mut border : Bool
  styles : Map[String, String]
  style_order : Array[String]
  attrs : Map[String, String]
  attr_order : Array[String]
}

///|
fn new_ssr_node(kind : @UiHostCore.NativeKind) -> SsrNode {
  {
    kind,
    parent: None,
    children: [],
    text: "",
    title: "",
    value: "",
    placeholder: "",
    symbol: "",
    checked: false,
    selected: "",
    items: [],
    open: false,
    disabled: false,
    horizontal: false,
    vertical: false,
    secure: false,
    multiline: false,
    min_val: 0.0,
    max_val: 1.0,
    num_val: 0.0,
    step_val: 0.0,
    anchor_width: 0.0,
    html_tag: None,
    indeterminate: false,
    testid: "",
    tooltip: "",
    class_raw: "",
    user_classes: [],
    surface_class: None,
    role_class: None,
    color_class: None,
    variant_class: None,
    border: false,
    styles: Map([]),
    style_order: [],
    attrs: Map([]),
    attr_order: [],
  }
}

///|
fn SsrNode::set_style(self : SsrNode, prop : String, val : String) -> Unit {
  if val.is_empty() {
    self.styles.remove(prop)
    return
  }
  if !self.styles.contains(prop) {
    self.style_order.push(prop)
  }
  self.styles[prop] = val
}

///|
fn SsrNode::set_attr(self : SsrNode, name : String, val : String) -> Unit {
  if !self.attrs.contains(name) {
    self.attr_order.push(name)
  }
  self.attrs[name] = val
}

///|
fn SsrNode::remove_attr(self : SsrNode, name : String) -> Unit {
  self.attrs.remove(name)
}

///|
/// Portable isomorphic SSR surface (`native + js`) producing HTML5 markup
/// structurally aligned with `HostDom` plus static Tailwind v4 CSS extraction
/// via `@Tailwind.TailwindSheet::to_css`.
pub struct SsrSurface {
  priv mut next_id : Int32
  priv nodes : Map[Int32, SsrNode]
  priv custom_views : Map[String, @UiHostCore.HostCustomViewSpec[Int32]]
  priv mut title_val : String
  priv mut dark_val : Bool
  priv design_val : @TailwindTokens.DesignSystemSpec?
}

///|
pub fn SsrSurface::new(
  design? : @TailwindTokens.DesignSystemSpec,
  dark~ : Bool = false,
) -> SsrSurface {
  let root = new_ssr_node(@UiHostCore.NativeKind::Root)
  let nodes : Map[Int32, SsrNode] = Map([])
  nodes[0] = root
  let ssr : SsrSurface = {
    next_id: 1,
    nodes,
    custom_views: Map([]),
    title_val: "",
    dark_val: dark,
    design_val: design,
  }
  ssr.custom_views["canvas"] = @UiHostCore.HostCustomViewSpec::make(create=fn() {
    ssr.create_node(Custom("canvas"))
  })
  ssr.custom_views["text_area"] = @UiHostCore.HostCustomViewSpec::make(
    create=fn() { ssr.create_node(Custom("text_area")) },
    controlled_props=["value"],
  )
  ssr
}

///|
pub fn SsrSurface::title(self : SsrSurface) -> String {
  self.title_val
}

///|
pub fn SsrSurface::is_dark(self : SsrSurface) -> Bool {
  self.dark_val
}

///|
fn SsrSurface::create_node(
  self : SsrSurface,
  kind : @UiHostCore.NativeKind,
) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  self.nodes[id] = new_ssr_node(kind)
  id
}

///|
fn SsrSurface::insert_before(
  self : SsrSurface,
  parent_id : Int32,
  child_id : Int32,
  anchor : Int32?,
) -> Unit {
  guard self.nodes.get(parent_id) is Some(parent) else { return }
  guard self.nodes.get(child_id) is Some(child) else { return }
  self.detach_node(child_id)
  child.parent = Some(parent_id)
  match anchor {
    Some(aid) => {
      let mut inserted = false
      for i = 0; i < parent.children.length(); i = i + 1 {
        if parent.children[i] == aid {
          parent.children.insert(i, child_id)
          inserted = true
          break
        }
      }
      if !inserted {
        parent.children.push(child_id)
      }
    }
    None => parent.children.push(child_id)
  }
}

///|
fn SsrSurface::detach_node(self : SsrSurface, child_id : Int32) -> Unit {
  guard self.nodes.get(child_id) is Some(child) else { return }
  match child.parent {
    Some(pid) => {
      match self.nodes.get(pid) {
        Some(p) =>
          for i = 0; i < p.children.length(); i = i + 1 {
            if p.children[i] == child_id {
              ignore(p.children.remove(i))
              break
            }
          }
        None => ()
      }
      child.parent = None
    }
    None => ()
  }
}

///|
fn SsrSurface::destroy_node(self : SsrSurface, id : Int32) -> Unit {
  if id == 0 {
    return
  }
  self.detach_node(id)
  self.nodes.remove(id)
}

///|
fn SsrSurface::set_prop(
  self : SsrSurface,
  id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  match prop {
    Padding(insets) =>
      node.set_style(
        "padding",
        "\{insets.top}px \{insets.right}px \{insets.bottom}px \{insets.left}px",
      )
    Spacing(sp) => node.set_style("gap", ssr_px(sp))
    Grow(g) => node.set_style("flex", if g { "1 1 0%" } else { "" })
    FlexGrow(v) => node.set_style("flex-grow", "\{v}")
    FlexShrink(v) => node.set_style("flex-shrink", "\{v}")
    FillCross(f) =>
      node.set_style("align-items", if f { "stretch" } else { "flex-start" })
    Align(a) =>
      match node.kind {
        Label | Paragraph | Heading(_) => {
          let ta = match a {
            Start | Stretch => "left"
            Center => "center"
            End => "right"
          }
          node.set_style("text-align", ta)
        }
        _ => node.set_style("align-items", ssr_align_css(a))
      }
    Justify(j) => node.set_style("justify-content", ssr_justify_css(j))
    Wrap(w) =>
      match w {
        Wrap => node.set_style("flex-wrap", "wrap")
        NoWrap => node.set_style("flex-wrap", "nowrap")
      }
    RowGap(v) => node.set_style("row-gap", if v > 0.0 { ssr_px(v) } else { "" })
    ColumnGap(v) =>
      node.set_style("column-gap", if v > 0.0 { ssr_px(v) } else { "" })
    GridColumns(tracks) =>
      node.set_style(
        "grid-template-columns",
        @UiHostCore.grid_tracks_to_css(tracks),
      )
    GridRows(tracks) =>
      node.set_style(
        "grid-template-rows",
        @UiHostCore.grid_tracks_to_css(tracks),
      )
    Width(v) => node.set_style("width", if v > 0.0 { ssr_px(v) } else { "" })
    Height(v) => node.set_style("height", if v > 0.0 { ssr_px(v) } else { "" })
    MinWidth(v) =>
      node.set_style("min-width", if v > 0.0 { ssr_px(v) } else { "" })
    MaxWidth(v) =>
      node.set_style("max-width", if v > 0.0 { ssr_px(v) } else { "" })
    MinHeight(v) =>
      node.set_style("min-height", if v > 0.0 { ssr_px(v) } else { "" })
    MaxHeight(v) =>
      node.set_style("max-height", if v > 0.0 { ssr_px(v) } else { "" })
    Horizontal(h) => node.horizontal = h
    Vertical(v) => node.vertical = v
    Surface(tok) => node.surface_class = ssr_surface_class(tok)
    CornerRadius(r) =>
      node.set_style("border-radius", if r > 0.0 { ssr_px(r) } else { "" })
    Border(b) => node.border = b
    Variant(v) => node.variant_class = ssr_variant_class(v)
    TextRole(r) => node.role_class = Some(ssr_role_class(r))
    FontSize(sz) =>
      node.set_style("font-size", if sz > 0.0 { ssr_px(sz) } else { "" })
    FontWeight(w) => node.set_style("font-weight", ssr_font_weight_css(w))
    Color(c) => node.color_class = Some(ssr_color_class(c))
    Selectable(sel) =>
      node.set_style("user-select", if sel { "text" } else { "none" })
    Text(t) => node.text = t
    Title(t) => node.title = t
    Value(v) => node.value = v
    NumValue(v) => node.num_val = v
    Min(v) => node.min_val = v
    Max(v) => node.max_val = v
    Step(v) => node.step_val = v
    Checked(b) => node.checked = b
    Selected(s) => node.selected = s
    Indeterminate(b) => node.indeterminate = b
    Placeholder(p) => node.placeholder = p
    Symbol(s) => node.symbol = s
    Items(xs) => {
      node.items.clear()
      for item in xs {
        node.items.push(item)
      }
    }
    Open(o) => node.open = o
    AnchorWidth(w) => node.anchor_width = w
    Disabled(d) => node.disabled = d
    TestId(tid) => {
      node.testid = tid
      node.remove_attr("data-testid")
    }
    Tooltip(tip) => node.tooltip = tip
    Opacity(op) => node.set_style("opacity", op.to_string())
    TranslateX(tx) => node.set_style("transform", "translateX(\{tx}px)")
    TranslateY(ty) => node.set_style("transform", "translateY(\{ty}px)")
    ScaleX(sx) => node.set_style("transform", "scaleX(\{sx})")
    ScaleY(sy) => node.set_style("transform", "scaleY(\{sy})")
    Sticky(b) =>
      if b {
        node.set_style("position", "sticky")
        node.set_style("top", "0px")
        node.set_style("z-index", "2")
      } else {
        node.set_style("position", "")
        node.set_style("top", "")
        node.set_style("z-index", "")
      }
    ImageSource(src) =>
      match src {
        FilePath(p) =>
          if !@UiHostCore.is_dangerous_url(p) {
            node.set_attr("src", p)
          } else {
            node.remove_attr("src")
          }
        Symbol(s) => node.set_attr("alt", s)
        RawBytes(_) => ()
      }
    ImageFit(fit) => {
      let css = match fit {
        Contain => "contain"
        Cover => "cover"
        Fill => "fill"
        Center => "none"
      }
      node.set_style("object-fit", css)
    }
    ClassName(cls) => {
      node.class_raw = cls
      node.user_classes.clear()
      let seen : Map[String, Bool] = Map([])
      for tok in cls.split(" ") {
        let s = tok.to_owned()
        if !s.is_empty() && !seen.contains(s) {
          seen[s] = true
          node.user_classes.push(s)
        }
      }
    }
    CustomProp(ck, cv) =>
      if ck == "__secure" {
        match cv {
          Bool(b) => node.secure = b
          _ => ()
        }
      } else if ck == "__multiline" {
        match cv {
          Bool(b) => node.multiline = b
          _ => ()
        }
      } else if ck == "__html_tag" {
        match cv {
          Str(raw) =>
            node.html_tag = @UiHostCore.sanitize_semantic_html_tag(raw)
          _ => ()
        }
      } else if ck == "cursor" {
        match cv {
          Str(raw) =>
            node.set_style(
              "cursor",
              @FabricStyle.cursor_token_to_css(raw).unwrap_or(""),
            )
          _ => ()
        }
      } else {
        match @UiHostCore.map_custom_html_attr(ck) {
          Some(attr_name) => {
            if attr_name == "data-testid" {
              match cv {
                Str(tid) => {
                  node.testid = tid
                  node.remove_attr("data-testid")
                }
                _ => ()
              }
              return
            }
            let val_opt : String? = match cv {
              Str(s) =>
                if (
                    attr_name == "href" ||
                    attr_name == "src" ||
                    attr_name == "action" ||
                    attr_name == "formaction" ||
                    attr_name == "poster" ||
                    attr_name == "data"
                  ) &&
                  @UiHostCore.is_dangerous_url(s) {
                  Option::None
                } else {
                  Some(s)
                }
              Num(n) => Some(n.to_string())
              Bool(true) =>
                if attr_name.has_prefix("aria-") ||
                  attr_name == "contenteditable" ||
                  attr_name == "spellcheck" ||
                  attr_name == "draggable" {
                  Some("true")
                } else {
                  Some("")
                }
              Bool(false) | Bytes(_) => Option::None
            }
            match val_opt {
              Some("") if attr_name == "href" ||
                attr_name == "src" ||
                attr_name == "action" ||
                attr_name == "formaction" ||
                attr_name == "role" ||
                attr_name.has_prefix("aria-") => node.remove_attr(attr_name)
              Some(v) => node.set_attr(attr_name, v)
              None => node.remove_attr(attr_name)
            }
            if attr_name == "data-state" {
              if val_opt == Some("selected") {
                node.set_attr("data-selected", "")
              } else {
                node.remove_attr("data-selected")
              }
              if val_opt == Some("open") {
                node.set_attr("data-open", "")
              } else {
                node.remove_attr("data-open")
              }
            } else if attr_name == "aria-selected" {
              if val_opt == Some("true") {
                node.set_attr("data-selected", "")
              } else if node.attrs.get("data-state") != Some("selected") {
                node.remove_attr("data-selected")
              }
            }
          }
          None => ()
        }
      }
    _ => ()
  }
}

///|
pub fn SsrSurface::host_ops(
  self : SsrSurface,
) -> @HostDriverCore.HostOps[Int32] {
  @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(kind) { self.create_node(kind) },
    insert_before=fn(p, c, a) { self.insert_before(p, c, a) },
    detach_node=fn(c) { self.detach_node(c) },
    destroy_node=fn(id) { self.destroy_node(id) },
    set_prop=fn(id, prop) { self.set_prop(id, prop) },
    set_listener=fn(_id, _cb) { () },
    run_host_effect=fn(kind, _target, arg) {
      if kind == "__dark_mode" {
        self.dark_val = arg == "1"
        "ok"
      } else {
        ""
      }
    },
    set_window_title=fn(title) { self.title_val = title },
    viewport_size=fn() { (1280.0, 820.0, 1.0) },
    custom_views=self.custom_views,
    engine_layout=false,
  )
}

///|
/// Mount a CSS-Native `UiHostSession[Int32]` onto an isomorphic `SsrSurface`.
pub fn mount_session(
  design? : @TailwindTokens.DesignSystemSpec,
  dark~ : Bool = false,
  device_hub? : @UiHostCore.HostDeviceHub,
  setup? : (SsrSurface) -> Unit,
) -> (SsrSurface, @UiHost.UiHostSession[Int32]) {
  let surface = SsrSurface::new(design?, dark~)
  match setup {
    Some(f) => f(surface)
    None => ()
  }
  let session = @UiHost.UiHostSession::new_css_native(
    surface.host_ops(),
    device?=device_hub,
  )
  if dark {
    session.set_dark_mode(true)
  }
  (surface, session)
}

///|
fn write_html_escaped(buf : StringBuilder, s : String) -> Unit {
  for ch in s {
    match ch {
      '&' => buf.write_string("&amp;")
      '<' => buf.write_string("&lt;")
      '>' => buf.write_string("&gt;")
      '"' => buf.write_string("&quot;")
      '\'' => buf.write_string("&#39;")
      _ => buf.write_char(ch)
    }
  }
}

///|
fn append_class_list(base_classes : Array[String], node : SsrNode) -> String {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  fn push_cls(c : String) {
    if !c.is_empty() && !seen.contains(c) {
      seen[c] = true
      out.push(c)
    }
  }
  for c in base_classes {
    push_cls(c)
  }
  match node.surface_class {
    Some(c) => push_cls(c)
    None => ()
  }
  match node.role_class {
    Some(c) => push_cls(c)
    None => ()
  }
  match node.color_class {
    Some(c) => push_cls(c)
    None => ()
  }
  match node.variant_class {
    Some(c) => push_cls(c)
    None => ()
  }
  if node.border {
    push_cls("uin-border")
  }
  for c in node.user_classes {
    push_cls(c)
  }
  let buf = StringBuilder()
  for i = 0; i < out.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(' ')
    }
    buf.write_string(out[i])
  }
  buf.to_string()
}

///|
fn write_attr(buf : StringBuilder, name : String, val : String) -> Unit {
  buf.write_char(' ')
  buf.write_string(name)
  if !val.is_empty() {
    buf.write_string("=\"")
    write_html_escaped(buf, val)
    buf.write_char('"')
  }
}

///|
fn write_common_attrs(
  buf : StringBuilder,
  node : SsrNode,
  class_str : String,
  extra_style~ : String = "",
) -> Unit {
  if !class_str.is_empty() {
    write_attr(buf, "class", class_str)
  }
  if !node.testid.is_empty() {
    write_attr(buf, "data-testid", node.testid)
  }
  if !node.tooltip.is_empty() {
    write_attr(buf, "title", node.tooltip)
  }
  if node.disabled {
    write_attr(buf, "disabled", "")
    if !node.attrs.contains("aria-disabled") {
      write_attr(buf, "aria-disabled", "true")
    }
  }
  for k in node.attr_order {
    if k == "data-testid" && !node.testid.is_empty() {
      continue
    }
    if k == "disabled" && node.disabled {
      continue
    }
    match node.attrs.get(k) {
      Some(v) => {
        if k == "role" &&
          v == "button" &&
          (node.kind == Button || node.kind == RowButton) {
          continue
        }
        if k == "aria-current" && v.is_empty() {
          continue
        }
        write_attr(buf, k, v)
      }
      None => ()
    }
  }
  let style_buf = StringBuilder()
  let mut has_style = false
  if !extra_style.is_empty() {
    style_buf.write_string(extra_style)
    has_style = true
  }
  for sk in node.style_order {
    match node.styles.get(sk) {
      Some(sv) => {
        if has_style {
          style_buf.write_string(";")
        }
        style_buf.write_string(sk)
        style_buf.write_char(':')
        style_buf.write_string(sv)
        has_style = true
      }
      None => ()
    }
  }
  if has_style {
    write_attr(buf, "style", style_buf.to_string())
  }
}

///|
fn SsrSurface::render_children_html(
  self : SsrSurface,
  children : Array[Int32],
  buf : StringBuilder,
) -> Unit {
  for cid in children {
    self.render_node_html(cid, buf)
  }
}

///|
fn SsrSurface::render_node_html(
  self : SsrSurface,
  id : Int32,
  buf : StringBuilder,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  match node.kind {
    Root | VStack => {
      let tag = node.html_tag.unwrap_or("div")
      buf.write_string("<\{tag}")
      write_common_attrs(buf, node, append_class_list(["uin-vstack"], node))
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</\{tag}>")
    }
    HStack => {
      let tag = node.html_tag.unwrap_or("div")
      buf.write_string("<\{tag}")
      write_common_attrs(buf, node, append_class_list(["uin-hstack"], node))
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</\{tag}>")
    }
    ZStack => {
      let tag = node.html_tag.unwrap_or("div")
      buf.write_string("<\{tag}")
      write_common_attrs(buf, node, append_class_list(["uin-zstack"], node))
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</\{tag}>")
    }
    Grid => {
      let tag = node.html_tag.unwrap_or("div")
      buf.write_string("<\{tag}")
      write_common_attrs(
        buf,
        node,
        append_class_list(["uin-grid"], node),
        extra_style="display:grid",
      )
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</\{tag}>")
    }
    Scroll => {
      let tag = node.html_tag.unwrap_or("div")
      let base = if node.horizontal {
        ["uin-scroll", "uin-scroll-horizontal"]
      } else {
        ["uin-scroll"]
      }
      buf.write_string("<\{tag}")
      write_common_attrs(buf, node, append_class_list(base, node))
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</\{tag}>")
    }
    Spacer => {
      buf.write_string("<div")
      if !node.attrs.contains("aria-hidden") {
        node.set_attr("aria-hidden", "true")
      }
      write_common_attrs(buf, node, append_class_list(["uin-spacer"], node))
      buf.write_string("></div>")
    }
    Divider => {
      let base = if node.vertical {
        ["uin-divider", "uin-divider-vertical"]
      } else {
        ["uin-divider"]
      }
      if !node.attrs.contains("role") {
        node.set_attr("role", "separator")
      }
      if !node.attrs.contains("aria-orientation") {
        node.set_attr(
          "aria-orientation",
          if node.vertical {
            "vertical"
          } else {
            "horizontal"
          },
        )
      }
      buf.write_string("<hr")
      write_common_attrs(buf, node, append_class_list(base, node))
      buf.write_char('>')
    }
    Popover => {
      buf.write_string("<div")
      write_common_attrs(
        buf,
        node,
        append_class_list(["uin-popover-wrap"], node),
      )
      buf.write_char('>')
      buf.write_string(
        "<button class=\"uin-button uin-popover-trigger\" type=\"button\" aria-haspopup=\"dialog\" aria-expanded=\"",
      )
      buf.write_string(if node.open { "true" } else { "false" })
      buf.write_char('"')
      if node.anchor_width > 0.0 {
        buf.write_string(" style=\"width:\{node.anchor_width}px\"")
      }
      buf.write_char('>')
      if !node.symbol.is_empty() {
        buf.write_string("<span class=\"uin-icon\" aria-hidden=\"true\">")
        write_html_escaped(buf, @UiHostCore.sf_symbol_to_glyph(node.symbol))
        buf.write_string("</span>")
      }
      if !node.title.is_empty() {
        buf.write_string("<span>")
        write_html_escaped(buf, node.title)
        buf.write_string("</span>")
      }
      buf.write_string(
        "</button><div class=\"uin-popover-panel\" role=\"dialog\"",
      )
      if !node.open {
        buf.write_string(" hidden")
      }
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</div></div>")
    }
    Label => {
      let tag = node.html_tag.unwrap_or("span")
      buf.write_string("<\{tag}")
      write_common_attrs(buf, node, append_class_list(["uin-label"], node))
      buf.write_char('>')
      if !node.text.is_empty() {
        write_html_escaped(buf, node.text)
      }
      if !node.children.is_empty() {
        self.render_children_html(node.children, buf)
      }
      buf.write_string("</\{tag}>")
    }
    Paragraph => {
      let tag = node.html_tag.unwrap_or("p")
      buf.write_string("<\{tag}")
      write_common_attrs(buf, node, append_class_list(["uin-paragraph"], node))
      buf.write_char('>')
      if !node.text.is_empty() {
        write_html_escaped(buf, node.text)
      }
      if !node.children.is_empty() {
        self.render_children_html(node.children, buf)
      }
      buf.write_string("</\{tag}>")
    }
    Heading(level) => {
      let lvl = if level < 1 { 1 } else if level > 6 { 6 } else { level }
      buf.write_string("<h\{lvl}")
      write_common_attrs(
        buf,
        node,
        append_class_list(["uin-heading", "uin-h\{lvl}"], node),
      )
      buf.write_char('>')
      if !node.text.is_empty() {
        write_html_escaped(buf, node.text)
      } else if !node.children.is_empty() {
        self.render_children_html(node.children, buf)
      }
      buf.write_string("</h\{lvl}>")
    }
    Icon => {
      buf.write_string("<span")
      if !node.attrs.contains("role") {
        node.set_attr("role", "img")
      }
      if !node.attrs.contains("aria-hidden") {
        node.set_attr("aria-hidden", "true")
      }
      if !node.symbol.is_empty() {
        if !node.attrs.contains("data-symbol") {
          node.set_attr("data-symbol", node.symbol)
        }
        if !node.attrs.contains("aria-label") {
          node.set_attr("aria-label", node.symbol)
        }
      }
      write_common_attrs(buf, node, append_class_list(["uin-icon"], node))
      buf.write_char('>')
      write_html_escaped(buf, @UiHostCore.sf_symbol_to_glyph(node.symbol))
      buf.write_string("</span>")
    }
    Image => {
      buf.write_string("<img")
      write_common_attrs(buf, node, append_class_list(["uin-image"], node))
      buf.write_char('>')
    }
    RefreshControl => {
      buf.write_string("<div")
      write_common_attrs(
        buf,
        node,
        append_class_list(["uin-refresh-control"], node),
      )
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</div>")
    }
    Button => {
      buf.write_string("<button")
      if !node.attrs.contains("type") {
        node.set_attr("type", "button")
      }
      write_common_attrs(buf, node, append_class_list(["uin-button"], node))
      buf.write_char('>')
      if !node.symbol.is_empty() {
        buf.write_string("<span class=\"uin-icon\" aria-hidden=\"true\">")
        write_html_escaped(buf, @UiHostCore.sf_symbol_to_glyph(node.symbol))
        buf.write_string("</span>")
      }
      if !node.title.is_empty() {
        buf.write_string("<span>")
        write_html_escaped(buf, node.title)
        buf.write_string("</span>")
      }
      buf.write_string("</button>")
    }
    RowButton => {
      buf.write_string("<button")
      if !node.attrs.contains("type") {
        node.set_attr("type", "button")
      }
      let base = if node.checked {
        ["uin-row-button", "uin-row-button-selected"]
      } else {
        ["uin-row-button"]
      }
      let role_forbids_selected = match node.attrs.get("role") {
        Some("switch" | "checkbox" | "radio") => true
        _ => false
      }
      if node.checked &&
        !role_forbids_selected &&
        !node.attrs.contains("aria-selected") {
        node.set_attr("aria-selected", "true")
      }
      write_common_attrs(buf, node, append_class_list(base, node))
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</button>")
    }
    Link => {
      buf.write_string("<a")
      write_common_attrs(buf, node, append_class_list(["uin-link"], node))
      buf.write_char('>')
      if node.children.is_empty() {
        let lbl = if !node.text.is_empty() { node.text } else { node.title }
        if !lbl.is_empty() {
          write_html_escaped(buf, lbl)
        }
      } else {
        self.render_children_html(node.children, buf)
      }
      buf.write_string("</a>")
    }
    Form => {
      buf.write_string("<form")
      write_common_attrs(buf, node, append_class_list(["uin-form"], node))
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</form>")
    }
    Landmark(lk) => {
      let tag = lk.tag()
      buf.write_string("<\{tag}")
      write_common_attrs(
        buf,
        node,
        append_class_list(
          ["uin-vstack", "uin-landmark", "uin-landmark-" + tag],
          node,
        ),
      )
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</\{tag}>")
    }
    Checkbox => {
      buf.write_string("<label")
      write_common_attrs(buf, node, append_class_list(["uin-checkbox"], node))
      buf.write_string("><input type=\"checkbox\"")
      if node.checked {
        buf.write_string(" checked aria-checked=\"true\"")
      }
      if node.disabled {
        buf.write_string(" disabled")
      }
      buf.write_string("><span>")
      write_html_escaped(buf, node.title)
      buf.write_string("</span></label>")
    }
    Switch => {
      buf.write_string("<label")
      write_common_attrs(buf, node, append_class_list(["uin-switch"], node))
      buf.write_string("><input type=\"checkbox\" role=\"switch\"")
      if node.checked {
        buf.write_string(" checked aria-checked=\"true\"")
      }
      if node.disabled {
        buf.write_string(" disabled")
      }
      buf.write_string("><span>")
      write_html_escaped(buf, node.title)
      buf.write_string("</span></label>")
    }
    Segmented => {
      if !node.attrs.contains("role") {
        node.set_attr("role", "radiogroup")
      }
      buf.write_string("<div")
      write_common_attrs(buf, node, append_class_list(["uin-segmented"], node))
      buf.write_char('>')
      for item in node.items {
        buf.write_string(
          "<button class=\"uin-segmented-item\" type=\"button\" role=\"radio\" data-value=\"",
        )
        write_html_escaped(buf, item.0)
        buf.write_string("\" aria-checked=\"")
        buf.write_string(if item.0 == node.selected { "true" } else { "false" })
        buf.write_string("\">")
        write_html_escaped(buf, item.1)
        buf.write_string("</button>")
      }
      buf.write_string("</div>")
    }
    MenuButton => {
      buf.write_string("<div")
      write_common_attrs(buf, node, append_class_list(["uin-menu-wrap"], node))
      buf.write_string(
        "><button class=\"uin-button uin-menu-trigger\" type=\"button\" aria-haspopup=\"menu\" aria-expanded=\"false\">",
      )
      if !node.title.is_empty() {
        buf.write_string("<span>")
        write_html_escaped(buf, node.title)
        buf.write_string("</span>")
      }
      buf.write_string(
        "</button><div class=\"uin-menu-popup\" role=\"menu\" hidden>",
      )
      for item in node.items {
        buf.write_string(
          "<button class=\"uin-menu-item\" type=\"button\" role=\"menuitem\" data-value=\"",
        )
        write_html_escaped(buf, item.0)
        buf.write_string("\">")
        write_html_escaped(buf, item.1)
        buf.write_string("</button>")
      }
      buf.write_string("</div></div>")
    }
    SearchField => {
      buf.write_string("<input")
      if !node.attrs.contains("type") {
        node.set_attr("type", if node.secure { "password" } else { "search" })
      }
      if !node.attrs.contains("role") {
        node.set_attr("role", "searchbox")
      }
      if !node.placeholder.is_empty() {
        node.set_attr("placeholder", node.placeholder)
      }
      if !node.value.is_empty() {
        node.set_attr("value", node.value)
      }
      write_common_attrs(
        buf,
        node,
        append_class_list(["uin-input", "uin-search-field"], node),
      )
      buf.write_char('>')
    }
    TextField =>
      if node.multiline {
        buf.write_string("<textarea")
        if !node.attrs.contains("role") {
          node.set_attr("role", "textbox")
        }
        if !node.attrs.contains("aria-multiline") {
          node.set_attr("aria-multiline", "true")
        }
        if !node.placeholder.is_empty() {
          node.set_attr("placeholder", node.placeholder)
        }
        write_common_attrs(
          buf,
          node,
          append_class_list(["uin-input", "uin-text-area"], node),
        )
        buf.write_char('>')
        write_html_escaped(buf, node.value)
        buf.write_string("</textarea>")
      } else {
        buf.write_string("<input")
        if !node.attrs.contains("type") {
          node.set_attr("type", if node.secure { "password" } else { "text" })
        }
        if !node.attrs.contains("role") {
          node.set_attr("role", "textbox")
        }
        if !node.placeholder.is_empty() {
          node.set_attr("placeholder", node.placeholder)
        }
        if !node.value.is_empty() {
          node.set_attr("value", node.value)
        }
        write_common_attrs(
          buf,
          node,
          append_class_list(["uin-input", "uin-text-field"], node),
        )
        buf.write_char('>')
      }
    Slider => {
      buf.write_string("<input")
      node.set_attr("type", "range")
      node.set_attr("min", node.min_val.to_string())
      node.set_attr("max", node.max_val.to_string())
      node.set_attr(
        "step",
        if node.step_val > 0.0 {
          node.step_val.to_string()
        } else {
          "any"
        },
      )
      node.set_attr("value", node.num_val.to_string())
      write_common_attrs(buf, node, append_class_list(["uin-slider"], node))
      buf.write_char('>')
    }
    Progress => {
      buf.write_string("<progress")
      let range = node.max_val - node.min_val
      node.set_attr("max", (if range > 0.0 { range } else { 1.0 }).to_string())
      if !node.indeterminate {
        node.set_attr(
          "value",
          (node.num_val - node.min_val).max(0.0).to_string(),
        )
      }
      write_common_attrs(buf, node, append_class_list(["uin-progress"], node))
      buf.write_string("></progress>")
    }
    Custom("canvas") => {
      buf.write_string("<canvas")
      write_common_attrs(buf, node, append_class_list(["uin-custom"], node))
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</canvas>")
    }
    Custom("text_area") => {
      buf.write_string("<textarea")
      if !node.attrs.contains("role") {
        node.set_attr("role", "textbox")
      }
      if !node.attrs.contains("aria-multiline") {
        node.set_attr("aria-multiline", "true")
      }
      if !node.placeholder.is_empty() {
        node.set_attr("placeholder", node.placeholder)
      }
      write_common_attrs(
        buf,
        node,
        append_class_list(["uin-input", "uin-text-area"], node),
      )
      buf.write_char('>')
      write_html_escaped(buf, node.value)
      buf.write_string("</textarea>")
    }
    Custom(_) => {
      let tag = node.html_tag.unwrap_or("div")
      buf.write_string("<\{tag}")
      write_common_attrs(buf, node, append_class_list(["uin-custom"], node))
      buf.write_char('>')
      self.render_children_html(node.children, buf)
      buf.write_string("</\{tag}>")
    }
  }
}

///|
/// Serialize the SSR tree to an HTML5 fragment (children of root by default,
/// or wrapped in `<div class="uin-root">` when `include_root=true`).
pub fn SsrSurface::to_html(
  self : SsrSurface,
  include_root~ : Bool = false,
) -> String {
  guard self.nodes.get(0) is Some(root) else { return "" }
  let buf = StringBuilder()
  if include_root {
    let base = if self.dark_val { ["uin-root", "dark"] } else { ["uin-root"] }
    buf.write_string("<div")
    if self.dark_val {
      root.set_attr("data-uin-theme", "dark")
      root.set_attr("data-theme", "dark")
    }
    write_common_attrs(buf, root, append_class_list(base, root))
    buf.write_char('>')
    self.render_children_html(root.children, buf)
    buf.write_string("</div>")
  } else {
    self.render_children_html(root.children, buf)
  }
  buf.to_string()
}

///|
/// Accumulate all discovered utility classes on `self` into a shared `@Tailwind.TailwindSheet`.
pub fn SsrSurface::collect_classes_into(
  self : SsrSurface,
  sheet : @Tailwind.TailwindSheet,
) -> Unit {
  fn visit(id : Int32) -> Unit {
    guard self.nodes.get(id) is Some(node) else { return }
    if !node.class_raw.is_empty() {
      sheet.add_classes(node.class_raw)
    }
    for cid in node.children {
      visit(cid)
    }
  }
  visit(0)
}

///|
/// Compile all Tailwind v4 utility classes discovered across mounted nodes into
/// static CSS via `@Tailwind.TailwindSheet::to_css`, prepending `ssr_base_theme_css()`
/// when `include_base_css=true`.
pub fn SsrSurface::collect_css(
  self : SsrSurface,
  include_base_css~ : Bool = true,
  include_theme_vars~ : Bool = true,
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
  design? : @TailwindTokens.DesignSystemSpec,
) -> String {
  let eff_design = match design {
    Some(_) => design
    None => self.design_val
  }
  let sheet = @Tailwind.TailwindSheet::new(design?=eff_design)
  self.collect_classes_into(sheet)
  let tw_css = sheet.to_css(include_theme_vars~)
  if include_base_css {
    ssr_base_theme_css(viewport_mode~) + "\n" + tw_css
  } else {
    tw_css
  }
}
