///|
async test "Phase B typed entries: Checkbox user click & agent toggle/set_checked share one channel" {
  let env = @UiKitAuthoring.builtin_env(@skin.default_skin())
  let env_ref = @UiKitAuthoring.KitEnvRef::new(env)
  let sig = @Reactive.Signal::new(false)
  let log : Ref[Array[Bool]] = Ref([])
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "PhaseBCheckboxApp",
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _ : Unit) { ctx.set(()) },
    view=fn(h, _) {
      h
      .el("ui:vstack")
      .children([
        @UiKitAuthoring.checkbox(
          h,
          checked_sig=sig,
          label="Accept terms",
          on_change=fn(v) { log.val.push(v) },
          testid="pb-cb",
        ),
      ])
    },
  )
  let root = @UiTesting.mount_test_root(comp, ())
  root.settle()
  assert_true(root.text().contains("Accept terms"))
  root.fire(@UiTesting.Locator::test_id("pb-cb"), "click")
  root.settle()
  assert_eq(sig.peek(), true)
  assert_eq(log.val, [true])
  let snap = env.agents.snapshot().filter(fn(s) { s.component == "Checkbox" })[0]
  assert_eq(snap.state.get("checked"), Some(Json::boolean(true)))
  assert_eq(env.agents.act(snap.id, "toggle"), Ok(Json::string("false")))
  assert_eq(sig.peek(), false)
  assert_eq(
    env.agents.act(snap.id, "set_checked", payload=Json::boolean(true)),
    Ok(Json::string("true")),
  )
  assert_eq(sig.peek(), true)
  assert_eq(log.val, [true, false, true])
  root.dispose()
}

///|
async test "Phase B typed entries: Card, AspectRatioBox, Popover, Tooltip forward slots and state" {
  let env = @UiKitAuthoring.builtin_env(@skin.default_skin())
  let env_ref = @UiKitAuthoring.KitEnvRef::new(env)
  let pop_open = @Reactive.Signal::new(false)
  let clicked = Ref(0)
  let root = @UiTesting.mount_test_root(
    @Ui.UiComp::make(
      "PhaseBContainerHost",
      shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, _ : Unit) {
        clicked.val += 1
        ctx.set(())
      },
      view=fn(h, _) {
        h
        .el("ui:vstack")
        .children([
          @UiKitAuthoring.card(
            h,
            title="Card Title",
            subtitle="Card Sub",
            children=[
              h
              .el("ui:row_button")
              .attr("data-testid", "pb-emit-btn")
              .prop_str("testid", "pb-emit-btn")
              .on_click(())
              .children([h.text("Emit")]),
            ],
            testid="pb-card",
          ),
          @UiKitAuthoring.aspect_ratio_box(
            h,
            aspect=@UiKitBehaviors.Ratio16x9,
            width=320.0,
            children=[h.text("16:9 Box")],
            testid="pb-ar",
          ),
          @UiKitAuthoring.popover(
            h,
            open_sig=pop_open,
            trigger=h.text("Open Pop"),
            content=h.text("Pop Content"),
            testid="pb-pop",
          ),
          @UiKitAuthoring.tooltip(
            h,
            text="Helpful hint",
            open=true,
            trigger=h.text("Hover Me"),
            testid="pb-tip",
          ),
        ])
      },
    ),
    (),
  )
  root.settle()
  assert_true(root.text().contains("Card Title"))
  assert_true(root.text().contains("Card Sub"))
  assert_true(root.text().contains("16:9 Box"))
  assert_true(root.text().contains("Helpful hint"))
  assert_false(root.text().contains("Pop Content"))
  ignore(pop_open.set(true))
  root.settle()
  assert_true(root.text().contains("Pop Content"))
  root.fire(@UiTesting.Locator::test_id("pb-emit-btn"), "click")
  root.settle()
  assert_eq(clicked.val, 1)
  root.dispose()
}

