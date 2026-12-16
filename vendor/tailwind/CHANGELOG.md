# Changelog

## [0.5.13] - 2026-12-12

_Changes since `0681dc125a0a9dd0e4b00d4102a7104c26188c5c`_

### Bug Fixes

- fix(package): ship only packages and standard docs (#2) (`3d0d1fb`)

## [0.5.12] - 2026-12-12

_Milestone m0: unpublished._

## 0.5.12 (2026-12-11)

- Formalize `TailwindKernel` (`moon prove`, 0 axioms) and align `opraying/colors@0.4.2`.

## 0.5.11 (2026-12-10)

### Fixes (TransformOp slot upsert & arbitrary transform cascade)
- **Same-slot `TransformOp` upsert in `SetTransformOp` and arbitrary `translate`/`scale`/`rotate`**: Cascaded transform utilities (`hover:[translate:-2px_-2px] active:[translate:3px_3px]`, `translate-x-4 hover:translate-x-0`, `translate-x-1/2 hover:translate-x-0`, `scale-95 hover:scale-100`, `scale-95 hover:scale-x-100`, `rotate-90 open:rotate-180`, `rotate-90 hover:rotate-z-180`) now replace matching same-slot ops in-place (`TranslateX|TranslateXPercent`, `TranslateY|TranslateYPercent`, `TranslateZ`, `ScaleX`, `ScaleY`, `ScaleZ`, `RotateDeg|RotateZ`, `RotateX`, `RotateY`, `SkewX`, `SkewY`, `Perspective`) instead of pushing duplicates that compound under matrix composition, while preserving distinct-kind non-commutative ordering (`translate-x-4 rotate-45` vs `rotate-45 translate-x-4`).
- **Arbitrary `[rotate:...]` and `[transform:...]` typed projection**: Added `[rotate:...]` (slot-upserting) and `[transform:...]` (preserving explicit multi-op sequences like `translateX(10px) rotate(45deg) translateX(-10px)` and overriding prior transforms, plus `none` clearing) to typed `ResolvedStyle` evaluation.

## 0.5.10 (2026-12-10)

### Fixes (W3C CSS conformance & ordered filter pipeline)
- **Strict CSS `parse_box_shadows` (`B-P2-01`)**: `TailwindTokens::parse_box_shadows` now enforces W3C CSS Backgrounds `<shadow>#` — rejecting unknown tokens, >4 length tokens, split/non-contiguous lengths, duplicate `inset` or duplicate color tokens, negative blur radius (`< 0.0`), unitless non-zero lengths, malformed comma lists, and unbalanced parentheses by returning `None`, while preserving all valid Tailwind shadow classes (`shadow-sm/md/lg/xl/2xl`, `shadow-[...]`, `inset-shadow-*`, `ring-*`, comma-separated multi-shadows).
- **Ordered `FilterOp` pipeline alongside `FilterSpec`**: Added `pub(all) enum FilterOp` (including structured `DropShadow(dx~, dy~, blur~, color~)`), `FilterOp::to_css`, `filters_to_css`, `parse_drop_shadow`, and additive `ops : Array[FilterOp]` on `FilterSpec` (plus `from_ops`, `push_op`, `effective_ops`) while keeping all 10 existing `FilterSpec` fields 100% backwards-compatible. Tailwind filter, backdrop-filter, `drop-shadow-*`, and `[filter:...]` / `[backdrop-filter:...]` resolution now populates `ops` in exact source order so non-commutative chains (`brightness-110 blur-sm` vs `blur-sm brightness-110`) remain distinct.

## 0.5.9 (2026-12-09)

### Fixes (Web ↔ native parity)
- **`var(--...)` numeric token fallback**: `resolve_css_var_atom` now falls back to `DesignSystemSpec::resolve_number` (`<num>px`) when `resolve_var` returns `None`, so arbitrary classes like `[translate:var(--lift-x)_var(--lift-y)]` and `[translate:var(--press-x)_var(--press-y)]` evaluate directly against `tokens.numbers`.

## Unreleased

### Moved
- The browser color studio (`examples/color-system-studio`) now lives at `ColorStudio/` in `opraying/design-studio`. Entries below keep the path it had in that release.

### Performance (no output changes)
- `cn_merge` / `cn_merge_all`: no per-token conflict-key strings, `Map` entries or tuples. Conflicts are tracked in a small chained hash table over the kept tokens, keyed by the virtual `prefix:family` key (hashed and compared in place); dropped tokens are flagged instead of `Map::remove`d; supersede (shorthand → longhand) lists are shared static tables; border-side families are static literals; a single class with no whitespace returns immediately.

### Cleanup
- Removed tuple-returning `TailwindMerge` helpers superseded by the rewrite (`split_prefix_body_view`, `strip_important_view`, `body_family_view`'s unused line-height flag) and the stale, unreferenced `bench/results/*.json` snapshots (0.1.0–0.3.0 checksums no longer match `bench/`).

## 0.5.7 (2026-12-09)

### Fixes (Web ↔ native parity)
- **Typed `DesignSystemSpec` `var(--...)` evaluation for arbitrary CSS properties**: `SetCssProp` now evaluates `var(--...)` tokens (`--label-case`, `--label-weight`, `--label-tracking`, `--display-shadow`, `--surface-backdrop`, `--hover-filter`, `--press-scale`, `--lift-x`/`--lift-y`) against `DesignSystemSpec` and writes typed `ResolvedStyle` fields (`text_transform`, `font_weight`, `letter_spacing`, `letter_spacing_em`, `text_shadow`, `filter`, `backdrop_filter`, `transforms`), marks `TW_DEP_THEME | TW_DEP_DARK` dependencies, and keeps CSS output (`TailwindSheet`) unchanged.

## Unreleased

### Performance (no output changes)
- `parse_tw_classes`: one hashed `StringView` lookup over the four exact-match keyword tables instead of four binary searches per token; indexed (closure-free) prefix-table scans; no per-token `Option::map` closure.
- `CompiledClassList::resolve`: memoize `normalize_font_family_stack` for the design's default `sans` stack and explicit `font-*` stacks (previously re-split and re-joined on every resolve).
- `css_escape_class`: bitmask test instead of a 29-way comparison chain; `TailwindSheet::to_css_with_options` pre-sizes its output buffer.

## 0.5.5 (2026-12-09)

### Fixes (Web ↔ native parity)
- **Unitless arbitrary leading**: `leading-[1.3333]` is `line-height: 1.3333` (a multiplier), no longer `1.3333px`.
- `text-*` keeps resolving its paired line-height as a length (`line_height_points`), matching the emitted `line-height: var(--tw-leading, 16px)`; 0.5.4 briefly resolved it as a ratio and is superseded.

## 0.5.3 (2026-12-09)

### Fixes (Web ↔ native parity)
- **Arbitrary `box-shadow` values keep function commas**: `parse_box_shadows` now splits layers on top-level commas only and tokenises whitespace outside parentheses, so `shadow-[0_4px_8px_rgba(0,0,0,0.2)]` and multi-layer `shadow-[inset_0_1px_0_rgba(255,255,255,0.6),0_1px_2px_rgba(0,0,0,0.3)]` resolve instead of being dropped.
- **`line-clamp-*` emits the full clamp recipe**: `overflow: hidden; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: N` (and the matching reset for `line-clamp-none`). Previously only `-webkit-line-clamp` was emitted, which browsers ignore on its own.

## 0.5.2 (2026-12-09)

### Fixes (native font fidelity)
- **`normalize_font_family_stack` preserves named families**: the stack is walked in CSS priority order up to the first generic / system keyword. A stack that starts with a generic keyword still collapses to the canonical token (`ui-monospace, Menlo, monospace` → `mono`), but named families listed before it are now kept as an unquoted candidate list ending in the token (`"Google Sans Text", Roboto, "Noto Sans", system-ui, sans-serif` → `Google Sans Text, Roboto, Noto Sans, sans`; `Nunito, ui-rounded, system-ui` → `Nunito, rounded`). Previously every such stack collapsed to `sans` / `mono`, so design-system fonts (Material's Noto Sans / Roboto, custom brand faces) never reached native text backends. Backends that only understand the short tokens should use the last list entry.

## 0.5.1 (2026-12-09)

### Fixes & Token Parity
- **`default_design_tokens` complete semantic keys**: Added `field`, `panel`, `raised`, `surface-under`, `sidebar`, `border-soft`, `success-foreground`, `warning-foreground`, `info-foreground`, `success-soft`, `warning-soft`, `destructive-soft`, `info-soft`, `text-accent`, and `control` to `default_design_tokens` light/dark maps.
- **`semantic_token_map` unified aliases**: Added `success-foreground`, `warning-foreground`, `info-foreground`, `success-soft`, `warning-soft`, `destructive-soft`, `info-soft`, `border-soft`, `border-heavy`, `text-accent`, `surface-under`, `control`, `tertiary-foreground`, and `sidebar-foreground` so HOLT `semantic_design_system()` specs share the same unambiguous component-recipe token vocabulary as shadcn/Tailwind v4 specs.
- **`default_design_parts` fidelity**: Switched base parts to unambiguous `bg-primary` / `text-primary-foreground` / `bg-secondary` / `text-secondary-foreground` / `bg-card` / `border-border` / `text-foreground` / `text-muted-foreground` tokens with `shadow-(--shadow-control)`, `shadow-(--shadow-field)`, and added `success`/`warning`/`info` button variants (`sm`/`md`) and labels.

## 0.5.0 (2026-12-09)

### Fixes & Re-exports
- **`semantic_design_system` material token parity**: `semantic_design_system` now merges `surface_material_tokens` alongside `surface_edge_tokens` (preserving HOLT app-shell `accent` and `muted` slots), so `StyleRecipe::semantic_design_system()` for `Tonal` / `Glass` / `Mica` includes `window`, `surface-container-*`, translucent surfaces, and lifted layers.
- **`Tailwind` convenience re-exports**: Re-exported `ContrastTarget`, `ContrastThresholds`, `RadiusStyle`, `SurfaceStyle`, `SurfaceTexture`, `ThemeShape`, `StyleRecipe`, `SemanticFamily`, `SemanticPalette`, the 5 signature `*_design_system()` presets, `style_recipes`, `semantic_family_palette`, and `semantic_design_system` from `opraying/tailwind/Tailwind`.

### Features (`TailwindTokens` · platform surface styles)
- **Three more `SurfaceStyle`s**: `Tonal`, `Glass`, `Mica` (keywords `tonal` / `glass` / `mica`), each with its own elevation ladder, press behavior, edge tokens, and style vars.
- **HCT tonal engine** (`surface_materials.mbt`, on `opraying/colors` CAM16 + HCT): `TonalPalettes::from_seed` (primary / secondary / tertiary / neutral / neutral-variant), `tonal_role_tokens(seed, dark~)` (`surface-container-lowest`…`highest`, `on-surface`, `primary-container`, `outline`, …), and `tonal_surface_scheme(seed, target~)`, which solves a whole `SurfaceScheme` from the accent alone.
- `solve_surface_scheme(seed, target~, surface~)` picks the scheme solver for a style, and `surface_material_tokens(scheme, shape)` adds the style's color tokens (tonal roles, translucent glass materials, lifted mica layers). `generate_tailwind_theme` and `StyleRecipe` use both.
- New role shadows `field` / `field-focus`, color tokens `window`, `highlight`, `lowlight`, `field-edge`, `field-active`, `focus-halo`, and style vars `label-weight`, `hover-filter`, `state-hover`, `state-press`, `surface-backdrop`, `canvas-image`, `inactive-filter` — present in every style, so one class list works under all of them.
- **Recipes**: `material_tonal_recipe(accent~)`, `cupertino_glass_recipe()`, `fluent_mica_recipe()` with cached presets `material_tonal_design_system()`, `cupertino_glass_design_system()`, `fluent_mica_design_system()`; `style_recipes()` now returns five. `StyleRecipe` gains `radii` (explicit overrides) and `scheme(dark~)`.

### Changed (`Tailwind`)
- An inset shadow layer painted by a token keeps that token when `--tw-shadow-color` recolors the shadow (`shadow-(--shadow-control)` on a filled button keeps its top highlight). Layers without a token, and `inset-shadow-*`, are unchanged.

### Breaking (struct literals only)
- `StyleRecipe` gained `radii`; `SurfaceStyle` gained three variants (exhaustive matches must handle them).

### Color System Studio
- Five signature styles side by side: Cartridge, Tokyo 90s, **Material 3**, **Apple HIG**, **WinUI 3**. Under Material 3 the Accent seed re-derives every surface through HCT live. `dark` may carry its own `accent` / semantic seeds (system colors differ by appearance), and style presets apply their own contrast target.
- Preview classes gained token-driven state layers, field indicators, backdrop blur, a canvas backdrop, and the inactive-window filter; continuous corners no longer reshape `rounded-full` elements.

### Features (`TailwindTokens` · style personality)
- **Token-painted shadows**: `BoxShadowSpec` gains `token` (`BoxShadowSpec::new(token="edge")`). A layer with a token compiles to `var(--color-<token>)` (inside `var(--tw-shadow-color, …)` for utilities), so one hard-edge shadow follows the light and dark palettes; `color` stays as the fallback and `DesignSystemSpec::resolve_shadow_layers(layers, dark~)` bakes it for native renderers (`TailwindRules::apply` does this automatically). JSON (`"token"`), `to_moonbit_source`, `parse_box_shadow`, and the cache key all carry it.
- **`DesignTokens.vars`** (`Map[String, String]`, patchable): free-form, sanitized CSS custom properties for style personality without a typed dimension. Emitted by `to_css_variables_stylesheet`, `to_tailwind_v4_theme_css`, JSON, and `to_moonbit_source`; read with `DesignSystemSpec::resolve_var` / `write_vars_css`.
- **`ThemeShape` surface styles**: `surface` (`SurfaceStyle::Soft` / `Tactile` / `Pixel`), `depth`, `texture` (`SurfaceTexture::Plain` / `Halftone` / `Scanlines` / `Grid`), `texture_strength`. `shadows()` now also returns the role tokens `control-hover`, `control-pressed`, `card-hover`; `Tactile` is a solid bottom lip, `Pixel` a zero-blur diagonal offset with a second `edge-accent` layer. `press_numbers()` (`lift-x/y`, `press-x/y`) and `style_vars()` (`press-scale`, `texture-*`, `display-shadow`, `label-case`, `label-tracking`, `ease-stage`, `stage-stagger`, `stage-clip`) describe pointer feedback, surface texture, and stage transitions.
- **Edge color tokens**: `surface_edge_tokens(scheme, shape)` adds `edge`, `edge-accent`, and `primary-` / `secondary-` / `success-` / `warning-` / `destructive-` / `info-edge` to both palettes of `generate_tailwind_theme` and `semantic_design_system` (which gains `shape?`).
- **Style recipes** (`style_recipes.mbt`): `StyleRecipe` (seeds + target + shape + type + motion) with `design_system()` / `semantic_design_system()`; built-ins `joyful_tactile_recipe()` and `vaporwave_pixel_recipe()`, cached presets `joyful_tactile_design_system()` and `vaporwave_pixel_design_system()`, `style_recipes()`, and `spring_from_response(response, bounce~)`.
- `to_tailwind_v4_theme_css` now also emits `--duration-*`, the press offsets, and the style vars.

### Breaking (struct literals only)
- `BoxShadowSpec`, `DesignTokens`, `DesignTokensPatch`, and `ThemeShape` gained fields. Code that builds them with `::new` / `::empty()` / `{ ..base, … }` is unaffected; full struct literals must add `token`, `vars`, or the surface fields.

### Color System Studio
- Two signature styles from the library recipes, applied in one click and fully tunable: **Cartridge · Joyful Tactile** and **Tokyo 90s · Vaporwave Pixel**. New rail controls: surface style, edge depth, canvas texture + strength, and `duration-curtain`.
- Buttons, badges, and cards keep one set of classes; lips, pixel offsets, press travel, label casing, textures, and the stage curtain all come from tokens (`shadow-(--shadow-control-hover)`, `[--tw-shadow-color:var(--color-primary-edge)]`, `active:[translate:var(--press-x)_var(--press-y)]`, …).

### Features (`TailwindTokens`)
- `ContrastTarget` (`Soft` / `Standard` AA / `High` AAA) with `ContrastThresholds`, `apply_contrast_target`, and `audit_for_target`; enforced schemes now pass every audited pair (the floor check runs after 8-bit quantization, fixing pairs that landed at e.g. 6.98:1 or 2.98:1).
- `ThemeShape` + `RadiusStyle`: spacing unit, radius style/scale, corner curve, border width, sans/mono font stacks (sanitized), and shadow strength, applied via `ThemeShape::to_patch`.
- `generate_tailwind_theme` gains `target~` (default `Standard`) and optional `shape?`; `DesignSystemSpec::to_tailwind_v4_theme_css` emits a paste-ready `@import "tailwindcss"` + `@theme` file.

### Fixes
- **Readable on-colors for saturated fills** (requires `opraying/colors@0.4.1`): `apply_contrast_target` now solves every solid fill (`accent` / `button_primary`, `success`, `warning`, `danger`, `info`) with `@ColorsDesign.solve_fill_pair` — APCA + OKLCH lightness pick white vs. dark ink, and a fill that misses the target is darkened in OKLCH instead of flipping to black text. `ContrastThresholds` gains `on_fill_apca` (Soft 45 / Standard 60 / High 75). Green / teal / orange accents now ship white text; genuinely light fills (yellow, lime) keep dark ink.

### Features (`Tailwind`)
- `ease-spring-<name>` is real physics: spring tokens compile to a CSS `linear()` easing plus the spring's settle time (`spring_position`, `spring_settle_ms`, `spring_linear_easing_css`, `spring_damping_ratio`).
- `duration-<token>` / `delay-<token>` resolve `design.tokens.durations` (`duration-fast` / `normal` / `slow`).

### Features (`TailwindTokens` · HOLT alignment)
- `semantic_palette.mbt`: `SemanticFamily` (Apple / Neutral / Synth / Terminal), `SemanticPalette` (the 12 app-shell slots HOLT uses), `semantic_family_palette`, `semantic_token_map`, `semantic_design_system`, and `DesignSystemSpec::to_tokens_json_str` — a complete light + dark spec under HOLT token names.
- `DesignSystemSpec::to_moonbit_source`: paste-ready, moonfmt-clean MoonBit that rebuilds the whole spec.
- `DesignSystemSpec` JSON round-trips `springs` (`{stiffness, damping, mass}` or `[k, c, m]`). Consumers pinned to `opraying/tailwind@0.3.9` ignore the key; use the MoonBit export for springs there.
- `generate_tailwind_theme` gains `tokens_patch?`; new `scaled_text_scale(scale~, leading~)`; the token map adds `raised`, `inactive-accent`, `field`.

### Demo (`examples/color-system-studio`)
- Studio v3 — a HOLT Design System Program: the rail exposes every `DesignSystemSpec` dimension live (seeds, 12 pinnable HOLT slots per appearance, spacing, radii + per-token overrides, corner curve, border widths, fonts, type scale / leading, shadows, durations, spring stiffness / damping / mass), HOLT family presets, and a HOLT one-click export (DesignSystemSpec JSON + MoonBit source).
- Components Gallery rebuilt with interactive controls (switch, checkbox, radio, tabs with sliding indicators, accordion, popover, menu, dialog, toasts, sortable / filterable / selectable data table), Typography Scale, Elevation & Radius specimens, and a Motion & Spring Lab (step-response curve, drag-and-release integrator, compiled `ease-spring-*` transitions). App Showcase adds a HOLT / Codex-style agent workbench with active / inactive window states.
- Studio v2: every `ThemeSeed` / contrast-target / CVD-severity / shape parameter recomputed in MoonBit; saved-theme library (localStorage), autosave, `#theme=` share links, import, and copy/download of Tailwind v4 CSS, shadcn vars, Codex vars, DesignSystem JSON, MoonBit `studio_theme()` snippet, and studio config.
- Preview regions are compiled by a second `TailwindSheet` with the user's `DesignSystemSpec`; the studio chrome uses a WCAG-guarded scheme so it stays readable under any palette.
- `verify-classes.mjs` proves 0 missed utilities for the chrome spec and extreme preview specs.

## 0.4.0 (2026-12-08)

### Features (`TailwindTokens` & `examples/color-system-studio`)
- Upgraded `opraying/colors` dependency to `0.4.0` (Stripe Accessible Color System + Codex surface engine).
- Added `TailwindTokens/theme_generator.mbt`: `surface_scheme_to_token_map`, `generate_tailwind_theme`, `scheme_to_codex_css_vars`, and `DesignSystemSpec::to_oklch_css_variables_stylesheet` (emitting Tailwind v4 `oklch(...)` CSS custom properties).
- Added interactive JS-target HTML demo at `examples/color-system-studio/` (`studio.mbt` + `index.html` + `build.sh`) visualizing Stripe's HSL vs. OKLCH/CIELAB lightness uniformity curves, 6-hue 50–900 accessible scales, 10×10 contrast pairing matrix, live Codex × Tailwind v4 component preview, CVD simulation, and WCAG 2.1 + APCA audit.

## 0.3.2 (2026-12-03)

### Bug Fixes (`TailwindMerge`)
- **Stop single-axis `w`/`h` from superseding `size`**: Removed `"w" => ["size"]` and `"h" => ["size"]` from `supersede` (`size` supersedes `w` and `h`, not vice versa), so `cn_merge("size-4 w-8")` returns `"size-4 w-8"` and `cn_merge("size-4 h-8")` returns `"size-4 h-8"` without losing the orthogonal axis.

## 0.3.1 (2026-12-03)

### Bug Fixes (`TailwindMerge`)
- **Preserve `!important` longhands on shorthand merge**: Fixed `cn_merge` dropping subsequent non-important shorthands when an earlier longhand was `!important` (`cn_merge("!pl-4 p-2") == "!pl-4 p-2"`, `cn_merge("py-1 !pl-4 p-2") == "!pl-4 p-2"`).
- **Depth-aware `/` scanning & arbitrary length classification**: `classify_text_body` now scans `/` only at `[]`/`()` depth `0` so `text-[calc(100%/2)]` is not split on the inner `/`; added zero-alloc `is_arbitrary_length_view` consistently across `text-*`, `border-*`, `ring-*`, `outline-*`, `decoration-*`, `ring-offset-*`, and `stroke-*` so `text-[var(--fg)]`, `border-[var(--c)]`, and `ring-[var(--c)]` classify as colors while `outline-[4px]`, `text-[18px]`, and `text-[calc(100%/2)]` classify as size/width.
- **Background image/gradient arbitrary routing**: Routed `bg-[url(...)]`, `bg-[image:...]`, `bg-(image:...)`, `bg-[linear-gradient(...)]`, `bg-[radial-gradient(...)]`, and `bg-[conic-gradient(...)]` to `"bg-gradient"` so `cn_merge("bg-slate-900 bg-[url(a.png)]")` preserves both.

### Performance & Allocation Hygiene
- **Zero-alloc flat palette tables**: Replaced per-lookup 11-element `Array[UInt32]` allocations in `TailwindTokens/palette.mbt` with module-level flat `FixedArray[UInt32]` tables (`palette_v3_table`, `palette_v4_table`).
- **Memoized preset singletons**: Memoized `shadcn_design_system()` and `eightbit_design_system()` singletons with pre-populated `cached_key` (matching `default_design_singleton`).
- **Zero-alloc `compile_tw_classes` cache hits**: Fast-pathed `default_design_system()` onto `default_global_tw_lru` looked up directly by `StringView`, and maintained a bounded `Map[String, ArenaLru]` keyed by `design.cache_key()` for custom designs so they also hit directly by `StringView`.
- **Hoisted static tables & reduced string copies**: Hoisted per-call static literal arrays in `Tailwind/values.mbt` and `Tailwind/v4_utilities.mbt` to module-level `FixedArray` constants; rewrote `unwrap_bracket` and `normalize_css_math_spaces` with UTF-16 code unit indexing (eliminating `.to_array()`); reduced redundant `StringView -> String` copies in `Tailwind/parse.mbt`, `Tailwind/values.mbt`, and `TailwindTokens/design_system.mbt`.
- **Streamed CSS emission & O(R) layer precomputation**: Streamed `render_rule_css` / `write_rule_css` into a single `StringBuilder` and precomputed `rule_property_layer(r)` in `O(R)` before `sort_by` in `TailwindSheet::to_css_with_options`.

### Scripts & CI Hygiene
- Replaced hardcoded Holt worktree path in `scripts/verify-parity.sh` with clean probing (`TAILWIND_ORACLE_DIR`, local/sibling `node_modules/tailwindcss`, `node` `require.resolve`).
- Added `--git-common-dir` worktree fallback and prior-semver API baseline diff fallback in `scripts/ci.sh`.

## 0.3.0 (2026-12-01)

### Performance Hot-Path Fixes
- **O(1) memoized `DesignSystemSpec::cache_key()`**: Replaced per-call multi-map sorting and multi-KB string building with a compact 128-bit dual-FNV-1a fingerprint (now including `durations` and `springs`) memoized on `DesignSystemSpec`, plus a cached default singleton for `default_design_system()` and O(1) `TailwindCompiler::set_design` comparison.
- **Single-pass `CompiledClassList::apply_with_props`**: Added precomputed `has_text_color`, `has_default_leading`, and `has_parts` flags on `CompiledClassList` so rule conditions evaluate at most once per rule and `AccumParts` allocation/finalization is skipped when unused.

### CSS Architecture & Cascade Fidelity
- **Tailwind v4 shorthand-before-longhand cascade ordering**: `TailwindSheet` now orders utility rules by property specificity layer (`p-4` before `px-2`/`pt-2`, `size-4` before `w-2`/`h-2`, `inset-0` before `inset-x-0`/`top-0`, `rounded` before `rounded-t`/`rounded-tl`, `border` before `border-x`/`border-t`, `gap-4` before `gap-x-2`, `overflow-hidden` before `overflow-x-auto`).
- **`TailwindSheetOptions` & `to_css_with_options`**: Added configurable `@layer theme, base, components, utilities;` wrapping, `@property --tw-*` initial-value declarations, dark mode strategies (`ClassLegacy`, `ClassWhere` `:where(.dark, .dark *)`, `Media`), and `hover_media` (`@media (hover: hover)`).
- **OKLab `color-mix` & zero-specificity child selectors**: Switched `css_theme_color_expr` to `color-mix(in oklab, ...)` and updated `space-*`/`divide-*` selectors to `:where(... > :not(:last-child))`.

### Tailwind v4.3.2 Utilities, Arbitrary Values, Gradients & Variants
- **New v4.3.2 utilities**: `text-shadow-*` (`ResolvedStyle.text_shadow`), `mask-*` (`ResolvedStyle.mask_image`), `drop-shadow-*`, `field-sizing-*`, `scheme-*`, `font-stretch-*`, composable `backdrop-*` filter chain (`--tw-backdrop-*`), `bg-*` size/position/repeat/attachment/clip/origin/blend, 3D transforms (`rotate-x/y/z-*`, `scale-z-*`, `backface-*`, `transform-3d`/`flat`, `perspective-origin-*`), `scroll-m*`/`scroll-p*`, `snap-*`, `scroll-auto`/`smooth`, `touch-*`, `overscroll-*`, `columns-*`, `break-before/after/inside-*`, `float-*`/`clear-*`, `list-*`, `border-collapse/separate/spacing-*`, `table-auto/fixed`, `caption-*`, `content-*`, `sr-only`/`not-sr-only`, `hyphens-*`, `forced-color-adjust-*`.
- **Gradients**: Added interpolation modifiers (`/oklch`, `/srgb`, `/hsl`, `/oklab`, `/longer`, `/shorter`, `/increasing`, `/decreasing`), negative `-bg-conic-*` angles, `bg-conic-<angle>`, and `bg-radial-[at_25%_25%]`.
- **Arbitrary values, CSS Color 4 & unregistered CSS vars**: Extended `CssLength` (`Raw`) for `em`/`vw`/`vh`/`dvw`/`dvh`/`svw`/`svh`/`lvw`/`lvh`/`ch`/`cqw`/`cqh`/`cqi`/`cqb` and `calc()`/`min()`/`max()`/`clamp()`; arbitrary bare spacing multipliers (`p-13`, `w-17`, `gap-5.5`); CSS Color 4 `oklch()`/`oklab()`/`lab()`/`lch()`/`hwb()`/`color-mix()` and 148 CSS named colors; unregistered CSS custom properties `bg-(--brand)`, `text-(--fg)`, `w-(--sidebar-w)`, `bg-[var(--foo)]`.
- **Variants**: Pseudo-elements (`before:`, `after:`, `placeholder:`, `selection:`, `marker:`, `file:`, `backdrop:`, `first-letter:`, `first-line:`, `details-content:`), modern v4 variants (`user-valid:`, `user-invalid:`, `in-range:`, `out-of-range:`, `popover-open:`, `pointer-coarse/fine:`, `any-pointer-coarse/fine:`, `inverted-colors:`, `noscript:`), and compound variants (`group-has-[...]:`, `peer-has-[...]:`, `in-data-[...]:`, `supports-[...]:`, `not-supports-[...]:`).
- **`TailwindMerge`**: Canonicalized compound variant prefixes (`hover:md:p-2` vs `md:hover:p-4`), added conflict families for all v4.3.2 utilities, fixed arbitrary CSS Color 4 color-vs-width classification, and mapped arbitrary CSS properties (`[padding:8px]`, `[color:red]`, `[background-color:red]`) to standard utility conflict groups.

## 0.2.0 (2026-12-01)

### Accuracy & Official Tailwind CSS v4.3.2 / W3C CSSOM Parity
- **`.flex` / `.inline-flex` spec fix**: Removed `DefaultFlexRow` (`flex-direction: row`) from `.flex` and `.inline-flex` CSS output so `class="flex-col md:flex"` preserves `flex-direction: column` in both W3C CSSOM and `ResolvedStyle`.
- **Official Tailwind v4.3.2 242-color OKLCH -> sRGB palette**: Updated `TailwindTokens.palette_v4_rgb` across all 22 families x 11 stops (`50..950`) to match official `tailwindcss@4.3.2` OKLCH gamut-mapped sRGB values (`<= 1/255` delta vs CSS Color 4 & Chromium), while preserving `palette_rgb` for Tailwind v3 compatibility.
- **Tailwind v4 defaults & scales**: Bare `ring` aligned to `1px currentColor`; added `inset-ring` / `inset-ring-*` and `inset-shadow-2xs`/`xs`/`sm`/`none`; aligned v4 radius (`xs`..`4xl`, `rounded-full` -> `calc(infinity * 1px)`), shadow, blur (`blur-xs`..`3xl`, `backdrop-blur-xs`), and `@container` (`@3xs`..`@7xl`) scales; fixed `h-screen` -> `100vh`, `max-w-none` -> `none`, `max-w-prose` -> `65ch`, `aspect-4/3` -> `4 / 3`, and composed CSS custom-property chains for borders, outlines, 5-slot box-shadows, filters, `font-variant-numeric`, gradients, and individual `translate`/`scale`/`rotate` transforms.
- **Expanded Tailwind v4 utilities**:
  - Typography: `text-<size>/<leading>` modifiers (`text-sm/6`, `text-base/tight`, `text-lg/[22px]`, `text-[15px]/5`), `font-variant-numeric` (`tabular-nums`, `lining-nums`, `oldstyle-nums`, `proportional-nums`, `diagonal-fractions`, `stacked-fractions`, `ordinal`, `slashed-zero`, `normal-nums`), `decoration-*` (color/style/thickness), `underline-offset-*`, `overline`, `indent-*`, `align-*`, `break-*`, v4 `wrap-break-word`/`wrap-anywhere`/`wrap-normal`, `text-wrap`/`text-nowrap`/`text-balance`/`text-pretty`, and distinct `text-left`/`text-right` vs `text-start`/`text-end`.
  - Layout, sizing, grid & logical properties: `box-border`/`box-content`, `order-*`/`-order-*`, `place-content-*`/`place-items-*`/`place-self-*`/`justify-items-*`/`justify-self-*`, `auto-cols-*`/`auto-rows-*`, `grid-cols-subgrid`/`grid-rows-subgrid`, logical `border-s`/`border-e` & `rounded-s*`/`rounded-e*`/`rounded-ss*`/`rounded-se*`/`rounded-es*`/`rounded-ee*`, and real child-combinator CSS emission for `space-x-*`/`space-y-*`/`space-*-reverse`/`divide-x*`/`divide-y*`/`divide-*` color/style/reverse.
  - Effects, gradients, SVG, transitions & arbitrary props: `-bg-linear-*`, `bg-conic*`, independent `from-10%`/`via-50%`/`to-90%` stop positions, `fill-*`/`stroke-*`, `duration-*`/`delay-*`/`ease-*`/`transition*` (`transition-property`, `transition-duration`, `transition-delay`, `transition-timing-function`), `animate-*` with automatic `@keyframes` emission, `object-*`, `mix-blend-*`, `isolate`/`isolation-auto`, `accent-*`, `caret-*`, `appearance-*`, `resize*`, `will-change-*`, and arbitrary CSS properties `[mask-type:luminance]` / `[--card-pad:16px]`.
- **Expanded Tailwind v4 variants**: `*:`, `**:`, `not-*:`, `has-*:`, `has-[...]:`, `in-*:`, `nth-*:`, `nth-last-*:`, `empty:`, `enabled:`, `required:`, `read-only:`, `placeholder-shown:`, `autofill:`, `inert:`, `starting:`, `print:`, `portrait:`/`landscape:`, `contrast-more:`/`contrast-less:`, `forced-colors:`, and arbitrary variants `[&>*]:`, `[&_p]:`, `[@supports(...)]:`.
- **`TailwindMerge` (`cn_merge`) v4 completeness**: Aligned conflict groups across all new utilities (`text-sm/6` superseding `leading-*` while `leading-*` preserves `text-sm`, `inset-ring` vs `ring`, `inset-shadow` vs `shadow`, logical `ps`/`pe`/`ms`/`me`/`start`/`end`/`rounded-s*`/`border-s*`, `space-x` distinct from `gap-x`, `divide-*`, `wrap-*`/`break-*`, `box-*`, `order-*`, `decoration-*`, `object-*`, `fvn-*`, and arbitrary `[prop:val]`).

### Performance
- Replaced O(N) `touch_lru` array scan/shift in `TailwindCompiler` and `compile_tw_classes` with an O(1) arena doubly-linked index list (`ArenaLru` keyed by `StringView` for zero-alloc cache hits).
- Rewrote `parse_tw_classes` and `TailwindMerge::cn_merge` to scan `StringView` UTF-16 code units in-place with fast first-code-unit dispatch, delivering **2.69x** speedup on `cn_merge_10k`, **1.70x** on `warm_lru_lookup_50k`, and **1.33x** on `cold_compile_corpus_x200` (native `--release`).

### Verification
- Added live dual differential oracle script `./scripts/verify-parity.sh` (Stage 1: official `tailwindcss@4.3.2` compiler across 242 OKLCH colors + 477 cases; Stage 2: Headless Chromium W3C CSSOM `getComputedStyle` across 180 cases / 292 computed-style assertions + 43 `ResolvedStyle` checks).
- Distilled 280+ v4 parity cases directly into MoonBit `*_test.mbt` suites enforced on every `moon test` (`native + js`, debug + release).

## 0.1.0 (2026-11-30)

- Initial release of standalone pure-MoonBit (`native + js`, zero-FFI) Tailwind v4 styling engine `opraying/tailwind`.
- `TailwindMerge`: Bracket-aware conflict-group deduplication (`cn_merge`, `cn_merge_all`) supporting variant prefixes, leading/trailing `!` important modifiers, and shorthand-vs-longhand superseding.
- `TailwindTokens`: Complete Tailwind v4 & v3 static token tables, neutral value IR types (`CssLength`, `RgbaColor`, `CornerCurve`, `BoxShadowSpec`, `GradientSpec`, `FilterSpec`, `TransformSpec`, `TransitionSpec`), and multi-dimensional `DesignSystemSpec` (`default`, `shadcn`, `8bit`, JSON codec, CSS variables emission).
- `Tailwind`: Full Tailwind v4 utility & compound-variant compiler (`TailwindCompiler` bounded LRU cache, `VariantRank` cascade sorting, `TwContext::diff_deps` dirty bitmasks, consumer-neutral `TwDecl` IR, built-in `ResolvedStyle` evaluator, and `TailwindSheet` deduplicated CSS emitter).

