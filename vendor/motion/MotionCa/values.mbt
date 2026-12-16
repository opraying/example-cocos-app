///|
fn ns(s : String) -> @Foundation.NSString {
  @Foundation.NSString::of(s)
}

///|
fn cf_object(value : @Objc2Runtime.CFType) -> @Foundation.NSObject {
  match @Objc2Runtime.bridge_from_cf(value) {
    Some(obj) => obj
    None => abort("bridge CF value")
  }
}

///|
let extended_srgb : @Objc2Runtime.CFRetained[@CoreGraphics.CGColorSpace] = match
  @CoreGraphics.cg_color_space_create_with_name(
    @CoreGraphics.k_cg_color_space_extended_srgb(),
  ) {
  Some(space) => space
  None => abort("extended sRGB colour space")
}

///|
/// An sRGB colour in the extended range, so a spring's overshoot past 1
/// (or below 0) survives keyframes and interpolation; alpha is clamped.
pub fn cg_color(
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> @Objc2Runtime.CFRetained[@CoreGraphics.CGColor] {
  let comps : FixedArray[Double] = [r, g, b, a]
  let made = extended_srgb.with_raw(space => {
    @CoreGraphics.cg_color_create(Some(space), Some(comps[:]))
  })
  match made {
    Some(color) => color
    None => abort("CGColorCreate")
  }
}

///|
/// RGBA components of a colour, or transparent black for none.
pub fn color_components(
  color : @CoreGraphics.CGColor,
) -> (Double, Double, Double, Double) {
  if @Objc2Runtime.ptr_is_null(color.as_ptr()) {
    return (0.0, 0.0, 0.0, 0.0)
  }
  let n = color.number_of_components().to_int()
  let p = color.components()
  let at = (i : Int32) => p.read_f64(offset=(i * 8).to_int64())
  if n >= 4 {
    (at(0), at(1), at(2), at(3))
  } else if n == 2 {
    (at(0), at(0), at(0), at(1))
  } else {
    (0.0, 0.0, 0.0, 0.0)
  }
}

///|
fn numbers(xs : Array[Double]) -> @Foundation.NSArrayOf[@Foundation.NSNumber] {
  @Foundation.NSArrayOf::from_array(
    xs.map(x => @Foundation.NSNumber::number_with_double(x)),
  )
}

///|
/// A sample as the object Core Animation expects for `channel`.
pub fn sample_object(
  channel : @MotionLower.Channel,
  sample : @MotionLower.Sample,
) -> @Foundation.NSObject {
  match sample {
    Scalar(x) => @Foundation.NSNumber::number_with_double(x).as_nsobject()
    Flag(b) => @Foundation.NSNumber::number_with_bool(b).as_nsobject()
    Point(x, y) =>
      if channel is (Bounds | ShadowOffset) {
        @Foundation.NSValue::value_with_size(@CoreFoundation.CGSize::new(x, y)).as_nsobject()
      } else {
        @Foundation.NSValue::value_with_point(
          @CoreFoundation.CGPoint::new(x, y),
        ).as_nsobject()
      }
    Rgba(r, g, b, a) =>
      cg_color(r, g, b, a).with_raw(c => cf_object(c.as_cftype()))
    Text(s) => ns(s).as_nsobject()
    Shape(geometry) =>
      outline_path(geometry).with_raw(p => cf_object(p.as_cftype()))
    List(xs) => numbers(xs).as_nsarray().as_nsobject()
    Paint(p) => gradient_parts(p, @MotionCore.white).0.as_nsobject()
    Affine(m) =>
      @QuartzCore.ns_value_value_with_ca_transform3_d(transform_of(m)).as_nsobject()
  }
}

///|
fn point_object(p : @CoreFoundation.CGPoint) -> @Foundation.NSObject {
  @Foundation.NSValue::value_with_point(p).as_nsobject()
}

///|
/// A gradient paint as `CAGradientLayer` values: colours (multiplied by
/// `tint`), locations, start and end point (a radial gradient's end is its
/// centre plus radius).
fn gradient_parts(
  paint : @MotionCore.Paint,
  tint : @MotionCore.Color,
) -> (
  @Foundation.NSArray,
  @Foundation.NSArrayOf[@Foundation.NSNumber],
  @CoreFoundation.CGPoint,
  @CoreFoundation.CGPoint,
) {
  let (stops, start, end) = match paint {
    Linear(start~, end~, stops~) => (stops, start, end)
    Radial(center~, radius~, stops~) =>
      (stops, center, (center.0 + radius.0, center.1 + radius.1))
    Solid(c) =>
      ([{ at: 0.0, color: c, }, { at: 1.0, color: c, }], (0.5, 0.0), (0.5, 1.0))
  }
  let colors = @Foundation.NSArray::from_objects(
    stops.map(s => {
      let c = s.color
      cg_color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a * tint.a).with_raw(x => {
          cf_object(x.as_cftype())
        },
      )
    }),
  )
  (
    colors,
    numbers(stops.map(s => s.at)),
    @CoreFoundation.CGPoint::new(start.0, start.1),
    @CoreFoundation.CGPoint::new(end.0, end.1),
  )
}
