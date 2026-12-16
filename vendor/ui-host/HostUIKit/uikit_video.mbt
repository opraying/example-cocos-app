///|
/// UIKit `AVPlayer` + `AVPlayerLayer` Video plugin (`ui:custom:video`) for
/// iOS / visionOS.

///|
priv struct UIKitVideoState {
  id : Int32
  view : @UIKit.UIView
  player : @AVFoundation.AVPlayer
  player_layer : @AVFoundation.AVPlayerLayer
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
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut dirty : Bool
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
/// Handle to live `AVPlayer` / `AVPlayerLayer` instances managed by
/// `register_video_view`.
pub struct UIKitVideoRegistry {
  priv states : Map[Int32, UIKitVideoState]
}

///|
pub fn UIKitVideoRegistry::player_of(
  self : UIKitVideoRegistry,
  host_node_id : Int32,
) -> @AVFoundation.AVPlayer? {
  match self.states.get(host_node_id) {
    Some(st) => Some(st.player)
    None => None
  }
}

///|
pub fn UIKitVideoRegistry::player_layer_of(
  self : UIKitVideoRegistry,
  host_node_id : Int32,
) -> @AVFoundation.AVPlayerLayer? {
  match self.states.get(host_node_id) {
    Some(st) => Some(st.player_layer)
    None => None
  }
}

///|
pub fn UIKitVideoRegistry::node_count(self : UIKitVideoRegistry) -> Int32 {
  self.states.length()
}

///|
fn uikit_apply_video_gravity(
  layer : @AVFoundation.AVPlayerLayer,
  fit : @UiVideo.VideoFit,
) -> Unit {
  let g = match fit {
    Contain =>
      @AVFoundation.av_layer_video_gravity_resize_aspect().unwrap_or(
        "AVLayerVideoGravityResizeAspect",
      )
    Cover =>
      @AVFoundation.av_layer_video_gravity_resize_aspect_fill().unwrap_or(
        "AVLayerVideoGravityResizeAspectFill",
      )
    Fill =>
      @AVFoundation.av_layer_video_gravity_resize().unwrap_or(
        "AVLayerVideoGravityResize",
      )
  }
  layer.set_video_gravity(g)
}

///|
fn uikit_video_emit_state(st : UIKitVideoState, emit_events : Bool) -> Unit {
  if emit_events {
    match st.emit {
      Some(emit) =>
        emit(Custom("state", [Str(@UiVideo.video_state_name(st.state))]))
      None => ()
    }
  }
}

///|
fn uikit_video_apply_src(
  st : UIKitVideoState,
  raw : String,
  emit_events : Bool,
) -> Result[String, String] {
  match @UiVideo.validate_video_src(raw) {
    Err(msg) => {
      st.state = Error
      st.playing = false
      uikit_video_emit_state(st, emit_events)
      Err(msg)
    }
    Ok(valid) => {
      let url_str = if valid.has_prefix("/") {
        "file://\{valid}"
      } else {
        valid
      }
      match @Foundation.NSURL::url_with_string(url_str) {
        Some(nsurl) => {
          let item = @AVFoundation.AVPlayerItem::player_item_with_url(nsurl)
          st.player.replace_current_item_with_player_item(Some(item))
          st.src = valid
          st.current_time = 0.0
          st.state = Ready
          if emit_events {
            match st.emit {
              Some(emit) => emit(Custom("ready", [Str(valid)]))
              None => ()
            }
          }
          uikit_video_emit_state(st, emit_events)
          Ok(valid)
        }
        None => {
          st.state = Error
          Err("invalid NSURL for video: \{valid}")
        }
      }
    }
  }
}

///|
fn uikit_video_play_now(st : UIKitVideoState, emit_events : Bool) -> Unit {
  st.playing = true
  st.state = Playing
  if st.rate == 1.0 {
    st.player.play()
  } else {
    st.player.set_rate(st.rate)
  }
  uikit_video_emit_state(st, emit_events)
}

///|
fn uikit_video_pause_now(st : UIKitVideoState, emit_events : Bool) -> Unit {
  st.playing = false
  st.player.pause()
  if st.state == Playing {
    st.state = Paused
  }
  uikit_video_emit_state(st, emit_events)
}

///|
fn uikit_video_sync(st : UIKitVideoState, emit_events : Bool) -> Unit {
  st.dirty = false
  let (w, h) = @UiVideo.video_effective_size(
    st.layout_w,
    st.layout_h,
    st.prop_w,
    st.prop_h,
  )
  let layer = st.player_layer.as_calayer()
  let host = st.view.layer()
  @QuartzCore.CATransaction::without_actions(fn() {
    if layer.superlayer() != Some(host) {
      host.add_sublayer(layer)
    }
    layer.set_masks_to_bounds(true)
    if w > 0.0 && h > 0.0 {
      layer.set_frame_rect(0.0, 0.0, w, h)
    }
  })
  uikit_apply_video_gravity(st.player_layer, st.fit)
  st.player.set_muted(st.muted)
  st.player.set_volume(st.volume)
  match st.pending_src {
    Some(s) => {
      st.pending_src = None
      if uikit_video_apply_src(st, s, emit_events) is Ok(_) && st.autoplay {
        uikit_video_play_now(st, emit_events)
      }
    }
    None => ()
  }
}

///|
/// Register the UIKit `AVPlayer` + `AVPlayerLayer` Video plugin
/// (`ui:custom:video`) on `session` backed by `surface`.
pub fn register_video_view(
  surface : UIKitSurface,
  session : @UiHost.UiHostSession[Int32],
) -> UIKitVideoRegistry {
  let states : Map[Int32, UIKitVideoState] = Map([])
  let registry : UIKitVideoRegistry = { states, }

  session.define_view(
    @UiVideo.VIDEO_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let (id, view) = surface.create_custom_view(
          name=@UiVideo.VIDEO_VIEW_NAME,
        )
        let player = @AVFoundation.AVPlayer::new()
        let player_layer = @AVFoundation.AVPlayerLayer::player_layer_with_player(
          Some(player),
        )
        @QuartzCore.CATransaction::without_actions(fn() {
          view.layer().add_sublayer(player_layer.as_calayer())
        })
        uikit_apply_video_gravity(player_layer, Contain)
        states[id] = {
          id,
          view,
          player,
          player_layer,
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
          CustomProp("playing", Bool(b)) =>
            if b {
              uikit_video_play_now(st, true)
            } else {
              uikit_video_pause_now(st, true)
            }
          CustomProp("muted", Bool(b)) => {
            st.muted = b
            st.player.set_muted(b)
          }
          CustomProp("loop", Bool(b)) => st.loop_ = b
          CustomProp("volume", Num(v)) => {
            let cv = @UiVideo.clamp_volume(v)
            st.volume = cv
            st.player.set_volume(cv)
          }
          CustomProp("rate", Num(r)) | CustomProp("playback_rate", Num(r)) => {
            let cr = @UiVideo.clamp_rate(r)
            st.rate = cr
            if st.playing {
              st.player.set_rate(cr)
            }
          }
          CustomProp("fit", Str(s)) => {
            let fit = @UiVideo.parse_video_fit(s)
            st.fit = fit
            uikit_apply_video_gravity(st.player_layer, fit)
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
            st.player.pause()
            st.player.replace_current_item_with_player_item(None)
            st.playing = false
            st.state = Idle
          }
          "autoplay" => st.autoplay = false
          "playing" => uikit_video_pause_now(st, false)
          "muted" => {
            st.muted = false
            st.player.set_muted(false)
          }
          "loop" => st.loop_ = false
          "volume" => {
            st.volume = 1.0
            st.player.set_volume(1.0)
          }
          "rate" | "playback_rate" => {
            st.rate = 1.0
            if st.playing {
              st.player.set_rate(1.0)
            }
          }
          "fit" => {
            st.fit = Contain
            uikit_apply_video_gravity(st.player_layer, Contain)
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
            match uikit_video_apply_src(st, s, true) {
              Ok(valid) => Ok(Str(valid))
              Err(msg) => Err(msg)
            }
          ("play", _) => {
            uikit_video_play_now(st, true)
            Ok(Bool(true))
          }
          ("pause", _) => {
            uikit_video_pause_now(st, true)
            Ok(Bool(true))
          }
          ("seek", Num(sec)) => {
            let t = @UiVideo.sanitize_nonneg_time(sec)
            st.current_time = t
            st.player.seek_to_time(@CoreMedia.cm_time_make_with_seconds(t, 600))
            Ok(Num(t))
          }
          ("set_volume", Num(v)) => {
            let cv = @UiVideo.clamp_volume(v)
            st.volume = cv
            st.player.set_volume(cv)
            Ok(Num(cv))
          }
          ("set_muted", Bool(b)) => {
            st.muted = b
            st.player.set_muted(b)
            Ok(Bool(b))
          }
          ("set_rate", Num(r)) => {
            let cr = @UiVideo.clamp_rate(r)
            st.rate = cr
            if st.playing {
              st.player.set_rate(cr)
            }
            Ok(Num(cr))
          }
          ("set_fit", Str(s)) => {
            let fit = @UiVideo.parse_video_fit(s)
            st.fit = fit
            uikit_apply_video_gravity(st.player_layer, fit)
            Ok(Str(@UiVideo.video_fit_name(fit)))
          }
          ("info", _) => {
            let (w, h) = @UiVideo.video_effective_size(
              st.layout_w,
              st.layout_h,
              st.prop_w,
              st.prop_h,
            )
            let pt = @UiVideo.sanitize_nonneg_time(
              @CoreMedia.cm_time_get_seconds(st.player.current_time()),
            )
            let cur = if pt > 0.0 { pt } else { st.current_time }
            let dur = match st.player.current_item() {
              Some(item) =>
                @UiVideo.sanitize_nonneg_time(
                  @CoreMedia.cm_time_get_seconds(item.duration()),
                )
              None => 0.0
            }
            Ok(
              Str(
                @UiVideo.video_info_json(
                  "uikit-avfoundation",
                  st.id,
                  st.src,
                  st.state,
                  st.playing || st.player.rate() > 0.0,
                  st.muted,
                  st.loop_,
                  st.volume,
                  st.rate,
                  cur,
                  dur,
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
            st.player.pause()
            st.player.replace_current_item_with_player_item(None)
            st.player_layer.set_player(None)
            st.player_layer.as_calayer().remove_from_superlayer()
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
          uikit_video_sync(st, true)
        }
      }
    }),
  )
  session.register_op_namespace(@UiVideo.VIDEO_OP_PREFIX, fn(
    name,
    _target,
    _arg,
  ) {
    match name {
      "video:info" =>
        Ok(
          Str(
            @UiVideo.video_plugin_info_json(
              "uikit-avfoundation",
              states.length(),
            ),
          ),
        )
      _ => Err("unknown video op: \{name}")
    }
  })
  ignore(
    session.add_dispose_hook(fn() {
      for _, st in states {
        st.player.pause()
        st.player.replace_current_item_with_player_item(None)
        st.player_layer.set_player(None)
        st.player_layer.as_calayer().remove_from_superlayer()
        st.emit = None
      }
      states.clear()
    }),
  )
  registry
}
