///|
test "UiKitReactive core/pro components construct cleanly (no ambient theme)" {
  assert_eq(@UiKitSkinCore.default_design().name, "@ui-kit/default")

  let chk = @UiKitReactive.owned_signal(true)
  let tab = @UiKitReactive.owned_signal(0)
  let sel = @UiKitReactive.owned_signal(["a"])
  let btn : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKit.button(
    "Save",
    variant="primary",
    size="md",
    testid="rx-btn",
  )
  let sw : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitReactive.switch_control(
    "Dark mode",
    chk,
    id="rx-sw",
  )
  let tb : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitReactive.tabs_bar(
    [("one", "One"), ("two", "Two")],
    tab,
    id="rx-tabs",
  )
  let card_node : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKit.card(
    [btn, sw, tb],
    title="Summary",
    detail="Live kit card",
    testid="rx-card",
  )
  match card_node.to_vnode() {
    Element(tag~, ..) => assert_eq(tag, "ui:vstack")
    _ => abort("expected Element VNode for card")
  }

  let combo_state = @UiKitBehaviors.ComboboxState::new([
    @UiKitBehaviors.SelectOption::new("alpha", "Alpha"),
  ])
  let tf : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitReactive.token_field(
    combo_state,
    id="rx-tf",
  )
  let grid_view : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitReactive.lazy_grid(
    fn() { ["0", "1", "2", "3"] },
    render=fn(item, _idx) { @UiKitReactive.comp_text(item) },
    id="rx-grid",
  )
  let _ = sel
  for n in [tf, grid_view] {
    let _ = n.to_vnode()
  }
}

///|
fn collect_classes_rec(vnode : @Ui.VNode[Unit], out : Array[String]) -> Unit {
  match vnode {
    Element(props~, children~, ..) => {
      for pair in props {
        if pair.0 == "class" {
          match pair.1 {
            Str(s) => out.push(s)
            _ => ()
          }
        }
      }
      for c in children {
        collect_classes_rec(c, out)
      }
    }
    _ => ()
  }
}

///|
test "UiKitReactive avatar, progress_bar, and checkbox emit semantic tokens without legacy aliases" {
  let chk = @UiKitReactive.owned_signal(true)
  let av : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKit.avatar("MK", testid="av")
  let pb : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitReactive.progress_bar(
    fn() { 60.0 },
    label="Build",
    id="pb",
  )
  let sw : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitReactive.switch_control(
    "Enable",
    chk,
    id="cb",
  )
  let classes : Array[String] = []
  for node in [av, pb, sw] {
    collect_classes_rec(node.to_vnode(), classes)
  }
  let joined = classes.join(" ")
  assert_true(joined.contains("bg-primary"))
  assert_true(joined.contains("text-foreground"))
  assert_false(joined.contains("text-label"))
  assert_false(joined.contains("bg-surface"))
  assert_false(joined.contains("border-line"))
  assert_false(joined.contains("bg-accent"))
}

///|
fn collect_rendered_attrs_rec(
  node : @Ui.RenderedNode,
  out : Array[(String, String)],
) -> Unit {
  match node {
    RElement(attrs~, children~, ..) => {
      for a in attrs {
        out.push(a)
      }
      for c in children {
        collect_rendered_attrs_rec(c, out)
      }
    }
    RFragment(children) =>
      for c in children {
        collect_rendered_attrs_rec(c, out)
      }
    _ => ()
  }
}

