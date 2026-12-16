///|
/// `input_enabled` nodes: DOM pointer, wheel, key and focus events become
/// one `HostEvent::input(...)` stream (`@UiHostCore.InputEvent`) in the
/// node's local coordinates, like the native hosts. A press captures the
/// pointer (drags keep reporting outside the node) and focuses the node so
/// keys reach it; trackpad pinches (wheel events with `ctrlKey`) arrive as
/// `Magnify`; wheel events the node's `input_wheel` does not capture keep
/// scrolling the page.

///|
/// `[x, y, button, clicks, mods, time_ms]` of a pointer event relative to `el`.
extern "js" fn dom_input_pointer_raw_js(
  el : @JsRuntime.Any,
  ev : @JsRuntime.Any,
) -> @JsRuntime.Any =
  #|(el, ev) => {
  #|  const r = el && typeof el.getBoundingClientRect === "function"
  #|    ? el.getBoundingClientRect() : { left: 0, top: 0 };
  #|  const num = (v) => (typeof v === "number" && Number.isFinite(v) ? v : 0);
  #|  const mods = (ev.shiftKey ? 1 : 0) | (ev.ctrlKey ? 2 : 0) | (ev.altKey ? 4 : 0) | (ev.metaKey ? 8 : 0);
  #|  const button = ev.button === 2 ? 1 : ev.button === 1 ? 2 : 0;
  #|  return [num(ev.clientX) - num(r.left), num(ev.clientY) - num(r.top), button, num(ev.detail), mods, num(ev.timeStamp)];
  #|}

///|
/// `[x, y, dx, dy, precise, pinch, mods, time_ms]` of a wheel event: deltas
/// in points, positive when content should move right / down (the reverse
/// of DOM `deltaX` / `deltaY`).
extern "js" fn dom_input_wheel_raw_js(
  el : @JsRuntime.Any,
  ev : @JsRuntime.Any,
) -> @JsRuntime.Any =
  #|(el, ev) => {
  #|  const r = el && typeof el.getBoundingClientRect === "function"
  #|    ? el.getBoundingClientRect() : { left: 0, top: 0 };
  #|  const num = (v) => (typeof v === "number" && Number.isFinite(v) ? v : 0);
  #|  const unit = ev.deltaMode === 1 ? 16 : ev.deltaMode === 2 ? 400 : 1;
  #|  const mods = (ev.shiftKey ? 1 : 0) | (ev.ctrlKey ? 2 : 0) | (ev.altKey ? 4 : 0) | (ev.metaKey ? 8 : 0);
  #|  // Browsers report a trackpad pinch as a ctrlKey wheel in pixels.
  #|  const pinch = !!ev.ctrlKey && ev.deltaMode === 0;
  #|  return [num(ev.clientX) - num(r.left), num(ev.clientY) - num(r.top),
  #|    -num(ev.deltaX) * unit, -num(ev.deltaY) * unit, ev.deltaMode === 0 ? 1 : 0,
  #|    pinch ? 1 : 0, mods, num(ev.timeStamp)];
  #|}

///|
/// `[key, repeat, mods]` of a keyboard event.
extern "js" fn dom_input_key_raw_js(ev : @JsRuntime.Any) -> @JsRuntime.Any =
  #|(ev) => {
  #|  const mods = (ev.shiftKey ? 1 : 0) | (ev.ctrlKey ? 2 : 0) | (ev.altKey ? 4 : 0) | (ev.metaKey ? 8 : 0);
  #|  return [typeof ev.key === "string" ? ev.key : "", ev.repeat ? 1 : 0, mods];
  #|}

///|
extern "js" fn dom_input_prevent_default_js(ev : @JsRuntime.Any) -> Unit =
  #|(ev) => { if (ev && typeof ev.preventDefault === "function") ev.preventDefault(); }

///|
extern "js" fn dom_input_capture_pointer_js(
  el : @JsRuntime.Any,
  ev : @JsRuntime.Any,
  capture : Bool,
) -> Unit =
  #|(el, ev, capture) => {
  #|  try {
  #|    if (capture) {
  #|      if (typeof el.setPointerCapture === "function") el.setPointerCapture(ev.pointerId);
  #|      if (typeof el.focus === "function") el.focus({ preventScroll: true });
  #|    } else if (typeof el.releasePointerCapture === "function") {
  #|      el.releasePointerCapture(ev.pointerId);
  #|    }
  #|  } catch (_) {}
  #|}

