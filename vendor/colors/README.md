# opraying/colors

Zero-FFI pure-MoonBit color standard library (`native`, `wasm`, and `js`, zero external dependencies beyond `moonbitlang/core`).

## Packages

| Package | Role |
| --- | --- |
| `opraying/colors/Colors` | Packed `0xRRGGBBAA` `Color`, normalized `[0, 1]` `Rgba`, `WideColor` (`DisplayP3`, `ExtendedSrgb`, `LinearSrgb`, `A98Rgb`, `ProPhotoRgb`, `Rec2020`, `XyzD65`, `XyzD50`), `Hsv`/`Hsl`/`Hwb`/`Cmyk`/`Lab`/`Lch`/`Oklab`/`Oklch`, `RGBColor`/`LinearRGBColor`/`XYZColor`/`LUVColor`, hue-preserving `ColorModel`, CSS Color 4 parser & formatter |
| `opraying/colors/ColorsBlend` | CSS Color 4 OKLCH binary-search gamut mapping (`in_gamut`, `to_gamut`, `to_srgb_gamut`, `to_p3_gamut`), premultiplied `mix` & `Gradient` with `HueInterpolation`, Porter-Duff `composite` / `alpha_over`, 16 W3C `BlendMode`s, Delta E (`delta_e_ok`, `delta_e_76`, `delta_e_2000`), and perceptual adjustments (`lighten`, `darken`, `saturate`, `desaturate`, `rotate_hue`, `tint`, `shade`, `tone`, `invert`, `grayscale`) |
| `opraying/colors/ColorsDesign` | WCAG 2.1 (`wcag_contrast`, `wcag_level`, `meets_wcag_aa`, `meets_wcag_aaa`), APCA-W3 (`contrast_apca`), contrast remediation (`ensure_contrast`, `solve_for_contrast`, `pick_on_fill`), CVD simulation (`simulate_cvd`), OKLCH 50–950 & CAM16/HCT tonal scales, `SurfaceScheme`, and `DynamicColor` |
| `opraying/colors/ColorsTerm` | Terminal color quantization (`TrueColor`, `Ansi256`, `Ansi16`) and SGR escape formatting (`ansi_fg`, `ansi_bg`, `ansi_reset`) |

## Usage

Add `"opraying/colors"` to your `moon.mod` and import the needed packages (for example `opraying/colors/Colors`, `opraying/colors/ColorsBlend`, and `opraying/colors/ColorsDesign`) in `moon.pkg`:

```moonbit
fn main {
  let brand = @Colors.Color::parse("#3b82f6").unwrap().to_rgba()
  let bg = @Colors.Rgba::white()
  let mixed = @ColorsBlend.mix(brand, bg, 0.25, space=Oklab)
  let accessible = @ColorsDesign.ensure_contrast(mixed, bg, min_ratio=4.5)
  println(accessible.to_hex_rgb())
}
```

## Design

`Colors` separates compact integer storage (`Color` packed as `0xRRGGBBAA`) from linear/perceptual math (`Rgba`, `Oklab`, `Oklch`, and wide-gamut `WideColor` with Bradford D50/D65 chromatic adaptation). `ColorModel` preserves hue angles when lightness or chroma crosses zero, preventing slider jumps in color pickers. `ColorsBlend` and `ColorsDesign` implement CSS Color 4 OKLCH gamut reduction, WCAG 2.1, APCA-W3, and CAM16/HCT surface scheme generation with contrast auditing.

## Changelog & License

See [`CHANGELOG.md`](CHANGELOG.md) for release notes. Licensed under Apache-2.0 (see [`LICENSE`](LICENSE)). Color space types `RGBColor`, `LinearRGBColor`, `XYZColor`, `LUVColor` and conversion traits are adapted from `moonbit-community/colors` under the MIT License.
