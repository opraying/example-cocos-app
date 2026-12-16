///|
/// How one feature is handled by one playback target.
/// Words match motionir's `Handling`.
pub(all) enum Handling {
  Native
  Baked
  Approximated
  Dropped
}

///|
pub(all) struct FeatureNote {
  feature : String
  handling : Handling
  layer : String
  detail : String
}

///|
pub(all) struct HandlingCounts {
  native : Int32
  baked : Int32
  approximated : Int32
  dropped : Int32
}

///|
/// One target's handling of a scene. `ok` is false when anything is dropped.
pub(all) struct EmitReport {
  target : String
  duration : Double
  size : (Double, Double)
  counts : HandlingCounts
  notes : Array[FeatureNote]
  ok : Bool
}

///|
fn handling_name(h : Handling) -> String {
  match h {
    Native => "native"
    Baked => "baked"
    Approximated => "approximated"
    Dropped => "dropped"
  }
}

///|
pub fn Handling::name(self : Handling) -> String {
  handling_name(self)
}

///|
fn channel_label(channel : Channel) -> String {
  match channel {
    Position => "position"
    Anchor => "anchor"
    Rotation => "rotation"
    ScaleX => "scaleX"
    ScaleY => "scaleY"
    Opacity => "opacity"
    Hidden => "hidden"
    Bounds => "bounds"
    Outline => "outline"
    Fill => "fill"
    Gradient => "gradient"
    Stroke => "stroke"
    LineWidth => "lineWidth"
    StrokeStart => "strokeStart"
    StrokeEnd => "strokeEnd"
    Dashes => "dashes"
    DashPhase => "dashPhase"
    ShadowColor => "shadowColor"
    ShadowOpacity => "shadowOpacity"
    ShadowRadius => "shadowRadius"
    ShadowOffset => "shadowOffset"
    Words => "words"
    BackgroundColor => "backgroundColor"
    CornerRadius => "cornerRadius"
    BorderWidth => "borderWidth"
    BorderColor => "borderColor"
    AffineTransform => "transform"
  }
}

///|
fn node_name(scene : @MotionCore.Scene, id : Int32) -> String {
  if id >= 0 && id < scene.nodes.length() {
    scene.nodes[id].name
  } else {
    "node\{id}"
  }
}

///|
fn counts_of(notes : Array[FeatureNote]) -> HandlingCounts {
  let mut native = 0
  let mut baked = 0
  let mut approximated = 0
  let mut dropped = 0
  for n in notes {
    match n.handling {
      Native => native += 1
      Baked => baked += 1
      Approximated => approximated += 1
      Dropped => dropped += 1
    }
  }
  { native, baked, approximated, dropped, }
}

///|
fn finish_report(
  target : String,
  scene : @MotionCore.Scene,
  duration : Double,
  notes : Array[FeatureNote],
) -> EmitReport {
  let counts = counts_of(notes)
  {
    target,
    duration,
    size: scene.size,
    counts,
    notes,
    ok: counts.dropped == 0,
  }
}

///|
/// Core Animation handling, read from the existing lower plan.
///
/// Autoplay tracks and live channels are compositor-native. Properties the
/// plan leaves to the sampler are baked: the sampler still draws them from
/// the core frame, they are not dropped.
pub fn ca_report(scene : @MotionCore.Scene, duration : Double) -> EmitReport {
  let native = Native::new(scene)
  let notes : Array[FeatureNote] = []
  for track in native.plan.tracks {
    let layer = node_name(scene, track.node)
    notes.push({
      feature: channel_label(track.channel),
      handling: Native,
      layer,
      detail: "autoplay track",
    })
  }
  for item in native.live {
    let (id, channel) = item
    notes.push({
      feature: channel_label(channel),
      handling: Native,
      layer: node_name(scene, id),
      detail: "live channel",
    })
  }
  for why in native.plan.sampled {
    notes.push({ feature: "sampled", handling: Baked, layer: "", detail: why, })
  }
  finish_report("ca", scene, duration, notes)
}

///|
/// Preview Web Canvas2D draws the core `Frame` every tick, so the same
/// features are native on that target even when CA samples them.
pub fn web_canvas_report(
  scene : @MotionCore.Scene,
  duration : Double,
) -> EmitReport {
  let ca = ca_report(scene, duration)
  let notes = ca.notes.map(n => {
    if n.handling is Baked {
      {
        feature: n.feature,
        handling: Native,
        layer: n.layer,
        detail: "core frame on Canvas2D; CA: \{n.detail}",
      }
    } else {
      n
    }
  })
  finish_report("web-canvas2d", scene, duration, notes)
}

///|

///|
/// Vector SVG emit handling: drawable rect/ellipse/path are native path data;
/// timeline is baked by sampling; text/image/shader dropped; gradients
/// approximated to the first stop (same rules as MotionCore vector emit).
pub fn svg_report(scene : @MotionCore.Scene, duration : Double) -> EmitReport {
  let notes : Array[FeatureNote] = []
  notes.push({
    feature: "timeline",
    handling: Baked,
    layer: "",
    detail: "Player frames sampled into CSS-animated SVG groups",
  })
  for node in scene.nodes {
    match node.kind {
      Rect | Ellipse | Path =>
        notes.push({
          feature: "path",
          handling: Native,
          layer: node.name,
          detail: "Frame path → SVG d",
        })
      Text(_) =>
        notes.push({
          feature: "text",
          handling: Dropped,
          layer: node.name,
          detail: "not vectorized yet",
        })
      Image(_) =>
        notes.push({
          feature: "image",
          handling: Dropped,
          layer: node.name,
          detail: "not vectorized",
        })
      Shader(_) =>
        notes.push({
          feature: "shader",
          handling: Dropped,
          layer: node.name,
          detail: "needs bitmap/GPU",
        })
      Group | Replicator(_) => ()
    }
  }
  finish_report("svg", scene, duration, notes)
}

///|
/// Lottie emit handling: shape layers from transformed paths, opacity
/// keyframed; same dropped set as SVG.
pub fn lottie_report(
  scene : @MotionCore.Scene,
  duration : Double,
) -> EmitReport {
  let base = svg_report(scene, duration)
  let notes = base.notes.map(n => {
    if n.feature == "timeline" {
      {
        feature: n.feature,
        handling: Baked,
        layer: n.layer,
        detail: "Bodymovin shape layers, opacity hold keys",
      }
    } else if n.feature == "path" {
      {
        feature: n.feature,
        handling: Baked,
        layer: n.layer,
        detail: "world-transformed path → Lottie bezier",
      }
    } else {
      n
    }
  })
  finish_report("lottie", scene, duration, notes)
}

///|
pub fn target_reports(
  scene : @MotionCore.Scene,
  duration : Double,
) -> Array[EmitReport] {
  [
    ca_report(scene, duration),
    web_canvas_report(scene, duration),
    svg_report(scene, duration),
    lottie_report(scene, duration),
  ]
}

///|
pub fn EmitReport::text(self : EmitReport) -> String {
  let lines = [
    "\{self.target}: native \{self.counts.native}, baked \{self.counts.baked}, approximated \{self.counts.approximated}, dropped \{self.counts.dropped}",
  ]
  let out = lines
  for n in self.notes {
    let layer = if n.layer == "" { "" } else { " \{n.layer}" }
    out.push("  \{n.handling.name()} \{n.feature}\{layer}: \{n.detail}")
  }
  out.join("\n")
}
