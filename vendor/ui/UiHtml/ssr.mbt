/// - **Overlay**: raii-async — Pure-MoonBit streaming HTML5 SSR serializer, Head renderer, and safe JSON state/`"~query"` dehydration (`native + js`).

///|
/// Default DOM id of the inline `<script type="application/json">` hydration payload.
pub const HYDRATION_SCRIPT_ID : String = "__mbt_ui_state__"

///|
/// Append `raw` to `buf` with `&`, `<`, `>` (and `"` when `quote`) escaped.
/// Unescaped runs are copied as raw UTF-16 code-unit ranges (lone surrogates
/// included, exactly as the per-`Char` copy wrote them); the escaped characters
/// are ASCII, so cutting at them never splits a surrogate pair.
fn write_html_escaped(buf : StringBuilder, raw : String, quote : Bool) -> Unit {
  let n = raw.length()
  let mut start = 0
  for i in 0..<n {
    let rep = match raw.unsafe_get(i).to_int() {
      38 => "&amp;"
      60 => "&lt;"
      62 => "&gt;"
      34 if quote => "&quot;"
      _ => continue
    }
    if i > start {
      buf.write_substring(raw, start, i - start)
    }
    buf.write_string(rep)
    start = i + 1
  }
  if start == 0 {
    buf.write_string(raw)
  } else if start < n {
    buf.write_substring(raw, start, n - start)
  }
}

///|
/// First index of a character `write_html_escaped` rewrites, or `-1`.
fn html_escape_index(raw : String, quote : Bool) -> Int32 {
  for i in 0..<raw.length() {
    match raw.unsafe_get(i).to_int() {
      38 | 60 | 62 => return i
      34 if quote => return i
      _ => ()
    }
  }
  -1
}

///|
/// Escape text content for safe HTML5 interpolation.
pub fn escape_html_text(raw : String) -> String {
  if html_escape_index(raw, false) < 0 {
    return raw
  }
  let buf = StringBuilder()
  write_html_escaped(buf, raw, false)
  buf.to_string()
}

///|
/// Escape an HTML5 double-quoted attribute value.
pub fn escape_html_attr(raw : String) -> String {
  if html_escape_index(raw, true) < 0 {
    return raw
  }
  let buf = StringBuilder()
  write_html_escaped(buf, raw, true)
  buf.to_string()
}

