///|
test "UiHtml markdown: GFM table parsing with alignments, inline formatting, and pipe escaping" {
  let md =
    #|# Component Table
    #|
    #|| Component | Import | Status | Priority |
    #|| :--- | :---: | ---: | --- |
    #|| `View` | **core** | [Docs](/docs/view) | `a\|b` |
    #|| `Switch` | *native* | ready | plain |
    #|
    #|Trailing paragraph.
  let parsed = @UiHtml.parse_markdown_lenient(md)
  assert_eq(parsed.problems.length(), 0)
  assert_eq(parsed.document.blocks.length(), 3)
  guard parsed.document.blocks[1] is Table(headers~, alignments~, rows~) else {
    fail("expected MarkdownBlock::Table")
  }
  assert_eq(headers.length(), 4)
  assert_eq(alignments, [AlignLeft, AlignCenter, AlignRight, AlignNone])
  assert_eq(rows.length(), 2)
  assert_eq(@UiHtml.markdown_inlines_plain_text(rows[0][3]), "a|b")

  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "Tbl",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_, _) {
      @UiHtml.markdown_document_to_view(
        parsed.document,
        include_heading_ids=true,
      )
    },
  )
  let html = @UiHtml.render_to_html_sync(comp, ()).html()
  assert_true(html.contains("<table><thead><tr>"))
  assert_true(html.contains("style=\"text-align:left\""))
  assert_true(html.contains("style=\"text-align:center\""))
  assert_true(html.contains("style=\"text-align:right\""))
  assert_true(
    html.contains(
      "<tbody><tr><td style=\"text-align:left\"><code>View</code></td>",
    ),
  )
  assert_true(html.contains("<a href=\"/docs/view\">Docs</a>"))
  assert_true(html.contains("<code>a|b</code>"))
}

///|
test "UiHtml markdown: heading slugify, duplicate deduplication, TOC extraction, and View id parity" {
  let md =
    #|# Main Title
    #|
    #|## Quick Start
    #|
    #|### `View` + Layout
    #|
    #|## Quick Start
    #|
    #|## Quick Start
    #|
    #|#### Deep Hidden
  let parsed = @UiHtml.parse_markdown_lenient(md)
  let toc = @UiHtml.extract_headings(parsed.document)
  assert_eq(toc.length(), 4)
  assert_eq(toc[0].id, "quick-start")
  assert_eq(toc[0].level, 2)
  assert_eq(toc[1].id, "view-layout")
  assert_eq(toc[1].level, 3)
  assert_eq(toc[2].id, "quick-start-1")
  assert_eq(toc[3].id, "quick-start-2")

  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "Hdr",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_, _) {
      @UiHtml.markdown_document_to_view(
        parsed.document,
        include_heading_ids=true,
      )
    },
  )
  let html = @UiHtml.render_to_html_sync(comp, ()).html()
  assert_true(html.contains("<h1 id=\"main-title\">Main Title</h1>"))
  assert_true(html.contains("<h2 id=\"quick-start\">Quick Start</h2>"))
  assert_true(html.contains("<h2 id=\"quick-start-1\">Quick Start</h2>"))
  assert_true(html.contains("<h2 id=\"quick-start-2\">Quick Start</h2>"))
}

///|
test "UiHtml markdown: .mbt.md code fence modes and nested moonbit: frontmatter" {
  let f1 = @UiHtml.parse_code_fence_info("mbt check")
  assert_eq(f1.lang, "moonbit")
  assert_eq(f1.mode, Check)
  let f2 = @UiHtml.parse_code_fence_info("moonbit nocheck")
  assert_eq(f2.lang, "moonbit")
  assert_eq(f2.mode, NoCheck)
  let f3 = @UiHtml.parse_code_fence_info("mbt test")
  assert_eq(f3.lang, "moonbit")
  assert_eq(f3.mode, Test)
  let f4 = @UiHtml.parse_code_fence_info("tsx")
  assert_eq(f4.lang, "tsx")
  assert_eq(f4.mode, Plain)

  let mbt_md =
    #|---
    #|title: "Getting Started"
    #|category: Architecture & Runtime
    #|order: 1
    #|tags: [moonbit, native, ssr]
    #|moonbit:
    #|  import:
    #|    - path: opraying/ui/UiHtml
    #|      alias: UiHtml
    #|---
    #|
    #|# Getting Started
    #|
    #|```mbt check
    #|let x = 42
    #|```
  let res = @UiHtml.parse_markdown_frontmatter(mbt_md)
  assert_eq(res.frontmatter.get("title"), Some("Getting Started"))
  assert_eq(res.frontmatter.get("category"), Some("Architecture & Runtime"))
  assert_eq(res.frontmatter.get("order"), Some("1"))
  assert_eq(res.frontmatter.get("tags"), Some("moonbit, native, ssr"))
  assert_eq(res.frontmatter.get("- path"), None)
  assert_eq(res.frontmatter.get("alias"), None)
  assert_true(res.raw_frontmatter.contains("moonbit:"))
  assert_true(res.raw_frontmatter.contains("opraying/ui/UiHtml"))
  assert_eq(res.parsed.document.blocks.length(), 2)
}
