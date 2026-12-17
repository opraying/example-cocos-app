///|
/// AppKit CoreGraphics 2D Canvas plugin (`ui:custom:canvas`) built on top of
/// `UiHostSession` extensibility (`define_view`, `HostPropValue::Bytes`,
/// `HostEvent::Custom`, `run_command`, `register_op_namespace`,
/// `add_after_flush_hook`, `add_dispose_hook`).

///|
pub using @HostAppleCg {
  replay_hdb1_on_cg_context,
  render_hdb1_to_rgba,
  render_hdb1_to_cg_image,
}

///|
priv struct AppKitCanvasState {
  view : @AppKit.NSView
  mut content_layer : @QuartzCore.CALayer?
  mut batch : Bytes?
  mut rgba : Bytes?
  mut rgba_w : Int32
  mut rgba_h : Int32
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut scale_override : Double
  mut dirty : Bool
  mut last_ops : Int32
  mut renders : Int32
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut resize_enabled : Bool
  /// `backend` prop (`"native"` | `"webgpu"`)
  mut backend : String
  /// `CAMetalLayer` sublayer used by an installed batch renderer
  mut metal_layer : @QuartzCore.CAMetalLayer?
  mut batch_live : Bool
  mut renderer_label : String
  mut last_ms : Double
  mut batch_error : String
  /// `damage` prop of the current batch
  mut damage : @UiCanvas.CanvasDamage?
  /// Frame on screen (from its `damage` prop), ping-pong IOSurfaces and pixel
  /// size: a later frame based on it repaints only its damage rect into back.
  mut shown_frame : Int64?
  mut surf_front : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]?
  mut surf_back : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]?
  mut surf_px : (Int32, Int32)
  mut has_contents : Bool
  mut layer_configured : Bool
  mut layer_w : Double
  mut layer_h : Double
  mut layer_scale : Double
}

///|
fn appkit_canvas_release_surfaces(st : AppKitCanvasState) -> Unit {
  match st.surf_front {
    Some(s) => s.release()
    None => ()
  }
  match st.surf_back {
    Some(s) => s.release()
    None => ()
  }
  st.surf_front = None
  st.surf_back = None
  st.surf_px = (0, 0)
  st.shown_frame = None
}

///|
fn appkit_canvas_release_batch(st : AppKitCanvasState, id : Int32) -> Unit {
  if st.batch_live {
    st.batch_live = false
    match @UiGpu.gpu_batch_renderer_for(@UiGpu.GPU_BACKEND_WEBGPU) {
      Some(r) => (r.release)(id)
      None => ()
    }
  }
  match st.metal_layer {
    Some(ml) =>
      @QuartzCore.CATransaction::without_actions(fn() {
        ml.as_calayer().set_hidden(true)
      })
    None => ()
  }
}

///|
/// Present `hdb1` through the installed batch renderer on a `CAMetalLayer`
/// sublayer; `None` when the backend is native or the renderer failed.
fn appkit_canvas_present_batch(
  st : AppKitCanvasState,
  id : Int32,
  hdb1 : Bytes,
  w : Double,
  h : Double,
  scale : Double,
) -> Int32? {
  guard @UiGpu.gpu_batch_renderer_for(st.backend) is Some(r) else {
    appkit_canvas_release_batch(st, id)
    return None
  }
  guard st.view.ensure_layer() is Some(host) else { return None }
  let ml = match st.metal_layer {
    Some(ml) => ml
    None => {
      let ml = @QuartzCore.CAMetalLayer::new()
      ml.set_framebuffer_only(true)
      ml.as_calayer().set_opaque(false)
      st.metal_layer = Some(ml)
      ml
    }
  }
  @QuartzCore.CATransaction::without_actions(fn() {
    let layer = ml.as_calayer()
    if layer.superlayer() != Some(host) {
      host.add_sublayer(layer)
    }
    layer.set_hidden(false)
    layer.set_frame_rect(0.0, 0.0, w.max(0.0), h.max(0.0))
    layer.set_contents_scale(scale)
  })
  appkit_canvas_clear_layer(st)
  st.batch_live = true
  let (pw, ph) = @UiGpu.gpu_pixel_size(w, h, scale)
  let cf = @Objc2Runtime.bridge_to_cf(ml)
  let raw = @Objc2Runtime.ptr_addr(cf.as_cftype().as_ptr()).reinterpret_as_uint64()
  match (r.present)(id, MetalLayer(raw), pw, ph, scale, hdb1) {
    Ok(frame) => {
      st.renderer_label = (r.label)()
      st.last_ms = frame.cpu_ms
      st.batch_error = ""
      Some(frame.ops)
    }
    Err(e) => {
      st.batch_error = e
      appkit_canvas_release_batch(st, id)
      None
    }
  }
}

