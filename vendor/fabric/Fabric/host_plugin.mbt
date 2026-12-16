///|
/// Zero-FFI `HostPlugin` and optional `TransformComposer` extension contracts.
/// Allows optional subsystems (e.g. `mbt-webgpu`, `mbt-webaudio`, custom motion
/// compositors) to attach to a `Fabric` host on demand while keeping pure-native
/// Mode 3 builds free of unused FFI symbols.

///|
/// High-level capability categories declared by a `HostPlugin`.
#derive(Eq, @debug.Debug)
pub(all) enum PluginCapability {
  GpuSurface
  WebAudio
  CustomView
  PlatformService
}

///|
/// Per-frame timing and window-state snapshot delivered to attached `HostPlugin`s.
#derive(Eq, @debug.Debug)
pub(all) struct PluginFrameContext {
  now_ms : Double
  dt_ms : Double
  window_active : Bool
}

///|
/// Construct a `PluginFrameContext`.
pub fn PluginFrameContext::new(
  now_ms~ : Double = 0.0,
  dt_ms~ : Double = 0.0,
  window_active~ : Bool = true,
) -> PluginFrameContext {
  { now_ms, dt_ms, window_active, }
}

///|
/// Object-safe zero-FFI lifecycle contract implemented by optional host plugins.
pub(open) trait HostPlugin {
  fn plugin_id(Self) -> String
  fn capabilities(Self) -> Array[PluginCapability]
  fn on_attach(Self) -> Unit
  fn on_detach(Self) -> Unit
  fn on_frame(Self, PluginFrameContext) -> Bool
}

///|
/// Optional object-safe transform composition hook allowing an external motion
/// or gesture plugin to layer additive transforms over a node's base `Transform2D`.
pub(open) trait TransformComposer {
  fn compose_transform(Self, Int32, @FabricStyle.Transform2D) -> @FabricStyle.Transform2D
}

///|
/// Registry managing attached `HostPlugin`s and an optional `TransformComposer`.
pub struct HostPluginRegistry {
  priv plugins : Array[&HostPlugin]
  priv mut composer : &TransformComposer?
}

///|
/// Create an empty `HostPluginRegistry`.
pub fn HostPluginRegistry::new() -> HostPluginRegistry {
  { plugins: [], composer: None, }
}

///|
/// Return the number of currently attached plugins.
pub fn HostPluginRegistry::len(self : HostPluginRegistry) -> Int32 {
  self.plugins.length()
}

///|
/// Return `true` when a plugin with `id` is currently registered.
pub fn HostPluginRegistry::has_plugin(
  self : HostPluginRegistry,
  id : String,
) -> Bool {
  for p in self.plugins {
    if p.plugin_id() == id {
      return true
    }
  }
  false
}

///|
/// Attach `plugin` if no plugin with the same `plugin_id()` is already registered.
/// Calls `plugin.on_attach()` and returns `true` on success.
pub fn HostPluginRegistry::register(
  self : HostPluginRegistry,
  plugin : &HostPlugin,
) -> Bool {
  let id = plugin.plugin_id()
  if self.has_plugin(id) {
    return false
  }
  self.plugins.push(plugin)
  plugin.on_attach()
  true
}

///|
/// Detach and remove the plugin with `id`, invoking `on_detach()`.
pub fn HostPluginRegistry::unregister(
  self : HostPluginRegistry,
  id : String,
) -> Bool {
  for i = 0; i < self.plugins.length(); i = i + 1 {
    if self.plugins[i].plugin_id() == id {
      let removed = self.plugins.remove(i)
      removed.on_detach()
      return true
    }
  }
  false
}

///|
/// Detach all registered plugins in reverse attachment order and clear the composer.
pub fn HostPluginRegistry::clear(self : HostPluginRegistry) -> Unit {
  while !self.plugins.is_empty() {
    match self.plugins.pop() {
      Some(p) => p.on_detach()
      None => ()
    }
  }
  self.composer = None
}

///|
/// Step all registered plugins for the current frame.
/// Returns `true` if at least one plugin requests another display frame.
pub fn HostPluginRegistry::step_frame(
  self : HostPluginRegistry,
  ctx : PluginFrameContext,
) -> Bool {
  let mut wants_more = false
  for p in self.plugins {
    if p.on_frame(ctx) {
      wants_more = true
    }
  }
  wants_more
}

///|
/// Install or clear the optional `TransformComposer`.
pub fn HostPluginRegistry::set_transform_composer(
  self : HostPluginRegistry,
  composer : &TransformComposer?,
) -> Unit {
  self.composer = composer
}

///|
/// Compose `base` with the installed `TransformComposer` (if any), returning `base`
/// unchanged when no composer is installed.
pub fn HostPluginRegistry::compose_node_transform(
  self : HostPluginRegistry,
  node_id : Int32,
  base : @FabricStyle.Transform2D,
) -> @FabricStyle.Transform2D {
  match self.composer {
    Some(c) => c.compose_transform(node_id, base)
    None => base
  }
}
