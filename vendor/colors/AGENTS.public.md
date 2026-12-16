# opraying/colors — Consumer Guide

Zero-FFI pure-MoonBit color library (`native+wasm+js`, stdlib-only) for parsing, wide-gamut conversions, perceptual blending, accessible theming, and terminal formatting.

## Architecture

Four layered packages share `Colors` as the base representation: `Colors` handles packed `0xRRGGBBAA` `Color`, normalized `[0, 1]` `Rgba`, `WideColor`, space structs, `ColorModel`, and CSS Color 4 parsing/formatting; `ColorsBlend` provides OKLCH gamut mapping, premultiplied mixing, gradients, Porter-Duff/CSS compositing, and Delta E; `ColorsDesign` adds WCAG/APCA contrast solving, CVD simulation, tonal scales, and `SurfaceScheme` generation; `ColorsTerm` quantizes `Color` to ANSI/xterm SGR codes.

## Packages

- `opraying/colors/Colors`: `Color`, `Rgba`, `WideColor`, `ColorSpace`, `ColorModel`, `Hsl`/`Hsv`/`Hwb`/`Cmyk`/`Lab`/`Lch`/`Oklab`/`Oklch`, `RGBColor`/`LinearRGBColor`/`XYZColor`/`LUVColor`, `parse_css_color`, `parse_light_dark`.
- `opraying/colors/ColorsBlend`: `in_gamut`, `to_gamut`, `to_srgb_gamut`, `to_p3_gamut`, `mix`, `Gradient`, `HueInterpolation`, `MixSpace`, `alpha_over`, `composite`, `blend_mode`, `delta_e_ok`, `delta_e_2000`.
- `opraying/colors/ColorsDesign`: `wcag_contrast`, `contrast_apca`, `ensure_contrast`, `solve_for_contrast`, `pick_on_fill`, `simulate_cvd`, `generate_accessible_scale`, `generate_surface_scheme`, `DynamicColor`, `Hct`, `TonalPalette`.
- `opraying/colors/ColorsTerm`: `TermColorMode`, `ansi_fg`, `ansi_bg`, `ansi_reset`, `to_xterm256`, `to_ansi16`.

## Common Usage Patterns

```moonbit
// Parse CSS Color 4 strings and convert or mix perceptually
let c = @Colors.Color::parse("oklch(0.65 0.2 250)").unwrap()
let p3 = @Colors.WideColor::display_p3(0.0, 1.0, 0.0)
let srgb = @ColorsBlend.to_srgb_gamut(p3)
let grad = @ColorsBlend.Gradient::even([c.to_rgba(), srgb], space=Oklch)

// Generate an audited light/dark UI surface scheme and resolve DynamicColor
let scheme = @ColorsDesign.generate_surface_scheme(
  @ColorsDesign.ThemeSeed::light(accent=c),
)
let on_btn = @ColorsDesign.pick_on_fill(scheme.button_primary)
let dyn = @ColorsDesign.DynamicColor::new(light=c, dark=on_btn)
let resolved = dyn.resolve(is_dark=true)
```

## Consumer Invariants & Pitfalls

- **`Color` vs `Rgba`**: `Color` packs `0xRRGGBBAA` 8-bit channels; `Rgba` stores `Double` channels in `[0.0, 1.0]`. Do arithmetic, interpolation, and contrast math on `Rgba` or `Oklab`/`Oklch`, then convert back with `.to_color()` once at the end to avoid repeated 8-bit quantization drift.
- **Wide-gamut clipping vs gamut mapping**: `WideColor::to_color_clipped()` and `to_rgba_clipped()` clamp out-of-gamut RGB values directly. Prefer `@ColorsBlend.to_gamut(wide, @Colors.Srgb)` or `to_srgb_gamut(wide)` to preserve hue via CSS Color 4 OKLCH binary search.
- **Hue preservation in pickers**: When driving UI sliders across gray/black/white, mutate `ColorModel` (`with_hsl`, `with_hsv`, `with_oklch`, `follow_rgba`) rather than converting through `Rgba` on every drag tick, which collapses hue to `0`.
- **Foreground selection on saturated fills**: Use `@ColorsDesign.pick_on_fill` or `solve_fill_pair` instead of naive WCAG luminance thresholds so saturated greens, teals, and cyans keep readable white ink.