///|
test "UiKitReactive converged controls delegate to @UiKit with data-slot and lift/press tokens" {
  let clicked = Ref(0)
  let sw = @UiKitReactive.owned_signal(false)
  let tab = @UiKitReactive.owned_signal(0)
  let acc = @UiKitReactive.owned_signal(false)

  let btn : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKit.button(
    "Click",
    on_press_cb=fn() { clicked.val += 1 },
    testid="conv-btn",
  )
  let btn_classes : Array[String] = []
  collect_classes_rec(btn.to_vnode(), btn_classes)
  let btn_cls = btn_classes.join(" ")
  assert_true(btn_cls.contains("var(--lift-x)"))
  assert_true(btn_cls.contains("var(--press-scale)"))

  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "conv-test",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _ : Unit) { ctx.set(()) },
    view=fn(_, _) {
      @UiKitReactive.comp_col(children=[
        @UiKit.button(
          "Click",
          on_press_cb=fn() { clicked.val += 1 },
          testid="conv-btn",
        ),
        @UiKit.card([], title="Card", testid="conv-card"),
        @UiKit.callout([], title="Heads up", testid="conv-callout"),
        @UiKitReactive.divider(id="conv-div"),
        @UiKitReactive.breadcrumb_bar(
          [("Home", fn() { () }), ("Sub", fn() { () })],
          id="conv-bc",
        ),
        @UiKit.checkbox(checked=true, label="Chk", testid="conv-chk"),
        @UiKitReactive.switch_control("Sw", sw, id="conv-sw"),
        @UiKitReactive.tabs_bar(
          [("one", "One"), ("two", "Two")],
          tab,
          id="conv-tabs",
        ),
        @UiKitReactive.accordion_item(
          "Acc",
          acc,
          fn() { @UiKitReactive.comp_text("Body") },
          id="conv-acc",
        ),
        @UiKit.radio_group(
          [("a", "A"), ("b", "B")],
          value="a",
          testid="conv-rg",
        ),
        @UiKit.toggle_group([("a", "A")], active="a", testid="conv-tg"),
        @UiKit.pagination(page=1, total_pages=5, testid="conv-pg"),
      ])
    },
  )
  let tree = @Ui.MountedTree::mount(comp, (), @Ui.RuntimeContext::new())
  let all_attrs : Array[(String, String)] = []
  collect_rendered_attrs_rec(tree.render(), all_attrs)
  let slots : Array[String] = all_attrs
    .iter()
    .filter_map(fn(a) { if a.0 == "data-slot" { Some(a.1) } else { None } })
    .collect()
  assert_true(slots.contains("button-root"))
  assert_true(slots.contains("card-root"))
  assert_true(slots.contains("callout-root"))
  assert_true(slots.contains("separator-root"))
  assert_true(slots.contains("breadcrumb-row"))
  assert_true(slots.contains("checkbox-root"))
  assert_true(slots.contains("switch-track"))
  assert_true(slots.contains("tabs-track"))
  assert_true(slots.contains("accordion-root"))
  assert_true(slots.contains("radio-root"))
  assert_true(slots.contains("toggle-row"))
  assert_true(slots.contains("pagination-row"))
  tree.dispose()
}

///|
fn count_empty_labels_rec(node : @Ui.RenderedNode) -> Int32 {
  match node {
    RElement(tag~, props~, children~, ..) => {
      let mut n = 0
      if tag == "ui:label" {
        for p in props {
          if p.0 == "text" {
            match p.1 {
              Str(s) if s.is_empty() => n += 1
              _ => ()
            }
          }
        }
      }
      for c in children {
        n += count_empty_labels_rec(c)
      }
      n
    }
    RFragment(children) => {
      let mut n = 0
      for c in children {
        n += count_empty_labels_rec(c)
      }
      n
    }
    _ => 0
  }
}