///|
async test "Phase B typed entries: RadioGroup, TextArea, ToggleGroup, Pagination, Combobox, CommandPalette, DataTable, TreeView" {
  let env = @UiKitAuthoring.builtin_env(@skin.default_skin())
  let env_ref = @UiKitAuthoring.KitEnvRef::new(env)
  let rg_sig = @Reactive.Signal::new("a")
  let ta_sig = @Reactive.Signal::new("init")
  let tg_sig = @Reactive.Signal::new(["bold"])
  let pg_sig = @Reactive.Signal::new(1)
  let cp_open = @Reactive.Signal::new(true)
  let tv_sel : @Reactive.Signal[String?] = @Reactive.Signal::new(Some("n1"))
  let combo_state = @UiKitBehaviors.ComboboxState::new([
    @UiKitBehaviors.SelectOption::new("alpha", "Alpha"),
    @UiKitBehaviors.SelectOption::new("beta", "Beta"),
  ])
  combo_state.set_open(true)
  let cp_state = @UiKitBehaviors.CommandPaletteState::new([
    @UiKitBehaviors.CommandItem::new("run", "Run Build", group="Build"),
  ])
  let dt_cols = @UiKitBehaviors.TableColumns::new([
    @UiKitBehaviors.ColumnSpec::new("name", "Name"),
    @UiKitBehaviors.ColumnSpec::new("role", "Role"),
  ])
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "PhaseBSuiteApp",
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _ : Unit) { ctx.set(()) },
    view=fn(h, _) {
      h
      .el("ui:vstack")
      .children([
        @UiKitAuthoring.radio_group(
          h,
          options=[("a", "One"), ("b", "Two")],
          value_sig=rg_sig,
          testid="pb-rg",
        ),
        @UiKitAuthoring.text_area(
          h,
          value_sig=ta_sig,
          label="Notes",
          max_length=10,
          testid="pb-ta",
        ),
        @UiKitAuthoring.toggle_group(
          h,
          items=[
            @UiKitBehaviors.ToggleItem::new("bold", "B"),
            @UiKitBehaviors.ToggleItem::new("italic", "I"),
          ],
          selected_sig=tg_sig,
          multiple=true,
          testid="pb-tg",
        ),
        @UiKitAuthoring.pagination(
          h,
          page_sig=pg_sig,
          total_pages=5,
          testid="pb-pg",
        ),
        @UiKitAuthoring.combobox(h, state=combo_state, id="pb-combo"),
        @UiKitAuthoring.command_palette(
          h,
          state=cp_state,
          open_sig=cp_open,
          id="pb-cp",
        ),
        @UiKitAuthoring.data_table(
          h,
          table_columns=dt_cols,
          rows_fn=fn() {
            [
              @UiKitBehaviors.DataTableRow::new("r1", ["Ada", "Eng"]),
              @UiKitBehaviors.DataTableRow::new("r2", ["Grace", "Arch"]),
            ]
          },
          testid="pb-dt",
        ),
        @UiKitAuthoring.tree_view(
          h,
          rows=[
            @UiKitBehaviors.TreeViewRow::new(
              "n1",
              "Root",
              has_children=true,
              expanded=true,
            ),
            @UiKitBehaviors.TreeViewRow::new("n2", "Leaf", depth=1),
          ],
          selected_sig=tv_sel,
          row_testid_prefix="pb-tv-",
          testid="pb-tv",
        ),
      ])
    },
  )
  let root = @UiTesting.mount_test_root(comp, ())
  root.settle()
  // DataTable omits empty sort-indicator labels when unsorted and toggles ▲/▼ on click.
  assert_false(root.text().contains("▲"))
  assert_false(root.text().contains("▼"))
  root.fire(@UiTesting.Locator::test_id("pb-dt-col-name"), "click")
  root.settle()
  assert_true(root.text().contains("▲"))
  root.fire(@UiTesting.Locator::test_id("pb-dt-col-name"), "click")
  root.settle()
  assert_true(root.text().contains("▼"))

  // RadioGroup & Pagination interaction
  root.fire(@UiTesting.Locator::test_id("pb-rg-b"), "click")
  root.fire(@UiTesting.Locator::test_id("pb-pg-page-3"), "click")
  root.fire(@UiTesting.Locator::test_id("pb-tg-italic"), "click")
  root.fire_value(
    @UiTesting.Locator::test_id("pb-ta-input"),
    "input",
    "0123456789EXTRA",
  )
  root.settle()
  assert_eq(rg_sig.peek(), "b")
  assert_eq(pg_sig.peek(), 3)
  assert_eq(tg_sig.peek(), ["bold", "italic"])
  assert_eq(ta_sig.peek(), "0123456789")
  assert_true(root.text().contains("Run Build"))
  assert_true(root.text().contains("Alpha"))
  assert_true(root.text().contains("Leaf"))
  root.dispose()
}
