///|
/// AppKit UI Motion compositor bridge (`AppKitMotion`) implementing
/// `@HostDriverCore.HostMotionOps[Int32]` over `@MotionCa.CABackend`.
///
/// Mount via `@HostAppKit.mount_window(window, app, props, setup=fn(s) {
///   ignore(@UiMotionAppKit.AppKitMotion::attach(s))
/// })`. Once attached, `UiNativeReconciler` writes instant final model values
/// and delegates layout FLIP residuals, Tailwind/transaction visual transitions,
/// `matched_geometry`, and delayed `retire` subtrees directly to Core Animation
/// with 0 main-thread `advance_frame` ticks.

///|
/// Telemetry counters recorded by `AppKitMotion` (used by `--verify-motion` and E2E tests).
#derive(Eq, Debug)
pub(all) struct MotionStats {
  frame_anims : Int32
  visual_anims : Int32
  enter_anims : Int32
  retire_anims : Int32
}

///|
pub impl Show for MotionStats with fn output(self, logger) {
  logger.write_string(
    "MotionStats(frame=\{self.frame_anims}, visual=\{self.visual_anims}, enter=\{self.enter_anims}, retire=\{self.retire_anims})",
  )
}

///|
/// Live Core Animation `MotionOps[Int32]` bridge bound to an `AppKitSurface`.
pub struct AppKitMotion {
  surface : @HostAppKit.AppKitSurface
  backend : @MotionCa.CABackend
  priv mirror_backend : @MotionCa.CABackend
  priv mirror_layers : Map[Int32, @QuartzCore.CALayer]
  priv mirror_id_by_ptr : Map[Int64, Int32]
  priv mirror_ids_by_node : Map[Int32, Array[Int32]]
  priv active_keyframe_nodes : Map[Int32, Bool]
  priv next_mirror_id : Ref[Int32]
  priv mut mirror_clock_origin : Double?
  priv mut frame_anims : Int32
  priv mut visual_anims : Int32
  priv mut enter_anims : Int32
  priv mut retire_anims : Int32
}

///|
fn resolve_surface_layer(
  surface : @HostAppKit.AppKitSurface,
  node_id : Int32,
  channel : @MotionLower.Channel,
) -> @QuartzCore.CALayer? {
  let target_view = match channel {
    BackgroundColor | CornerRadius | BorderWidth | BorderColor =>
      surface.surface_view_of(node_id)
    _ => surface.view_of(node_id)
  }
  match target_view {
    Some(v) => v.ensure_layer()
    None => None
  }
}

///|
/// Convert `@UiHostCore.AnimTransition` into `@MotionCurve.Curve`.
pub fn curve_of_transition(
  tr : @UiHostCore.AnimTransition,
) -> @MotionCurve.Curve {
  @HostMotionCommon.curve_of_transition(tr)
}

///|
fn view_size_of(
  surface : @HostAppKit.AppKitSurface,
  node_id : Int32,
) -> (Double, Double) {
  match surface.view_of(node_id) {
    Some(v) => {
      let b = v.bounds()
      (b.size.width, b.size.height)
    }
    None => (0.0, 0.0)
  }
}

///|
/// Attach a Core Animation `AppKitMotion` compositor driver to `surface`,
/// registering `MotionOps[Int32]` via `surface.set_motion_ops(...)`.
pub fn AppKitMotion::attach(
  surface : @HostAppKit.AppKitSurface,
  clock_origin? : Double,
) -> AppKitMotion {
  let backend = @MotionCa.CABackend::new(
    fn(id, ch) { resolve_surface_layer(surface, id, ch) },
    clock_origin?,
  )
  let mirror_layers : Map[Int32, @QuartzCore.CALayer] = Map([])
  let mirror_backend = @MotionCa.CABackend::new(
    fn(mid, _ch) { mirror_layers.get(mid) },
    clock_origin?,
  )
  let host : AppKitMotion = {
    surface,
    backend,
    mirror_backend,
    mirror_layers,
    mirror_id_by_ptr: Map([]),
    mirror_ids_by_node: Map([]),
    active_keyframe_nodes: Map([]),
    next_mirror_id: { val: 1, },
    mirror_clock_origin: clock_origin,
    frame_anims: 0,
    visual_anims: 0,
    enter_anims: 0,
    retire_anims: 0,
  }
  host.backend.set_scheduler(Some(ca_schedule_after))
  host.mirror_backend.set_scheduler(Some(ca_schedule_after))
  surface.set_motion_ops(Some(host.motion_ops()))
  host
}

