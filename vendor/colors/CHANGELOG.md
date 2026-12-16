# Changelog

## [0.4.3] - 2026-12-12

_Changes since `bea5a5a6bbb2244f7d6b86021de36cd6c7980810`_

### Bug Fixes

- fix(package): ship only packages and standard docs (#1) (`d1bf578`)

## 0.4.2

### Performance (bit-identical output)
- `srgb_to_linear`: exact 8-bit channel values (`k / 255.0`, e.g. every `Color::to_rgba` channel) come from the existing 256-entry table built by the same formula instead of `pow`; other inputs are unchanged.
- `contrast_apca`: the `pow(c, 2.4)` channel term uses the same exact 8-bit table trick; the per-call closure is gone. `wcag_contrast` / `contrast_apca` on 8-bit colors are ~3.3x faster.
- `solve_for_contrast` / `ensure_contrast`: background luminance computed once per solve (not per candidate), the best candidate's ratio cached instead of recomputed, no per-step tuples. `generate_accessible_scale` and the WCAG re-check in `generate_surface_scheme` share one memo of evaluated bisection candidates per (seed, background), and derive `WcagLevel` from the ratio already computed. `generate_surface_scheme` ~1.3x faster.
- CSS parser: `hsl()`/`hsla()`, `hwb()`, `lab()`, `lch()` and `color()` parse over views of the input (no lowercase copy, token strings or argument arrays of strings).

### Cleanup
- Removed the String-wrapper parser helpers superseded by their `StringView` versions (`parse_color_fn_parts`, `parse_unit_or_pct`, `parse_angle_rad`, `split_color_args`, `parse_alpha_channel`).

## 0.4.1
- Fixed unreadable black text on saturated solid fills (`ColorsDesign/accessible_theme.mbt`). The private `pick_on_color` compared black and white by WCAG 2.1 ratio only; WCAG 2.1 weights the green channel at `0.7152`, so mid-lightness green / teal / cyan / orange buttons (`#16a34a`, `#059669`, `#22c55e`, `#f97316`) got near-black text.
  - New `prefers_dark_on_fill` / `pick_on_fill`: dark ink only when the fill is genuinely light (OKLCH `L >= on_fill_dark_text_min_oklch_l` = 76) **and** APCA rates dark text at least `on_fill_dark_text_min_apca_gain` (15 Lc) better than white; everything else gets white.
  - New `solve_fill_pair` / `FillPair`: when the preferred pairing misses the WCAG ratio or APCA `|Lc|` floor, the **fill** moves in OKLCH lightness (hue and chroma kept, gamut mapped) by the smallest sufficient amount; the text color is never swapped.
  - `generate_surface_scheme`: `accent`, `button_primary`, `success`, `warning`, `danger`, and `info` are now the solved fills when `enforce_wcag` is on (raw hues stay in `seed`; soft backgrounds, `text_accent`, `selection`, and the scales still derive from the raw seed). **Behavior change:** e.g. a `#22c55e` accent now paints buttons `#00893c` with white text instead of `#22c55e` with black text.
- Fixed `generate_surface_scheme` leaving `text_accent` / `border_focus` a hair under their WCAG floor after 8-bit quantization for some hues (e.g. `#059669` at 4.48:1, `#f97316` focus ring at 2.9996:1); the solved color is now verified after quantization.

## 0.4.0
- Added Stripe-inspired Accessible Color System + Codex parametric surface theme kernel in `ColorsDesign/accessible_theme.mbt`:
  - `solve_for_contrast`, `default_accessible_targets`, `generate_accessible_scale`, `AccessibleScale`, `AccessibleScaleStep`, `hsl_naive_scale`, and `contrast_matrix` (OKLCH lightness binary search targeting exact WCAG contrast ratios across arbitrary hues).
  - `ThemeSeed` (`ThemeSeed::light`, `ThemeSeed::dark`), `SurfaceScheme`, `generate_surface_scheme`, and `SurfaceScheme::audit` (`ContrastAuditEntry` with WCAG 2.1 + APCA Lc verification).

## 0.3.5
- Round 5 + Round 6 final algorithmic & compiler-physics optimization (**-15.6% native** on top of 0.3.4 / **6.25× faster than 0.3.1** at `77.6 ms`; **-16.0% JS compute** / **2.38× faster end-to-end JS** at `239.5 ms`; minimal `Color` consumer JS `--release` **3.8 KB raw / 1.05 KB gz**):
  - `Colors/spaces.mbt`, `Colors/packed.mbt`, `Colors/rgba.mbt`, `Colors/wide.mbt`: 257-entry `cbrt_01_lut` + 1-step Halley `cbrt_fast_01` (`< 1e-8` error on `(0.004, 1.0]`, eliminating `libm cbrt` across `Color::lerp_oklab`, `rgba_to_oklab`, and `rgba_to_lab`).
  - `Colors/packed.mbt`: 256-entry `hex_pair_upper_lut` / `hex_pair_lower_lut` for `Color::to_hex` and `rgba_u32_to_hex` (**1.90× faster `to_hex`** at `6.3 ms` and smaller minimal JS bundle via `StringBuilder` tree-shaking).
  - `Colors/css.mbt`: zero-tuple index-based CSS argument scanning (`scan_color_args_3_or_4` without `StringView` slice allocations per token) and single-pass `parse_double_trimmed_v` directly on index ranges.
  - `ColorsBlend/gamut.mbt`: direct linear-LMS gamut-map math inside `to_gamut` binary search (eliminating `Rgba`/`Oklab` round-trips, **2× faster `to_gamut`** at `5.9 ms`).

## 0.3.4
- Round 3 + Round 4 deep algorithmic & compiler-physics optimization (**-41.2% native** on top of 0.3.3 / **5.27× faster than 0.3.1**; **-25.8% JS compute** / **2.14× faster end-to-end JS**):
  - `Colors/spaces.mbt` & `Colors/wide.mbt`: 513-entry piecewise-linear `srgb_to_linear_fast` and `linear_to_srgb_fast` LUTs (error `< 1.2e-5`, 0 `libm pow` calls) used across `Color::lerp_oklab`, `oklab_to_rgba`, and `rgba_to_lab`.
  - `Colors/css.mbt`: closure-free unrolled `scan_color_args_3_or_4` (eliminating per-call heap `Ref[Int]` + closure object), 26-bucket first-letter index for 148 CSS named colors, O(1) first-char + `lparen` dispatch, and `parse_double_trimmed_v` avoiding redundant `trim()`.
  - `ColorsBlend/gamut.mbt`: linear-space `in_gamut` check inside binary search (eliminating 42 `pow(x, 1/2.4)` calls per `to_gamut`).
  - `ColorsBlend/delta_e.mbt`: Chebyshev angle-addition identities computing all 4 harmonic cosines from a single `(sin, cos)` pair + top-level `de2000_hp`.
  - `ColorsDesign/hct.mbt`: warm-started `J` across outer chroma binary search iterations (**4.93× faster HCT** vs 0.3.2).

## 0.3.3
- Round-2 profile-driven optimization (**-53.4% native** on top of 0.3.2 / **3.10× faster than 0.3.1**; **-31.4% JS compute**):
  - `Colors/css.mbt`: zero-allocation `StringView` argument scanner (`scan_color_args_3_or_4`), case-insensitive `StringView` binary search for all 148 CSS named colors, and fast IEEE-754 decimal parser (`parse_double_opt_v`) avoiding stdlib Eisel-Lemire overhead on common CSS numbers.
  - `Colors/wide.mbt`: pre-multiplied 16-digit linear sRGB -> XYZ-D50 matrix in `rgba_to_lab` (eliminating a full 3×3 matrix multiply + `WideColor` struct round-trip per `to_lab()`/`delta_e_2000()`).
  - `ColorsBlend/gamut.mbt`: tightened binary search to 14 iterations and skipped coarse-phase `to_oklab` on clipped candidates.
  - `ColorsDesign/hct.mbt`: safeguarded secant interpolation for CAM16 `y(J)` solver (~5 iters vs 24) and 13-iter outer chroma search (~6× fewer `pow()` calls per `Hct::to_rgba`).

## 0.3.2
- Deep native & JS artifact-guided performance tuning (**~1.45× faster on native**, **~1.49× faster on JS** across mixed workload):
  - `Colors`: 256-entry `srgb_u8_to_linear_lut` eliminating `libm pow(x, 2.4)` on 8-bit `Color::lerp_oklab`, `Color::relative_luminance`, and `RGBColor::to_linear_rgb`; zero-allocation `StringView` `#hex` parsing (`parse_hex_view`) and fast `(` guard before relative-color scan; direct bit-packed `Color::lerp` without `round()`/`clamp()`.
  - `ColorsBlend`: hoisted `cos(h)`/`sin(h)` out of `to_gamut` binary search (eliminating 48 trig calls/op); replaced all 5 `pow()` calls in `delta_e_2000` with `POW_25_7` constant and inline `pow7`/square multiplications.
  - `ColorsDesign`: hoisted `default_viewing_conditions` to a static module constant (zero per-call alloc/math) and precomputed hue trig + `inv_alpha_scale` outside `Hct::to_rgba` nested binary search (~1,400 trig/pow calls eliminated per solve).
  - `ColorsTerm`: replaced 6-step loop + bounds-checked array indexing in `to_xterm256` with a direct 5-comparison threshold ladder.

## 0.3.1
- Performance: eliminated heap `Array[Array[Double]]` matrix allocations in `Colors/spaces.mbt` and reduced `Color::to_hex` / `rgba_u32_to_hex` from 7 string allocations to 1 `StringBuilder(size_hint=7/9)`.
- Infrastructure: aligned `BUILD.md`, `CHANGELOG.md`, and `scripts/api-snapshot.sh` with the `opraying/mbt-*` ecosystem standard.

## 0.3.0
- Added CSS Color 5 Relative Color Syntax (`from <color>` with `calc(...)` evaluator) and `parse_light_dark`.
- Upgraded `WideColor::parse` to preserve wide-gamut coordinates for `oklch`/`oklab`/`lab`/`lch`/`color-mix`.
- Upgraded `color-mix()` to support all 7 interpolation spaces and all 4 hue policies.
- Added Material 3 CAM16 + HCT solver (`ViewingConditions`, `Cam16`, `Hct`, `TonalPalette`).
- Added `ToJson`/`FromJson` for `Color`, `Rgba`, `WideColor`, `DynamicColor`, `NaN`/`Infinity` clamping hardening, and comprehensive golden vector & `native`/`js` snapshot tests (57 tests).

## 0.2.0
- Added `WideColor` / `ColorSpace` (Display P3, Extended sRGB, Rec.2020, A98, ProPhoto, XYZ-D65/D50 + Bradford), `Hwb`, `Cmyk`, `Lab`, `Lch`.
- Added `ColorsBlend` (OKLCH gamut mapping, multi-space `mix`/`Gradient`, Porter-Duff + 16 CSS blend modes, Delta E OK/76/2000, perceptual adjustments).
- Added `ColorsDesign` (WCAG 2.1, APCA-W3, `ensure_contrast`, CVD simulation, OKLCH 50–950 scale, harmonies, `DynamicColor`).
- Added `ColorsTerm` (TrueColor, xterm-256, ANSI-16).

## 0.1.0
- Initial release unifying `moonbit-community/colors` (MIT) and `holt/core/color`.

