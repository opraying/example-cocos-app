///|
fn opacity_visuals(
  opacity : Double,
  timing : String?,
) -> @FabricStyle.NodeVisuals {
  {
    ..@FabricStyle.NodeVisuals::default(),
    view: { ..@FabricStyle.ViewVisuals::default(), opacity, },
    transition: Some(@TailwindTokens.TransitionSpec::new(duration_ms=100.0)),
    transition_timing: timing,
  }
}

///|
fn opacity_at_half(timing : String?) -> Double {
  let tracker = @FabricStyle.TransitionTracker::new()
  ignore(
    tracker.sync_target(
      1,
      Some(opacity_visuals(0.0, timing)),
      opacity_visuals(1.0, timing),
    ),
  )
  let updates = tracker.step(50.0)
  updates[0].1.view.opacity
}

///|
test "TransitionTracker consumes ease-* timing" {
  // No ease utility: engine default cubic ease-out, 1 - 0.5^3.
  assert_true((opacity_at_half(None) - 0.875).abs() < 1.0e-9)
  assert_true((opacity_at_half(Some("linear")) - 0.5).abs() < 1.0e-9)
  // ease-in (Tailwind v4): slow start, well under linear at the midpoint.
  let ease_in = opacity_at_half(Some("cubic-bezier(0.4, 0, 1, 1)"))
  assert_true(ease_in < 0.4)
}

///|
test "StyleEngine resolves animate-* into NodeVisuals.animation and visual-only VisualPatch" {
  let engine = @FabricStyle.StyleEngine::new()
  let base = engine.resolve(class_str="w-8 h-8 bg-blue-500")
  assert_eq(base.visuals.animation, None)

  let spin = engine.resolve(class_str="w-8 h-8 bg-blue-500 animate-spin")
  assert_eq(spin.visuals.animation, Some("spin 1s linear infinite"))

  let pulse = engine.resolve(class_str="w-8 h-8 bg-blue-500 animate-pulse")
  assert_eq(
    pulse.visuals.animation,
    Some("pulse 2s cubic-bezier(0.4, 0, 0.6, 1) infinite"),
  )

  let bounce = engine.resolve(class_str="w-8 h-8 bg-blue-500 animate-bounce")
  assert_eq(bounce.visuals.animation, Some("bounce 1s infinite"))

  let ping = engine.resolve(class_str="w-8 h-8 bg-blue-500 animate-ping")
  assert_eq(
    ping.visuals.animation,
    Some("ping 1s cubic-bezier(0, 0, 0.2, 1) infinite"),
  )

  let cleared = engine.resolve(class_str="w-8 h-8 bg-blue-500 animate-none")
  assert_eq(cleared.visuals.animation, Some("none"))

  let (patch, changed) = @FabricStyle.diff_visuals(
    Some(base.visuals),
    spin.visuals,
  )
  assert_true(changed)
  assert_eq(patch.animation, Set(Some("spin 1s linear infinite")))
  assert_false(patch.affects_layout_from(Some(base.visuals)))
  assert_true(patch.is_visual_only_from(Some(base.visuals)))
  assert_true(@FabricStyle.ResolvedNodeStyle::is_visual_only_update(base, spin))

  let (patch_none, changed_none) = @FabricStyle.diff_visuals(
    Some(spin.visuals),
    cleared.visuals,
  )
  assert_true(changed_none)
  assert_eq(patch_none.animation, Set(Some("none")))
  assert_true(patch_none.is_visual_only_from(Some(spin.visuals)))
}
