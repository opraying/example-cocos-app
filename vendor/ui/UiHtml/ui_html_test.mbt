///|
#derive(Eq, Debug, ToJson, @json.FromJson)
struct CounterModel {
  count : Int32
  label : String
}

///|
test "UiHtml SSR escapes HTML, renders void elements, and dehydrates model" {
  let comp : @Ui.UiComp[String, CounterModel, Unit, @Ui.NoEnv] = @UiHtml.component(
    "Counter",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) { ctx.set({ count: 3, label: ctx.props(), }) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    view=fn(h, m) {
      @UiHtml.div(h)
      .class_name(@UiHtml.join_class_names(["card", " ", "active"]))
      .children([
        @UiHtml.h1(h).text_child(m.label),
        @UiHtml.input(h)
        .attr("name", "q")
        .prop_str("value", "<script>")
        .to_node(),
        @UiHtml.button(h).bool_attr("disabled", true).text_child("\{m.count}"),
      ])
    },
  )
  let ssr = @UiHtml.render_to_html_sync(comp, "A & <B>", head=[
    @Ui.head_title("Hello <World>"),
  ])
  assert_true(ssr.html().contains("A &amp; &lt;B&gt;"))
  assert_true(ssr.html().contains("class=\"card active\""))
  assert_true(ssr.html().contains("value=\"&lt;script&gt;\""))
  assert_true(ssr.html().contains("disabled"))
  assert_true(ssr.head_html().contains("<title>Hello &lt;World&gt;</title>"))
  assert_true(ssr.serialize_state().contains("\"count\":3"))
  assert_false(ssr.hydration_script_tag().contains("<script>\""))
}

///|
test "parse_rect_wire parses DOMRect wire strings and rejects malformed values" {
  assert_eq(
    @UiHtml.parse_rect_wire("10.5,20,300,40.25"),
    Some({ x: 10.5, y: 20.0, width: 300.0, height: 40.25, }),
  )
  assert_eq(@UiHtml.parse_rect_wire("none"), None)
  assert_eq(@UiHtml.parse_rect_wire(""), None)
  assert_eq(@UiHtml.parse_rect_wire("1,2,3"), None)
}

///|
test "markdown_is_allowed_url blocks XSS schemes and markdown_to_view renders safely" {
  assert_true(@UiHtml.markdown_is_allowed_url("https://example.com/docs"))
  assert_true(@UiHtml.markdown_is_allowed_url("mailto:hi@example.com"))
  assert_true(@UiHtml.markdown_is_allowed_url("/tasks/1"))
  assert_true(@UiHtml.markdown_is_allowed_url("#section"))
  assert_false(@UiHtml.markdown_is_allowed_url("javascript:alert(1)"))
  assert_false(@UiHtml.markdown_is_allowed_url("  JaVaScRiPt:alert(1)"))
  assert_false(@UiHtml.markdown_is_allowed_url("data:text/html,<script>"))
  assert_false(@UiHtml.markdown_is_allowed_url("vbscript:msgbox(1)"))
  let md =
    #|# Title
    #|
    #|Hello **bold**, *italic*, `code`, [safe](https://example.com), [bad](javascript:alert(1)).
    #|
    #|- one
    #|- two
    #|
    #|```mbt
    #|let x = "<tag>"
    #|```
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "MdDoc",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_h, _) { @UiHtml.markdown_to_view(md, class_name="prose") },
  )
  let ssr = @UiHtml.render_to_html_sync(comp, ())
  let html = ssr.html()
  assert_true(html.contains("<div class=\"prose\">"))
  assert_true(html.contains("<h1>Title</h1>"))
  assert_true(html.contains("<strong>bold</strong>"))
  assert_true(html.contains("<em>italic</em>"))
  assert_true(html.contains("<code>code</code>"))
  assert_true(html.contains("<a href=\"https://example.com\">safe</a>"))
  assert_false(html.contains("javascript:"))
  assert_true(html.contains("<span>bad</span>"))
  assert_true(html.contains("<ul><li>one</li><li>two</li></ul>"))
  assert_true(
    html.contains("<code class=\"language-mbt\">let x = \"&lt;tag&gt;\"</code>"),
  )
}

