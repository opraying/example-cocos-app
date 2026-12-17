/// - **Overlay**: builder-values — Strongly-typed view AST nodes, fluent `ViewBuilder`, `ViewCtx`, `ElemRef`, and event payloads.

///|
/// Typed handle identifying a rendered element slot (`Renderer.Ref`).
pub struct ElemRef[N] {
  priv name : String
  priv phantom : N?
}

///|
/// Create an element reference slot (`elem_ref("title-input")`).
pub fn[N] elem_ref(name : String) -> ElemRef[N] {
  { name, phantom: None, }
}

///|
/// Scope an element reference to a list item key.
pub fn[N] ElemRef::at(self : ElemRef[N], key : String) -> ElemRef[N] {
  { name: self.name + "[" + key + "]", phantom: self.phantom, }
}

///|
/// Return the string name of this `ElemRef`.
pub fn[N] ElemRef::name(self : ElemRef[N]) -> String {
  let _ = self.phantom
  self.name
}

///|
/// Controls whether a view event calls `preventDefault()`.
#derive(Eq, Debug)
pub(all) enum PreventDefault {
  Never
  WhenHandled
  Always
}

///|
pub impl Show for PreventDefault with fn output(self, logger) {
  let label = match self {
    Never => "Never"
    WhenHandled => "WhenHandled"
    Always => "Always"
  }
  logger.write_string(label)
}

///|
/// Host-neutral event payload delivered to DOM and `TestHost` event handlers.
pub struct DomEventPayload {
  priv value_str : String
  priv checked_flag : Bool
  priv key_str : String
  priv mut default_prevented : Bool
  priv client_x_val : Double
  priv client_y_val : Double
  priv button_val : Int32
  priv delta_y_val : Double
  priv ctrl_key_flag : Bool
  priv meta_key_flag : Bool
  priv shift_key_flag : Bool
  priv alt_key_flag : Bool
  priv is_composing_flag : Bool
  priv selection_start_val : Int32?
  priv selection_end_val : Int32?
  priv clipboard_text_str : String
  priv detail_json_val : Json?
  priv mut propagation_stopped : Bool
}

///|
/// Construct a `DomEventPayload` (used by `UiDom` and `UiTesting`).
pub fn DomEventPayload::make(
  value~ : String = "",
  checked~ : Bool = false,
  key~ : String = "",
  client_x~ : Double = 0.0,
  client_y~ : Double = 0.0,
  button~ : Int32 = 0,
  delta_y~ : Double = 0.0,
  ctrl_key~ : Bool = false,
  meta_key~ : Bool = false,
  shift_key~ : Bool = false,
  alt_key~ : Bool = false,
  is_composing~ : Bool = false,
  selection_start? : Int32,
  selection_end? : Int32,
  clipboard_text~ : String = "",
  detail_json? : Json,
) -> DomEventPayload {
  {
    value_str: value,
    checked_flag: checked,
    key_str: key,
    default_prevented: false,
    client_x_val: client_x,
    client_y_val: client_y,
    button_val: button,
    delta_y_val: delta_y,
    ctrl_key_flag: ctrl_key,
    meta_key_flag: meta_key,
    shift_key_flag: shift_key,
    alt_key_flag: alt_key,
    is_composing_flag: is_composing,
    selection_start_val: selection_start,
    selection_end_val: selection_end,
    clipboard_text_str: clipboard_text,
    detail_json_val: detail_json,
    propagation_stopped: false,
  }
}

///|
/// Read the element's string value from an `input` / `change` event.
pub fn DomEventPayload::value(self : DomEventPayload) -> String {
  self.value_str
}

///|
/// Read the element's boolean checked state from a checkbox/switch event.
pub fn DomEventPayload::checked(self : DomEventPayload) -> Bool {
  self.checked_flag
}

///|
/// Read the pressed key string from a keyboard event.
pub fn DomEventPayload::key(self : DomEventPayload) -> String {
  self.key_str
}

///|
/// Mark default browser action as prevented on this payload.
pub fn DomEventPayload::mark_default_prevented(self : DomEventPayload) -> Unit {
  self.default_prevented = true
}

