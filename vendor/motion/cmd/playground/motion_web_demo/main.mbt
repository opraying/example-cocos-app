///|
/// Browser entry point for `MotionWebDemo` (`?app=showcase` default or `?app=notebook`).
/// Attaches `@UiMotionDom.DomMotion` and exposes read-only QA telemetry on `window.__motionWebQa`.

///|
fn read_query_app() -> String {
  let g = @JsRuntime.global_this()
  let loc = g.get_prop("location")
  if !@JsRuntime.is_object(loc) {
    return "showcase"
  }
  let search_any = loc.get_prop("search")
  if @JsRuntime.js_typeof(search_any) != "string" {
    return "showcase"
  }
  let search : String = @JsRuntime.from_any(search_any)
  if search.contains("app=notebook") {
    "notebook"
  } else {
    "showcase"
  }
}

///|
fn[Model, Msg] attach_qa_probe(
  app_name : String,
  root : @UiNativeReconciler.MountedNativeRoot[Int32, Model, Msg],
  dm_ref : Ref[@UiMotionDom.DomMotion?],
) -> Unit {
  let probe = @JsRuntime.new_object()
  probe.set_prop("app", @JsRuntime.any(app_name))
  probe.set_prop("ready", @JsRuntime.any(true))
  probe.set_prop(
    "hasActiveMainThreadAnimations",
    @JsRuntime.from_fn0(fn() -> Bool { root.has_active_animations() }),
  )
  probe.set_prop(
    "stats",
    @JsRuntime.from_fn0(fn() -> @JsRuntime.Any {
      let obj = @JsRuntime.new_object()
      match dm_ref.val {
        Some(dm) => {
          let st = dm.stats()
          obj.set_prop("frame", @JsRuntime.any(st.frame_anims))
          obj.set_prop("visual", @JsRuntime.any(st.visual_anims))
          obj.set_prop("enter", @JsRuntime.any(st.enter_anims))
          obj.set_prop("retire", @JsRuntime.any(st.retire_anims))
        }
        None => {
          obj.set_prop("frame", @JsRuntime.any(0))
          obj.set_prop("visual", @JsRuntime.any(0))
          obj.set_prop("enter", @JsRuntime.any(0))
          obj.set_prop("retire", @JsRuntime.any(0))
        }
      }
      obj
    }),
  )
  probe.set_prop(
    "setPlaybackRate",
    @JsRuntime.from_fn1(fn(rate : Double) -> Unit {
      match dm_ref.val {
        Some(dm) => dm.set_playback_rate(rate)
        None => ()
      }
    }),
  )
  @JsRuntime.global_this().set_prop("__motionWebQa", probe)
}

///|
fn main {
  let doc_any = @JsRuntime.global_this().get_prop("document")
  if !@JsRuntime.is_object(doc_any) {
    return
  }
  let doc : @Dom.Document = @JsRuntime.from_any(doc_any)
  let container_opt = doc.get_element_by_id("app") catch { _ => None }
  let container = match container_opt {
    Some(el) => el
    None => {
      let body_any = doc.as_any().get_prop("body")
      if @JsRuntime.is_object(body_any) {
        let body : @Dom.Element = @JsRuntime.from_any(body_any)
        body
      } else {
        return
      }
    }
  }
  let dm_ref : Ref[@UiMotionDom.DomMotion?] = { val: None, }
  let app_mode = read_query_app()
  if app_mode == "notebook" {
    let (_surface, root) = @UiNativeDom.mount(
      doc,
      container,
      @app.notebook_app(),
      (),
      setup=fn(s) { dm_ref.val = Some(@UiMotionDom.DomMotion::attach(s)) },
    )
    attach_qa_probe("notebook", root, dm_ref)
  } else {
    let mh_ref : Ref[@UiMotionDom.MotionHost?] = { val: None, }
    let stats_fn = fn() -> @UiMotionDom.DomMotionStats {
      match dm_ref.val {
        Some(dm) => dm.stats()
        None =>
          { frame_anims: 0, visual_anims: 0, enter_anims: 0, retire_anims: 0, }
      }
    }
    let on_slow_mo = fn(slow : Bool) {
      let rate = if slow { 0.35 } else { 1.0 }
      match dm_ref.val {
        Some(dm) => dm.set_playback_rate(rate)
        None => ()
      }
      match mh_ref.val {
        Some(mh) => mh.set_playback_rate(rate)
        None => ()
      }
    }
    let on_wake = fn() {
      match mh_ref.val {
        Some(mh) => mh.wake()
        None => ()
      }
    }
    let (_surface, root) = @UiNativeDom.mount(
      doc,
      container,
      web_showcase_app(stats_fn, on_slow_mo, on_wake~),
      (),
      setup=fn(s) {
        dm_ref.val = Some(@UiMotionDom.DomMotion::attach(s))
        let mh = @UiMotionDom.MotionHost::attach(s)
        mh.start()
        mh_ref.val = Some(mh)
      },
    )
    attach_qa_probe("showcase", root, dm_ref)
  }
}
