///|
/// Multi-space color model (`Rgb`, `Hsv`, `Hsl`, `Oklch`) backed by `opraying/colors/Colors`.

///|
pub using @Colors {type Hsv, type Hsl, type Oklch}

///|
#derive(Eq, Debug)
pub(all) struct Rgb {
  r : Double
  g : Double
  b : Double
  a : Double
}

///|
fn Rgb::to_colors_rgba(self : Rgb) -> @Colors.Rgba {
  @Colors.Rgba::new(self.r, self.g, self.b, a=self.a)
}

///|
fn rgb_from_colors_rgba(c : @Colors.Rgba) -> Rgb {
  { r: c.r, g: c.g, b: c.b, a: c.a, }
}

///|
pub fn Rgb::new(r : Double, g : Double, b : Double, a~ : Double = 1.0) -> Rgb {
  rgb_from_colors_rgba(@Colors.Rgba::new(r, g, b, a~))
}

///|
pub fn Rgb::from_u32(rgb : UInt32, alpha~ : Double = 1.0) -> Rgb {
  rgb_from_colors_rgba(@Colors.Rgba::from_u24(rgb, alpha~))
}

///|
pub fn Rgb::to_u32(self : Rgb) -> UInt32 {
  self.to_colors_rgba().to_u24()
}

///|
pub fn Rgb::to_hex(self : Rgb) -> String {
  self.to_colors_rgba().to_hex_rgb()
}

///|
pub fn rgb_to_hsv(rgb : Rgb) -> Hsv {
  @Colors.rgba_to_hsv(rgb.to_colors_rgba())
}

///|
pub fn hsv_to_rgb(hsv : Hsv) -> Rgb {
  rgb_from_colors_rgba(@Colors.hsv_to_rgba(hsv))
}

///|
pub fn rgb_to_hsl(rgb : Rgb) -> Hsl {
  @Colors.rgba_to_hsl(rgb.to_colors_rgba())
}

///|
pub fn hsl_to_rgb(hsl : Hsl) -> Rgb {
  rgb_from_colors_rgba(@Colors.hsl_to_rgba(hsl))
}

///|
pub fn rgb_to_oklch(rgb : Rgb) -> Oklch {
  @Colors.rgba_to_oklch(rgb.to_colors_rgba())
}

///|
pub fn oklch_to_rgb(ok : Oklch) -> Rgb {
  rgb_from_colors_rgba(@Colors.oklch_to_rgba(ok))
}

///|
/// Synchronized color model preserving hue/saturation across achromatic grays.
pub struct ColorModel {
  rgb : Rgb
  hsv : Hsv
  hsl : Hsl
  oklch : Oklch
  priv inner : @Colors.ColorModel
}

///|
fn model_from_colors(m : @Colors.ColorModel) -> ColorModel {
  {
    rgb: rgb_from_colors_rgba(m.rgb),
    hsv: m.hsv,
    hsl: m.hsl,
    oklch: m.oklch,
    inner: m,
  }
}

///|
pub fn ColorModel::from_rgb(rgb : Rgb) -> ColorModel {
  model_from_colors(@Colors.ColorModel::from_rgba(rgb.to_colors_rgba()))
}

///|
pub fn ColorModel::from_u32(rgb : UInt32, alpha~ : Double = 1.0) -> ColorModel {
  model_from_colors(@Colors.ColorModel::from_u24(rgb, alpha~))
}

///|
pub fn ColorModel::follow_rgb(self : ColorModel, rgb : Rgb) -> ColorModel {
  model_from_colors(self.inner.follow_rgba(rgb.to_colors_rgba()))
}

///|
pub fn ColorModel::with_hsv(self : ColorModel, hsv : Hsv) -> ColorModel {
  model_from_colors(self.inner.with_hsv(hsv))
}

///|
pub fn ColorModel::with_hsl(self : ColorModel, hsl : Hsl) -> ColorModel {
  model_from_colors(self.inner.with_hsl(hsl))
}

///|
pub fn ColorModel::with_oklch(self : ColorModel, ok : Oklch) -> ColorModel {
  model_from_colors(self.inner.with_oklch(ok))
}
