///|
/// Host-agnostic frame step shared by every host (standalone window,
/// embedded UI canvas, browser page): fit the camera to the viewport,
/// tick the director, wrap letterbox clipping, batch to a
/// `RenderPlan`, and hand it to the host's `submit` closure. The host
/// owns the clock, the surface, and pacing; this owns exactly one
/// frame of engine work.

///|
pub fn[E] prepare_with(
  viewport : @math.Size,
  director : @director.Director[E],
  design~ : @math.Size,
) -> Unit {
  director.set_design_size(Some(design))
  director.set_camera(
    @render.Camera2D(
      viewport,
      center=@math.Vec2(design.width / 2.0, design.height / 2.0),
    ),
  )
}

///|
fn[E] fit_camera(
  viewport : @math.Size,
  director : @director.Director[E],
  design : @math.Size,
) -> @math.ViewportFit {
  let f = director.resolution_policy().fit(design, viewport)
  director.set_camera(
    @render.Camera2D(
      viewport,
      center=director.camera().center,
      zoom=f.scale.x,
      zoom_y=f.scale.y,
    ),
  )
  f
}

///|
pub fn[E] frame_with(
  viewport : @math.Size,
  director : @director.Director[E],
  design~ : @math.Size,
  clear~ : @math.Color = @math.black,
  dt~ : Double,
  submit~ : (@render.RenderPlan) -> Unit,
) -> Unit {
  ignore(fit_camera(viewport, director, design))
  ignore(director.tick(dt))
  for err in director.take_errors() {
    println("cocos2d.mbt: script error: \{err}")
  }
  let f = fit_camera(viewport, director, design)
  let camera = director.camera()
  let cmds = match f.clip {
    Some(size) => {
      let area = @math.Rect(
        camera.center.x - size.width / 2.0,
        camera.center.y - size.height / 2.0,
        size.width,
        size.height,
      )
      let out : Array[@render.DrawCmd] = [
        PushClip(area),
        ..director.draw_commands(),
        PopClip,
      ]
      out
    }
    None => director.draw_commands()
  }
  submit(@render.batch(cmds, clear~, view=camera.view()))
}
