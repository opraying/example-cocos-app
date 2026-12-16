///|
/// Gtk motion: `@HostMotionSampler.PresentationMotion` sampled on
/// the GTK frame clock (`gtk_widget_add_tick_callback`) and written to `@HostGtk.GtkSurface`'s
/// presentation layer: `gtk_widget_set_opacity`, the `GtkFixed` child transform (a GSK render transform, no relayout), the size request and a per-node CSS rule; retiring widgets drop `can-target`; `GTK_REDUCE_MOTION=1` snaps.
///
/// Mount via `@UiGtk.mount_window(..., motion=true)`, or attach in the `setup`
/// hook (`ignore(@HostMotionGtk.GtkMotion::attach(s))`) so the ops exist before
/// `host_ops()` is captured.

///|
pub type GtkMotion = @HostMotionSampler.PresentationMotion

///|
pub type GtkMotionTarget = @HostMotionSampler.PresentationTarget

///|
pub type GtkMotionStats = @HostMotionSampler.PresentationMotionStats

///|
/// `GtkMotionTarget` writing to `surface`'s presentation layer.
pub fn surface_target(surface : @HostGtk.GtkSurface) -> GtkMotionTarget {
  @HostMotionSampler.presentation_target(surface)
}
