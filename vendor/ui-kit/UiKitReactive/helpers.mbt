///|
/// Shared helpers for `holt/ui/components`: palette/recipe delegation over
/// `@UiKitSkinCore`, `@Ui.ViewNode[Msg, R]` builders, and `@Reactive` bridges.
///
/// Transitional (P2.5 → P3/P4c): these stateless helpers no longer read an
/// ambient theme. Without an explicit `design` / `palette` they render the
/// Default base skin; themed rendering comes from `KitEnv` once each
/// component is an authoring entry.

///|
pub using @UiKitBehaviors {
  type OverlayAlign,
  type OverlayPlacement,
  type OverlayRect,
  type OverlaySide,
  overlay_place,
  place_overlay,
}

///|
pub type AnchorRect = @UiKitBehaviors.OverlayRect

///|
pub using @UiKitSkinCore {type SemanticPalette, resolve_palette}

///|
/// Resolve a part class string from `design` (Default base skin when
/// `None`), conflict-merging `extra` via `@UiKitSkinCore.part_class`.
pub fn part_class(
  key : String,
  extra~ : String = "",
  design~ : @TailwindTokens.DesignSystemSpec? = None,
) -> String {
  let spec = match design {
    Some(s) => s
    None => @UiKitSkinCore.default_design()
  }
  @UiKitSkinCore.part_class(spec, key, extra~)
}

///|
pub using @UiKitBehaviors {type Tone, tone_part_key}

///|
pub fn tone_surface_class(tone : Tone) -> String {
  part_class("tone.surface.\{tone_part_key(tone)}")
}

