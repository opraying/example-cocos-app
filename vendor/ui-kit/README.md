# opraying/ui-kit

Zero-FFI, dual-target (`native+js`) headless UI behaviors, primitive specs & agent bridge, skin contract (`UiKitSkinCore`, `UiKitSkinBuiltin`, `UiKitSkinTesting`), component authoring (`UiKitAuthoring`), and portable component catalog (`UiKitComponents`, `UiKitReactive`).

- **Supported targets**: `native+js`

## Packages

| Package | Role |
| --- | --- |
| `opraying/ui-kit/UiKitComponents` | Prefix-free component facade (`button`, `switch`, `dialog`, `tabs`, `select`, …) and catalog registry (`catalog_registry()`, `catalog_env(skin)`, `catalog_spec(name)`) |
| `opraying/ui-kit/UiKitAuthoring` | Component authoring (`define_component`, `define_component_with_key`, `define_bag_component`), `KitEnv`, `KitEnvRef`, `kit_env_share`, `ComponentRegistry`, `mount_component` |
| `opraying/ui-kit/UiKitBehaviors` | Pure interaction state machines (`ComboboxState`, `CommandPaletteState`, `TableColumns`, `TableSelectionState`, `OtpState`, `CalDate`, …) |
| `opraying/ui-kit/UiKitSpec` | `ComponentSpec`, `PropSpec`, `EventSpec`, `SlotSpec`, `AgentRegistry`, `ActionSource` |
| `opraying/ui-kit/UiKitSkinCore` | `Skin`, `SkinPalette`, `SemanticPalette`, `base_parts`, `part_class`, `compile_part`, `palette_from_tokens` |
| `opraying/ui-kit/UiKitSkinBuiltin` | Lazy builtin skins (`default_skin`, `shadcn`, `material3`, `apple_hig`, `winui3`, `eightbit`, `cartridge`, `tokyo90s`, `find_skin`) |
| `opraying/ui-kit/UiKitSkinTesting` | `check_skin(skin)` skin admission checks (`UnknownPartKey`, `EmptyPart`, `UncompiledPart`, `UnitlessBracketLength`) |
| `opraying/ui-kit/UiKitReactive` | `@Reactive.Signal`-driven composite controls |
| `opraying/ui-kit/UiKitSystem`, `UiKitIcons`, `UiKitWidgets`, `UiKitMacos`..`UiKitWatch`, `UiKitCodegen` | System controls, icons, widgets, and platform widget packs |
| `opraying/ui-kit/UiKit`, `UiKitBase` | **Frozen** stateless renderers and `"ui:*"` primitives (prefer `UiKitComponents`) |

## Usage

Add to `moon.mod`:

```json
"import": {
  "opraying/ui-kit": "0.7.33"
}
```

Use `UiKitComponents` with an explicit `KitEnv` provided via `kit_env_share`:

```moonbit
let env_ref = @UiKitAuthoring.KitEnvRef::new(
  @UiKitComponents.catalog_env(@UiKitSkinBuiltin.shadcn()),
)

let app = @Ui.UiComp::make(
  "Demo",
  shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
  init=fn(ctx) { ctx.set(()) },
  update=fn(ctx, _) { ctx.set(()) },
  view=fn(h, _) {
    @UiKitComponents.card(
      h,
      title="Actions",
      children=[@UiKitComponents.button(h, "Save", variant="primary")],
    )
  },
)
```

## Runtime Caveats

- There are no ambient theme globals: themed components read `KitEnv` (`skin`, `dark`, `window_active` signals) from `kit_env_share`.
- Builtin skins in `UiKitSkinBuiltin` are lazy; listing `builtin_skins()` constructs no `Skin` until `entry.skin()` is called.
- `UiKit` and `UiKitBase` are frozen for compatibility; use `UiKitComponents` and `UiKitAuthoring` for new code.

## Changelog & License

See [CHANGELOG.md](CHANGELOG.md) and [LICENSE](LICENSE) (Apache-2.0).
