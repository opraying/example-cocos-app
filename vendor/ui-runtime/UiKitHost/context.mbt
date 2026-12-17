///|
/// Custom component handler API (`register_component`): the mutable
/// context passed to custom render / command callbacks.

///|
/// Mutable runtime context passed into custom `KitComponentHandler` render and
/// command callbacks on `UiKitHostRegistry`.
pub struct KitComponentContext {
  priv id : Int32
  priv component_tag : String
  priv props : Map[String, @UiHostCore.HostPropValue]
  priv emit_fn : (String, Array[@UiHostCore.HostPropValue]) -> Unit
  priv bump_fn : () -> Unit
  priv mark_projected : (String, String) -> Unit
}

///|
pub fn KitComponentContext::node_id(self : KitComponentContext) -> Int32 {
  self.id
}

///|
pub fn KitComponentContext::tag(self : KitComponentContext) -> String {
  self.component_tag
}

///|
pub fn KitComponentContext::prop_str(
  self : KitComponentContext,
  key : String,
  default~ : String = "",
) -> String {
  prop_str(self.props, key, default~)
}

///|
pub fn KitComponentContext::prop_bool(
  self : KitComponentContext,
  key : String,
  default~ : Bool = false,
) -> Bool {
  prop_bool(self.props, key, default~)
}

///|
pub fn KitComponentContext::prop_num(
  self : KitComponentContext,
  key : String,
  default~ : Double = 0.0,
) -> Double {
  prop_num(self.props, key, default~)
}

///|
pub fn KitComponentContext::prop_bytes(
  self : KitComponentContext,
  key : String,
) -> Bytes? {
  match self.props.get(key) {
    Some(Bytes(bs)) => Some(bs)
    _ => None
  }
}

///|
pub fn KitComponentContext::set_prop_state(
  self : KitComponentContext,
  key : String,
  value : @UiHostCore.HostPropValue,
) -> Unit {
  self.props.set(key, value)
  (self.bump_fn)()
}

///|
pub fn KitComponentContext::emit(
  self : KitComponentContext,
  name : String,
  args : Array[@UiHostCore.HostPropValue],
) -> Unit {
  (self.emit_fn)(name, args)
}

///|
pub fn KitComponentContext::slot_anchor(
  self : KitComponentContext,
  slot_name : String,
  class~ : String = "",
) -> @Ui.ViewNode[Int32, @Ui.NoEnv] {
  (self.mark_projected)(slot_name, class)
  let r : @Ui.ElemRef[Unit] = @Ui.elem_ref(
    kit_slot_ref_name(self.id, slot_name),
  )
  let vb = @Ui.ViewBuilder::make("ui:vstack")
    .key("__kit_slot:\{slot_name}")
    .ref_(r)
    .attr("data-slot", slot_name)
    .prop_str("testid", "\{self.component_tag}:\{slot_name}:anchor")
  if class.is_empty() {
    vb.to_node()
  } else {
    vb.prop_str("class", class).to_node()
  }
}

///|
/// Extensible hosted component registration handler for `UiKitHostRegistry`.
pub struct KitComponentHandler {
  render : (KitComponentContext) -> @Ui.ViewNode[Int32, @Ui.NoEnv]
  command : ((KitComponentContext, String, String) -> Result[
    String,
    KitHostError,
  ])?
  command_value : ((KitComponentContext, String, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    KitHostError,
  ])?
  is_overlay : Bool
  default_slot : String
}

///|
pub fn KitComponentHandler::make(
  render~ : (KitComponentContext) -> @Ui.ViewNode[Int32, @Ui.NoEnv],
  command? : (KitComponentContext, String, String) -> Result[
    String,
    KitHostError,
  ],
  command_value? : (KitComponentContext, String, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    KitHostError,
  ],
  is_overlay~ : Bool = false,
  default_slot~ : String = "default",
) -> KitComponentHandler {
  { render, command, command_value, is_overlay, default_slot, }
}