///|
fn dom_input_num(raw : @JsRuntime.Any, i : Int32) -> Double {
  @JsRuntime.from_any(raw.get_prop(i.to_string()))
}

///|
fn DomNode::input_stream(self : DomNode) -> @UiHostCore.InputStream {
  match self.input {
    Some(s) => s
    None => {
      let s = @UiHostCore.InputStream::new(fn(ev) { self.emit(ev) })
      s.set_wheel_capture(self.input_wheel)
      self.input = Some(s)
      s
    }
  }
}

///|
fn DomNode::input_pointer(
  self : DomNode,
  el : @Dom.Element,
  ev : @JsRuntime.Any,
  phase : @UiHostCore.PointerPhase,
) -> Unit {
  let raw = dom_input_pointer_raw_js(el.as_any(), ev)
  let clicks = match phase {
    Down | Up => Some(dom_input_num(raw, 3).to_int())
    _ => None
  }
  self
  .input_stream()
  .pointer(
    phase,
    dom_input_num(raw, 0),
    dom_input_num(raw, 1),
    mods=@UiHostCore.InputModifiers::from_bits(dom_input_num(raw, 4).to_int()),
    time_ms=dom_input_num(raw, 5),
    button=dom_input_num(raw, 2).to_int(),
    clicks?,
  )
}

///|
/// Listeners for an `input_enabled` node (called from
/// `sync_tracked_listeners`, which cancels them first).
fn DomNode::bind_input_listeners(self : DomNode, el : @Dom.Element) -> Unit {
  let stream = self.input_stream()
  let subs = self.tracked_subs
  subs.push(
    el.on("pointerdown", fn(ev) {
      let e = @JsRuntime.any(ev)
      dom_input_capture_pointer_js(el.as_any(), e, true)
      self.input_pointer(el, e, Down)
    }),
  )
  subs.push(
    el.on("pointermove", fn(ev) {
      self.input_pointer(el, @JsRuntime.any(ev), Move)
    }),
  )
  subs.push(
    el.on("pointerup", fn(ev) {
      let e = @JsRuntime.any(ev)
      dom_input_capture_pointer_js(el.as_any(), e, false)
      self.input_pointer(el, e, Up)
    }),
  )
  subs.push(
    el.on("pointercancel", fn(ev) {
      self.input_pointer(el, @JsRuntime.any(ev), Cancel)
    }),
  )
  subs.push(
    el.on("pointerenter", fn(ev) {
      self.input_pointer(el, @JsRuntime.any(ev), Enter)
    }),
  )
  subs.push(
    el.on("pointerleave", fn(ev) {
      self.input_pointer(el, @JsRuntime.any(ev), Leave)
    }),
  )
  subs.push(
    el.on("wheel", fn(ev) {
      let e = @JsRuntime.any(ev)
      let raw = dom_input_wheel_raw_js(el.as_any(), e)
      let x = dom_input_num(raw, 0)
      let y = dom_input_num(raw, 1)
      let t = dom_input_num(raw, 7)
      let taken = if dom_input_num(raw, 5) != 0.0 {
        stream.magnify(x, y, dom_input_num(raw, 3) * 0.01, time_ms=t)
        true
      } else {
        stream.wheel(
          x,
          y,
          dom_input_num(raw, 2),
          dom_input_num(raw, 3),
          precise=dom_input_num(raw, 4) != 0.0,
          mods=@UiHostCore.InputModifiers::from_bits(
            dom_input_num(raw, 6).to_int(),
          ),
          time_ms=t,
        )
      }
      if taken {
        dom_input_prevent_default_js(e)
      }
    }),
  )
  let key = fn(e : @JsRuntime.Any, down : Bool) {
    let raw = dom_input_key_raw_js(e)
    let k : String = @JsRuntime.from_any(raw.get_prop("0"))
    let mods = @UiHostCore.InputModifiers::from_bits(
      dom_input_num(raw, 2).to_int(),
    )
    if stream.key(k, down~, repeat=dom_input_num(raw, 1) != 0.0, mods~) &&
      @UiHostCore.input_key_moves_view(k, mods) {
      dom_input_prevent_default_js(e)
    }
  }
  subs.push(el.on("keydown", fn(ev) { key(@JsRuntime.any(ev), true) }))
  subs.push(el.on("keyup", fn(ev) { key(@JsRuntime.any(ev), false) }))
  subs.push(el.on("focus", fn(_ev) { stream.focus(true) }))
  subs.push(el.on("blur", fn(_ev) { stream.focus(false) }))
}
