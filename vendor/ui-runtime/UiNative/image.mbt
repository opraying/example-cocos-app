/// - **Overlay**: builder-values — Native image & background widgets (`image`, `image_background`) and re-exported `ImageSource` registry from `@UiHostCore`.

///|
pub using @UiHostCore {
  type ImageSource,
  register_image_bytes,
  lookup_image_bytes,
}

///|
/// Native image widget (`ui:image`) supporting local file paths, raw PNG/JPEG `Bytes`,
/// and SF Symbol / freedesktop icon sources with `ImageFit`, `corner_radius`, and `tint`.
pub fn[Msg, R] image(
  source : ImageSource,
  fit~ : ImageFit = Contain,
  corner_radius? : Double,
  tint? : ColorToken,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  align? : Align,
  surface? : SurfaceToken,
  border? : Bool,
  alt? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = @Ui.ViewBuilder::make(
      NativeKind::Image.tag(),
    )
    .prop_str("image_source", source.to_wire())
    .prop_str("image_fit", fit.to_token())
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  match alt {
    Some(s) if !s.is_empty() => b = b.prop_str("placeholder", s)
    _ => ()
  }
  b = apply_identity(
    apply_layout(
      b,
      align?,
      grow?,
      flex_grow?,
      flex_shrink?,
      width?,
      height?,
      min_width?,
      max_width?,
      min_height?,
      max_height?,
      surface?,
      corner_radius?,
      border?,
    ),
    key,
    testid,
    ref_,
    tooltip,
    Option::None,
  )
  b.children([])
}

///|
/// Overlay container rendering `source` as a full-bleed background `image` beneath `children`
/// (`@effect/ui-native/kit/ImageBackground`).
pub fn[Msg, R] image_background(
  source : ImageSource,
  fit~ : ImageFit = Cover,
  corner_radius? : Double,
  tint? : ColorToken,
  padding? : Insets,
  spacing? : Double,
  align? : Align,
  justify? : Justify,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  surface? : SurfaceToken,
  border? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let bg = image(
    source,
    fit~,
    corner_radius?,
    tint?,
    grow=true,
    key="__image_bg_layer",
  )
  let fg = vstack(
    spacing?,
    padding?,
    align?,
    justify?,
    grow=true,
    key="__image_fg_layer",
    children,
  )
  zstack(
    align=Stretch,
    grow?,
    flex_grow?,
    flex_shrink?,
    width?,
    height?,
    min_width?,
    max_width?,
    min_height?,
    max_height?,
    surface?,
    corner_radius?,
    border?,
    key?,
    testid?,
    ref_?,
    tooltip?,
    [bg, fg],
  )
}
