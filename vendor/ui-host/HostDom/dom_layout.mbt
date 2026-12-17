///|
fn DomNativeSurface::run_host_effect(
  self : DomNativeSurface,
  kind : String,
  target : Int32?,
  arg : String,
) -> String {
  match kind {
    "__dark_mode" => {
      self.set_dark_mode(arg == "1")
      "ok"
    }
    "copy_clipboard" => {
      let nav = @JsRuntime.global_this().get_prop("navigator")
      if !@JsRuntime.is_nullish(nav) {
        let clip = nav.get_prop("clipboard")
        if !@JsRuntime.is_nullish(clip) {
          let wt = clip.get_prop("writeText")
          if !@JsRuntime.is_nullish(wt) {
            ignore(clip.call("writeText", [@JsRuntime.any(arg)]))
          }
        }
      }
      "ok"
    }
    "native_focus" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) => {
              let el_any = node.focus_el().as_any()
              if !@JsRuntime.is_nullish(el_any.get_prop("focus")) {
                ignore(el_any.call("focus", []))
                "true"
              } else {
                "false"
              }
            }
            None => "false"
          }
        None => "false"
      }
    "native_blur" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) => {
              let el_any = node.focus_el().as_any()
              if !@JsRuntime.is_nullish(el_any.get_prop("blur")) {
                ignore(el_any.call("blur", []))
                "true"
              } else {
                "false"
              }
            }
            None => "false"
          }
        None => "false"
      }
    _ => ""
  }
}

///|
fn dom_taffy_dim_css(d : @Taffy.Dimension) -> String {
  match d {
    Length(v) => "\{v}px"
    Percent(p) => "\{p * 100.0}%"
    Auto => ""
    _ => ""
  }
}

///|
fn dom_taffy_align_items_css(a : @Taffy.AlignItems) -> String {
  match a {
    FlexStart | Start => "flex-start"
    Center => "center"
    FlexEnd | End => "flex-end"
    Stretch => "stretch"
    Baseline => "baseline"
    _ => ""
  }
}

///|
fn dom_taffy_justify_css(j : @Taffy.AlignContent) -> String {
  match j {
    FlexStart | Start => "flex-start"
    Center => "center"
    FlexEnd | End => "flex-end"
    SpaceBetween => "space-between"
    SpaceAround => "space-around"
    SpaceEvenly => "space-evenly"
    Stretch => "stretch"
    _ => ""
  }
}

///|
let dom_layout_reset_props : ReadOnlyArray[String] = [
  "flexDirection", "flexWrap", "flexGrow", "flexShrink", "flexBasis", "alignItems",
  "alignSelf", "justifyContent", "rowGap", "columnGap", "paddingTop", "paddingRight",
  "paddingBottom", "paddingLeft", "marginTop", "marginRight", "marginBottom", "marginLeft",
  "width", "height", "minWidth", "maxWidth", "minHeight", "maxHeight", "position",
  "top", "right", "bottom", "left",
]

