///|
/// UIKit CoreGraphics 2D Canvas plugin (`ui:custom:canvas`) sharing
/// `@HostAppleCg` with AppKit.

///|
pub using @HostAppleCg {
  replay_hdb1_on_cg_context,
  render_hdb1_to_rgba,
  render_hdb1_to_cg_image,
}

///|
priv struct UIKitCanvasState {
  view : @UIKit.UIView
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
  mut damage : @UiCanvas.CanvasDamage?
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
fn uikit_canvas_scale(surface : UIKitSurface, st : UIKitCanvasState) -> Double {
  if st.scale_override > 0.0 {
    st.scale_override
  } else {
    surface.display_scale()
  }
}

///|
fn uikit_canvas_release_surfaces(st : UIKitCanvasState) -> Unit {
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
fn uikit_canvas_present_layer(
  st : UIKitCanvasState,
  w : Double,
  h : Double,
  scale : Double,
  set_contents : (@QuartzCore.CALayer) -> Unit,
) -> Unit {
  let host = st.view.layer()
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
fn uikit_canvas_present_cgimage(
  st : UIKitCanvasState,
  w : Double,
  h : Double,
  scale : Double,
  cg : @Objc2Runtime.CFRetained[@CoreGraphics.CGImage],
) -> Unit {
  uikit_canvas_present_layer(st, w, h, scale, fn(cl) {
    cg.with_raw(fn(raw) { cl.set_contents_cgimage(Some(raw)) })
  })
}

///|
fn uikit_canvas_present_iosurface(
  st : UIKitCanvasState,
  w : Double,
  h : Double,
  scale : Double,
  surf : @Objc2Runtime.CFRetained[@IOSurface.IOSurface],
) -> Unit {
  uikit_canvas_present_layer(st, w, h, scale, fn(cl) {
    surf.with_raw(fn(raw) { cl.set_contents_iosurface(Some(raw)) })
  })
}

///|
fn uikit_canvas_clear_layer(st : UIKitCanvasState) -> Unit {
  uikit_canvas_release_surfaces(st)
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
fn uikit_canvas_paint(
  surface : UIKitSurface,
  st : UIKitCanvasState,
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
  let scale = uikit_canvas_scale(surface, st)
  let pw = w.round().to_int().max(1)
  let ph = h.round().to_int().max(1)
  let mut ops = 0
  match st.batch {
    Some(hdb1) =>
      if @UiCanvas.draw_batch_is_visually_empty(hdb1) {
        uikit_canvas_clear_layer(st)
        ops = 0
      } else {
        let px = (
          (pw.to_double() * scale).round().to_int().max(1),
          (ph.to_double() * scale).round().to_int().max(1),
        )
        if st.surf_px != px {
          uikit_canvas_release_surfaces(st)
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
          uikit_canvas_release_surfaces(st)
          match render_hdb1_to_cg_image(pw, ph, hdb1, scale~) {
            Some((executed, cg)) => {
              ops = executed
              uikit_canvas_present_cgimage(st, w, h, scale, cg)
              cg.release()
            }
            None => uikit_canvas_clear_layer(st)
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
                    ops = executed
                    st.surf_front = Some(fresh)
                    st.shown_frame = next_frame
                    uikit_canvas_present_iosurface(st, w, h, scale, fresh)
                  }
                  None => {
                    fresh.release()
                    uikit_canvas_clear_layer(st)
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
                    ops = executed
                    st.surf_front = Some(back)
                    st.surf_back = Some(front)
                    st.shown_frame = next_frame
                    uikit_canvas_present_iosurface(st, w, h, scale, back)
                  }
                  None => uikit_canvas_clear_layer(st)
                }
              }
              None => fallback_cgimage()
            }
          }
        }
      }
    None =>
      match st.rgba {
        Some(bytes) => {
          uikit_canvas_release_surfaces(st)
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
              uikit_canvas_present_cgimage(st, w, h, 1.0, cg)
              cg.release()
            }
            None => uikit_canvas_clear_layer(st)
          }
        }
        None => uikit_canvas_clear_layer(st)
      }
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
/// `session` backed by `surface`.
pub fn register_canvas_view(
  surface : UIKitSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  // Canvas 2D measureText and canvas text alignment measure with CoreText.
  @UiCanvas.install_text_measurer(Some(@HostAppleCg.coretext_text_advance))
  let states : Map[Int32, UIKitCanvasState] = Map([])
  session.define_view(
    @UiCanvas.CANVAS_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let (id, view) = surface.create_custom_view(
          name=@UiCanvas.CANVAS_VIEW_NAME,
        )
        states[id] = {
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
              (None, Some(prev)) if @UiCanvas.draw_batch_is_visually_empty(prev) &&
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
            let ops = uikit_canvas_paint(surface, st, true)
            Ok(Num(ops.to_double()))
          }
          ("flush", _) => {
            let ops = if st.dirty {
              uikit_canvas_paint(surface, st, true)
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
            uikit_canvas_clear_layer(st)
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
            let scale = uikit_canvas_scale(surface, st)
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
            let scale = uikit_canvas_scale(surface, st)
            Ok(
              Str(
                @UiCanvas.canvas_stats_json(
                  "uikit-cg",
                  w,
                  h,
                  scale,
                  st.last_ops,
                  st.renders,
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
            uikit_canvas_clear_layer(st)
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
      for _, st in states {
        if st.dirty {
          ignore(uikit_canvas_paint(surface, st, true))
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
        Ok(Str(@UiCanvas.canvas_info_json("uikit-cg", states.length())))
      _ => Err("unknown canvas op: \{name}")
    }
  })
  ignore(
    session.add_dispose_hook(fn() {
      for _, st in states {
        uikit_canvas_clear_layer(st)
        st.emit = None
      }
      states.clear()
    }),
  )
}
