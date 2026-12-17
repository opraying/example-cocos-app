///|
/// Map a `UiKitAuthoring` component name to the `ui:custom:<name>` view
/// required by its `Realization::System` implementation, if any.
pub fn required_system_custom_view(component_name : String) -> String? {
  match component_name {
    "Switch" => Some("switch")
    _ => None
  }
}

///|
/// Build a cross-backend `KitEnv` binding `components` (default: `["Switch"]`)
/// to `Realization::System` based on what native custom views are actually
/// registered on `session`.
/// - When a component requires a `ui:custom:<view>` (`required_system_custom_view`)
///   and `session.has_native_view(view)` is `false`:
///   - `strict=true`: returns `Err(MissingImpl(component, System))` (never falls back silently).
///   - `strict=false`: leaves that component on `Styled`.
pub fn[Node] authoring_system_env(
  session : @UiHost.UiHostSession[Node],
  skin? : @UiKitSkinCore.Skin,
  registry? : @UiKitAuthoring.ComponentRegistry,
  components~ : Array[String] = ["Switch"],
  strict~ : Bool = true,
  dark~ : Bool = false,
  window_active~ : Bool = true,
) -> Result[@UiKitAuthoring.KitEnv, @UiKitAuthoring.RegisterError] {
  let mut env = @UiKitAuthoring.KitEnv::new(
    skin.unwrap_or(@UiKitSkinCore.default_skin()),
    registry.unwrap_or_else(host_catalog_registry),
    @UiKitSpec.AgentRegistry::new(),
    dark~,
    window_active~,
  )
  for comp in components {
    match required_system_custom_view(comp) {
      Some(view_name) if !session.has_native_view(view_name) =>
        if strict {
          return Err(
            @UiKitAuthoring.RegisterError::MissingImpl(
              comp,
              @UiKitAuthoring.Realization::System,
            ),
          )
        } else {
          continue
        }
      _ => ()
    }
    match env.with_binding(comp, @UiKitAuthoring.Realization::System) {
      Ok(next) => env = next
      Err(e) => if strict { return Err(e) }
    }
  }
  Ok(env)
}
