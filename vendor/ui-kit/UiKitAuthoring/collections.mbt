///|
/// Collection, command, and data-presentation typed registry entries (Phase B):
/// `Combobox`, `CommandPalette`, `DataTable`, and `TreeView`.

// =============================================================================
// Shared Select / Menu list builders inside UiKitAuthoring
// =============================================================================

///|
fn render_select_listbox(
  design : @tw.DesignSystemSpec,
  options : Array[(String, String)],
  value~ : String = "",
  selected_values~ : Array[String] = [],
  highlighted~ : String = "",
  disabled_values~ : Array[String] = [],
  show_check~ : Bool = false,
  panel_part_key~ : String = "select.panel",
  on_select~ : (String) -> Unit,
  extra_class~ : String = "",
  option_extra_class~ : String = "",
  option_testid_prefix~ : String = "",
  testid? : String,
) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
  let panel_cls = @skin.part_class(design, panel_part_key, extra=extra_class)
  let opt_cls = @skin.part_class(
    design,
    "select.option",
    extra=option_extra_class,
  )
  let opt_text_cls = @skin.part_class(design, "select.optionText")
  let opt_sel_cls = @skin.part_class(design, "select.optionTextSelected")
  let nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
  for opt in options {
    let (opt_id, opt_lbl) = opt
    let is_dis = disabled_values.contains(opt_id)
    let is_sel = (!value.is_empty() && opt_id == value) ||
      selected_values.contains(opt_id)
    let is_hi = !highlighted.is_empty() && opt_id == highlighted
    let state = if is_dis {
      "disabled"
    } else if is_sel {
      "selected"
    } else if is_hi {
      "highlighted"
    } else {
      "idle"
    }
    let opt_tid = if option_testid_prefix.is_empty() {
      None
    } else {
      Some(option_testid_prefix + opt_id)
    }
    let mut row = slot_el(
      "ui:row_button",
      "select-option",
      opt_cls,
      role="option",
      state~,
      disabled=is_dis,
      testid?=opt_tid,
      key=opt_id,
    ).attr("aria-selected", if is_sel { "true" } else { "false" })
    if is_hi {
      row = row.attr("data-highlighted", "true")
    }
    if !is_dis {
      let picked = opt_id
      row = row.on_ex("click", fn(_) {
        on_select(picked)
        None
      })
    }
    let kids : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [
      slot_el(
        "ui:label",
        "select-option-label",
        if is_sel {
          opt_sel_cls
        } else {
          opt_text_cls
        },
      )
      .prop_str("text", opt_lbl)
      .text_child(opt_lbl),
    ]
    if show_check && is_sel {
      kids.push(
        slot_el("ui:label", "select-option-check", "text-[11px] text-primary")
        .prop_str("text", "✓")
        .text_child("✓"),
      )
    }
    nodes.push(row.children(kids))
  }
  slot_el("ui:vstack", "select-panel", panel_cls, role="listbox", testid?).children(
    nodes,
  )
}

///|
fn render_command_menu(
  design : @tw.DesignSystemSpec,
  items : Array[@behaviors.CommandItem],
  highlighted_id : String,
  on_select : (@behaviors.CommandItem) -> Unit,
  extra_class~ : String = "",
  item_extra_class~ : String = "",
  item_testid_prefix~ : String = "",
) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
  let root_cls = @skin.part_class(design, "menu.root", extra=extra_class)
  let item_cls = @skin.part_class(design, "menu.item", extra=item_extra_class)
  let lbl_cls = @skin.part_class(design, "menu.itemLabel")
  let sub_cls = @skin.part_class(design, "select.optionText")
  let nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
  for it in items {
    let is_hi = !highlighted_id.is_empty() && it.id == highlighted_id
    let state = if it.disabled {
      "disabled"
    } else if is_hi {
      "highlighted"
    } else {
      "idle"
    }
    let item_tid = if item_testid_prefix.is_empty() {
      None
    } else {
      Some(item_testid_prefix + it.id)
    }
    let mut row = slot_el(
      "ui:row_button",
      "menu-item",
      item_cls,
      role="menuitem",
      state~,
      disabled=it.disabled,
      testid?=item_tid,
      key=it.id,
    )
    if !it.disabled {
      let chosen = it
      row = row.on_ex("click", fn(_) {
        on_select(chosen)
        None
      })
    }
    let title_col_kids : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [
      slot_el("ui:label", "menu-item-label", lbl_cls)
      .prop_str("text", it.title)
      .text_child(it.title),
    ]
    if !it.subtitle.is_empty() {
      title_col_kids.push(
        slot_el("ui:label", "menu-item-subtitle", "text-[11px] " + sub_cls)
        .prop_str("text", it.subtitle)
        .text_child(it.subtitle),
      )
    }
    let row_kids : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [
      plain_col(children=title_col_kids),
    ]
    if !it.shortcut.is_empty() {
      row_kids.push(
        slot_el(
          "ui:label", "menu-item-shortcut", "text-[11px] font-mono text-muted-foreground",
        )
        .prop_str("text", it.shortcut)
        .text_child(it.shortcut),
      )
    }
    nodes.push(row.children(row_kids))
  }
  slot_el("ui:vstack", "menu-root", root_cls, role="menu", state="open").children(
    nodes,
  )
}

// =============================================================================
// Combobox
// =============================================================================

///|
pub(all) struct ComboboxProps {
  state : @behaviors.ComboboxState?
  options : Array[(String, String)]
  query : String
  placeholder : String
  open : Bool
  selected : String
  on_query : ((String) -> Unit)?
  on_select : ((String) -> Unit)?
  extra_class : String
  id : String
  testid : String
}

