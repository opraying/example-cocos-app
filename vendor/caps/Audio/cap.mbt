///|
/// Per-session `audio` capability host combining an `AudioGraphDriver` (W3C
/// WebAudio graph DSP + live streams) with PCM stream handles and mic
/// permission enforcement.
pub struct AudioCapHost {
  priv host : &AudioGraphDriver
  priv pcm_driver : &AudioPcmDriver?
  priv permission_driver : &@permissions.PermissionDriver?
  priv pcm_streams : Map[Int32, &AudioPcmStream]
  priv pcm_channels : Map[Int32, Int32]
  priv pcm_volumes : Map[Int32, Double]
  priv pcm_events : Array[String]
  priv mut next_pcm_id : Int32
  priv mut now_playing : (String, String)
}

///|
pub fn AudioCapHost::new(
  graph_driver~ : &AudioGraphDriver? = None,
  pcm_driver~ : &AudioPcmDriver? = None,
  permission_driver~ : &@permissions.PermissionDriver? = None,
) -> AudioCapHost {
  let host : &AudioGraphDriver = match graph_driver {
    Some(gd) => gd
    None => MemoryAudioGraphDriver::new()
  }
  {
    host,
    pcm_driver,
    permission_driver,
    pcm_streams: Map([]),
    pcm_channels: Map([]),
    pcm_volumes: Map([]),
    pcm_events: [],
    next_pcm_id: 1,
    now_playing: ("", ""),
  }
}

///|
pub fn AudioCapHost::host(self : AudioCapHost) -> &AudioGraphDriver {
  self.host
}

///|
pub fn AudioCapHost::now_playing(self : AudioCapHost) -> (String, String) {
  self.now_playing
}

///|
pub fn AudioCapHost::step_frame(self : AudioCapHost) -> Bool {
  ignore(self.host.pump_running_streams(32))
  self.host.has_running_live_contexts()
}

///|
pub fn AudioCapHost::has_pending(self : AudioCapHost) -> Bool {
  self.host.has_running_live_contexts()
}

///|
pub fn AudioCapHost::teardown(self : AudioCapHost) -> Unit {
  self.pcm_streams.each(fn(_k, s) { s.close() })
  self.pcm_streams.clear()
  self.pcm_channels.clear()
  self.pcm_volumes.clear()
  self.pcm_events.clear()
  self.now_playing = ("", "")
  self.host.close_all()
}

///|
fn AudioCapHost::open_input_stream(
  self : AudioCapHost,
  sample_rate : Double,
  channels : Int32,
) -> Result[Int32, String] {
  if self.permission_driver is Some(pd) {
    let mut st = pd.check_status(@permissions.Microphone)
    if st == @permissions.NotDetermined {
      st = pd.request_permission(@permissions.Microphone)
    }
    if st != @permissions.Granted {
      return Err("NotAllowedError: Microphone permission denied")
    }
  }
  Ok(self.host.open_input_stream(sample_rate, channels))
}

///|
fn AudioCapHost::create_stream(
  self : AudioCapHost,
  rate : Int32,
  ch : Int32,
) -> Int32 {
  if rate <= 0 || ch < 1 || ch > 2 || self.pcm_streams.length() >= 4 {
    return -1
  }
  let handle : &AudioPcmStream = match self.pcm_driver {
    Some(drv) =>
      match drv.open_stream(rate.to_double(), ch, 512) {
        Some(stream) => stream
        None =>
          NullAudioPcmStream::new(sample_rate=rate.to_double(), channels=ch)
      }
    None => NullAudioPcmStream::new(sample_rate=rate.to_double(), channels=ch)
  }
  let id = self.next_pcm_id
  self.next_pcm_id = id + 1
  self.pcm_streams.set(id, handle)
  self.pcm_channels.set(id, ch)
  self.pcm_volumes.set(id, 1.0)
  id
}

///|
fn AudioCapHost::destroy_stream(self : AudioCapHost, h : Int32) -> Unit {
  if self.pcm_streams.get(h) is Some(s) {
    s.close()
    self.pcm_streams.remove(h)
    self.pcm_channels.remove(h)
    self.pcm_volumes.remove(h)
  }
}

