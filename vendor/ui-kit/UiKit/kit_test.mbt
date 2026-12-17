///|
test "UiKit MVP components render with DesignSystemSpec classes and data-slot contracts" {
  assert_eq(@UiKit.version(), "0.7.33")
  let ds = @skins.apple_hig().design()
  let btn : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.button(
    "Save",
    design=ds,
    variant="primary",
    size="md",
    on_press="save",
  )
  match btn.to_vnode() {
    Element(tag~, attrs~, props~, events~, children~, ..) => {
      assert_eq(tag, "ui:row_button")
      assert_true(attrs.contains(("data-slot", "button-root")))
      assert_true(attrs.contains(("role", "button")))
      assert_true(props.contains(("chrome", Str("styled"))))
      assert_eq(events.length(), 1)
      match children[0] {
        Element(tag=ltag, props=lprops, ..) => {
          assert_eq(ltag, "ui:label")
          assert_true(lprops.contains(("text", Str("Save"))))
        }
        _ => fail("expected ui:label child")
      }
    }
    _ => fail("expected Element VNode")
  }

  let sw : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.switch_toggle(
    checked=true,
    design=@skins.cartridge().design(),
    label="Dark Mode",
    on_toggle="toggle",
  )
  match sw.to_vnode() {
    Element(tag~, attrs~, props~, ..) => {
      assert_eq(tag, "ui:row_button")
      assert_true(attrs.contains(("role", "switch")))
      assert_true(attrs.contains(("data-state", "checked")))
      assert_true(attrs.contains(("aria-checked", "true")))
      assert_true(props.contains(("checked", Bool(true))))
      assert_true(props.contains(("data_state", Str("checked"))))
    }
    _ => fail("expected switch Element")
  }

  assert_true(
    @UiKit.part_class(@tw.shadcn_design_system(), "badge.root.success-soft").contains(
      "bg-success-soft",
    ),
  )

  let ok_btn : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.button(
    "Approve",
    design=ds,
    variant="success",
  )
  match ok_btn.to_vnode() {
    Element(attrs~, ..) => {
      let mut cls = ""
      for pair in attrs {
        if pair.0 == "class" {
          cls = pair.1
        }
      }
      assert_true(cls.contains("bg-success"))
    }
    _ => fail("expected success button")
  }

  let soft_badge : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.badge(
    "Healthy",
    design=ds,
    tone="success-soft",
    dot=true,
  )
  match soft_badge.to_vnode() {
    Element(children~, ..) => assert_eq(children.length(), 2)
    _ => fail("expected dot + label inside badge")
  }

  let chk : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.checkbox(
    checked=true,
    label="Enforce WCAG contrast",
    design=ds,
  )
  match chk.to_vnode() {
    Element(tag~, attrs~, children~, ..) => {
      assert_eq(tag, "ui:row_button")
      assert_true(attrs.contains(("data-slot", "checkbox-root")))
      assert_eq(children.length(), 2)
    }
    _ => fail("expected checkbox row wrapper")
  }

  let tab_strip : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.tabs(
    [("tokens", "Tokens"), ("gallery", "Gallery")],
    active="gallery",
    design=@skins.material3().design(),
    on_select=fn(id) { id },
  )
  match tab_strip.to_vnode() {
    Element(tag~, attrs~, children~, ..) => {
      assert_eq(tag, "ui:hstack")
      assert_true(attrs.contains(("role", "tablist")))
      assert_eq(children.length(), 2)
    }
    _ => fail("expected tablist Element")
  }
}

