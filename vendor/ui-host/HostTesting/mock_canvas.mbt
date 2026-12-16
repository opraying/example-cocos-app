///|
/// Headless in-memory 2D Canvas plugin (`ui:custom:canvas`) for `MockNativeHost`
/// (`native+js`), implementing the identical UIHost Canvas extensibility protocol.

///|
priv struct MockCanvasState {
  mut batch : Bytes?
  mut rgba : Bytes?
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut scale_override : Double
  mut dirty : Bool
  mut last_ops : Int32
  mut renders : Int32
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
fn MockCanvasState::new() -> MockCanvasState {
  {
    batch: None,
    rgba: None,
    prop_w: 0.0,
    prop_h: 0.0,
    layout_w: 0.0,
    layout_h: 0.0,
    scale_override: 0.0,
    dirty: false,
    last_ops: 0,
    renders: 0,
    emit: None,
  }
}

///|
fn mock_canvas_byte(v : Double) -> Byte {
  let cl = if v <= 0.0 {
    0
  } else if v >= 1.0 {
    255
  } else {
    (v * 255.0).round().to_int()
  }
  cl.to_byte()
}

///|
fn mock_canvas_rasterize(
  pw : Int32,
  ph : Int32,
  cmds : Array[@UiCanvas.DrawBatchCmd],
) -> Bytes {
  let len = pw * ph * 4
  let buf : Array[Byte] = Array::make(len, b'\x00')
  for cmd in @UiCanvas.lower_draw_batch(cmds) {
    match cmd {
      FillRect(x, y, w, h, r, g, b, a) => {
        let x0 = x.floor().to_int().clamp(min=0, max=pw)
        let y0 = y.floor().to_int().clamp(min=0, max=ph)
        let x1 = (x + w).ceil().to_int().clamp(min=0, max=pw)
        let y1 = (y + h).ceil().to_int().clamp(min=0, max=ph)
        let rb = mock_canvas_byte(r)
        let gb = mock_canvas_byte(g)
        let bb = mock_canvas_byte(b)
        let ab = mock_canvas_byte(a)
        for py in y0..<y1 {
          for px in x0..<x1 {
            let off = (py * pw + px) * 4
            buf[off] = rb
            buf[off + 1] = gb
            buf[off + 2] = bb
            buf[off + 3] = ab
          }
        }
      }
      FillCircle(cx, cy, rad, r, g, b, a) => {
        let r2 = rad * rad
        let x0 = (cx - rad).floor().to_int().clamp(min=0, max=pw)
        let y0 = (cy - rad).floor().to_int().clamp(min=0, max=ph)
        let x1 = (cx + rad).ceil().to_int().clamp(min=0, max=pw)
        let y1 = (cy + rad).ceil().to_int().clamp(min=0, max=ph)
        let rb = mock_canvas_byte(r)
        let gb = mock_canvas_byte(g)
        let bb = mock_canvas_byte(b)
        let ab = mock_canvas_byte(a)
        for py in y0..<y1 {
          for px in x0..<x1 {
            let dx = px.to_double() + 0.5 - cx
            let dy = py.to_double() + 0.5 - cy
            if dx * dx + dy * dy <= r2 {
              let off = (py * pw + px) * 4
              buf[off] = rb
              buf[off + 1] = gb
              buf[off + 2] = bb
              buf[off + 3] = ab
            }
          }
        }
      }
      ClearRect(x, y, w, h) => {
        let x0 = x.floor().to_int().clamp(min=0, max=pw)
        let y0 = y.floor().to_int().clamp(min=0, max=ph)
        let x1 = (x + w).ceil().to_int().clamp(min=0, max=pw)
        let y1 = (y + h).ceil().to_int().clamp(min=0, max=ph)
        for py in y0..<y1 {
          for px in x0..<x1 {
            let off = (py * pw + px) * 4
            buf[off] = b'\x00'
            buf[off + 1] = b'\x00'
            buf[off + 2] = b'\x00'
            buf[off + 3] = b'\x00'
          }
        }
      }
      _ => ()
    }
  }
  Bytes::from_array(buf[:])
}

///|
fn mock_canvas_paint(st : MockCanvasState, emit_event : Bool) -> Int32 {
  let (w, h) = @UiCanvas.canvas_effective_size(
    st.layout_w,
    st.layout_h,
    st.prop_w,
    st.prop_h,
  )
  if w <= 0.0 || h <= 0.0 {
    return 0
  }
  let mut ops = 0
  match st.batch {
    Some(hdb1) =>
      match @UiCanvas.draw_batch_decode(hdb1) {
        Some(cmds) => ops = cmds.length()
        None => ()
      }
    None =>
      match st.rgba {
        Some(_) => ops = 1
        None => ()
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
/// Register the headless testing 2D Canvas plugin (`ui:custom:canvas`) on
/// `session` backed by `host`.
pub fn register_canvas_view(
  host : MockNativeHost,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  let states : Map[Int32, MockCanvasState] = Map([])
  session.define_view(
    @UiCanvas.CANVAS_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let id = host.alloc_custom_node(@UiCanvas.CANVAS_VIEW_NAME)
        states[id] = MockCanvasState::new()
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
          CustomProp("batch", Bytes(bs)) => {
            st.batch = Some(bs)
            st.rgba = None
            st.dirty = true
          }
          CustomProp("rgba", Bytes(bs)) => {
            st.rgba = Some(bs)
            st.batch = None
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
          "rgba" => {
            st.rgba = None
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
          return Err("canvas node not found: \{id}")
        }
        match (name, arg) {
          ("set_batch", Bytes(bs)) => {
            st.batch = Some(bs)
            st.rgba = None
            st.dirty = true
            Ok(Num(mock_canvas_paint(st, true).to_double()))
          }
          ("flush", _) => {
            let ops = if st.dirty {
              mock_canvas_paint(st, true)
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
            match st.batch {
              Some(hdb1) =>
                match @UiCanvas.draw_batch_decode(hdb1) {
                  Some(cmds) => Ok(Bytes(mock_canvas_rasterize(pw, ph, cmds)))
                  None => Err("invalid HDB1 batch")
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
            let scale = if st.scale_override > 0.0 {
              st.scale_override
            } else {
              1.0
            }
            Ok(
              Str(
                @UiCanvas.canvas_stats_json(
                  "testing-headless",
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
      destroy=fn(id) { states.remove(id) },
    ),
  )
  ignore(
    session.add_after_flush_hook(fn() {
      for _, st in states {
        if st.dirty {
          ignore(mock_canvas_paint(st, true))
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
        Ok(Str(@UiCanvas.canvas_info_json("testing-headless", states.length())))
      _ => Err("unknown canvas op: \{name}")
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