///|
/// Return whether `preventDefault()` was triggered for this event.
pub fn DomEventPayload::is_default_prevented(self : DomEventPayload) -> Bool {
  self.default_prevented
}

///|
/// Read horizontal pointer/mouse client coordinate.
pub fn DomEventPayload::client_x(self : DomEventPayload) -> Double {
  self.client_x_val
}

///|
/// Read vertical pointer/mouse client coordinate.
pub fn DomEventPayload::client_y(self : DomEventPayload) -> Double {
  self.client_y_val
}

///|
/// Read pointer/mouse button index.
pub fn DomEventPayload::button(self : DomEventPayload) -> Int32 {
  self.button_val
}

///|
/// Read wheel vertical delta (`deltaY`).
pub fn DomEventPayload::delta_y(self : DomEventPayload) -> Double {
  self.delta_y_val
}

///|
/// Return whether Ctrl modifier was pressed.
pub fn DomEventPayload::ctrl_key(self : DomEventPayload) -> Bool {
  self.ctrl_key_flag
}

///|
/// Return whether Meta (Command/Win) modifier was pressed.
pub fn DomEventPayload::meta_key(self : DomEventPayload) -> Bool {
  self.meta_key_flag
}

///|
/// Return whether Shift modifier was pressed.
pub fn DomEventPayload::shift_key(self : DomEventPayload) -> Bool {
  self.shift_key_flag
}

///|
/// Return whether Alt modifier was pressed.
pub fn DomEventPayload::alt_key(self : DomEventPayload) -> Bool {
  self.alt_key_flag
}

///|
/// Return whether the input event occurred during an active IME composition.
pub fn DomEventPayload::is_composing(self : DomEventPayload) -> Bool {
  self.is_composing_flag
}

///|
/// Read text selection start index if available on the target element.
pub fn DomEventPayload::selection_start(self : DomEventPayload) -> Int32? {
  self.selection_start_val
}

///|
/// Read text selection end index if available on the target element.
pub fn DomEventPayload::selection_end(self : DomEventPayload) -> Int32? {
  self.selection_end_val
}

///|
/// Read plain text from `clipboardData` when handling clipboard events.
pub fn DomEventPayload::clipboard_text(self : DomEventPayload) -> String {
  self.clipboard_text_str
}

///|
/// Read parsed JSON `detail` payload on `CustomEvent`s.
pub fn DomEventPayload::detail_json(self : DomEventPayload) -> Json? {
  self.detail_json_val
}

///|
/// Request stopping event propagation on the host DOM event.
pub fn DomEventPayload::stop_propagation(self : DomEventPayload) -> Unit {
  self.propagation_stopped = true
}

///|
/// Return whether `stopPropagation()` was requested on this payload.
pub fn DomEventPayload::is_propagation_stopped(self : DomEventPayload) -> Bool {
  self.propagation_stopped
}

///|
/// Property value attached to a rendered element (e.g. `input.value`, `checkbox.checked`).
#derive(Eq, Debug)
pub(all) enum PropValue {
  Str(String)
  Bool(Bool)
  Num(Double)
  Bytes(Bytes)
}

///|
/// Event binding attached to a `VNode` element.
pub struct EventBinding[Msg] {
  event : String
  prevent_default : PreventDefault
  handler : (DomEventPayload) -> Msg?
}

