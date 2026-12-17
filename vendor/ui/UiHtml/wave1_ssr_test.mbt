///|
#derive(Eq, Debug, ToJson, @json.FromJson)
struct W1Props {
  title : String
  count : Int32
}

///|
suberror W1SsrErr {
  W1SsrBoom(String)
}

///|
async test "Wave 1C SSR: budget_ms=0 snapshot vs multi-level nested async settle & SsrFailure" {
  let child_fetches = Ref(0)
  let fast_parent_q : @Ui.BoundQuery[Unit, Bool, W1SsrErr] = @Ui.BoundQuery::make(
    "w1ssr/parent-ready",
    _ => {
      @async.pause()
      true
    },
    value_codec=@Ui.Codec::json(),
  )
  let child_async_q : @Ui.BoundQuery[Unit, String, W1SsrErr] = @Ui.BoundQuery::make(
    "w1ssr/child-data",
    _ => {
      @async.sleep(15)
      child_fetches.val += 1
      "NestedLoaded"
    },
    value_codec=@Ui.Codec::json(),
  )
  let pslot = fast_parent_q.slot("pr", fn(_, _) { Some(()) })
  let cslot = child_async_q.slot("cd", fn(_, _) { Some(()) })
  let nested_child : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "NestedChild",
    queries=[cslot.decl()],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      let s = cslot.read(h).value().unwrap_or("ChildPending")
      @UiHtml.span(h).id("child-val").text_child(s)
    },
  )
  let root : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
      "ParentRoot",
      queries=[pslot.decl()],
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, _) { ctx.set(()) },
      view=fn(h, _) {
        match pslot.read(h).value() {
          Some(true) => h.child(nested_child, ())
          _ => @UiHtml.div(h).text_child("ParentPending")
        }
      },
    )
    .provide_query(fast_parent_q)
    .provide_query(child_async_q)

  // budget_ms=0 takes immediate snapshot before awaiting parent_ready
  let snap = @UiHtml.render_to_html(root, (), budget_ms=0)
  assert_true(snap.html().contains("ParentPending"))
  assert_false(snap.html().contains("NestedLoaded"))

  // Sufficient budget settles parent query, mounts child, and settles child async query!
  let settled = @UiHtml.render_to_html(root, (), budget_ms=1000)
  assert_true(settled.html().contains("NestedLoaded"))
  assert_eq(child_fetches.val, 1)

  // Failing query populates SsrResult.failures()
  let fail_q : @Ui.BoundQuery[Unit, String, W1SsrErr] = @Ui.BoundQuery::make(
    "w1ssr/fail",
    _ => raise W1SsrBoom("boom"),
  )
  let fslot = fail_q.slot("f", fn(_, _) { Some(()) })
  let fail_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "FailComp",
    queries=[fslot.decl()],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      match fslot.read(h).view() {
        @Ui.Failure(_) => @UiHtml.div(h).text_child("QueryErrored")
        _ => @UiHtml.div(h).text_child("Pending")
      }
    },
  ).provide_query(fail_q)
  let fail_res = @UiHtml.render_to_html(fail_comp, (), budget_ms=200)
  assert_true(fail_res.has_failures())
  assert_true(fail_res.failures().length() >= 1)
}

