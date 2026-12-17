///|
test "semantic tokens encode/decode roundtrip" {
  // Align
  for a in [@UiNative.Align::Start, Center, End, Stretch] {
    assert_eq(@UiNative.Align::from_token(a.to_token()), Some(a))
  }
  assert_eq(@UiNative.Align::from_token("unknown"), None)

  // Insets
  let z = @UiNative.Insets::zero()
  assert_eq(z, { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0, })
  assert_eq(@UiNative.Insets::all(12.0), {
    top: 12.0,
    right: 12.0,
    bottom: 12.0,
    left: 12.0,
  })
  assert_eq(@UiNative.Insets::xy(16.0, 8.0), {
    top: 8.0,
    right: 16.0,
    bottom: 8.0,
    left: 16.0,
  })
  let custom = @UiNative.Insets::make(top=1.5, right=2.5, bottom=3.5, left=4.5)
  assert_eq(@UiNative.Insets::decode(custom.encode()), Some(custom))
  assert_eq(@UiNative.Insets::decode("bad"), None)

  // FontWeight
  for w in [@UiNative.FontWeight::Regular, Medium, Semibold, Bold] {
    assert_eq(@UiNative.FontWeight::from_token(w.to_token()), Some(w))
  }

  // TextRole
  for
    r in [
      @UiNative.TextRole::HeroTitle,
      Title,
      SectionHeader,
      Body,
      Caption,
      Mono,
    ] {
    assert_eq(@UiNative.TextRole::from_token(r.to_token()), Some(r))
    assert_true(r.default_font_size() > 0.0)
  }

  // ColorToken
  for
    c in [
      @UiNative.ColorToken::Primary,
      Secondary,
      Tertiary,
      Accent,
      Blue,
      Green,
      Orange,
      Teal,
      Purple,
      Pink,
      Danger,
    ] {
    assert_eq(@UiNative.ColorToken::from_token(c.to_token()), Some(c))
  }

  // SurfaceToken
  for
    s in [
      @UiNative.SurfaceToken::None,
      Window,
      Sidebar,
      Toolbar,
      Card,
      SelectedRow,
      SubtleCard,
      Banner,
      Popover,
    ] {
    assert_eq(@UiNative.SurfaceToken::from_token(s.to_token()), Some(s))
  }

  // NativeKind
  let all_kinds : Array[@UiNative.NativeKind] = [
    Root,
    VStack,
    HStack,
    ZStack,
    Grid,
    Scroll,
    Spacer,
    Divider,
    Popover,
    Label,
    Paragraph,
    Icon,
    Button,
    RowButton,
    Checkbox,
    Switch,
    Segmented,
    MenuButton,
    SearchField,
    TextField,
    Slider,
    Progress,
  ]
  assert_eq(all_kinds.length(), 22)
  for k in all_kinds {
    assert_eq(@UiNative.NativeKind::from_tag(k.tag()), Some(k))
    assert_true(k.tag().has_prefix("ui:"))
  }
  assert_true(@UiNative.NativeKind::VStack.is_container())
  assert_true(@UiNative.NativeKind::Grid.is_container())
  assert_true(@UiNative.NativeKind::RowButton.is_container())
  assert_false(@UiNative.NativeKind::Button.is_container())
  assert_true(@UiNative.NativeKind::TextField.is_controlled())
  assert_true(@UiNative.NativeKind::Switch.is_controlled())
  assert_false(@UiNative.NativeKind::Label.is_controlled())

  // Justify
  for
    j in [
      @UiNative.Justify::Start,
      Center,
      End,
      SpaceBetween,
      SpaceAround,
      SpaceEvenly,
    ] {
    assert_eq(@UiNative.Justify::from_token(j.to_token()), Some(j))
  }
  assert_eq(@UiNative.Justify::from_token("bogus"), None)

  // WrapMode
  for w in [@UiNative.WrapMode::NoWrap, Wrap] {
    assert_eq(@UiNative.WrapMode::from_token(w.to_token()), Some(w))
  }
  assert_eq(@UiNative.WrapMode::from_token("bogus"), None)

  // GridTrack
  let tracks : Array[@UiNative.GridTrack] = [
    Px(100.0),
    Fr(1.0),
    Fr(2.5),
    Percent(0.25),
    Auto,
    MinMaxPxFr(120.0, 1.0),
  ]
  for tr in tracks {
    assert_eq(@UiNative.GridTrack::from_token(tr.to_token()), Some(tr))
  }
  let encoded_tracks = @UiNative.encode_grid_tracks(tracks)
  assert_eq(@UiNative.decode_grid_tracks(encoded_tracks), tracks)
  assert_eq(@UiNative.decode_grid_tracks(""), [])
}

