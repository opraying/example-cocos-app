///|
/// Mounted `UiKitComponents` & `UiKitReactive` widget tests ported from Holt onto `UiNativeTesting`.

///|
fn kit_view_root(
  render : () -> @Ui.ViewNode[Unit, @Ui.NoEnv],
) -> @Ui.UiComp[Unit, @UiKitAuthoring.KitEnvRef, Unit, @Ui.NoEnv] {
  let env_ref = @UiKitAuthoring.KitEnvRef::new(
    @UiKitComponents.catalog_env(@UiKitSkinCore.default_skin()),
  )
  @Ui.UiComp::make(
    "kit-root",
    shares=[@UiKitAuthoring.kit_env_share(fn(r) { Some(r) })],
    init=fn(ctx) { ctx.set(env_ref) },
    update=fn(ctx, _ : Unit) { ctx.set(ctx.model()) },
    view=fn(_, _) { render() },
  )
}

///|
fn kit_walk_texts(
  host : @UiNativeTesting.MockNativeHost,
  nid : Int32,
  out : Array[String],
) -> Unit {
  let t = host.text_of(nid)
  if !t.is_empty() {
    out.push(t)
  }
  for child in host.children_of(nid) {
    kit_walk_texts(host, child, out)
  }
}

///|
fn kit_host_has_text(
  host : @UiNativeTesting.MockNativeHost,
  target : String,
) -> Bool {
  let texts : Array[String] = []
  kit_walk_texts(host, host.root_id(), texts)
  texts.contains(target)
}

///|
test "lazy_grid component mounts only windowed cells for 500 items" {
  let items : Array[Int32] = []
  for i in 0..<500 {
    items.push(i)
  }
  let scroll_sig = @Reactive.Signal::new(0.0)
  let cfg = @UiKitReactive.LazyGridConfig::new(
    columns=4,
    col_spacing=8.0,
    row_spacing=8.0,
    cell_height=60.0,
    overscan=60.0,
  )
  let comp = kit_view_root(fn() {
    @UiKitReactive.lazy_grid(
      fn() { items },
      render=fn(n, _idx) { @UiNative.label("Item \{n}") },
      config=cfg,
      viewport_width=fn() { 440.0 },
      viewport_height=fn() { 200.0 },
      scroll_offset=Some(scroll_sig),
      id="test-lg",
    )
  })
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  assert_true(host.created_count() > 10 && host.created_count() < 120)
  root.dispose()
}

///|
test "number_roller mounts keyed digit reels and updates translate-y on value change" {
  let sig = @Reactive.Signal::new(128)
  let comp = kit_view_root(fn() {
    @UiKitComponents.with_kit_ctx(fn(h) {
      @UiKitComponents.number_roller(h, sig, prefix="$", id="demo-roller")
    })
  })
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  let _ = host
  let mut saw_translate_224 = false
  for cls in root.class_lists() {
    if cls.contains("-translate-y-[224px]") {
      saw_translate_224 = true
    }
  }
  assert_true(saw_translate_224)
  ignore(sig.set(129))
  let mut saw_translate_252 = false
  for cls in root.class_lists() {
    if cls.contains("-translate-y-[252px]") {
      saw_translate_252 = true
    }
  }
  assert_true(saw_translate_252)
  root.dispose()
}

