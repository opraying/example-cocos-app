/// - **Overlay**: raii-async — Fine-grained zero-VDOM reactive widget builders and property binders over `opraying/ui@0.3.0` & `opraying/reactive@0.1.0`.

///|
fn[Msg, R] apply_prop_pair(
  b : @Ui.ViewBuilder[Msg, R],
  name : String,
  value : @Ui.PropValue,
) -> @Ui.ViewBuilder[Msg, R] {
  match value {
    Str(s) => b.prop_str(name, s)
    Bool(flag) => b.prop_bool(name, flag)
    Num(n) => b.prop_num(name, n)
    Bytes(bs) => b.prop_bytes(name, bs)
  }
}

///|
fn[Msg, R] with_props_and_events(
  node : @Ui.ViewNode[Msg, R],
  extra_props : ArrayView[(String, @Ui.PropValue)],
  extra_events : ArrayView[(String, (@Ui.DomEventPayload) -> Msg?)],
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
      for pair in props {
        b = apply_prop_pair(b, pair.0, pair.1)
      }
      for pair in extra_props {
        b = apply_prop_pair(b, pair.0, pair.1)
      }
      for ev in events {
        b = b.on_ex(ev.event, ev.handler, prevent_default=ev.prevent_default)
      }
      for ev in extra_events {
        b = b.on_ex(ev.0, ev.1)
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
let dyn_num_channel : Ref[Double] = Ref(0.0)

///|
/// Prefix identifying a zero-boxing numeric reactive attribute (`"ui_num:<prop>"`).
pub const DYN_NUM_ATTR_PREFIX : String = "ui_num:"

///|
/// Wrap a numeric reactive getter `() -> Double` into a zero-allocation `dyn_attr`
/// thunk paired with `eval_dyn_num` (avoids per-tick `Double::to_string` formatting
/// and string parsing on animated channels).
pub fn make_dyn_num_thunk(compute : () -> Double) -> () -> String {
  fn() {
    let v = compute()
    dyn_num_channel.val = v
    ""
  }
}

///|
/// Evaluate a numeric reactive thunk created by `make_dyn_num_thunk` and read
/// the unboxed `Double` directly with zero string allocation or parsing.
/// If a caller provided a hand-written string-returning thunk for `"ui_num:*"`,
/// falls back to parsing the returned string so it never reads a stale channel
/// value.
pub fn eval_dyn_num(thunk : () -> String) -> Double {
  let s = thunk()
  if s.is_empty() {
    dyn_num_channel.val
  } else {
    @UiHostCore.parse_double_wire(s[:]).unwrap_or(dyn_num_channel.val)
  }
}

///|
fn[Msg, R] with_dyn_num_props(
  node : @Ui.ViewNode[Msg, R],
  bindings : ArrayView[(String, () -> Double)],
) -> @Ui.ViewNode[Msg, R] {
  if bindings.is_empty() {
    return node
  }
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
      for pair in bindings {
        b = b.dyn_attr(DYN_NUM_ATTR_PREFIX + pair.0, make_dyn_num_thunk(pair.1))
      }
      for pair in props {
        b = apply_prop_pair(b, pair.0, pair.1)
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
fn[Msg, R] with_dyn_num_prop(
  node : @Ui.ViewNode[Msg, R],
  prop_name : String,
  compute : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_num_props(node, [(prop_name, compute)])
}

///|
fn[Msg, R] with_dyn_prop(
  node : @Ui.ViewNode[Msg, R],
  prop_name : String,
  compute : () -> String,
  sync_text_child~ : Bool = false,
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
      b = b.dyn_attr("ui_prop:" + prop_name, compute)
      for pair in props {
        b = apply_prop_pair(b, pair.0, pair.1)
      }
      for ev in events {
        b = b.on_ex(ev.event, ev.handler, prevent_default=ev.prevent_default)
      }
      if sync_text_child &&
        (
          children.is_empty() ||
          (
            children.length() == 1 &&
            (match children[0] {
              Text(_) | DynText(_) => true
              _ => false
            })
          )
        ) {
        b.dyn_text_child(compute)
      } else {
        let wrapped : Array[@Ui.ViewNode[Msg, R]] = Array(
          capacity=children.length(),
        )
        for c in children {
          wrapped.push(@Ui.ViewNode::from_vnode(c))
        }
        b.children(wrapped)
      }
    }
    _ => node
  }
}

///|
/// Single-line read-only native text label (`ui:label`) whose text updates in O(1)
/// directly via `@Reactive.Graph::render_effect` without re-rendering the component tree.
pub fn[Msg, R] dyn_label(
  compute : () -> String,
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
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Label.tag()).dyn_attr(
    "ui_prop:text", compute,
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
  b = apply_identity(
    apply_layout(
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
  )
  b.dyn_text_child(compute)
}

///|
/// Multi-line wrapping native text paragraph (`ui:paragraph`) whose text updates in O(1)
/// directly via `@Reactive.Graph::render_effect` without re-rendering the component tree.
pub fn[Msg, R] dyn_paragraph(
  compute : () -> String,
  role? : TextRole,
  font_size? : Double,
  weight? : FontWeight,
  color? : ColorToken,
  selectable? : Bool,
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
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Paragraph.tag()).dyn_attr(
    "ui_prop:text", compute,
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
  match selectable {
    Some(sel) => b = b.prop_bool("selectable", sel)
    Option::None => ()
  }
  b = apply_identity(
    apply_layout(
      b,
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
      titlebar_safe_area?,
    ),
    key,
    testid,
    ref_,
    tooltip,
    Option::None,
  )
  b.dyn_text_child(compute)
}

///|
/// Reactive native progress bar (`ui:progress`) whose numeric `value` (and optional
/// `indeterminate` flag) updates in O(1) via `@Reactive.Graph::render_effect`.
pub fn[Msg, R] dyn_progress(
  value : () -> Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  indeterminate? : () -> Bool,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Progress.tag())
    .attr("role", "progressbar")
    .prop_num("min", min)
    .prop_num("max", max)
    .dyn_attr(DYN_NUM_ATTR_PREFIX + "num_value", make_dyn_num_thunk(value))
  match indeterminate {
    Some(ind) =>
      b = b.dyn_attr("ui_prop:indeterminate", fn() {
        if ind() {
          "true"
        } else {
          "false"
        }
      })
    Option::None => b = b.prop_bool("indeterminate", false)
  }
  b = apply_identity(
    apply_layout(b, grow?, width?, height?),
    key,
    testid,
    ref_,
    tooltip,
    Option::None,
  )
  b.to_node()
}

///|
/// Bind a reactive `text` property onto an existing native widget (`label`, `paragraph`, etc.)
/// for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_text(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> String,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_prop(node, "text", compute, sync_text_child=true)
}

///|
/// Bind a reactive `title` property onto an existing native widget (`button`, `checkbox`, `switch_`, etc.)
/// for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_title(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> String,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_prop(node, "title", compute)
}

