///|
/// Browser DOM UI Motion compositor bridge (`DomMotion`) implementing
/// `@HostDriverCore.HostMotionOps[Int32]` over `@MotionWaapi.WaapiBackend`
/// (`opraying/ui-native/UiMotionDom`, `js` target, zero raw `extern "js"`).
///
/// Mount via `@HostDom.mount(doc, container, app, props, setup=fn(s) {
///   ignore(@UiMotionDom.DomMotion::attach(s))
/// })`.

///|
/// Telemetry counters recorded by `DomMotion`.
#derive(Eq, Debug)
pub(all) struct DomMotionStats {
  frame_anims : Int32
  visual_anims : Int32
  enter_anims : Int32
  retire_anims : Int32
}

///|
pub impl Show for DomMotionStats with fn output(self, logger) {
  logger.write_string(
    "DomMotionStats(frame=\{self.frame_anims}, visual=\{self.visual_anims}, enter=\{self.enter_anims}, retire=\{self.retire_anims})",
  )
}

///|
/// Live Web Animations API `MotionOps[Int32]` bridge bound to a `DomNativeSurface`.
pub struct DomMotion {
  backend : @MotionWaapi.WaapiBackend
  priv resolve_element : (Int32, @MotionLower.Channel) -> @Dom.Element?
  priv resolve_frame : ((Int32) -> @Taffy.Rect?)?
  priv mut frame_anims : Int32
  priv mut visual_anims : Int32
  priv mut enter_anims : Int32
  priv mut retire_anims : Int32
}

///|
/// Construct a `DomMotion` with a custom element resolver (useful for headless
/// tests and custom DOM containers).
pub fn DomMotion::new(
  resolve_element : (Int32, @MotionLower.Channel) -> @Dom.Element?,
  resolve_frame? : (Int32) -> @Taffy.Rect?,
) -> DomMotion {
  let resolve_rect = match resolve_frame {
    Some(f) =>
      Some(fn(id) {
        match f(id) {
          Some(r) => Some((r.x, r.y, r.w, r.h))
          None => None
        }
      })
    None => None
  }
  let backend = match resolve_rect {
    Some(rf) => @MotionWaapi.WaapiBackend::new(resolve_element, resolve_rect=rf)
    None => @MotionWaapi.WaapiBackend::new(resolve_element)
  }
  {
    backend,
    resolve_element,
    resolve_frame,
    frame_anims: 0,
    visual_anims: 0,
    enter_anims: 0,
    retire_anims: 0,
  }
}

///|
/// Set the WAAPI playback rate multiplier (e.g. `0.35` for Slow-Mo inspection)
/// for all active and future animations driven by `self`.
pub fn DomMotion::set_playback_rate(self : DomMotion, rate : Double) -> Unit {
  self.backend.set_playback_rate(rate)
}

///|
/// Read the current WAAPI playback rate multiplier on `self`.
pub fn DomMotion::playback_rate(self : DomMotion) -> Double {
  self.backend.playback_rate()
}

///|
/// Detach a retiring DOM element from normal Flexbox flow by locking it at its
/// current viewport rect (`position: fixed`), so siblings can immediately reflow
/// and FLIP into the vacated space while the exit animation plays out.
/// Safe no-op in headless Node/Bun environments where DOM geometry is absent.
fn DomMotion::lock_retiring_element(self : DomMotion, node_id : Int32) -> Unit {
  guard (self.resolve_element)(node_id, Position) is Some(el) else { return }
  let rect_opt : (Double, Double, Double, Double)? = try {
    let r = el.get_bounding_client_rect()
    Some((r.x(), r.y(), r.width(), r.height()))
  } catch {
    _ => None
  }
  guard rect_opt is Some((x, y, w, h)) else { return }
  if w <= 0.0 && h <= 0.0 {
    return
  }
  el.set_style_property("position", "fixed")
  el.set_style_property("left", "\{x}px")
  el.set_style_property("top", "\{y}px")
  el.set_style_property("width", "\{w}px")
  el.set_style_property("height", "\{h}px")
  el.set_style_property("margin", "0px")
  el.set_style_property("box-sizing", "border-box")
  el.set_style_property("pointer-events", "none")
  el.set_style_property("z-index", "0")
}

///|
/// Attach a WAAPI `DomMotion` compositor driver to `surface`, registering
/// `MotionOps[Int32]` via `surface.set_motion_ops(...)`.
pub fn DomMotion::attach(surface : @HostDom.DomNativeSurface) -> DomMotion {
  let host = DomMotion::new(fn(id, _ch) { surface.element_of(id) })
  surface.set_motion_ops(Some(host.motion_ops()))
  host
}

///|
/// Convert `@UiHostCore.AnimTransition` into `@MotionCurve.Curve`.
pub fn curve_of_transition(
  tr : @UiHostCore.AnimTransition,
) -> @MotionCurve.Curve {
  @HostMotionCommon.curve_of_transition(tr)
}