///|
/// Override or clear the frozen test clock origin for both the main backend
/// and auxiliary `Bounds` mirror decoration layers (`None` = live window clock).
pub fn AppKitMotion::set_clock_origin(
  self : AppKitMotion,
  clock_origin : Double?,
) -> Unit {
  self.mirror_clock_origin = clock_origin
  self.backend.set_clock_origin(clock_origin)
  self.mirror_backend.set_clock_origin(clock_origin)
}

///|
/// Set the Core Animation playback speed on the surface's root layer
/// (`1.0` = real time, `0.35` = slow-motion inspection).
pub fn AppKitMotion::set_speed(self : AppKitMotion, speed : Double) -> Unit {
  if self.surface.root_nsview().ensure_layer() is Some(layer) {
    layer.as_camediatiming().set_speed(speed.max(0.0))
  }
}

///|
/// Snapshot the cumulative compositor delegation counters on `self`.
pub fn AppKitMotion::stats(self : AppKitMotion) -> MotionStats {
  {
    frame_anims: self.frame_anims,
    visual_anims: self.visual_anims,
    enter_anims: self.enter_anims,
    retire_anims: self.retire_anims,
  }
}

///|
fn ca_ns(s : String) -> @Foundation.NSString {
  @Foundation.NSString::of(s)
}

///|
fn ca_num(v : Double) -> @Foundation.NSNumber {
  @Foundation.NSNumber::number_with_double(v)
}

///|
fn ca_timing_fn(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
) -> @QuartzCore.CAMediaTimingFunction {
  @QuartzCore.CAMediaTimingFunction::function_with_control_points(
    x1, y1, x2, y2,
  )
}

///|
fn ca_linear_timing() -> @QuartzCore.CAMediaTimingFunction {
  match @QuartzCore.k_ca_media_timing_function_linear() {
    Some(name) => @QuartzCore.CAMediaTimingFunction::function_with_name(name)
    None => ca_timing_fn(0.0, 0.0, 1.0, 1.0)
  }
}