///|
/// Escape serialized JSON for safe embedding inside `<script type="application/json">`.
pub fn escape_script_json(raw : String) -> String {
  let buf = StringBuilder()
  for ch in raw {
    match ch {
      '<' => buf.write_string("\\u003c")
      '>' => buf.write_string("\\u003e")
      '&' => buf.write_string("\\u0026")
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn is_void_tag(tag : String) -> Bool {
  match tag {
    "area"
    | "base"
    | "br"
    | "col"
    | "embed"
    | "hr"
    | "img"
    | "input"
    | "link"
    | "meta"
    | "param"
    | "source"
    | "track"
    | "wbr" => true
    _ => false
  }
}

///|
fn canonical_svg_attr(name : String) -> String {
  match name {
    "viewbox" => "viewBox"
    "preserveaspectratio" => "preserveAspectRatio"
    "gradientunits" => "gradientUnits"
    "gradienttransform" => "gradientTransform"
    "patternunits" => "patternUnits"
    "patterntransform" => "patternTransform"
    "patterncontentunits" => "patternContentUnits"
    "clippathunits" => "clipPathUnits"
    "maskunits" => "maskUnits"
    "maskcontentunits" => "maskContentUnits"
    "filterunits" => "filterUnits"
    "primitiveunits" => "primitiveUnits"
    "spreadmethod" => "spreadMethod"
    "stddeviation" => "stdDeviation"
    "basefrequency" => "baseFrequency"
    "numoctaves" => "numOctaves"
    "tablevalues" => "tableValues"
    "pathlength" => "pathLength"
    "markerwidth" => "markerWidth"
    "markerheight" => "markerHeight"
    "markerunits" => "markerUnits"
    "refx" => "refX"
    "refy" => "refY"
    "surfacescale" => "surfaceScale"
    "specularconstant" => "specularConstant"
    "specularexponent" => "specularExponent"
    "diffuseconstant" => "diffuseConstant"
    "kernelmatrix" => "kernelMatrix"
    "kernelunitlength" => "kernelUnitLength"
    "targetx" => "targetX"
    "targety" => "targetY"
    "edgemode" => "edgeMode"
    "calcmode" => "calcMode"
    "keytimes" => "keyTimes"
    "keysplines" => "keySplines"
    "keypoints" => "keyPoints"
    "repeatcount" => "repeatCount"
    "repeatdur" => "repeatDur"
    "attributename" => "attributeName"
    "attributetype" => "attributeType"
    "stitchtiles" => "stitchTiles"
    "startoffset" => "startOffset"
    "textlength" => "textLength"
    "lengthadjust" => "lengthAdjust"
    "xchannelselector" => "xChannelSelector"
    "ychannelselector" => "yChannelSelector"
    "zoomandpan" => "zoomAndPan"
    "allowreorder" => "allowReorder"
    _ => name
  }
}

///|
fn sanitize_html_comment(raw : String) -> String {
  let mut s = raw
  while s.contains("--") {
    s = s.replace_all(old="--", new="- -")
  }
  while s.has_prefix(">") || s.has_prefix("->") || s.has_prefix("-!>") {
    s = " " + s
  }
  if s.has_suffix("-") {
    s = s + " "
  }
  s
}

///|
fn is_safe_html_tag_or_attr(raw : String) -> Bool {
  if raw.is_empty() {
    return false
  }
  let mut first = true
  for ch in raw {
    let is_alpha = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
    let is_digit = ch >= '0' && ch <= '9'
    let is_other = ch == '-' || ch == '_' || ch == ':'
    if first {
      if !is_alpha {
        return false
      }
      first = false
    } else if !is_alpha && !is_digit && !is_other {
      return false
    }
  }
  true
}

///|
fn is_blocked_ssr_attr(name_lower : String, val : String) -> Bool {
  if name_lower == "srcdoc" || name_lower.has_prefix("on") {
    return true
  }
  let is_url = name_lower == "href" ||
    name_lower == "src" ||
    name_lower == "action" ||
    name_lower == "formaction" ||
    name_lower == "xlink:href" ||
    name_lower == "poster" ||
    name_lower == "data"
  is_url && @Ui.is_dangerous_url(val)
}

///|
fn write_rendered_node(
  node : @Ui.RenderedNode,
  buf : StringBuilder,
  in_svg : Bool,
  last_was_text : Ref[Bool],
) -> Unit {
  match node {
    REmpty => ()
    RText(s) => {
      if s == "" {
        return
      }
      if last_was_text.val {
        buf.write_string("<!--$-->")
      }
      write_html_escaped(buf, s, false)
      last_was_text.val = true
    }
    RDynText(compute) => {
      let s = compute()
      if last_was_text.val {
        buf.write_string("<!--$-->")
      }
      write_html_escaped(buf, s, false)
      last_was_text.val = true
    }
    RFragment(items) =>
      for c in items {
        write_rendered_node(c, buf, in_svg, last_was_text)
      }
    RElement(tag~, attrs~, dyn_attrs~, props~, children~, ..) => {
      last_was_text.val = false
      if tag == "!--" {
        let mut comment_text = ""
        for pair in attrs {
          if pair.0 == "data" {
            comment_text = pair.1
            break
          }
        }
        buf.write_string("<!--")
        buf.write_string(sanitize_html_comment(comment_text))
        buf.write_string("-->")
        return
      }
      if !is_safe_html_tag_or_attr(tag) {
        return
      }
      let tag_lower = tag.to_lower()
      let next_svg = in_svg || tag_lower == "svg"
      let child_svg = if next_svg &&
        (
          tag_lower == "foreignobject" ||
          tag_lower == "desc" ||
          tag_lower == "title"
        ) {
        false
      } else {
        next_svg
      }
      buf.write_char('<')
      buf.write_string(tag)
      let mut has_value_attr = false
      for pair in attrs {
        if !is_safe_html_tag_or_attr(pair.0) {
          continue
        }
        let aname = if next_svg { canonical_svg_attr(pair.0) } else { pair.0 }
        let aval = pair.1
        let alower = aname.to_lower()
        if is_blocked_ssr_attr(alower, aval) {
          continue
        }
        if alower == "value" {
          has_value_attr = true
        }
        buf.write_char(' ')
        buf.write_string(aname)
        if aval != "" {
          buf.write_string("=\"")
          write_html_escaped(buf, aval, true)
          buf.write_char('"')
        }
      }
      for pair in dyn_attrs {
        if !is_safe_html_tag_or_attr(pair.0) {
          continue
        }
        let aname = if next_svg { canonical_svg_attr(pair.0) } else { pair.0 }
        let val = (pair.1)()
        let alower = aname.to_lower()
        if is_blocked_ssr_attr(alower, val) {
          continue
        }
        if alower == "value" {
          has_value_attr = true
        }
        buf.write_char(' ')
        buf.write_string(aname)
        if val != "" {
          buf.write_string("=\"")
          write_html_escaped(buf, val, true)
          buf.write_char('"')
        }
      }
      // Reflect controlled `value` / `checked` / `selected` / `open` props into SSR markup.
      // `<textarea>` writes `value` inside its element body instead of an attribute (`#11546`).
      let mut textarea_val : String? = None
      let mut raw_html_val : String? = None
      for pair in props {
        match pair {
          ("__mbt_raw_html", Str(raw)) => raw_html_val = Some(raw)
          ("__mbt_mount_id", _) => ()
          ("value", Str(v)) =>
            if tag_lower == "textarea" {
              textarea_val = Some(v)
            } else if tag_lower != "select" && !has_value_attr {
              buf.write_string(" value=\"")
              write_html_escaped(buf, v, true)
              buf.write_char('"')
            }
          ("checked", Bool(true)) => buf.write_string(" checked")
          ("selected", Bool(true)) => buf.write_string(" selected")
          ("open", Bool(true)) => buf.write_string(" open")
          _ => ()
        }
      }
      buf.write_char('>')
      if !is_void_tag(tag_lower) {
        match raw_html_val {
          Some(raw) => buf.write_string(raw)
          None =>
            if tag_lower == "textarea" && children.is_empty() {
              match textarea_val {
                Some(v) => {
                  if v.has_prefix("\n") {
                    buf.write_char('\n')
                  }
                  write_html_escaped(buf, v, false)
                }
                None => ()
              }
            } else {
              let child_last_text = Ref(false)
              for c in children {
                write_rendered_node(c, buf, child_svg, child_last_text)
              }
            }
        }
        buf.write_string("</")
        buf.write_string(tag)
        buf.write_char('>')
      }
    }
  }
}

///|
/// Serialize a `@Ui.RenderedNode` tree into an escaped HTML5 string.
pub fn render_node_to_html(node : @Ui.RenderedNode) -> String {
  let buf = StringBuilder()
  write_rendered_node(node, buf, false, Ref(false))
  buf.to_string()
}

///|
fn write_opt_attr(buf : StringBuilder, name : String, val : String?) -> Unit {
  match val {
    Some(v) => {
      buf.write_char(' ')
      buf.write_string(name)
      buf.write_string("=\"")
      write_html_escaped(buf, v, true)
      buf.write_char('"')
    }
    None => ()
  }
}

///|
fn write_head_marker_attr(buf : StringBuilder, key : String?) -> Unit {
  buf.write_string(" data-mbt-head")
  match key {
    Some(k) if !k.is_empty() => {
      buf.write_string("=\"")
      write_html_escaped(buf, k, true)
      buf.write_char('"')
    }
    _ => ()
  }
}

///|
/// Render a folded `@Ui.ResolvedHead` into escaped `<title>`, `<meta>`, `<link>`, `<style>`, and JSON-LD tags.
pub fn render_resolved_head(resolved : @Ui.ResolvedHead) -> String {
  let buf = StringBuilder()
  match resolved.title {
    Some(t) => {
      buf.write_string("<title>")
      write_html_escaped(buf, t, false)
      buf.write_string("</title>")
    }
    None => ()
  }
  for m in resolved.meta {
    buf.write_string("<meta")
    write_head_marker_attr(buf, m.key)
    write_opt_attr(buf, "name", m.name)
    write_opt_attr(buf, "property", m.property)
    buf.write_string(" content=\"")
    write_html_escaped(buf, m.content, true)
    buf.write_string("\">")
  }
  for l in resolved.links {
    if @Ui.is_dangerous_url(l.href) {
      continue
    }
    buf.write_string("<link")
    write_head_marker_attr(buf, l.key)
    buf.write_string(" rel=\"")
    write_html_escaped(buf, l.rel, true)
    buf.write_string("\" href=\"")
    write_html_escaped(buf, l.href, true)
    buf.write_char('"')
    write_opt_attr(buf, "as", l.as_)
    write_opt_attr(buf, "type", l.type_)
    write_opt_attr(buf, "media", l.media)
    write_opt_attr(buf, "crossorigin", l.crossorigin)
    write_opt_attr(buf, "sizes", l.sizes)
    write_opt_attr(buf, "hreflang", l.hreflang)
    buf.write_char('>')
  }
  for s in resolved.styles {
    buf.write_string("<style")
    write_head_marker_attr(buf, s.key)
    buf.write_char('>')
    buf.write_string(@Ui.sanitize_head_style(s.css))
    buf.write_string("</style>")
  }
  for j in resolved.json_ld {
    buf.write_string("<script type=\"application/ld+json\"")
    write_head_marker_attr(buf, j.key)
    buf.write_char('>')
    buf.write_string(escape_script_json(j.json))
    buf.write_string("</script>")
  }
  buf.to_string()
}

///|
/// Render `<html>` attributes (`lang`, `dir`, `class`, `data-*`) from `ResolvedHead` as an escaped attribute string.
pub fn render_html_attrs(resolved : @Ui.ResolvedHead) -> String {
  let parts : Array[String] = []
  match resolved.html_lang {
    Some(l) => parts.push("lang=\"" + escape_html_attr(l) + "\"")
    None => ()
  }
  match resolved.html_dir {
    Some(d) => parts.push("dir=\"" + escape_html_attr(d) + "\"")
    None => ()
  }
  if !resolved.html_class.is_empty() {
    parts.push(
      "class=\"" + escape_html_attr(resolved.html_class.join(" ")) + "\"",
    )
  }
  let keys : Array[String] = []
  for k, _ in resolved.html_data {
    if @Ui.is_safe_data_attr_name(k) {
      keys.push(k)
    }
  }
  keys.sort()
  for k in keys {
    match resolved.html_data.get(k) {
      Some(v) =>
        if v == "" {
          parts.push(k)
        } else {
          parts.push(k + "=\"" + escape_html_attr(v) + "\"")
        }
      None => ()
    }
  }
  parts.join(" ")
}

///|
/// Render `<body>` attributes (`class`, `data-*`) from `ResolvedHead` as an escaped attribute string.
pub fn render_body_attrs(resolved : @Ui.ResolvedHead) -> String {
  let parts : Array[String] = []
  if !resolved.body_class.is_empty() {
    parts.push(
      "class=\"" + escape_html_attr(resolved.body_class.join(" ")) + "\"",
    )
  }
  let keys : Array[String] = []
  for k, _ in resolved.body_data {
    if @Ui.is_safe_data_attr_name(k) {
      keys.push(k)
    }
  }
  keys.sort()
  for k in keys {
    match resolved.body_data.get(k) {
      Some(v) =>
        if v == "" {
          parts.push(k)
        } else {
          parts.push(k + "=\"" + escape_html_attr(v) + "\"")
        }
      None => ()
    }
  }
  parts.join(" ")
}

///|
/// Render `@Ui.HeadEntry` items to HTML `<title>` / `<meta>` / `<link>` / `<style>` / JSON-LD tags.
pub fn render_head_entries(entries : ArrayView[@Ui.HeadEntry]) -> String {
  let resolved = @Ui.merge_head_tree({
    path: "",
    entries: entries.to_owned(),
    children: [],
  })
  render_resolved_head(resolved)
}

///|
/// A failed component instance recorded during server-side rendering (`Renderer.ServerFailure`).
#derive(Eq, Debug)
pub(all) struct SsrFailure {
  path : String
  phase : String
  message : String
}

///|
/// Output of `render_to_html` / `render_to_html_sync` containing HTML, `<head>`, `<html>`/`<body>` attributes,
/// settled `Model`, failed component instances, and dehydrated JSON state (`models` + `"~query"`).
pub struct SsrResult[Model] {
  priv html_str : String
  priv head_str : String
  priv html_attrs_str : String
  priv body_attrs_str : String
  priv resolved_head_val : @Ui.ResolvedHead
  priv model_val : Model
  priv state_json : Json
  priv failure_list : Array[SsrFailure]
  priv timed_out_val : Bool
}

///|
/// Return the failed component instances recorded during SSR (`Rendered.failures`).
pub fn[Model] SsrResult::failures(self : SsrResult[Model]) -> Array[SsrFailure] {
  self.failure_list.copy()
}

///|
/// Return `true` when async SSR exceeded `budget_ms` before all tasks settled.
pub fn[Model] SsrResult::timed_out(self : SsrResult[Model]) -> Bool {
  self.timed_out_val
}

///|
/// Return `true` when SSR recorded one or more component failures.
pub fn[Model] SsrResult::has_failures(self : SsrResult[Model]) -> Bool {
  !self.failure_list.is_empty()
}

///|
/// Return the rendered body HTML markup.
pub fn[Model] SsrResult::html(self : SsrResult[Model]) -> String {
  self.html_str
}

///|
/// Return the rendered `<head>` markup.
pub fn[Model] SsrResult::head_html(self : SsrResult[Model]) -> String {
  self.head_str
}

///|
/// Return the escaped `<html>` attribute string (`lang`, `dir`, `class`, `data-*`).
pub fn[Model] SsrResult::html_attrs(self : SsrResult[Model]) -> String {
  self.html_attrs_str
}

///|
/// Return the escaped `<body>` attribute string (`class`, `data-*`).
pub fn[Model] SsrResult::body_attrs(self : SsrResult[Model]) -> String {
  self.body_attrs_str
}

///|
/// Return the folded `ResolvedHead` computed from the active component tree and top-level overrides.
pub fn[Model] SsrResult::resolved_head(
  self : SsrResult[Model],
) -> @Ui.ResolvedHead {
  self.resolved_head_val
}

///|
/// Return the settled root `Model`.
pub fn[Model] SsrResult::model(self : SsrResult[Model]) -> Model {
  self.model_val
}

///|
/// Return the dehydrated JSON state string (including `models` and `"~query"`).
pub fn[Model] SsrResult::serialize_state(self : SsrResult[Model]) -> String {
  self.state_json.stringify()
}

///|
/// Return the `<script type="application/json" id="__mbt_ui_state__">` hydration tag.
pub fn[Model] SsrResult::hydration_script_tag(
  self : SsrResult[Model],
  script_id~ : String = HYDRATION_SCRIPT_ID,
) -> String {
  "<script type=\"application/json\" id=\"" +
  escape_html_attr(script_id) +
  "\">" +
  escape_script_json(self.serialize_state()) +
  "</script>"
}

///|
/// Render a full HTML5 document wrapping the app root container, `<html ...>` / `<body ...>` attributes, `<head>`, and hydration script.
pub fn[Model] SsrResult::document_html(
  self : SsrResult[Model],
  root_id~ : String = "app",
  client_script_src? : String,
) -> String {
  let script_tag = match client_script_src {
    Some(src) =>
      "<script type=\"module\" src=\"" + escape_html_attr(src) + "\"></script>"
    None => ""
  }
  let html_open = if self.html_attrs_str == "" {
    "<html>"
  } else {
    "<html " + self.html_attrs_str + ">"
  }
  let body_open = if self.body_attrs_str == "" {
    "<body>"
  } else {
    "<body " + self.body_attrs_str + ">"
  }
  "<!doctype html>" +
  html_open +
  "<head><meta charset=\"utf-8\">" +
  self.head_str +
  "</head>" +
  body_open +
  "<div id=\"" +
  escape_html_attr(root_id) +
  "\">" +
  self.html_str +
  "</div>" +
  self.hydration_script_tag() +
  script_tag +
  "</body></html>"
}

///|
/// Parse a serialized SSR hydration JSON string back into `Json`.
pub fn parse_hydration_state(raw : String) -> Json raise @json.ParseError {
  @json.parse(raw)
}

///|
/// Decode root `"~props"` serialized by `render_to_html(..., include_props=true)`.
pub fn[Props] decode_hydration_props(
  state : Json,
  codec : @Ui.Codec[Props],
) -> Props? {
  match state {
    Object(obj) =>
      match obj.get("~props") {
        Some(pj) => Some(codec.decode(pj)) catch { _ => None }
        None => None
      }
    _ => None
  }
}

///|
/// Render a `UiComp[Props, Model, Msg, NoEnv]` on the server (`native` or `js`),
/// settling active async `CompQuery`s up to `budget_ms` and dehydrating `Model` + `"~query"`.
pub async fn[Props, Model, Msg] render_to_html(
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  head~ : ArrayView[@Ui.HeadEntry] = [],
  url~ : String = "/",
  budget_ms~ : Int32 = 500,
  is_static~ : Bool = false,
  key? : String,
  include_props~ : Bool = false,
  props_codec? : @Ui.Codec[Props],
) -> SsrResult[Model] {
  let rt = @Ui.RuntimeContext::new(
    initial_url=url,
    is_server=true,
    root_key?=key,
  )
  let tree = @Ui.MountedTree::mount(comp, props, rt)
  let settled = tree.settle_with_budget(budget_ms~)
  if !settled {
    rt.record_ssr_failure(
      "/",
      "ssr_timeout",
      "SSR settle_with_budget timed out after \{budget_ms}ms",
    )
  }
  let final_rendered = tree.render()
  let resolved = @Ui.merge_head_overrides(tree.resolved_head(), head)
  let props_json : Json? = if include_props {
    match props_codec {
      Some(c) => Some(c.encode(props))
      None => comp.encode_props(props)
    }
  } else {
    None
  }
  let failure_list = rt
    .ssr_failures()
    .map(fn(f) { { path: f.0, phase: f.1, message: f.2, } })
  let res : SsrResult[Model] = {
    html_str: render_node_to_html(final_rendered),
    head_str: render_resolved_head(resolved),
    html_attrs_str: render_html_attrs(resolved),
    body_attrs_str: render_body_attrs(resolved),
    resolved_head_val: resolved,
    model_val: tree.model(),
    state_json: tree.export_state_json_with_options(is_static~, props_json?),
    failure_list,
    timed_out_val: !settled,
  }
  tree.dispose()
  res
}

///|
/// Synchronously render a `UiComp` with synchronous queries/init (zero async overhead).
pub fn[Props, Model, Msg] render_to_html_sync(
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  head~ : ArrayView[@Ui.HeadEntry] = [],
  url~ : String = "/",
  is_static~ : Bool = false,
  key? : String,
  include_props~ : Bool = false,
  props_codec? : @Ui.Codec[Props],
) -> SsrResult[Model] {
  let rt = @Ui.RuntimeContext::new(
    initial_url=url,
    is_server=true,
    root_key?=key,
  )
  let tree = @Ui.MountedTree::mount(comp, props, rt)
  let rendered = tree.render()
  let resolved = @Ui.merge_head_overrides(tree.resolved_head(), head)
  let props_json : Json? = if include_props {
    match props_codec {
      Some(c) => Some(c.encode(props))
      None => comp.encode_props(props)
    }
  } else {
    None
  }
  let failure_list = rt
    .ssr_failures()
    .map(fn(f) { { path: f.0, phase: f.1, message: f.2, } })
  let res : SsrResult[Model] = {
    html_str: render_node_to_html(rendered),
    head_str: render_resolved_head(resolved),
    html_attrs_str: render_html_attrs(resolved),
    body_attrs_str: render_body_attrs(resolved),
    resolved_head_val: resolved,
    model_val: tree.model(),
    state_json: tree.export_state_json_with_options(is_static~, props_json?),
    failure_list,
    timed_out_val: false,
  }
  tree.dispose()
  res
}
