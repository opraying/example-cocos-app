///|
/// Abstract view-host session surface needed by custom view plugins and `GpuViews`.
/// Concrete hosts (`UiHost.UiHostSession[Node]::view_context()`) construct this
/// handle so plugins and portable packages depend only on `opraying/ui-core`
/// rather than `opraying/ui-host`.
pub struct ViewSessionContext[Node] {
  priv define_view_fn : (String, HostCustomViewSpec[Node]) -> Unit
  priv register_op_namespace_fn : (
    String,
    (String, Int32?, HostPropValue) -> Result[HostPropValue, String],
  ) -> Unit
  priv add_after_flush_hook_fn : (() -> Unit) -> () -> Unit
  priv add_dispose_hook_fn : (() -> Unit) -> Unit
  priv has_native_view_fn : (String) -> Bool
  priv surface : SurfaceDyn?
}

///|
pub fn[Node] ViewSessionContext::new(
  define_view~ : (String, HostCustomViewSpec[Node]) -> Unit = fn(_, _) { () },
  register_op_namespace~ : (
    String,
    (String, Int32?, HostPropValue) -> Result[HostPropValue, String],
  ) -> Unit = fn(_, _) { () },
  add_after_flush_hook~ : (() -> Unit) -> () -> Unit = fn(_) { fn() { () } },
  add_dispose_hook~ : (() -> Unit) -> Unit = fn(_) { () },
  has_native_view~ : (String) -> Bool = fn(_) { false },
  surface? : SurfaceDyn,
) -> ViewSessionContext[Node] {
  {
    define_view_fn: define_view,
    register_op_namespace_fn: register_op_namespace,
    add_after_flush_hook_fn: add_after_flush_hook,
    add_dispose_hook_fn: add_dispose_hook,
    has_native_view_fn: has_native_view,
    surface,
  }
}

///|
pub fn[Node] ViewSessionContext::define_view(
  self : ViewSessionContext[Node],
  name : String,
  spec : HostCustomViewSpec[Node],
) -> Unit {
  (self.define_view_fn)(name, spec)
}

///|
pub fn[Node] ViewSessionContext::register_op_namespace(
  self : ViewSessionContext[Node],
  prefix : String,
  handler : (String, Int32?, HostPropValue) -> Result[HostPropValue, String],
) -> Unit {
  (self.register_op_namespace_fn)(prefix, handler)
}

///|
pub fn[Node] ViewSessionContext::add_after_flush_hook(
  self : ViewSessionContext[Node],
  hook : () -> Unit,
) -> () -> Unit {
  (self.add_after_flush_hook_fn)(hook)
}

///|
pub fn[Node] ViewSessionContext::add_dispose_hook(
  self : ViewSessionContext[Node],
  hook : () -> Unit,
) -> Unit {
  (self.add_dispose_hook_fn)(hook)
}

///|
pub fn[Node] ViewSessionContext::has_native_view(
  self : ViewSessionContext[Node],
  name : String,
) -> Bool {
  (self.has_native_view_fn)(name)
}

///|
/// Recover the typed live host surface `S` attached via `SurfaceSlot::pack`, if matching.
pub fn[Node, S] ViewSessionContext::host_surface(
  self : ViewSessionContext[Node],
  slot : SurfaceSlot[S],
) -> S? {
  match self.surface {
    Some(box_val) => slot.unpack(box_val)
    None => None
  }
}