///|
/// Format an RGB/ARGB `UInt32` as a 6-digit hex color string (`#rrggbb`).
pub fn hex6(hex : UInt32) -> String {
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
pub fn bg_class(hex : UInt32?) -> String {
  match hex {
    Some(c) => "bg-[\{hex6(c)}]"
    None => ""
  }
}

///|
pub fn text_color_class(hex : UInt32?) -> String {
  match hex {
    Some(c) => "text-[\{hex6(c)}]"
    None => ""
  }
}

///|
pub fn merge_cls(a : String, b : String) -> String {
  if a.is_empty() {
    b
  } else if b.is_empty() {
    a
  } else {
    a + " " + b
  }
}

///|
pub fn[Msg, R] comp_with_identity(
  builder : @Ui.ViewBuilder[Msg, R],
  id : String,
  testid : String?,
  key : String?,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  let eff_testid = match testid {
    Some(t) if !t.is_empty() => Some(t)
    _ => if !id.is_empty() { Some(id) } else { None }
  }
  if !id.is_empty() {
    b = b.attr("id", id)
  }
  match eff_testid {
    Some(t) => b = b.attr("data-testid", t).prop_str("testid", t)
    None => ()
  }
  match key {
    Some(k) if !k.is_empty() => b = b.key(k)
    _ => ()
  }
  b
}

///|
pub fn[Msg, R] comp_with_click(
  builder : @Ui.ViewBuilder[Msg, R],
  disabled : Bool,
  on_click : (() -> Unit)?,
  on_click_msg : Msg?,
) -> @Ui.ViewBuilder[Msg, R] {
  if disabled {
    return builder
  }
  let mut b = builder
  match on_click {
    Some(cb) =>
      b = b.on_ex("click", fn(_) {
        cb()
        None
      })
    None => ()
  }
  match on_click_msg {
    Some(msg) => b = b.on_click(msg)
    None => ()
  }
  b
}

///|
pub fn[Msg, R] comp_col(
  class~ : String = "",
  id~ : String = "",
  testid? : String,
  key? : String,
  role~ : String = "",
  bg~ : UInt32? = None,
  width~ : Double? = None,
  height~ : Double? = None,
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = comp_with_identity(
    @Ui.ViewBuilder::make("ui:vstack"),
    id,
    testid,
    key,
  )
  let cls = merge_cls(class, bg_class(bg))
  if !cls.is_empty() {
    b = b.prop_str("class", cls)
  }
  if !role.is_empty() {
    b = b.attr("role", normalize_role(role))
  }
  match width {
    Some(w) => b = b.prop_num("width", w)
    None => ()
  }
  match height {
    Some(h) => b = b.prop_num("height", h)
    None => ()
  }
  b.children(children)
}

///|
pub fn[Msg, R] comp_row(
  class~ : String = "",
  id~ : String = "",
  testid? : String,
  key? : String,
  role~ : String = "",
  bg~ : UInt32? = None,
  width~ : Double? = None,
  height~ : Double? = None,
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = comp_with_identity(
    @Ui.ViewBuilder::make("ui:hstack"),
    id,
    testid,
    key,
  )
  let cls = merge_cls(class, bg_class(bg))
  if !cls.is_empty() {
    b = b.prop_str("class", cls)
  }
  if !role.is_empty() {
    b = b.attr("role", normalize_role(role))
  }
  match width {
    Some(w) => b = b.prop_num("width", w)
    None => ()
  }
  match height {
    Some(h) => b = b.prop_num("height", h)
    None => ()
  }
  b.children(children)
}

///|
pub fn[Msg, R] comp_box(
  class~ : String = "",
  id~ : String = "",
  testid? : String,
  key? : String,
  role~ : String = "",
  bg~ : UInt32? = None,
  width~ : Double? = None,
  height~ : Double? = None,
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
) -> @Ui.ViewNode[Msg, R] {
  comp_col(class~, id~, testid?, key?, role~, bg~, width~, height~, children~)
}

///|
pub fn[Msg, R] comp_pressable(
  class~ : String = "",
  id~ : String = "",
  testid? : String,
  key? : String,
  role~ : String = "button",
  disabled~ : Bool = false,
  accessibility_label~ : String? = None,
  bg~ : UInt32? = None,
  width~ : Double? = None,
  height~ : Double? = None,
  on_click~ : (() -> Unit)? = None,
  on_click_msg? : Msg,
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = comp_with_identity(
    @Ui.ViewBuilder::make("ui:row_button"),
    id,
    testid,
    key,
  )
  let cls = merge_cls(class, bg_class(bg))
  if !cls.is_empty() {
    b = b.prop_str("class", cls)
  }
  if !role.is_empty() {
    b = b.attr("role", normalize_role(role))
  }
  if disabled {
    b = b.prop_bool("disabled", true).attr("aria-disabled", "true")
  }
  match accessibility_label {
    Some(lbl) if !lbl.is_empty() => b = b.attr("aria-label", lbl)
    _ => ()
  }
  match width {
    Some(w) => b = b.prop_num("width", w)
    None => ()
  }
  match height {
    Some(h) => b = b.prop_num("height", h)
    None => ()
  }
  comp_with_click(b, disabled, on_click, on_click_msg).children(children)
}

///|
pub fn[Msg, R] comp_text(
  content : String,
  class~ : String = "",
  id~ : String = "",
  color~ : UInt32? = None,
  bg~ : UInt32? = None,
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = comp_with_identity(
    @Ui.ViewBuilder::make("ui:label"),
    id,
    None,
    None,
  ).prop_str("text", content)
  let cls = merge_cls(merge_cls(class, text_color_class(color)), bg_class(bg))
  if !cls.is_empty() {
    b = b.prop_str("class", cls)
  }
  b.text_child(content)
}

///|
pub fn[Msg, R] comp_dyn_text(
  compute : () -> String,
  class~ : String = "",
  id~ : String = "",
  color~ : UInt32? = None,
  bg~ : UInt32? = None,
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = comp_with_identity(
    @Ui.ViewBuilder::make("ui:label"),
    id,
    None,
    None,
  ).dyn_attr("ui_prop:text", compute)
  let cls = merge_cls(merge_cls(class, text_color_class(color)), bg_class(bg))
  if !cls.is_empty() {
    b = b.prop_str("class", cls)
  }
  b.dyn_text_child(compute)
}

///|
pub fn[Msg, R] comp_input(
  value~ : String = "",
  placeholder~ : String = "",
  class~ : String = "",
  id~ : String = "",
  disabled~ : Bool = false,
  on_input~ : ((String) -> Unit)? = None,
  on_submit~ : ((String) -> Unit)? = None,
  value_fn~ : (() -> String)? = None,
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = comp_with_identity(
      @Ui.ViewBuilder::make("ui:text_field"),
      id,
      None,
      None,
    )
    .attr("role", "textbox")
    .prop_str("value", value)
  if !placeholder.is_empty() {
    b = b.attr("placeholder", placeholder).prop_str("placeholder", placeholder)
  }
  if !class.is_empty() {
    b = b.prop_str("class", class)
  }
  if disabled {
    b = b.prop_bool("disabled", true).attr("aria-disabled", "true")
  } else {
    match on_input {
      Some(cb) =>
        b = b.on_ex("input", fn(ev) {
          cb(ev.value())
          None
        })
      None => ()
    }
    match on_submit {
      Some(cb) =>
        b = b.on_ex("submit", fn(ev) {
          cb(ev.value())
          None
        })
      None => ()
    }
  }
  match value_fn {
    Some(vf) => b = b.dyn_attr("ui_prop:value", vf)
    None => ()
  }
  b.to_node()
}

///|
fn parse_scroll_xy(raw : String) -> (Double, Double) {
  let parts : Array[String] = []
  for seg in raw.split(",") {
    parts.push(seg.to_owned())
  }
  if parts.length() < 2 {
    return (0.0, 0.0)
  }
  let x = parse_number_text(parts[0]).unwrap_or(0.0)
  let y = parse_number_text(parts[1]).unwrap_or(0.0)
  (x, y)
}

///|
pub fn[Msg, R] comp_scroll(
  class~ : String = "",
  id~ : String = "",
  height~ : Double? = None,
  bg~ : UInt32? = None,
  on_scroll~ : ((Double, Double) -> Unit)? = None,
  children~ : Array[@Ui.ViewNode[Msg, R]] = [],
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = comp_with_identity(
    @Ui.ViewBuilder::make("ui:scroll"),
    id,
    None,
    None,
  ).prop_bool("vertical", true)
  let cls = merge_cls(class, bg_class(bg))
  if !cls.is_empty() {
    b = b.prop_str("class", cls)
  }
  match height {
    Some(h) => b = b.prop_num("height", h)
    None => ()
  }
  match on_scroll {
    Some(cb) =>
      b = b.on_ex("scroll", fn(ev) {
        let (x, y) = parse_scroll_xy(ev.value())
        cb(x, y)
        None
      })
    None => ()
  }
  b.children(children)
}

///|
pub fn[Msg, R] comp_canvas(
  width : Int32,
  height : Int32,
  class~ : String = "",
  rgba~ : (Int32, Int32, Bytes)? = None,
  canvas2d_ops~ : String = "",
  draw_batch~ : Bytes? = None,
  extra_props~ : Array[(String, String)] = [],
  on_click~ : (() -> Unit)? = None,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let wi = width.max(1)
  let hi = height.max(1)
  let mut b : @Ui.ViewBuilder[Msg, R] = comp_with_identity(
      @Ui.ViewBuilder::make("ui:custom:canvas"),
      id,
      None,
      None,
    )
    .prop_num("width", wi.to_double())
    .prop_num("height", hi.to_double())
  if !class.is_empty() {
    b = b.prop_str("class", class)
  }
  if !canvas2d_ops.is_empty() {
    b = b.prop_str("canvas2dOps", canvas2d_ops)
  }
  match draw_batch {
    Some(bs) => b = b.prop_bytes("batch", bs)
    None => ()
  }
  match rgba {
    Some((rw, rh, bytes)) =>
      b = b
        .prop_num("rgba_width", rw.to_double())
        .prop_num("rgba_height", rh.to_double())
        .prop_bytes("rgba", bytes)
    None => ()
  }
  for pair in extra_props {
    b = b.prop_str(pair.0, pair.1)
  }
  comp_with_click(b, false, on_click, None).to_node()
}

///|
/// Create a `@Reactive.Signal[T]` attached to the active reactive `Owner` on
/// `Graph::default_graph()` (unlike `@Reactive.Signal::new`, which creates an
/// unowned signal that never disposes when its enclosing scope cleans up).
pub fn[T : Eq] owned_signal(value : T) -> @Reactive.Signal[T] {
  @Reactive.Graph::default_graph().signal(value)
}

///|
/// Create a `@Reactive.Signal[T]` attached to the active reactive `Owner` on
/// `Graph::default_graph()` using custom equality `same`.
pub fn[T] owned_signal_with(
  value : T,
  same~ : (T, T) -> Bool,
) -> @Reactive.Signal[T] {
  @Reactive.Graph::default_graph().signal_with(value, same~)
}

///|
priv enum ReactiveSlotMsg[Msg] {
  Tick
  Emit(Msg)
}

///|
/// Re-render a `@Ui.ViewNode[Msg, R]` subtree whenever any `@Reactive.Signal`
/// read by `render()` changes.
pub fn[Msg, R] reactive_dyn(
  render : () -> @Ui.ViewNode[Msg, R],
  key~ : String = "dyn",
) -> @Ui.ViewNode[Msg, R] {
  let latest : Ref[@Ui.ViewNode[Msg, R]?] = { val: None, }
  let view_owner : Ref[@Reactive.Owner?] = { val: None, }
  let comp : @Ui.UiEmitComp[Unit, Int32, ReactiveSlotMsg[Msg], Msg, R] = @Ui.UiEmitComp::make(
    "HoltReactiveDyn",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) {
      match msg {
        Tick => ctx.set(ctx.model() + 1)
        Emit(m) => ctx.emit(m)
      }
    },
    subscriptions=fn(_, _) {
      [
        @Ui.SubItem::make_sync("rx-" + key, fn(emit) {
          let first : Ref[Bool] = { val: true, }
          let owner = @Reactive.create_effect(fn() {
            latest.val = Some(render())
            if first.val {
              first.val = false
            } else {
              @Reactive.Graph::default_graph().unowned(fn() {
                emit(ReactiveSlotMsg::Tick)
              })
            }
          })
          fn() {
            owner.dispose()
            match view_owner.val {
              Some(vo) => {
                vo.dispose()
                view_owner.val = None
              }
              None => ()
            }
            latest.val = None
          }
        }),
      ]
    },
    view=fn(_, _) {
      let node = match latest.val {
        Some(n) => n
        None => {
          match view_owner.val {
            Some(vo) => {
              vo.dispose()
              view_owner.val = None
            }
            None => ()
          }
          let (vo, n) = @Reactive.Graph::default_graph().root(fn() {
            @Reactive.Graph::default_graph().untrack(render)
          })
          view_owner.val = Some(vo)
          latest.val = Some(n)
          n
        }
      }
      node.map(fn(m) { ReactiveSlotMsg::Emit(m) })
    },
  )
  @Ui.ViewCtx::make(()).child_on(comp, (), on_emit=fn(m) { Some(m) }, key~)
}