///|
/// Type-erased child component mount descriptor stored inside a parent `VNode`.
///
/// `mount_fn` receives two reconciliation-time `String` arguments:
/// the *reconciling parent's* `instance_path` (the component instance whose
/// render pass is dispatching this child — not the `ViewCtx` captured when
/// the node was constructed, which for content-slot subtrees built by an
/// outer component names the wrong parent) and the *effective* key assigned
/// by reconciliation: the declared `key`, plus a `#n` suffix when the same
/// (`comp_name`, `key`) pair repeats within one parent render pass (first
/// occurrence unsuffixed, second `#2`, third `#3`, skipping suffixes already
/// taken by an explicit key). Mount closures must build the child's
/// `instance_path` as
/// `parent_path + "/" + comp_name + "[" + effective_key + "]"` so content
/// children nest under the reconciling host and duplicate siblings get
/// distinct paths (and thus distinct `ViewCtx::id()`s).
pub struct ChildMount[Msg] {
  comp_name : String
  key : String
  props_dyn : Dyn
  mount_fn : (Dyn, (Dyn) -> Unit, RuntimeContext, String, String) -> ChildInstance
  // Opt-in carried from the NEW component definition at node-construction
  // time (`child`/`child_on` set it from their comp; feature nodes set
  // `false` — the implementation comp is unknown there, so the retained
  // instance's own flag governs). Reconciliation consults it ONLY after
  // the retained instance rejects the new props via the probe-only
  // `ChildInstance::accepts_props`: old-instance flag OR this flag opts
  // into dispose-and-remount; with neither set, the instance keeps BOTH
  // its old props and its mount-time emit handler (see
  // `child_reconcile_action`).
  remount_on_props_mismatch : Bool
  on_emit : (Dyn) -> Msg?
}

///|
/// Host-neutral rendered virtual node tree.
pub enum VNode[Msg] {
  Empty
  Text(String)
  DynText(() -> String)
  Fragment(Array[VNode[Msg]])
  Element(
    tag~ : String,
    key~ : String?,
    ref_name~ : String?,
    attrs~ : Array[(String, String)],
    dyn_attrs~ : Array[(String, () -> String)],
    props~ : Array[(String, PropValue)],
    events~ : Array[EventBinding[Msg]],
    children~ : Array[VNode[Msg]],
  )
  Child(ChildMount[Msg])
  BoundPlace(slot_name~ : String, item_key~ : String?, fallback~ : VNode[Msg]?)
  ClientOnly(key~ : String, fallback~ : VNode[Msg], child~ : VNode[Msg])
}

///|
/// Typed view node emitting messages of type `Msg` with child capability requirements `R`.
pub struct ViewNode[Msg, R] {
  priv raw : VNode[Msg]
  priv phantom : R?
}

///|
/// Extract the underlying host-neutral `VNode[Msg]` (used by `UiHtml`, `UiTesting`, and `UiDom`).
pub fn[Msg, R] ViewNode::to_vnode(self : ViewNode[Msg, R]) -> VNode[Msg] {
  let _ = self.phantom
  self.raw
}

///|
/// Wrap a raw `VNode[Msg]` into a typed `ViewNode[Msg, R]`.
pub fn[Msg, R] ViewNode::from_vnode(raw : VNode[Msg]) -> ViewNode[Msg, R] {
  { raw, phantom: None, }
}

///|
/// Construct an empty view node.
pub fn[Msg, R] ViewNode::empty() -> ViewNode[Msg, R] {
  { raw: Empty, phantom: None, }
}

///|
/// Construct a text view node.
pub fn[Msg, R] ViewNode::text(content : String) -> ViewNode[Msg, R] {
  { raw: Text(content), phantom: None, }
}

///|
/// Construct a fragment grouping multiple sibling `ViewNode`s without an extra wrapper tag.
pub fn[Msg, R] ViewNode::fragment(
  nodes : ArrayView[ViewNode[Msg, R]],
) -> ViewNode[Msg, R] {
  let out : Array[VNode[Msg]] = Array(capacity=nodes.length())
  for n in nodes {
    out.push(n.raw)
  }
  { raw: Fragment(out), phantom: None, }
}

///|
/// Widen a requirement-free `ViewNode[Msg, NoEnv]` into `ViewNode[Msg, R]`.
pub fn[Msg, R] ViewNode::relax(self : ViewNode[Msg, NoEnv]) -> ViewNode[Msg, R] {
  let _ = self.phantom
  { raw: self.raw, phantom: None, }
}

