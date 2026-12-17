///|
/// Headless in-memory Video plugin (`ui:custom:video`) for `MockNativeHost`
/// (`native+js`).

///|
priv struct MockVideoState {
  id : Int32
  mut src : String
  mut pending_src : String?
  mut state : @UiVideo.VideoPlaybackState
  mut playing : Bool
  mut autoplay : Bool
  mut muted : Bool
  mut loop_ : Bool
  mut volume : Double
  mut rate : Double
  mut fit : @UiVideo.VideoFit
  mut current_time : Double
  mut duration : Double
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut dirty : Bool
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
fn mock_video_emit_state(st : MockVideoState, emit_events : Bool) -> Unit {
  if emit_events {
    match st.emit {
      Some(emit) =>
        emit(Custom("state", [Str(@UiVideo.video_state_name(st.state))]))
      None => ()
    }
  }
}

///|
fn mock_video_apply_src(
  st : MockVideoState,
  raw : String,
  emit_events : Bool,
) -> Result[String, String] {
  match @UiVideo.validate_video_src(raw) {
    Err(msg) => {
      st.state = Error
      st.playing = false
      mock_video_emit_state(st, emit_events)
      Err(msg)
    }
    Ok(valid) => {
      st.src = valid
      st.current_time = 0.0
      st.duration = 60.0
      st.state = Ready
      if emit_events {
        match st.emit {
          Some(emit) => emit(Custom("ready", [Str(valid)]))
          None => ()
        }
      }
      mock_video_emit_state(st, emit_events)
      Ok(valid)
    }
  }
}

///|
fn mock_video_sync(st : MockVideoState, emit_events : Bool) -> Unit {
  st.dirty = false
  match st.pending_src {
    Some(s) => {
      st.pending_src = None
      if mock_video_apply_src(st, s, emit_events) is Ok(_) && st.autoplay {
        st.playing = true
        st.state = Playing
        mock_video_emit_state(st, emit_events)
      }
    }
    None => ()
  }
}

///|
/// Register the headless testing Video plugin (`ui:custom:video`) on
/// `session` backed by `host`.
pub fn register_video_view(
  host : MockNativeHost,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  let states : Map[Int32, MockVideoState] = Map([])
  session.define_view(
    @UiVideo.VIDEO_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let id = host.alloc_custom_node(@UiVideo.VIDEO_VIEW_NAME)
        states[id] = {
          id,
          src: "",
          pending_src: None,
          state: Idle,
          playing: false,
          autoplay: false,
          muted: false,
          loop_: false,
          volume: 1.0,
          rate: 1.0,
          fit: Contain,
          current_time: 0.0,
          duration: 0.0,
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
            st.state = if b { Playing } else { Paused }
            mock_video_emit_state(st, true)
          }
          CustomProp("muted", Bool(b)) => st.muted = b
          CustomProp("loop", Bool(b)) => st.loop_ = b
          CustomProp("volume", Num(v)) => st.volume = @UiVideo.clamp_volume(v)
          CustomProp("rate", Num(r)) | CustomProp("playback_rate", Num(r)) =>
            st.rate = @UiVideo.clamp_rate(r)
          CustomProp("fit", Str(s)) => st.fit = @UiVideo.parse_video_fit(s)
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
          }
          "autoplay" => st.autoplay = false
          "playing" => {
            st.playing = false
            if st.state == Playing {
              st.state = Paused
            }
          }
          "muted" => st.muted = false
          "loop" => st.loop_ = false
          "volume" => st.volume = 1.0
          "rate" | "playback_rate" => st.rate = 1.0
          "fit" => st.fit = Contain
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
            match mock_video_apply_src(st, s, true) {
              Ok(valid) => Ok(Str(valid))
              Err(msg) => Err(msg)
            }
          ("play", _) => {
            st.playing = true
            st.state = Playing
            mock_video_emit_state(st, true)
            Ok(Bool(true))
          }
          ("pause", _) => {
            st.playing = false
            if st.state == Playing {
              st.state = Paused
            }
            mock_video_emit_state(st, true)
            Ok(Bool(true))
          }
          ("seek", Num(sec)) => {
            let t = @UiVideo.sanitize_nonneg_time(sec)
            let clamped = if st.duration > 0.0 && t > st.duration {
              st.duration
            } else {
              t
            }
            st.current_time = clamped
            match st.emit {
              Some(emit) =>
                emit(Custom("time_update", [Num(clamped), Num(st.duration)]))
              None => ()
            }
            Ok(Num(clamped))
          }
          ("advance_time", Num(dt)) => {
            if st.playing && dt > 0.0 {
              let next = st.current_time + dt * st.rate
              if st.duration > 0.0 && next >= st.duration {
                if st.loop_ {
                  st.current_time = 0.0
                } else {
                  st.current_time = st.duration
                  st.playing = false
                  st.state = Ended
                  mock_video_emit_state(st, true)
                }
              } else {
                st.current_time = next
              }
              match st.emit {
                Some(emit) =>
                  emit(
                    Custom("time_update", [
                      Num(st.current_time),
                      Num(st.duration),
                    ]),
                  )
                None => ()
              }
            }
            Ok(Num(st.current_time))
          }
          ("set_volume", Num(v)) => {
            let cv = @UiVideo.clamp_volume(v)
            st.volume = cv
            Ok(Num(cv))
          }
          ("set_muted", Bool(b)) => {
            st.muted = b
            Ok(Bool(b))
          }
          ("set_rate", Num(r)) => {
            let cr = @UiVideo.clamp_rate(r)
            st.rate = cr
            Ok(Num(cr))
          }
          ("set_fit", Str(s)) => {
            let fit = @UiVideo.parse_video_fit(s)
            st.fit = fit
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
                  "testing-video",
                  st.id,
                  st.src,
                  st.state,
                  st.playing,
                  st.muted,
                  st.loop_,
                  st.volume,
                  st.rate,
                  st.current_time,
                  st.duration,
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
      destroy=fn(id) { states.remove(id) },
    ),
  )
  ignore(
    session.add_after_flush_hook(fn() {
      for _, st in states {
        if st.dirty {
          mock_video_sync(st, true)
        }
      }
    }),
  )
  session.register_op_namespace(@UiVideo.VIDEO_OP_PREFIX, fn(name, _t, _arg) {
    match name {
      "video:info" =>
        Ok(
          Str(@UiVideo.video_plugin_info_json("testing-video", states.length())),
        )
      _ => Err("unknown video op: \{name}")
    }
  })
  ignore(
    session.add_dispose_hook(fn() {
      for _, st in states {
        st.emit = None
      }
      states.clear()
    }),
  )
}