///|
test "Wave 1B/1C SSR: is_static, key, include_props, ClientOnly ~deferred, textarea, SVG, <!--$-->, raw_html, Head document_html" {
  let q_static_calls = Ref(0)
  let static_q : @Ui.BoundQuery[Unit, String, W1SsrErr] = @Ui.BoundQuery::make_sync(
    "w1ssr/static-q",
    fn(_) {
      q_static_calls.val += 1
      "from-query#" + q_static_calls.val.to_string()
    },
    value_codec=@Ui.Codec::json(),
  )
  let q_inf_calls = Ref(0)
  let inf_q : @Ui.BoundQuery[Unit, String, W1SsrErr] = @Ui.BoundQuery::make_sync(
    "w1ssr/inf-q",
    stale_time_ms=@Ui.STALE_TIME_INFINITY,
    fn(_) {
      q_inf_calls.val += 1
      "inf#" + q_inf_calls.val.to_string()
    },
    value_codec=@Ui.Codec::json(),
  )
  let ss = static_q.slot("s", fn(_, _) { Some(()) })
  let islot = inf_q.slot("i", fn(_, _) { Some(()) })
  let comp : @Ui.UiComp[W1Props, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
      "FullSsrDoc",
      props_codec=@Ui.Codec::json(),
      queries=[ss.decl(), islot.decl()],
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, _) { ctx.set(()) },
      head=fn(_, p : W1Props) {
        [
          @Ui.head_title(p.title),
          @Ui.head_html_lang("en"),
          @Ui.head_html_class("dark"),
          @Ui.head_body_class("surface"),
          @Ui.head_meta_property(property="og:title", content="OG"),
          @Ui.head_json_ld(Json::object({ "v": Json::number(1.0) })),
        ]
      },
      view=fn(h, _) {
        @UiHtml.div(h).children([
          h.text("Hello"),
          h.text("World"),
          @UiHtml.textarea(h).prop_str("value", "<raw & text>").to_node(),
          @UiHtml.svg(h)
          .attr("viewbox", "0 0 100 100")
          .children([
            h
            .el("foreignObject")
            .children([
              @UiHtml.div(h)
              .attr("viewbox", "lowercase-html")
              .text_child("in-fo"),
            ]),
          ]),
          @UiHtml.div(h).id("raw").raw_html("<em>Raw!</em>"),
          h.client_only(
            fallback=@UiHtml.span(h).text_child("LoadingClient"),
            @UiHtml.span(h).text_child("RealClient"),
          ),
        ])
      },
    )
    .provide_query(static_q)
    .provide_query(inf_q)

  let res = @UiHtml.render_to_html_sync(
    comp,
    { title: "SSRTitle", count: 7, },
    is_static=true,
    key="snap-1",
    include_props=true,
  )
  let html = res.html()
  assert_true(html.contains("Hello<!--$-->World"))
  assert_true(html.contains("<textarea>&lt;raw &amp; text&gt;</textarea>"))
  assert_true(html.contains("viewBox=\"0 0 100 100\""))
  assert_true(html.contains("viewbox=\"lowercase-html\""))
  assert_true(html.contains("<div id=\"raw\"><em>Raw!</em></div>"))
  assert_true(html.contains("<!--$d:"))
  assert_true(html.contains("LoadingClient"))
  assert_false(html.contains("RealClient"))
  // document_html includes <html ...> and <body ...> attributes + head tags
  let doc = res.document_html(client_script_src="/app.js")
  assert_true(doc.contains("<html lang=\"en\" class=\"dark\">"))
  assert_true(doc.contains("<body class=\"surface\">"))
  assert_true(doc.contains("<title>SSRTitle</title>"))
  assert_true(doc.contains("property=\"og:title\""))
  assert_true(doc.contains("type=\"application/ld+json\""))
  // Hydrated state checks: ~static, ~key, ~props, ~deferred
  let state_str = res.serialize_state()
  assert_true(state_str.contains("\"~static\":true"))
  assert_true(state_str.contains("\"~key\":\"snap-1\""))
  assert_true(state_str.contains("\"~deferred\""))
  let state_json = @UiHtml.parse_hydration_state(state_str)
  let decoded_props : W1Props? = @UiHtml.decode_hydration_props(
    state_json,
    @Ui.Codec::json(),
  )
  assert_eq(decoded_props, Some({ title: "SSRTitle", count: 7, }))

  // When hydrating from is_static=true snapshot: normal query becomes stale & refetches; STALE_TIME_INFINITY does NOT refetch!
  let cli_rt = @Ui.RuntimeContext::new(
    hydrated_state=state_json,
    is_server=false,
  )
  let cli_tree = @Ui.MountedTree::mount(
    comp,
    { title: "SSRTitle", count: 7, },
    cli_rt,
  )
  ignore(cli_tree.render())
  assert_eq(q_static_calls.val, 2)
  assert_eq(q_inf_calls.val, 1)
  cli_tree.dispose()
}

