///|
/// A host surface that can show a sampled presentation over its model tree
/// without relayout: the contract a frame-sampled motion driver
/// (`HostMotionSampler.PresentationMotion`) writes through. Every value is
/// node-local; `None` restores the model value.
pub(open) trait PresentationHost {
  /// Model frame `(x, y, w, h)` in parent coordinates.
  fn model_frame_of(Self, Int32) -> (Double, Double, Double, Double)?
  fn set_presentation_opacity(Self, Int32, Double?) -> Unit
  /// 2D affine `(a, b, c, d, e, f)`, top-left origin.
  fn set_presentation_transform(
    Self,
    Int32,
    (Double, Double, Double, Double, Double, Double)?,
  ) -> Unit
  fn set_presentation_size(Self, Int32, (Double, Double)?) -> Unit
  /// Background rgba, corner radius, border width, border rgba (`0..1`);
  /// `None` leaves that part of the paint as it is.
  fn set_presentation_paint_parts(
    Self,
    Int32,
    (Double, Double, Double, Double)?,
    Double?,
    Double?,
    (Double, Double, Double, Double)?,
  ) -> Unit
  fn reset_presentation_paint(Self, Int32) -> Unit
  /// `false` while a node retires: it stops hit testing.
  fn set_presentation_interactive(Self, Int32, Bool) -> Unit
  /// Run the callback on the next frame (milliseconds timestamp).
  fn request_frame(Self, (Double) -> Unit) -> Unit
  fn reduce_motion(Self) -> Bool
  fn set_motion_ops(Self, HostMotionOps[Int32]?) -> Unit
}
