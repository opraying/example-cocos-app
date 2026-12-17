/// - **Overlay**: animation-builders — Re-exports pure animation primitives from `@UiHostCore` and keeps `@Ui.ViewNode`/`@Ui.IssuedCmd` animation helpers.

///|
pub using @UiHostCore {
  type Easing,
  type Extrapolate,
  type AnimTransition,
  type AnimValue,
  type LayoutAnimationConfig,
  type PresenceEffect,
  spring_settle_ms,
  interpolate,
  anim_immediate,
  anim_timing,
  anim_spring,
  spring_velocity_for_delta,
  anim_spring_with_velocity,
  on_animation_wakeup,
  has_active_animations,
  advance_animations_ms,
  with_animation,
  take_pending_animation,
}

///|
/// Set static `opacity` (`0.0` .. `1.0`) on a `ViewNode`.
pub fn[Msg, R] with_opacity(
  node : @Ui.ViewNode[Msg, R],
  opacity : Double,
) -> @Ui.ViewNode[Msg, R] {
  with_props_and_events(node, [("opacity", @Ui.PropValue::Num(opacity))], [])
}

///|
/// Set static 2D transform properties (`translate_x`, `translate_y`, `scale`, `scale_x`, `scale_y`) on a `ViewNode`.
pub fn[Msg, R] with_transform(
  node : @Ui.ViewNode[Msg, R],
  translate_x? : Double,
  translate_y? : Double,
  scale? : Double,
  scale_x? : Double,
  scale_y? : Double,
) -> @Ui.ViewNode[Msg, R] {
  let extra : Array[(String, @Ui.PropValue)] = []
  match translate_x {
    Some(v) => extra.push(("translate_x", @Ui.PropValue::Num(v)))
    Option::None => ()
  }
  match translate_y {
    Some(v) => extra.push(("translate_y", @Ui.PropValue::Num(v)))
    Option::None => ()
  }
  match scale {
    Some(v) => {
      extra.push(("scale_x", @Ui.PropValue::Num(v)))
      extra.push(("scale_y", @Ui.PropValue::Num(v)))
    }
    Option::None => ()
  }
  match scale_x {
    Some(v) => extra.push(("scale_x", @Ui.PropValue::Num(v)))
    Option::None => ()
  }
  match scale_y {
    Some(v) => extra.push(("scale_y", @Ui.PropValue::Num(v)))
    Option::None => ()
  }
  if extra.is_empty() {
    node
  } else {
    with_props_and_events(node, extra, [])
  }
}

///|
/// Bind a reactive `opacity` thunk (`() -> Double`) directly onto `node` for O(1) animated updates.
pub fn[Msg, R] bind_opacity(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_num_prop(node, "opacity", compute)
}

///|
/// Bind a reactive `translate_x` thunk (`() -> Double`) directly onto `node` for O(1) animated updates.
pub fn[Msg, R] bind_translate_x(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_num_prop(node, "translate_x", compute)
}

///|
/// Bind a reactive `translate_y` thunk (`() -> Double`) directly onto `node` for O(1) animated updates.
pub fn[Msg, R] bind_translate_y(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_num_prop(node, "translate_y", compute)
}

///|
/// Bind a reactive `scale_x` thunk (`() -> Double`) directly onto `node`.
pub fn[Msg, R] bind_scale_x(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_num_prop(node, "scale_x", compute)
}

///|
/// Bind a reactive `scale_y` thunk (`() -> Double`) directly onto `node`.
pub fn[Msg, R] bind_scale_y(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_num_prop(node, "scale_y", compute)
}

///|
/// Bind a reactive uniform `scale` (`scale_x` and `scale_y`) thunk (`() -> Double`) directly onto `node`.
pub fn[Msg, R] bind_scale(
  node : @Ui.ViewNode[Msg, R],
  compute : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  with_dyn_num_props(node, [("scale_x", compute), ("scale_y", compute)])
}

