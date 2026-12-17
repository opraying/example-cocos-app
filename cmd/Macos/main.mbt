///|
/// macOS runner for the Cocos MBT Playground (Fireworks on the WebGPU
/// backend). Thin wiring only, mirroring design-studio's `cmd/Macos`:
/// create the Metal surface host + GPU backend, build the game, run.
///
/// Flags:
/// - `--seconds <n>`   auto-quit after n seconds (smoke runs)
/// Env:
/// - `COCOS_APP_SECONDS` same, when the flag is absent

///|
fn parse_nonneg_int(text : String) -> Int32? {
  if text.length() == 0 {
    return None
  }
  let mut n = 0
  for c in text {
    let d = c.to_int() - '0'.to_int()
    if d < 0 || d > 9 {
      return None
    }
    n = n * 10 + d
  }
  Some(n)
}

///|
fn parse_seconds() -> Double {
  let mut seconds = match @env.get_env_var("COCOS_APP_SECONDS") {
    Some(s) => parse_nonneg_int(s).unwrap_or(0)
    None => 0
  }
  let args = @env.args()
  let mut i = 1
  while i < args.length() {
    if args[i] == "--seconds" && i + 1 < args.length() {
      i += 1
      seconds = parse_nonneg_int(args[i]).unwrap_or(seconds)
    } else if args[i] == "--smoke" {
      seconds = 8
    }
    i += 1
  }
  seconds.to_double()
}

///|
fn parse_demo() -> String {
  let args = @env.args()
  let mut i = 1
  while i < args.length() {
    if args[i] == "--demo" && i + 1 < args.length() {
      return args[i + 1]
    }
    i += 1
  }
  "fireworks"
}

///|
fn main {
  @imghost.install_imageio_decoder()
  @httphost.install_caps_http_fetcher()
  @vidhost.install_macos_video_provider()
  let seconds = parse_seconds()
  let demo = parse_demo()
  let host = @gpu_backend.AppleMetalHost::new(1920U, 1280U, scale=2.0)
  let gpu = @gpu_backend.CocosGpu::new(host)
  let gamepad = @caps_apple.AppleGamepadDriver::new()
  match demo {
    "widgets" => {
      let director = @game.build_widgets(gpu)
      @backend.run_game(
        gpu,
        director,
        design=@game.widgets_design,
        title="Cocos MBT Playground - Widgets (WebGPU)",
        clear=@math.Color::rgb8(16, 20, 40),
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
    "shaders" => {
      let director = @game.build_shader_gallery(gpu)
      @backend.run_game(
        gpu,
        director,
        design=@game.gallery_design,
        title="Cocos MBT Playground - Shader Gallery (TypeGPU)",
        clear=@math.Color::rgb8(14, 18, 34),
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
    "three" => {
      let director = @gamenative.build_three_demo(gpu)
      @backend.run_game(
        gpu,
        director,
        design=@game.three_design,
        title="Cocos MBT Playground - three.mbt (WebGPU)",
        clear=@math.Color::rgb8(10, 12, 24),
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
    "video" => {
      let director = @gamenative.build_video_demo(
        gpu,
        @vidhost.macos_video_driver(),
      )
      @backend.run_game(
        gpu,
        director,
        design=@game.three_design,
        title="Cocos MBT Playground - Video (caps AVFoundation)",
        clear=@math.Color::rgb8(10, 12, 24),
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
    "tile_world" => {
      let director = @gametile.build_tile_world(gpu)
      @backend.run_game(
        gpu,
        director,
        design=@gametile.tile_design,
        title="Cocos MBT Playground - Tile World (WebGPU)",
        clear=@math.Color::rgb8(40, 90, 170),
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
    "configurator" => {
      let audio = @acaps.Driver::new_macos()
      let director = @gamenative.build_configurator_demo(gpu, audio~)
      @backend.run_game(
        gpu,
        director,
        design=@game.three_design,
        title="Cocos MBT Playground - Aurora Lamp Configurator (three/WebGPU)",
        clear=@math.Color::rgb8(10, 12, 24),
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
    "defender" => {
      let audio = @acaps.Driver::new_macos()
      let director = @gamenative.build_defender(
        gpu,
        audio,
        video=Some(@vidhost.macos_video_driver()),
      )
      @backend.run_game(
        gpu,
        director,
        design=@gamenative.defender_design,
        title="Cocos MBT Playground - Orbit Defender (WebGPU)",
        clear=@math.Color::rgb8(10, 12, 24),
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
    "fireworks" => {
      let audio = @acaps.Driver::new_macos()
      let director = @game.build(gpu, audio).director()
      @backend.run_game(
        gpu,
        director,
        design=@game.design,
        title="Cocos MBT Playground - Fireworks (WebGPU)",
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
    _ => {
      let audio = @acaps.Driver::new_macos()
      let director = @game.build(gpu, audio).director()
      @backend.run_game(
        gpu,
        director,
        design=@game.design,
        title="Cocos MBT Playground - Fireworks (WebGPU)",
        seconds~,
        gamepad=(gamepad : &@caps_gamepad.GamepadDriver),
      )
    }
  }
}
