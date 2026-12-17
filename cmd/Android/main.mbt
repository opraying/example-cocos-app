///|
/// Android runner for the embedded UI-host playground. Built as a
/// `foreign_library` loaded by `mbt.runtime.MbtActivity` (see
/// AndroidManifest.xml), whose `onCreate` runs this package's `init`.
fn init {
  let active_surface : Ref[@HostAndroid.AndroidSurface?] = { val: None, }
  let active_playground : Ref[@uicore.UiPlayground?] = { val: None, }
  @AndroidApp.run_app(
    on_create=fn(activity) {
      let (surface, playground) = @uihost_android.boot(activity)
      active_surface.val = Some(surface)
      active_playground.val = Some(playground)
    },
    on_resume=fn(_activity) {
      match active_surface.val {
        Some(surface) => surface.on_resume()
        None => ()
      }
    },
    on_pause=fn(_activity) {
      match active_surface.val {
        Some(surface) => surface.on_pause()
        None => ()
      }
    },
    on_stop=fn(_activity) {
      match active_surface.val {
        Some(surface) => surface.on_stop()
        None => ()
      }
    },
    on_destroy=fn(_activity) {
      match active_playground.val {
        Some(playground) => playground.stop_display()
        None => ()
      }
      match active_surface.val {
        Some(surface) => surface.close()
        None => ()
      }
      active_playground.val = None
      active_surface.val = None
    },
  )
}