///|
fn apply_tailwind_keyframe_to_layer(
  layer : @QuartzCore.CALayer,
  kind : @HostMotionCommon.TailwindKeyframeKind?,
  clock_origin : Double?,
) -> Unit {
  let anim_key = ca_ns("tw.animate")
  guard kind is Some(k) else {
    layer.remove_animation_for_key(anim_key)
    return
  }
  let bounds = layer.bounds()
  let ap = layer.anchor_point()
  let cx = bounds.size.width * (0.5 - ap.x)
  let cy = bounds.size.height * (0.5 - ap.y)
  let ca_anim : @QuartzCore.CAAnimation = match k {
    Spin =>
      if cx != 0.0 || cy != 0.0 {
        let steps = 24
        let kt_arr : Array[@Foundation.NSNumber] = []
        let tf_arr : Array[@Foundation.NSObject] = []
        let mut i = 0
        while i <= steps {
          let frac = i.to_double() / steps.to_double()
          let theta = 2.0 * @math.PI * frac
          let c = @math.cos(theta)
          let s = @math.sin(theta)
          let t3d : @QuartzCore.CATransform3D = {
            ..@QuartzCore.CATransform3D::identity(),
            m11: c,
            m12: s,
            m21: -s,
            m22: c,
            m41: cx * (1.0 - c) + cy * s,
            m42: cy * (1.0 - c) - cx * s,
          }
          kt_arr.push(ca_num(frac))
          tf_arr.push(
            @QuartzCore.ns_value_value_with_ca_transform3_d(t3d).as_nsobject(),
          )
          i += 1
        }
        let kf = @QuartzCore.CAKeyframeAnimation::animation_with_key_path(
          Some(ca_ns("transform")),
        )
        kf.set_values(Some(@Foundation.NSArray::from_objects(tf_arr)))
        kf.set_key_times(Some(@Foundation.NSArrayOf::from_array(kt_arr)))
        let ca = kf.as_caanimation()
        ca.set_timing_function(Some(ca_linear_timing()))
        let t = ca.as_camediatiming()
        t.set_duration(1.0)
        t.set_repeat_count(1.0e20)
        ca
      } else {
        let basic = @QuartzCore.CABasicAnimation::animation_with_key_path(
          Some(ca_ns("transform.rotation.z")),
        )
        basic.set_from_value(Some(ca_num(0.0).as_nsobject()))
        basic.set_to_value(Some(ca_num(2.0 * @math.PI).as_nsobject()))
        let ca = basic.as_caanimation()
        ca.set_timing_function(Some(ca_linear_timing()))
        let t = ca.as_camediatiming()
        t.set_duration(1.0)
        t.set_repeat_count(1.0e20)
        ca
      }
    Pulse => {
      let kf = @QuartzCore.CAKeyframeAnimation::animation_with_key_path(
        Some(ca_ns("opacity")),
      )
      kf.set_values(
        Some(
          @Foundation.NSArray::from_objects([
            ca_num(1.0).as_nsobject(),
            ca_num(0.5).as_nsobject(),
            ca_num(1.0).as_nsobject(),
          ]),
        ),
      )
      kf.set_key_times(
        Some(
          @Foundation.NSArrayOf::from_array([
            ca_num(0.0),
            ca_num(0.5),
            ca_num(1.0),
          ]),
        ),
      )
      let ease = ca_timing_fn(0.4, 0.0, 0.6, 1.0)
      kf.set_timing_functions(
        Some(@Foundation.NSArrayOf::from_array([ease, ease])),
      )
      let ca = kf.as_caanimation()
      let t = ca.as_camediatiming()
      t.set_duration(2.0)
      t.set_repeat_count(1.0e20)
      ca
    }
    Bounce => {
      let h = layer.bounds().size.height
      let amp = if h > 0.0 { -0.25 * h } else { -6.0 }
      let kf = @QuartzCore.CAKeyframeAnimation::animation_with_key_path(
        Some(ca_ns("transform.translation.y")),
      )
      kf.set_values(
        Some(
          @Foundation.NSArray::from_objects([
            ca_num(amp).as_nsobject(),
            ca_num(0.0).as_nsobject(),
            ca_num(amp).as_nsobject(),
          ]),
        ),
      )
      kf.set_key_times(
        Some(
          @Foundation.NSArrayOf::from_array([
            ca_num(0.0),
            ca_num(0.5),
            ca_num(1.0),
          ]),
        ),
      )
      kf.set_timing_functions(
        Some(
          @Foundation.NSArrayOf::from_array([
            ca_timing_fn(0.8, 0.0, 1.0, 1.0),
            ca_timing_fn(0.0, 0.0, 0.2, 1.0),
          ]),
        ),
      )
      let ca = kf.as_caanimation()
      let t = ca.as_camediatiming()
      t.set_duration(1.0)
      t.set_repeat_count(1.0e20)
      ca
    }
    Ping => {
      let ease = ca_timing_fn(0.0, 0.0, 0.2, 1.0)
      let scale_anim : @QuartzCore.CAAnimation = if cx != 0.0 || cy != 0.0 {
        let mk_scale = fn(sv : Double) -> @Foundation.NSObject {
          let t3d : @QuartzCore.CATransform3D = {
            ..@QuartzCore.CATransform3D::identity(),
            m11: sv,
            m22: sv,
            m41: cx * (1.0 - sv),
            m42: cy * (1.0 - sv),
          }
          @QuartzCore.ns_value_value_with_ca_transform3_d(t3d).as_nsobject()
        }
        let tf = @QuartzCore.CAKeyframeAnimation::animation_with_key_path(
          Some(ca_ns("transform")),
        )
        tf.set_values(
          Some(
            @Foundation.NSArray::from_objects([
              mk_scale(1.0),
              mk_scale(2.0),
              mk_scale(2.0),
            ]),
          ),
        )
        tf.set_key_times(
          Some(
            @Foundation.NSArrayOf::from_array([
              ca_num(0.0),
              ca_num(0.75),
              ca_num(1.0),
            ]),
          ),
        )
        tf.set_timing_functions(
          Some(@Foundation.NSArrayOf::from_array([ease, ca_linear_timing()])),
        )
        tf.as_caanimation()
      } else {
        let scale = @QuartzCore.CAKeyframeAnimation::animation_with_key_path(
          Some(ca_ns("transform.scale")),
        )
        scale.set_values(
          Some(
            @Foundation.NSArray::from_objects([
              ca_num(1.0).as_nsobject(),
              ca_num(2.0).as_nsobject(),
              ca_num(2.0).as_nsobject(),
            ]),
          ),
        )
        scale.set_key_times(
          Some(
            @Foundation.NSArrayOf::from_array([
              ca_num(0.0),
              ca_num(0.75),
              ca_num(1.0),
            ]),
          ),
        )
        scale.set_timing_functions(
          Some(@Foundation.NSArrayOf::from_array([ease, ca_linear_timing()])),
        )
        scale.as_caanimation()
      }
      let op = @QuartzCore.CAKeyframeAnimation::animation_with_key_path(
        Some(ca_ns("opacity")),
      )
      op.set_values(
        Some(
          @Foundation.NSArray::from_objects([
            ca_num(1.0).as_nsobject(),
            ca_num(0.0).as_nsobject(),
            ca_num(0.0).as_nsobject(),
          ]),
        ),
      )
      op.set_key_times(
        Some(
          @Foundation.NSArrayOf::from_array([
            ca_num(0.0),
            ca_num(0.75),
            ca_num(1.0),
          ]),
        ),
      )
      op.set_timing_functions(
        Some(@Foundation.NSArrayOf::from_array([ease, ca_linear_timing()])),
      )
      let grp = @QuartzCore.CAAnimationGroup::animation()
      grp.set_animations(
        Some(
          @Foundation.NSArrayOf::from_array([scale_anim, op.as_caanimation()]),
        ),
      )
      let ca = grp.as_caanimation()
      let t = ca.as_camediatiming()
      t.set_duration(1.0)
      t.set_repeat_count(1.0e20)
      ca
    }
  }
  ca_anim.set_removed_on_completion(false)
  if clock_origin is Some(orig) {
    ca_anim.as_camediatiming().set_begin_time(orig)
  }
  @QuartzCore.CATransaction::without_actions(fn() {
    layer.add_animation(ca_anim, for_key=anim_key)
  })
}