///|
/// Mount `build()` once under an owned `@Reactive.Owner` on
/// `Graph::default_graph()` tied to this component's mount lifetime.
/// When unmounted, `owner.dispose()` disposes every `owned_signal` created
/// inside `build()`. If an active `Owner` is already present (e.g. inside
/// `reactive_dyn`), `build()` runs directly under that active `Owner`.
pub fn[Msg, R] reactive_scoped(
  build : () -> @Ui.ViewNode[Msg, R],
  key~ : String = "scoped",
) -> @Ui.ViewNode[Msg, R] {
  let owner_ref : Ref[@Reactive.Owner?] = { val: None, }
  let built_ref : Ref[@Ui.ViewNode[Msg, R]?] = { val: None, }
  let ensure_built = fn() -> @Ui.ViewNode[Msg, R] {
    match built_ref.val {
      Some(n) => n
      None => {
        let (owner, node) = @Reactive.Graph::default_graph().root(fn() {
          @Reactive.Graph::default_graph().untrack(build)
        })
        owner_ref.val = Some(owner)
        built_ref.val = Some(node)
        node
      }
    }
  }
  let comp : @Ui.UiEmitComp[Unit, Int32, Msg, Msg, R] = @Ui.UiEmitComp::make(
    "HoltReactiveScoped",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) { ctx.emit(msg) },
    subscriptions=fn(_, _) {
      [
        @Ui.SubItem::make_sync("rx-scope-" + key, fn(_) {
          ignore(ensure_built())
          fn() {
            built_ref.val = None
            match owner_ref.val {
              Some(o) => {
                o.dispose()
                owner_ref.val = None
              }
              None => ()
            }
          }
        }),
      ]
    },
    view=fn(_, _) { ensure_built() },
  )
  @Ui.ViewCtx::make(()).child_on(comp, (), on_emit=fn(m) { Some(m) }, key~)
}

