///|
/// Color/emoji entries (P6a batch 2, continued): `ColorPicker` and
/// `EmojiPicker`, migrated from `UiKitReactive` as typed registry
/// entries. Both keep the originals' structure and firing semantics:
/// the color entry owns HSV mirror signals initialized from the
/// caller's color signal at setup (external writes to the signal do
/// not re-seed the channels, as before), and the emoji entry owns
/// category/query/recent state in setup while the selection signal
/// stays caller-owned when provided.

///|
fn hex6(hex : UInt32) -> String {
  let rgb = hex & 0xFFFFFFU
  let chars = "0123456789abcdef".to_array()
  let sb = StringBuilder()
  sb.write_char('#')
  for shift = 20; shift >= 0; shift = shift - 4 {
    let nib = ((rgb >> shift) & 0xFU).reinterpret_as_int()
    sb.write_char(chars[nib])
  }
  sb.to_string()
}

///|
/// `ColorPicker` props.
pub(all) struct ColorPickerProps {
  color : @Reactive.Signal[UInt32]
  swatches : Array[UInt32]
  on_change : ((UInt32, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let color_picker_props_key : @Ui.SlotKey[ColorPickerProps] = @Ui.SlotKey::new()

///|
fn color_picker_props_eq(a : ColorPickerProps, b : ColorPickerProps) -> Bool {
  physical_equal(a.color, b.color) &&
  a.swatches == b.swatches &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn color_sync_from_hsv(
  props_of : () -> ColorPickerProps,
  model_ref : Ref[@behaviors.ColorModel],
  hue : @Reactive.Signal[Double],
  sat : @Reactive.Signal[Double],
  val : @Reactive.Signal[Double],
  source : @spec.ActionSource,
) -> UInt32 {
  let next = model_ref.val.with_hsv({
    h: hue.peek(),
    s: sat.peek(),
    v: val.peek(),
    a: 1.0,
  })
  model_ref.val = next
  let u = next.rgb.to_u32()
  let p = props_of()
  ignore(p.color.set(u))
  match p.on_change {
    Some(cb) => cb(u, source)
    None => ()
  }
  u
}

///|
fn color_apply_rgb(
  props_of : () -> ColorPickerProps,
  model_ref : Ref[@behaviors.ColorModel],
  hue : @Reactive.Signal[Double],
  sat : @Reactive.Signal[Double],
  val : @Reactive.Signal[Double],
  rgb : @behaviors.Rgb,
  source : @spec.ActionSource,
) -> UInt32 {
  let next = model_ref.val.follow_rgb(rgb)
  model_ref.val = next
  ignore(hue.set(next.hsv.h))
  ignore(sat.set(next.hsv.s))
  ignore(val.set(next.hsv.v))
  let u = next.rgb.to_u32()
  let p = props_of()
  ignore(p.color.set(u))
  match p.on_change {
    Some(cb) => cb(u, source)
    None => ()
  }
  u
}

///|
fn color_agent_hooks(
  props_of : () -> ColorPickerProps,
  model_ref : Ref[@behaviors.ColorModel],
  hue : @Reactive.Signal[Double],
  sat : @Reactive.Signal[Double],
  val : @Reactive.Signal[Double],
) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      let p = props_of()
      let cur = p.color.peek()
      Map([
        ("value", Json::number(cur.to_double())),
        ("hex", Json::string(hex6(cur))),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "set_value" => {
          let target : UInt32? = match payload {
            Number(n, ..) => Some(n.to_int().reinterpret_as_uint() & 0xFFFFFFU)
            _ => None
          }
          match target {
            Some(u) => {
              let now = color_apply_rgb(
                props_of,
                model_ref,
                hue,
                sat,
                val,
                @behaviors.Rgb::from_u32(u),
                source,
              )
              Ok(Json::number(now.to_double()))
            }
            None =>
              InvalidAction(
                "set_value expects a number payload for ColorPicker",
              )
          }
        }
        _ => InvalidAction("unsupported ColorPicker action: " + action)
      }
    },
  )
}

///|
fn color_picker_setup(
  _env : KitEnv,
  props_of : () -> ColorPickerProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, ColorPickerProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let graph = @Reactive.Graph::default_graph()
  let model_ref : Ref[@behaviors.ColorModel] = {
    val: @behaviors.ColorModel::from_u32(props_of().color.peek()),
  }
  let hue_sig = graph.signal(model_ref.val.hsv.h)
  let sat_sig = graph.signal(model_ref.val.hsv.s)
  let val_sig = graph.signal(model_ref.val.hsv.v)
  registrar.register(
    color_agent_hooks(props_of, model_ref, hue_sig, sat_sig, val_sig),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let cur_color = p.color.get()
    let swatch_nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for i in 0..<p.swatches.length() {
      let sw = p.swatches[i]
      swatch_nodes.push(
        slot_el(
          "ui:row_button",
          "color-swatch",
          @skin.part_class(design, "colorpicker.swatch") + " bg-[\{hex6(sw)}]",
          role="button",
          testid="\{p.id}-swatch-\{i}",
        )
        .on_ex("click", fn(_) {
          ignore(
            color_apply_rgb(
              props_of,
              model_ref,
              hue_sig,
              sat_sig,
              val_sig,
              @behaviors.Rgb::from_u32(sw),
              @spec.ActionSource::User,
            ),
          )
          None
        })
        .to_node(),
      )
    }
    let channel_row = fn(
      lbl : String,
      sig : @Reactive.Signal[Double],
      max_v : Double,
      step_v : Double,
      cid : String,
    ) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
      plain_row(class="items-center justify-start gap-2.5 shrink-0", children=[
        text_el(
          lbl,
          class="text-[12px] font-semibold text-muted-foreground w-4 shrink-0 text-center",
        ),
        plain_row(
          class="items-center gap-1 rounded-(--radius-control) border border-input bg-field px-1 py-0.5",
          children=[
            ghost_button(design, "-", "\{cid}-dec", fn() {
              ignore(sig.set((sig.peek() - step_v).max(0.0)))
              ignore(
                color_sync_from_hsv(
                  props_of,
                  model_ref,
                  hue_sig,
                  sat_sig,
                  val_sig,
                  @spec.ActionSource::User,
                ),
              )
            }),
            dyn_text_el(
              fn() { "\{sig.get().round().to_int()}" },
              class="text-[12px] font-mono font-semibold tabular-nums min-w-[2.75rem] text-center text-foreground",
            ),
            ghost_button(design, "+", "\{cid}-inc", fn() {
              ignore(sig.set((sig.peek() + step_v).min(max_v)))
              ignore(
                color_sync_from_hsv(
                  props_of,
                  model_ref,
                  hue_sig,
                  sat_sig,
                  val_sig,
                  @spec.ActionSource::User,
                ),
              )
            }),
          ],
        ),
      ])
    }
    slot_el(
      "ui:vstack",
      "color-root",
      @skin.part_class(design, "colorpicker.root"),
      testid?=slot_testid(p.id, p.testid),
    ).children([
      plain_row(class="items-center justify-between gap-3 self-start min-w-0", children=[
        plain_row(class="items-center gap-2.5 min-w-0", children=[
          slot_el(
            "ui:vstack",
            "color-preview",
            @skin.part_class(design, "colorpicker.preview") +
            " bg-[\{hex6(cur_color)}]",
            testid="\{p.id}-preview",
          ).to_node(),
          dyn_text_el(
            fn() { @behaviors.Rgb::from_u32(props_of().color.get()).to_hex() },
            class="text-[13px] font-mono font-semibold text-foreground",
          ),
        ]),
        dyn_text_el(
          fn() {
            let _ = props_of().color.get()
            let ok = model_ref.val.oklch
            let c3 = (ok.c * 1000.0).round() / 1000.0
            "oklch(\{ok.l.round().to_int()}% \{c3})"
          },
          class="text-[11px] font-mono text-muted-foreground shrink-0",
        ),
      ]),
      plain_col(class="gap-1.5 self-start items-start", children=[
        text_el(
          "Swatches",
          class="text-[11px] font-semibold text-muted-foreground tracking-wide uppercase",
        ),
        plain_row(class="flex-wrap gap-1.5", children=swatch_nodes),
      ]),
      plain_col(class="gap-1.5 self-start items-start", children=[
        text_el(
          "HSV",
          class="text-[11px] font-semibold text-muted-foreground tracking-wide uppercase",
        ),
        channel_row("H", hue_sig, 360.0, 15.0, "\{p.id}-h"),
        channel_row("S", sat_sig, 100.0, 10.0, "\{p.id}-s"),
        channel_row("V", val_sig, 100.0, 10.0, "\{p.id}-v"),
      ]),
    ])
  }
}

///|
pub fn color_picker_def() -> ComponentDef[ColorPickerProps] {
  define_component_with_key(
    @spec.color_picker_spec(),
    color_picker_setup,
    color_picker_props_key,
    props_eq=color_picker_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `ColorPicker` (the codegen shape, §4).
pub fn[PProps, Msg, R] color_picker(
  h : @Ui.ViewCtx[PProps],
  color : @Reactive.Signal[UInt32],
  swatches~ : Array[UInt32] = [
    0xef4444U, 0xf59e0bU, 0x10b981U, 0x3b82f6U, 0x6366f1U, 0xec4899U, 0xf8fafcU,
    0x0f172aU,
  ],
  on_change? : (UInt32) -> Unit,
  id~ : String = "kit-color-picker",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : ColorPickerProps = {
    color,
    swatches,
    on_change: match on_change {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "ColorPicker", color_picker_props_key, props, key?)
}

///|
/// `EmojiPicker` props. `selected` is the optional caller-owned
/// selection signal (an internal one is created in setup when absent,
/// as in the `UiKitReactive` original).
pub(all) struct EmojiPickerProps {
  items : Array[@behaviors.EmojiItem]
  initial_recent : Array[String]
  selected : @Reactive.Signal[String]?
  placeholder : String
  on_select : ((String, @spec.ActionSource) -> Unit)?
  id : String
  testid : String
}

///|
pub let emoji_picker_props_key : @Ui.SlotKey[EmojiPickerProps] = @Ui.SlotKey::new()

///|
fn emoji_picker_props_eq(a : EmojiPickerProps, b : EmojiPickerProps) -> Bool {
  let sel_eq = match (a.selected, b.selected) {
    (Some(x), Some(y)) => physical_equal(x, y)
    (None, None) => true
    _ => false
  }
  a.items == b.items &&
  a.initial_recent == b.initial_recent &&
  sel_eq &&
  a.placeholder == b.placeholder &&
  a.id == b.id &&
  a.testid == b.testid
}

///|
fn emoji_agent_hooks(
  props_of : () -> EmojiPickerProps,
  internal_selected : @Reactive.Signal[String],
  query_sig : @Reactive.Signal[String],
  recent_sig : @Reactive.Signal[Array[String]],
) -> AgentHooks {
  let eff_selected = fn() -> @Reactive.Signal[String] {
    match props_of().selected {
      Some(s) => s
      None => internal_selected
    }
  }
  let pick = fn(glyph : String, source : @spec.ActionSource) -> Unit {
    let p = props_of()
    ignore(eff_selected().set(glyph))
    ignore(
      recent_sig.set(@behaviors.push_recent_emoji(recent_sig.peek(), glyph)),
    )
    match p.on_select {
      Some(cb) => cb(glyph, source)
      None => ()
    }
  }
  AgentHooks::new(
    state=fn() {
      Map([
        ("selected", Json::string(eff_selected().peek())),
        ("query", Json::string(query_sig.peek())),
        (
          "recent",
          Json::array(recent_sig.peek().map(fn(g) { Json::string(g) })),
        ),
      ])
    },
    invoke=fn(action, payload, source) {
      match action {
        "select" => {
          let target : String? = match payload {
            String(s) => Some(s)
            _ => None
          }
          match target {
            Some(glyph) => {
              let known = props_of().items.any(fn(it) { it.glyph == glyph })
              if !known {
                InvalidAction("unknown emoji glyph for EmojiPicker: " + glyph)
              } else {
                pick(glyph, source)
                Ok(Json::string(glyph))
              }
            }
            None =>
              InvalidAction("select expects a glyph payload for EmojiPicker")
          }
        }
        "search" => {
          let target : String? = match payload {
            String(s) => Some(s)
            _ => None
          }
          match target {
            Some(q) => {
              ignore(query_sig.set(q))
              Ok(Json::boolean(true))
            }
            None =>
              InvalidAction("search expects a string payload for EmojiPicker")
          }
        }
        _ => InvalidAction("unsupported EmojiPicker action: " + action)
      }
    },
  )
}

///|
fn emoji_picker_setup(
  _env : KitEnv,
  props_of : () -> EmojiPickerProps,
  registrar : AgentRegistrar,
) -> (@Ui.ViewCtx[@Ui.Dyn], KitEnv, EmojiPickerProps) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
] {
  let graph = @Reactive.Graph::default_graph()
  let active_cat = graph.signal(@behaviors.EmojiCategory::Smileys)
  let query_sig = graph.signal("")
  let recent_sig = graph.signal(props_of().initial_recent.copy())
  let internal_selected = graph.signal("")
  registrar.register(
    emoji_agent_hooks(props_of, internal_selected, query_sig, recent_sig),
  )
  fn(_h, env, _props) {
    let p = props_of()
    let design = env.design()
    let eff_selected = match p.selected {
      Some(s) => s
      None => internal_selected
    }
    let handle_pick = fn(glyph : String) -> Unit {
      let cur = props_of()
      let sig = match cur.selected {
        Some(s) => s
        None => internal_selected
      }
      ignore(sig.set(glyph))
      ignore(
        recent_sig.set(@behaviors.push_recent_emoji(recent_sig.peek(), glyph)),
      )
      match cur.on_select {
        Some(cb) => cb(glyph, @spec.ActionSource::User)
        None => ()
      }
    }
    let query_now = query_sig.get()
    let search_row = plain_row(class="w-full items-center gap-2", children=[
      slot_el(
        "ui:text_field",
        "emoji-search",
        @skin.part_class(design, "input.root", extra="flex-1 min-w-0"),
        role="textbox",
        testid="\{p.id}-search",
      )
      .prop_str("value", "")
      .attr("placeholder", p.placeholder)
      .prop_str("placeholder", p.placeholder)
      .dyn_attr("ui_prop:value", fn() { query_sig.get() })
      .on_ex("input", fn(ev) {
        ignore(query_sig.set(ev.value()))
        None
      })
      .to_node(),
      if query_now != "" {
        ghost_button(design, "Clear", "\{p.id}-search-clear", fn() {
          ignore(query_sig.set(""))
        })
      } else {
        @Ui.ViewNode::empty()
      },
    ])
    let cur_cat = active_cat.get()
    let tab_nodes : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
    for cat in @behaviors.all_emoji_categories() {
      let is_active = cat == cur_cat
      let cid = @behaviors.emoji_category_id(cat)
      let lbl = @behaviors.emoji_category_label(cat)
      let btn_cls = if is_active {
        @skin.part_class(
          design,
          "button.root.primary.sm",
          extra="px-2.5 h-[28px] shrink-0",
        )
      } else {
        @skin.part_class(
          design,
          "button.root.ghost.sm",
          extra="px-2.5 h-[28px] shrink-0",
        )
      }
      let txt_cls = if is_active {
        @skin.part_class(
          design,
          "button.label.primary",
          extra="text-[12px] font-semibold",
        )
      } else {
        @skin.part_class(
          design,
          "button.label.ghost",
          extra="text-[12px] font-medium",
        )
      }
      tab_nodes.push(
        slot_el(
          "ui:row_button",
          "emoji-tab",
          btn_cls,
          role="tab",
          testid="\{p.id}-tab-\{cid}",
        )
        .attr("aria-label", "Emoji category " + lbl)
        .on_ex("click", fn(_) {
          ignore(active_cat.set(cat))
          None
        })
        .children([text_el(lbl, class=txt_cls)]),
      )
    }
    let tabs_row = plain_row(
      class="w-full flex-wrap items-center gap-1.5",
      children=tab_nodes,
    )
    let filtered = @behaviors.filter_emojis(p.items, cur_cat, query_now)
    let sel = eff_selected.get()
    let grid : @Ui.ViewNode[Silent, @Ui.NoEnv] = if filtered.is_empty() {
      plain_row(
        id="\{p.id}-empty",
        class="w-full py-4 items-center justify-center",
        children=[
          text_el(
            "No matching emoji",
            class="text-[12px] text-muted-foreground",
          ),
        ],
      )
    } else {
      let cells : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = []
      for item in filtered {
        let glyph = item.glyph
        let cell_cls = if sel == glyph {
          "w-[36px] h-[34px] rounded-(--radius-control) bg-primary items-center justify-center shrink-0"
        } else {
          "w-[36px] h-[34px] rounded-(--radius-control) bg-elevated border border-border items-center justify-center shrink-0"
        }
        cells.push(
          slot_el(
            "ui:row_button",
            "emoji-cell",
            cell_cls,
            role="button",
            testid="\{p.id}-item-\{item.name}",
          )
          .attr("aria-label", item.name)
          .on_ex("click", fn(_) {
            handle_pick(glyph)
            None
          })
          .children([text_el(glyph, class="text-base")]),
        )
      }
      plain_row(
        id="\{p.id}-grid",
        class="w-full flex-wrap items-center gap-1.5",
        children=cells,
      )
    }
    let rec = recent_sig.get()
    let recent_bar : @Ui.ViewNode[Silent, @Ui.NoEnv] = if rec.is_empty() {
      @Ui.ViewNode::empty()
    } else {
      let pills : Array[@Ui.ViewNode[Silent, @Ui.NoEnv]] = [
        text_el(
          "Recent",
          class="text-[11px] font-semibold text-muted-foreground shrink-0",
        ),
      ]
      for i in 0..<rec.length() {
        let glyph = rec[i]
        pills.push(
          slot_el(
            "ui:row_button",
            "emoji-recent",
            "w-[30px] h-[28px] rounded-(--radius-control) bg-elevated border border-border items-center justify-center shrink-0",
            role="button",
            testid="\{p.id}-recent-\{i}",
          )
          .attr("aria-label", "Recent emoji " + glyph)
          .on_ex("click", fn(_) {
            handle_pick(glyph)
            None
          })
          .children([text_el(glyph, class="text-sm text-foreground")]),
        )
      }
      plain_row(
        id="\{p.id}-recent-bar",
        class="w-full flex-wrap items-center gap-1.5 pt-1 border-t border-border",
        children=pills,
      )
    }
    slot_el(
      "ui:vstack",
      "emoji-root",
      @skin.part_class(design, "card.root", extra="w-full p-3 gap-2.5"),
      testid?=slot_testid(p.id, p.testid),
    ).children([search_row, tabs_row, grid, recent_bar])
  }
}

///|
pub fn emoji_picker_def() -> ComponentDef[EmojiPickerProps] {
  define_component_with_key(
    @spec.emoji_picker_spec(),
    emoji_picker_setup,
    emoji_picker_props_key,
    props_eq=emoji_picker_props_eq,
    cache_view=true,
  )
}

///|
/// Thin mount function for `EmojiPicker` (the codegen shape, §4).
pub fn[PProps, Msg, R] emoji_picker(
  h : @Ui.ViewCtx[PProps],
  items~ : Array[@behaviors.EmojiItem] = @behaviors.default_emoji_catalog(),
  initial_recent~ : Array[String] = ["👍", "🚀", "✨", "✅"],
  selected? : @Reactive.Signal[String],
  placeholder~ : String = "Search emoji...",
  on_select? : (String) -> Unit,
  id~ : String = "kit-emoji-picker",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : EmojiPickerProps = {
    items,
    initial_recent,
    selected,
    placeholder,
    on_select: match on_select {
      Some(cb) => Some(fn(v, _src) { cb(v) })
      None => None
    },
    id,
    testid,
  }
  mount_builtin(h, "EmojiPicker", emoji_picker_props_key, props, key?)
}
