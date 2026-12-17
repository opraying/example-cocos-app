///|
#derive(Eq, Debug)
enum Wave1Route {
  W1Home
  W1Docs(String)
  W1Item(String)
  W1NotFound(String)
}

///|
suberror Wave1Err {
  W1Boom(String)
}

///|
fn w1_collect_text(node : @Ui.RenderedNode, buf : StringBuilder) -> Unit {
  match node {
    REmpty => ()
    RText(s) => buf.write_string(s)
    RDynText(g) => buf.write_string(g())
    RFragment(items) =>
      for c in items {
        w1_collect_text(c, buf)
      }
    RElement(tag~, attrs~, children~, ..) => {
      if tag == "!--" {
        for pair in attrs {
          if pair.0 == "data" {
            buf.write_string("<!--")
            buf.write_string(pair.1)
            buf.write_string("-->")
          }
        }
        return
      }
      for c in children {
        w1_collect_text(c, buf)
      }
    }
  }
}

///|
fn w1_rendered_text(node : @Ui.RenderedNode) -> String {
  let buf = StringBuilder()
  w1_collect_text(node, buf)
  buf.to_string()
}

///|
fn w1_routes() -> @Ui.TypedRoutes[Wave1Route] {
  @Ui.TypedRoutes::make(
    [
      ("home", @Ui.UiRoute::make("/")),
      ("docs", @Ui.UiRoute::make("/docs/*")),
      ("item", @Ui.UiRoute::make("/items/:id")),
      ("notfound", @Ui.UiRoute::make("/*")),
    ],
    redirects=[
      @Ui.UiRoute::redirect_with("/old/:id", fn(m) {
        "/items/" + m.param("id").unwrap_or("0")
      }),
      @Ui.UiRoute::redirect("/temp", "/docs/start", status=302),
    ],
    decode=fn(m) {
      match m.tag() {
        "home" => Some(W1Home)
        "docs" => Some(W1Docs(m.param("*").unwrap_or("")))
        "item" =>
          match m.param("id") {
            Some(id) => Some(W1Item(id))
            None => None
          }
        "notfound" => Some(W1NotFound(m.param("*").unwrap_or("")))
        _ => None
      }
    },
    encode=fn(r) {
      match r {
        W1Home => @Ui.MatchedRoute::make("home")
        W1Docs(rest) => @Ui.MatchedRoute::make("docs", params=[("*", rest)])
        W1Item(id) => @Ui.MatchedRoute::make("item", params=[("id", id)])
        W1NotFound(rest) =>
          @Ui.MatchedRoute::make("notfound", params=[("*", rest)])
      }
    },
  )
}

///|
test "Wave 1A: MatchedRoute search helpers & apply_search_patch" {
  let mr = @Ui.MatchedRoute::make(
    "home",
    search="q=moon%20bit&tag=ssr&tag=ui&empty=",
    hash="top",
  )
  assert_eq(mr.search_param("q"), Some("moon bit"))
  assert_eq(mr.search_param("tag"), Some("ssr"))
  assert_eq(mr.search_params_all("tag"), ["ssr", "ui"])
  assert_eq(mr.search_param("empty"), Some(""))
  assert_eq(mr.search_param("missing"), None)
  let m = mr.search_map()
  assert_eq(m.get("q"), Some(["moon bit"]))
  assert_eq(
    @Ui.apply_search_patch("/search?q=old&keep=1#sec", [
      ("q", Some("a&b")),
      ("keep", None),
      ("new", Some("v")),
    ]),
    "/search?q=a%26b&new=v#sec",
  )
  assert_eq(
    @Ui.apply_search_patch("/search?only=1#sec", [("only", None)]),
    "/search#sec",
  )
}

