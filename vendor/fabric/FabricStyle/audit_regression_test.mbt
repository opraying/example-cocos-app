///|
/// Audit regressions: transition stale-target and cache viewport keying.

///|
fn audit_vis(opacity : Double, font_size : Double) -> @FabricStyle.NodeVisuals {
  {
    ..@FabricStyle.NodeVisuals::default(),
    view: { ..@FabricStyle.ViewVisuals::default(), opacity, },
    text: { ..@FabricStyle.TextVisuals::default(), font_size, },
    transition: Some(@TailwindTokens.TransitionSpec::new(duration_ms=100.0)),
    transition_timing: Some("linear"),
  }
}

///|
test "audit: TransitionTracker retarget with same animatable target keeps non-animatable change" {
  let tracker = @FabricStyle.TransitionTracker::new()
  ignore(
    tracker.sync_target(1, Some(audit_vis(0.0, 14.0)), audit_vis(1.0, 14.0)),
  )
  ignore(tracker.step(50.0))
  // Same animatable target (opacity 1.0) but font_size changed 14 -> 20.
  let mid = tracker.sync_target(
    1,
    Some(audit_vis(1.0, 14.0)),
    audit_vis(1.0, 20.0),
  )
  assert_true((mid.view.opacity - 0.5).abs() < 1.0e-9)
  assert_eq(mid.text.font_size, 20.0)
  let updates = tracker.step(100.0)
  assert_eq(updates.length(), 1)
  assert_eq(updates[0].1.view.opacity, 1.0)
  assert_eq(updates[0].1.text.font_size, 20.0)
}

///|
test "audit: StyleEngine cache key separates fractional viewport widths across md breakpoint" {
  let engine = @FabricStyle.StyleEngine::new()
  let inline = @FabricStyle.StylePatch::empty()
  let above : @FabricStyle.InheritedContext = {
    ..@FabricStyle.InheritedContext::default(),
    viewport_w: 768.4,
  }
  let below : @FabricStyle.InheritedContext = {
    ..@FabricStyle.InheritedContext::default(),
    viewport_w: 767.6,
  }
  let r_above = engine.resolve(
    class_str="md:p-4",
    inline_patch=inline,
    inherited=above,
  )
  assert_eq(r_above.layout.padding.top, 16.0)
  let r_below = engine.resolve(
    class_str="md:p-4",
    inline_patch=inline,
    inherited=below,
  )
  assert_eq(r_below.layout.padding.top, 0.0)
  // And the reverse order on a fresh engine must agree.
  let engine2 = @FabricStyle.StyleEngine::new()
  let r_below2 = engine2.resolve(
    class_str="md:p-4",
    inline_patch=inline,
    inherited=below,
  )
  assert_eq(r_below2.layout.padding.top, 0.0)
  let r_above2 = engine2.resolve(
    class_str="md:p-4",
    inline_patch=inline,
    inherited=above,
  )
  assert_eq(r_above2.layout.padding.top, 16.0)
}
