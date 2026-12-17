///|
/// Pure `@Ui.ViewNode` layout & dynamic-prop helpers for `UiKitSystem` and
/// Layer 4 platform packages (`UiKit{Macos,Ios,Android,Linux,Windows,Watch,Web}`).

///|
fn[Msg, R] apply_style_props(
  builder : @Ui.ViewBuilder[Msg, R],
  class? : String,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  match class {
    Some(c) if !c.is_empty() => {
      b = b.prop_str("class", c)
      if !c.contains("appearance-auto") {
        b = b.prop_str("chrome", @FabricStyle.encode_chrome_mode(Styled))
      }
    }
    _ => ()
  }
  b
}

///|
fn[Msg, R] apply_full_layout(
  builder : @Ui.ViewBuilder[Msg, R],
  padding? : Insets,
  spacing? : Double,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  fill_cross? : Bool,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  match padding {
    Some(p) =>
      b = b
        .prop_num("pad_top", p.top)
        .prop_num("pad_right", p.right)
        .prop_num("pad_bottom", p.bottom)
        .prop_num("pad_left", p.left)
    Option::None => ()
  }
  match spacing {
    Some(s) => b = b.prop_num("spacing", s)
    Option::None => ()
  }
  match grow {
    Some(g) => b = b.prop_bool("grow", g)
    Option::None => ()
  }
  match flex_grow {
    Some(fg) => b = b.prop_num("flex_grow", fg)
    Option::None => ()
  }
  match flex_shrink {
    Some(fs) => b = b.prop_num("flex_shrink", fs)
    Option::None => ()
  }
  match fill_cross {
    Some(fc) => b = b.prop_bool("fill_cross", fc)
    Option::None => ()
  }
  match align {
    Some(a) => b = b.prop_str("align", a.to_token())
    Option::None => ()
  }
  match justify {
    Some(j) => b = b.prop_str("justify", j.to_token())
    Option::None => ()
  }
  match wrap {
    Some(w) => b = b.prop_str("wrap", w.to_token())
    Option::None => ()
  }
  match width {
    Some(w) => b = b.prop_num("width", w)
    Option::None => ()
  }
  match height {
    Some(h) => b = b.prop_num("height", h)
    Option::None => ()
  }
  match min_width {
    Some(mw) => b = b.prop_num("min_width", mw)
    Option::None => ()
  }
  match max_width {
    Some(mw) => b = b.prop_num("max_width", mw)
    Option::None => ()
  }
  match min_height {
    Some(mh) => b = b.prop_num("min_height", mh)
    Option::None => ()
  }
  match max_height {
    Some(mh) => b = b.prop_num("max_height", mh)
    Option::None => ()
  }
  match surface {
    Some(s) => b = b.prop_str("surface", s.to_token())
    Option::None => ()
  }
  match corner_radius {
    Some(r) => b = b.prop_num("corner_radius", r)
    Option::None => ()
  }
  match border {
    Some(flag) => b = b.prop_bool("border", flag)
    Option::None => ()
  }
  match titlebar_safe_area {
    Some(flag) => b = b.prop_bool("titlebar_safe_area", flag)
    Option::None => ()
  }
  b
}

///|
fn[Msg, R] clone_with_mods(
  node : @Ui.ViewNode[Msg, R],
  extra_props : ArrayView[(String, @Ui.PropValue)],
  extra_dyn_attrs : ArrayView[(String, () -> String)],
) -> @Ui.ViewNode[Msg, R] {
  match node.to_vnode() {
    Element(
      tag~,
      key~,
      ref_name~,
      attrs~,
      dyn_attrs~,
      props~,
      events~,
      children~,
    ) => {
      let mut b : @Ui.ViewBuilder[Msg, R] = @Ui.ViewBuilder::make(tag)
      match key {
        Some(k) => b = b.key(k)
        Option::None => ()
      }
      match ref_name {
        Some(r) => {
          let er : @Ui.ElemRef[Unit] = @Ui.elem_ref(r)
          b = b.ref_(er)
        }
        Option::None => ()
      }
      for pair in attrs {
        b = b.attr(pair.0, pair.1)
      }
      for pair in dyn_attrs {
        b = b.dyn_attr(pair.0, pair.1)
      }
      for pair in extra_dyn_attrs {
        b = b.dyn_attr(pair.0, pair.1)
      }
      for pair in props {
        match pair.1 {
          Str(s) => b = b.prop_str(pair.0, s)
          Bool(flag) => b = b.prop_bool(pair.0, flag)
          Num(n) => b = b.prop_num(pair.0, n)
          Bytes(bs) => b = b.prop_bytes(pair.0, bs)
        }
      }
      for pair in extra_props {
        match pair.1 {
          Str(s) => b = b.prop_str(pair.0, s)
          Bool(flag) => b = b.prop_bool(pair.0, flag)
          Num(n) => b = b.prop_num(pair.0, n)
          Bytes(bs) => b = b.prop_bytes(pair.0, bs)
        }
      }
      for ev in events {
        b = b.on_ex(ev.event, ev.handler, prevent_default=ev.prevent_default)
      }
      let wrapped : Array[@Ui.ViewNode[Msg, R]] = Array(
        capacity=children.length(),
      )
      for c in children {
        wrapped.push(@Ui.ViewNode::from_vnode(c))
      }
      b.children(wrapped)
    }
    _ => node
  }
}