///|
fn DomNativeSurface::apply_layout(
  self : DomNativeSurface,
  id : Int32,
  layout_opt : @Taffy.LayoutStyle?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let style = node.outer_el().as_any().get_prop("style")
  if @JsRuntime.is_nullish(style) {
    return
  }
  match layout_opt {
    None => {
      node.layout_display = ""
      if !node.hidden {
        set_style_prop(style, "display", "")
      }
      for prop in dom_layout_reset_props {
        set_style_prop(style, prop, "")
      }
    }
    Some(st) => {
      let disp = match st.display {
        DisplayNone => "none"
        // A z-stack keeps its one-cell grid (`.uin-zstack`): as a flex box
        // its layers would line up instead of stacking.
        Flex if node.kind == ZStack => "grid"
        Flex => "flex"
        Grid => "grid"
        Block | FlowRoot => "block"
        _ => ""
      }
      node.layout_display = disp
      if !node.hidden {
        set_style_prop(style, "display", disp)
      }
      set_style_prop(
        style,
        "flexDirection",
        match st.flex_direction {
          Row => "row"
          RowReverse => "row-reverse"
          Column => "column"
          ColumnReverse => "column-reverse"
        },
      )
      set_style_prop(
        style,
        "flexWrap",
        match st.flex_wrap {
          NoWrap => "nowrap"
          Wrap => "wrap"
          WrapReverse => "wrap-reverse"
          _ => "wrap"
        },
      )
      set_style_prop(
        style,
        "flexGrow",
        if st.flex_grow > 0.0 {
          st.flex_grow.to_string()
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "flexShrink",
        if st.flex_shrink != 1.0 {
          st.flex_shrink.to_string()
        } else {
          ""
        },
      )
      set_style_prop(style, "flexBasis", dom_taffy_dim_css(st.flex_basis))
      set_style_prop(
        style,
        "alignItems",
        dom_taffy_align_items_css(st.align_items),
      )
      set_style_prop(
        style,
        "alignSelf",
        match st.align_self {
          Some(a) => dom_taffy_align_items_css(a)
          None => ""
        },
      )
      set_style_prop(
        style,
        "justifyContent",
        dom_taffy_justify_css(st.justify_content),
      )
      let rg = if st.row_gap > 0.0 { st.row_gap } else { st.gap }
      let cg = if st.column_gap > 0.0 { st.column_gap } else { st.gap }
      set_style_prop(style, "rowGap", if rg > 0.0 { "\{rg}px" } else { "" })
      set_style_prop(style, "columnGap", if cg > 0.0 { "\{cg}px" } else { "" })
      set_style_prop(
        style,
        "paddingTop",
        if st.padding.top > 0.0 {
          "\{st.padding.top}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "paddingRight",
        if st.padding.right > 0.0 {
          "\{st.padding.right}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "paddingBottom",
        if st.padding.bottom > 0.0 {
          "\{st.padding.bottom}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "paddingLeft",
        if st.padding.left > 0.0 {
          "\{st.padding.left}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "marginTop",
        if st.margin.top != 0.0 {
          "\{st.margin.top}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "marginRight",
        if st.margin.right != 0.0 {
          "\{st.margin.right}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "marginBottom",
        if st.margin.bottom != 0.0 {
          "\{st.margin.bottom}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "marginLeft",
        if st.margin.left != 0.0 {
          "\{st.margin.left}px"
        } else {
          ""
        },
      )
      set_style_prop(style, "width", dom_taffy_dim_css(st.width))
      set_style_prop(style, "height", dom_taffy_dim_css(st.height))
      set_style_prop(style, "minWidth", dom_taffy_dim_css(st.min_width))
      set_style_prop(style, "maxWidth", dom_taffy_dim_css(st.max_width))
      set_style_prop(style, "minHeight", dom_taffy_dim_css(st.min_height))
      set_style_prop(style, "maxHeight", dom_taffy_dim_css(st.max_height))
      set_style_prop(
        style,
        "position",
        match st.position {
          Absolute => "absolute"
          Fixed => "fixed"
          Sticky => "sticky"
          Relative | Static => ""
        },
      )
      set_style_prop(style, "top", dom_taffy_dim_css(st.inset.top))
      set_style_prop(style, "right", dom_taffy_dim_css(st.inset.right))
      set_style_prop(style, "bottom", dom_taffy_dim_css(st.inset.bottom))
      set_style_prop(style, "left", dom_taffy_dim_css(st.inset.left))
    }
  }
}

///|
fn DomNativeSurface::sync_tracked_listeners(
  self : DomNativeSurface,
  node : DomNode,
) -> Unit {
  ignore(self)
  for sub in node.tracked_subs {
    sub.cancel()
  }
  node.tracked_subs.clear()
  if node.disposed {
    return
  }
  let el = node.outer_el()
  if node.input_enabled {
    node.bind_input_listeners(el)
  }
  let want_hover = node.hover_enabled ||
    (node.tracked_states & @UiHostCore.TRACKED_STATE_HOVERED) != 0U
  let want_press = (node.tracked_states & @UiHostCore.TRACKED_STATE_PRESSED) !=
    0U
  let want_focus = (node.tracked_states & @UiHostCore.TRACKED_STATE_FOCUSED) !=
    0U
  if node.zoom_enabled {
    node.tracked_subs.push(
      el.on("wheel", fn(ev) {
        let raw = dom_wheel_zoom_raw_js(@JsRuntime.any(ev))
        if !@JsRuntime.is_nullish(raw) {
          let delta : Double = @JsRuntime.from_any(raw.get_prop("0"))
          let x : Double = @JsRuntime.from_any(raw.get_prop("1"))
          let y : Double = @JsRuntime.from_any(raw.get_prop("2"))
          node.emit(
            @UiHostCore.HostEvent::zoom(
              @UiHostCore.ZoomGesture::make(
                phase=Move,
                source=Wheel,
                delta~,
                x~,
                y~,
              ),
            ),
          )
        }
      }),
    )
  }
  if want_hover {
    node.tracked_subs.push(
      el.on("pointerenter", fn(_ev) { node.emit(Hover(true)) }),
    )
    node.tracked_subs.push(
      el.on("pointerleave", fn(_ev) { node.emit(Hover(false)) }),
    )
  }
  if want_press || node.pan_enabled {
    node.tracked_subs.push(
      el.on("pointerdown", fn(ev) {
        let (x, y, t) = dom_pointer_event_coords_js(@JsRuntime.any(ev))
        node.pointer_down_active = true
        node.down_x = x
        node.down_y = y
        node.suppress_next_click = false
        if want_press {
          node.emit(PressIn)
        }
        if node.pan_enabled {
          node.emit(PointerDown(x, y, t))
        }
      }),
    )
    if node.pan_enabled {
      node.tracked_subs.push(
        el.on("pointermove", fn(ev) {
          if !node.pointer_down_active {
            return
          }
          let (x, y, t) = dom_pointer_event_coords_js(@JsRuntime.any(ev))
          let threshold = if node.pan_threshold > 0.0 {
            node.pan_threshold
          } else {
            10.0
          }
          if (x - node.down_x).abs() >= threshold ||
            (y - node.down_y).abs() >= threshold {
            node.suppress_next_click = true
          }
          node.emit(PointerMove(x, y, t))
        }),
      )
    }
    node.tracked_subs.push(
      el.on("pointerup", fn(ev) {
        let (x, y, t) = dom_pointer_event_coords_js(@JsRuntime.any(ev))
        node.pointer_down_active = false
        if want_press {
          node.emit(PressOut)
        }
        if node.pan_enabled {
          node.emit(PointerUp(x, y, t))
        }
      }),
    )
    node.tracked_subs.push(
      el.on("pointercancel", fn(_ev) {
        node.pointer_down_active = false
        node.suppress_next_click = true
        node.emit(PointerCancel)
      }),
    )
  }
  if want_focus {
    match node.widget {
      DInput(_) => () // DInput already binds focus/blur in create_node
      _ => {
        node.tracked_subs.push(
          el.on("focusin", fn(_ev) { node.emit(Focus(true)) }),
        )
        node.tracked_subs.push(
          el.on("focusout", fn(_ev) { node.emit(Focus(false)) }),
        )
      }
    }
  }
}

///|
fn DomNativeSurface::set_tracked_states(
  self : DomNativeSurface,
  id : Int32,
  mask : UInt32,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  if node.tracked_states == mask {
    return
  }
  node.tracked_states = mask
  self.sync_tracked_listeners(node)
}

///|
fn DomNativeSurface::viewport_size(
  self : DomNativeSurface,
) -> (Double, Double, Double) {
  let c_any = self.container.as_any()
  let cw_any = c_any.get_prop("clientWidth")
  let ch_any = c_any.get_prop("clientHeight")
  let w : Double = if @JsRuntime.is_nullish(cw_any) {
    1280.0
  } else {
    let v : Double = @JsRuntime.from_any(cw_any)
    if v > 0.0 {
      v
    } else {
      1280.0
    }
  }
  let h : Double = if @JsRuntime.is_nullish(ch_any) {
    820.0
  } else {
    let v : Double = @JsRuntime.from_any(ch_any)
    if v > 0.0 {
      v
    } else {
      820.0
    }
  }
  (w, h, 1.0)
}

///|
fn DomNativeSurface::schedule_frame(
  self : DomNativeSurface,
  frame_cb : (Double) -> Unit,
) -> Unit {
  if self.closed {
    return
  }
  ignore(
    @JsRuntime.request_animation_frame(fn(ts) {
      if !self.closed {
        frame_cb(ts)
      }
    }),
  ) catch {
    _ =>
      @JsRuntime.queue_microtask(
        @JsRuntime.from_fn0(fn() { if !self.closed { frame_cb(0.0) } }),
      )
  }
}

///|
pub let surface_slot : @UiHostCore.SurfaceSlot[DomNativeSurface] = @UiHostCore.SurfaceSlot::new(
  "dom",
)

///|
/// Build a `@HostDriverCore.HostOps[Int32]` table backed by this browser DOM surface.
pub fn DomNativeSurface::host_ops(
  self : DomNativeSurface,
) -> @HostDriverCore.HostOps[Int32] {
  @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(kind) { self.create_node(kind) },
    insert_before=fn(parent, child, anchor) {
      self.insert_before(parent, child, anchor)
    },
    detach_node=fn(child) { self.detach_node(child) },
    destroy_node=fn(id) { self.destroy_node(id) },
    set_prop=fn(id, prop) { self.set_prop(id, prop) },
    set_listener=fn(id, cb) { self.set_listener(id, cb) },
    run_host_effect=fn(kind, target, arg) {
      self.run_host_effect(kind, target, arg)
    },
    set_window_title=fn(title) { self.doc.set_title(title) },
    schedule_flush=fn(flush_cb) {
      @JsRuntime.queue_microtask(
        @JsRuntime.from_fn0(fn() { if !self.closed { flush_cb() } }),
      )
    },
    schedule_frame=fn(frame_cb) { self.schedule_frame(frame_cb) },
    viewport_size=fn() { self.viewport_size() },
    apply_visuals=fn(id, vis, patch) { self.apply_visuals(id, vis, patch) },
    apply_layout=fn(id, layout) { self.apply_layout(id, layout) },
    set_tracked_states=fn(id, mask) { self.set_tracked_states(id, mask) },
    custom_views=self.custom_views,
    motion?=self.motion_ops,
    surface=surface_slot.pack(self),
    engine_layout=false,
  )
}

///|
/// Attach an imperative `UiHostSession[Int32]` into a browser DOM container
/// (host-managed CSS layout).
pub fn mount_session(
  doc : @Dom.Document,
  container : @Dom.Element,
  device_hub? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  setup? : (DomNativeSurface) -> Unit,
) -> (DomNativeSurface, @UiHost.UiHostSession[Int32]) {
  let surface = DomNativeSurface::new(doc, container)
  match device_hub {
    Some(hub) => surface.attach_device_hub(hub)
    None => ()
  }
  match setup {
    Some(f) => f(surface)
    None => ()
  }
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
    device?=device_hub,
    design?,
  )
  (surface, session)
}
