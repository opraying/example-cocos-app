///|
fn solid(rep : @AppKit.NSBitmapImageRep) -> Unit raise {
  guard @AppKit.NSGraphicsContext::graphics_context_with_bitmap_image_rep(rep)
    is Some(ctx) else {
    return
  }
  @AppKit.NSGraphicsContext::save_graphics_state_cls()
  @AppKit.NSGraphicsContext::set_current_context(Some(ctx))
  @AppKit.NSColor::color_with_srgb_red(0.2, green=0.4, blue=0.9, alpha=1.0).set_fill()
  @AppKit.NSBezierPath::fill_rect(
    @CoreFoundation.CGRect::new(0.0, 0.0, 100.0, 50.0),
  )
  @AppKit.NSGraphicsContext::restore_graphics_state_cls()
}

///|
test "from_renderer records frames at the option scale" {
  let cam = @FilmAppKit.Camera::from_renderer(
    size=(100.0, 50.0),
    solid,
    title="solid",
    options={ ..@FilmAppKit.Options::default(), scale: 2.0, },
  )
  cam.point_xy(10.0, 10.0, click=true)
  cam.snap("first", hold=0.5, fade=0.0)
  cam.tick()
  cam.tick()
  let reel = cam.reel()
  inspect(reel.frames.length(), content="3")
  inspect(@Film.png_size(reel.frames[0].png), content="Some((200, 100))")
  inspect(@Film.png_size(reel.frames[2].png), content="Some((200, 100))")
}

///|
test "from_renderer has no view tree" {
  let cam = @FilmAppKit.Camera::from_renderer(
    size=(10.0, 10.0),
    _ => (),
    title="empty",
  )
  let raised = try cam.point_at("x") catch {
    @FilmAppKit.NoView(id) => id
    _ => "other"
  } noraise {
    _ => "none"
  }
  inspect(raised, content="x")
}