///|
/// Erase the phantom capability requirement `R`, yielding `ViewNode[Msg, NoEnv]`.
///
/// **Unsafe by intent.** `R` is a phantom parameter carrying nothing at
/// runtime, so erasure is runtime-free — but the resulting type no longer
/// records that the tree originated under capability `R`. Intended only for
/// erasure layers (e.g. packing a subtree into a type-erased slot or prop,
/// where the erased capability is re-established by the surrounding mount);
/// callers must guarantee the dropped capability is not needed by the
/// erased tree at its destination.
///
/// Invariant: capability `R` is NOT stored in the tree — it is resolved by
/// ancestor providers at runtime (the `RuntimeContext` layers/feature
/// handlers/shared environment current when the erased subtree is mounted
/// or rendered). The erased raw `VNode` is identical to the original, so
/// an erased subtree is safe ONLY while it remains under the same ancestor
/// chain that provided `R` (e.g. erased and re-placed within the same
/// parent view under the same mount). It is unsafe to move the erased
/// subtree out of that chain, in particular: moving it to a portal (a
/// different mount context/ancestor chain), re-mounting it under a
/// different root/window (different `RuntimeContext` and providers), or
/// caching it across runtimes and reusing it there (stale handlers/layers
/// from the originating runtime, or missing providers in the new one).
pub fn[Msg, R] ViewNode::forget_env(
  self : ViewNode[Msg, R],
) -> ViewNode[Msg, NoEnv] {
  ViewNode::from_vnode(self.to_vnode())
}

///|
fn[A, B] map_vnode(node : VNode[A], f : (A) -> B) -> VNode[B] {
  match node {
    Empty => Empty
    Text(s) => Text(s)
    DynText(g) => DynText(g)
    Fragment(items) => Fragment(items.map(fn(n) { map_vnode(n, f) }))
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
      let mapped_events = events.map(fn(ev) {
        let h = ev.handler
        {
          event: ev.event,
          prevent_default: ev.prevent_default,
          handler: fn(p) {
            match h(p) {
              Some(a) => Some(f(a))
              None => None
            }
          },
        }
      })
      let mapped_children = children.map(fn(c) { map_vnode(c, f) })
      Element(
        tag~,
        key~,
        ref_name~,
        attrs~,
        dyn_attrs~,
        props~,
        events=mapped_events,
        children=mapped_children,
      )
    }
    Child(cm) => {
      let prev_emit = cm.on_emit
      Child({
        comp_name: cm.comp_name,
        key: cm.key,
        props_dyn: cm.props_dyn,
        mount_fn: cm.mount_fn,
        remount_on_props_mismatch: cm.remount_on_props_mismatch,
        on_emit: fn(d) {
          match prev_emit(d) {
            Some(a) => Some(f(a))
            None => None
          }
        },
      })
    }
    BoundPlace(slot_name~, item_key~, fallback~) =>
      BoundPlace(
        slot_name~,
        item_key~,
        fallback=fallback.map(fn(fb) { map_vnode(fb, f) }),
      )
    ClientOnly(key~, fallback~, child~) =>
      ClientOnly(
        key~,
        fallback=map_vnode(fallback, f),
        child=map_vnode(child, f),
      )
  }
}

///|
/// Transform all emitted messages in this view tree via `f`.
pub fn[A, B, R] ViewNode::map(
  self : ViewNode[A, R],
  f : (A) -> B,
) -> ViewNode[B, R] {
  { raw: map_vnode(self.raw, f), phantom: self.phantom, }
}

///|
fn[Msg] collect_vnode_text(node : VNode[Msg], buf : StringBuilder) -> Unit {
  match node {
    Empty => ()
    Text(s) => buf.write_string(s)
    DynText(g) => buf.write_string(g())
    Fragment(items) =>
      for c in items {
        collect_vnode_text(c, buf)
      }
    Element(children~, ..) =>
      for c in children {
        collect_vnode_text(c, buf)
      }
    Child(_) => ()
    BoundPlace(fallback~, ..) =>
      match fallback {
        Some(fb) => collect_vnode_text(fb, buf)
        None => ()
      }
    ClientOnly(fallback~, child~, ..) => {
      ignore(fallback)
      collect_vnode_text(child, buf)
    }
  }
}

///|
/// Extract concatenated static/dynamic text content from a `ViewNode[Msg, R]`.
pub fn[Msg, R] ViewNode::text_of(self : ViewNode[Msg, R]) -> String {
  let buf = StringBuilder()
  collect_vnode_text(self.raw, buf)
  buf.to_string()
}