///|
test "Wave 1A: TypedRoutes::resolve_http, redirects, #11626 param safety, and #11479 dangerous URLs" {
  let routes = w1_routes()
  assert_eq(routes.resolve_http("/"), Matched(route=W1Home, status=200))
  assert_eq(
    routes.resolve_http("/items/42/"),
    Redirect(location="/items/42", status=301),
  )
  assert_eq(
    routes.resolve_http("/old/9"),
    Redirect(location="/items/9", status=301),
  )
  assert_eq(
    routes.resolve_http("/temp"),
    Redirect(location="/docs/start", status=302),
  )
  assert_eq(
    routes.resolve_http("/unknown/page"),
    Matched(route=W1NotFound("unknown/page"), status=404),
  )
  // Empty and dot-segment params are rejected by /items/:id (#11626) -> falls through to /* in routes, None in strict_routes
  assert_eq(routes.parse("/items/%2e"), Some(W1NotFound("items/.")))
  assert_eq(routes.parse("/items/%2e%2e"), Some(W1NotFound("items/..")))
  assert_false(@Ui.is_safe_path_segment(""))
  assert_false(@Ui.is_safe_path_segment("."))
  assert_false(@Ui.is_safe_path_segment(".."))
  assert_true(@Ui.is_safe_path_segment("task-1"))
  assert_eq(routes.href(W1Item("abc")), "/items/abc")
  // #11479 dangerous URL detection
  assert_true(@Ui.is_dangerous_url("javascript:alert(1)"))
  assert_true(@Ui.is_dangerous_url("  JaVaScRiPt:void(0)"))
  assert_true(@Ui.is_dangerous_url("vbscript:msgbox(1)"))
  assert_false(@Ui.is_dangerous_url("/items/1"))
  assert_false(@Ui.is_dangerous_url("https://example.com/ok"))
  // Explicit routes without catch-all return NotFound and reject dot params cleanly
  let strict_routes = @Ui.TypedRoutes::make(
    [
      ("home", @Ui.UiRoute::make("/")),
      ("item", @Ui.UiRoute::make("/items/:id")),
    ],
    decode=fn(m) {
      match m.tag() {
        "home" => Some(W1Home)
        "item" => m.param("id").map(fn(id) { W1Item(id) })
        _ => None
      }
    },
    encode=fn(r) {
      match r {
        W1Item(id) => @Ui.MatchedRoute::make("item", params=[("id", id)])
        _ => @Ui.MatchedRoute::make("home")
      }
    },
  )
  assert_eq(strict_routes.parse("/items/%2e"), None)
  assert_eq(strict_routes.parse("/items/%2e%2e"), None)
  assert_eq(strict_routes.resolve_http("/missing"), NotFound)
}