///|
fn AudioCapHost::write_pcm(
  self : AudioCapHost,
  h : Int32,
  raw : Bytes,
) -> Int32 {
  match (self.pcm_streams.get(h), self.pcm_channels.get(h)) {
    (Some(s), Some(ch)) if ch > 0 => {
      let sample_count = raw.length() / 2
      let frames = sample_count / ch
      let vol = self.pcm_volumes.get(h).unwrap_or(1.0)
      let total = frames * ch
      let f32_buf = FixedArray::make(total, Float::from_double(0.0))
      for i in 0..<total {
        let lo = raw[i * 2].to_int()
        let hi = raw[i * 2 + 1].to_int()
        let mut s16 = lo | (hi << 8)
        if s16 >= 32768 {
          s16 -= 65536
        }
        f32_buf[i] = Float::from_double(s16.to_double() / 32768.0 * vol)
      }
      s.push_f32_samples(f32_buf, frames)
    }
    _ => 0
  }
}

///|
fn AudioCapHost::play_stream(self : AudioCapHost, h : Int32) -> Unit {
  if self.pcm_streams.get(h) is Some(s) {
    s.start()
  }
}

///|
fn AudioCapHost::pause_stream(self : AudioCapHost, h : Int32) -> Unit {
  if self.pcm_streams.get(h) is Some(s) {
    s.suspend()
  }
}

///|
fn AudioCapHost::set_volume(self : AudioCapHost, h : Int32, v : Double) -> Unit {
  let clamped = if v < 0.0 { 0.0 } else if v > 1.0 { 1.0 } else { v }
  if self.pcm_streams.contains(h) {
    self.pcm_volumes.set(h, clamped)
  }
}

///|
fn AudioCapHost::end_stream(self : AudioCapHost, h : Int32) -> Unit {
  if self.pcm_streams.contains(h) {
    self.pcm_events.push("{\"t\":\"ended\",\"h\":\{h}}")
  }
}

///|
fn AudioCapHost::poll_pcm_event(self : AudioCapHost) -> String? {
  if self.pcm_events.length() > 0 {
    Some(self.pcm_events.remove(0))
  } else {
    None
  }
}

///|
fn AudioCapHost::set_now_playing(
  self : AudioCapHost,
  title : String,
  artist : String,
) -> Unit {
  self.now_playing = (title, artist)
}

///|
fn audio_num(args : Array[@HostValue.HostArg], idx : Int32) -> Double {
  @HostValue.arg_number(args, idx).unwrap_or(0.0)
}

///|
fn audio_bytes(args : Array[@HostValue.HostArg], idx : Int32) -> Bytes {
  @HostValue.arg_bytes(args, idx).unwrap_or(b"")
}

///|
fn audio_bool(args : Array[@HostValue.HostArg], idx : Int32) -> Bool {
  match args.get(idx) {
    Some(Bool(b)) => b
    Some(Number(n)) => n != 0.0
    _ => false
  }
}