///|
/// Fluent element builder producing a `ViewNode[Msg, R]`.
pub struct ViewBuilder[Msg, R] {
  priv tag : String
  priv mut key_opt : String?
  priv mut ref_opt : String?
  priv attrs : Array[(String, String)]
  priv dyn_attrs : Array[(String, () -> String)]
  priv props : Array[(String, PropValue)]
  priv events : Array[EventBinding[Msg]]
  priv phantom : R?
}

///|
/// Create a new `ViewBuilder` for the given element `tag`.
pub fn[Msg, R] ViewBuilder::make(tag : String) -> ViewBuilder[Msg, R] {
  {
    tag,
    key_opt: None,
    ref_opt: None,
    attrs: [],
    dyn_attrs: [],
    props: [],
    events: [],
    phantom: None,
  }
}

///|
/// Set or overwrite a string attribute on the element.
pub fn[Msg, R] ViewBuilder::attr(
  self : ViewBuilder[Msg, R],
  name : String,
  value : String,
) -> ViewBuilder[Msg, R] {
  for i, pair in self.attrs {
    if pair.0 == name {
      self.attrs[i] = (name, value)
      return self
    }
  }
  self.attrs.push((name, value))
  self
}

///|
/// Bind a reactive fine-grained attribute evaluated inside a `render_effect` on `UiDom`
/// (bypassing full VDOM re-renders) and evaluated once during SSR and `TestHost` renders.
pub fn[Msg, R] ViewBuilder::dyn_attr(
  self : ViewBuilder[Msg, R],
  name : String,
  compute : () -> String,
) -> ViewBuilder[Msg, R] {
  for i, pair in self.dyn_attrs {
    if pair.0 == name {
      self.dyn_attrs[i] = (name, compute)
      return self
    }
  }
  self.dyn_attrs.push((name, compute))
  self
}

///|
/// Conditionally set (`""`) or remove a boolean HTML attribute.
pub fn[Msg, R] ViewBuilder::bool_attr(
  self : ViewBuilder[Msg, R],
  name : String,
  present : Bool,
) -> ViewBuilder[Msg, R] {
  if present {
    self.attr(name, "")
  } else {
    // Compact in place, preserving the order of the kept attributes.
    let attrs = self.attrs
    let mut w = 0
    for r in 0..<attrs.length() {
      let pair = attrs[r]
      if pair.0 != name {
        if w != r {
          attrs[w] = pair
        }
        w += 1
      }
    }
    attrs.truncate(w)
    self
  }
}

///|
/// Set a string property on the rendered element (e.g. `value`).
pub fn[Msg, R] ViewBuilder::prop_str(
  self : ViewBuilder[Msg, R],
  name : String,
  value : String,
) -> ViewBuilder[Msg, R] {
  for i, pair in self.props {
    if pair.0 == name {
      self.props[i] = (name, Str(value))
      return self
    }
  }
  self.props.push((name, Str(value)))
  self
}

///|
/// Set a boolean property on the rendered element (e.g. `checked`).
pub fn[Msg, R] ViewBuilder::prop_bool(
  self : ViewBuilder[Msg, R],
  name : String,
  value : Bool,
) -> ViewBuilder[Msg, R] {
  for i, pair in self.props {
    if pair.0 == name {
      self.props[i] = (name, Bool(value))
      return self
    }
  }
  self.props.push((name, Bool(value)))
  self
}

///|
/// Set a numeric property on the rendered element.
pub fn[Msg, R] ViewBuilder::prop_num(
  self : ViewBuilder[Msg, R],
  name : String,
  value : Double,
) -> ViewBuilder[Msg, R] {
  for i, pair in self.props {
    if pair.0 == name {
      self.props[i] = (name, Num(value))
      return self
    }
  }
  self.props.push((name, Num(value)))
  self
}

///|
/// Set a binary bytes property on the rendered element (e.g. `"batch"`, `"rgba"`).
pub fn[Msg, R] ViewBuilder::prop_bytes(
  self : ViewBuilder[Msg, R],
  name : String,
  value : Bytes,
) -> ViewBuilder[Msg, R] {
  for i, pair in self.props {
    if pair.0 == name {
      self.props[i] = (name, Bytes(value))
      return self
    }
  }
  self.props.push((name, Bytes(value)))
  self
}