///|
fn upgrade_residual_if_non_additive_active(
  resolve : (@MotionLower.Channel) -> @QuartzCore.CALayer?,
  changes : Array[@MotionUi.Change],
) -> Array[@MotionUi.Change] {
  changes.map(fn(ch) {
    if ch.mode is Residual {
      let kp = ch.channel.key_path(Group)
      match resolve(ch.channel) {
        Some(layer) =>
          if layer.animation_for_key(ca_ns("ui.\{kp}")) is Some(_) {
            { ..ch, mode: FromPresentation, }
          } else {
            ch
          }
        None => ch
      }
    } else {
      ch
    }
  })
}

///|
/// Build the `@HostDriverCore.HostMotionOps[Int32]` vtable backed by `self`.
pub fn AppKitMotion::motion_ops(
  self : AppKitMotion,
) -> @HostDriverCore.HostMotionOps[Int32] {
  @HostDriverCore.HostMotionOps::make(
    animate_frame=fn(node_id, from_rect, to_rect, tr) {
      let curve = curve_of_transition(tr)
      if curve.is_instant() {
        return
      }
      let raw_changes = @HostMotionCommon.build_frame_changes(
        from_rect, to_rect, curve,
      )
      if !raw_changes.is_empty() {
        let changes = upgrade_residual_if_non_additive_active(
          fn(ch) { resolve_surface_layer(self.surface, node_id, ch) },
          raw_changes,
        )
        self.frame_anims += 1
        self.backend.apply(node_id, changes)
        let bounds_changes = raw_changes.filter(fn(ch) { ch.channel is Bounds })
        if !bounds_changes.is_empty() {
          let mirrors = self.surface.bounds_mirror_layers_of(node_id)
          if !mirrors.is_empty() {
            let node_mids = self.mirror_ids_by_node.get(node_id).unwrap_or([])
            for mirror_layer in mirrors {
              let addr = mirror_layer.as_object().raw_ptr().addr()
              let mid = match self.mirror_id_by_ptr.get(addr) {
                Some(existing) => existing
                None => {
                  let id = self.next_mirror_id.val
                  self.next_mirror_id.val = id + 1
                  self.mirror_id_by_ptr[addr] = id
                  id
                }
              }
              self.mirror_layers[mid] = mirror_layer
              if !node_mids.contains(mid) {
                node_mids.push(mid)
              }
              let eff_bounds = upgrade_residual_if_non_additive_active(
                fn(_ch) { Some(mirror_layer) },
                bounds_changes,
              )
              self.mirror_backend.apply(mid, eff_bounds)
            }
            self.mirror_ids_by_node[node_id] = node_mids
          }
        }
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
        fn() { view_size_of(self.surface, node_id) },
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
      let (w, h) = view_size_of(self.surface, node_id)
      let changes = @HostMotionCommon.build_presence_changes(
        w, h, effect, curve, true,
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
      let (w, h) = view_size_of(self.surface, node_id)
      let changes = @HostMotionCommon.build_presence_changes(
        w, h, effect, curve, false,
      )
      if changes.is_empty() {
        return false
      }
      if self.surface.view_of(node_id) is Some(view) {
        ignore(view.set_pointer_events(@AppKit.PointerEvents::None_))
        self.surface.send_to_back(node_id)
      }
      let accepted = self.backend.retire(node_id, changes, finalize)
      if accepted {
        self.retire_anims += 1
      }
      accepted
    },
    presentation_frame=fn(node_id) {
      match self.backend.presentation_rect(node_id) {
        Some((x, y, w, h)) => Some(@Taffy.Rect::new(x~, y~, w~, h~))
        None => None
      }
    },
    cancel_node=fn(node_id) {
      if self.active_keyframe_nodes.contains(node_id) {
        self.active_keyframe_nodes.remove(node_id)
        if resolve_surface_layer(self.surface, node_id, AffineTransform)
          is Some(layer) {
          layer.remove_animation_for_key(ca_ns("tw.animate"))
        }
      }
      if !self.mirror_ids_by_node.is_empty() {
        match self.mirror_ids_by_node.get(node_id) {
          Some(mids) => {
            for mid in mids {
              self.mirror_backend.cancel(mid)
              if self.mirror_layers.get(mid) is Some(ml) {
                self.mirror_id_by_ptr.remove(ml.as_object().raw_ptr().addr())
              }
              self.mirror_layers.remove(mid)
            }
            self.mirror_ids_by_node.remove(node_id)
          }
          None => ()
        }
      }
      self.backend.cancel(node_id)
    },
    sync_keyframe_animation=fn(node_id, raw_anim) {
      let kind = @HostMotionCommon.parse_tailwind_keyframe(raw_anim)
      if kind is None {
        if !self.active_keyframe_nodes.contains(node_id) {
          return
        }
        self.active_keyframe_nodes.remove(node_id)
        if resolve_surface_layer(self.surface, node_id, AffineTransform)
          is Some(layer) {
          layer.remove_animation_for_key(ca_ns("tw.animate"))
        }
        return
      }
      guard resolve_surface_layer(self.surface, node_id, AffineTransform)
        is Some(layer) else {
        return
      }
      self.active_keyframe_nodes[node_id] = true
      apply_tailwind_keyframe_to_layer(layer, kind, self.mirror_clock_origin)
    },
  )
}

///|
/// One-shot main-run-loop timer for `CABackend::set_scheduler`.
fn ca_schedule_after(delay_sec : Double, cb : () -> Unit) -> Unit {
  ignore(
    @Foundation.NSTimer::scheduled_timer_with_time_interval_repeats(
      delay_sec.max(0.0),
      false,
      block=fn(_t) { cb() },
    ),
  )
}