///|
/// Capability contract of `audio` (63 ops: W3C WebAudio DSP contexts/nodes/buffers,
/// Float64 batch commands, microphone input with permission guard, and PCM streams).
pub fn audio_cap_table() -> @cap_table.CapTable[AudioCapHost] {
  @cap_table.CapTable::new(
    "audio",
    doc="Session-scoped WebAudio DSP graph engine, batch executor, and PCM output streams.",
    [
      @cap_table.OpSpec::new("lastError", ret=Str, fn(h, _args) {
        Ok(Str(h.host.last_error()))
      }),
      @cap_table.OpSpec::new("backendName", ret=Str, fn(h, _args) {
        Ok(Str(h.host.backend_name()))
      }),
      @cap_table.OpSpec::new("isNativeOutputSupported", ret=Bool, fn(h, _args) {
        Ok(Bool(h.host.is_native_output_supported()))
      }),
      @cap_table.OpSpec::new("codecBackendName", ret=Str, fn(h, _args) {
        Ok(Str(h.host.codec_backend_name()))
      }),
      @cap_table.OpSpec::new("isInputSupported", ret=Bool, fn(h, _args) {
        Ok(Bool(h.host.is_input_supported()))
      }),
      @cap_table.OpSpec::new("inputBackendName", ret=Str, fn(h, _args) {
        Ok(Str(h.host.input_backend_name()))
      }),
      @cap_table.OpSpec::new(
        "createContext",
        args=[
          ("sampleRate", Num),
          ("channels", Int),
          ("offlineFrames", Opt(Int)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.create_context(
                audio_num(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new("destroyContext", args=[("ctxId", Int)], ret=Int, fn(
        h,
        args,
      ) {
        Ok(Int(h.host.destroy_context(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new(
        "setTargetLatencySeconds",
        args=[("ctxId", Int), ("seconds", Num)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.set_target_latency_seconds(
                @cap_table.arg_int(args, 0),
                audio_num(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setState",
        args=[("ctxId", Int), ("state", Int)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.set_state(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new("getState", args=[("ctxId", Int)], ret=Int, fn(
        h,
        args,
      ) {
        Ok(Int(h.host.get_state(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new("getCurrentTime", args=[("ctxId", Int)], ret=Num, fn(
        h,
        args,
      ) {
        Ok(Number(h.host.get_current_time(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new("getBaseLatency", args=[("ctxId", Int)], ret=Num, fn(
        h,
        args,
      ) {
        Ok(Number(h.host.get_base_latency(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new(
        "getOutputLatency",
        args=[("ctxId", Int)],
        ret=Num,
        fn(h, args) {
          Ok(Number(h.host.get_output_latency(@cap_table.arg_int(args, 0))))
        },
      ),
      @cap_table.OpSpec::new("getSampleRate", args=[("ctxId", Int)], ret=Num, fn(
        h,
        args,
      ) {
        Ok(Number(h.host.get_sample_rate(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new("getChannels", args=[("ctxId", Int)], ret=Int, fn(
        h,
        args,
      ) {
        Ok(Int(h.host.get_channels(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new(
        "destinationNodeId",
        args=[("ctxId", Int)],
        ret=Int,
        fn(h, args) {
          Ok(Int(h.host.destination_node_id(@cap_table.arg_int(args, 0))))
        },
      ),
      @cap_table.OpSpec::new(
        "createNode",
        args=[
          ("ctxId", Int),
          ("kind", Int),
          ("param1", Opt(Num)),
          ("param2", Opt(Num)),
          ("str1", Opt(Str)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.create_node(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                audio_num(args, 2),
                audio_num(args, 3),
                @cap_table.arg_opt_str(args, 4).unwrap_or(""),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "createBuffer",
        args=[
          ("ctxId", Int),
          ("channels", Int),
          ("length", Int),
          ("sampleRate", Num),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.create_buffer(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
                audio_num(args, 3),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setBufferChannelF32",
        args=[("ctxId", Int), ("bufId", Int), ("channel", Int), ("data", Bytes)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.set_buffer_channel_f32_le(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
                audio_bytes(args, 3)[:],
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "getBufferChannelF32",
        args=[("ctxId", Int), ("bufId", Int), ("channel", Int)],
        ret=Bytes,
        fn(h, args) {
          Ok(
            Bytes(
              h.host.get_buffer_channel_f32_le(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "getBufferChannels",
        args=[("ctxId", Int), ("bufId", Int)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.get_buffer_channels(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "getBufferLength",
        args=[("ctxId", Int), ("bufId", Int)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.get_buffer_length(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "getBufferSampleRate",
        args=[("ctxId", Int), ("bufId", Int)],
        ret=Num,
        fn(h, args) {
          Ok(
            Number(
              h.host.get_buffer_sample_rate(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "bindSourceBuffer",
        args=[("ctxId", Int), ("srcId", Int), ("bufId", Int)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.bind_source_buffer(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "decodeWavToBuffer",
        args=[("ctxId", Int), ("wavBytes", Bytes)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.decode_wav_to_buffer(
                @cap_table.arg_int(args, 0),
                audio_bytes(args, 1)[:],
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "decodeAudioToBuffer",
        args=[("ctxId", Int), ("audioBytes", Bytes)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.decode_audio_to_buffer(
                @cap_table.arg_int(args, 0),
                audio_bytes(args, 1)[:],
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "openInputStream",
        args=[("sampleRate", Num), ("channels", Int)],
        ret=Int,
        fn(h, args) {
          match
            h.open_input_stream(audio_num(args, 0), @cap_table.arg_int(args, 1)) {
            Ok(id) => Ok(Int(id))
            Err(msg) => Err(@HostValue.HostError::denied(msg))
          }
        },
      ),
      @cap_table.OpSpec::new(
        "closeInputStream",
        args=[("inputId", Int)],
        ret=Int,
        fn(h, args) {
          Ok(Int(h.host.close_input_stream(@cap_table.arg_int(args, 0))))
        },
      ),
      @cap_table.OpSpec::new(
        "setInputStreamMuted",
        args=[("inputId", Int), ("muted", Bool)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.set_input_stream_muted(
                @cap_table.arg_int(args, 0),
                audio_bool(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "isInputStreamMuted",
        args=[("inputId", Int)],
        ret=Bool,
        fn(h, args) {
          Ok(Bool(h.host.is_input_stream_muted(@cap_table.arg_int(args, 0))))
        },
      ),
      @cap_table.OpSpec::new(
        "createMediaStreamSourceNode",
        args=[("ctxId", Int), ("inputId", Int)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.create_media_stream_source_node(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setWaveShaperCurve",
        args=[("ctxId", Int), ("nodeId", Int), ("curve", Opt(Bytes))],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.set_wave_shaper_curve(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                audio_bytes(args, 2)[:],
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "connectNode",
        args=[
          ("ctxId", Int),
          ("srcId", Int),
          ("dstId", Int),
          ("outputIdx", Opt(Int)),
          ("inputIdx", Opt(Int)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.connect_node(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
                @cap_table.arg_int(args, 3),
                @cap_table.arg_int(args, 4),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "connectParam",
        args=[
          ("ctxId", Int),
          ("srcId", Int),
          ("dstId", Int),
          ("paramName", Str),
          ("outputIdx", Opt(Int)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.connect_param(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
                @HostValue.arg_str(args, 3),
                @cap_table.arg_int(args, 4),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "disconnectNode",
        args=[
          ("ctxId", Int),
          ("srcId", Int),
          ("dstId", Int),
          ("outputIdx", Opt(Int)),
          ("inputIdx", Opt(Int)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.disconnect_node(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
                @cap_table.arg_int(args, 3),
                @cap_table.arg_int(args, 4),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "disconnectParam",
        args=[
          ("ctxId", Int),
          ("srcId", Int),
          ("dstId", Int),
          ("paramName", Str),
          ("outputIdx", Opt(Int)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.disconnect_param(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
                @HostValue.arg_str(args, 3),
                @cap_table.arg_int(args, 4),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setNodePropNum",
        args=[("ctxId", Int), ("nodeId", Int), ("prop", Str), ("value", Num)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.set_node_prop_num(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @HostValue.arg_str(args, 2),
                audio_num(args, 3),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "getNodePropNum",
        args=[("ctxId", Int), ("nodeId", Int), ("prop", Str)],
        ret=Num,
        fn(h, args) {
          Ok(
            Number(
              h.host.get_node_prop_num(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @HostValue.arg_str(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setNodePropStr",
        args=[("ctxId", Int), ("nodeId", Int), ("prop", Str), ("value", Str)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.set_node_prop_str(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @HostValue.arg_str(args, 2),
                @HostValue.arg_str(args, 3),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "getNodePropStr",
        args=[("ctxId", Int), ("nodeId", Int), ("prop", Str)],
        ret=Str,
        fn(h, args) {
          Ok(
            Str(
              h.host.get_node_prop_str(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @HostValue.arg_str(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setPeriodicWaveCoeffs",
        args=[
          ("ctxId", Int),
          ("nodeId", Int),
          ("real", Bytes),
          ("imag", Bytes),
          ("disableNormalization", Opt(Bool)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.set_periodic_wave_coeffs(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                audio_bytes(args, 2)[:],
                audio_bytes(args, 3)[:],
                audio_bool(args, 4),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "paramSchedule",
        args=[
          ("ctxId", Int),
          ("nodeId", Int),
          ("paramName", Str),
          ("op", Int),
          ("value", Num),
          ("timeSec", Num),
          ("tcOrDur", Num),
          ("curve", Opt(Bytes)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.param_schedule(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @HostValue.arg_str(args, 2),
                @cap_table.arg_int(args, 3),
                audio_num(args, 4),
                audio_num(args, 5),
                audio_num(args, 6),
                audio_bytes(args, 7)[:],
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "paramGetValue",
        args=[("ctxId", Int), ("nodeId", Int), ("paramName", Str)],
        ret=Num,
        fn(h, args) {
          Ok(
            Number(
              h.host.param_get_value(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @HostValue.arg_str(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "startNode",
        args=[
          ("ctxId", Int),
          ("nodeId", Int),
          ("whenSec", Opt(Num)),
          ("offsetSec", Opt(Num)),
          ("durationSec", Opt(Num)),
        ],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.start_node(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                audio_num(args, 2),
                audio_num(args, 3),
                audio_num(args, 4),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "stopNode",
        args=[("ctxId", Int), ("nodeId", Int), ("whenSec", Opt(Num))],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.host.stop_node(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                audio_num(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "analyserGetFloatTime",
        args=[("ctxId", Int), ("nodeId", Int), ("len", Int)],
        ret=Bytes,
        fn(h, args) {
          Ok(
            Bytes(
              h.host.analyser_get_float_time(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "analyserGetByteTime",
        args=[("ctxId", Int), ("nodeId", Int), ("len", Int)],
        ret=Bytes,
        fn(h, args) {
          Ok(
            Bytes(
              h.host.analyser_get_byte_time(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "analyserGetFloatFreq",
        args=[("ctxId", Int), ("nodeId", Int), ("len", Int)],
        ret=Bytes,
        fn(h, args) {
          Ok(
            Bytes(
              h.host.analyser_get_float_freq(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "analyserGetByteFreq",
        args=[("ctxId", Int), ("nodeId", Int), ("len", Int)],
        ret=Bytes,
        fn(h, args) {
          Ok(
            Bytes(
              h.host.analyser_get_byte_freq(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                @cap_table.arg_int(args, 2),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "biquadFrequencyResponse",
        args=[("ctxId", Int), ("nodeId", Int), ("freqHz", Bytes)],
        ret=Bytes,
        fn(h, args) {
          Ok(
            Bytes(
              h.host.biquad_frequency_response(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
                audio_bytes(args, 2)[:],
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "renderOfflineF32",
        args=[("ctxId", Int), ("frames", Int)],
        ret=Bytes,
        fn(h, args) {
          Ok(
            Bytes(
              h.host.render_offline_f32_le(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "pumpInterleavedF32",
        args=[("ctxId", Int), ("frames", Int)],
        ret=Bytes,
        fn(h, args) {
          Ok(
            Bytes(
              h.host.pump_interleaved_f32_le(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "createStream",
        args=[("sampleRate", Int), ("channels", Int)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.create_stream(
                @cap_table.arg_int(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "destroyStream",
        args=[("handle", Int)],
        ret=Void,
        fn(h, args) {
          h.destroy_stream(@cap_table.arg_int(args, 0))
          Ok(Void)
        },
      ),
      @cap_table.OpSpec::new(
        "writePcm",
        args=[("handle", Int), ("pcm16Le", Bytes)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(h.write_pcm(@cap_table.arg_int(args, 0), audio_bytes(args, 1))),
          )
        },
      ),
      @cap_table.OpSpec::new("play", args=[("handle", Int)], ret=Void, fn(
        h,
        args,
      ) {
        h.play_stream(@cap_table.arg_int(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new("pause", args=[("handle", Int)], ret=Void, fn(
        h,
        args,
      ) {
        h.pause_stream(@cap_table.arg_int(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new("stop", args=[("handle", Int)], ret=Void, fn(
        h,
        args,
      ) {
        h.pause_stream(@cap_table.arg_int(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new(
        "setVolume",
        args=[("handle", Int), ("volume", Num)],
        ret=Void,
        fn(h, args) {
          h.set_volume(@cap_table.arg_int(args, 0), audio_num(args, 1))
          Ok(Void)
        },
      ),
      @cap_table.OpSpec::new("endStream", args=[("handle", Int)], ret=Void, fn(
        h,
        args,
      ) {
        h.end_stream(@cap_table.arg_int(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new("poll", ret=Opt(Str), fn(h, _args) {
        match h.poll_pcm_event() {
          Some(ev) => Ok(Str(ev))
          None => Ok(Null)
        }
      }),
      @cap_table.OpSpec::new(
        "setNowPlaying",
        args=[("title", Str), ("artist", Opt(Str))],
        ret=Void,
        fn(h, args) {
          h.set_now_playing(
            @HostValue.arg_str(args, 0),
            @cap_table.arg_opt_str(args, 1).unwrap_or(""),
          )
          Ok(Void)
        },
      ),
      @cap_table.OpSpec::new(
        "commitBatch",
        args=[("stream", Bytes), ("stringsJson", Opt(Str))],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              execute_audio_command_batch(
                h.host,
                audio_bytes(args, 0),
                @cap_table.arg_opt_str(args, 1).unwrap_or(""),
              ),
            ),
          )
        },
      ),
    ],
  )
}

///|
/// Package the `audio` capability for `CapSession::mount` or Hermes `extension_of`.
pub fn audio_cap_mount(
  graph_driver_factory~ : (() -> &AudioGraphDriver)? = None,
  pcm_driver~ : &AudioPcmDriver? = None,
  permission_driver~ : &@permissions.PermissionDriver? = None,
) -> @cap_mount.CapMount[AudioCapHost] {
  @cap_mount.CapMount::new(
    audio_cap_table(),
    make_host=fn() {
      let graph_driver : &AudioGraphDriver? = match graph_driver_factory {
        Some(f) => Some(f())
        None => None
      }
      AudioCapHost::new(graph_driver~, pcm_driver~, permission_driver~)
    },
    step_frame=Some(fn(h) { h.step_frame() }),
    has_pending=fn(h) { h.has_pending() },
    on_reload=Destroy,
    destroy=fn(h) { h.teardown() },
  )
}