///|
fn AppKitCanvasState::new(view : @AppKit.NSView) -> AppKitCanvasState {
  {
    view,
    content_layer: None,
    batch: None,
    rgba: None,
    rgba_w: 0,
    rgba_h: 0,
    prop_w: 0.0,
    prop_h: 0.0,
    layout_w: 0.0,
    layout_h: 0.0,
    scale_override: 0.0,
    dirty: false,
    last_ops: 0,
    renders: 0,
    emit: None,
    resize_enabled: false,
    backend: @UiGpu.default_gpu_backend(),
    metal_layer: None,
    batch_live: false,
    renderer_label: "CoreGraphics",
    last_ms: 0.0,
    batch_error: "",
    damage: None,
    shown_frame: None,
    surf_front: None,
    surf_back: None,
    surf_px: (0, 0),
    has_contents: false,
    layer_configured: false,
    layer_w: -1.0,
    layer_h: -1.0,
    layer_scale: -1.0,
  }
}

///|
fn appkit_canvas_backing_scale(st : AppKitCanvasState) -> Double {
  if st.scale_override > 0.0 {
    st.scale_override
  } else {
    match st.view.window() {
      Some(w) => w.backing_scale_factor().max(1.0)
      None => 1.0
    }
  }
}

///|
fn appkit_canvas_present_layer(
  st : AppKitCanvasState,
  w : Double,
  h : Double,
  scale : Double,
  set_contents : (@QuartzCore.CALayer) -> Unit,
) -> Unit {
  guard st.view.ensure_layer() is Some(host) else { return }
  let cl = match st.content_layer {
    Some(existing) => existing
    None => {
      let fresh = @QuartzCore.CALayer::layer()
      fresh.set_z_position(0.0)
      host.add_sublayer(fresh)
      st.content_layer = Some(fresh)
      fresh
    }
  }
  let lw = w.max(0.0)
  let lh = h.max(0.0)
  let need_setup = !st.layer_configured
  let need_frame = need_setup || st.layer_w != lw || st.layer_h != lh
  let need_scale = need_setup || st.layer_scale != scale
  @QuartzCore.CATransaction::without_actions(fn() {
    if cl.superlayer() != Some(host) {
      host.add_sublayer(cl)
    }
    if need_setup {
      cl.set_masks_to_bounds(true)
      cl.set_contents_gravity("resize")
    }
    if need_frame {
      cl.set_frame_rect(0.0, 0.0, lw, lh)
    }
    if need_scale {
      cl.set_contents_scale(scale)
    }
    set_contents(cl)
  })
  st.layer_configured = true
  st.layer_w = lw
  st.layer_h = lh
  st.layer_scale = scale
  st.has_contents = true
}

///|
fn appkit_canvas_present_cgimage(
  st : AppKitCanvasState,
  w : Double,
  h : Double,
  scale : Double,
  cg : @Objc2Runtime.CFRetained[@CoreGraphics.CGImage],
) -> Unit {
  appkit_canvas_present_layer(st, w, h, scale, fn(cl) {
    cg.with_raw(fn(raw) { cl.set_contents_cgimage(Some(raw)) })
  })
}

///|
fn appkit_canvas_present_iosurface(
  st : AppKitCanvasState,
  w : Double,
  h : Double,
  scale : Double,
  surf : @Objc2Runtime.CFRetained[@IOSurface.IOSurface],
) -> Unit {
  appkit_canvas_present_layer(st, w, h, scale, fn(cl) {
    surf.with_raw(fn(raw) { cl.set_contents_iosurface(Some(raw)) })
  })
}

///|
fn appkit_canvas_clear_layer(st : AppKitCanvasState) -> Unit {
  appkit_canvas_release_surfaces(st)
  if st.has_contents {
    match st.content_layer {
      Some(cl) =>
        @QuartzCore.CATransaction::without_actions(fn() {
          cl.set_contents(None)
        })
      None => ()
    }
    st.has_contents = false
  }
}

