///|
/// Browser DOM `<video>` Video plugin (`ui:custom:video`) for `HostDom`.

///|
extern "js" fn dom_video_init_el_js(el : @JsRuntime.Any) -> Unit =
  #|(el) => {
  #|  if (!el) return;
  #|  if (typeof el.setAttribute === "function") {
  #|    el.setAttribute("data-video-surface", "true");
  #|    el.setAttribute("playsinline", "true");
  #|  }
  #|  if (el.style) el.style.objectFit = "contain";
  #|}

///|
extern "js" fn dom_video_set_size_js(
  el : @JsRuntime.Any,
  w : Double,
  h : Double,
) -> Unit =
  #|(el, w, h) => {
  #|  if (!el || !el.style) return;
  #|  el.style.width = `${w}px`;
  #|  el.style.height = `${h}px`;
  #|}

///|
extern "js" fn dom_video_set_src_js(el : @JsRuntime.Any, src : String) -> Unit =
  #|(el, src) => {
  #|  if (!el) return;
  #|  el.src = src;
  #|  if (typeof el.setAttribute === "function") el.setAttribute("src", src);
  #|}

///|
extern "js" fn dom_video_sync_props_js(
  el : @JsRuntime.Any,
  controls : Bool,
  loop_ : Bool,
  muted : Bool,
  volume : Double,
  rate : Double,
  fit : String,
) -> Unit =
  #|(el, controls, loop_, muted, volume, rate, fit) => {
  #|  if (!el) return;
  #|  el.controls = Boolean(controls);
  #|  el.loop = Boolean(loop_);
  #|  el.muted = Boolean(muted);
  #|  el.volume = volume;
  #|  el.playbackRate = rate;
  #|  if (el.style) el.style.objectFit = fit;
  #|}

///|
extern "js" fn dom_video_play_js(el : @JsRuntime.Any) -> Unit =
  #|(el) => {
  #|  try {
  #|    if (el && typeof el.play === "function") {
  #|      const r = el.play();
  #|      if (r && typeof r.catch === "function") r.catch(() => {});
  #|    }
  #|  } catch {}
  #|}

///|
extern "js" fn dom_video_pause_js(el : @JsRuntime.Any) -> Unit =
  #|(el) => {
  #|  try {
  #|    if (el && typeof el.pause === "function") el.pause();
  #|  } catch {}
  #|}

///|
extern "js" fn dom_video_seek_js(el : @JsRuntime.Any, sec : Double) -> Unit =
  #|(el, sec) => {
  #|  try {
  #|    if (el) el.currentTime = sec;
  #|  } catch {}
  #|}

