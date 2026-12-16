///|
/// Hook for composite components (ui-kit) mounted by component name: bare
/// built-in names (`Dialog`) or namespaced third-party `<ns>:<Name>`. Every
/// non-`ui:` tag routes here.
/// The implementation lives next to the component library (an adapter over
/// ui-native's kit registry); `HostGuestUi` only routes to it.
///
/// Instances are real kernel nodes (anchor containers), so tree ops,
/// DevTools and layout audit treat them like any other node. Children are
/// placed into named slots: the guest sets a `slot` prop on the child, then
/// inserts it under the component.
pub(open) trait ComponentHost {
  /// Component name → kernel anchor node id.
  fn create(Self, String) -> Result[Int32, @HostValue.HostError]
  fn is_component(Self, Int32) -> Bool
  fn set_prop(Self, Int32, String, @HostValue.HostArg) -> Result[
    Unit,
    @HostValue.HostError,
  ]
  fn unset_prop(Self, Int32, String) -> Result[Unit, @HostValue.HostError]
  /// Insert `child` into `slot` (`None` = default slot) before `before`.
  fn insert(Self, Int32, Int32, String?, Int32?) -> Result[
    Unit,
    @HostValue.HostError,
  ]
  fn remove(Self, Int32, Int32) -> Result[Unit, @HostValue.HostError]
  /// Component action (`open`, `scroll_to_index`, …) on node `id` with the
  /// guest's typed argument, forwarded unchanged (`Bytes` included).
  fn command(Self, Int32, String, @HostValue.HostArg) -> Result[
    @HostValue.HostRet,
    @HostValue.HostError,
  ]
  fn destroy(Self, Int32) -> Unit
  fn drain_events(Self) -> Array[GuestEvent]
}
