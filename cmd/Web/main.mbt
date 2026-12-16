///|
/// Web entrypoint: create the canvas, acquire the default WebGPU
/// device asynchronously, then build the game and run it.
/// Packaged with `mx pack -t web` (root `mx.toml` `[entry] web`).

///|
fn main {
  let el = @browser_backend.create_canvas()
  @browser.WebGpuExecutor::request_default_async(
    exec => {
      @browser_backend.window_size((w, h, dpr) => {
        let gpu = @browser_backend.GpuBrowser::new(exec, el, w, h, scale=dpr)
        let audio = @browser_backend.BrowserAudioDriver::new()
        let director = @game.build(gpu, audio).director()
        @browser_backend.run_game(gpu, director, design=@game.design)
      })
    },
    err => println("WebGPU unavailable: \{err}"),
  )
}
