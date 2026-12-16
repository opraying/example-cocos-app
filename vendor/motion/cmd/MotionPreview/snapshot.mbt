///|
/// Renders the whole preview window (stage and controls) at `state` into a
/// PNG. Nothing is shown: the views are drawn into a bitmap, the sampler
/// supplies the stage.
fn snapshot(example : Item, state : Saved, out : String) -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::prohibited(),
    ),
  )
  let ui = Ui::new(false, example)
  ui.content.set_wants_layer(true)
  if ui.content.layer() is Some(layer) {
    layer.set_background_color(
      Some(@AppKit.NSColor::window_background_color().cg_color()),
    )
  }
  ui.load(example, Some(state))
  let view = ui.content
  view.layout_subtree_if_needed()
  ui.window.display()
  let bounds = view.bounds()
  guard view.bitmap_image_rep_for_caching_display_in_rect(bounds) is Some(rep) else {
    println("snapshot: cannot create a bitmap")
    return 1
  }
  view.cache_display_in_rect(bounds, to_bitmap_image_rep=rep)
  let ok = match
    rep.representation_using_type(
      @AppKit.NSBitmapImageFileType::png(),
      properties=@Foundation.NSDictionary::new(),
    ) {
    Some(data) =>
      data.write_to_url_atomically(
        @Foundation.NSURL::file_url_with_path(out),
        true,
      )
    None => false
  }
  if ok {
    println("snapshot: \{out} (\{example.name} at t=\{state.time})")
    0
  } else {
    println("snapshot: could not write \{out}")
    1
  }
}