///|
test "Wave 1A: patch_search outcomes (Navigated / Stale / Blocked) and router_blocked_sub + unmount release" {
  let routes = w1_routes()
  let outcomes : Array[@Ui.PatchOutcome] = []
  let push_results : Array[String] = []
  let blocked_log : Array[Bool] = []
  let settled_urls : Array[String] = []
  let unsettled_child : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "UnsettledHoldChild",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    subscriptions=fn(_, _) { [@Ui.router_unsettled_sub(key="child-hold")] },
    view=fn(h, _) { h.text("held") },
  )
  let comp : @Ui.UiComp[Unit, (Bool, Bool), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "PatchBlockApp",
    init=fn(ctx) { ctx.set((false, true)) },
    update=fn(ctx, msg) {
      let (blk, show_hold) = ctx.model()
      match msg {
        "toggle_block" => ctx.set((!blk, show_hold))
        "drop_hold" => ctx.set((blk, false))
        "patch_ok" =>
          ctx
          .set((blk, show_hold))
          .run_one(
            routes
            .patch_search([("sort", Some("asc"))])
            .map(fn(o) {
              outcomes.push(o)
              "noop"
            }),
          )
        "patch_stale" =>
          ctx
          .set((blk, show_hold))
          .run_one(
            routes
            .patch_search_for(W1Item("99"), [("p", Some("1"))])
            .map(fn(o) {
              outcomes.push(o)
              "noop"
            }),
          )
        "push_js" =>
          ctx
          .set((blk, show_hold))
          .run_one(
            @Ui.router_push_cmd("javascript:alert(1)", on_done=fn(res) {
              push_results.push(res)
              "noop"
            }),
          )
        "push_safe" =>
          ctx
          .set((blk, show_hold))
          .run_one(
            @Ui.router_push_cmd("/items/5", on_done=fn(res) {
              push_results.push(res)
              "noop"
            }),
          )
        "push_2" =>
          ctx.set((blk, show_hold)).run_one(@Ui.router_push_cmd("/items/2"))
        _ => ctx.set((blk, show_hold))
      }
    },
    subscriptions=fn(m, _) {
      let subs : Array[@Ui.SubItem[String, @Ui.NoEnv]] = [
        @Ui.router_settled_sub(fn(nav) {
          settled_urls.push(nav.url)
          "noop"
        }),
      ]
      if m.0 {
        subs.push(@Ui.router_blocked_sub("edit-guard"))
      }
      subs
    },
    view=fn(h, m) {
      if m.1 {
        h.child(unsettled_child, ())
      } else {
        h.text("\{m.0}")
      }
    },
  )
  let rt = @Ui.RuntimeContext::new(initial_url="/items/1")
  rt.set_on_blocked_change(fn(b) { blocked_log.push(b) })
  let tree = @Ui.MountedTree::mount(comp, (), rt)
  ignore(tree.render())
  // Initial navigation already settled; now child holds router_unsettled_sub for subsequent push!
  assert_eq(settled_urls, ["/items/1"])
  tree.send("push_2")
  assert_eq(rt.current_url(), "/items/2")
  assert_eq(settled_urls, ["/items/1"])
  // Unmounting child holding router_unsettled_sub releases settlement immediately!
  tree.send("drop_hold")
  ignore(tree.render())
  tree.sync_subs()
  assert_eq(settled_urls, ["/items/1", "/items/2"])
  assert_false(rt.is_router_blocked())
  // Patch on matching route succeeds
  tree.send("patch_ok")
  assert_eq(rt.current_url(), "/items/2?sort=asc")
  assert_eq(outcomes[0], Navigated)
  // Stale pathname returns Stale without mutating URL
  tree.send("patch_stale")
  assert_eq(outcomes[1], Stale)
  assert_eq(rt.current_url(), "/items/2?sort=asc")
  // Dangerous javascript: push blocked immediately (#11479)
  tree.send("push_js")
  assert_eq(push_results[0], "blocked")
  assert_eq(rt.current_url(), "/items/2?sort=asc")
  // Enable blocker -> blocks push & patch_search
  tree.send("toggle_block")
  assert_true(rt.is_router_blocked())
  tree.send("patch_ok")
  assert_eq(outcomes[2], Blocked)
  tree.send("push_safe")
  assert_eq(push_results[1], "blocked")
  // Stopping subscription releases blocker immediately
  tree.send("toggle_block")
  assert_false(rt.is_router_blocked())
  assert_eq(blocked_log, [true, false])
  tree.send("push_safe")
  assert_eq(push_results[2], "navigated")
  assert_eq(rt.current_url(), "/items/5")
  // Dispose while blocked releases immediately
  tree.send("toggle_block")
  assert_true(rt.is_router_blocked())
  tree.dispose()
  assert_false(rt.is_router_blocked())
}