///|
/// Set multiple string properties on the rendered element in a single call (`ElementBuilder.props`).
pub fn[Msg, R] ViewBuilder::props_str(
  self : ViewBuilder[Msg, R],
  props : ArrayView[(String, String)],
) -> ViewBuilder[Msg, R] {
  let mut b = self
  for pair in props {
    b = b.prop_str(pair.0, pair.1)
  }
  b
}

///|
/// Set multiple string attributes on the rendered element in a single call (`ElementBuilder.attrs`).
pub fn[Msg, R] ViewBuilder::attrs(
  self : ViewBuilder[Msg, R],
  attrs : ArrayView[(String, String)],
) -> ViewBuilder[Msg, R] {
  let mut b = self
  for pair in attrs {
    b = b.attr(pair.0, pair.1)
  }
  b
}

///|
/// Set the `id` attribute.
pub fn[Msg, R] ViewBuilder::id(
  self : ViewBuilder[Msg, R],
  value : String,
) -> ViewBuilder[Msg, R] {
  self.attr("id", value)
}

///|
/// Set the `class` attribute.
pub fn[Msg, R] ViewBuilder::class_name(
  self : ViewBuilder[Msg, R],
  value : String,
) -> ViewBuilder[Msg, R] {
  self.attr("class", value)
}

///|
/// Set the inline `style` attribute.
pub fn[Msg, R] ViewBuilder::style(
  self : ViewBuilder[Msg, R],
  value : String,
) -> ViewBuilder[Msg, R] {
  self.attr("style", value)
}

///|
/// Set the reconciliation `key` on this element.
pub fn[Msg, R] ViewBuilder::key(
  self : ViewBuilder[Msg, R],
  value : String,
) -> ViewBuilder[Msg, R] {
  self.key_opt = Some(value)
  self
}

///|
/// Attach an `ElemRef[N]` handle to this element.
pub fn[Msg, R, N] ViewBuilder::ref_(
  self : ViewBuilder[Msg, R],
  target : ElemRef[N],
) -> ViewBuilder[Msg, R] {
  self.ref_opt = Some(target.name())
  self
}

///|
/// Attach a fixed-message event handler.
pub fn[Msg, R] ViewBuilder::on(
  self : ViewBuilder[Msg, R],
  event : String,
  msg : Msg,
) -> ViewBuilder[Msg, R] {
  self.events.push({
    event,
    prevent_default: Never,
    handler: fn(_) { Some(msg) },
  })
  self
}

///|
/// Dispatch `msg` on `click`.
pub fn[Msg, R] ViewBuilder::on_click(
  self : ViewBuilder[Msg, R],
  msg : Msg,
) -> ViewBuilder[Msg, R] {
  self.on("click", msg)
}

///|
/// Dispatch `f(value)` on every `input` event.
pub fn[Msg, R] ViewBuilder::on_input(
  self : ViewBuilder[Msg, R],
  f : (String) -> Msg,
) -> ViewBuilder[Msg, R] {
  self.on_ex("input", fn(p) { Some(f(p.value())) })
}

///|
/// Dispatch `f(checked)` on `change` for checkboxes and switches.
pub fn[Msg, R] ViewBuilder::on_checked(
  self : ViewBuilder[Msg, R],
  f : (Bool) -> Msg,
) -> ViewBuilder[Msg, R] {
  self.on_ex("change", fn(p) { Some(f(p.checked())) })
}

///|
/// Dispatch `f(key)` on `keydown`; return `None` to ignore a key.
pub fn[Msg, R] ViewBuilder::on_key_down(
  self : ViewBuilder[Msg, R],
  f : (String) -> Msg?,
  prevent_default~ : Bool = false,
) -> ViewBuilder[Msg, R] {
  self.on_ex(
    "keydown",
    fn(p) { f(p.key()) },
    prevent_default=if prevent_default { WhenHandled } else { Never },
  )
}

