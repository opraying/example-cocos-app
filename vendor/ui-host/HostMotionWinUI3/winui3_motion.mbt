///|
/// WinUI3 motion: `@HostMotionSampler.PresentationMotion` sampled on
/// the WinUI frame clock (`CompositionTarget.Rendering`) and written to `@HostWinUI3.WinUI3Surface`'s
/// presentation layer: `UIElement.Opacity`, the composition-backed `UIElement.TransformMatrix`, `FrameworkElement.Width` / `Height` and `Border` / `Control` paint; Windows "Animation effects" off snaps.
///
/// Mount via `@UiWinUI3.mount_window(..., motion=true)`, or attach in the `setup`
/// hook (`ignore(@HostMotionWinUI3.WinUI3Motion::attach(s))`) so the ops exist before
/// `host_ops()` is captured.

///|
pub type WinUI3Motion = @HostMotionSampler.PresentationMotion

///|
pub type WinUI3MotionTarget = @HostMotionSampler.PresentationTarget

///|
pub type WinUI3MotionStats = @HostMotionSampler.PresentationMotionStats

///|
/// `WinUI3MotionTarget` writing to `surface`'s presentation layer.
pub fn surface_target(
  surface : @HostWinUI3.WinUI3Surface,
) -> WinUI3MotionTarget {
  @HostMotionSampler.presentation_target(surface)
}