///|
test "Wave 1B: Component-tree Head merging, TitleTemplate, JSON-LD canonicalization, and head_with_reads" {
  let theme_slot : @Ui.SharedSlot[String, Unit] = @Ui.SharedSlot::make(
    "w1/theme",
    default="light",
  )
  let child : @Ui.UiComp[String, String, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "LeafPage",
    init=fn(ctx) { ctx.set(ctx.props()) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    head_with_reads=fn(m, _p, reads) {
      let theme = reads.read(theme_slot)
      [
        @Ui.head_title(m),
        @Ui.head_meta(name="description", content="Leaf:" + theme),
        @Ui.head_meta_property(property="og:title", content="OG:" + m),
        @Ui.head_style("body{color:red}</style><script>alert(1)</script>"),
        @Ui.head_json_ld(
          Json::object({
            "b": Json::string("2</script>"),
            "a": Json::number(1.0),
          }),
          key="ld-page",
        ),
        @Ui.head_html_class("child-theme-" + theme),
        @Ui.head_body_data("surface", theme),
      ]
    },
    view=fn(h, m) { h.text(m) },
  )
  let root : @Ui.UiComp[Unit, String, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "RootShell",
    init=fn(ctx) { ctx.set("dark") },
    update=fn(ctx, m) { ctx.set(m) },
    shares=[theme_slot.bind(project=fn(m) { m }, on_message=fn(_) { None })],
    head=fn(_, _) {
      [
        @Ui.head_title("DefaultRoot"),
        @Ui.head_title_template(fn(t) { t + " | Brand" }),
        @Ui.head_meta(name="description", content="RootDesc"),
        @Ui.head_link_ex(rel="canonical", href="https://example.com/a"),
        @Ui.head_html_lang("zh-Hans"),
        @Ui.head_html_dir("ltr"),
        @Ui.head_html_class("shell root"),
        @Ui.head_body_class("app-body"),
        @Ui.head_body_data("surface", "root-val"),
      ]
    },
    view=fn(h, _) { h.child(child, "Dashboard") },
  )
  let tree = @Ui.MountedTree::mount(root, (), @Ui.RuntimeContext::new())
  ignore(tree.render())
  let resolved = tree.resolved_head()
  assert_eq(resolved.title, Some("Dashboard | Brand"))
  assert_eq(resolved.html_lang, Some("zh-Hans"))
  assert_eq(resolved.html_dir, Some("ltr"))
  assert_eq(resolved.html_class, ["shell", "root", "child-theme-dark"])
  assert_eq(resolved.body_class, ["app-body"])
  // Child overrides root meta description and body data-surface!
  assert_eq(resolved.meta[0].content, "Leaf:dark")
  assert_eq(resolved.meta[1].property, Some("og:title"))
  assert_eq(resolved.meta[1].content, "OG:Dashboard")
  assert_eq(resolved.body_data.get("data-surface"), Some("dark"))
  // Sanitized </style> & canonicalized JSON-LD
  assert_false(resolved.styles[0].css.contains("</style>"))
  assert_false(resolved.json_ld[0].json.contains("</script>"))
  assert_true(resolved.json_ld[0].json.has_prefix("{\"a\":1"))
  // Dynamic shared update propagates to child head_with_reads!
  tree.send("high-contrast")
  ignore(tree.render())
  let updated = tree.resolved_head()
  assert_eq(updated.meta[0].content, "Leaf:high-contrast")
  assert_true(updated.html_class.contains("child-theme-high-contrast"))
  tree.dispose()
}

///|
test "Wave 1C: server:false queries, IssuedCmd::skip_on_server, ClientOnly, and provide(server:false)" {
  let client_q_fetches = Ref(0)
  let client_only_q : @Ui.BoundQuery[Unit, String, Wave1Err] = @Ui.BoundQuery::make_sync(
    "w1/client-only-q",
    server=false,
    fn(_) {
      client_q_fetches.val += 1
      "fetched"
    },
    value_codec=@Ui.Codec::json(),
  )
  let server_cmd_runs = Ref(0)
  let layer_cmd_runs = Ref(0)
  let qslot = client_only_q.slot("co", fn(_, _) { Some(()) })
  let boot_cmd : @Ui.CmdService[Unit, Unit, Wave1Err, @Ui.NoEnv] = @Ui.CmdService::make(
    "w1/boot-cmd",
  )
  let layer_cmd : @Ui.CmdService[Unit, Unit, Wave1Err, @Ui.NoEnv] = @Ui.CmdService::make(
    "w1/layer-cmd",
  )
  let boot_layer = boot_cmd.to_layer_sync(arg => {
    ignore(arg)
    if false {
      raise W1Boom("never")
    }
    server_cmd_runs.val += 1
  })
  let client_layer = layer_cmd.to_layer_sync(fn(_) { layer_cmd_runs.val += 1 })
  let app : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
      "OptSsr",
      queries=[qslot.decl()],
      init=fn(ctx) {
        ctx
        .set(())
        .run([
          boot_cmd
          .issue_match((), on_success=fn(_) { () }, on_failure=fn(_) { () })
          .skip_on_server(),
          layer_cmd.issue_match((), on_success=fn(_) { () }, on_failure=fn(_) {
            ()
          }),
        ])
      },
      update=fn(ctx, _) { ctx.set(()) },
      view=fn(h, _) {
        let qtxt = qslot.read(h).value().unwrap_or("none")
        h
        .el("div")
        .children([
          h.text(qtxt),
          h.text("|"),
          h.client_only(
            fallback=h.text("ssr-fb"),
            h.el("span").text_child("client-real"),
          ),
        ])
      },
    )
    .provide_query(client_only_q)
    .provide(boot_layer)
    .provide(client_layer, server=false)

  // Server runtime: server=false query NOT run, skip_on_server cmd NOT run, provide(..., server=false) skipped, ClientOnly renders fallback with <!--$d:...-->
  let srv_rt = @Ui.RuntimeContext::new(is_server=true)
  let srv_tree = @Ui.MountedTree::mount(app, (), srv_rt)
  let srv_txt = w1_rendered_text(srv_tree.render())
  assert_eq(client_q_fetches.val, 0)
  assert_eq(server_cmd_runs.val, 0)
  assert_eq(layer_cmd_runs.val, 0)
  assert_true(srv_txt.has_prefix("none|<!--$d:"))
  assert_true(srv_txt.contains("ssr-fb"))
  srv_tree.dispose()

  // Client runtime: everything executes normally!
  let cli_rt = @Ui.RuntimeContext::new(is_server=false)
  let cli_tree = @Ui.MountedTree::mount(app, (), cli_rt)
  let cli_txt = w1_rendered_text(cli_tree.render())
  assert_eq(client_q_fetches.val, 1)
  assert_eq(server_cmd_runs.val, 1)
  assert_eq(layer_cmd_runs.val, 1)
  assert_eq(cli_txt, "fetched|client-real")
  cli_tree.dispose()
}

