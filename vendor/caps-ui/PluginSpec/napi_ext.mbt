///|
/// Optional Mode 1/2 native N-API addon declaration bundled with a plugin.
#derive(Eq, Debug)
pub(all) struct NapiAddonDecl {
  name : String
  path : String?
  static_symbol : String?
  sha256 : String?
}

///|
pub fn NapiAddonDecl::new(
  name~ : String,
  path? : String,
  static_symbol? : String,
  sha256? : String,
) -> NapiAddonDecl {
  { name, path, static_symbol, sha256, }
}

///|
/// Open extension key storing `NapiAddonDecl` entries inside `FeaturePlugin.extensions`.
pub let napi_addon_ext : @CapMount.ExtensionTag[NapiAddonDecl] = @CapMount.ExtensionTag::new(
  "napi_addon",
)

///|
/// Attach an optional Hermes N-API addon declaration onto `FeaturePlugin.extensions`.
pub fn[Node] FeaturePlugin::with_napi_addon(
  self : FeaturePlugin[Node],
  addon : NapiAddonDecl,
) -> FeaturePlugin[Node] {
  self.with_extension(napi_addon_ext, addon)
}
