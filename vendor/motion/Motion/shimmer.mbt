///|
/// Native skeleton shimmer: a clipped bar whose child is a light band that
/// loops forever on `position`. Lowered as a Plan channel (Core Animation
/// keyframes), so the sweep keeps moving through a main-thread stall —
/// unlike shader nodes, which freeze when the app stops ticking.
///
/// Bars that share the same `duration` and start on the autoplay timeline
/// stay phase-locked to the scene clock (Face A). Declarative per-track
/// `since:` for Face B / cell recycle is still a gap (see DESIGN roadmap).

///|
/// Adds a rounded skeleton bar at `at` and starts its light sweep.
/// Returns the bar (the clipped host). `band` defaults to about half the
/// bar width (at least 48 pt).
pub fn Builder::shimmer_bar(
  self : Builder,
  size~ : (Double, Double),
  at~ : (Double, Double),
  radius~ : Double = 8.0,
  name? : String,
  parent? : Node,
  fill~ : Paint = solid(0x2C2C2E),
  highlight~ : Color = hex(0xFFFFFF, alpha=0.55),
  duration~ : Double = 1.6,
  band~ : Double = 0.0,
) -> Node {
  let (w, h) = size
  let band_w = if band > 0.0 { band } else { (w * 0.45).max(48.0) }
  let bar_name = match name {
    Some(n) => n
    None => "shimmer"
  }
  let bar = match parent {
    Some(p) =>
      self.rect(
        name=bar_name,
        parent=p,
        size=(w, h),
        radius~,
        at~,
        fill~,
        clip=true,
      )
    None =>
      self.rect(name=bar_name, size=(w, h), radius~, at~, fill~, clip=true)
  }
  let clear = Color::rgba(highlight.r, highlight.g, highlight.b, a=0.0)
  let beam_fill = linear(
    [(0.0, clear), (0.5, highlight), (1.0, clear)],
    start=(0.0, 0.5),
    end=(1.0, 0.5),
  )
  // Parent local space is the bar's box; child `position` is the child's
  // anchor in that box. Sweep the band's centre from past the left edge to
  // past the right edge.
  let y = h / 2.0
  let x0 = -band_w / 2.0
  let x1 = w + band_w / 2.0
  let beam = self.rect(
    name="\{bar_name}.beam",
    parent=bar,
    size=(band_w, h),
    at=(x0, y),
    fill=beam_fill,
  )
  self.play(
    beam.position.to((x1, y), from=(x0, y), dur=duration, ease=Out).repeat(),
  )
  bar
}