///|
test "encode_items and decode_items preserve special characters" {
  let pairs : Array[(String, String)] = [
    ("a|b", "Line 1\nLine 2"),
    ("tab\tid", "Quote \"here\""),
    ("empty", ""),
  ]
  let encoded = @UiNative.encode_items(pairs)
  assert_eq(@UiNative.decode_items(encoded), pairs)
  assert_eq(@UiNative.decode_items("not json"), [])
}

///|
priv struct CounterModel {
  count : Int32
  query : String
  enabled : Bool
}

///|
priv enum CounterMsg {
  Inc
  SetQuery(String)
  Toggle(Bool)
}

///|
test "UiNative widgets work seamlessly with @UiTesting" {
  let comp : @Ui.UiComp[Unit, CounterModel, CounterMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "NativeWidgetShowcase",
    init=fn(ctx) { ctx.set({ count: 0, query: "", enabled: false, }) },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        Inc => ctx.set({ ..m, count: m.count + 1, })
        SetQuery(q) => ctx.set({ ..m, query: q, })
        Toggle(b) => ctx.set({ ..m, enabled: b, })
      }
    },
    view=fn(_ctx, m) {
      @UiNative.vstack(
        spacing=8.0,
        padding=@UiNative.Insets::all(12.0),
        surface=Window,
        [
          @UiNative.label("Count: \{m.count}", role=Title, testid="count-label"),
          @UiNative.paragraph("Summary text", role=Body),
          @UiNative.hstack(spacing=6.0, [
            @UiNative.icon("star.fill", size=16.0, color=Accent),
            @UiNative.button("Increment", on_press=Inc, testid="inc-btn"),
            @UiNative.spacer(),
            @UiNative.divider(vertical=true),
          ]),
          @UiNative.text_field(
            value=m.query,
            placeholder="Type here",
            on_edit=fn(s) { SetQuery(s) },
            testid="query-input",
          ),
          @UiNative.checkbox(
            "Enable alerts",
            checked=m.enabled,
            on_change=fn(b) { Toggle(b) },
            testid="alerts-check",
          ),
          @UiNative.progress(value=0.5, min=0.0, max=1.0),
        ],
      )
    },
  )
  let root = @UiTesting.mount_test_root(comp, ())
  assert_true(root.text().contains("Count: 0"))
  root.click_text("Increment")
  assert_eq(root.model().count, 1)
  assert_true(root.text().contains("Count: 1"))
  root.fire_value(@UiTesting.Locator::test_id("query-input"), "input", "hello")
  assert_eq(root.model().query, "hello")
  root.fire_payload(
    @UiTesting.Locator::test_id("alerts-check"),
    "change",
    @Ui.DomEventPayload::make(checked=true),
  )
  assert_eq(root.model().enabled, true)
  root.dispose()
}

///|
test "host effect commands encode expected kinds and targets" {
  let input_ref : @Ui.ElemRef[Unit] = @Ui.elem_ref("search-box")
  let title_cmd : @Ui.IssuedCmd[String, @Ui.NoEnv] = @UiNative.set_window_title(
    "Workspace",
    on_done=fn(s) { s },
  )
  match title_cmd.payload() {
    HostEffect(kind~, arg~, ..) => {
      assert_eq(kind, "window_title")
      assert_eq(arg, "Workspace")
    }
    _ => abort("expected HostEffect")
  }
  let clip_cmd : @Ui.IssuedCmd[String, @Ui.NoEnv] = @UiNative.copy_clipboard(
    "copied",
  )
  match clip_cmd.payload() {
    HostEffect(kind~, arg~, ..) => {
      assert_eq(kind, "copy_clipboard")
      assert_eq(arg, "copied")
    }
    _ => abort("expected HostEffect")
  }
  let f_cmd : @Ui.IssuedCmd[Bool, @Ui.NoEnv] = @UiNative.focus(input_ref, on_done=fn(
    ok,
  ) {
    ok
  })
  match f_cmd.payload() {
    HostEffect(kind~, target~, on_done~, ..) => {
      assert_eq(kind, "native_focus")
      assert_eq(target, input_ref.name())
      assert_eq(on_done("true"), Some(true))
      assert_eq(on_done("false"), Some(false))
    }
    _ => abort("expected HostEffect")
  }
  let b_cmd : @Ui.IssuedCmd[Bool, @Ui.NoEnv] = @UiNative.blur(input_ref)
  match b_cmd.payload() {
    HostEffect(kind~, target~, ..) => {
      assert_eq(kind, "native_blur")
      assert_eq(target, input_ref.name())
    }
    _ => abort("expected HostEffect")
  }
}