///|
/// Dispatch `msg` on form `submit`, always calling `preventDefault()`.
pub fn[Msg, R] ViewBuilder::on_submit(
  self : ViewBuilder[Msg, R],
  msg : Msg,
) -> ViewBuilder[Msg, R] {
  self.on_ex("submit", fn(_) { Some(msg) }, prevent_default=Always)
}

///|
/// Attach a dynamic event handler with explicit `PreventDefault` policy.
pub fn[Msg, R] ViewBuilder::on_ex(
  self : ViewBuilder[Msg, R],
  event : String,
  handler : (DomEventPayload) -> Msg?,
  prevent_default~ : PreventDefault = Never,
) -> ViewBuilder[Msg, R] {
  self.events.push({ event, prevent_default, handler, })
  self
}

///|
/// Attach a dynamic event handler with boolean `prevent_default`.
pub fn[Msg, R] ViewBuilder::on_with(
  self : ViewBuilder[Msg, R],
  event : String,
  handler : (DomEventPayload) -> Msg?,
  prevent_default~ : Bool = false,
) -> ViewBuilder[Msg, R] {
  self.on_ex(
    event,
    handler,
    prevent_default=if prevent_default { WhenHandled } else { Never },
  )
}

///|
/// Render trusted raw HTML inside this element (`UiHtml` emits verbatim; `UiDom` syncs `innerHTML`).
pub fn[Msg, R] ViewBuilder::raw_html(
  self : ViewBuilder[Msg, R],
  html : String,
) -> ViewNode[Msg, R] {
  self.prop_str("__mbt_raw_html", html).to_node()
}

///|
/// Attach an element-level mount callback identifier (`UiDom::on_mount`).
pub fn[Msg, R] ViewBuilder::mount_id(
  self : ViewBuilder[Msg, R],
  id : String,
) -> ViewBuilder[Msg, R] {
  self.prop_str("__mbt_mount_id", id)
}

///|
/// Finalize this element with zero children.
pub fn[Msg, R] ViewBuilder::to_node(
  self : ViewBuilder[Msg, R],
) -> ViewNode[Msg, R] {
  {
    raw: Element(
      tag=self.tag,
      key=self.key_opt,
      ref_name=self.ref_opt,
      attrs=self.attrs,
      dyn_attrs=self.dyn_attrs,
      props=self.props,
      events=self.events,
      children=[],
    ),
    phantom: self.phantom,
  }
}

///|
/// Finalize this element with a single text child.
pub fn[Msg, R] ViewBuilder::text_child(
  self : ViewBuilder[Msg, R],
  content : String,
) -> ViewNode[Msg, R] {
  {
    raw: Element(
      tag=self.tag,
      key=self.key_opt,
      ref_name=self.ref_opt,
      attrs=self.attrs,
      dyn_attrs=self.dyn_attrs,
      props=self.props,
      events=self.events,
      children=[Text(content)],
    ),
    phantom: self.phantom,
  }
}

///|
/// Finalize this element with a reactive fine-grained text child.
pub fn[Msg, R] ViewBuilder::dyn_text_child(
  self : ViewBuilder[Msg, R],
  compute : () -> String,
) -> ViewNode[Msg, R] {
  {
    raw: Element(
      tag=self.tag,
      key=self.key_opt,
      ref_name=self.ref_opt,
      attrs=self.attrs,
      dyn_attrs=self.dyn_attrs,
      props=self.props,
      events=self.events,
      children=[DynText(compute)],
    ),
    phantom: self.phantom,
  }
}

///|
/// Finalize this element with child `ViewNode`s.
pub fn[Msg, R] ViewBuilder::children(
  self : ViewBuilder[Msg, R],
  nodes : ArrayView[ViewNode[Msg, R]],
) -> ViewNode[Msg, R] {
  let out : Array[VNode[Msg]] = Array(capacity=nodes.length())
  for n in nodes {
    out.push(n.raw)
  }
  {
    raw: Element(
      tag=self.tag,
      key=self.key_opt,
      ref_name=self.ref_opt,
      attrs=self.attrs,
      dyn_attrs=self.dyn_attrs,
      props=self.props,
      events=self.events,
      children=out,
    ),
    phantom: self.phantom,
  }
}