///|
test "Wave 1D: DomEventPayload expanded fields and stop_propagation" {
  let ev = @Ui.DomEventPayload::make(
    value="abc",
    checked=true,
    key="Enter",
    client_x=12.5,
    client_y=34.0,
    button=2,
    delta_y=-120.0,
    ctrl_key=true,
    meta_key=false,
    shift_key=true,
    alt_key=false,
    is_composing=true,
    selection_start=1,
    selection_end=3,
    clipboard_text="pasted",
    detail_json=Json::object({ "id": Json::number(7.0) }),
  )
  assert_eq(ev.client_x(), 12.5)
  assert_eq(ev.client_y(), 34.0)
  assert_eq(ev.button(), 2)
  assert_eq(ev.delta_y(), -120.0)
  assert_true(ev.ctrl_key())
  assert_false(ev.meta_key())
  assert_true(ev.shift_key())
  assert_false(ev.alt_key())
  assert_true(ev.is_composing())
  assert_eq(ev.selection_start(), Some(1))
  assert_eq(ev.selection_end(), Some(3))
  assert_eq(ev.clipboard_text(), "pasted")
  assert_eq(ev.detail_json(), Some(Json::object({ "id": Json::number(7.0) })))
  assert_false(ev.is_propagation_stopped())
  ev.stop_propagation()
  assert_true(ev.is_propagation_stopped())
}

///|
test "Wave 5 P0-1/P0-2: is_dangerous_url control-char/SVG stripping and safe data attr names" {
  assert_true(@Ui.is_dangerous_url("javascript:alert(1)"))
  assert_true(@Ui.is_dangerous_url("  \u{0009}JaVaScRiPt:alert(1)"))
  assert_true(@Ui.is_dangerous_url("j\na\nv\na\ns\nc\nr\ni\np\nt:alert(1)"))
  assert_true(@Ui.is_dangerous_url("\u{0000}vbscript:msgbox(1)"))
  assert_true(
    @Ui.is_dangerous_url("   DATA:text/html,<script>alert(1)</script>"),
  )
  assert_true(@Ui.is_dangerous_url("data:image/svg+xml;utf8,<svg></svg>"))
  assert_true(@Ui.is_dangerous_url("data:application/xhtml+xml,<x/>"))
  assert_false(@Ui.is_dangerous_url("https://example.com/docs?q=1"))
  assert_false(@Ui.is_dangerous_url("/docs/architecture-overview"))
  assert_false(@Ui.is_dangerous_url("data:image/png;base64,iVBORw0KGgo="))

  assert_true(@Ui.is_safe_data_attr_name("data-theme"))
  assert_true(@Ui.is_safe_data_attr_name("data-theme-dark_1"))
  assert_false(@Ui.is_safe_data_attr_name("theme"))
  assert_false(@Ui.is_safe_data_attr_name(""))
  assert_false(@Ui.is_safe_data_attr_name("data-theme tabindex=0"))
  assert_false(@Ui.is_safe_data_attr_name("x\"y"))
  assert_false(@Ui.is_safe_data_attr_name("mbt-head"))
  assert_false(@Ui.is_safe_data_attr_name("data-mbt-head"))
}