///|
/// Attach or replace a Tailwind/Fabric `class` string on any `@Ui.ViewNode`.
pub fn[Msg, R] with_class(
  node : @Ui.ViewNode[Msg, R],
  class_name : String,
) -> @Ui.ViewNode[Msg, R] {
  clone_with_mods(node, [("class", Str(class_name))], [])
}

///|
/// Bind a reactive Tailwind `class` getter on any `@Ui.ViewNode`.
pub fn[Msg, R] bind_class(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> String,
) -> @Ui.ViewNode[Msg, R] {
  clone_with_mods(node, [], [("ui_prop:class", compute)])
}

///|
/// Vertical stack layout container (`ui:vstack`).
pub fn[Msg, R] vstack(
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  fill_cross? : Bool,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
  window_drag? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = apply_style_props(
    apply_system_identity(
      apply_full_layout(
        @Ui.ViewBuilder::make(@UiHostCore.NativeKind::VStack.tag()),
        padding?,
        spacing?,
        grow?,
        flex_grow?,
        flex_shrink?,
        fill_cross?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  match window_drag {
    Some(true) => b = b.prop_bool("__window_drag", true)
    _ => ()
  }
  b.children(children)
}

///|
/// Horizontal stack layout container (`ui:hstack`).
pub fn[Msg, R] hstack(
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  fill_cross? : Bool,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
  window_drag? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = apply_style_props(
    apply_system_identity(
      apply_full_layout(
        @Ui.ViewBuilder::make(@UiHostCore.NativeKind::HStack.tag()),
        padding?,
        spacing?,
        grow?,
        flex_grow?,
        flex_shrink?,
        fill_cross?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  match window_drag {
    Some(true) => b = b.prop_bool("__window_drag", true)
    _ => ()
  }
  b.children(children)
}

///|
/// Single-line read-only native text label (`ui:label`).
pub fn[Msg, R] label(
  text : String,
  role? : TextRole,
  font_size? : Double,
  weight? : FontWeight,
  color? : ColorToken,
  surface? : SurfaceToken,
  padding? : Insets,
  corner_radius? : Double,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  min_width? : Double,
  max_width? : Double,
  max_height? : Double,
  titlebar_safe_area? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Label.tag()).prop_str(
    "text", text,
  )
  match role {
    Some(r) => b = b.prop_str("text_role", r.to_token())
    Option::None => ()
  }
  match font_size {
    Some(sz) => b = b.prop_num("font_size", sz)
    Option::None => ()
  }
  match weight {
    Some(w) => b = b.prop_str("font_weight", w.to_token())
    Option::None => ()
  }
  match color {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  b = apply_style_props(
    apply_system_identity(
      apply_full_layout(
        b,
        padding?,
        grow?,
        flex_grow?,
        flex_shrink?,
        align?,
        justify?,
        wrap?,
        width?,
        min_width?,
        max_width?,
        max_height?,
        surface?,
        corner_radius?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.text_child(text)
}

///|
/// Clickable horizontal row container (`ui:row_button`), optionally emitting `on_press` / `on_click`.
pub fn[Msg, R] row_button(
  on_press? : Msg,
  on_click? : () -> Unit,
  selected? : Bool,
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  fill_cross? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  titlebar_safe_area? : Bool,
  disabled? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::RowButton.tag()).attr(
    "role", "button",
  )
  b = apply_unit_events(b, "click", on_press, on_click, disabled)
  match selected {
    Some(sel) =>
      b = b
        .attr("aria-selected", if sel { "true" } else { "false" })
        .attr("data-state", if sel { "selected" } else { "idle" })
        .prop_str("data_state", if sel { "selected" } else { "idle" })
        .prop_bool("checked", sel)
    Option::None => ()
  }
  let resolved_surface : SurfaceToken? = match (surface, selected) {
    (Some(s), _) => Some(s)
    (Option::None, Some(true)) => Some(SelectedRow)
    _ => Option::None
  }
  b = apply_style_props(
    apply_system_identity(
      apply_full_layout(
        b,
        padding?,
        spacing?,
        grow?,
        flex_grow?,
        flex_shrink?,
        fill_cross?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?=resolved_surface,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  b.children(children)
}

///|
/// Custom native view container (`ui:custom:<name>`).
pub fn[Msg, R] custom_view(
  name : String,
  props~ : ArrayView[(String, @Ui.PropValue)] = [],
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Custom(name).tag())
  for pair in props {
    match pair.1 {
      Str(s) => b = b.prop_str(pair.0, s)
      Bool(flag) => b = b.prop_bool(pair.0, flag)
      Num(n) => b = b.prop_num(pair.0, n)
      Bytes(bs) => b = b.prop_bytes(pair.0, bs)
    }
  }
  b = apply_system_identity(
    apply_full_layout(
      b,
      spacing?,
      padding?,
      align?,
      justify?,
      grow?,
      width?,
      height?,
      min_width?,
      max_width?,
      min_height?,
      max_height?,
      surface?,
      corner_radius?,
      border?,
    ),
    key,
    testid,
    ref_,
    tooltip,
    Option::None,
  )
  b.children(children)
}
