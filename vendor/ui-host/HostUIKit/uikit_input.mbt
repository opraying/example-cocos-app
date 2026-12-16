///|
/// `input_enabled` nodes: UIKit gesture recognizers feed one
/// `@UiHostCore.InputStream`, which emits the same `HostEvent::input(...)`
/// sequence as the other hosts.
///
/// - One-finger drags (a pan recognizer) are `Down` at the touch-down
///   point, `Move`s and `Up`; whether a drag starts over the node or
///   scrolls the enclosing scroll view follows `input_wheel` (the default,
///   `horizontal`, leaves vertical swipes to the page).
/// - Taps are `Down` + `Up` (the stream counts double taps).
/// - Pinches are `Magnify` (relative scale per sample).
/// - Pointer hovers (iPad trackpad / mouse, Mac Catalyst, visionOS gaze) are
///   `Enter` / `Move` / `Leave`.

///|
fn uikit_input_mods(
  gr : @UIKit.UIGestureRecognizer,
) -> @UiHostCore.InputModifiers {
  let f = gr.modifier_flags()
  {
    shift: f.contains(@UIKit.UIKeyModifierFlags::shift()),
    control: f.contains(@UIKit.UIKeyModifierFlags::control()),
    alt: f.contains(@UIKit.UIKeyModifierFlags::alternate()),
    meta: f.contains(@UIKit.UIKeyModifierFlags::command()),
  }
}

///|
fn uikit_gr_key(gr : @UIKit.UIGestureRecognizer) -> Int64 {
  gr.as_object().raw_ptr().addr()
}

///|
fn uikit_input_teardown(node : UIKitNode) -> Unit {
  for sub in node.input_subs {
    sub.cancel()
  }
  node.input_subs.clear()
  for gr in node.input_grs {
    gr.set_delegate(None)
    node.view.remove_gesture_recognizer(gr)
  }
  node.input_grs.clear()
  // The delegate object lives as long as its recognizers.
  if node.input_delegate is Some(_) {
    node.input_delegate = None
  }
}

///|
/// Whether a drag with velocity `(vx, vy)` starts over the node (rather
/// than scrolling the enclosing view), per its `WheelCapture`.
fn uikit_input_takes_drag(
  capture : @UiHostCore.WheelCapture,
  vx : Double,
  vy : Double,
  mods : @UiHostCore.InputModifiers,
) -> Bool {
  match capture {
    All => true
    Off => false
    // Touches carry no modifiers; a hardware keyboard's do.
    Modified => mods.any()
    Horizontal => mods.any() || vx.abs() >= vy.abs()
  }
}