///|
test "UiKitReactive Batch 2 overlays and workbench delegate to @UiKit with zero empty labels" {
  let toast_open = @UiKitReactive.owned_signal(true)
  let sel_open = @UiKitReactive.owned_signal(true)
  let sel_val = @UiKitReactive.owned_signal("a")

  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "batch2-test",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _ : Unit) { ctx.set(()) },
    view=fn(_, _) {
      @UiKitReactive.comp_col(children=[
        @UiKit.popover(
          [@UiKitReactive.comp_text("Pop")],
          open=true,
          testid="b2-pop",
        ),
        @UiKit.tooltip("Hint", open=true, testid="b2-tip"),
        @UiKitReactive.toast_banner(
          toast_open,
          message=fn() { "Saved" },
          id="b2-toast",
        ),
        @UiKitReactive.select_dropdown(
          [
            @UiKitBehaviors.SelectOption::new("a", "Alpha"),
            @UiKitBehaviors.SelectOption::new("b", "Beta"),
          ],
          sel_val,
          open=Some(sel_open),
          id="b2-sel",
        ),
        @UiKit.tree_view(
          [
            {
              id: "root",
              label: "Root",
              depth: 0,
              has_children: true,
              expanded: false,
            },
          ],
          selected_id="root",
        ),
        @UiKit.data_table(
          [{ id: "name", label: "Name", }, { id: "role", label: "Role", }],
          [
            { id: "r1", cells: ["Ada", "Engineer"], },
            { id: "r2", cells: ["Grace", "Architect"], },
          ],
        ),
      ])
    },
  )
  let tree = @Ui.MountedTree::mount(comp, (), @Ui.RuntimeContext::new())
  let rendered = tree.render()
  assert_eq(count_empty_labels_rec(rendered), 0)
  let all_attrs : Array[(String, String)] = []
  collect_rendered_attrs_rec(rendered, all_attrs)
  let slots : Array[String] = all_attrs
    .iter()
    .filter_map(fn(a) { if a.0 == "data-slot" { Some(a.1) } else { None } })
    .collect()
  assert_true(slots.contains("popover-panel"))
  assert_true(slots.contains("tooltip-panel"))
  assert_true(slots.contains("toast-root"))
  assert_true(slots.contains("select-trigger"))
  assert_true(slots.contains("select-panel"))
  assert_true(slots.contains("select-option"))
  assert_true(slots.contains("tree-root"))
  assert_true(slots.contains("tree-row"))
  assert_true(slots.contains("table-root"))
  assert_true(slots.contains("table-header"))
  assert_true(slots.contains("table-row"))
  tree.dispose()
}

///|
test "UiKitReactive Batch 3 combobox, command_palette, and empty_state delegate to @UiKit with zero empty labels" {
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "batch3-test",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _ : Unit) { ctx.set(()) },
    view=fn(_, _) {
      @UiKitReactive.comp_col(children=[
        @UiKit.combobox(
          [("alpha", "Alpha"), ("beta", "Beta")],
          selected="alpha",
          open=true,
        ),
        @UiKit.select_panel(
          [("alpha", "Alpha"), ("beta", "Beta")],
          selected_values=["alpha"],
          show_check=true,
        ),
        @UiKit.menu(
          [
            @UiKit.MenuItemSpec::new("new-file", "New File", shortcut="⌘N"),
            @UiKit.MenuItemSpec::new("open-file", "Open File"),
          ],
          open=true,
          subtitles=Map([("new-file", "Create a new MoonBit source file")]),
        ),
        @UiKit.command_palette(
          [
            @UiKit.MenuItemSpec::new("new-file", "New File", shortcut="⌘N"),
            @UiKit.MenuItemSpec::new("open-file", "Open File"),
          ],
          open=true,
        ),
        @UiKit.empty_state(
          title="Nothing here",
          detail="Add items to continue",
          icon=@UiKitReactive.comp_text("★"),
          action=@UiKit.button("Add Item", testid="b3-empty-act"),
          testid="b3-empty",
          title_testid="b3-empty-title",
          detail_testid="b3-empty-desc",
        ),
      ])
    },
  )
  let tree = @Ui.MountedTree::mount(comp, (), @Ui.RuntimeContext::new())
  let rendered = tree.render()
  assert_eq(count_empty_labels_rec(rendered), 0)
  let all_attrs : Array[(String, String)] = []
  collect_rendered_attrs_rec(rendered, all_attrs)
  let slots : Array[String] = all_attrs
    .iter()
    .filter_map(fn(a) { if a.0 == "data-slot" { Some(a.1) } else { None } })
    .collect()
  assert_true(slots.contains("select-panel"))
  assert_true(slots.contains("select-option"))
  assert_true(slots.contains("select-option-check"))
  assert_true(slots.contains("menu-panel"))
  assert_true(slots.contains("menu-item"))
  assert_true(slots.contains("menu-item-subtitle"))
  assert_true(slots.contains("kbd-root"))
  assert_true(slots.contains("empty-root"))
  assert_true(slots.contains("empty-title"))
  assert_true(slots.contains("empty-detail"))
  tree.dispose()
}
