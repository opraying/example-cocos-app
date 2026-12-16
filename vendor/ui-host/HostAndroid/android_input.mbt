///|
fn normalize_android_keycode(keycode : Int32) -> String? {
  if keycode == @AndroidView.KeyEvent_KEYCODE_ENTER {
    Some("Enter")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_ESCAPE {
    Some("Escape")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_TAB {
    Some("Tab")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DEL {
    Some("Backspace")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_FORWARD_DEL {
    Some("Delete")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_UP {
    Some("ArrowUp")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_DOWN {
    Some("ArrowDown")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_LEFT {
    Some("ArrowLeft")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_RIGHT {
    Some("ArrowRight")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_MOVE_HOME {
    Some("Home")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_MOVE_END {
    Some("End")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_PAGE_UP {
    Some("PageUp")
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_PAGE_DOWN {
    Some("PageDown")
  } else {
    None
  }
}

///|
fn AndroidSurface::ensure_touch_listener(
  self : AndroidSurface,
  id : Int32,
  node : AndroidNode,
) -> Unit {
  if node.touch_bound {
    return
  }
  node.touch_bound = true
  let outer = node.outer_view()
  try {
    let listener = @AndroidView.View_OnTouchListener::implement(fn(_v, ev_opt) {
      match (ev_opt, self.nodes.get(id)) {
        (Some(ev), Some(n)) => {
          if n.disposed.val {
            return false
          }
          let action = ev.action_masked()
          let x_dp = px_to_dp(
            ev.raw_x().to_double().round().to_int(),
            self.density,
          )
          let y_dp = px_to_dp(
            ev.raw_y().to_double().round().to_int(),
            self.density,
          )
          let t_ms = ev.event_time().to_double()
          let is_pressable = match n.widget {
            AButton(_) | ARowButton(_) => true
            _ => n.pressed_surface is Some(_) || n.pressed_opacity is Some(_)
          }
          let mut consume_touch = false
          if action == @AndroidView.MotionEvent_ACTION_DOWN {
            if is_pressable {
              n.pressed = true
              self.apply_background(n)
              AndroidSurface::apply_opacity(n)
              emit_node_event(n.disposed, n.syncing, n.listener, PressIn)
            }
            emit_node_event(
              n.disposed,
              n.syncing,
              n.listener,
              PointerDown(x_dp, y_dp, t_ms),
            )
            if n.pan_enabled {
              let rec = @UiHostCore.PanRecognizer::new(
                config=@UiHostCore.PanConfig::make(
                  threshold=n.pan_threshold,
                  axis=n.pan_axis,
                  capture=n.pan_capture,
                  cancelable=n.pan_cancelable,
                ),
              )
              n.pan_recognizer = Some(rec)
              match rec.on_down(x_dp, y_dp, t_ms) {
                Some((phase, g)) =>
                  emit_node_event(
                    n.disposed,
                    n.syncing,
                    n.listener,
                    Pan(phase, g),
                  )
                None => ()
              }
            }
            // Pull-to-refresh start tracking on Scroll containers
            match n.widget {
              AScroll(_, _, _, _, _) => {
                n.pull_start_y = Some(y_dp)
                n.pull_triggered = false
              }
              _ => ()
            }
          } else if action == @AndroidView.MotionEvent_ACTION_MOVE {
            emit_node_event(
              n.disposed,
              n.syncing,
              n.listener,
              PointerMove(x_dp, y_dp, t_ms),
            )
            match n.pan_recognizer {
              Some(rec) => {
                let was_claimed = rec.is_claimed()
                match rec.on_move(x_dp, y_dp, t_ms) {
                  Some((phase, g)) => {
                    if !was_claimed && rec.is_claimed() {
                      if is_pressable && n.pressed {
                        n.pressed = false
                        self.apply_background(n)
                        AndroidSurface::apply_opacity(n)
                        emit_node_event(
                          n.disposed,
                          n.syncing,
                          n.listener,
                          PressOut,
                        )
                      }
                      outer.set_pressed(false)
                    }
                    emit_node_event(
                      n.disposed,
                      n.syncing,
                      n.listener,
                      Pan(phase, g),
                    )
                  }
                  None => ()
                }
                if n.pan_capture && rec.is_claimed() {
                  consume_touch = true
                }
              }
              None => ()
            }
            match (n.widget, n.pull_start_y) {
              (AScroll(_, sv, _, _, is_h), Some(start_y)) =>
                if !is_h.val && !n.pull_triggered && y_dp - start_y >= 72.0 {
                  ignore(sv)
                  for cid in n.children {
                    match self.nodes.get(cid) {
                      Some(child) =>
                        match child.widget {
                          ARefresh(_) => {
                            n.pull_triggered = true
                            emit_node_event(
                              child.disposed,
                              child.syncing,
                              child.listener,
                              Refresh,
                            )
                          }
                          _ => ()
                        }
                      None => ()
                    }
                  }
                }
              _ => ()
            }
          } else if action == @AndroidView.MotionEvent_ACTION_UP {
            if is_pressable && n.pressed {
              n.pressed = false
              self.apply_background(n)
              AndroidSurface::apply_opacity(n)
              emit_node_event(n.disposed, n.syncing, n.listener, PressOut)
            }
            emit_node_event(
              n.disposed,
              n.syncing,
              n.listener,
              PointerUp(x_dp, y_dp, t_ms),
            )
            let mut pan_was_claimed = false
            match n.pan_recognizer {
              Some(rec) => {
                pan_was_claimed = rec.is_claimed()
                match rec.on_up(x_dp, y_dp, t_ms) {
                  Some((phase, g)) =>
                    emit_node_event(
                      n.disposed,
                      n.syncing,
                      n.listener,
                      Pan(phase, g),
                    )
                  None => ()
                }
                n.pan_recognizer = None
              }
              None => ()
            }
            if pan_was_claimed {
              outer.set_pressed(false)
              consume_touch = true
            }
            n.pull_start_y = None
            n.pull_triggered = false
          } else if action == @AndroidView.MotionEvent_ACTION_CANCEL {
            if is_pressable && n.pressed {
              n.pressed = false
              self.apply_background(n)
              AndroidSurface::apply_opacity(n)
              emit_node_event(n.disposed, n.syncing, n.listener, PressOut)
            }
            outer.set_pressed(false)
            emit_node_event(n.disposed, n.syncing, n.listener, PointerCancel)
            match n.pan_recognizer {
              Some(rec) => {
                match rec.cancel() {
                  Some((phase, g)) =>
                    emit_node_event(
                      n.disposed,
                      n.syncing,
                      n.listener,
                      Pan(phase, g),
                    )
                  None => ()
                }
                n.pan_recognizer = None
              }
              None => ()
            }
            n.pull_start_y = None
            n.pull_triggered = false
          }
          // Return false so Android click/scroll/focus handling still proceeds
          // unless pan explicitly captured or claimed the gesture (suppressing click).
          consume_touch
        }
        _ => false
      }
    })
    outer.set_on_touch_listener(listener)
  } catch {
    _ => ()
  }
}

///|
fn AndroidSurface::sync_tracked_listeners(
  self : AndroidSurface,
  node : AndroidNode,
) -> Unit {
  if self.closed || node.disposed.val {
    return
  }
  let want_hover = node.hover_enabled ||
    (node.tracked_states & @UiHostCore.TRACKED_STATE_HOVERED) != 0U
  let want_focus = (node.tracked_states & @UiHostCore.TRACKED_STATE_FOCUSED) !=
    0U
  let disp = node.disposed
  let sync = node.syncing
  let lis = node.listener
  let outer = node.outer_view()
  if want_hover && !node.hover_bound {
    node.hover_bound = true
    try {
      let hl = @AndroidView.View_OnHoverListener::implement(fn(_v, ev_opt) {
        match ev_opt {
          Some(ev) => {
            let act = ev.action_masked()
            if act == @AndroidView.MotionEvent_ACTION_HOVER_ENTER {
              emit_node_event(disp, sync, lis, Hover(true))
              true
            } else if act == @AndroidView.MotionEvent_ACTION_HOVER_EXIT {
              emit_node_event(disp, sync, lis, Hover(false))
              true
            } else {
              false
            }
          }
          None => false
        }
      })
      outer.set_on_hover_listener(hl)
    } catch {
      _ => ()
    }
  }
  if want_focus && !node.focus_bound {
    node.focus_bound = true
    try {
      let fl = @AndroidView.View_OnFocusChangeListener::implement(fn(
        _v,
        has_focus,
      ) {
        emit_node_event(disp, sync, lis, Focus(has_focus))
      })
      outer.set_on_focus_change_listener(fl)
    } catch {
      _ => ()
    }
  }
}

///|
fn AndroidSurface::set_tracked_states(
  self : AndroidSurface,
  id : Int32,
  mask : UInt32,
) -> Unit {
  match self.nodes.get(id) {
    Some(node) =>
      if node.tracked_states != mask {
        node.tracked_states = mask
        with_jni_frame(fn() { self.sync_tracked_listeners(node) })
      }
    None => ()
  }
}