///|
/// Bind reactive `opacity` and/or `transform` getters onto `node` in one call.
pub fn[Msg, R] bind_anim_style(
  node : @Ui.ViewNode[Msg, R],
  opacity? : () -> Double,
  translate_x? : () -> Double,
  translate_y? : () -> Double,
  scale? : () -> Double,
  scale_x? : () -> Double,
  scale_y? : () -> Double,
) -> @Ui.ViewNode[Msg, R] {
  let bindings : Array[(String, () -> Double)] = []
  match opacity {
    Some(f) => bindings.push(("opacity", f))
    Option::None => ()
  }
  match translate_x {
    Some(f) => bindings.push(("translate_x", f))
    Option::None => ()
  }
  match translate_y {
    Some(f) => bindings.push(("translate_y", f))
    Option::None => ()
  }
  match scale {
    Some(f) => {
      bindings.push(("scale_x", f))
      bindings.push(("scale_y", f))
    }
    Option::None => ()
  }
  match scale_x {
    Some(f) => bindings.push(("scale_x", f))
    Option::None => ()
  }
  match scale_y {
    Some(f) => bindings.push(("scale_y", f))
    Option::None => ()
  }
  with_dyn_num_props(node, bindings)
}

///|
/// Issue a pure TEA command arming `LayoutAnimation` for the next layout pass.
pub fn[Msg, R] configure_next_layout_animation(
  config : LayoutAnimationConfig,
) -> @Ui.IssuedCmd[Msg, R] {
  @Ui.IssuedCmd::host_effect(kind="layout_animation", arg=config.encode())
}

///|
/// Issue a pure TEA command arming `transition` for the next commit pass
/// (covers both layout frames and visual updates).
pub fn[Msg, R] configure_next_animation(
  transition : AnimTransition,
) -> @Ui.IssuedCmd[Msg, R] {
  @Ui.IssuedCmd::host_effect(kind="motion_transaction", arg=transition.encode())
}

///|
fn[Msg, R] with_motion_props(
  node : @Ui.ViewNode[Msg, R],
  props : ArrayView[(String, @Ui.PropValue)],
) -> @Ui.ViewNode[Msg, R] {
  match node.to_vnode() {
    Element(..) => with_props_and_events(node, props, [])
    Child(cm) => {
      let mut b : @Ui.ViewBuilder[Msg, R] = @Ui.ViewBuilder::make("ui:vstack").prop_str(
        "class", "flex flex-col min-w-0",
      )
      if !cm.key.is_empty() {
        b = b.key(cm.key)
      }
      for pair in props {
        b = apply_prop_pair(b, pair.0, pair.1)
      }
      b.children([node])
    }
    _ => with_props_and_events(node, props, [])
  }
}

///|
/// Attach a view-level animation curve to `node` (takes precedence over
/// transaction animations; pass `Immediate` to explicitly disable animation on
/// this node even inside `with_animation`). Calling with `layout=true` also
/// animates the node's layout frame whenever it moves or resizes.
pub fn[Msg, R] with_motion(
  node : @Ui.ViewNode[Msg, R],
  transition : AnimTransition,
  layout~ : Bool = true,
) -> @Ui.ViewNode[Msg, R] {
  with_motion_props(node, [
    ("__motion_transition", Str(transition.encode())),
    ("__motion_layout", Bool(layout)),
  ])
}

///|
/// Attach enter and/or exit presence transitions to a conditionally rendered or
/// keyed `node` (e.g. `Fade`, `Grow(scale=0.92)`, `Pop(scale=0.85)`).
pub fn[Msg, R] with_presence(
  node : @Ui.ViewNode[Msg, R],
  enter~ : PresenceEffect = Fade,
  exit~ : PresenceEffect = Fade,
  transition? : AnimTransition,
) -> @Ui.ViewNode[Msg, R] {
  let props : Array[(String, @Ui.PropValue)] = [
    ("__presence_enter", Str(enter.encode())),
    ("__presence_exit", Str(exit.encode())),
  ]
  match transition {
    Some(tr) => props.push(("__presence_transition", Str(tr.encode())))
    Option::None => ()
  }
  with_motion_props(node, props)
}

///|
/// Link two conditionally rendered views (such as an active tab capsule) by
/// `group_id` so a newly mounted node smoothly slides/resizes from the
/// retiring node's on-screen presentation frame.
pub fn[Msg, R] with_matched_geometry(
  node : @Ui.ViewNode[Msg, R],
  group_id : String,
  transition? : AnimTransition,
) -> @Ui.ViewNode[Msg, R] {
  let props : Array[(String, @Ui.PropValue)] = [
    ("__matched_geometry", Str(group_id)),
  ]
  match transition {
    Some(tr) => props.push(("__matched_transition", Str(tr.encode())))
    Option::None => ()
  }
  with_motion_props(node, props)
}