///|
test "Wave 1C: parse_markdown_frontmatter extracts YAML frontmatter metadata (#11635)" {
  let doc =
    #|---
    #|title: Hello MoonBit
    #|author: "Ada Lovelace"
    #|draft: false
    #|---
    #|
    #|# Body Heading
    #|
    #|Paragraph text.
  let parsed = @UiHtml.parse_markdown_frontmatter(doc)
  assert_eq(parsed.frontmatter.get("title"), Some("Hello MoonBit"))
  assert_eq(parsed.frontmatter.get("author"), Some("Ada Lovelace"))
  assert_eq(parsed.frontmatter.get("draft"), Some("false"))
  assert_true(parsed.body.has_prefix("# Body Heading"))
  let md_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "Md",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_h, _) { @UiHtml.markdown_to_view(parsed.body) },
  )
  let html_res = @UiHtml.render_to_html_sync(md_comp, ())
  assert_true(html_res.html().contains("<h1>Body Heading</h1>"))
}

///|
async test "Wave 5 P0-1/P0-2/P0-5/P1-4 SSR: comment breakout, attr/url blocking, keyed head, timeout" {
  let adv_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "SsrAdversarial",
    head=fn(_, _) {
      [
        @Ui.head_meta(name="desc", content="ok", key="hero-meta"),
        @Ui.head_link_ex(
          rel="stylesheet",
          href="https://example.com/a.css",
          key="main-css",
        ),
        @Ui.head_link_ex(
          rel="stylesheet",
          href="JaVaScRiPt:alert(1)",
          key="evil-css",
        ),
        @Ui.head_style("body{color:black}</style><script>1</script>", key="st"),
        @Ui.head_json_ld(
          Json::object({ "x": Json::string("</script>") }),
          key="ld",
        ),
        @Ui.head_html_data("theme-ok", "dark"),
        @Ui.head_html_data("bad tabindex=0", "evil"),
        @Ui.head_body_data("env_1", "prod"),
        @Ui.head_body_data("mbt-head", "evil"),
      ]
    },
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      @UiHtml.div(h).children([
        h.client_only(
          key="k--><!-->--!>breakout",
          fallback=@UiHtml.span(h).text_child("fb"),
          @UiHtml.span(h).text_child("cli"),
        ),
        @UiHtml.a(h)
        .attr("HREF", "\u{0009}javascript:alert(1)")
        .attr("onClick", "alert(1)")
        .attr("srcdoc", "<script>1</script>")
        .text_child("BadLink"),
        h.el("iframe").attr("src", "data:image/svg+xml,<svg/>").children([]),
      ])
    },
  )
  let res = @UiHtml.render_to_html_sync(adv_comp, ())
  assert_false(res.timed_out())
  let html = res.html()
  assert_false(html.contains("--><!-->"))
  assert_false(html.contains("--!>"))
  assert_true(html.contains("- ->"))
  assert_false(html.contains("alert(1)"))
  assert_false(html.contains("onClick"))
  assert_false(html.contains("srcdoc"))
  assert_false(html.contains("data:image/svg+xml"))
  let doc = res.document_html()
  assert_true(doc.contains("data-mbt-head=\"hero-meta\""))
  assert_true(doc.contains("data-mbt-head=\"main-css\""))
  assert_false(doc.contains("evil-css"))
  assert_true(doc.contains("data-mbt-head=\"st\""))
  assert_true(doc.contains("data-mbt-head=\"ld\""))
  assert_true(doc.contains("data-theme-ok=\"dark\""))
  assert_false(doc.contains("tabindex=0"))
  assert_true(doc.contains("data-env_1=\"prod\""))
  assert_false(doc.contains("data-mbt-head=\"evil\""))
  assert_false(doc.contains("JaVaScRiPt"))

  // P1-4: tight budget_ms triggers timed_out() == true and records ssr_timeout failure
  let slow_q : @Ui.BoundQuery[Unit, String, W1SsrErr] = @Ui.BoundQuery::make(
    "w5ssr/slow",
    _ => {
      @async.sleep(60)
      "slow-done"
    },
  )
  let sslot = slow_q.slot("s", fn(_, _) { Some(()) })
  let slow_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "SlowSsr",
    queries=[sslot.decl()],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      @UiHtml.div(h).text_child(sslot.read(h).value().unwrap_or("pending"))
    },
  ).provide_query(slow_q)
  let timed = @UiHtml.render_to_html(slow_comp, (), budget_ms=5)
  assert_true(timed.timed_out())
  assert_true(timed.has_failures())
  assert_true(timed.failures().iter().any(fn(f) { f.phase == "ssr_timeout" }))
}