///|
/// Bind a reactive numeric `num_value` property onto an existing native widget (`progress`, `slider`)
/// for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_num_value(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_num_prop(node, "num_value", compute)
}

///|
/// Bind a reactive `checked` property onto an existing native widget (`checkbox`, `switch_`)
/// for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_checked(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Bool,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_prop(node, "checked", fn() {
    if compute() {
      "true"
    } else {
      "false"
    }
  })
}

///|
/// Bind a reactive `disabled` state onto any native widget for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_disabled(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Bool,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_prop(node, "disabled", fn() {
    if compute() {
      "true"
    } else {
      "false"
    }
  })
}

///|
/// Bind a reactive semantic `ColorToken` onto any native widget for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_color(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> ColorToken,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_prop(node, "color", fn() { compute().to_token() })
}

///|
/// Bind a reactive semantic `SurfaceToken` onto any native widget for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_surface(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> SurfaceToken,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_prop(node, "surface", fn() { compute().to_token() })
}

///|
/// Bind a reactive vector symbol name (`icon`, `button`) for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_symbol(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> String,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_prop(node, "symbol", compute)
}

///|
/// Bind a reactive Tailwind utility `class` string onto any native widget for O(1) zero-VDOM updates.
pub fn[Msg, R] bind_class(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> String,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_prop(node, "class", compute)
}