///|
test "emoji_picker & terminal_view mount, react, and dispose cleanly" {
  let picked : Ref[String] = { val: "", }
  let ran_cmd : Ref[String] = { val: "", }
  let cleared : Ref[Bool] = { val: false, }
  let selected_emoji = @Reactive.Signal::new("")
  let term_lines = @Reactive.Signal::new([
    @UiKitBehaviors.TerminalLine::new(
      "boot: ready",
      tone=@UiKitBehaviors.TerminalTone::Info,
    ),
    @UiKitBehaviors.TerminalLine::new(
      "tests: 12/12 passed",
      tone=@UiKitBehaviors.TerminalTone::Success,
    ),
    @UiKitBehaviors.TerminalLine::new(
      "cache: cold",
      tone=@UiKitBehaviors.TerminalTone::Warn,
    ),
    @UiKitBehaviors.TerminalLine::new(
      "stderr: sample",
      tone=@UiKitBehaviors.TerminalTone::Error,
    ),
    @UiKitBehaviors.TerminalLine::new(
      "pid: 4096",
      tone=@UiKitBehaviors.TerminalTone::Dim,
    ),
  ])

  let comp = kit_view_root(fn() {
    @UiKitComponents.with_kit_ctx(fn(h) {
      @UiNative.vstack([
        @UiKitComponents.emoji_picker(
          h,
          selected=selected_emoji,
          on_select=fn(g) { picked.val = g },
          id="t-emoji",
        ),
        @UiKitComponents.terminal_view(
          h,
          term_lines,
          title="Holt Shell",
          on_command=fn(c, _) { ran_cmd.val = c },
          on_clear=fn(_) { cleared.val = true },
          id="t-term",
        ),
      ])
    })
  })
  let (host, root) = @UiNativeTesting.mount_root(comp, ())

  assert_true(kit_host_has_text(host, "Smileys"))
  assert_true(kit_host_has_text(host, "Gestures"))
  assert_true(kit_host_has_text(host, "Objects"))
  assert_true(kit_host_has_text(host, "Symbols"))
  assert_true(kit_host_has_text(host, "Recent"))
  assert_true(kit_host_has_text(host, "Holt Shell"))
  assert_true(kit_host_has_text(host, "5 lines"))
  assert_true(kit_host_has_text(host, "boot: ready"))
  assert_true(kit_host_has_text(host, "tests: 12/12 passed"))
  assert_true(kit_host_has_text(host, "Clear"))
  assert_true(kit_host_has_text(host, "Run"))

  ignore(
    term_lines.set(
      @UiKitBehaviors.append_terminal_line(
        term_lines.peek(),
        @UiKitBehaviors.TerminalLine::new(
          "$ status",
          tone=@UiKitBehaviors.TerminalTone::Info,
        ),
      ),
    ),
  )
  assert_true(kit_host_has_text(host, "6 lines"))
  assert_true(kit_host_has_text(host, "$ status"))

  ignore(term_lines.set([]))
  assert_true(kit_host_has_text(host, "0 lines"))
  assert_true(kit_host_has_text(host, "Buffer cleared. Enter a command below."))

  root.dispose()
}