///|
async test "Wave 5 P0-3/P0-4: server=true cmds execute, HostEffect/Stream/Sub skipped on SSR, failure records comp path" {
  let srv_cmd_runs = Ref(0)
  let cli_cmd_runs = Ref(0)
  let host_done_runs = Ref(0)
  let stream_starts = Ref(0)
  let sync_sub_starts = Ref(0)
  let async_sub_starts = Ref(0)

  let srv_cmd : @Ui.CmdService[String, String, Wave1Err, @Ui.NoEnv] = @Ui.CmdService::make(
    "w5/srv-cmd",
  )
  let cli_cmd : @Ui.CmdService[Unit, Unit, Wave1Err, @Ui.NoEnv] = @Ui.CmdService::make(
    "w5/cli-cmd",
  )
  let srv_layer = srv_cmd.to_layer_sync(fn(arg) {
    srv_cmd_runs.val += 1
    arg + ":ran"
  })
  let cli_layer = cli_cmd.to_layer_sync(fn(_) { cli_cmd_runs.val += 1 })
  let stream_q : @Ui.BoundQuery[Unit, String, Wave1Err] = @Ui.BoundQuery::make_stream(
    "w5/stream",
    fn(_args, _emit) {
      stream_starts.val += 1
      fn() { () }
    },
    initial="stream-init",
  )
  let fail_q : @Ui.BoundQuery[Unit, String, Wave1Err] = @Ui.BoundQuery::make_sync(
    "w5/fail-q",
    _ => raise W1Boom("db down"),
  )
  let sslot = stream_q.slot("stream", fn(_, _) { Some(()) })
  let fslot = fail_q.slot("fail", fn(_, _) { Some(()) })

  let child : @Ui.UiComp[Unit, String, String, @Ui.NoEnv] = @Ui.UiComp::make(
      "FailChild",
      queries=[sslot.decl(), fslot.decl()],
      init=fn(ctx) {
        ctx
        .set("init")
        .run([
          srv_cmd.issue_match("ok", on_success=fn(v) { "cmd:" + v }, on_failure=fn(
            _,
          ) {
            "err"
          }),
          cli_cmd.issue_match((), on_success=fn(_) { "cli" }, on_failure=fn(_) {
            "cli-err"
          }),
          srv_cmd
          .issue_match("skip", on_success=fn(_) { "s" }, on_failure=fn(_) {
            "e"
          })
          .skip_on_server(),
          @Ui.router_back_cmd(on_done=fn(s) { "host:" + s }),
        ])
      },
      update=fn(ctx, msg) { ctx.set(msg) },
      subscriptions=fn(_, _) {
        [
          @Ui.SubItem::make_sync("w5/sync-sub", fn(_) {
            sync_sub_starts.val += 1
            fn() { () }
          }),
          @Ui.SubItem::make("w5/async-sub", async fn(_) {
            async_sub_starts.val += 1
            @async.sleep(500)
          }),
        ]
      },
      view=fn(h, model) {
        let st = sslot.read(h).value().unwrap_or("no-stream")
        h.el("div").text_child(model + "|" + st)
      },
    )
    .provide(srv_layer)
    .provide(cli_layer, server=false)
    .provide_query(stream_q)
    .provide_query(fail_q)

  let root : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "RootHost",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) { h.child(child, ()) },
  )
  let rt = @Ui.RuntimeContext::new(is_server=true)
  rt.set_host_effect_handler(fn(_, _, _) {
    host_done_runs.val += 1
    "done"
  })
  let tree = @Ui.MountedTree::mount(root, (), rt)
  let txt = w1_rendered_text(tree.render())
  assert_eq(srv_cmd_runs.val, 1)
  assert_eq(cli_cmd_runs.val, 0)
  assert_eq(host_done_runs.val, 0)
  assert_eq(stream_starts.val, 0)
  assert_eq(sync_sub_starts.val, 0)
  assert_eq(async_sub_starts.val, 0)
  assert_eq(txt, "cmd:ok:ran|no-stream")
  let failures = rt.ssr_failures()
  assert_eq(failures.length(), 1)
  assert_eq(failures[0].1, "query")
  assert_true(failures[0].0.contains("FailChild"))
  assert_false(failures[0].0 == "w5/fail-q")
  tree.dispose()
}