///|
fn appkit_canvas_paint(
  st : AppKitCanvasState,
  id : Int32,
  emit_event : Bool,
) -> Int32 {
  let (w, h) = @UiCanvas.canvas_effective_size(
    st.layout_w,
    st.layout_h,
    st.prop_w,
    st.prop_h,
  )
  if w <= 0.0 || h <= 0.0 {
    return 0
  }
  let scale = appkit_canvas_backing_scale(st)
  let pw = w.round().to_int().max(1)
  let ph = h.round().to_int().max(1)
  let mut ops = 0
  let t0 = appkit_now_ms()
  let via_batch = match st.batch {
    Some(hdb1) => appkit_canvas_present_batch(st, id, hdb1, w, h, scale)
    None => {
      appkit_canvas_release_batch(st, id)
      None
    }
  }
  match (st.batch, via_batch) {
    (Some(_), Some(executed)) => {
      appkit_canvas_release_surfaces(st)
      ops = executed
    }
    (Some(hdb1), None) =>
      if @UiCanvas.draw_batch_is_visually_empty(hdb1) {
        appkit_canvas_clear_layer(st)
        st.renderer_label = "CoreGraphics"
        ops = 0
      } else {
        let px = (
          (pw.to_double() * scale).round().to_int().max(1),
          (ph.to_double() * scale).round().to_int().max(1),
        )
        if st.surf_px != px {
          appkit_canvas_release_surfaces(st)
          st.surf_px = px
        }
        let repaint = match (st.damage, st.surf_front) {
          (Some(d), Some(_)) =>
            d.repaint_rect(st.shown_frame, scale, px.0, px.1)
          _ => None
        }
        let next_frame = match st.damage {
          Some(d) => Some(d.frame)
          None => None
        }
        let fallback_cgimage = fn() {
          appkit_canvas_release_surfaces(st)
          match render_hdb1_to_cg_image(pw, ph, hdb1, scale~) {
            Some((executed, cg)) => {
              st.renderer_label = "CoreGraphics"
              ops = executed
              appkit_canvas_present_cgimage(st, w, h, scale, cg)
              cg.release()
            }
            None => appkit_canvas_clear_layer(st)
          }
        }
        match st.surf_front {
          None =>
            match @CoreGraphics.cg_create_bgra8_srgb_iosurface(px.0, px.1) {
              Some(fresh) =>
                match
                  @HostAppleCg.render_hdb1_to_iosurface(
                    pw,
                    ph,
                    hdb1,
                    fresh,
                    scale~,
                  ) {
                  Some(executed) => {
                    st.renderer_label = "CoreGraphics"
                    ops = executed
                    st.surf_front = Some(fresh)
                    st.shown_frame = next_frame
                    appkit_canvas_present_iosurface(st, w, h, scale, fresh)
                  }
                  None => {
                    fresh.release()
                    appkit_canvas_clear_layer(st)
                  }
                }
              None => fallback_cgimage()
            }
          Some(front) => {
            let back_opt = match st.surf_back {
              Some(existing) => Some(existing)
              None =>
                match @CoreGraphics.cg_create_bgra8_srgb_iosurface(px.0, px.1) {
                  Some(allocated) => {
                    st.surf_back = Some(allocated)
                    Some(allocated)
                  }
                  None => None
                }
            }
            match back_opt {
              Some(back) => {
                let copy_from = if repaint is Some(_) {
                  Some(front)
                } else {
                  None
                }
                match
                  @HostAppleCg.render_hdb1_to_iosurface(
                    pw,
                    ph,
                    hdb1,
                    back,
                    scale~,
                    copy_from~,
                    repaint~,
                  ) {
                  Some(executed) => {
                    st.renderer_label = "CoreGraphics"
                    ops = executed
                    st.surf_front = Some(back)
                    st.surf_back = Some(front)
                    st.shown_frame = next_frame
                    appkit_canvas_present_iosurface(st, w, h, scale, back)
                  }
                  None => appkit_canvas_clear_layer(st)
                }
              }
              None => fallback_cgimage()
            }
          }
        }
      }
    (None, _) =>
      match st.rgba {
        Some(bytes) => {
          appkit_canvas_release_surfaces(st)
          let rw = if st.rgba_w > 0 { st.rgba_w } else { pw }
          let rh = if st.rgba_h > 0 { st.rgba_h } else { ph }
          match
            @CoreGraphics.CGImage::create_rgba8(
              rw,
              rh,
              bytes,
              premultiplied=true,
            ) {
            Some(cg) => {
              ops = 1
              appkit_canvas_present_cgimage(st, w, h, 1.0, cg)
              cg.release()
            }
            None => appkit_canvas_clear_layer(st)
          }
        }
        None => appkit_canvas_clear_layer(st)
      }
  }
  if via_batch is None {
    st.last_ms = appkit_now_ms() - t0
  }
  st.dirty = false
  st.last_ops = ops
  st.renders += 1
  if emit_event {
    match st.emit {
      Some(emit) =>
        emit(Custom("rendered", [Num(ops.to_double()), Num(w), Num(h)]))
      None => ()
    }
  }
  ops
}

