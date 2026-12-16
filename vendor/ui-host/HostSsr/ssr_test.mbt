///|
test "HostSsr renders all 29 NativeKind variants and custom canvas cleanly" {
  let (ssr, session) = @HostSsr.mount_session()
  ignore(session.run_host_effect("window_title", "Wave2 SSR"))

  let main_el = session.create_node(Landmark(Main))
  let h1 = session.create_node(Heading(1))
  session.set_prop(h1, Text("Welcome <SSR> & \"Hydrate\""))
  let link = session.create_node(Link)
  session.set_raw_prop(link, "href", Str("/next"))
  session.set_prop(link, Text("Go"))
  let form = session.create_node(Form)
  let input = session.create_node(TextField)
  session.set_prop(input, Placeholder("Email"))
  session.set_prop(input, Value("a@b.c"))
  let textarea = session.create_node(Custom("text_area"))
  session.set_prop(textarea, Value("hello <tag>"))
  let btn = session.create_node(Button)
  session.set_prop(btn, Title("Submit"))
  let canvas = session.create_node(Custom("canvas"))
  session.set_prop(canvas, Width(120.0))
  session.set_prop(canvas, Height(80.0))
  let hstack = session.create_node(HStack)
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Item"))
  let para = session.create_node(Paragraph)
  session.set_prop(para, Text("Body"))
  let icon = session.create_node(Icon)
  session.set_prop(icon, Symbol("star"))
  let img = session.create_node(Image)
  session.set_prop(img, ImageSource(FilePath("/logo.png")))
  let cb = session.create_node(Checkbox)
  session.set_prop(cb, Title("Accept"))
  session.set_prop(cb, Checked(true))
  let sw = session.create_node(Switch)
  session.set_prop(sw, Title("Dark"))
  let seg = session.create_node(Segmented)
  session.set_prop(seg, Items([("a", "A"), ("b", "B")]))
  session.set_prop(seg, Selected("a"))
  let menu = session.create_node(MenuButton)
  session.set_prop(menu, Title("More"))
  let search = session.create_node(SearchField)
  let slider = session.create_node(Slider)
  session.set_prop(slider, NumValue(0.5))
  let prog = session.create_node(Progress)
  session.set_prop(prog, NumValue(0.3))
  let div = session.create_node(Divider)
  let spacer = session.create_node(Spacer)
  let pop = session.create_node(Popover)
  session.set_prop(pop, Title("Pop"))
  let rb = session.create_node(RowButton)
  let grid = session.create_node(Grid)
  let scroll = session.create_node(Scroll)
  let zstack = session.create_node(ZStack)
  let vstack = session.create_node(VStack)
  let refresh = session.create_node(RefreshControl)
  let nav = session.create_node(Landmark(Nav))

  session.insert_before(0, main_el)
  for
    c in [
      nav, h1, link, form, hstack, zstack, vstack, grid, scroll, pop, rb, div, spacer,
      lbl, para, icon, img, cb, sw, seg, menu, search, slider, prog, refresh, canvas,
    ] {
    session.insert_before(main_el, c)
  }
  session.insert_before(form, input)
  session.insert_before(form, textarea)
  session.insert_before(form, btn)
  session.flush()

  assert_eq(ssr.title(), "Wave2 SSR")
  let html = ssr.to_html()
  assert_true(
    html.contains("<main class=\"uin-vstack uin-landmark uin-landmark-main\">"),
  )
  assert_true(
    html.contains("<nav class=\"uin-vstack uin-landmark uin-landmark-nav\">"),
  )
  assert_true(
    html.contains(
      "<h1 class=\"uin-heading uin-h1\">Welcome &lt;SSR&gt; &amp; &quot;Hydrate&quot;</h1>",
    ),
  )
  assert_true(html.contains("<a class=\"uin-link\" href=\"/next\">Go</a>"))
  assert_true(html.contains("<form class=\"uin-form\">"))
  assert_true(
    html.contains(
      "<textarea class=\"uin-input uin-text-area\" role=\"textbox\" aria-multiline=\"true\">hello &lt;tag&gt;</textarea>",
    ),
  )
  assert_true(html.contains("<canvas class=\"uin-custom\""))
  assert_true(
    html.contains(
      "<button class=\"uin-button\" type=\"button\"><span>Submit</span></button>",
    ),
  )
  assert_true(html.contains("<hr class=\"uin-divider\""))
  assert_true(html.contains("<progress class=\"uin-progress\""))

  session.dispose()
}