///|
/// View helper context (`h`) passed to a component's `view` callback.
pub struct ViewCtx[Props] {
  priv props_val : Props
  priv instance_path : String
  priv queries_map : Map[String, Dyn]
  priv running_cmds : Map[String, Bool]
  priv shared_env : Map[Int32, SharedProviderEntry]
}

///|
/// Create a standalone `ViewCtx` with `props` (for pure view helpers and tests).
pub fn[Props] ViewCtx::make(props : Props) -> ViewCtx[Props] {
  {
    props_val: props,
    instance_path: "root",
    queries_map: Map([]),
    running_cmds: Map([]),
    shared_env: Map([]),
  }
}

///|
/// Read the component's current `Props`.
pub fn[Props] ViewCtx::props(self : ViewCtx[Props]) -> Props {
  self.props_val
}

///|
/// Return a deterministic DOM id scoped to the current component instance.
pub fn[Props] ViewCtx::id(
  self : ViewCtx[Props],
  name : String,
  key? : String,
) -> String {
  let base = self.instance_path + "-" + name
  match key {
    Some(k) => base + "-" + k
    None => base
  }
}

///|
/// Start building an element of the given `tag` name (e.g. `"div"`, `"button"`).
pub fn[Props, Msg, R] ViewCtx::el(
  self : ViewCtx[Props],
  tag : String,
) -> ViewBuilder[Msg, R] {
  ignore(self)
  ViewBuilder::make(tag)
}

///|
/// Render `fallback` during SSR (recording `"~deferred"`), and mount `child` on the client.
pub fn[Props, Msg, R] ViewCtx::client_only(
  self : ViewCtx[Props],
  fallback~ : ViewNode[Msg, R] = ViewNode::empty(),
  child : ViewNode[Msg, R],
  key~ : String = "0",
) -> ViewNode[Msg, R] {
  ignore(self)
  {
    raw: ClientOnly(key~, fallback=fallback.raw, child=child.raw),
    phantom: None,
  }
}

///|
/// Build a text node inside `ViewCtx`.
pub fn[Props, Msg, R] ViewCtx::text(
  self : ViewCtx[Props],
  value : String,
) -> ViewNode[Msg, R] {
  ignore(self)
  ViewNode::text(value)
}

///|
/// Build a fine-grained reactive text node backed by a `Signal` closure.
pub fn[Props, Msg, R] ViewCtx::dyn_text(
  self : ViewCtx[Props],
  compute : () -> String,
) -> ViewNode[Msg, R] {
  ignore(self)
  { raw: DynText(compute), phantom: None, }
}

///|
/// Read a reactive `Signal[T]` during rendering (tracks reads on the active graph).
pub fn[Props, T] ViewCtx::read_signal(
  self : ViewCtx[Props],
  sig : Signal[T],
) -> T {
  ignore(self)
  sig.get()
}

///|
/// Read a read-only reactive source (`ReadSignal[T]`) during rendering.
pub fn[Props, T] ViewCtx::read(
  self : ViewCtx[Props],
  source : ReadSignal[T],
) -> T {
  ignore(self)
  source.get()
}

///|
/// Observe a pure `Eq`-pruned projection of a `Signal[T]` without allocating an extra `Memo`.
pub fn[Props, T, U : Eq] ViewCtx::select(
  self : ViewCtx[Props],
  sig : Signal[T],
  project : (T) -> U,
) -> U {
  ignore(self)
  sig.select(project)
}

///|
/// Read a declarative component query slot's raw packed result by name (used by `QuerySlot::read`).
pub fn[Props] ViewCtx::read_query_dyn(
  self : ViewCtx[Props],
  name : String,
) -> Dyn? {
  self.queries_map.get(name)
}

///|
/// Return whether a named command (optionally scoped by `group_key`) is currently in flight.
pub fn[Props] ViewCtx::is_running_key(
  self : ViewCtx[Props],
  cmd_name : String,
  group_key? : String,
) -> Bool {
  let k = match group_key {
    Some(gk) => cmd_name + ":" + gk
    None => cmd_name
  }
  self.running_cmds.get(k).unwrap_or(false)
}
