///|
/// iOS runner for the embedded UI-host playground.
/// `run_scene_app` (objc2 UIKit) owns the `UIApplicationMain` lifecycle
/// and scene window creation; `UiGameHostIos::boot` mounts the UI +
/// game canvas on connect.
/// Pass `--autostart` to jump straight to the game page (simulator
/// smoke testing without input injection).

///|
fn main {
  let autostart = @env.args().contains("--autostart")
  ignore(
    @UIKit.run_scene_app(args=@env.args(), on_connect=fn(win) {
      let playground = @uihost_ios.boot(win)
      if autostart {
        playground.show_game()
      }
    }) catch {
      _ => -1
    },
  )
}
