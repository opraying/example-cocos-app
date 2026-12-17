///|
/// What a host provides for its gpu views. Every hook gets the shared
/// `GpuView`; the host keeps its native objects in its own map by `id`.
pub(all) struct GpuViewDriver {
  /// `surface_info` / `stats` / `gpu:info` backend name (`"appkit-metal"`)
  kind : String
  /// Renderer label of the host's own batch renderer (`"CoreGraphics"`)
  native_label : String
  /// Create the native view: its node id, and `false` for a placeholder
  /// node that is not a gpu surface (no state is kept for it)
  create : () -> (Int32, Bool)
  /// Device pixels per DIP when no `scale` prop is set
  device_scale : (GpuView) -> Double
  /// Logical size (default: `GpuView::layout_size`)
  size : (GpuView) -> (Double, Double)
  /// Size the native surface to (w, h) DIPs at scale; its pixel size, or
  /// `None` when it is not ready (hosts that learn the size later call
  /// `GpuViews::surface_sized`)
  resize : (GpuView, Double, Double, Double) -> (Int32, Int32)?
  /// Draw a batch: `(ops, renderer label)`, `ops < 0` when the frame is
  /// kept for later (no surface yet)
  present_batch : (GpuView, Bytes) -> Result[(Int32, String), String]
  /// Upload premultiplied RGBA8 at the surface size
  present_rgba : (GpuView, Bytes) -> Result[Unit, String]
  /// Clear the surface to transparent
  clear : (GpuView) -> Unit
  /// The `format` changed (reconfigure the surface)
  format_changed : (GpuView) -> Unit
  /// The `backend` changed from the given one
  backend_changed : (GpuView, String) -> Unit
  has_device : () -> Bool
  /// Extra `stats` fields, each starting with `,`
  stats_extra : (GpuView) -> String
  /// Host-only commands; `None` for unknown ones
  command : (GpuView, String, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    String,
  ]?
  /// Host-only props
  prop : (GpuView, @UiHostCore.HostProp) -> Unit
  unset : (GpuView, String) -> Unit
  /// The surface became ready (`first`) and / or changed pixel size
  surface_changed : (GpuView, Bool, Bool) -> Unit
  /// Free the native view (`None` for a placeholder node)
  destroy : (Int32, GpuView?) -> Unit
  now_ms : () -> Double
}

///|
pub fn GpuViewDriver::new(
  kind~ : String,
  native_label~ : String,
  create~ : () -> (Int32, Bool),
  device_scale~ : (GpuView) -> Double,
  resize~ : (GpuView, Double, Double, Double) -> (Int32, Int32)?,
  present_batch~ : (GpuView, Bytes) -> Result[(Int32, String), String],
  present_rgba~ : (GpuView, Bytes) -> Result[Unit, String] = fn(_v, _b) {
    Err("present_rgba is not supported on this gpu view")
  },
  clear~ : (GpuView) -> Unit = fn(_v) {  },
  size~ : (GpuView) -> (Double, Double) = fn(v) { v.layout_size() },
  format_changed~ : (GpuView) -> Unit = fn(_v) {  },
  backend_changed~ : (GpuView, String) -> Unit = fn(_v, _b) {  },
  has_device~ : () -> Bool = fn() { true },
  stats_extra~ : (GpuView) -> String = fn(_v) { "" },
  command~ : (GpuView, String, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    String,
  ]? = fn(_v, _n, _a) { None },
  prop~ : (GpuView, @UiHostCore.HostProp) -> Unit = fn(_v, _p) {  },
  unset~ : (GpuView, String) -> Unit = fn(_v, _k) {  },
  surface_changed~ : (GpuView, Bool, Bool) -> Unit = fn(_v, _f, _c) {  },
  destroy~ : (Int32, GpuView?) -> Unit = fn(_i, _v) {  },
  now_ms~ : () -> Double = fn() { 0.0 },
) -> GpuViewDriver {
  {
    kind,
    native_label,
    create,
    device_scale,
    size,
    resize,
    present_batch,
    present_rgba,
    clear,
    format_changed,
    backend_changed,
    has_device,
    stats_extra,
    command,
    prop,
    unset,
    surface_changed,
    destroy,
    now_ms,
  }
}