///|
test "apply_layout uses zero-alloc numeric padding props and compute_virtual_window slices O(log N)" {
  let node : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiNative.vstack(
    padding=@UiNative.Insets::make(top=1.0, right=2.0, bottom=3.0, left=4.0),
    max_width=680.0,
    justify=Center,
    wrap=Wrap,
    titlebar_safe_area=true,
    [],
  )
  match node.to_vnode() {
    Element(props~, ..) => {
      let mut saw_top = false
      let mut saw_right = false
      let mut saw_bottom = false
      let mut saw_left = false
      let mut saw_str_padding = false
      for p in props {
        match p {
          ("pad_top", Num(v)) => saw_top = v == 1.0
          ("pad_right", Num(v)) => saw_right = v == 2.0
          ("pad_bottom", Num(v)) => saw_bottom = v == 3.0
          ("pad_left", Num(v)) => saw_left = v == 4.0
          ("padding", Str(_)) => saw_str_padding = true
          _ => ()
        }
      }
      assert_true(saw_top && saw_right && saw_bottom && saw_left)
      assert_false(saw_str_padding)
    }
    _ => abort("expected Element")
  }

  let sizes : Array[Double] = Array::make(10000, 40.0)
  let win0 = @UiNative.compute_virtual_window(
    sizes,
    scroll_y=0.0,
    viewport_h=600.0,
    overscan=200.0,
  )
  assert_eq(win0.start_index, 0)
  assert_eq(win0.end_index, 20)
  assert_eq(win0.top_spacer, 0.0)
  assert_eq(win0.total_height, 400000.0)
  assert_eq(win0.bottom_spacer, 399200.0)

  let win_mid = @UiNative.compute_virtual_window(
    sizes,
    scroll_y=4000.0,
    viewport_h=600.0,
    overscan=200.0,
  )
  assert_eq(win_mid.start_index, 95)
  assert_eq(win_mid.end_index, 120)
  assert_eq(win_mid.top_spacer, 3800.0)
  assert_eq(win_mid.bottom_spacer, 400000.0 - 4800.0)
}

///|
test "encode_items and decode_items RFC 8259 escapes, surrogates, and edge cases" {
  // Empty array
  assert_eq(@UiNative.encode_items([]), "[]")
  assert_eq(@UiNative.decode_items("[]"), [])
  assert_eq(@UiNative.decode_items(" [ ] "), [])

  // Escapes, control characters, Unicode, and emoji surrogate pairs
  let ctrl_label = "a\"b\\c\nd\re\tf\bg\u{0c}h\u{01}🚀中文"
  let items : Array[(String, String)] = [
    ("k1", ctrl_label),
    ("k2", "plain/slash"),
  ]
  let encoded = @UiNative.encode_items(items)
  assert_eq(@UiNative.decode_items(encoded), items)

  // Escaped surrogate pair and whitespace
  assert_eq(
    @UiNative.decode_items(" [ [ \"id\" , \"\\uD83D\\uDE80\\/ok\" ] ] "),
    [("id", "🚀/ok")],
  )

  // Lone raw UTF-16 high surrogate (both mid-string and at end) must round-trip
  let lone_hi = (0xD800).unsafe_to_char()
  let lone_mid_buf = StringBuilder()
  lone_mid_buf.write_char(lone_hi)
  lone_mid_buf.write_char('x')
  let lone_mid = lone_mid_buf.to_string()
  let lone_end_buf = StringBuilder()
  lone_end_buf.write_char('y')
  lone_end_buf.write_char(lone_hi)
  let lone_end = lone_end_buf.to_string()
  let lone_items : Array[(String, String)] = [
    (lone_mid, "ok1"),
    ("k2", lone_end),
  ]
  assert_eq(
    @UiNative.decode_items(@UiNative.encode_items(lone_items)),
    lone_items,
  )

  // Escaped lone high surrogate followed by non-surrogate \u0041
  let esc_lone_expected = StringBuilder()
  esc_lone_expected.write_char(lone_hi)
  esc_lone_expected.write_char('A')
  assert_eq(@UiNative.decode_items("[[\"k\",\"\\uD800\\u0041\"]]"), [
    ("k", esc_lone_expected.to_string()),
  ])

  // Unescaped control characters (< 0x20) and malformed payloads are rejected
  assert_eq(@UiNative.decode_items("[[\"a\",\"b\tc\"]]"), [])
  assert_eq(@UiNative.decode_items("[[\"a\",\"b\nc\"]]"), [])
  assert_eq(@UiNative.decode_items("[[\"a\"]]"), [])
  assert_eq(@UiNative.decode_items("[[\"a\",\"b\"] trailing]"), [])
  assert_eq(@UiNative.decode_items("not-json"), [])
}

