# Changelog

## [0.7.33] - 2026-12-12

_Changes since `76cbaf8c1d918db85333cc8a48ff0eecab34b876`_

### Bug Fixes

- fix(package): ship only packages and standard docs (#2) (`8f4a617`)

## [0.7.32] - 2026-12-12

_Milestone m0: pin-update._

## [0.7.31] - 2026-12-12

_Milestone m0: pin-update, unpublished._

## Unreleased — 0.8.0 batch (Component Authoring, local-registry 0.7.x)

Breaking changes accumulate here until the batched 0.8.0 release (spec §8 release discipline); 0.7.x builds are local-registry only.

### Changed (UiKitChart)

- `emit_line_ops` strokes each defined run as one round-joined HDB1 `StrokePath`; area and pie fills are one `FillPath` each instead of scanline rects.

### Changed (0.7.28 — align fabric@0.5.24 + ui-host@0.1.42 & harmonize overlay/row transitions)
- Bump `opraying/fabric` to `0.5.24` and `opraying/ui-host` to `0.1.42`.
- Harmonize `transition-all duration-200` on `menu.panel`, `combobox.panel`, `toast.root`, `alertdialog.panel`, `hovercard.panel`, `command.panel` and `transition-colors duration-150` on `menu.item`, `accordion.trigger`, `tool.button`, `table.row`, `tree.row`, `sidebar.item` across `UiKitSkinCore` and `UiKitSkinBuiltin`.

### Changed (0.7.27 — align ui-host@0.1.38)
- Bump `opraying/ui-host` dependency from `0.1.37` to `0.1.38` (`Custom` view `mark_dirty` layout cache parity fix).

### Changed / Phase D2 (0.7.26 — UiKitComponents decoupled from frozen UiKit)
- Decouple `UiKitComponents` from frozen `opraying/ui-kit/UiKit` by porting the 20 bag-renderer helpers as private `prim_*` primitives in `UiKitComponents/primitives.mbt` and removing `"opraying/ui-kit/UiKit"` from `UiKitComponents/moon.pkg`.
- Harden `scripts/check-core-imports.sh` so neither `UiKitAuthoring` nor `UiKitComponents` can re-import frozen `UiKit` / `UiKitBase`.
- Align `moon.mod` deps (`opraying/ui@0.6.0`, `opraying/ui-host@0.1.37`).

### Fixed (0.7.25)
- Guard `UiKitAuthoring/host.mbt` against deferred `create_effect` `Tick` re-emission under synchronous `on_dirty -> do_flush()` hosts (`suppress_rev` + `latest_host_dyn` fast path for `cache_view=false` components).

### Changed / Phase B (0.7.24 — zero UiKitReactive duplicates)
- Promote 13 stateful/slot components (`Card`, `AspectRatioBox`, `Popover`, `Tooltip`, `Checkbox`, `RadioGroup`, `TextArea`, `ToggleGroup`, `Pagination`, `Combobox`, `CommandPalette`, `DataTable`, `TreeView`) to typed `UiKitAuthoring` registry entries (`cache_view=true` on the pure-data entries; `cache_view=false` on content-slot and closure-backed entries).
- Enrich pure-display `UiKitComponents` bag entries `Callout` (`body~`) and `Avatar` (`size_px?`, `bg?`), sink shared types (`Tone`, `ToggleItem`, `DataTableRow`, `TreeViewRow`, `tone_part_key`) to `UiKitBehaviors`, and add generic `tree_view_items` wrapper in `UiKitComponents`.
- Delete all 16 remaining `UiKitReactive` duplicate functions (`badge`, `avatar`, `callout`, `card`, `aspect_ratio_box`, `checkbox`, `radio_group`, `text_area`, `toggle_group`, `pagination`, `popover`, `tooltip`, `combobox`, `command_palette`, `data_table`, `tree_view`), shrinking `scripts/single-definition/legacy-duplicates.txt` from `85` to `69` (`0` remaining `UiKitReactive` duplicates).

### Changed / Perf (0.7.23)
- Eliminate 3× render amplification and mount double-flush in `UiKitAuthoring/host.mbt` (`in_view_sync` + `effect_node` single-render handoff and early `cached_view` short-circuit: 50 instances drop from 150 to 50 mount renders and 3 to 1 changed-props render).
- Expose opt-in `cache_view~ : Bool = false` on `define_component` / `define_component_with_key` and enable `cache_view=true` across the 17 pure-data typed entries (`Button`, `Switch`, `SegmentedControl`, `StepperControl`, `NumberInput`, `SecureField`, `OtpInput`, `CalendarGrid`, `DatePicker`, `TimeField`, `ColorPicker`, `EmojiPicker`, `AlertDialog`, `TerminalView`, `MenuBar`, `ObjectInspector`, `NumberRoller`).
- Align `moon.mod` deps (`opraying/fabric@0.5.23`, `opraying/reactive@0.1.6`, `opraying/ui@0.5.9`, `opraying/ui-host@0.1.35`).

### Added (0.7.22)
- `UiKitBehaviors` & `UiKitEditor`: add `ExclusiveAction`, `SwipeActions`, `DwellTracker`, `Shortcut`, `NavStackModel`, `UndoStack`, and `SelectionHandleDrag` (`c025e94`), plus Wave 3 `explore_bfs` fixes for `ScrollbarModel` and `CommandPaletteState` (`b75b677`).

### Fixed (0.7.21)
- Emit `.prop_str("text", ...)` alongside `.text_child(...)` on native `ui:label` nodes inside `alert_dialog`, `ghost_button`/`time_field`, `terminal_view`/`carousel`, `avatar_group`, and `shortcut_sheet` so native hosts render label text identically to web.
- Emit `data-state="selected"` (`state=if on { "selected" } else { "idle" }`) and `aria-selected` on active `SegmentedControl` segments.

### Changed (0.7.20 — P6b ratchet shrink)
- Fix `object_inspector_props_eq` in `UiKitAuthoring` to compare `ObjectValue` structurally (`object_value_eq`) instead of `physical_equal`, preventing infinite render/flush loops when `ObjectValue` is built per render.
- Delete 27 migrated component functions from `UiKitReactive` (`segmented_control`, `stepper_control`, `number_input`, `secure_field`, `otp_input`, `calendar_grid`, `date_picker`, `time_field`, `color_picker`, `emoji_picker`, `alert_dialog`, `terminal_view`, `carousel`, `collapsing_header`, `hover_card`, `menubar`, `object_inspector`, `collapsible`, `number_roller`, `chip`, `spinner`, `stat_card`, `key_value_table`, `link_view`, `avatar_group`, `glass_card`, `shortcut_sheet`), shrinking `scripts/single-definition/legacy-duplicates.txt` from `111` to `85` while retaining `@UiKitBehaviors` type/helper re-exports and generic `lazy_grid[T]` / `reorderable_list[T]` exceptions.

### Changed (0.7.19 — P6a batch 3)
- Migrate 9 remaining stateful/content composites (`AlertDialog`, `TerminalView`, `Carousel`, `CollapsingHeader`, `HoverCard`, `MenuBar`, `ObjectInspector`, `Collapsible`, `NumberRoller`) to typed `UiKitAuthoring` registry entries; sink shared data models (`TerminalLine`/`MenuEntry`/`MenubarMenu`/`AvatarItem`/`LinkKind`/`AspectRatio`/`ShortcutEntry`/`CodeTone` & helpers) to `UiKitBehaviors`. Document generic `lazy_grid[T]` / `reorderable_list[T]` as explicit `UiKitReactive` exceptions.
- Add pure-Msg view facade bridge `with_kit_ctx` (`UiKitAuthoring/ctx_bridge.mbt` + `UiKitComponents.with_kit_ctx`) and extend `button` with `on_press_msg?`, `msg_key?`, `class~`.
- Add 9 presentational prop-bag entries (`Chip`, `Spinner`, `StatCard`, `KeyValueTable`, `LinkView`, `AvatarGroup`, `GlassCard`, `AspectRatioBox`, `ShortcutSheet`) + `nav_screen`/`nav_split` facade entries in `UiKitComponents`; catalog grows from 60 to 78 specs (91 actions, 30 canonical actions).

### Changed (0.7.16)
- Fix `MenuAimState` stale `aim_until_ms` across submenu close and cross-panel switching (`UiKitBehaviors/menu_aim.mbt`), caught by `explore_bfs`.
- Fix `ComboboxState` highlight initialization/normalization skipping disabled and empty filtered options (`UiKitBehaviors/combobox.mbt`), caught by `explore_bfs`.
- Fix `TableSelectionState::set_dimensions` pruning/clamping stale out-of-bounds selections & anchors (`UiKitBehaviors/table_selection.mbt`), caught by Wave 2 `explore_bfs`.
- Fix `CalendarModel` clearing off-page stale `cursor` across `show`/`select_month`/`select_year`/`prev_page`/`next_page` and guarding `stop()` (`UiKitBehaviors/calendar.mbt`), caught by Wave 2 `explore_bfs`.
- Add Wave 1 & Wave 2 exhaustive `explore_bfs` audits across 9 existing production state-machine suites (`existing_behaviors_bfs_test.mbt`, `wave2_behaviors_bfs_test.mbt`).

### Changed (0.7.15)
- Add `UiKitBehaviors` model checker (`explore_bfs`), `HoverIntent`, `OverlayStack`, and `FocusRecovery` (`e1ab8ad`).
- Bump `opraying/ui-host` dependency from `0.1.24` to `0.1.28`.

### Changed (0.7.14)
- Bump `opraying/ui-host` dependency from `0.1.16` to `0.1.24` (aligned across `ui-host`/`ui-native`/`design-studio`); update `AGENTS.md` dependency boundary notes to match `scripts/check-core-imports.sh`.

### Added / Changed (P4c/P5 — 0.7.13)
- `define_bag_component(..., command?)`: third-party entries supply their own agent-action interpreter (`BagCommandFn`); default `bag_command`.
- Base part table covers every catalog slot part key (19 added: `breadcrumb.root/item/separator`, `pagination.button`, `empty_state.*`, `nav.*`, `icon.root`, `chart.root`, `math.root`, `richtext.root`, `markdown.root`); test: the required list contains every registry slot key and every builtin skin validates the full registry (P5 "required list = registry-derived").
- Performance (P5): bag entries reuse their last view on equal props (opt-in `cache_view`, sound because `BagCtx` reads callbacks at event time; typed pilots keep re-rendering so the latest callbacks win). A parent re-render with equal props now costs 0 entry renders (was 3 per instance); an idle settle 0 (was 2 per instance). Counters `bag_setup_count()` / `bag_render_count()` and a baseline test (50 instances: 50 setups, 150 mount renders, 3 renders per changed instance, 0 on equal props) — a regression fails CI.

### Added / Changed (P3, P4b, P4c — 0.7.12)
- **Component facade `UiKitComponents`** (renamed from `UiKitCatalog`, kernel): prefix-free thin functions for every prop-bag catalog component (`badge`, `card`, `checkbox`, `tabs`, `input`, `text_area`, `select`, `combobox`, `data_table`, `nav_stack`, …) plus `button` / `switch` / `dialog` re-exported from `UiKitAuthoring`. Each mounts the entry registered under the component name in the nearest `KitEnv` (fallback: the static catalog entry); typed `Unit` callbacks. `UiKitAuthoring.mount_bag_named` added.
- **P3 single-definition gate** `scripts/check-single-definition.sh` (in `ci.sh`): one public entry per component (the facade); legacy duplicates on a shrink-only ratchet (`scripts/single-definition/legacy-duplicates.txt`, 73 today); `UiKit` and `UiKitBase` frozen (public function lists may only shrink); no `kit_` / `macos_` public functions. `.github/pull_request_template.md` points new components to `define_component`.
- **P4c spec merge**: `NativeControlSpec::realizes()` / `ComponentSpec::system_control()` / `system_only_control_specs()` — 10 `Native*` controls are the System realizations of catalog components, 6 are system-only primitives; the catalog stays 50 components.

### Breaking (P3/P4b/P4c — 0.7.12)
- `UiKitSpec.ComponentLayer::System` removed (no component has that layer; native controls are System realizations).
- `UiKitReactive.kit_button` removed (internal `styled_button`); use `UiKitComponents.button` (or the frozen `UiKit.button` renderer). `kit_bg_class` / `kit_merge_cls` / `kit_text_color_class` / `kit_hex6` → `bg_class` / `merge_cls` / `text_color_class` / `hex6`.
- `UiKitSystem`: `macos_push_button` / `macos_glass_button` / `macos_toolbar_button` / `macos_inline_button` / `macos_pop_up_button` / `macos_progress_indicator` → `push_button` / `glass_button` / `toolbar_button` / `inline_button` / `pop_up_button` / `progress_indicator`; `macos_switch` / `macos_checkbox` / `macos_slider` / `macos_segmented` / `macos_search_field` removed (use `switch` / `checkbox` / `slider` / `segmented` / `search_field`). Layout helpers `kit_vstack` / `kit_hstack` / `kit_label` / `kit_row_button` / `kit_custom_view` / `kit_with_class` / `kit_bind_class` → `vstack` / `hstack` / `label` / `row_button` / `custom_view` / `with_class` / `bind_class`.

### Added (P4a/P4c, 0.7.11)
- `UiKitSpec.PropValue` / `PropBag`: the uniform component prop value used by registry entries and guest hosts (typed reads accept the guest wire forms: numeric strings, `"true"`/`"1"`, JSON text).
- `UiKitAuthoring` prop-bag entries: `define_bag_component(spec, styled, system?)`, `BagProps` (bag + `emit` / `sync` / `refresh` sinks; equality by bag), `BagCtx`, `mount_bag`, and `bag_command` — the one component-command interpreter shared by guest hosts and agent actions (§3.4 single channel).
- New kernel package `UiKitComponents`: every built-in core component as a registry entry (`catalog_bag_defs()` 34 entries + the typed `Button`/`Switch`/`Dialog`; `catalog_registry()`, `catalog_env(skin)`). `UiKitWidgets.widget_bag_defs()` adds the 13 Layer-3 widget entries; together they equal the 50-spec catalog (tested).

### Breaking
- Guest wire protocol uses bare component names: `ComponentSpec::host_tag()` is now the bare `js_name` (`"Button"`, not `"kit:Button"`); codegen (TS JSX / effect-ui vocabulary / parity tables) emits bare tags. No `kit:` alias (spec §3.5 rule 1, §5.3).
- `UiKitSpec.ComponentSpec.actions` is now `Array[ActionSpec]` (typed, declared per spec). The prop-name heuristic is gone: `ComponentSpec::action_spec(name)` now returns `ActionSpec?` (a declared lookup), `action_specs()` returns the declared list, and the new `action_names()` gives the snapshot/wire form.
- `UiKitAuthoring.ComponentRegistry::add` enforces the naming rules: bare PascalCase names are reserved for the built-in catalog; third-party components must be `<ns>:<Name>` (`kit:` / `ui:` are rejected). A second name mapping to the same thin-function name in a namespace is a `DuplicateName`.
- **Skin contract (P2.5, §3.7 v2): `UiKitRecipes` is removed with no shim.** Replacements: `UiKitSkinCore` (`Skin`, `SkinPalette`, `SemanticPalette`, `part_class`, `compile_part`, `with_base_parts` ← `with_kit_parts`, `base_parts` ← `kit_default_parts`+`kit_workbench_parts`, `resolve_palette` ← `resolve_kit_palette`, `default_skin` / `default_design`), `UiKitSkinBuiltin` (lazy entries; `builtin_skins()` ← `kit_all_presets`, `find_skin(name)` ← `kit_design_system_by_name`, `shadcn()` / `material3()` / … ← `kit_design_system(KitPreset::…)`; `KitPreset` is gone), `UiKitSkinTesting` (`check_skin`).
- **No ambient theme.** `active_design_system*`, `active_dark*`, `active_window_active*`, `set_active_*`, `reset_active_theme`, `active_part_class` and `kit_default_palette` are removed. The theme lives in `KitEnv`: `skin : Signal[Skin]` (was `design : Signal[DesignSystemSpec]`; read with `env.design()` / `env.design_peek()` / `env.palette()`), `dark`, `window_active`. `KitEnv::new` / `builtin_env` take a `Skin`. Stateless `UiKit` / `UiKitReactive` / `UiKitWidgets` functions default to the Default base skin (`design~` / `palette~`) and must be given an explicit design/palette to theme (transitional until they become authoring entries, P3/P4c). `UiKitWidgets.diff_view` takes `dark~`.
- The semantic palette is part of the skin and never inferred from the skin name (the old `resolve_semantic_palette_for_spec` substring heuristic is gone); `palette_from_tokens(spec)` derives one from color tokens for skin authors.
- `UiKitCodegen.generate_ts_recipe_pack(skin : Skin)` (was `KitPreset`) emits `SKIN_NAME` (was `PRESET_NAME`).
- Authoring with no `kit_env_share` provider renders with the slot default env (`default_kit_env()`, Default base skin, built lazily) instead of a diagnostic; a provider bound to an empty `KitEnvRef` is still a diagnostic.

### Added
- P2 pilots: `Button` (Styled + System `ui:button`, single `on_press(ActionSource)` channel, agent `press`) and Presence-driven `Dialog` (`animated~` enables `Starting`/`Ending` phases advanced by `transitionend`/`animationend`; agent snapshot reports `phase`). `builtin_registry()` now holds `Button`, `Switch`, `Dialog`.
- `UiKitAuthoring` (P1): `KitEnv` + `kit_env_slot` / `kit_env_share`, `define_component` static hosts, instance `ComponentRegistry`, `slot_el`, the `Switch` (Styled + System) and `Dialog` (content slot) pilots.
- `dialog(..., content_key?)`: a stable `SlotKey[Msg]` for content holding per-render components (`reactive_dyn` / `reactive_scoped`).
- `KitEnv::validate` / `validate_parts`: slot part keys are checked against the env's design (misspelt keys are `UnknownPartKey` at env construction, not unstyled at render).
- `component_fn_name`, `validate_component_name`, `ComponentRegistry::find_by_fn_name` (§3.5 naming map).
- `scripts/check-core-imports.sh` in CI: kernel packages may not import ui-host / ui-native / platform SDKs or outer ui-kit packages, and may not declare FFI.

## 0.4.10 (2026-12-09)

- Dependency lockstep: `opraying/colors@0.4.2` (exact 8-bit transfer/APCA lookup & solver memo), `opraying/tailwind@0.5.9`, and `opraying/fabric@0.5.18` (CSS `background-image` multi-layer gradient/pattern paint & `background-attachment: fixed`). No API change.

## 0.4.9 (2026-12-09)

- Dependency lockstep: `opraying/tailwind@0.5.9` (`resolve_css_var_atom` fallback to `resolve_number` for `--lift-x`/`--lift-y`/`--press-x`/`--press-y`) and `opraying/fabric@0.5.16`. No API change.

## 0.4.8 (2026-12-09)

- Dependency bump: `opraying/fabric@0.5.15` (typed `TextVisuals.text_shadows`). No API change.

## 0.4.7 (2026-12-09)

- Dependency lockstep: `opraying/tailwind@0.5.8` (`var(--...)` typed resolution + allocation-free `cn_merge` + `0.5.6` hot-path perf) and `opraying/fabric@0.5.14` (`StyleEngine::resolve` finalize memo + `O(1)` front parse cache). No component API changes.

## 0.4.3 (2026-12-09)

- Dependency lockstep: `opraying/tailwind@0.5.3` (font stacks keep named families, rgba arbitrary shadows, full `line-clamp` recipe) and `opraying/fabric@0.5.8` (CSS `flex-shrink: 1` default, inherited `text-transform`). No component API changes.

## 0.4.2 (2026-12-09)

- Added `fill~ : Bool = false` to `UiKit.toggle_group` (`w-full flex-nowrap` row + `flex-1 min-w-0` segments) for full-width equal-segment controls.
- Added trailing `select-chevron` (`▾` / `▴`) inside `UiKit.select` triggers.
- Removed `overflow-hidden` from `accordion.item` in `UiKitRecipes` so `shadow-xs` is not clipped on macOS `CALayer`.

## 0.4.1 (2026-12-09)

### Visual Parity, Token Alignment & Control Layout Fixes
- Upgraded dependency to `opraying/tailwind@0.5.1`.
- **Unambiguous recipe tokens & fallback**: Migrated `UiKitRecipes` (`design_parts.mbt` & `presets.mbt`) to `bg-primary` / `text-primary-foreground` / `bg-secondary` / `text-secondary-foreground` / `bg-card` / `border-border` / `text-foreground` / `text-muted-foreground` / `shadow-(--shadow-control)`, added `with_kit_parts(spec)` helper, and added automatic default-recipe fallback inside `part_class` so custom specs always render styled controls.
- **Structural fixes**:
  - `checkbox` now wraps `[checkbox-indicator, checkbox-label]` inside a clickable `checkbox-root` row button with a `"✓"` checkmark text inside the indicator box (fixing label clipping inside the 16×16 box).
  - `switch_toggle` aligns its thumb cleanly (`justify-end` / `justify-start`) on both AppKit and Web DOM.
  - `radio_group` makes the full row clickable with an inner `radio-dot` when checked.
  - Added `badge(..., dot~ : Bool = false)` with `success-soft` / `warning-soft` / `destructive-soft` / `info-soft` pill tones, `button` `success`/`warning`/`info` variants (`sm`/`md`/`lg`), and `input(..., invalid~ : Bool = false)`.

## 0.4.0 (2026-12-09)

### Semantic `ui:*` Primitive Protocol Alignment
- Migrated all `UiKit` components (`lib.mbt`, `controls.mbt`, `display.mbt`, `overlays.mbt`, `workbench.mbt`) to emit canonical cross-platform `ui:*` primitive tags (`ui:vstack`, `ui:hstack`, `ui:row_button`, `ui:label`, `ui:text_field`, `ui:slider`, `ui:progress`, `ui:divider`, `ui:scroll`) with `chrome="styled"`, `class`, `disabled`, `checked`, and `data_state` props alongside semantic HTML ARIA/`data-slot` attributes.
- Added optional `step?` and `on_change?` numeric change handler to `UiKit.slider` and removed Web-only inline `.style(...)` strings from `slider`, `progress`, and `tree_view`.

## 0.3.0 (2026-12-09)

### Tier 3 Workbench Components (`UiKit/workbench.mbt` & `UiKitRecipes`)
- Added 9 navigation, data & workbench components: `breadcrumb`, `pagination`, `empty_state`, `combobox`, `command_palette`, `data_table`, `tree_view`, `split_view`, and `sidebar_shell`, backed by `kit_workbench_parts()` semantic Tailwind recipes across all 8 presets.

### Codegen & Infrastructure (`UiKitCodegen`, `examples/basic`, `scripts/ci.sh`)
- Added `UiKitCodegen` (`generate_agent_skill_md`, `generate_ts_recipe_pack`).
- Added minimal runnable `examples/basic` rendering Tier 1–3 `UiKit` components with live `TailwindSheet` CSS compilation.
- Added `scripts/ci.sh` full verification pipeline (fmt, version, info, native+js tests, example smoke run).

## 0.2.0 (2026-12-09)

### Phase A · Atomic Behaviors (`UiKitBehaviors`)
- Added 7 zero-node interaction primitives: `OpenState` / `OpenChangeReason` / `OverlayKind`, 4-phase `PresenceState`, `overlay_place` / `place_overlay` (flip + clamp + `match_width`), `RovingFocus` (RTL + wrap + disabled skipping), `TypeaheadState`, `KeyEnv` / `KeyStroke` (`mod`, RTL mirroring, `KeyWhen`), and O(log N) Fenwick `VirtualListModel`.

### Phase B · Primitive Spec Catalog (`UiKitSpec`)
- Added canonical 11-bit `STATE_*` bitmask constants, `state_mask_to_data_attrs`, 18-control `NativeWidgetKind` catalog, and 26 complete Tier 1 + Tier 2 `ComponentSpec` definitions (`all_component_specs`, `find_component_spec`, `component_catalog_json`).

### Phase C · Tier 1 & Tier 2 Portable Components (`UiKit`)
- Added 19 semantic Tailwind `@Ui.ViewNode` components: `input`, `textarea`, `field`, `slider`, `progress`, `radio_group`, `toggle_group`, `separator`, `callout`, `skeleton`, `avatar`, `kbd`, `accordion`, `dialog`, `sheet`, `popover`, `tooltip`, `menu`, `select`, `toast`, and `toast_region` (total 25+ portable controls, 100% DesignSystemSpec-driven across all 8 presets).

## 0.1.0 (2026-12-09)

### Initial MVP
- **`UiKitBehaviors`**: Ported all 16 pure headless state controllers + tests from `holt/ui/base/state` (`native + js`, zero Holt deps).
- **`UiKitSpec`**: Added framework-agnostic `ComponentSpec`, `PropSpec`, `EventSpec`, `SlotSpec`, `ComponentMeta`, built-in core primitive specs, and `ui-sdk.dev`-inspired `AgentBridge` (`snapshot` / `act` / `query` / `ActionSource`).
- **`UiKitRecipes`**: Ported 236-key component part recipes SSOT from `holt/core/style/design_parts.mbt` and bound all 8 presets (`default`, `shadcn`, `8bit`, `cartridge`, `tokyo90s`, `material3`, `apple-hig`, `winui3`) + 4 HOLT families via `opraying/tailwind@0.5.0`.
- **`UiKit`**: Added unified entrypoint and first 6 portable `@Ui.ViewNode` components (`button`, `badge`, `card`, `switch_toggle`, `checkbox`, `tabs`) wired to `UiKitSpec` + `UiKitRecipes`.
- **`staging/holt-import/`**: Imported Holt `core/element`, `ui/base`, `ui/components`, `ui/icons`, and `guest/ui/default/src/kit` as reference baseline for incremental migration.