///|
test "UiKit Tier 1 & Tier 2 components render across skins with ARIA & Presence contracts" {
  assert_eq(@UiKit.all_component_specs().length(), 74)
  assert_true(@UiKit.find_component_spec("Select") is Some(_))
  assert_true(
    @UiKit.component_catalog_json().stringify().contains("\"Dialog\""),
  )

  let ds = @skins.winui3().design()
  let fld : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.field(
    @UiKit.input(value="hello", placeholder="Type…", design=ds, on_input=fn(
      s,
    ) {
      s
    }),
    label="Prompt",
    hint="Enter a message",
    design=ds,
  )
  match fld.to_vnode() {
    Element(tag~, attrs~, children~, ..) => {
      assert_eq(tag, "ui:vstack")
      assert_true(attrs.contains(("data-slot", "field-root")))
      assert_eq(children.length(), 3)
      match children[1] {
        Element(tag=itag, ..) => assert_eq(itag, "ui:text_field")
        _ => fail("expected ui:text_field inside field")
      }
    }
    _ => fail("expected field Element")
  }

  let sld : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.slider(
    value=42.0,
    min=0.0,
    max=100.0,
    step=1.0,
    design=ds,
    label="Opacity",
    on_change=fn(v) { v.to_string() },
  )
  match sld.to_vnode() {
    Element(tag~, attrs~, props~, events~, ..) => {
      assert_eq(tag, "ui:slider")
      assert_true(attrs.contains(("role", "slider")))
      assert_true(attrs.contains(("aria-valuenow", "42")))
      assert_true(props.contains(("num_value", Num(42.0))))
      assert_eq(events.length(), 1)
    }
    _ => fail("expected slider Element")
  }

  let prog : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.progress(
    value=0.5,
    design=ds,
  )
  match prog.to_vnode() {
    Element(tag~, children~, ..) => {
      assert_eq(tag, "ui:vstack")
      match children[0] {
        Element(tag=ptag, props=pprops, ..) => {
          assert_eq(ptag, "ui:progress")
          assert_true(pprops.contains(("num_value", Num(0.5))))
        }
        _ => fail("expected ui:progress child")
      }
    }
    _ => fail("expected progress wrapper")
  }

  let sep : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.separator(design=ds)
  match sep.to_vnode() {
    Element(tag~, ..) => assert_eq(tag, "ui:divider")
    _ => fail("expected ui:divider")
  }

  let dlg : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.dialog(
    [
      @UiKit.callout(
        [@ui.ViewNode::text("Saved")],
        title="Done",
        tone="success",
        design=ds,
      ),
    ],
    open=true,
    phase=Starting,
    title="Settings",
    design=ds,
    on_dismiss="close",
  )
  match dlg.to_vnode() {
    Element(attrs~, children~, ..) => {
      assert_true(attrs.contains(("data-slot", "dialog-backdrop")))
      assert_true(attrs.contains(("data-starting", "true")))
      assert_eq(children.length(), 1)
    }
    _ => fail("expected dialog backdrop")
  }

  let sel : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.select(
    [("light", "Light"), ("dark", "Dark")],
    value="dark",
    open=true,
    highlighted="light",
    design=@skins.tokyo90s().design(),
    on_select=fn(v) { v },
  )
  match sel.to_vnode() {
    Element(children~, ..) => assert_eq(children.length(), 2)
    _ => fail("expected select root with trigger + listbox")
  }

  let acc : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.accordion(
    [
      {
        id: "a",
        title: "Colors",
        open: true,
        body: @UiKit.kbd("⌘K", design=ds),
      },
    ],
    design=ds,
    on_toggle=fn(id) { id },
  )
  match acc.to_vnode() {
    Element(attrs~, children~, ..) => {
      assert_true(attrs.contains(("data-slot", "accordion-root")))
      assert_eq(children.length(), 1)
    }
    _ => fail("expected accordion")
  }
}

///|
test "UiKit Tier 3 workbench components render cleanly" {
  let ds = @skins.material3().design()
  let tbl : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.data_table(
    [{ id: "name", label: "Name", }],
    [{ id: "r1", cells: ["Button"], }],
    selected_id="r1",
    design=ds,
  )
  match tbl.to_vnode() {
    Element(attrs~, children~, ..) => {
      assert_true(attrs.contains(("role", "table")))
      assert_eq(children.length(), 2)
    }
    _ => fail("expected table")
  }
  let tree : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.tree_view(
    [
      {
        id: "root",
        label: "UiKit",
        depth: 0,
        has_children: true,
        expanded: true,
      },
    ],
    selected_id="root",
    design=ds,
  )
  match tree.to_vnode() {
    Element(attrs~, children~, ..) => {
      assert_true(attrs.contains(("role", "tree")))
      assert_eq(children.length(), 1)
    }
    _ => fail("expected tree")
  }
  let shell : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.sidebar_shell(
    [{ title: "Nav", items: [("a", "Overview")], }],
    @UiKit.empty_state(title="Nothing here", detail="Add items", design=ds),
    active_id="a",
    design=ds,
  )
  match shell.to_vnode() {
    Element(attrs~, children~, ..) => {
      assert_true(attrs.contains(("data-slot", "sidebar-shell")))
      assert_eq(children.length(), 2)
    }
    _ => fail("expected sidebar shell")
  }
}

///|
test "UiKit 0.4.2 toggle_group fill and select chevron" {
  let ds = @skins.default_skin().design()
  let tg : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.toggle_group(
    [("light", "Light"), ("dark", "Dark")],
    active="light",
    fill=true,
    design=ds,
  )
  match tg.to_vnode() {
    Element(children~, ..) => {
      assert_eq(children.length(), 2)
      match children[0] {
        Element(attrs~, ..) => {
          let cls = attrs
            .iter()
            .filter_map(fn(p) { if p.0 == "class" { Some(p.1) } else { None } })
            .next()
            .unwrap_or("")
          assert_true(cls.contains("flex-1"))
        }
        _ => fail("expected toggle item element")
      }
    }
    _ => fail("expected toggle_group root")
  }
  let sel : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.select(
    [("us", "US East")],
    value="us",
    open=false,
    design=ds,
  )
  match sel.to_vnode() {
    Element(children~, ..) =>
      match children[0] {
        Element(children=trig_children, ..) => {
          assert_eq(trig_children.length(), 2)
          match trig_children[1] {
            Element(attrs~, ..) =>
              assert_true(attrs.contains(("data-slot", "select-chevron")))
            _ => fail("expected chevron element")
          }
        }
        _ => fail("expected select trigger element")
      }
    _ => fail("expected select wrapper")
  }
}