///|
test "HostSsr blocks XSS attributes and dangerous URLs while preserving ARIA and data attributes" {
  let (ssr, session) = @HostSsr.mount_session()
  let box = session.create_node(VStack)
  let link = session.create_node(Link)
  session.set_raw_prop(link, "href", Str(" \tJaVaScRiPt:alert(1)"))
  session.set_raw_prop(link, "onclick", Str("alert(2)"))
  session.set_raw_prop(link, "onmouseover", Str("alert(3)"))
  session.set_raw_prop(link, "aria-label", Str("Safe link"))
  session.set_raw_prop(link, "data-state", Str("active"))
  session.set_raw_prop(link, "role", Str("menuitem"))

  let bad_img = session.create_node(Image)
  session.set_raw_prop(
    bad_img,
    "src",
    Str("data:text/html,<script>alert(1)</script>"),
  )
  session.set_raw_prop(bad_img, "onerror", Str("alert(4)"))

  session.insert_before(0, box)
  session.insert_before(box, link)
  session.insert_before(box, bad_img)
  session.flush()

  let html = ssr.to_html()
  assert_false(html.contains("javascript:"))
  assert_false(html.contains("JaVaScRiPt:"))
  assert_false(html.contains("onclick"))
  assert_false(html.contains("onmouseover"))
  assert_false(html.contains("onerror"))
  assert_false(html.contains("data:text/html"))
  assert_true(html.contains("aria-label=\"Safe link\""))
  assert_true(html.contains("data-state=\"active\""))
  assert_true(html.contains("role=\"menuitem\""))

  session.dispose()
}

///|
test "HostSsr collects Tailwind utility CSS alongside @layer uin-base" {
  let (ssr, session) = @HostSsr.mount_session(dark=true)
  let main_el = session.create_node(Landmark(Main))
  session.set_class(main_el, "p-4 bg-slate-900 text-white")
  let h1 = session.create_node(Heading(2))
  session.set_class(h1, "text-xl font-bold")
  session.set_prop(h1, Text("Dashboard"))
  session.insert_before(0, main_el)
  session.insert_before(main_el, h1)
  session.flush()

  let html = ssr.to_html(include_root=true)
  assert_true(html.contains("class=\"uin-root dark\""))
  assert_true(html.contains("p-4 bg-slate-900 text-white"))

  let css = ssr.collect_css()
  assert_true(css.contains("@layer uin-base"))
  assert_true(css.contains(".p-4"))
  assert_true(css.contains(".text-white"))
  let base_ssr_css = @HostSsr.ssr_base_theme_css()
  assert_true(base_ssr_css.contains(".flex-row > .uin-row-button"))
  assert_true(base_ssr_css.contains(".grid > .uin-row-button"))

  session.dispose()
}

///|
test "Wave 5 HostSsr: dedup testid/role/aria-current, parity styles, glyph icons, semantic __html_tag, shared sheet" {
  assert_true(@UiHostCore.is_dangerous_url(" \tdata:image/svg+xml,<svg/>"))
  assert_true(@UiHostCore.is_dangerous_url("data:application/xhtml+xml,<x/>"))
  let (ssr, session) = @HostSsr.mount_session()
  let box = session.create_node(VStack)
  let btn = session.create_node(Button)
  session.set_prop(btn, TestId("save-btn"))
  session.set_raw_prop(btn, "data-testid", Str("save-btn"))
  session.set_raw_prop(btn, "role", Str("button"))
  session.set_raw_prop(btn, "aria-current", Str(""))
  session.set_prop(btn, Title("Save"))
  session.set_prop(btn, Symbol("star"))
  session.set_prop(btn, FillCross(false))
  session.set_prop(btn, Width(0.0))

  let grid = session.create_node(Grid)
  session.set_prop(grid, GridColumns([Fr(1.0), Fr(2.0)]))
  session.set_prop(grid, Sticky(true))

  let pre = session.create_node(VStack)
  session.set_raw_prop(pre, "__html_tag", Str("pre"))
  let code = session.create_node(Paragraph)
  session.set_raw_prop(code, "__html_tag", Str("code"))
  session.set_prop(code, Text("let x = 1"))

  let rich_p = session.create_node(Paragraph)
  let inline_link = session.create_node(Link)
  session.set_raw_prop(inline_link, "href", Str("/docs/arch"))
  session.set_prop(inline_link, Text("Architecture"))
  session.insert_before(rich_p, inline_link)

  session.insert_before(0, box)
  session.insert_before(box, btn)
  session.insert_before(box, grid)
  session.insert_before(box, pre)
  session.insert_before(pre, code)
  session.insert_before(box, rich_p)
  session.flush()

  let html = ssr.to_html()
  assert_eq(html.split("data-testid=\"save-btn\"").collect().length(), 2)
  assert_false(html.contains("role=\"button\""))
  assert_false(html.contains("aria-current"))
  assert_true(
    html.contains("<span class=\"uin-icon\" aria-hidden=\"true\">★</span>"),
  )
  assert_true(html.contains("grid-template-columns:1fr 2fr"))
  assert_true(html.contains("position:sticky"))
  assert_false(html.contains("width:0px"))
  assert_true(html.contains("<pre class=\"uin-vstack\">"))
  assert_true(html.contains("<code class=\"uin-paragraph\">let x = 1</code>"))
  assert_true(
    html.contains(
      "<p class=\"uin-paragraph\"><a class=\"uin-link\" href=\"/docs/arch\">Architecture</a></p>",
    ),
  )

  let shared_sheet = @Tailwind.TailwindSheet::new()
  session.set_class(box, "bg-slate-900 p-4")
  session.flush()
  ssr.collect_classes_into(shared_sheet)
  let shared_css = shared_sheet.to_css()
  assert_true(shared_css.contains(".bg-slate-900"))
  session.dispose()
}
