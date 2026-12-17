///|
/// Return all N-API addon declarations attached across plugins in registration order.
pub fn[Node] PluginBundle::napi_addons(
  self : PluginBundle[Node],
) -> Array[@PluginSpec.NapiAddonDecl] {
  self.extensions(@PluginSpec.napi_addon_ext)
}
