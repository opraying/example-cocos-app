///|
/// Pure-Msg view facade bridge (`UiKitAuthoring/ctx_bridge.mbt`): allows pure
/// `() -> @Ui.ViewNode[Msg, R]` views (which do not take a `@Ui.ViewCtx`) to
/// mount `@UiKitComponents` facade entries against the nearest ancestor
/// `KitEnv` (`kit_env_slot`), without calling the frozen `@UiKit.*` layer.

///|
pub let kit_ctx_props_key : @Ui.SlotKey[
  (@Ui.ViewCtx[@Ui.Dyn]) -> @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv],
] = @Ui.SlotKey::new()

///|
let kit_ctx_bridge_comp : @Ui.UiEmitComp[
  @Ui.Dyn,
  Unit,
  @Ui.Dyn,
  @Ui.Dyn,
  @Ui.NoEnv,
] = @Ui.UiEmitComp::make(
  "KitCtxBridge",
  remount_on_props_mismatch=true,
  init=fn(ctx) { ctx.set(()) },
  update=fn(ctx, msg) { ctx.emit(msg) },
  view=fn(h, _m) {
    match kit_ctx_props_key.unpack(h.props()) {
      Some(render) => render(h)
      None => @Ui.ViewNode::empty()
    }
  },
)

///|
/// Bridge a pure `ViewNode` builder into a static `@Ui.UiEmitComp` whose `view`
/// receives a live `@Ui.ViewCtx` connected to the nearest ancestor `KitEnv`.
///
/// Pass a module-level `content_key` when `render` mounts stateful/reactive
/// components whose inner emit chain must stay stable across parent re-renders.
pub fn[Msg, R] with_kit_ctx(
  render : (@Ui.ViewCtx[@Ui.Dyn]) -> @Ui.ViewNode[Msg, R],
  key? : String,
  content_key? : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[Msg, R] {
  let mk = match content_key {
    Some(k) => k
    None => @Ui.SlotKey::new()
  }
  let packed_render = fn(
    h : @Ui.ViewCtx[@Ui.Dyn],
  ) -> @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv] {
    pack_content(render(h), mk)
  }
  @Ui.ViewCtx::make(())
  .child_on(
    kit_ctx_bridge_comp,
    kit_ctx_props_key.pack(packed_render),
    on_emit=content_on_emit(mk),
    key?,
  )
  .relax()
}