///|
test "UiKit 0.4.11 signature button/badge/glass recipes and testid/trailing forwarding" {
  let ds = @skins.tokyo90s().design()
  let icon_btn : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.button(
    "+",
    design=ds,
    variant="primary",
    size="icon",
    trailing="↗",
    label_class="font-mono",
    testid="btn-plus",
  )
  match icon_btn.to_vnode() {
    Element(attrs~, props~, children~, ..) => {
      assert_true(attrs.contains(("data-testid", "btn-plus")))
      assert_true(props.contains(("testid", Str("btn-plus"))))
      let cls = attrs
        .iter()
        .filter_map(fn(p) { if p.0 == "class" { Some(p.1) } else { None } })
        .next()
        .unwrap_or("")
      assert_true(cls.contains("w-9"))
      assert_true(cls.contains("h-9"))
      assert_true(cls.contains("--color-primary-edge"))
      assert_true(cls.contains("hover:[translate:var(--lift-x)_var(--lift-y)]"))
      assert_eq(children.length(), 2)
      match children[1] {
        Element(attrs=tattrs, ..) => {
          assert_true(tattrs.contains(("data-slot", "button-trailing")))
          let tcls = tattrs
            .iter()
            .filter_map(fn(p) { if p.0 == "class" { Some(p.1) } else { None } })
            .next()
            .unwrap_or("")
          assert_true(tcls.contains("font-mono"))
          assert_true(tcls.contains("--label-case"))
        }
        _ => fail("expected trailing element")
      }
    }
    _ => fail("expected icon button element")
  }

  let dis_btn : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.button(
    "Disabled",
    design=ds,
    disabled=true,
  )
  match dis_btn.to_vnode() {
    Element(attrs~, ..) => {
      let cls = attrs
        .iter()
        .filter_map(fn(p) { if p.0 == "class" { Some(p.1) } else { None } })
        .next()
        .unwrap_or("")
      assert_true(!cls.contains("--lift-x"))
    }
    _ => fail("expected disabled button element")
  }

  let b : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.badge(
    "Info",
    design=ds,
    tone="info",
    label_class="tracking-tight",
    testid="badge-info",
  )
  match b.to_vnode() {
    Element(attrs~, ..) => {
      assert_true(attrs.contains(("data-testid", "badge-info")))
      let cls = attrs
        .iter()
        .filter_map(fn(p) { if p.0 == "class" { Some(p.1) } else { None } })
        .next()
        .unwrap_or("")
      assert_true(cls.contains("--color-info-edge"))
    }
    _ => fail("expected badge element")
  }

  let c : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.card([], design=ds)
  match c.to_vnode() {
    Element(attrs~, ..) => {
      let cls = attrs
        .iter()
        .filter_map(fn(p) { if p.0 == "class" { Some(p.1) } else { None } })
        .next()
        .unwrap_or("")
      assert_true(cls.contains("[backdrop-filter:var(--surface-backdrop)]"))
    }
    _ => fail("expected card element")
  }

  let hdr : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.nav_header_bar(
    title="Inspector",
    subtitle="Detail",
    can_back=true,
    back_testid="nav-back-btn",
    on_back="pop",
    testid="nav-hdr",
  )
  match hdr.to_vnode() {
    Element(attrs~, children~, ..) => {
      assert_true(attrs.contains(("data-testid", "nav-hdr")))
      assert_eq(children.length(), 2)
    }
    _ => fail("expected nav header element")
  }

  let tbar : @ui.ViewNode[String, @ui.NoEnv] = @UiKit.nav_tabs_bar(
    [("home", "Home"), ("settings", "Settings")],
    active="home",
    placement="bottom",
    on_change=fn(v) { "tab:" + v },
    testid="nav-tabs",
  )
  match tbar.to_vnode() {
    Element(attrs~, children~, ..) => {
      assert_true(attrs.contains(("data-testid", "nav-tabs")))
      let cls = attrs
        .iter()
        .filter_map(fn(p) { if p.0 == "class" { Some(p.1) } else { None } })
        .next()
        .unwrap_or("")
      assert_true(cls.contains("border-t"))
      assert_eq(children.length(), 1)
    }
    _ => fail("expected nav tabs bar element")
  }
}