///|
/// The live gpu views of one host session.
pub struct GpuViews {
  priv driver : GpuViewDriver
  priv views : Map[Int32, GpuView]
}

///|
pub fn GpuViews::new(driver : GpuViewDriver) -> GpuViews {
  { driver, views: Map([]), }
}

///|
pub fn GpuViews::get(self : GpuViews, id : Int32) -> GpuView? {
  self.views.get(id)
}

///|
pub fn GpuViews::length(self : GpuViews) -> Int32 {
  self.views.length()
}

///|
pub fn GpuViews::each(self : GpuViews, f : (GpuView) -> Unit) -> Unit {
  for _, v in self.views {
    f(v)
  }
}

///|
/// Size the surface to the current layout / scale (`GpuViewDriver::resize`)
/// and record it.
pub fn GpuViews::sync(self : GpuViews, view : GpuView) -> Unit {
  view.dirty = false
  let (w, h) = (self.driver.size)(view)
  if w <= 0.0 || h <= 0.0 {
    return
  }
  let scale = view.scale_or((self.driver.device_scale)(view))
  guard (self.driver.resize)(view, w, h, scale) is Some((px_w, px_h)) else {
    return
  }
  self.surface_sized(view, px_w, px_h, scale)
}

///|
/// The surface is `px_w` x `px_h` device pixels at `scale`: fire `ready`
/// (the first time) and `resize` (when the pixel size changed, the first
/// time included), then draw the kept batch at the new size.
pub fn GpuViews::surface_sized(
  self : GpuViews,
  view : GpuView,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> Unit {
  let first = !view.ready
  let changed = px_w != view.px_w || px_h != view.px_h
  view.px_w = px_w
  view.px_h = px_h
  view.scale = scale
  if changed {
    view.resizes += 1
  }
  view.ready = true
  (self.driver.surface_changed)(view, first, changed)
  let (w, h) = (self.driver.size)(view)
  match view.emit {
    Some(emit) => {
      if first {
        emit(
          Custom("ready", [
            Num(px_w.to_double()),
            Num(px_h.to_double()),
            Num(scale),
          ]),
        )
      }
      if changed {
        emit(
          Custom("resize", [
            Num(w),
            Num(h),
            Num(px_w.to_double()),
            Num(px_h.to_double()),
            Num(scale),
          ]),
        )
      }
    }
    None => ()
  }
  if changed {
    match view.batch {
      Some(b) => ignore(self.present_batch(view, b))
      None => ()
    }
  }
}

///|
/// The native surface went away (it keeps no pixels): the next
/// `surface_sized` counts as a resize and draws the kept batch again.
pub fn GpuViews::surface_lost(_self : GpuViews, view : GpuView) -> Unit {
  view.release_renderer()
  view.px_w = 0
  view.px_h = 0
}

///|
/// Draw `hdb1` (kept for redraws) and count it. Returns the command count.
pub fn GpuViews::present_batch(
  self : GpuViews,
  view : GpuView,
  hdb1 : Bytes,
) -> Result[Int32, String] {
  view.batch = Some(hdb1)
  view.renderer_ms = -1.0
  let t0 = (self.driver.now_ms)()
  match (self.driver.present_batch)(view, hdb1) {
    Ok((ops, _)) if ops < 0 => Ok(0)
    Ok((ops, label)) => {
      // The batch renderer's own CPU time when it drew the frame.
      let ms = if view.renderer_ms >= 0.0 {
        view.renderer_ms
      } else {
        (self.driver.now_ms)() - t0
      }
      view.renderer = label
      view.presents += 1
      view.batch_presents += 1
      view.last_batch_ops = ops
      view.last_ms = ms
      view.total_ms += ms
      view.error = ""
      Ok(ops)
    }
    Err(e) => {
      view.error = e
      Err(e)
    }
  }
}

///|
/// Upload premultiplied RGBA8 at the surface size and count it.
pub fn GpuViews::present_rgba(
  self : GpuViews,
  view : GpuView,
  rgba : Bytes,
) -> Result[Unit, String] {
  view.batch = None
  view.release_renderer()
  let t0 = (self.driver.now_ms)()
  match (self.driver.present_rgba)(view, rgba) {
    Ok(_) => {
      let ms = (self.driver.now_ms)() - t0
      view.renderer = self.driver.native_label
      view.presents += 1
      view.rgba_presents += 1
      view.last_ms = ms
      view.total_ms += ms
      view.error = ""
      Ok(())
    }
    Err(e) => {
      view.error = e
      Err(e)
    }
  }
}

///|
/// Select the renderer (`backend` prop / `set_backend`) for the next
/// frame; the old batch renderer gives the surface back.
pub fn GpuViews::set_backend(
  self : GpuViews,
  view : GpuView,
  backend : String,
) -> Unit {
  let b = @UiGpu.normalize_gpu_backend(backend)
  if b == view.backend {
    return
  }
  let old = view.backend
  view.backend = b
  view.release_renderer()
  (self.driver.backend_changed)(view, old)
}

///|
/// Forget the frame and clear the surface.
pub fn GpuViews::clear(self : GpuViews, view : GpuView) -> Unit {
  view.batch = None
  view.release_renderer()
  (self.driver.clear)(view)
}

///|
fn GpuViews::surface_info(self : GpuViews, view : GpuView) -> String {
  let (w, h) = (self.driver.size)(view)
  let scale = if view.ready {
    view.scale
  } else {
    view.scale_or((self.driver.device_scale)(view))
  }
  let (px_w, px_h) = if view.px_w > 0 {
    (view.px_w, view.px_h)
  } else {
    @UiGpu.gpu_pixel_size(w, h, scale)
  }
  @UiGpu.gpu_surface_info_json(
    self.driver.kind,
    view.id,
    w,
    h,
    px_w,
    px_h,
    scale,
    view.format,
    (self.driver.has_device)(),
    view.handle,
    view.resizes,
    renderer=view.renderer,
  )
}

///|
/// The gpu view commands: `surface_info`, `configure`, `present_batch`,
/// `present_rgba`, `stats`, `set_backend`, `clear`, then the host's.
pub fn GpuViews::run_command(
  self : GpuViews,
  view : GpuView,
  name : String,
  arg : @UiHostCore.HostPropValue,
) -> Result[@UiHostCore.HostPropValue, String] {
  match (name, arg) {
    ("surface_info", _) => Ok(Str(self.surface_info(view)))
    ("configure", Str(s)) => {
      view.format = @UiGpu.parse_gpu_pixel_format(s)
      (self.driver.format_changed)(view)
      self.sync(view)
      Ok(Str(@UiGpu.gpu_pixel_format_name(view.format)))
    }
    ("present_batch", Bytes(bs)) =>
      match self.present_batch(view, bs) {
        Ok(n) => Ok(Num(n.to_double()))
        Err(e) => Err(e)
      }
    ("present_rgba", Bytes(bs)) =>
      match self.present_rgba(view, bs) {
        Ok(_) => Ok(Bool(true))
        Err(e) => Err(e)
      }
    ("stats", _) =>
      Ok(
        Str(
          view.stats_json(
            self.driver.kind,
            (self.driver.has_device)(),
            extra=(self.driver.stats_extra)(view),
          ),
        ),
      )
    ("set_backend", Str(s)) => {
      self.set_backend(view, s)
      Ok(Str(view.backend))
    }
    ("clear", _) => {
      view.handle = -1
      self.clear(view)
      Ok(Bool(true))
    }
    _ =>
      match (self.driver.command)(view, name, arg) {
        Some(r) => r
        None => Err("unknown gpu command: \{name}")
      }
  }
}

///|
fn GpuViews::set_prop(
  self : GpuViews,
  view : GpuView,
  prop : @UiHostCore.HostProp,
) -> Unit {
  match prop {
    Width(n) | CustomProp("width", Num(n)) => {
      view.prop_w = n
      view.dirty = true
    }
    Height(n) | CustomProp("height", Num(n)) => {
      view.prop_h = n
      view.dirty = true
    }
    CustomProp("scale", Num(n)) => {
      view.scale_override = n
      view.dirty = true
    }
    CustomProp("handle", Num(n)) => view.handle = n.to_int()
    CustomProp("backend", Str(s)) => self.set_backend(view, s)
    CustomProp("format", Str(s)) => {
      view.format = @UiGpu.parse_gpu_pixel_format(s)
      (self.driver.format_changed)(view)
      view.dirty = true
    }
    CustomProp("rgba", Bytes(bs)) => ignore(self.present_rgba(view, bs))
    CustomProp("batch", Bytes(bs)) => ignore(self.present_batch(view, bs))
    _ => (self.driver.prop)(view, prop)
  }
}

///|
fn GpuViews::unset_prop(self : GpuViews, view : GpuView, key : String) -> Unit {
  match key {
    "width" => {
      view.prop_w = 0.0
      view.dirty = true
    }
    "height" => {
      view.prop_h = 0.0
      view.dirty = true
    }
    "scale" => {
      view.scale_override = 0.0
      view.dirty = true
    }
    "handle" => view.handle = -1
    "backend" => self.set_backend(view, @UiGpu.default_gpu_backend())
    "format" => {
      view.format = Bgra8Unorm
      (self.driver.format_changed)(view)
      view.dirty = true
    }
    "rgba" | "batch" => self.clear(view)
    _ => (self.driver.unset)(view, key)
  }
}

///|
fn GpuViews::free(self : GpuViews, view : GpuView) -> Unit {
  view.release_renderer()
  view.emit = None
  view.batch = None
  (self.driver.destroy)(view.id, Some(view))
}

///|
/// The `ui:custom:gpu` view spec over these views.
pub fn GpuViews::spec(self : GpuViews) -> @UiHostCore.HostCustomViewSpec[Int32] {
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let (id, live) = (self.driver.create)()
      if live {
        self.views[id] = GpuView::new(id, self.driver.native_label)
      }
      id
    },
    attach=fn(id, emit) {
      match self.views.get(id) {
        Some(v) => v.emit = Some(emit)
        None => ()
      }
    },
    measure_leaf=fn(id, _aw, _ah) {
      match self.views.get(id) {
        Some(v) => v.prop_size()
        None => (0.0, 0.0)
      }
    },
    set_prop=fn(id, prop) {
      match self.views.get(id) {
        Some(v) => self.set_prop(v, prop)
        None => ()
      }
    },
    unset_prop=fn(id, key) {
      match self.views.get(id) {
        Some(v) => self.unset_prop(v, key)
        None => ()
      }
    },
    set_frame=fn(id, _x, _y, w, h) {
      guard self.views.get(id) is Some(v) else { return }
      if v.layout_w != w || v.layout_h != h {
        v.layout_w = w
        v.layout_h = h
        v.dirty = true
      }
    },
    run_command=fn(id, name, arg) {
      match self.views.get(id) {
        Some(v) => self.run_command(v, name, arg)
        None => Err("gpu node not found: \{id}")
      }
    },
    destroy=fn(id) {
      match self.views.get(id) {
        Some(v) => {
          self.views.remove(id)
          self.free(v)
        }
        None => (self.driver.destroy)(id, None)
      }
    },
    should_recycle=fn(_id) { false },
  )
}

///|
/// Define `ui:custom:gpu` on `session`: sync dirty views after every
/// flush, answer `gpu:info` and free everything on dispose.
pub fn GpuViews::install(
  self : GpuViews,
  session : @UiHostCore.ViewSessionContext[Int32],
) -> Unit {
  session.define_view(@UiGpu.GPU_VIEW_NAME, self.spec())
  ignore(
    session.add_after_flush_hook(fn() {
      for _, v in self.views {
        if v.dirty {
          self.sync(v)
        }
      }
    }),
  )
  session.register_op_namespace(@UiGpu.GPU_OP_PREFIX, fn(name, _t, _arg) {
    match name {
      "gpu:info" =>
        Ok(
          Str(
            @UiGpu.gpu_plugin_info_json(
              self.driver.kind,
              self.views.length(),
              (self.driver.has_device)(),
            ),
          ),
        )
      _ => Err("unknown gpu op: \{name}")
    }
  })
  session.add_dispose_hook(fn() {
    let all : Array[GpuView] = []
    for _, v in self.views {
      all.push(v)
    }
    self.views.clear()
    for v in all {
      self.free(v)
    }
  })
}