///|
fn DomMotion::node_size(self : DomMotion, node_id : Int32) -> (Double, Double) {
  match self.backend.presentation_rect(node_id) {
    Some((_, _, w, h)) => (w, h)
    None =>
      match self.resolve_frame {
        Some(f) =>
          match f(node_id) {
            Some(r) => (r.w, r.h)
            None => (0.0, 0.0)
          }
        None => (0.0, 0.0)
      }
  }
}

///|
/// Snapshot cumulative compositor delegation counters on `self`.
pub fn DomMotion::stats(self : DomMotion) -> DomMotionStats {
  {
    frame_anims: self.frame_anims,
    visual_anims: self.visual_anims,
    enter_anims: self.enter_anims,
    retire_anims: self.retire_anims,
  }
}

///|
/// Build the `@HostDriverCore.HostMotionOps[Int32]` vtable backed by `self`.
pub fn DomMotion::motion_ops(
  self : DomMotion,
) -> @HostDriverCore.HostMotionOps[Int32] {
  @HostDriverCore.HostMotionOps::make(
    animate_frame=fn(node_id, from_rect, to_rect, tr) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let changes = @HostMotionCommon.build_dom_flip_changes(
        from_rect,
        to_rect,
        curve,
        epsilon=0.5,
      )
      if !changes.is_empty() {
        self.frame_anims += 1
        self.backend.apply(node_id, changes)
      }
    },
    animate_visuals=fn(node_id, prev_vis, next_vis, patch, tr) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let changes = @HostMotionCommon.build_visual_changes(
        prev_vis,
        next_vis,
        patch,
        curve,
        fn() { self.node_size(node_id) },
      )
      if !changes.is_empty() {
        self.visual_anims += 1
        self.backend.apply(node_id, changes)
      }
    },
    animate_presence_enter=fn(node_id, effect, tr) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      if (self.resolve_element)(node_id, Opacity) is Some(el) {
        el.remove_attribute("inert") catch {
          _ => ()
        }
        el.remove_attribute("data-closed") catch {
          _ => ()
        }
        el.remove_attribute("data-ending-style") catch {
          _ => ()
        }
        el.set_attribute("data-open", "") catch {
          _ => ()
        }
        el.set_attribute("data-starting-style", "") catch {
          _ => ()
        }
        if @JsRuntime.has_animation_frame() {
          ignore(
            @JsRuntime.request_animation_frame(fn(_ts) {
              el.remove_attribute("data-starting-style") catch {
                _ => ()
              }
            }) catch {
              _ => 0
            },
          )
        } else {
          el.remove_attribute("data-starting-style") catch {
            _ => ()
          }
        }
      }
      // CSS DOM transform-origin defaults to 50% 50% (centered anchor), so pass
      // (0.0, 0.0) to avoid forced getBoundingClientRect reflows and off-center tx shifts.
      let changes = @HostMotionCommon.build_presence_changes(
        0.0, 0.0, effect, curve, true,
      )
      if !changes.is_empty() {
        self.enter_anims += 1
        self.backend.apply(node_id, changes)
      }
    },
    retire_node=fn(node_id, effect, tr, finalize) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return false
      }
      let changes = @HostMotionCommon.build_presence_changes(
        0.0, 0.0, effect, curve, false,
      )
      if changes.is_empty() {
        return false
      }
      self.retire_anims += 1
      if (self.resolve_element)(node_id, Opacity) is Some(el) {
        el.remove_attribute("data-open") catch {
          _ => ()
        }
        el.remove_attribute("data-starting-style") catch {
          _ => ()
        }
        el.set_attribute("data-closed", "") catch {
          _ => ()
        }
        el.set_attribute("data-ending-style", "") catch {
          _ => ()
        }
        el.set_attribute("inert", "") catch {
          _ => ()
        }
      }
      self.lock_retiring_element(node_id)
      let invoked : Ref[Bool] = { val: false, }
      let accepted = self.backend.retire(node_id, changes, fn() {
        if !invoked.val {
          invoked.val = true
          finalize()
        }
      })
      // In headless Node/Bun where WAAPI is unavailable, WaapiBackend::retire
      // invokes finalize() synchronously once; return true when already invoked
      // so UiNativeReconciler never double-calls finalize().
      accepted || invoked.val
    },
    presentation_frame=fn(node_id) {
      match self.backend.presentation_rect(node_id) {
        Some((x, y, w, h)) => Some(@Taffy.Rect::new(x~, y~, w~, h~))
        None =>
          match self.resolve_frame {
            Some(f) => f(node_id)
            None => None
          }
      }
    },
    cancel_node=fn(node_id) {
      if (self.resolve_element)(node_id, AffineTransform) is Some(el) {
        el.set_style_property("animation", "")
      }
      self.backend.cancel(node_id)
    },
    sync_keyframe_animation=fn(node_id, raw_anim) {
      guard (self.resolve_element)(node_id, AffineTransform) is Some(el) else {
        return
      }
      match @HostMotionCommon.parse_tailwind_keyframe(raw_anim) {
        Some(_) =>
          match raw_anim {
            Some(css) => el.set_style_property("animation", css)
            None => el.set_style_property("animation", "")
          }
        None => el.set_style_property("animation", "")
      }
    },
  )
}