///|
/// Conditionally mount `render()` only while `cond()` evaluates to `true`.
pub fn[Msg, R] reactive_show(
  cond : () -> Bool,
  render : () -> @Ui.ViewNode[Msg, R],
  key~ : String = "show",
) -> @Ui.ViewNode[Msg, R] {
  reactive_dyn(
    fn() { if cond() { render() } else { @Ui.ViewNode::empty() } },
    key~,
  )
}

///|
let known_roles : Array[String] = [
  "none", "button", "link", "search", "image", "imagebutton", "keyboardkey", "text",
  "adjustable", "header", "summary", "alert", "checkbox", "combobox", "menu", "menubar",
  "menuitem", "progressbar", "radio", "radiogroup", "scrollbar", "spinbutton", "switch",
  "tab", "tablist", "timer", "toolbar", "list", "grid", "table", "row", "cell", "columnheader",
  "rowgroup", "listbox", "option", "group", "region", "navigation", "tree", "treeitem",
  "menuitemcheckbox", "menuitemradio",
]

///|
/// Trim + lowercase + alias normalization for ARIA/AX role names.
pub fn normalize_role(raw : String) -> String {
  let s = raw.trim().to_lower().to_owned()
  if s == "" {
    return ""
  }
  if s == "0" || s == "none" {
    return "none"
  }
  let aliased = match s {
    "searchbox" => "search"
    "slider" => "adjustable"
    "heading" => "header"
    "progress" => "progressbar"
    "radiobutton" => "radio"
    "stepper" => "spinbutton"
    "listitem" => "cell"
    "list_item" => "cell"
    "nav" => "navigation"
    "image_button" => "imagebutton"
    "tree_item" => "treeitem"
    "column_header" => "columnheader"
    "row_group" => "rowgroup"
    _ => s
  }
  for r in known_roles {
    if r == aliased {
      return aliased
    }
  }
  ""
}