///|
fn UIKitSurface::sync_input_recognizers(
  self : UIKitSurface,
  node : UIKitNode,
) -> Unit {
  uikit_input_teardown(node)
  if !is_uikit_available() || !node.input_enabled {
    return
  }
  ignore(self)
  let view = node.view
  view.set_user_interaction_enabled(true)
  let stream = match node.input {
    Some(s) => s
    None => {
      let node_id = node.id
      let s = @UiHostCore.InputStream::new(fn(ev) {
        self.emit_event(node_id, ev)
      })
      s.set_wheel_capture(node.input_wheel)
      node.input = Some(s)
      s
    }
  }
  let bounds = fn() {
    let b = view.bounds()
    stream.set_bounds(b.size.width, b.size.height)
  }
  let now = fn() { @env.now().to_double() }
  // One-finger drags.
  let pan = @UIKit.UIPanGestureRecognizer::new()
  pan.set_maximum_number_of_touches(1UL)
  let pan_gr = pan.as_uigesturerecognizer()
  pan_gr.set_cancels_touches_in_view(false)
  node.input_subs.push(
    pan.on_pan(fn(p) {
      let gr = p.as_uigesturerecognizer()
      let st = gr.state()
      let loc = gr.location_in_view(Some(view))
      let mods = uikit_input_mods(gr)
      let t = now()
      if st == @UIKit.UIGestureRecognizerState::began() {
        bounds()
        let tr = p.translation_in_view(Some(view))
        stream.pointer(Down, loc.x - tr.x, loc.y - tr.y, mods~, time_ms=t)
        stream.pointer(Move, loc.x, loc.y, mods~, time_ms=t)
      } else if st == @UIKit.UIGestureRecognizerState::changed() {
        stream.pointer(Move, loc.x, loc.y, mods~, time_ms=t)
      } else if st == @UIKit.UIGestureRecognizerState::ended() {
        stream.pointer(Up, loc.x, loc.y, mods~, time_ms=t)
        // Touches leave with the finger.
        if !stream.pressed() {
          stream.pointer(Leave, loc.x, loc.y, mods~, time_ms=t)
        }
      } else if st == @UIKit.UIGestureRecognizerState::cancelled() ||
        st == @UIKit.UIGestureRecognizerState::failed() {
        stream.pointer(Cancel, loc.x, loc.y, mods~, time_ms=t)
        stream.pointer(Leave, loc.x, loc.y, mods~, time_ms=t)
      }
    }),
  )
  // Taps.
  let tap = @UIKit.UITapGestureRecognizer::new()
  let tap_gr = tap.as_uigesturerecognizer()
  tap_gr.set_cancels_touches_in_view(false)
  node.input_subs.push(
    tap.on_tap(fn(tp) {
      let gr = tp.as_uigesturerecognizer()
      let loc = gr.location_in_view(Some(view))
      let mods = uikit_input_mods(gr)
      let t = now()
      bounds()
      stream.pointer(Down, loc.x, loc.y, mods~, time_ms=t)
      stream.pointer(Up, loc.x, loc.y, mods~, time_ms=t)
    }),
  )
  // Pinches: UIKit reports the scale since the pinch began.
  let pinch = @UIKit.UIPinchGestureRecognizer::new()
  let pinch_gr = pinch.as_uigesturerecognizer()
  pinch_gr.set_cancels_touches_in_view(false)
  let last_scale = Ref(1.0)
  node.input_subs.push(
    pinch.on_pinch(fn(p) {
      let gr = p.as_uigesturerecognizer()
      let st = gr.state()
      let loc = gr.location_in_view(Some(view))
      let scale = p.scale()
      let t = now()
      if st == @UIKit.UIGestureRecognizerState::began() {
        last_scale.val = scale
        stream.magnify(loc.x, loc.y, 0.0, phase=Start, time_ms=t)
      } else if st == @UIKit.UIGestureRecognizerState::changed() {
        if last_scale.val > 0.0 {
          stream.magnify(loc.x, loc.y, scale / last_scale.val - 1.0, time_ms=t)
        }
        last_scale.val = scale
      } else if st == @UIKit.UIGestureRecognizerState::ended() {
        stream.magnify(loc.x, loc.y, 0.0, phase=End, time_ms=t)
      } else if st == @UIKit.UIGestureRecognizerState::cancelled() ||
        st == @UIKit.UIGestureRecognizerState::failed() {
        stream.magnify(loc.x, loc.y, 0.0, phase=Cancel, time_ms=t)
      }
    }),
  )
  // Pointer hovers.
  let hover = @UIKit.UIHoverGestureRecognizer::new()
  let hover_gr = hover.as_uigesturerecognizer()
  node.input_subs.push(
    hover_gr.on_action(fn(gr) {
      let st = gr.state()
      let loc = gr.location_in_view(Some(view))
      let mods = uikit_input_mods(gr)
      let t = now()
      if st == @UIKit.UIGestureRecognizerState::began() {
        bounds()
        stream.pointer(Enter, loc.x, loc.y, mods~, time_ms=t)
        stream.pointer(Move, loc.x, loc.y, mods~, time_ms=t)
      } else if st == @UIKit.UIGestureRecognizerState::changed() {
        stream.pointer(Move, loc.x, loc.y, mods~, time_ms=t)
      } else if st == @UIKit.UIGestureRecognizerState::ended() ||
        st == @UIKit.UIGestureRecognizerState::cancelled() ||
        st == @UIKit.UIGestureRecognizerState::failed() {
        stream.pointer(Leave, loc.x, loc.y, mods~, time_ms=t)
      }
    }),
  )
  let grs = [pan_gr, tap_gr, pinch_gr, hover_gr]
  let ours : Map[Int64, Bool] = Map([])
  for gr in grs {
    ours[uikit_gr_key(gr)] = true
  }
  let pan_key = uikit_gr_key(pan_gr)
  // The node's recognizers run together (a hover goes on during a drag, a
  // pinch after a tap); a drag starts only in the directions it takes.
  let delegate = @Objc2Runtime.ClassDecl::anonymous()
    |> @UIKit.UIGestureRecognizerDelegate::on_gesture_recognizer_should_begin(fn(
      _me,
      gr,
    ) {
      if uikit_gr_key(gr) != pan_key {
        return true
      }
      let v = @UIKit.UIPanGestureRecognizer::from_object(gr.as_object()).velocity_in_view(
        Some(view),
      )
      uikit_input_takes_drag(
        stream.wheel_capture(),
        v.x,
        v.y,
        uikit_input_mods(gr),
      )
    })
    |> @UIKit.UIGestureRecognizerDelegate::on_should_recognize_simultaneously_with_gesture_recognizer(fn(
        _me,
        a,
        b,
      ) {
        ours.contains(uikit_gr_key(a)) && ours.contains(uikit_gr_key(b))
      },
    )
    |> @Objc2Runtime.ClassDecl::instance()
  match delegate {
    Some(obj) => {
      node.input_delegate = Some(obj)
      let d = @UIKit.UIGestureRecognizerDelegate::from_object(obj)
      for gr in grs {
        gr.set_delegate(Some(d))
      }
    }
    None => ()
  }
  for gr in grs {
    view.add_gesture_recognizer(gr)
    node.input_grs.push(gr)
  }
}
