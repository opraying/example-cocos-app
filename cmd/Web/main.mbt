///|
/// Web entrypoint: create the canvas, acquire the default WebGPU
/// device asynchronously, then build the game and run it.
/// Packaged with `mx pack -t web` (root `mx.toml` `[entry] web`).
/// `?demo=video` selects the caps `HTMLVideoElement` video demo
/// instead of the default fireworks game.

///|
fn main {
  let el = @browser_backend.create_canvas()
  @browser.WebGpuExecutor::request_default_async(
    exec => {
      @browser_backend.window_size((w, h, dpr) => {
        let gpu = @browser_backend.GpuBrowser::new(exec, el, w, h, scale=dpr)
        @browser_backend.install_web_video_provider()
        if @browser_backend.browser_wants_video_demo() {
          let director = @browser_backend.build_video_demo_browser(gpu)
          @browser_backend.run_game(
            gpu, director, design=@game.three_design,
          )
        } else {
          let audio = @browser_backend.BrowserAudioDriver::new()
          let director = @game.build(gpu, audio).director()
          @browser_backend.run_game(gpu, director, design=@game.design)
        }
      })
    },
    err => println("WebGPU unavailable: \{err}"),
  )
}