///|
test "rich_text encodes/decodes TextRun and ResolvedRichRun and kit_button forwards slots" {
  let runs = [
    @UiNative.text_run("Hello: "),
    @UiNative.text_run("🚀\ncode", class="font-mono text-xs"),
    @UiNative.text_run("!", class="text-foreground"),
  ]
  let raw = @UiNative.encode_rich_runs(runs)
  let decoded = @UiNative.decode_rich_runs(raw)
  assert_eq(decoded.length(), 3)
  assert_eq(decoded[0].text, "Hello: ")
  assert_eq(decoded[0].class, "")
  assert_eq(decoded[1].text, "🚀\ncode")
  assert_eq(decoded[1].class, "font-mono text-xs")
  assert_eq(decoded[2].text, "!")

  let r_runs : Array[@UiNative.ResolvedRichRun] = [
    {
      text: "Add ",
      font_size: 14.0,
      font_weight: 400,
      italic: false,
      font_family: "",
      fg_r: 0,
      fg_g: 0,
      fg_b: 0,
      fg_a: 0,
      bg_r: 0,
      bg_g: 0,
      bg_b: 0,
      bg_a: 0,
      decoration: 2,
      letter_spacing: 0.25,
      text_transform: 1,
    },
    {
      text: "solve_fill",
      font_size: 12.0,
      font_weight: 600,
      italic: true,
      font_family: "Menlo, monospace",
      fg_r: 10,
      fg_g: 20,
      fg_b: 30,
      fg_a: 255,
      bg_r: 240,
      bg_g: 240,
      bg_b: 240,
      bg_a: 255,
      decoration: 2,
      letter_spacing: 0.0,
      text_transform: 0,
    },
  ]
  let enc_r = @UiNative.encode_resolved_rich_runs(r_runs)
  assert_eq(@UiNative.decode_resolved_rich_runs(enc_r), r_runs)

  let node : @Ui.ViewNode[String, @Ui.NoEnv] = @UiNative.rich_text(
    runs,
    class="text-sm text-muted-foreground",
    testid="rich-node",
  )
  match node.to_vnode() {
    Element(tag~, props~, ..) => {
      assert_eq(tag, "ui:paragraph")
      assert_true(props.contains(("text", Str("Hello: 🚀\ncode!"))))
      assert_true(props.contains(("__rich_runs", Str(raw))))
      assert_true(props.contains(("testid", Str("rich-node"))))
    }
    _ => fail("expected paragraph vnode")
  }

  let btn : @Ui.ViewNode[String, @Ui.NoEnv] = @UiKit.button(
    "+",
    size="icon",
    trailing="↗",
    label_class="font-mono",
    testid="kit-plus",
  )
  match btn.to_vnode() {
    Element(props~, children~, ..) => {
      assert_true(props.contains(("testid", Str("kit-plus"))))
      assert_eq(children.length(), 2)
    }
    _ => fail("expected kit_button vnode")
  }
}