///|
priv struct DomVideoState {
  id : Int32
  el : @Dom.Element
  mut src : String
  mut pending_src : String?
  mut state : @UiVideo.VideoPlaybackState
  mut playing : Bool
  mut autoplay : Bool
  mut muted : Bool
  mut loop_ : Bool
  mut controls : Bool
  mut volume : Double
  mut rate : Double
  mut fit : @UiVideo.VideoFit
  mut current_time : Double
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut dirty : Bool
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
fn dom_video_emit_state(st : DomVideoState, emit_events : Bool) -> Unit {
  if emit_events {
    match st.emit {
      Some(emit) =>
        emit(Custom("state", [Str(@UiVideo.video_state_name(st.state))]))
      None => ()
    }
  }
}

///|
fn dom_video_apply_src(
  st : DomVideoState,
  raw : String,
  emit_events : Bool,
) -> Result[String, String] {
  match @UiVideo.validate_video_src(raw) {
    Err(msg) => {
      st.state = Error
      st.playing = false
      dom_video_emit_state(st, emit_events)
      Err(msg)
    }
    Ok(valid) => {
      dom_video_set_src_js(st.el.as_any(), valid)
      st.src = valid
      st.current_time = 0.0
      st.state = Ready
      if emit_events {
        match st.emit {
          Some(emit) => emit(Custom("ready", [Str(valid)]))
          None => ()
        }
      }
      dom_video_emit_state(st, emit_events)
      Ok(valid)
    }
  }
}

///|
fn dom_video_sync_dom_props(st : DomVideoState) -> Unit {
  dom_video_sync_props_js(
    st.el.as_any(),
    st.controls,
    st.loop_,
    st.muted,
    st.volume,
    st.rate,
    @UiVideo.video_fit_name(st.fit),
  )
}

///|
fn dom_video_sync(st : DomVideoState, emit_events : Bool) -> Unit {
  st.dirty = false
  let (w, h) = @UiVideo.video_effective_size(
    st.layout_w,
    st.layout_h,
    st.prop_w,
    st.prop_h,
  )
  if w > 0.0 && h > 0.0 {
    dom_video_set_size_js(st.el.as_any(), w, h)
  }
  dom_video_sync_dom_props(st)
  match st.pending_src {
    Some(s) => {
      st.pending_src = None
      if dom_video_apply_src(st, s, emit_events) is Ok(_) && st.autoplay {
        st.playing = true
        st.state = Playing
        dom_video_play_js(st.el.as_any())
        dom_video_emit_state(st, emit_events)
      }
    }
    None => ()
  }
}

///|
/// Register the HTML5 `<video>` Video plugin (`ui:custom:video`) on `session`
/// backed by `surface`.
pub fn register_video_view(
  surface : DomNativeSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  let states : Map[Int32, DomVideoState] = Map([])
  session.define_view(
    @UiVideo.VIDEO_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let el = create_el_or_abort(surface.doc, "video")
        let id = surface.register_view(el)
        dom_video_init_el_js(el.as_any())
        states[id] = {
          id,
          el,
          src: "",
          pending_src: None,
          state: Idle,
          playing: false,
          autoplay: false,
          muted: false,
          loop_: false,
          controls: false,
          volume: 1.0,
          rate: 1.0,
          fit: Contain,
          current_time: 0.0,
          prop_w: 0.0,
          prop_h: 0.0,
          layout_w: 0.0,
          layout_h: 0.0,
          dirty: false,
          emit: None,
        }
        id
      },
      attach=fn(id, emit) {
        match states.get(id) {
          Some(st) => st.emit = Some(emit)
          None => ()
        }
      },
      measure_leaf=fn(id, _aw, _ah) {
        match states.get(id) {
          Some(st) => (st.prop_w.max(0.0), st.prop_h.max(0.0))
          None => (0.0, 0.0)
        }
      },
      set_prop=fn(id, prop) {
        guard states.get(id) is Some(st) else { return }
        match prop {
          Width(n) | CustomProp("width", Num(n)) => {
            st.prop_w = n
            st.dirty = true
          }
          Height(n) | CustomProp("height", Num(n)) => {
            st.prop_h = n
            st.dirty = true
          }
          CustomProp("src", Str(s)) => {
            st.pending_src = Some(s)
            st.dirty = true
          }
          CustomProp("autoplay", Bool(b)) => st.autoplay = b
          CustomProp("playing", Bool(b)) => {
            st.playing = b
            if b {
              st.state = Playing
              dom_video_play_js(st.el.as_any())
            } else {
              if st.state == Playing {
                st.state = Paused
              }
              dom_video_pause_js(st.el.as_any())
            }
            dom_video_emit_state(st, true)
          }
          CustomProp("muted", Bool(b)) => {
            st.muted = b
            dom_video_sync_dom_props(st)
          }
          CustomProp("loop", Bool(b)) => {
            st.loop_ = b
            dom_video_sync_dom_props(st)
          }
          CustomProp("controls", Bool(b)) => {
            st.controls = b
            dom_video_sync_dom_props(st)
          }
          CustomProp("volume", Num(v)) => {
            st.volume = @UiVideo.clamp_volume(v)
            dom_video_sync_dom_props(st)
          }
          CustomProp("rate", Num(r)) | CustomProp("playback_rate", Num(r)) => {
            st.rate = @UiVideo.clamp_rate(r)
            dom_video_sync_dom_props(st)
          }
          CustomProp("fit", Str(s)) => {
            st.fit = @UiVideo.parse_video_fit(s)
            dom_video_sync_dom_props(st)
          }
          _ => ()
        }
      },
      unset_prop=fn(id, key) {
        guard states.get(id) is Some(st) else { return }
        match key {
          "width" => {
            st.prop_w = 0.0
            st.dirty = true
          }
          "height" => {
            st.prop_h = 0.0
            st.dirty = true
          }
          "src" => {
            st.pending_src = None
            st.src = ""
            st.playing = false
            st.state = Idle
            dom_video_pause_js(st.el.as_any())
            dom_video_set_src_js(st.el.as_any(), "")
          }
          "autoplay" => st.autoplay = false
          "playing" => {
            st.playing = false
            if st.state == Playing {
              st.state = Paused
            }
            dom_video_pause_js(st.el.as_any())
          }
          "muted" => {
            st.muted = false
            dom_video_sync_dom_props(st)
          }
          "loop" => {
            st.loop_ = false
            dom_video_sync_dom_props(st)
          }
          "controls" => {
            st.controls = false
            dom_video_sync_dom_props(st)
          }
          "volume" => {
            st.volume = 1.0
            dom_video_sync_dom_props(st)
          }
          "rate" | "playback_rate" => {
            st.rate = 1.0
            dom_video_sync_dom_props(st)
          }
          "fit" => {
            st.fit = Contain
            dom_video_sync_dom_props(st)
          }
          _ => ()
        }
      },
      set_frame=fn(id, _x, _y, w, h) {
        guard states.get(id) is Some(st) else { return }
        if st.layout_w != w || st.layout_h != h {
          st.layout_w = w
          st.layout_h = h
          st.dirty = true
        }
      },
      run_command=fn(id, name, arg) {
        guard states.get(id) is Some(st) else {
          return Err("video node not found: \{id}")
        }
        match (name, arg) {
          ("set_src", Str(s)) =>
            match dom_video_apply_src(st, s, true) {
              Ok(valid) => Ok(Str(valid))
              Err(msg) => Err(msg)
            }
          ("play", _) => {
            st.playing = true
            st.state = Playing
            dom_video_play_js(st.el.as_any())
            dom_video_emit_state(st, true)
            Ok(Bool(true))
          }
          ("pause", _) => {
            st.playing = false
            if st.state == Playing {
              st.state = Paused
            }
            dom_video_pause_js(st.el.as_any())
            dom_video_emit_state(st, true)
            Ok(Bool(true))
          }
          ("seek", Num(sec)) => {
            let t = @UiVideo.sanitize_nonneg_time(sec)
            st.current_time = t
            dom_video_seek_js(st.el.as_any(), t)
            match st.emit {
              Some(emit) => emit(Custom("time_update", [Num(t), Num(0.0)]))
              None => ()
            }
            Ok(Num(t))
          }
          ("set_volume", Num(v)) => {
            let cv = @UiVideo.clamp_volume(v)
            st.volume = cv
            dom_video_sync_dom_props(st)
            Ok(Num(cv))
          }
          ("set_muted", Bool(b)) => {
            st.muted = b
            dom_video_sync_dom_props(st)
            Ok(Bool(b))
          }
          ("set_rate", Num(r)) => {
            let cr = @UiVideo.clamp_rate(r)
            st.rate = cr
            dom_video_sync_dom_props(st)
            Ok(Num(cr))
          }
          ("set_fit", Str(s)) => {
            let fit = @UiVideo.parse_video_fit(s)
            st.fit = fit
            dom_video_sync_dom_props(st)
            Ok(Str(@UiVideo.video_fit_name(fit)))
          }
          ("info", _) => {
            let (w, h) = @UiVideo.video_effective_size(
              st.layout_w,
              st.layout_h,
              st.prop_w,
              st.prop_h,
            )
            Ok(
              Str(
                @UiVideo.video_info_json(
                  "dom-video",
                  st.id,
                  st.src,
                  st.state,
                  st.playing,
                  st.muted,
                  st.loop_,
                  st.volume,
                  st.rate,
                  st.current_time,
                  0.0,
                  st.fit,
                  w,
                  h,
                ),
              ),
            )
          }
          _ => Err("unknown video command: \{name}")
        }
      },
      destroy=fn(id) {
        match states.get(id) {
          Some(st) => {
            dom_video_pause_js(st.el.as_any())
            st.emit = None
            states.remove(id)
          }
          None => ()
        }
      },
    ),
  )
  ignore(
    session.add_after_flush_hook(fn() {
      for _, st in states {
        if st.dirty {
          dom_video_sync(st, true)
        }
      }
    }),
  )
  session.register_op_namespace(@UiVideo.VIDEO_OP_PREFIX, fn(name, _t, _arg) {
    match name {
      "video:info" =>
        Ok(Str(@UiVideo.video_plugin_info_json("dom-video", states.length())))
      _ => Err("unknown video op: \{name}")
    }
  })
  ignore(
    session.add_dispose_hook(fn() {
      for _, st in states {
        dom_video_pause_js(st.el.as_any())
        st.emit = None
      }
      states.clear()
    }),
  )
}
