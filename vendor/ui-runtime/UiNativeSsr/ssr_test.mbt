///|
test "UiNativeSsr::render_to_html_sync renders semantic widgets, aria attrs, head, and CSS" {
  let comp : @Ui.UiComp[Unit, Int32, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "SsrSemantics",
    init=fn(ctx) { ctx.set(42) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    head=fn(_m, _p) {
      [
        @Ui.head_title("Docs Page"),
        @Ui.head_meta(name="description", content="Native SSR description"),
        @Ui.head_html_lang("zh-CN"),
        @Ui.head_html_dir("ltr"),
      ]
    },
    view=fn(_ctx, m) {
      @UiNative.landmark(
        @UiNative.LandmarkKind::Main,
        aria_label="Primary Content",
        class="p-4 bg-surface",
        [
          @UiNative.heading(
            "Welcome " + m.to_string(),
            level=1,
            class="text-lg",
          ),
          @UiNative.landmark(
            @UiNative.LandmarkKind::Nav,
            aria_label="Breadcrumb",
            [
              @UiNative.link(
                "Home",
                href="/home",
                aria_current="page",
                class="text-accent underline",
              ),
            ],
          ),
          @UiNative.form(action="/submit", novalidate=true, [
            @UiNative.text_field(
              value="alice",
              on_edit=fn(_) { () },
              name="username",
              autocomplete="username",
              inputmode="text",
              placeholder="User",
            ),
          ]),
        ],
      )
    },
  )
  let res = @UiNativeSsr.render_to_html_sync(comp, ())
  assert_eq(res.model, 42)
  assert_true(res.html.contains("<main"))
  assert_true(res.html.contains("aria-label=\"Primary Content\""))
  assert_true(res.html.contains("<h1"))
  assert_true(res.html.contains("Welcome 42"))
  assert_true(res.html.contains("<nav"))
  assert_true(res.html.contains("<a"))
  assert_true(res.html.contains("href=\"/home\""))
  assert_true(res.html.contains("aria-current=\"page\""))
  assert_true(res.html.contains("<form"))
  assert_true(res.html.contains("novalidate"))
  assert_true(res.html.contains("name=\"username\""))
  assert_true(res.html.contains("autocomplete=\"username\""))
  assert_true(res.html.contains("inputmode=\"text\""))
  assert_true(res.head_html.contains("<title>Docs Page</title>"))
  assert_true(res.head_html.contains("Native SSR description"))
  assert_true(res.html_attrs.contains("lang=\"zh-CN\""))
  assert_true(res.css.contains("background-color"))
  assert_true(res.css.contains(":root"))
  let doc = res.document_html(client_script_src="/app.js")
  assert_true(doc.contains("<!doctype html>"))
  assert_true(doc.contains("id=\"opraying-ui-state\""))
  assert_true(doc.contains("<script src=\"/app.js\"></script>"))
}

///|
suberror SsrAsyncErr {
  Boom(String)
}

///|
async test "UiNativeSsr::render_to_html settles async queries and escapes XSS JSON" {
  let q : @Ui.BoundQuery[Unit, String, SsrAsyncErr] = @Ui.BoundQuery::make(
    "ssr/async-greeting",
    args => {
      ignore(args)
      if false {
        raise Boom("never")
      }
      @async.sleep(10)
      "</script><img onerror=alert(1)>"
    },
    value_codec=@Ui.Codec::json(),
  )
  let slot = q.slot("greeting", fn(_, _) { Some(()) })
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "SsrAsyncApp",
    queries=[slot.decl()],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    view=fn(vctx, _m) {
      let body = match slot.read(vctx).value() {
        Some(v) => v
        None => "Loading..."
      }
      @UiNative.vstack([@UiNative.label(body)])
    },
  ).provide_query(q)
  let res = @UiNativeSsr.render_to_html(comp, ())
  assert_true(res.failures.is_empty())
  assert_true(res.html.contains("&lt;/script&gt;"))
  let doc = res.document_html()
  assert_false(doc.contains("</script><img"))
  assert_true(doc.contains("\\u003c/script\\u003e"))
  assert_false(res.timed_out)

  let no_style_doc = res.document_html(include_style=false)
  assert_false(
    no_style_doc.contains("<style id=\"opraying-ui-native-tw-styles\""),
  )

  let slow_q : @Ui.BoundQuery[Unit, String, SsrAsyncErr] = @Ui.BoundQuery::make(
    "ssr/slow-q",
    _ => {
      @async.sleep(60)
      "slow"
    },
  )
  let slow_slot = slow_q.slot("slow", fn(_, _) { Some(()) })
  let slow_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "SlowNativeSsr",
    queries=[slow_slot.decl()],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    view=fn(vctx, _) {
      @UiNative.label(slow_slot.read(vctx).value().unwrap_or("pending"))
    },
  ).provide_query(slow_q)
  let timed = @UiNativeSsr.render_to_html(
    slow_comp,
    (),
    collect_css=false,
    budget_ms=5,
  )
  assert_true(timed.timed_out)
  assert_true(timed.css.is_empty())
  assert_true(timed.failures.iter().any(fn(f) { f.1 == "ssr_timeout" }))
}

///|
test "UiNativeSsr::render_to_html_sync preserves rich_paragraph inline children" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "RichParaSsr",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_ctx, _) {
      @UiNative.rich_paragraph([
        @UiNative.label("Read ", class="inline"),
        @UiNative.link("Architecture", href="/docs/architecture-overview"),
        @UiNative.label(" with ", class="inline"),
        @UiNative.inline_code("moon check"),
        @UiNative.label(" (", class="inline"),
        @UiNative.strong_text("fast"),
        @UiNative.label(" and ", class="inline"),
        @UiNative.em_text("safe"),
        @UiNative.label(").", class="inline"),
      ])
    },
  )
  let res = @UiNativeSsr.render_to_html_sync(comp, ())
  assert_true(res.html.contains("<p"))
  assert_true(res.html.contains("href=\"/docs/architecture-overview\""))
  assert_true(res.html.contains("Architecture</span></a>"))
  assert_true(res.html.contains("<code"))
  assert_true(res.html.contains("moon check</code>"))
  assert_true(res.html.contains("<strong"))
  assert_true(res.html.contains("fast</strong>"))
  assert_true(res.html.contains("<em"))
  assert_true(res.html.contains("safe</em>"))
  let plain_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "PlainParaSsr",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_ctx, _) { @UiNative.paragraph("Single Paragraph Body") },
  )
  let plain_res = @UiNativeSsr.render_to_html_sync(plain_comp, ())
  assert_true(plain_res.html.contains(">Single Paragraph Body</p>"))
  assert_false(plain_res.html.contains("uin-label"))
}