///|
pub let combobox_props_key : @Ui.SlotKey[ComboboxProps] = @Ui.SlotKey::new()

///|
fn combobox_props_eq(a : ComboboxProps, b : ComboboxProps) -> Bool {
  let st_eq = match (a.state, b.state) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  st_eq &&
  a.options == b.options &&
  a.query == b.query &&
  a.placeholder == b.placeholder &&
  a.open == b.open &&
  a.selected == b.selected &&
  a.extra_class == b.extra_class &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn combobox_setup(
  _env : KitEnv,
  props_of : () -> ComboboxProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, ComboboxProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let graph = @Reactive.Graph::default_graph()
  let rev = graph.signal(0)
  let init = props_of()
  let open_sig = graph.signal(
    match init.state {
      Some(st) => st.open
      None => init.open
    },
  )
  registrar.register(
    AgentHooks::new(
      state=fn() {
        let p = props_of()
        match p.state {
          Some(st) =>
            Map([
              ("query", Json::string(st.query)),
              ("open", Json::boolean(open_sig.peek())),
              ("selected", Json::array(st.selected.map(Json::string))),
            ])
          None =>
            Map([
              ("query", Json::string(p.query)),
              ("open", Json::boolean(p.open)),
              ("selected", Json::string(p.selected)),
            ])
        }
      },
      invoke=fn(action, payload, _source) {
        let p = props_of()
        match action {
          "set_value" =>
            match payload {
              String(q) => {
                match p.state {
                  Some(st) => {
                    st.set_query(q)
                    ignore(open_sig.set(true))
                    ignore(rev.set(rev.peek() + 1))
                  }
                  None => ()
                }
                match p.on_query {
                  Some(cb) => cb(q)
                  None => ()
                }
                Ok(Json::string(q))
              }
              _ => InvalidAction("set_value expects string query")
            }
          "clear" => {
            match p.state {
              Some(st) => {
                st.set_query("")
                ignore(rev.set(rev.peek() + 1))
              }
              None => ()
            }
            match p.on_query {
              Some(cb) => cb("")
              None => ()
            }
            Ok(Json::string(""))
          }
          "select" =>
            match payload {
              String(val) => {
                match p.state {
                  Some(st) => {
                    ignore(st.toggle_value(val))
                    ignore(open_sig.set(st.open))
                    ignore(rev.set(rev.peek() + 1))
                  }
                  None => ()
                }
                match p.on_select {
                  Some(cb) => cb(val)
                  None => ()
                }
                Ok(Json::string(val))
              }
              _ => InvalidAction("select expects string option value")
            }
          "open" => {
            match p.state {
              Some(st) => st.set_open(true)
              None => ()
            }
            ignore(open_sig.set(true))
            Ok(Json::null())
          }
          "close" => {
            match p.state {
              Some(st) => st.set_open(false)
              None => ()
            }
            ignore(open_sig.set(false))
            Ok(Json::null())
          }
          _ => InvalidAction("unsupported Combobox action: " + action)
        }
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    match p.state {
      Some(st) => {
        let _ = rev.get()
        let is_open = open_sig.get()
        let combo_id = if eff_id.is_empty() { "kit-combobox" } else { eff_id }
        let inp = slot_el(
            "ui:text_field",
            "input-root",
            @skin.part_class(
              design,
              "input.root",
              extra="flex-1 min-w-0 h-[24px] px-0 border-0 bg-transparent shadow-none text-[12px] text-foreground",
            ),
            role="textbox",
            testid="\{combo_id}-input",
          )
          .attr("type", "search")
          .prop_str("value", st.query)
          .prop_str("placeholder", p.placeholder)
          .attr("placeholder", p.placeholder)
          .dyn_attr("ui_prop:value", fn() {
            let _ = rev.get()
            match props_of().state {
              Some(s) => s.query
              None => ""
            }
          })
          .on_ex("input", fn(ev) {
            let cur_p = props_of()
            let v = ev.value()
            match cur_p.state {
              Some(s) => s.set_query(v)
              None => ()
            }
            ignore(open_sig.set(true))
            ignore(rev.set(rev.peek() + 1))
            match cur_p.on_query {
              Some(cb) => cb(v)
              None => ()
            }
            None
          })
          .on_ex("submit", fn(_) {
            let cur_p = props_of()
            match cur_p.state {
              Some(s) =>
                match s.commit_highlighted() {
                  Some(v) => {
                    ignore(open_sig.set(s.open))
                    ignore(rev.set(rev.peek() + 1))
                    match cur_p.on_select {
                      Some(cb) => cb(v)
                      None => ()
                    }
                  }
                  None => ()
                }
              None => ()
            }
            None
          })
          .to_node()
        let toggle_btn = with_identity(
            @Ui.ViewBuilder::make("ui:pressable"),
            "\{combo_id}-toggle",
          )
          .attr("role", "button")
          .prop_str("class", "px-1.5 py-0.5 rounded-[4px] hover:bg-hover")
          .on_ex("click", fn(_) {
            let next = !open_sig.peek()
            match props_of().state {
              Some(s) => s.set_open(next)
              None => ()
            }
            ignore(open_sig.set(next))
            None
          })
          .children([text_el("▾", class="text-[12px] text-muted-foreground")])
        let trigger_row = plain_row(
          id="\{combo_id}-box",
          class=@skin.part_class(
            design,
            "combobox.field",
            extra="h-[32px] min-w-[200px] px-2.5 gap-2 self-start",
          ),
          children=[inp, toggle_btn],
        )
        let children : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [trigger_row]
        if is_open {
          let filtered = st.filtered_options()
          let popup_node = if filtered.is_empty() {
            plain_col(
              id="\{combo_id}-popup",
              class=@skin.part_class(design, "combobox.panel", extra="max-h-56"),
              children=[
                text_el(
                  "No matches.",
                  class="text-[12px] p-2 text-muted-foreground",
                ),
              ],
            )
          } else {
            let pairs : Array[(String, String)] = []
            let disabled_values : Array[String] = []
            for pair in filtered {
              let opt = pair.0
              pairs.push((opt.value, opt.label))
              if opt.disabled {
                disabled_values.push(opt.value)
              }
            }
            render_select_listbox(
              design,
              pairs,
              selected_values=st.selected,
              disabled_values~,
              show_check=true,
              panel_part_key="combobox.panel",
              on_select=fn(val) {
                let cur_p = props_of()
                match cur_p.state {
                  Some(s) => {
                    ignore(s.toggle_value(val))
                    ignore(open_sig.set(s.open))
                    ignore(rev.set(rev.peek() + 1))
                  }
                  None => ()
                }
                match cur_p.on_select {
                  Some(cb) => cb(val)
                  None => ()
                }
              },
              extra_class="max-h-56",
              option_extra_class="justify-between px-2.5",
              option_testid_prefix="\{combo_id}-opt-",
              testid="\{combo_id}-popup",
            )
          }
          children.push(
            overlay_popover(popup_node, "\{combo_id}-overlay", fn() {
              match props_of().state {
                Some(s) => s.set_open(false)
                None => ()
              }
              ignore(open_sig.set(false))
            }),
          )
        }
        plain_col(children~)
      }
      None => {
        let q = p.query.trim().to_owned().to_lower()
        let filtered : Array[(String, String)] = []
        for opt in p.options {
          if q.is_empty() || opt.1.to_lower().contains(q) {
            filtered.push(opt)
          }
        }
        let tid = if eff_id.is_empty() { None } else { Some(eff_id) }
        let inp_cls = @skin.part_class(
          design,
          "input.root",
          extra=p.extra_class,
        )
        let mut inp = slot_el(
            "ui:text_field",
            "input-root",
            inp_cls,
            role="textbox",
            testid?=tid,
          )
          .attr("type", "search")
          .attr("value", p.query)
          .prop_str("value", p.query)
        if !p.placeholder.is_empty() {
          inp = inp
            .attr("placeholder", p.placeholder)
            .prop_str("placeholder", p.placeholder)
        }
        inp = inp.on_ex("input", fn(ev) {
          match props_of().on_query {
            Some(cb) => cb(ev.value())
            None => ()
          }
          None
        })
        let rows : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [inp.to_node()]
        if p.open {
          rows.push(
            render_select_listbox(
              design,
              filtered,
              value=p.selected,
              panel_part_key="combobox.panel",
              on_select=fn(val) {
                match props_of().on_select {
                  Some(cb) => cb(val)
                  None => ()
                }
              },
            ),
          )
        }
        @Ui.ViewBuilder::make("ui:vstack")
        .attr("class", "flex-col gap-1")
        .prop_str("class", "flex-col gap-1")
        .children(rows)
      }
    }
  }
}

///|
pub fn combobox_def() -> ComponentDef[ComboboxProps] {
  define_component_with_key(
    @spec.combobox_spec(),
    combobox_setup,
    combobox_props_key,
    impls=[Styled],
    props_eq=combobox_props_eq,
    cache_view=true,
  )
}

///|
/// Render a filterable `Combobox` from either a `ComboboxState` or stateless `options`+`query`.
pub fn[PProps, Msg, R] combobox(
  h : @Ui.ViewCtx[PProps],
  state? : @behaviors.ComboboxState,
  options~ : Array[(String, String)] = [],
  query~ : String = "",
  placeholder~ : String = "Search…",
  open~ : Bool = false,
  selected~ : String = "",
  on_query? : (String) -> Unit,
  on_select? : (String) -> Unit,
  class~ : String = "",
  id~ : String = "",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : ComboboxProps = {
    state,
    options,
    query,
    placeholder,
    open,
    selected,
    on_query,
    on_select,
    extra_class: class,
    id,
    testid,
  }
  mount_builtin(h, "Combobox", combobox_props_key, props, key?)
}

// =============================================================================
// CommandPalette
// =============================================================================

///|
pub(all) struct CommandPaletteProps {
  state : @behaviors.CommandPaletteState?
  open : Bool
  open_sig : @Reactive.Signal[Bool]?
  commands : Array[@behaviors.CommandItem]
  query : String
  placeholder : String
  highlighted : String
  on_query : ((String) -> Unit)?
  on_select : ((String) -> Unit)?
  on_execute : ((@behaviors.CommandItem) -> Unit)?
  on_dismiss : (() -> Unit)?
  extra_class : String
  id : String
  testid : String
}

///|
pub let command_palette_props_key : @Ui.SlotKey[CommandPaletteProps] = @Ui.SlotKey::new()

///|
fn command_palette_props_eq(
  a : CommandPaletteProps,
  b : CommandPaletteProps,
) -> Bool {
  let st_eq = match (a.state, b.state) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  let sig_eq = match (a.open_sig, b.open_sig) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  let same_cmds = if a.commands.length() != b.commands.length() {
    false
  } else {
    let mut ok = true
    for i in 0..<a.commands.length() {
      if a.commands[i].id != b.commands[i].id ||
        a.commands[i].title != b.commands[i].title ||
        a.commands[i].disabled != b.commands[i].disabled {
        ok = false
        break
      }
    }
    ok
  }
  st_eq &&
  a.open == b.open &&
  sig_eq &&
  same_cmds &&
  a.query == b.query &&
  a.placeholder == b.placeholder &&
  a.highlighted == b.highlighted &&
  a.extra_class == b.extra_class &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn command_palette_setup(
  _env : KitEnv,
  props_of : () -> CommandPaletteProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, CommandPaletteProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let graph = @Reactive.Graph::default_graph()
  let init = props_of()
  let query_sig = graph.signal(
    match init.state {
      Some(st) => st.query
      None => init.query
    },
  )
  let current_open = fn() -> Bool {
    let p = props_of()
    match p.open_sig {
      Some(s) => s.peek()
      None => p.open
    }
  }
  let current_query = fn() -> String {
    let p = props_of()
    match p.state {
      Some(_) => query_sig.peek()
      None => p.query
    }
  }
  registrar.register(
    AgentHooks::new(
      state=fn() {
        Map([
          ("open", Json::boolean(current_open())),
          ("query", Json::string(current_query())),
        ])
      },
      invoke=fn(action, payload, _source) {
        let p = props_of()
        match action {
          "open" => {
            match p.open_sig {
              Some(s) => ignore(s.set(true))
              None => ()
            }
            Ok(Json::null())
          }
          "close" | "dismiss" => {
            match p.open_sig {
              Some(s) => ignore(s.set(false))
              None => ()
            }
            match p.on_dismiss {
              Some(cb) => cb()
              None => ()
            }
            Ok(Json::null())
          }
          "set_value" =>
            match payload {
              String(q) => {
                ignore(query_sig.set(q))
                match p.state {
                  Some(st) => st.set_query(q)
                  None => ()
                }
                match p.on_query {
                  Some(cb) => cb(q)
                  None => ()
                }
                Ok(Json::string(q))
              }
              _ => InvalidAction("set_value expects string query")
            }
          _ => InvalidAction("unsupported CommandPalette action: " + action)
        }
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    let is_open = match p.open_sig {
      Some(s) => s.get()
      None => p.open
    }
    if !is_open {
      return @Ui.ViewNode::empty()
    }
    match p.state {
      Some(st) => {
        let q = query_sig.get()
        st.set_query(q)
        let filtered = st.filter_commands()
        let cmd_id = if eff_id.is_empty() {
          "kit-command-palette"
        } else {
          eff_id
        }
        let list_node : @Ui.ViewNode[Silent, @Ui.NoEnv] = if filtered.is_empty() {
          text_el(
            "No matching commands.",
            class="text-[12px] p-2 text-muted-foreground",
          )
        } else {
          let menu_items : Array[@behaviors.CommandItem] = []
          let mut hi_id = ""
          for i in 0..<filtered.length() {
            let it = filtered[i].item
            menu_items.push(it)
            if i == st.highlighted {
              hi_id = it.id
            }
          }
          @Ui.ViewBuilder::make("ui:scroll")
          .prop_str(
            "class",
            @skin.part_class(
              design,
              "command.list",
              extra="w-full max-h-72 gap-1",
            ),
          )
          .children([
            render_command_menu(
              design,
              menu_items,
              hi_id,
              fn(it) {
                let cur_p = props_of()
                match cur_p.state {
                  Some(s) => s.record_recent(it.id)
                  None => ()
                }
                match cur_p.open_sig {
                  Some(s) => ignore(s.set(false))
                  None => ()
                }
                match cur_p.on_execute {
                  Some(cb) => cb(it)
                  None => ()
                }
                match cur_p.on_select {
                  Some(cb) => cb(it.id)
                  None => ()
                }
              },
              extra_class="w-full border-0 shadow-none p-0 bg-transparent",
              item_extra_class="w-full justify-between px-3 py-2",
              item_testid_prefix="\{cmd_id}-item-",
            ),
          ])
        }
        let sep_cls = @skin.part_class(
          design,
          "separator.root",
          extra="shrink-0",
        )
        let inp = slot_el(
            "ui:text_field",
            "input-root",
            @skin.part_class(design, "input.root", extra="h-9 text-sm"),
            role="textbox",
            testid="\{cmd_id}-input",
          )
          .prop_str("value", q)
          .prop_str("placeholder", p.placeholder)
          .attr("placeholder", p.placeholder)
          .on_ex("input", fn(ev) {
            let v = ev.value()
            ignore(query_sig.set(v))
            match props_of().on_query {
              Some(cb) => cb(v)
              None => ()
            }
            None
          })
          .on_ex("submit", fn(_) {
            let cur_p = props_of()
            match cur_p.state {
              Some(s) =>
                match s.execute_highlighted() {
                  Some(it) => {
                    match cur_p.open_sig {
                      Some(os) => ignore(os.set(false))
                      None => ()
                    }
                    match cur_p.on_execute {
                      Some(cb) => cb(it)
                      None => ()
                    }
                    match cur_p.on_select {
                      Some(cb) => cb(it.id)
                      None => ()
                    }
                  }
                  None => ()
                }
              None => ()
            }
            None
          })
          .to_node()
        with_identity(@Ui.ViewBuilder::make("ui:vstack"), cmd_id)
        .attr("role", "dialog")
        .prop_str(
          "class",
          @skin.part_class(design, "command.panel", extra="w-96"),
        )
        .children([
          inp,
          slot_el("ui:vstack", "separator-root", sep_cls, role="separator").to_node(),
          list_node,
        ])
      }
      None => {
        let q = p.query.trim().to_owned().to_lower()
        let filtered : Array[@behaviors.CommandItem] = []
        for cmd in p.commands {
          if q.is_empty() || cmd.title.to_lower().contains(q) {
            filtered.push(cmd)
          }
        }
        let tid = if eff_id.is_empty() { None } else { Some(eff_id) }
        let panel_cls = @skin.part_class(
          design,
          "command.panel",
          extra=p.extra_class,
        )
        let list_cls = @skin.part_class(design, "command.list")
        let inp = slot_el(
            "ui:text_field",
            "input-root",
            @skin.part_class(design, "input.root"),
            role="textbox",
          )
          .attr("type", "search")
          .prop_str("value", p.query)
          .prop_str("placeholder", p.placeholder)
          .attr("placeholder", p.placeholder)
          .on_ex("input", fn(ev) {
            match props_of().on_query {
              Some(cb) => cb(ev.value())
              None => ()
            }
            None
          })
          .to_node()
        let panel = slot_el("ui:vstack", "command-panel", panel_cls).children([
          inp,
          slot_el("ui:vstack", "command-list", list_cls).children([
            render_command_menu(design, filtered, p.highlighted, fn(it) {
              let cur_p = props_of()
              match cur_p.open_sig {
                Some(os) => ignore(os.set(false))
                None => ()
              }
              match cur_p.on_select {
                Some(cb) => cb(it.id)
                None => ()
              }
            }),
          ]),
        ])
        let backdrop_cls = @skin.part_class(design, "dialog.backdrop")
        let dialog_cls = @skin.part_class(design, "dialog.panel")
        let dismiss_fn = fn() {
          let cur_p = props_of()
          match cur_p.open_sig {
            Some(os) => ignore(os.set(false))
            None => ()
          }
          match cur_p.on_dismiss {
            Some(cb) => cb()
            None => ()
          }
        }
        let backdrop = slot_el(
            "ui:row_button",
            "dialog-backdrop",
            backdrop_cls,
            state="open",
            testid?=tid,
          )
          .attr("data-open", "true")
          .on_ex("click", fn(_) {
            dismiss_fn()
            None
          })
        let dialog_panel = slot_el(
            "ui:vstack",
            "dialog-panel",
            dialog_cls,
            role="dialog",
            state="open",
          )
          .attr("aria-modal", "true")
          .attr("data-open", "true")
          .on_ex("click", fn(_) { None })
          .on_ex("keydown", fn(ev) {
            if ev.key() == "Escape" {
              dismiss_fn()
            }
            None
          })
          .children([panel])
        backdrop.children([dialog_panel])
      }
    }
  }
}

///|
pub fn command_palette_def() -> ComponentDef[CommandPaletteProps] {
  define_component_with_key(
    @spec.command_palette_spec(),
    command_palette_setup,
    command_palette_props_key,
    impls=[Styled],
    props_eq=command_palette_props_eq,
    cache_view=true,
  )
}

///|
/// Render a `CommandPalette` overlay driven by `CommandPaletteState` or static commands.
pub fn[PProps, Msg, R] command_palette(
  h : @Ui.ViewCtx[PProps],
  state? : @behaviors.CommandPaletteState,
  open~ : Bool = false,
  open_sig? : @Reactive.Signal[Bool],
  commands~ : Array[@behaviors.CommandItem] = [],
  query~ : String = "",
  placeholder~ : String = "Type a command…",
  highlighted~ : String = "",
  on_query? : (String) -> Unit,
  on_select? : (String) -> Unit,
  on_execute? : (@behaviors.CommandItem) -> Unit,
  on_dismiss? : () -> Unit,
  class~ : String = "",
  id~ : String = "",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : CommandPaletteProps = {
    state,
    open,
    open_sig,
    commands,
    query,
    placeholder,
    highlighted,
    on_query,
    on_select,
    on_execute,
    on_dismiss,
    extra_class: class,
    id,
    testid,
  }
  mount_builtin(h, "CommandPalette", command_palette_props_key, props, key?)
}

// =============================================================================
// DataTable
// =============================================================================

///|
pub(all) struct DataTableProps {
  columns : Array[(String, String)]
  rows : Array[@behaviors.DataTableRow]
  table_columns : @behaviors.TableColumns?
  rows_fn : (() -> Array[@behaviors.DataTableRow])?
  selection : @behaviors.TableSelectionState?
  selected_id : String
  sort_column : String
  sort_dir : String
  row_height : Double?
  viewport_height : Double?
  on_sort : ((String) -> Unit)?
  on_sort_dir : ((String?, @behaviors.SortDir?) -> Unit)?
  on_select : ((String) -> Unit)?
  on_row_click : ((Int32, @behaviors.DataTableRow) -> Unit)?
  extra_class : String
  id : String
  testid : String
}

///|
pub let data_table_props_key : @Ui.SlotKey[DataTableProps] = @Ui.SlotKey::new()

///|
fn data_table_props_eq(a : DataTableProps, b : DataTableProps) -> Bool {
  match (a.rows_fn, b.rows_fn) {
    (Some(_), _) | (_, Some(_)) => return false
    (None, None) => ()
  }
  let tc_eq = match (a.table_columns, b.table_columns) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  let sel_eq = match (a.selection, b.selection) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  tc_eq &&
  sel_eq &&
  a.columns == b.columns &&
  a.rows == b.rows &&
  a.selected_id == b.selected_id &&
  a.sort_column == b.sort_column &&
  a.sort_dir == b.sort_dir &&
  a.row_height == b.row_height &&
  a.viewport_height == b.viewport_height &&
  a.extra_class == b.extra_class &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn data_table_setup(
  _env : KitEnv,
  props_of : () -> DataTableProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, DataTableProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let graph = @Reactive.Graph::default_graph()
  let rev = graph.signal(0)
  let init = props_of()
  let fallback_sel = match init.selection {
    Some(s) => s
    None => @behaviors.TableSelectionState::new(mode=@behaviors.Row)
  }
  registrar.register(
    AgentHooks::new(
      state=fn() {
        let p = props_of()
        Map([
          ("selected_id", Json::string(p.selected_id)),
          ("sort_column", Json::string(p.sort_column)),
          ("sort_dir", Json::string(p.sort_dir)),
        ])
      },
      invoke=fn(action, payload, _source) {
        let p = props_of()
        match action {
          "select" =>
            match payload {
              String(row_id) => {
                match p.on_select {
                  Some(cb) => cb(row_id)
                  None => ()
                }
                Ok(Json::string(row_id))
              }
              _ => InvalidAction("select expects row id string")
            }
          _ => InvalidAction("unsupported DataTable action: " + action)
        }
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    let tid = if eff_id.is_empty() { None } else { Some(eff_id) }
    let _ = rev.get()
    let (eff_cols, eff_rows, eff_sel_ids, eff_sort_col, eff_sort_dir) : (
      Array[(String, String)],
      Array[@behaviors.DataTableRow],
      Array[String],
      String,
      String,
    ) = match p.table_columns {
      Some(columns) => {
        let sel_state = p.selection.unwrap_or(fallback_sel)
        let order = columns.display_order()
        let raw_rows = match p.rows_fn {
          Some(f) => f().copy()
          None => p.rows.copy()
        }
        match (columns.sort_key, columns.sort_dir) {
          (Some(sk), Some(sd)) => {
            let mut sort_col = -1
            for i in 0..<columns.specs.length() {
              if columns.specs[i].key == sk {
                sort_col = i
                break
              }
            }
            if sort_col >= 0 {
              raw_rows.sort_by(fn(a, b) {
                let sa = if sort_col < a.cells.length() {
                  a.cells[sort_col]
                } else {
                  ""
                }
                let sb = if sort_col < b.cells.length() {
                  b.cells[sort_col]
                } else {
                  ""
                }
                let cmp = sa.compare(sb)
                match sd {
                  @behaviors.Asc => cmp
                  @behaviors.Desc => -cmp
                }
              })
            }
          }
          _ => ()
        }
        sel_state.set_dimensions(raw_rows.length(), columns.len())
        let kit_cols : Array[(String, String)] = []
        for def_i in order {
          let spec = columns.specs[def_i]
          kit_cols.push((spec.key, spec.label))
        }
        let kit_rows : Array[@behaviors.DataTableRow] = []
        let selected_ids : Array[String] = []
        for r_idx in 0..<raw_rows.length() {
          let row_data = raw_rows[r_idx]
          let reordered : Array[String] = []
          for disp in 0..<order.length() {
            let def_i = order[disp]
            reordered.push(
              if def_i < row_data.cells.length() {
                row_data.cells[def_i]
              } else {
                ""
              },
            )
          }
          kit_rows.push({ id: row_data.id, cells: reordered, })
          if sel_state.is_row_selected(r_idx) {
            selected_ids.push(row_data.id)
          }
        }
        let sort_col = columns.sort_key.unwrap_or("")
        let sort_dir = match columns.sort_dir {
          Some(@behaviors.Asc) => "asc"
          Some(@behaviors.Desc) => "desc"
          None => ""
        }
        (kit_cols, kit_rows, selected_ids, sort_col, sort_dir)
      }
      None => {
        let base_rows = match p.rows_fn {
          Some(f) => f()
          None => p.rows
        }
        (p.columns, base_rows, [], p.sort_column, p.sort_dir)
      }
    }
    let root_cls = @skin.part_class(design, "table.root", extra=p.extra_class)
    let header_cls = @skin.part_class(design, "table.header")
    let head_cell_cls = @skin.part_class(
      design,
      "table.headCell",
      extra="flex-row items-center justify-between",
    )
    let row_cls = @skin.part_class(design, "table.row")
    let cell_cls = @skin.part_class(design, "table.cell")
    let col_prefix = if eff_id.is_empty() || p.table_columns is None {
      ""
    } else {
      "\{eff_id}-col-"
    }
    let row_prefix = if eff_id.is_empty() || p.table_columns is None {
      ""
    } else {
      "\{eff_id}-row-"
    }
    let head_cells : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for col in eff_cols {
      let (col_id, col_lbl) = col
      let col_tid = if col_prefix.is_empty() {
        None
      } else {
        Some(col_prefix + col_id)
      }
      let mut hc = slot_el(
        "ui:row_button",
        "table-head-cell",
        head_cell_cls,
        role="columnheader",
        testid?=col_tid,
        key=col_id,
      )
      hc = hc.on_ex("click", fn(_) {
        let cur_p = props_of()
        match cur_p.table_columns {
          Some(columns) =>
            for spec in columns.specs {
              if spec.key == col_id && spec.sortable {
                let (sk, sd) = columns.toggle_sort(col_id)
                ignore(rev.set(rev.peek() + 1))
                match cur_p.on_sort_dir {
                  Some(cb) => cb(sk, sd)
                  None => ()
                }
                break
              }
            }
          None => ()
        }
        match cur_p.on_sort {
          Some(cb) => cb(col_id)
          None => ()
        }
        None
      })
      let hc_kids : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [
        slot_el("ui:label", "table-head-label", "text-inherit")
        .prop_str("text", col_lbl)
        .text_child(col_lbl),
      ]
      if eff_sort_col == col_id {
        if eff_sort_dir == "asc" {
          hc_kids.push(
            slot_el(
              "ui:label", "table-sort-indicator", "text-[12px] text-muted-foreground",
            )
            .prop_str("text", "▲")
            .text_child("▲"),
          )
        } else if eff_sort_dir == "desc" {
          hc_kids.push(
            slot_el(
              "ui:label", "table-sort-indicator", "text-[12px] text-muted-foreground",
            )
            .prop_str("text", "▼")
            .text_child("▼"),
          )
        }
      }
      head_cells.push(hc.children(hc_kids))
    }
    let header_node = slot_el(
      "ui:hstack",
      "table-header",
      header_cls,
      role="row",
    ).children(head_cells)
    let row_nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for r_idx in 0..<eff_rows.length() {
      let row = eff_rows[r_idx]
      let is_sel = (!p.selected_id.is_empty() && row.id == p.selected_id) ||
        eff_sel_ids.contains(row.id)
      let row_tid = if row_prefix.is_empty() {
        None
      } else {
        Some(row_prefix + row.id)
      }
      let mut r = slot_el(
        "ui:row_button",
        "table-row",
        row_cls,
        role="row",
        state=if is_sel { "selected" } else { "idle" },
        testid?=row_tid,
        key=row.id,
      ).attr("aria-selected", if is_sel { "true" } else { "false" })
      match p.row_height {
        Some(rh) => r = r.prop_num("height", rh)
        None => ()
      }
      let rid = row.id
      let r_snapshot = row
      let r_i = r_idx
      r = r.on_ex("click", fn(_) {
        let cur_p = props_of()
        match cur_p.table_columns {
          Some(_) => {
            let sel_state = cur_p.selection.unwrap_or(fallback_sel)
            ignore(sel_state.select_row(r_i))
            ignore(rev.set(rev.peek() + 1))
          }
          None => ()
        }
        match cur_p.on_row_click {
          Some(cb) => cb(r_i, r_snapshot)
          None => ()
        }
        match cur_p.on_select {
          Some(cb) => cb(rid)
          None => ()
        }
        None
      })
      let cells : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
      for c in row.cells {
        cells.push(
          slot_el("ui:label", "table-cell", cell_cls, role="cell")
          .prop_str("text", c)
          .text_child(c),
        )
      }
      row_nodes.push(r.children(cells))
    }
    let root_children : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [header_node]
    match p.viewport_height {
      Some(vh) =>
        root_children.push(
          slot_el("ui:scroll", "table-body", "w-full")
          .prop_num("height", vh)
          .children(row_nodes),
        )
      None =>
        for rn in row_nodes {
          root_children.push(rn)
        }
    }
    slot_el("ui:vstack", "table-root", root_cls, role="table", testid?=tid).children(
      root_children,
    )
  }
}

///|
pub fn data_table_def() -> ComponentDef[DataTableProps] {
  define_component_with_key(
    @spec.data_table_spec(),
    data_table_setup,
    data_table_props_key,
    impls=[Styled],
    props_eq=data_table_props_eq,
  )
}

///|
/// Render a styled `DataTable` from either `@behaviors.TableColumns` + `rows_fn`
/// or static `(id, label)` `columns` + `rows`.
pub fn[PProps, Msg, R] data_table(
  h : @Ui.ViewCtx[PProps],
  columns~ : Array[(String, String)] = [],
  rows~ : Array[@behaviors.DataTableRow] = [],
  table_columns? : @behaviors.TableColumns,
  rows_fn? : () -> Array[@behaviors.DataTableRow],
  selection? : @behaviors.TableSelectionState,
  selected_id~ : String = "",
  sort_column~ : String = "",
  sort_dir~ : String = "",
  row_height? : Double,
  viewport_height? : Double,
  on_sort? : (String) -> Unit,
  on_sort_dir? : (String?, @behaviors.SortDir?) -> Unit,
  on_select? : (String) -> Unit,
  on_row_click? : (Int32, @behaviors.DataTableRow) -> Unit,
  class~ : String = "",
  id~ : String = "",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : DataTableProps = {
    columns,
    rows,
    table_columns,
    rows_fn,
    selection,
    selected_id,
    sort_column,
    sort_dir,
    row_height,
    viewport_height,
    on_sort,
    on_sort_dir,
    on_select,
    on_row_click,
    extra_class: class,
    id,
    testid,
  }
  mount_builtin(h, "DataTable", data_table_props_key, props, key?)
}

// =============================================================================
// TreeView
// =============================================================================

///|
pub(all) struct TreeViewProps {
  rows : Array[@behaviors.TreeViewRow]
  selected_id : String
  selected_sig : @Reactive.Signal[String?]?
  row_testid_prefix : String
  on_toggle : ((String) -> Unit)?
  on_select : ((String) -> Unit)?
  extra_class : String
  id : String
  testid : String
}

///|
pub let tree_view_props_key : @Ui.SlotKey[TreeViewProps] = @Ui.SlotKey::new()

///|
fn tree_view_props_eq(a : TreeViewProps, b : TreeViewProps) -> Bool {
  let sig_eq = match (a.selected_sig, b.selected_sig) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  a.rows == b.rows &&
  a.selected_id == b.selected_id &&
  sig_eq &&
  a.row_testid_prefix == b.row_testid_prefix &&
  a.extra_class == b.extra_class &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn tree_view_setup(
  _env : KitEnv,
  props_of : () -> TreeViewProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, TreeViewProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  registrar.register(
    AgentHooks::new(
      state=fn() {
        let p = props_of()
        let cur_sel = match p.selected_sig {
          Some(s) => s.peek().unwrap_or(p.selected_id)
          None => p.selected_id
        }
        Map([
          ("selected_id", Json::string(cur_sel)),
          ("row_count", Json::number(p.rows.length().to_double())),
        ])
      },
      invoke=fn(action, payload, _source) {
        let p = props_of()
        match action {
          "select" =>
            match payload {
              String(row_id) => {
                match p.selected_sig {
                  Some(s) => ignore(s.set(Some(row_id)))
                  None => ()
                }
                match p.on_select {
                  Some(cb) => cb(row_id)
                  None => ()
                }
                Ok(Json::string(row_id))
              }
              _ => InvalidAction("select expects row id string")
            }
          "toggle" =>
            match payload {
              String(row_id) => {
                let mut was_exp = false
                for r in p.rows {
                  if r.id == row_id {
                    was_exp = r.expanded
                    break
                  }
                }
                match p.on_toggle {
                  Some(cb) => cb(row_id)
                  None => ()
                }
                Ok(Json::string((!was_exp).to_string()))
              }
              _ => InvalidAction("toggle expects row id string")
            }
          _ => InvalidAction("unsupported TreeView action: " + action)
        }
      },
    ),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_id = eff_testid(p.id, p.testid)
    let tid = if eff_id.is_empty() { None } else { Some(eff_id) }
    let cur_sel = match p.selected_sig {
      Some(s) => s.get().unwrap_or("")
      None => p.selected_id
    }
    let root_cls = @skin.part_class(design, "tree.root", extra=p.extra_class)
    let row_cls = @skin.part_class(design, "tree.row")
    let lbl_cls = @skin.part_class(design, "tree.label")
    let chev_cls = @skin.part_class(design, "tree.chevron")
    let nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for row in p.rows {
      let is_dis = row.disabled
      let is_sel = !cur_sel.is_empty() && row.id == cur_sel
      let pad = row.depth * 14 + 8
      let row_pad_cls = "\{row_cls} pl-[\{pad}px]"
      let row_tid = if p.row_testid_prefix.is_empty() {
        None
      } else {
        Some(p.row_testid_prefix + row.id)
      }
      let state = if is_dis {
        "disabled"
      } else if is_sel {
        "selected"
      } else {
        "idle"
      }
      let mut r = slot_el(
        "ui:row_button",
        "tree-row",
        row_pad_cls,
        role="treeitem",
        state~,
        disabled=is_dis,
        testid?=row_tid,
        key=row.id,
      ).attr("aria-expanded", if row.expanded { "true" } else { "false" })
      let rid = row.id
      if !is_dis {
        r = r.on_ex("click", fn(_) {
          let cur_p = props_of()
          match cur_p.selected_sig {
            Some(s) => ignore(s.set(Some(rid)))
            None => ()
          }
          match cur_p.on_select {
            Some(cb) => cb(rid)
            None => ()
          }
          None
        })
      }
      let glyph = if !row.has_children {
        " "
      } else if row.expanded {
        "▾"
      } else {
        "▸"
      }
      let mut chev = slot_el(
        "ui:row_button",
        "tree-chevron",
        chev_cls,
        disabled=is_dis,
      )
      if row.has_children && !is_dis {
        chev = chev.on_ex("click", fn(_) {
          match props_of().on_toggle {
            Some(cb) => cb(rid)
            None => ()
          }
          None
        })
      }
      nodes.push(
        r.children([
          chev.children([
            slot_el("ui:label", "tree-chevron-glyph", chev_cls)
            .prop_str("text", glyph)
            .text_child(glyph),
          ]),
          slot_el("ui:label", "tree-label", lbl_cls)
          .prop_str("text", row.label)
          .text_child(row.label),
        ]),
      )
    }
    slot_el("ui:vstack", "tree-root", root_cls, role="tree", testid?=tid).children(
      nodes,
    )
  }
}

///|
pub fn tree_view_def() -> ComponentDef[TreeViewProps] {
  define_component_with_key(
    @spec.tree_view_spec(),
    tree_view_setup,
    tree_view_props_key,
    impls=[Styled],
    props_eq=tree_view_props_eq,
    cache_view=true,
  )
}

///|
/// Render a styled `TreeView` from flat `@behaviors.TreeViewRow` items.
pub fn[PProps, Msg, R] tree_view(
  h : @Ui.ViewCtx[PProps],
  rows~ : Array[@behaviors.TreeViewRow] = [],
  selected_id~ : String = "",
  selected_sig? : @Reactive.Signal[String?],
  row_testid_prefix~ : String = "",
  on_toggle? : (String) -> Unit,
  on_select? : (String) -> Unit,
  class~ : String = "",
  id~ : String = "",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : TreeViewProps = {
    rows,
    selected_id,
    selected_sig,
    row_testid_prefix,
    on_toggle,
    on_select,
    extra_class: class,
    id,
    testid,
  }
  mount_builtin(h, "TreeView", tree_view_props_key, props, key?)
}