///|
/// Register the built-in CoreGraphics 2D Canvas plugin (`ui:custom:canvas`) on
/// `session` backed by `surface`'s `NSView`/`CALayer` tree.
pub fn register_canvas_view(
  surface : AppKitSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  // Canvas 2D measureText and canvas text alignment measure with CoreText.
  @UiCanvas.install_text_measurer(Some(@HostAppleCg.coretext_text_advance))
  let states : Map[Int32, AppKitCanvasState] = Map([])
  session.define_view(
    @UiCanvas.CANVAS_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let (id, view) = surface.create_custom_view(
          name=@UiCanvas.CANVAS_VIEW_NAME,
        )
        view.set_wants_layer(true)
        states[id] = AppKitCanvasState::new(view)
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
          CustomProp("batch", Bytes(bs)) =>
            match (st.rgba, st.batch) {
              (None, Some(prev)) if physical_equal(prev, bs) => ()
              (None, Some(prev)) if st.backend == @UiGpu.GPU_BACKEND_NATIVE &&
                !st.batch_live &&
                @UiCanvas.draw_batch_is_visually_empty(prev) &&
                @UiCanvas.draw_batch_is_visually_empty(bs) =>
                st.batch = Some(bs)
              _ => {
                st.batch = Some(bs)
                st.rgba = None
                st.dirty = true
              }
            }
          CustomProp("rgba", Bytes(bs)) => {
            st.rgba = Some(bs)
            st.batch = None
            st.dirty = true
          }
          CustomProp("rgba_width", Num(n)) => {
            st.rgba_w = n.to_int()
            st.dirty = true
          }
          CustomProp("rgba_height", Num(n)) => {
            st.rgba_h = n.to_int()
            st.dirty = true
          }
          Width(n) | CustomProp("width", Num(n)) => {
            st.prop_w = n
            st.dirty = true
          }
          Height(n) | CustomProp("height", Num(n)) => {
            st.prop_h = n
            st.dirty = true
          }
          CustomProp("scale", Num(n)) => {
            st.scale_override = n
            st.dirty = true
          }
          CustomProp("backend", Str(s)) => {
            st.backend = @UiGpu.normalize_gpu_backend(s)
            st.dirty = true
          }
          CustomProp("clear", Bool(true)) => {
            st.batch = None
            st.rgba = None
            st.last_ops = 0
            st.dirty = true
          }
          CustomProp(key, Str(s)) if key == @UiCanvas.CANVAS_DAMAGE_PROP =>
            st.damage = @UiCanvas.canvas_damage_decode(s)
          CustomProp("resize_enabled", Bool(on)) => st.resize_enabled = on
          _ => ()
        }
      },
      unset_prop=fn(id, key) {
        guard states.get(id) is Some(st) else { return }
        match key {
          "batch" => {
            st.batch = None
            st.dirty = true
          }
          k if k == @UiCanvas.CANVAS_DAMAGE_PROP => st.damage = None
          "rgba" => {
            st.rgba = None
            st.dirty = true
          }
          "rgba_width" => {
            st.rgba_w = 0
            st.dirty = true
          }
          "rgba_height" => {
            st.rgba_h = 0
            st.dirty = true
          }
          "width" => {
            st.prop_w = 0.0
            st.dirty = true
          }
          "height" => {
            st.prop_h = 0.0
            st.dirty = true
          }
          "scale" => {
            st.scale_override = 0.0
            st.dirty = true
          }
          "backend" => {
            st.backend = @UiGpu.default_gpu_backend()
            st.dirty = true
          }
          "resize_enabled" => st.resize_enabled = false
          _ => ()
        }
      },
      set_frame=fn(id, _x, _y, w, h) {
        guard states.get(id) is Some(st) else { return }
        if st.layout_w != w || st.layout_h != h {
          st.layout_w = w
          st.layout_h = h
          st.dirty = true
          if st.resize_enabled && w > 0.0 && h > 0.0 {
            match st.emit {
              Some(emit) => emit(Custom("resize", [Num(w), Num(h)]))
              None => ()
            }
          }
        }
      },
      run_command=fn(id, name, arg) {
        guard states.get(id) is Some(st) else {
          return Err("canvas node not found: \{id}")
        }
        match (name, arg) {
          ("set_batch", Bytes(bs)) => {
            st.batch = Some(bs)
            st.rgba = None
            st.dirty = true
            let ops = appkit_canvas_paint(st, id, true)
            Ok(Num(ops.to_double()))
          }
          ("flush", _) => {
            let ops = if st.dirty {
              appkit_canvas_paint(st, id, true)
            } else {
              st.last_ops
            }
            Ok(Num(ops.to_double()))
          }
          ("clear", _) => {
            st.batch = None
            st.rgba = None
            st.last_ops = 0
            st.dirty = false
            appkit_canvas_release_batch(st, id)
            appkit_canvas_clear_layer(st)
            Ok(Bool(true))
          }
          ("readback_rgba", _) => {
            let (w, h) = @UiCanvas.canvas_effective_size(
              st.layout_w,
              st.layout_h,
              st.prop_w,
              st.prop_h,
            )
            let pw = w.round().to_int()
            let ph = h.round().to_int()
            if pw <= 0 || ph <= 0 {
              return Err("canvas has zero dimensions")
            }
            let scale = appkit_canvas_backing_scale(st)
            match st.batch {
              Some(hdb1) =>
                match render_hdb1_to_rgba(pw, ph, hdb1, scale~) {
                  Some((_, pix)) => Ok(Bytes(pix))
                  None => Err("failed to rasterize HDB1 batch")
                }
              None =>
                match st.rgba {
                  Some(bs) => Ok(Bytes(bs))
                  None => Err("canvas has no batch or rgba")
                }
            }
          }
          ("stats", _) => {
            let (w, h) = @UiCanvas.canvas_effective_size(
              st.layout_w,
              st.layout_h,
              st.prop_w,
              st.prop_h,
            )
            let scale = appkit_canvas_backing_scale(st)
            Ok(
              Str(
                appkit_canvas_stats_with_renderer(
                  @UiCanvas.canvas_stats_json(
                    "appkit-cg",
                    w,
                    h,
                    scale,
                    st.last_ops,
                    st.renders,
                  ),
                  st,
                ),
              ),
            )
          }
          _ => Err("unknown canvas command: \{name}")
        }
      },
      destroy=fn(id) {
        match states.get(id) {
          Some(st) => {
            appkit_canvas_release_batch(st, id)
            match st.metal_layer {
              Some(ml) => ml.as_calayer().remove_from_superlayer()
              None => ()
            }
            appkit_canvas_clear_layer(st)
            match st.content_layer {
              Some(cl) => {
                cl.remove_from_superlayer()
                st.content_layer = None
                st.layer_configured = false
                st.has_contents = false
              }
              None => ()
            }
            states.remove(id)
          }
          None => ()
        }
      },
    ),
  )
  ignore(
    session.add_after_flush_hook(fn() {
      for id, st in states {
        if st.dirty {
          ignore(appkit_canvas_paint(st, id, true))
        }
      }
    }),
  )
  session.register_op_namespace(@UiCanvas.CANVAS_OP_PREFIX, fn(
    name,
    _target,
    _arg,
  ) {
    match name {
      "canvas:info" =>
        Ok(Str(@UiCanvas.canvas_info_json("appkit-cg", states.length())))
      _ => Err("unknown canvas op: \{name}")
    }
  })
  ignore(
    session.add_dispose_hook(fn() {
      for id, st in states {
        appkit_canvas_release_batch(st, id)
        appkit_canvas_clear_layer(st)
        st.emit = None
      }
      states.clear()
    }),
  )
}

///|
/// Append the active renderer (`"CoreGraphics"` / `"WebGPU (Metal)"`),
/// backend and last frame time to a canvas `stats` JSON object.
fn appkit_canvas_stats_with_renderer(
  json : String,
  st : AppKitCanvasState,
) -> String {
  guard json.has_suffix("}") else { return json }
  let body = json.exact_view(start=0, end=json.length() - 1).to_owned()
  let err = @UiGpu.gpu_renderer_json_field(st.batch_error).replace(
    old="\"renderer\"",
    new="\"error\"",
  )
  "\{body},\{@UiGpu.gpu_renderer_json_field(st.renderer_label)},\"gpu_backend\":\"\{st.backend}\",\"last_ms\":\{st.last_ms},\{err}}"
}