///|
test "10 styled core components mount, react, and dispose cleanly on native+js" {
  let sheet_open = @Reactive.Signal::new(false)
  let alert_open = @Reactive.Signal::new(false)
  let pw = @Reactive.Signal::new("hunter2")
  let num = @Reactive.Signal::new(10.0)
  let col_open = @Reactive.Signal::new(false)
  let slide_idx = @Reactive.Signal::new(0)
  let menu_active = @Reactive.Signal::new("")
  let stack = @UiKitReactive.OverlayStackController::new()

  let comp = kit_view_root(fn() {
    @UiKitComponents.with_kit_ctx(fn(h) {
      @UiNative.vstack([
        @UiKitReactive.sheet_panel(
          sheet_open,
          title="Inspector Sheet",
          side=@UiKitReactive.SheetSide::Right,
          stack=Some(stack),
          body=fn() { @UiNative.label("sheet-body-marker") },
          id="t-sheet",
        ),
        @UiKitComponents.alert_dialog(
          h,
          open=alert_open,
          title="Delete workspace?",
          description="This action cannot be undone.",
          confirm_label="Delete",
          cancel_label="Keep",
          destructive=true,
          id="t-alert",
        ),
        @UiKitComponents.secure_field(h, pw, label="Password", id="t-sec"),
        @UiKitComponents.number_input(
          h,
          num,
          min=Some(0.0),
          max=Some(100.0),
          step=5.0,
          label="Concurrency",
          id="t-num",
        ),
        @UiKitComponents.collapsible(
          h,
          "Advanced Options",
          open=col_open,
          content=@UiNative.label("collapsible-body-marker"),
          subtitle="3 settings",
          id="t-col",
        ),
        @UiKitComponents.carousel(
          h,
          [
            @UiNative.label("slide-zero-marker"),
            @UiNative.label("slide-one-marker"),
            @UiNative.label("slide-two-marker"),
          ],
          active_index=slide_idx,
          looping=true,
          show_dots=true,
          id="t-car",
        ),
        @UiKitComponents.avatar_group(
          h,
          items=[("AL", ""), ("BK", ""), ("CM", ""), ("DN", ""), ("EV", "")],
          max_visible=3,
          testid="t-avg",
        ),
        @UiKitComponents.link_view(
          h,
          "Documentation",
          href="https://holt.dev",
          kind="external",
          testid="t-link-ext",
        ),
        @UiKitComponents.link_view(
          h,
          "Disabled Link",
          disabled=true,
          testid="t-link-dis",
        ),
        @UiKitComponents.aspect_ratio_box(
          h,
          aspect=@UiKitReactive.AspectRatio::Ratio16x9,
          width=160.0,
          children=[@UiNative.label("16:9 media")],
          id="t-ar",
        ),
        @UiKitComponents.menu_bar(
          h,
          [
            @UiKitBehaviors.MenubarMenu::new("file", "File", [
              @UiKitBehaviors.menu_item("new", "New Window", shortcut="Cmd+N"),
              @UiKitBehaviors.menu_separator(),
              @UiKitBehaviors.menu_item("quit", "Quit", shortcut="Cmd+Q"),
            ]),
            @UiKitBehaviors.MenubarMenu::new("edit", "Edit", [
              @UiKitBehaviors.menu_item("copy", "Copy", shortcut="Cmd+C"),
            ]),
          ],
          active_menu=menu_active,
          id="t-mb",
        ),
      ])
    })
  })
  let (host, root) = @UiNativeTesting.mount_root(comp, ())

  assert_true(kit_host_has_text(host, "Password"))
  assert_true(kit_host_has_text(host, "Show"))
  assert_true(kit_host_has_text(host, "Concurrency"))
  assert_true(kit_host_has_text(host, "Advanced Options"))
  assert_false(kit_host_has_text(host, "collapsible-body-marker"))
  assert_true(kit_host_has_text(host, "slide-zero-marker"))
  assert_false(kit_host_has_text(host, "slide-one-marker"))
  assert_true(kit_host_has_text(host, "+2"))
  assert_true(kit_host_has_text(host, "Documentation ↗"))
  assert_true(kit_host_has_text(host, "16:9 media"))
  assert_true(kit_host_has_text(host, "File"))
  assert_true(kit_host_has_text(host, "Edit"))
  assert_false(kit_host_has_text(host, "sheet-body-marker"))
  assert_false(kit_host_has_text(host, "Delete workspace?"))

  ignore(col_open.set(true))
  assert_true(kit_host_has_text(host, "collapsible-body-marker"))
  ignore(col_open.set(false))
  assert_false(kit_host_has_text(host, "collapsible-body-marker"))

  ignore(slide_idx.set(1))
  assert_true(kit_host_has_text(host, "slide-one-marker"))
  assert_false(kit_host_has_text(host, "slide-zero-marker"))

  ignore(sheet_open.set(true))
  assert_true(kit_host_has_text(host, "sheet-body-marker"))
  assert_true(stack.is_top("t-sheet"))
  assert_true(stack.handle_escape())
  assert_false(sheet_open.peek())
  assert_false(kit_host_has_text(host, "sheet-body-marker"))

  ignore(alert_open.set(true))
  assert_true(kit_host_has_text(host, "Delete workspace?"))
  ignore(alert_open.set(false))
  assert_false(kit_host_has_text(host, "Delete workspace?"))

  ignore(menu_active.set("file"))
  assert_true(kit_host_has_text(host, "New Window"))
  ignore(menu_active.set(""))

  root.dispose()
}
