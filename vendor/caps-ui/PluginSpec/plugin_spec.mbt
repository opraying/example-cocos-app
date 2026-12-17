///|
/// A self-contained third-party or feature extension using stateless factories
/// so one `PluginBundle` installs cleanly across multiple windows and hosts:
/// - `caps`: `AnyCapDef` stateless capability definitions (`CapMount::def`)
/// - `views`: `(name, (ViewSessionContext[Node]) -> HostCustomViewSpec[Node])` leaf view factories (use `stateless_view` when session access is not needed)
/// - `allow_system_view_override`: opt-in to replace built-in system custom views
/// - `kit_defs`: authoring `ComponentDef` installers for `KitEnv`
/// - `system_components`: explicit `Realization::System` components required from the host
/// - `extensions`: open `CapMount::ExtensionBag` for host-specific handlers/metadata (e.g. N-API addon decls or `UiNativePlugins::kit_handler_ext`)
pub struct FeaturePlugin[Node] {
  name : String
  version : String
  caps : Array[@CapMount.AnyCapDef]
  views : Array[
    (
      String,
      (@UiHostCore.ViewSessionContext[Node]) -> @UiHostCore.HostCustomViewSpec[
        Node,
      ],
    ),
  ]
  allow_system_view_override : Bool
  kit_defs : Array[
    (@UiKitAuthoring.ComponentRegistry) -> Result[
      Unit,
      @UiKitAuthoring.RegisterError,
    ],
  ]
  system_components : Array[String]
  extensions : @CapMount.ExtensionBag
}

///|
/// Lift a stateless view factory `() -> HostCustomViewSpec[Node]` into `FeaturePlugin.views`.
pub fn[Node] stateless_view(
  name : String,
  make : () -> @UiHostCore.HostCustomViewSpec[Node],
) -> (
  String,
  (@UiHostCore.ViewSessionContext[Node]) -> @UiHostCore.HostCustomViewSpec[Node],
) {
  (name, fn(_) { make() })
}

///|
pub fn[Node] FeaturePlugin::new(
  name~ : String,
  version~ : String = "0.1.0",
  caps~ : Array[@CapMount.AnyCapDef] = [],
  views~ : Array[
    (
      String,
      (@UiHostCore.ViewSessionContext[Node]) -> @UiHostCore.HostCustomViewSpec[
        Node,
      ],
    ),
  ] = [],
  allow_system_view_override~ : Bool = false,
  kit_defs~ : Array[
    (@UiKitAuthoring.ComponentRegistry) -> Result[
      Unit,
      @UiKitAuthoring.RegisterError,
    ],
  ] = [],
  system_components~ : Array[String] = [],
  extensions? : @CapMount.ExtensionBag,
) -> FeaturePlugin[Node] {
  let bag = match extensions {
    Some(b) => b.copy()
    None => @CapMount.ExtensionBag::new()
  }
  {
    name,
    version,
    caps,
    views,
    allow_system_view_override,
    kit_defs,
    system_components,
    extensions: bag,
  }
}

///|
/// Return a copy of this plugin with `value` attached under typed `tag`.
pub fn[Node, T] FeaturePlugin::with_extension(
  self : FeaturePlugin[Node],
  tag : @CapMount.ExtensionTag[T],
  value : T,
) -> FeaturePlugin[Node] {
  let bag = self.extensions.copy()
  bag.add(tag, value)
  { ..self, extensions: bag, }
}

///|
/// Read all extension entries attached under `tag` in insertion order.
pub fn[Node, T] FeaturePlugin::get_extensions(
  self : FeaturePlugin[Node],
  tag : @CapMount.ExtensionTag[T],
) -> Array[T] {
  self.extensions.get_all(tag)
}
