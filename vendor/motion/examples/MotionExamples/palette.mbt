///|
let pal_bg : @Motion.Color = @Motion.hex(0x0F1218)

///|
let pal_panel : @Motion.Color = @Motion.hex(0x1C2230)

///|
let pal_muted : @Motion.Color = @Motion.hex(0x7D8594)

///|
let pal_snow : @Motion.Color = @Motion.hex(0xF4F6FA)

///|
let pal_red : @Motion.Color = @Motion.hex(0xFF2D55)

///|
let pal_pink : @Motion.Color = @Motion.hex(0xFF7A9C)

///|
let pal_green : @Motion.Color = @Motion.hex(0x30D158)

///|
let pal_blue : @Motion.Color = @Motion.hex(0x0A84FF)

///|
let pal_amber : @Motion.Color = @Motion.hex(0xFFB340)

///|
/// Hit regions must not have a clear fill (it is not hittable), so they use
/// an alpha below one 8-bit step.
let hit_fill : @Motion.Paint = Solid(@Motion.hex(0xFFFFFF, alpha=0.002))

///|
/// A straight segment as a cubic, so line shapes morph into curves.
fn line_cubic(
  p : @Motion.Path,
  from : (Double, Double),
  to : (Double, Double),
) -> @Motion.Path {
  let (x0, y0) = from
  let (x1, y1) = to
  let dx = (x1 - x0) / 3.0
  let dy = (y1 - y0) / 3.0
  p.cubic_to(x0 + dx, y0 + dy, x0 + 2.0 * dx, y0 + 2.0 * dy, x1, y1)
}
