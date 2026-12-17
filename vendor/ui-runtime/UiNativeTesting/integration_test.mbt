///|
priv struct ListModel {
  items : Array[(String, String)]
}

///|
priv enum ListMsg {
  Reorder(Array[(String, String)])
  InsertMiddle(String, String)
  RemoveKey(String)
}

///|
test "keyed LIS reorder preserves native node identities with 0 creates and 0 destroys" {
  let comp : @Ui.UiComp[Unit, ListModel, ListMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "KeyedList",
    init=fn(ctx) {
      ctx.set({
        items: [
          ("k1", "Alpha"),
          ("k2", "Beta"),
          ("k3", "Gamma"),
          ("k4", "Delta"),
          ("k5", "Epsilon"),
        ],
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        Reorder(next) => ctx.set({ items: next, })
        InsertMiddle(k, label) => {
          let next = m.items.copy()
          next.insert(2, (k, label))
          ctx.set({ items: next, })
        }
        RemoveKey(k) => {
          let next : Array[(String, String)] = []
          for item in m.items {
            if item.0 != k {
              next.push(item)
            }
          }
          ctx.set({ items: next, })
        }
      }
    },
    view=fn(_ctx, m) {
      let kids : Array[@Ui.ViewNode[ListMsg, @Ui.NoEnv]] = []
      for item in m.items {
        kids.push(@UiNative.label(item.1, key=item.0, testid="row-\{item.0}"))
      }
      @UiNative.vstack(testid="list", kids)
    },
  )

  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  let list_id = host.node_by_testid("list").unwrap()
  let id1 = host.node_by_testid("row-k1").unwrap()
  let id2 = host.node_by_testid("row-k2").unwrap()
  let id3 = host.node_by_testid("row-k3").unwrap()
  let id4 = host.node_by_testid("row-k4").unwrap()
  let id5 = host.node_by_testid("row-k5").unwrap()
  assert_eq(host.children_of(list_id), [id1, id2, id3, id4, id5])

  // Shuffle 1: move k5 to front -> LIS is [k1,k2,k3,k4], only 1 insert_before!
  host.reset_counters()
  root.send(
    Reorder([
      ("k5", "Epsilon"),
      ("k1", "Alpha"),
      ("k2", "Beta"),
      ("k3", "Gamma"),
      ("k4", "Delta"),
    ]),
  )
  assert_eq(host.created_count(), 0)
  assert_eq(host.destroyed_count(), 0)
  assert_eq(host.insert_count(), 1)
  assert_eq(host.children_of(list_id), [id5, id1, id2, id3, id4])

  // Shuffle 2: full reverse -> 0 creates, 0 destroys, 4 moves!
  host.reset_counters()
  root.send(
    Reorder([
      ("k4", "Delta"),
      ("k3", "Gamma"),
      ("k2", "Beta"),
      ("k1", "Alpha"),
      ("k5", "Epsilon"),
    ]),
  )
  assert_eq(host.created_count(), 0)
  assert_eq(host.destroyed_count(), 0)
  assert_eq(host.insert_count(), 4)
  assert_eq(host.children_of(list_id), [id4, id3, id2, id1, id5])

  // Insert in middle -> exactly 1 create, 0 destroys!
  host.reset_counters()
  root.send(InsertMiddle("k6", "Zeta"))
  assert_eq(host.created_count(), 1)
  assert_eq(host.destroyed_count(), 0)
  let id6 = host.node_by_testid("row-k6").unwrap()
  assert_eq(host.children_of(list_id), [id4, id3, id6, id2, id1, id5])

  // Remove 1 item -> 0 creates, 1 destroy!
  host.reset_counters()
  root.send(RemoveKey("k3"))
  assert_eq(host.created_count(), 0)
  assert_eq(host.destroyed_count(), 1)
  assert_eq(host.children_of(list_id), [id4, id6, id2, id1, id5])
  root.dispose()
}

///|
priv struct GuardModel {
  code : String
  locked : Bool
  checked : Bool
  tab : String
  volume : Double
  submitted : String
  edit_events : Int32
}

///|
priv enum GuardMsg {
  EditCode(String)
  SubmitCode(String)
  ToggleChecked(Bool)
  SetTab(String)
  SetVolume(Double)
  SetLocked(Bool)
}

///|
test "controlled text_field, checkbox, segmented, and slider reject invalid edits without infinite loops" {
  let comp : @Ui.UiComp[Unit, GuardModel, GuardMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "ControlledGuards",
    init=fn(ctx) {
      ctx.set({
        code: "ABC",
        locked: true,
        checked: false,
        tab: "a",
        volume: 0.5,
        submitted: "",
        edit_events: 0,
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        EditCode(raw) => {
          // Reject edits exceeding 4 chars; otherwise uppercase.
          let next_code = if raw.length() > 4 { m.code } else { raw.to_upper() }
          ctx.set({ ..m, code: next_code, edit_events: m.edit_events + 1, })
        }
        SubmitCode(s) => ctx.set({ ..m, submitted: s, })
        ToggleChecked(next) =>
          if m.locked {
            ctx.set({ ..m, edit_events: m.edit_events + 1, })
          } else {
            ctx.set({ ..m, checked: next, edit_events: m.edit_events + 1, })
          }
        SetTab(next) =>
          if m.locked {
            ctx.set({ ..m, edit_events: m.edit_events + 1, })
          } else {
            ctx.set({ ..m, tab: next, edit_events: m.edit_events + 1, })
          }
        SetVolume(v) => {
          // Clamp volume to [0.0, 0.8]
          let clamped = if v > 0.8 { 0.8 } else if v < 0.0 { 0.0 } else { v }
          ctx.set({ ..m, volume: clamped, edit_events: m.edit_events + 1, })
        }
        SetLocked(b) => ctx.set({ ..m, locked: b, })
      }
    },
    view=fn(_ctx, m) {
      @UiNative.vstack([
        @UiNative.text_field(
          value=m.code,
          on_edit=fn(s) { EditCode(s) },
          on_submit=fn(s) { SubmitCode(s) },
          testid="code",
        ),
        @UiNative.checkbox(
          "Read only",
          checked=m.checked,
          on_change=fn(b) { ToggleChecked(b) },
          testid="chk",
        ),
        @UiNative.segmented(
          [("a", "Tab A"), ("b", "Tab B")],
          selected=m.tab,
          on_change=fn(s) { SetTab(s) },
          testid="seg",
        ),
        @UiNative.slider(
          value=m.volume,
          min=0.0,
          max=1.0,
          on_change=fn(v) { SetVolume(v) },
          testid="vol",
        ),
      ])
    },
  )

  // Enable `echo_controlled=true` to prove re-entrant native echoes do NOT loop!
  let (host, root) = @UiNativeTesting.mount_root(comp, (), echo_controlled=true)
  let code_id = host.node_by_testid("code").unwrap()
  let chk_id = host.node_by_testid("chk").unwrap()
  let seg_id = host.node_by_testid("seg").unwrap()
  let vol_id = host.node_by_testid("vol").unwrap()

  // 1. Over-length edit is rejected and host value is synced back to "ABC".
  host.edit_text(code_id, "TOO_LONG")
  assert_eq(root.model().code, "ABC")
  assert_eq(host.prop_of(code_id, "value"), Some(Value("ABC")))
  assert_eq(root.model().edit_events, 1)

  // 2. Transformed edit ("xy") is uppercased to "XY" and written back to host.
  host.edit_text(code_id, "xy")
  assert_eq(root.model().code, "XY")
  assert_eq(host.prop_of(code_id, "value"), Some(Value("XY")))
  assert_eq(root.model().edit_events, 2)

  // 3. Pressing Enter submits the controlled text value.
  host.press_key(code_id, "Enter")
  assert_eq(root.model().submitted, "XY")

  // 4. Locked checkbox rejects toggle and reverts host prop to Checked(false).
  host.toggle_bool(chk_id, true)
  assert_eq(root.model().checked, false)
  assert_eq(host.prop_of(chk_id, "checked"), Some(Checked(false)))
  assert_eq(root.model().edit_events, 3)

  // 5. Locked segmented control rejects selection and reverts host prop to Selected("a").
  host.select_item(seg_id, "b")
  assert_eq(root.model().tab, "a")
  assert_eq(host.prop_of(seg_id, "selected"), Some(Selected("a")))
  assert_eq(root.model().edit_events, 4)

  // 6. Clamped slider syncs 1.0 -> 0.8 back to host without looping.
  host.change_num(vol_id, 1.0)
  assert_eq(root.model().volume, 0.8)
  assert_eq(host.prop_of(vol_id, "num_value"), Some(NumValue(0.8)))
  assert_eq(root.model().edit_events, 5)

  // 7. Unlocking allows checkbox & segmented updates cleanly.
  root.send(SetLocked(false))
  host.toggle_bool(chk_id, true)
  assert_eq(root.model().checked, true)
  assert_eq(host.prop_of(chk_id, "checked"), Some(Checked(true)))
  host.select_item(seg_id, "b")
  assert_eq(root.model().tab, "b")
  assert_eq(host.prop_of(seg_id, "selected"), Some(Selected("b")))
  root.dispose()
}

///|
#derive(ToJson, FromJson)
priv struct CounterChildModel {
  hits : Int32
}

///|
priv enum CounterChildMsg {
  Hit
}

///|
#derive(ToJson, FromJson)
priv struct WorkspaceModel {
  tab : String
  child_events : Int32
  popover_open : Bool
  focused_ok : Bool
  last_menu : String
}

///|
priv enum WorkspaceMsg {
  SwitchTab(String)
  ChildHit(Int32)
  TogglePopover
  DismissPopover
  FocusSearch
  BlurSearch
  FocusResult(Bool)
  CopyStatus
  MenuPicked(String)
}

///|
test "Fragment, UiComp, UiEmitComp, bound child, ElemRef focus, host effects, and state-preserving reload" {
  let search_ref : @Ui.ElemRef[Unit] = @Ui.elem_ref("workspace-search")

  let plain_child : @Ui.UiComp[
    String,
    CounterChildModel,
    CounterChildMsg,
    @Ui.NoEnv,
  ] = @Ui.UiComp::make(
    "PlainChild",
    init=fn(ctx) { ctx.set({ hits: 0, }) },
    update=fn(ctx, msg) {
      match msg {
        Hit => ctx.set({ hits: ctx.model().hits + 1, })
      }
    },
    view=fn(ctx, m) {
      @UiNative.button(
        "\{ctx.props()}: \{m.hits}",
        on_press=Hit,
        testid="plain-child-btn",
      )
    },
    model_codec=@Ui.Codec::json(),
  )

  let plain_slot : @Ui.BoundChildSlot[
    Unit,
    WorkspaceModel,
    WorkspaceMsg,
    @Ui.NoEnv,
  ] = plain_child.bind_child("kept-plain", props=fn(_m, _p) { "Plain" })

  let emit_child : @Ui.UiEmitComp[
    String,
    CounterChildModel,
    CounterChildMsg,
    Int32,
    @Ui.NoEnv,
  ] = @Ui.UiEmitComp::make(
    "EmitChild",
    init=fn(ctx) { ctx.set({ hits: 0, }) },
    update=fn(ctx, msg) {
      match msg {
        Hit => {
          let next = ctx.model().hits + 1
          ctx.set({ hits: next, }).emit(next)
        }
      }
    },
    view=fn(ctx, m) {
      @UiNative.button(
        "\{ctx.props()} \{m.hits}",
        on_press=Hit,
        testid="emit-child-btn",
      )
    },
    model_codec=@Ui.Codec::json(),
  )

  let app : @Ui.UiComp[Unit, WorkspaceModel, WorkspaceMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "WorkspaceApp",
    init=fn(ctx) {
      ctx
      .set({
        tab: "a",
        child_events: 0,
        popover_open: false,
        focused_ok: false,
        last_menu: "",
      })
      .run_one(@UiNative.set_window_title("Initial Title"))
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        SwitchTab(t) =>
          ctx
          .set({ ..m, tab: t, })
          .run_one(@UiNative.set_window_title("Tab \{t}"))
        ChildHit(n) => ctx.set({ ..m, child_events: n, })
        TogglePopover => ctx.set({ ..m, popover_open: !m.popover_open, })
        DismissPopover => ctx.set({ ..m, popover_open: false, })
        FocusSearch =>
          ctx.run_one(
            @UiNative.focus(search_ref, on_done=fn(ok) { FocusResult(ok) }),
          )
        BlurSearch =>
          ctx.run_one(
            @UiNative.blur(search_ref, on_done=fn(ok) { FocusResult(!ok) }),
          )
        FocusResult(ok) => ctx.set({ ..m, focused_ok: ok, })
        CopyStatus =>
          ctx.run_one(
            @UiNative.copy_clipboard("tab=\{m.tab},hits=\{m.child_events}"),
          )
        MenuPicked(id) => ctx.set({ ..m, last_menu: id, })
      }
    },
    children=[plain_slot.decl()],
    view=fn(ctx, m) {
      let tab_body = if m.tab == "a" {
        plain_slot.place(ctx)
      } else {
        @UiNative.label("Other tab", key="other-tab", testid="other-tab")
      }
      @UiNative.vstack(key="root-stack", testid="root-stack", [
        @Ui.ViewNode::fragment([
          @UiNative.search_field(
            value="",
            on_edit=fn(_) { CopyStatus },
            ref_=search_ref,
            key="search",
            testid="search",
          ),
          @UiNative.popover(
            title="Info",
            open=m.popover_open,
            on_toggle=TogglePopover,
            on_dismiss=DismissPopover,
            key="pop",
            testid="pop",
            [@UiNative.label("Popover body", testid="pop-body")],
          ),
          @UiNative.menu_button(
            "Actions",
            [("export", "Export"), ("reset", "Reset")],
            on_select=fn(id) { MenuPicked(id) },
            key="menu",
            testid="menu",
          ),
        ]),
        tab_body,
        ctx.child_on(
          emit_child,
          "Emit",
          on_emit=fn(n) { Some(ChildHit(n)) },
          key="emitter",
        ),
      ])
    },
    model_codec=@Ui.Codec::json(),
  )

  let (host, root) = @UiNativeTesting.mount_root(app, ())
  assert_eq(host.window_title(), "Initial Title")

  // 1. ElemRef lookup & focus / blur
  let search_id = host.node_by_testid("search").unwrap()
  assert_eq(root.node_by_ref(search_ref), Some(search_id))
  root.send(FocusSearch)
  assert_eq(host.focused_node(), Some(search_id))
  assert_eq(root.model().focused_ok, true)
  root.send(BlurSearch)
  assert_eq(host.focused_node(), None)
  assert_eq(root.model().focused_ok, false)

  // 2. Popover toggle & dismiss + MenuButton select
  let pop_id = host.node_by_testid("pop").unwrap()
  host.click(pop_id)
  assert_eq(root.model().popover_open, true)
  assert_eq(host.prop_of(pop_id, "open"), Some(Open(true)))
  host.dismiss_popover(pop_id)
  assert_eq(root.model().popover_open, false)
  let menu_id = host.node_by_testid("menu").unwrap()
  host.select_item(menu_id, "export")
  assert_eq(root.model().last_menu, "export")

  // 3. UiEmitComp child emits events upward
  let emit_btn = host.node_by_testid("emit-child-btn").unwrap()
  host.click(emit_btn)
  host.click(emit_btn)
  assert_eq(root.model().child_events, 2)
  assert_eq(host.text_of(emit_btn), "Emit 2")

  // 4. Copy clipboard effect
  root.send(CopyStatus)
  assert_eq(host.clipboard_text(), "tab=a,hits=2")

  // 5. Bound child preserves PlainChild state across tab switch!
  let plain_btn = host.node_by_testid("plain-child-btn").unwrap()
  host.click(plain_btn)
  host.click(plain_btn)
  host.click(plain_btn)
  assert_eq(host.text_of(plain_btn), "Plain: 3")
  root.send(SwitchTab("b"))
  assert_eq(host.window_title(), "Tab b")
  assert_eq(host.node_by_testid("plain-child-btn"), None)
  assert_true(host.node_by_testid("other-tab") is Some(_))
  root.send(SwitchTab("a"))
  let restored_plain_btn = host.node_by_testid("plain-child-btn").unwrap()
  assert_eq(host.text_of(restored_plain_btn), "Plain: 3")

  // 6. Snapshot JSON inspection
  let snap_str = host.snapshot_json().stringify()
  assert_true(snap_str.contains("Tab a"))
  assert_true(snap_str.contains("ui:search_field"))

  // 7. export_state_json -> fresh mount with hydrated_state restores root + child models!
  let exported = root.export_state_json()
  let (host2, root2) = @UiNativeTesting.mount_root(
    app,
    (),
    hydrated_state=exported,
  )
  assert_eq(root2.model().tab, "a")
  assert_eq(root2.model().child_events, 2)
  assert_eq(root2.model().last_menu, "export")
  assert_eq(
    host2.text_of(host2.node_by_testid("plain-child-btn").unwrap()),
    "Plain: 3",
  )
  assert_eq(
    host2.text_of(host2.node_by_testid("emit-child-btn").unwrap()),
    "Emit 2",
  )
  root2.dispose()

  // 8. In-place reload_state_json preserves state AND reuses keyed native nodes!
  root.send(SwitchTab("b"))
  assert_eq(root.model().tab, "b")
  host.reset_counters()
  root.reload_state_json(exported)
  assert_eq(root.model().tab, "a")
  assert_eq(root.model().child_events, 2)
  assert_eq(host.node_by_testid("search"), Some(search_id))
  assert_eq(
    host.text_of(host.node_by_testid("plain-child-btn").unwrap()),
    "Plain: 3",
  )
  root.dispose()
}

///|
priv struct AllWidgetsModel {
  search : String
  dark_mode : Bool
  selected_row : Int32
}

///|
priv enum AllWidgetsMsg {
  EditSearch(String)
  ToggleDark(Bool)
  SelectRow(Int32)
}

///|
test "scroll, zstack, row_button, switch_, and search_field controlled guard end-to-end" {
  let comp : @Ui.UiComp[Unit, AllWidgetsModel, AllWidgetsMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "AllWidgets",
    init=fn(ctx) {
      ctx.set({ search: "init", dark_mode: true, selected_row: 0, })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        EditSearch(s) =>
          // Reject spaces in search field.
          if s.contains(" ") {
            ctx.set(m)
          } else {
            ctx.set({ ..m, search: s, })
          }
        ToggleDark(b) => {
          // Read-only switch ignores requested toggle and stays true.
          ignore(b)
          ctx.set(m)
        }
        SelectRow(i) => ctx.set({ ..m, selected_row: i, })
      }
    },
    view=fn(_ctx, m) {
      @UiNative.zstack(surface=Window, testid="zroot", [
        @UiNative.scroll(spacing=6.0, testid="scroller", [
          @UiNative.search_field(
            value=m.search,
            placeholder="Filter…",
            on_edit=fn(s) { EditSearch(s) },
            testid="sf",
          ),
          @UiNative.switch(
            title="Dark Mode",
            checked=m.dark_mode,
            on_change=fn(b) { ToggleDark(b) },
            testid="sw",
          ),
          @UiNative.row_button(
            on_press=SelectRow(1),
            selected=m.selected_row == 1,
            testid="row1",
            [@UiNative.label("Row 1")],
          ),
        ]),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, (), echo_controlled=true)
  let sf = host.node_by_testid("sf").unwrap()
  let sw = host.node_by_testid("sw").unwrap()
  let row1 = host.node_by_testid("row1").unwrap()
  assert_eq(host.kind_of(host.node_by_testid("zroot").unwrap()), Some(ZStack))
  assert_eq(
    host.kind_of(host.node_by_testid("scroller").unwrap()),
    Some(Scroll),
  )
  assert_eq(host.kind_of(sf), Some(SearchField))
  assert_eq(host.kind_of(sw), Some(Switch))
  assert_eq(host.kind_of(row1), Some(RowButton))

  // Valid edit accepted, space edit rejected and synced back.
  host.edit_text(sf, "moon")
  assert_eq(root.model().search, "moon")
  assert_eq(host.prop_of(sf, "value"), Some(Value("moon")))
  host.edit_text(sf, "moon bit")
  assert_eq(root.model().search, "moon")
  assert_eq(host.prop_of(sf, "value"), Some(Value("moon")))

  // Read-only switch rejects toggle and syncs back to Checked(true).
  host.toggle_bool(sw, false)
  assert_eq(root.model().dark_mode, true)
  assert_eq(host.prop_of(sw, "checked"), Some(Checked(true)))

  // RowButton press updates selection & surface token to SelectedRow.
  host.click(row1)
  assert_eq(root.model().selected_row, 1)
  assert_eq(host.prop_of(row1, "surface"), Some(Surface(SelectedRow)))
  root.dispose()
}

///|
test "UiNative.component, TestDevice subscriptions, stack/link, and native widgets" {
  let dev = @UiNativeTesting.TestDevice::new()
  let hub = dev.hub()
  let comp : @Ui.UiComp[Unit, (String, Double, String), String, @Ui.NoEnv] = @UiNative.component(
    "DeviceScreen",
    init=fn(ctx) { ctx.set(("light", 0.0, "")) },
    update=fn(ctx, msg) {
      let (scheme, width, url) = ctx.model()
      if msg.has_prefix("S:") {
        ctx.set((msg, width, url))
      } else if msg.has_prefix("W:") {
        ctx.set((scheme, 1280.0, url))
      } else if msg.has_prefix("U:") {
        ctx.set((scheme, width, msg))
      } else {
        ctx.set((scheme, width, url))
      }
    },
    subscriptions=fn(_, _) {
      [
        @UiNative.appearance_sub(hub, fn(s) {
          match s {
            Dark => "S:dark"
            Light => "S:light"
          }
        }),
        @UiNative.dimensions_sub(hub, fn(d) { "W:\{d.width}" }),
        @UiNative.linking_sub(hub, fn(u) { "U:\{u}" }),
      ]
    },
    view=fn(_h, m) {
      @UiNative.safe_area(insets=@UiNative.Insets::all(12.0), testid="safe", [
        @UiNative.stack(
          [
            (
              "home",
              @UiNative.vstack([
                @UiNative.label("\{m.0}|\{m.2}"),
                @UiNative.link(
                  "Go",
                  href="/details",
                  on_navigate=fn(u) { "U:" + u },
                  testid="nav-link",
                ),
                @UiNative.activity_indicator(animating=true, testid="spinner"),
              ]),
            ),
          ],
          testid="screen-stack",
        ),
      ])
    },
  )
  let (host, root) = @UiNativeTesting.mount_root(comp, ())
  assert_true(host.node_by_testid("safe") is Some(_))
  assert_true(host.node_by_testid("screen-stack") is Some(_))
  assert_true(host.node_by_testid("spinner") is Some(_))

  dev.set_color_scheme(Dark)
  dev.set_dimensions(1280.0, 800.0, scale=2.0)
  dev.open_deep_link("myapp://note/42")
  assert_eq(root.model(), ("S:dark", 1280.0, "U:myapp://note/42"))

  host.click(host.node_by_testid("nav-link").unwrap())
  assert_eq(root.model().2, "U:/details")
  root.dispose()
}
