# opraying/ui-kit — Consumer Guide

## Architecture

`opraying/ui-kit` separates pure interaction state machines (`UiKitBehaviors`), declarative specs (`UiKitSpec`), explicit token skins (`UiKitSkinCore` / `UiKitSkinBuiltin`), and component authoring (`UiKitAuthoring`) from `UiKitComponents`. Core kernel packages have zero FFI and zero `opraying/ui-core`/`opraying/ui-host` dependencies; peripheral widget packages build on pure `opraying/ui-core` (zero `ui-host` / OS FFI).

## Packages

- Core (`native+js`): `UiKitComponents` (primary catalog facade), `UiKitAuthoring`, `UiKitBehaviors`, `UiKitSpec`, `UiKitSkinCore`, `UiKitSkinBuiltin`, `UiKitSkinTesting`, `UiKitReactive`, `UiKitCodegen`.
- Peripheral (`native+js`): `UiKitSystem`, `UiKitIcons`, `UiKitWidgets`, `UiKitMacos`, `UiKitIos`, `UiKitAndroid`, `UiKitLinux`, `UiKitWindows`, `UiKitWeb`, `UiKitWatch`.
- Frozen (`native+js`): `UiKit`, `UiKitBase` (maintenance only).

## Common Usage Patterns

```moonbit
// 1. Validate a custom or builtin skin before mounting
let skin = @UiKitSkinBuiltin.shadcn()
assert_eq(@UiKitSkinTesting.check_skin(skin), [])

// 2. Mount catalog components under an explicit KitEnvRef
let env_ref = @UiKitAuthoring.KitEnvRef::new(@UiKitComponents.catalog_env(skin))
let comp = @Ui.UiComp::make(
  "CardApp",
  shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
  init=fn(ctx) { ctx.set(()) },
  update=fn(ctx, _) { ctx.set(()) },
  view=fn(h, _) { @UiKitComponents.button(h, "Confirm", variant="primary") },
)
```

- Author custom typed components with `@UiKitAuthoring.define_component_with_key`, register them in a `ComponentRegistry`, and mount with `mount_component`.

## Consumer Invariants & Pitfalls

- **Always provide `KitEnv`**: `UiKitComponents` reads `KitEnv` from `kit_env_share`; omitting it loses skin/dark-mode reactivity.
- **No `kit_*` or `UiKit` expansion**: prefer `UiKitComponents` thin functions over frozen `UiKit` / `UiKitBase` APIs.
- **Explicit units & semantic tokens**: custom skin parts compiled through `compile_part` / `part_class` must use semantic Tailwind tokens (`bg-card`, `text-foreground`, `border-border`) and explicit units (`[12px]`, never unitless `[12]`).
- **Validate skins with `check_skin`**: catch unknown part keys, empty/uncompiled parts, or unitless bracket lengths early in tests.
