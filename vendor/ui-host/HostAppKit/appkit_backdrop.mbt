///|
/// CSS `backdrop-filter` without an `NSVisualEffectView` material.
///
/// A visual-effect view always composites its own material tint (the grey
/// "popover" / "contentBackground" look) on top of the blur, so a translucent
/// `bg-card` over an ambient canvas turned flat grey. Core Animation's
/// `CABackdropLayer` (the layer those views are built on) samples exactly what
/// is composited behind it in the window and runs it through `CAFilter`s: a
/// `gaussianBlur` for `blur(..)` and `colorSaturate` for `saturate(..)`,
/// with no tint. The node's own background still paints over it, which is the
/// CSS order (filtered backdrop, then the element's background).
///
/// Both classes are looked up at runtime; when either is missing this returns
/// `None` and the caller falls back to the visual-effect view.
fn make_backdrop_filter_view(
  frame : @CoreFoundation.CGRect,
  blur_px : Double,
  saturate : Double,
) -> @AppKit.NSView? {
  guard @Objc2Runtime.Class::lookup_str("CABackdropLayer") is Some(layer_cls) else {
    return None
  }
  guard @Objc2Runtime.Class::lookup_str("CAFilter") is Some(filter_cls) else {
    return None
  }
  guard @Objc2Runtime.class_new_plain(layer_cls) is Some(layer_obj) else {
    return None
  }
  let make_filter = fn(kind : String) -> @Foundation.NSObject? {
    @Objc2Runtime.msg_send_id_id_class(
      filter_cls,
      @Objc2Runtime.sel_register(b"filterWithType:"),
      @Foundation.NSString::of(kind).as_object(),
      Other,
    ).map(@Foundation.NSObject::from_object)
  }
  let num = fn(v : Double) -> @Foundation.NSObject? {
    Some(@Foundation.NSNumber::number_with_double(v).as_nsobject())
  }
  let filters : Array[@Foundation.NSObject] = []
  if blur_px > 0.0 {
    match make_filter("gaussianBlur") {
      Some(f) => {
        f.set_value_for_key(num(blur_px), "inputRadius")
        // Sample edge pixels instead of transparent black at the box edge, so
        // the blurred rim does not darken (CSS backdrop edge mode).
        f.set_value_for_key(
          Some(@Foundation.NSNumber::number_with_bool(true).as_nsobject()),
          "inputNormalizeEdges",
        )
        filters.push(f)
      }
      None => ()
    }
  }
  if saturate >= 0.0 && saturate != 1.0 {
    match make_filter("colorSaturate") {
      Some(f) => {
        f.set_value_for_key(num(saturate), "inputAmount")
        filters.push(f)
      }
      None => ()
    }
  }
  if filters.is_empty() {
    return None
  }
  let layer = @QuartzCore.CALayer::from_object(layer_obj)
  layer.set_filters(Some(@Foundation.NSArray::from_objects(filters)))
  layer.set_frame(
    @CoreFoundation.CGRect::new(0.0, 0.0, frame.size.width, frame.size.height),
  )
  let view = @AppKit.NSView::new_with_frame(frame)
  // Layer-hosting view: the backdrop layer is the view's own layer, sized to
  // its bounds by AppKit.
  view.set_layer(Some(layer))
  view.set_wants_layer(true)
  ignore(view.set_hit_test_passthrough(true))
  Some(view)
}

///|
/// The `blur` / `saturate` amounts of a `backdrop-filter`, `None` when it
/// has neither (nothing to sample through).
fn backdrop_filter_amounts(
  spec : @TailwindTokens.FilterSpec?,
) -> (Double, Double)? {
  guard spec is Some(f) else { return None }
  let blur = match f.blur_px {
    Some(b) if b > 0.0 => b
    _ => 0.0
  }
  let sat = f.saturate.unwrap_or(1.0)
  if blur <= 0.0 && sat == 1.0 {
    None
  } else {
    Some((blur, sat))
  }
}