///|
test "UiHtml table and SVG builders render expected tags" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "TableSvg",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      @UiHtml.div(h).children([
        @UiHtml.table(h).children([
          @UiHtml.thead(h).children([
            @UiHtml.tr(h).children([@UiHtml.th(h).text_child("Name")]),
          ]),
          @UiHtml.tbody(h).children([
            @UiHtml.tr(h).children([@UiHtml.td(h).text_child("Moon")]),
          ]),
        ]),
        @UiHtml.svg(h)
        .attr("viewBox", "0 0 10 10")
        .children([@UiHtml.path(h).attr("d", "M0 0 L10 10").to_node()]),
      ])
    },
  )
  let html = @UiHtml.render_to_html_sync(comp, ()).html()
  assert_true(
    html.contains(
      "<table><thead><tr><th>Name</th></tr></thead><tbody><tr><td>Moon</td></tr></tbody></table>",
    ),
  )
  assert_true(
    html.contains(
      "<svg viewBox=\"0 0 10 10\"><path d=\"M0 0 L10 10\"></path></svg>",
    ),
  )
}

///|
test "UiHtml #11284 parse_markdown_lenient supports task lists, diagnostics, #11428 nesting limit, and #11430 linear parsing" {
  let md =
    #|- [ ] buy milk
    #|- [x] ship release
    #|
    #|Bad link: [click](javascript:alert(1))
  let parsed = @UiHtml.parse_markdown_lenient(md)
  assert_eq(parsed.problems.length(), 1)
  assert_eq(parsed.problems[0].line, 4)
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "TaskMd",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_h, _) { @UiHtml.markdown_document_to_view(parsed.document) },
  )
  let html = @UiHtml.render_to_html_sync(comp, ()).html()
  assert_true(html.contains("<input type=\"checkbox\" disabled"))
  assert_true(html.contains("buy milk"))
  assert_true(html.contains("ship release"))
  assert_false(html.contains("javascript:"))

  // #11428: Deeply nested blockquotes (> 100 levels) do not stack overflow and record a problem!
  let deep = StringBuilder()
  for _ in 0..<250 {
    deep.write_string("> ")
  }
  deep.write_string("deep")
  let deep_parsed = @UiHtml.parse_markdown_lenient(deep.to_string())
  assert_true(deep_parsed.problems.length() >= 1)
  assert_eq(deep_parsed.problems[0].line, 1)

  // #11430: Pathological long unclosed constructs parse linearly without hanging!
  let open_brackets = StringBuilder()
  for _ in 0..<20_000 {
    open_brackets.write_char('[')
  }
  open_brackets.write_string("[a](https://example.com)")
  let p_brackets = @UiHtml.parse_markdown_lenient(open_brackets.to_string())
  assert_eq(p_brackets.document.blocks.length(), 1)

  let unclosed_links = StringBuilder()
  for _ in 0..<5_000 {
    unclosed_links.write_string("[a](b")
  }
  let p_unclosed = @UiHtml.parse_markdown_lenient(unclosed_links.to_string())
  assert_eq(p_unclosed.document.blocks.length(), 1)

  // Link destination with >32 nested parens remains plain text (#11430)
  let deep_parens = StringBuilder()
  deep_parens.write_string("[lbl](")
  for _ in 0..<35 {
    deep_parens.write_char('(')
  }
  deep_parens.write_string("x")
  for _ in 0..<35 {
    deep_parens.write_char(')')
  }
  deep_parens.write_char(')')
  let p_parens = @UiHtml.parse_markdown_lenient(deep_parens.to_string())
  match p_parens.document.blocks[0] {
    @UiHtml.Paragraph([@UiHtml.Text(_)]) => ()
    _ => abort("expected >32 nested parens link to stay plain text")
  }
}

///|
test "UiHtml component and emit_component forward bound children cleanly" {
  let badge : @Ui.UiEmitComp[String, Int32, Unit, String, @Ui.NoEnv] = @UiHtml.emit_component(
    "HtmlBadge",
    init=fn(ctx) { ctx.set(1) },
    update=fn(ctx, _) { ctx.set(ctx.model() + 1).emit("ping:" + ctx.props()) },
    view=fn(h, m) { @UiHtml.span(h).text_child("\{h.props()}:\{m}") },
  )
  let slot : @Ui.BoundChildSlot[Unit, Unit, Unit, @Ui.NoEnv] = badge.bind_child(
    "badge",
    props=fn(_, _) { "ok" },
    on_emit=fn(_) { None },
  )
  let page : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "HtmlPage",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    children=[slot.decl()],
    view=fn(h, _) { @UiHtml.div(h).children([slot.place(h)]) },
  )
  let html = @UiHtml.render_to_html_sync(page, ()).html()
  assert_true(html.contains("<span>ok:1</span>"))
}
