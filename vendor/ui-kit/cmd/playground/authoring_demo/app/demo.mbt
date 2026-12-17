///|
/// Authoring demo app (Component Authoring P1 integration slice): mounts the
/// `UiKitAuthoring` builtin components (`Switch`, `Dialog`) through
/// `kit_env_share` — the root env binds `Switch` to its Styled realization,
/// and a subtree component overrides the env with `Switch` bound to System
/// (the `NSSwitch`-backed `Custom("switch")` spec registered on the session
/// by the macOS entry). The `Dialog` is open on launch; the button inside its
/// content increments the counter label in the main view.
///
/// Runtime proof is the headless gate-④ test in `UiAppKit`
/// (`appkit_authoring_test.mbt`); this package only needs to build.

///|
pub enum AuthoringDemoMsg {
  Increment
  OpenDialog
}

///|
pub struct AuthoringDemoModel {
  env_ref : @UiKitAuthoring.KitEnvRef
  system_panel : @Ui.UiComp[Unit, SystemPanelModel, Unit, @Ui.NoEnv]
  styled_sig : @Reactive.Signal[Bool]
  dialog_open : @Reactive.Signal[Bool]
  count : Int32
}

///|
pub struct SystemPanelModel {
  env_ref : @UiKitAuthoring.KitEnvRef
  sig : @Reactive.Signal[Bool]
}

///|
fn make_system_panel(
  env_ref : @UiKitAuthoring.KitEnvRef,
  sig : @Reactive.Signal[Bool],
) -> @Ui.UiComp[Unit, SystemPanelModel, Unit, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "AuthoringDemoSystemPanel",
    init=fn(ctx) { ctx.set({ env_ref, sig, }) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    // Subtree env override: descendants see this panel's env (Switch bound
    // to System via `KitEnv::with_binding`), shadowing the root env.
    shares=[
      @UiKitAuthoring.kit_env_share(fn(m : SystemPanelModel) { Some(m.env_ref) }),
    ],
    view=fn(h, model) {
      @UiKitAuthoring.switch(
        h,
        checked=model.sig,
        on_change=fn(next, _) { ignore(model.sig.set(next)) },
        testid="demo-system-switch",
      )
    },
  )
}

///|
fn make_authoring_demo_comp(
  model : AuthoringDemoModel,
) -> @Ui.UiComp[Unit, AuthoringDemoModel, AuthoringDemoMsg, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "AuthoringDemoApp",
    init=fn(ctx) { ctx.set(model) },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        Increment => ctx.set({ ..m, count: m.count + 1, })
        OpenDialog => {
          ignore(m.dialog_open.set(true))
          ctx.set(m)
        }
      }
    },
    shares=[
      @UiKitAuthoring.kit_env_share(fn(m : AuthoringDemoModel) {
        Some(m.env_ref)
      }),
    ],
    view=fn(h, model) {
      // (a) Styled Switch: the root env's default binding.
      let styled = @UiKitAuthoring.switch(
        h,
        checked=model.styled_sig,
        on_change=fn(next, _) { ignore(model.styled_sig.set(next)) },
        testid="demo-styled-switch",
      )
      // (b) System Switch: the subtree panel carries the
      // `env.with_binding("Switch", System)`-derived env.
      let system = h.child(model.system_panel, ())
      // (c) Dialog whose content button increments the counter label.
      let content = @UiNative.vstack(
        spacing=10.0,
        padding=@UiHostCore.Insets::all(14.0),
        fill_cross=true,
        [
          @UiNative.label(
            "Dialog content",
            font_size=14.0,
            weight=Semibold,
            color=Primary,
          ),
          @UiNative.label(
            "This button dispatches Increment to the parent model.",
            font_size=12.0,
            color=Secondary,
          ),
          @UiNative.button(
            "Increment",
            on_press=AuthoringDemoMsg::Increment,
            testid="demo-increment-btn",
          ),
        ],
      )
      let dialog : @Ui.ViewNode[AuthoringDemoMsg, @Ui.NoEnv] = @UiKitAuthoring.dialog(
        h,
        content,
        open=model.dialog_open,
        on_close=fn(_) { ignore(model.dialog_open.set(false)) },
        testid="demo-dialog",
      )
      let switches_card = @UiNative.vstack(
        spacing=12.0,
        padding=@UiHostCore.Insets::all(16.0),
        fill_cross=true,
        surface=Card,
        corner_radius=10.0,
        [
          @UiNative.hstack(spacing=12.0, align=Center, [
            @UiNative.label("Styled switch", color=Primary),
            @UiNative.spacer(),
            styled,
          ]),
          @UiNative.divider(),
          @UiNative.hstack(spacing=12.0, align=Center, [
            @UiNative.label("System switch (NSSwitch)", color=Primary),
            @UiNative.spacer(),
            system,
          ]),
        ],
      )
      let counter_card = @UiNative.hstack(
        spacing=12.0,
        padding=@UiHostCore.Insets::all(16.0),
        align=Center,
        fill_cross=true,
        surface=Card,
        corner_radius=10.0,
        [
          @UiNative.label(
            "Count: \{model.count}",
            font_size=14.0,
            weight=Medium,
            color=Primary,
          ),
          @UiNative.spacer(),
          @UiNative.button(
            "Open dialog",
            on_press=AuthoringDemoMsg::OpenDialog,
            testid="demo-open-dialog-btn",
          ),
        ],
      )
      @UiNative.vstack(
        spacing=14.0,
        padding=@UiHostCore.Insets::make(
          top=10.0,
          bottom=20.0,
          left=20.0,
          right=20.0,
        ),
        fill_cross=true,
        grow=true,
        surface=Window,
        titlebar_safe_area=true,
        window_drag=true,
        [
          @UiNative.vstack(spacing=2.0, [
            @UiNative.label(
              "Authoring Demo",
              font_size=18.0,
              weight=Semibold,
              color=Primary,
            ),
            @UiNative.label(
              "KitEnv subtree override: Styled vs System (NSSwitch)",
              font_size=12.0,
              color=Secondary,
            ),
          ]),
          @UiNative.divider(),
          switches_card,
          counter_card,
          dialog,
        ],
      )
    },
  )
}

///|
/// Build the demo app: a builtin-registry root env (all-Styled default) plus
/// a derived env with `Switch` bound to System for the subtree panel. Both
/// envs share one component registry (the derived env keeps the root's
/// hosts), so switching realizations remounts cleanly via the host-seq
/// mount key.
pub fn authoring_demo_app() -> @Ui.UiComp[
  Unit,
  AuthoringDemoModel,
  AuthoringDemoMsg,
  @Ui.NoEnv,
] {
  let design = @UiKitSkinCore.default_skin()
  let root_env = @UiKitAuthoring.builtin_env(design)
  let system_env = match
    root_env.with_binding("Switch", @UiKitAuthoring.Realization::System) {
    Ok(env) => env
    Err(_) => abort("Authoring demo: Switch System binding failed")
  }
  let model : AuthoringDemoModel = {
    env_ref: @UiKitAuthoring.KitEnvRef::new(root_env),
    system_panel: make_system_panel(
      @UiKitAuthoring.KitEnvRef::new(system_env),
      @Reactive.Signal::new(true),
    ),
    styled_sig: @Reactive.Signal::new(true),
    dialog_open: @Reactive.Signal::new(false),
    count: 0,
  }
  make_authoring_demo_comp(model)
}
