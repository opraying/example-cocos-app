///|
/// Android motion: `@HostMotionSampler.PresentationMotion` sampled on
/// the Choreographer vsync (`post_vsync_frame`) and written to `@HostAndroid.AndroidSurface`'s
/// presentation layer: `View.setAlpha`, translation / rotation / scale, `LayoutParams` and a `GradientDrawable`; retiring views are disabled; the accessibility reduce-motion state snaps.
///
/// Mount via `@UiAndroid.mount_window(..., motion=true)`, or attach in the `setup`
/// hook (`ignore(@HostMotionAndroid.AndroidMotion::attach(s))`) so the ops exist before
/// `host_ops()` is captured.

///|
pub type AndroidMotion = @HostMotionSampler.PresentationMotion

///|
pub type AndroidMotionTarget = @HostMotionSampler.PresentationTarget

///|
pub type AndroidMotionStats = @HostMotionSampler.PresentationMotionStats

///|
/// `AndroidMotionTarget` writing to `surface`'s presentation layer.
pub fn surface_target(
  surface : @HostAndroid.AndroidSurface,
) -> AndroidMotionTarget {
  @HostMotionSampler.presentation_target(surface)
}
