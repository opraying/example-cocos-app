///|
/// Deterministic Web paint-input parity: the JSON / metrics the Canvas
/// drawer consumes must track core `Frame` at known times (MotionVerify
/// style: freeze clock, sample, compare — pure, no WKWebView).

///|
/// Same rounding `frame_json` uses — pure paint inputs for parity tests.
priv struct WebNodeMetric {
  key : String
  kind : String
  e : Double
  f : Double
  a : Double
  d : Double
  o : Double
  w : Double
  h : Double
  visible : Bool
  clip : Bool
  mask_of : Int32?
  text : String
  align : String
  font_size : Double
  sw : Double
  radius : Double
  trim0 : Double
  trim1 : Double
  tint_r : Double
  tint_g : Double
  tint_b : Double
  tint_a : Double
  frame_i : Int32
}

///|
fn round3(x : Double) -> Double {
  (x * 1000.0).round() / 1000.0
}

///|
fn text_align_name(k : @MotionCore.Kind) -> String {
  match k {
    Text(style) =>
      match style.align {
        Left => "left"
        Center => "center"
        Right => "right"
      }
    _ => ""
  }
}

///|
fn text_font_size(k : @MotionCore.Kind) -> Double {
  match k {
    Text(style) => style.size
    _ => 0.0
  }
}

///|
/// Critical node props the Canvas drawer consumes (world matrix, opacity,
/// size, clip/mask, text, tint). Invisible non-mask nodes are skipped,
/// matching `frame_json`.
fn web_node_metrics(frame : @MotionCore.Frame) -> Array[WebNodeMetric] {
  let out = []
  for i, n in frame.nodes {
    if !n.visible && n.mask_of is None {
      continue
    }
    let m = n.world
    out.push({
      key: n.key,
      kind: n.kind.name(),
      e: round3(m.e),
      f: round3(m.f),
      a: round3(m.a),
      d: round3(m.d),
      o: round3(n.world_opacity),
      w: round3(n.size.0),
      h: round3(n.size.1),
      visible: n.visible,
      clip: n.clip,
      mask_of: n.mask_of,
      text: n.content,
      align: text_align_name(n.kind),
      font_size: round3(text_font_size(n.kind)),
      sw: round3(n.stroke_width),
      radius: round3(n.radius),
      trim0: round3(n.trim.0),
      trim1: round3(n.trim.1),
      tint_r: round3(n.tint.r),
      tint_g: round3(n.tint.g),
      tint_b: round3(n.tint.b),
      tint_a: round3(n.tint.a),
      frame_i: i,
    })
  }
  out
}

///|
/// Stable summary so metric fields stay live for parity asserts.
fn WebNodeMetric::fingerprint(self : WebNodeMetric) -> String {
  let mask = match self.mask_of {
    Some(i) => i.to_string()
    None => "-"
  }
  "\{self.key}|\{self.kind}|\{self.e},\{self.f}|a\{self.a}|d\{self.d}|o\{self.o}|\{self.w}x\{self.h}|v\{self.visible}|c\{self.clip}|m\{mask}|t\{self.text}|al\{self.align}|fs\{self.font_size}|sw\{self.sw}|r\{self.radius}|tr\{self.trim0},\{self.trim1}|tint\{self.tint_r},\{self.tint_g},\{self.tint_b},\{self.tint_a}|i\{self.frame_i}"
}

///|
fn replay_frame(
  example : @MotionExamples.Example,
  t : Double,
) -> @MotionCore.Frame {
  let player = @MotionCore.Player::new(example.scene)
  for e in example.script {
    if e.at > t {
      break
    }
    player.send(e)
  }
  player.frame(t)
}

///|
fn parity_times(example : @MotionExamples.Example) -> Array[Double] {
  let end = example.cycle
  let times = [0.05, 0.25, 0.5, 0.9, 1.2, end * 0.35, end * 0.7]
  for e in example.script {
    times.push(e.at + 0.02)
    times.push(e.at + 0.08)
  }
  let times = times.filter(t => t >= 0.0 && t <= end + 1.0e-6)
  times.sort()
  // Unique within 1e-6.
  let out = []
  for t in times {
    if out.is_empty() || (t - out[out.length() - 1]).abs() > 1.0e-6 {
      out.push(t)
    }
  }
  out
}

///|
fn assert_json_tracks_metrics(
  frame : @MotionCore.Frame,
  scene : @MotionCore.Scene,
  ox : Double,
  oy : Double,
  scale : Double,
) -> Unit raise {
  let metrics = web_node_metrics(frame)
  let json = frame_json(
    frame,
    scene.size.0,
    scene.size.1,
    scene.background,
    ox,
    oy,
    scale,
  )
  assert_true(
    json.contains(
      "\"fit\":[\{json_num(ox)},\{json_num(oy)},\{json_num(scale)}]",
    ),
  )
  assert_true(json.contains("\"bg\":"))
  assert_true(json.contains("\"nodes\":["))
  for m in metrics {
    assert_true(
      json.contains("\"k\":\{json_str(m.key)}"),
      msg="missing key \{m.key}",
    )
    assert_true(
      json.contains("\"o\":\{json_num(m.o)}"),
      msg="opacity for \{m.key}",
    )
    assert_true(
      json.contains("\"sz\":[\{json_num(m.w)},\{json_num(m.h)}]"),
      msg="size for \{m.key}",
    )
    // World translation (e,f) must appear in the matrix payload.
    assert_true(
      json.contains("\{json_num(m.e)},\{json_num(m.f)}]"),
      msg="world e,f for \{m.key}",
    )
    // Frame index preserved for maskOf resolution.
    assert_true(
      json.contains("\"i\":\{m.frame_i.to_string()}"),
      msg="frame index for \{m.key}",
    )
    assert_true(
      json.contains(
        "\"tint\":[\{json_num(m.tint_r)},\{json_num(m.tint_g)},\{json_num(m.tint_b)},\{json_num(m.tint_a)}]",
      ),
      msg="tint for \{m.key}",
    )
    if m.text != "" {
      assert_true(json.contains(json_str(m.text)), msg="text \{m.key}")
    }
    if m.align != "" {
      assert_true(
        json.contains("\"align\":\{json_str(m.align)}"),
        msg="align for \{m.key}",
      )
      assert_true(
        json.contains("\"fontSize\":\{json_num(m.font_size)}"),
        msg="fontSize for \{m.key}",
      )
    }
    if m.clip {
      assert_true(json.contains("\"clip\":true"), msg="clip present")
    }
    if m.mask_of is Some(target) {
      assert_true(
        json.contains("\"maskOf\":\{target.to_string()}"),
        msg="maskOf for \{m.key}",
      )
    }
  }
}

///|
test "web metrics skip invisible non-masks and round like json" {
  let example = @MotionExamples.find("toggle").unwrap()
  let frame = replay_frame(example, 0.4)
  let metrics = web_node_metrics(frame)
  assert_true(metrics.length() > 0)
  assert_true(metrics[0].fingerprint().contains(metrics[0].key))
  for m in metrics {
    // Rounding invariant: re-rounding is a no-op.
    assert_eq(m.e, round3(m.e))
    assert_eq(m.o, round3(m.o))
    ignore(m.fingerprint())
  }
  // Every metric key exists on the frame with matching rounded world.
  for m in metrics {
    let n = frame.find(m.key).unwrap()
    assert_eq(round3(n.world.e), m.e)
    assert_eq(round3(n.world.f), m.f)
    assert_eq(round3(n.world_opacity), m.o)
    assert_eq(round3(n.size.0), m.w)
    assert_eq(round3(n.size.1), m.h)
    assert_eq(n.visible, m.visible)
    assert_eq(n.clip, m.clip)
    assert_eq(n.content, m.text)
    assert_eq(round3(n.tint.r), m.tint_r)
  }
}

///|
test "frame_json encodes fit, bg, and node paint inputs" {
  let example = @MotionExamples.find("shimmer").unwrap()
  let frame = replay_frame(example, 0.8)
  let (ox, oy, s) = fit_scene(example.scene, pane_w, stage_h)
  assert_json_tracks_metrics(frame, example.scene, ox, oy, s)
  let json = frame_json(
    frame,
    example.scene.size.0,
    example.scene.size.1,
    example.scene.background,
    ox,
    oy,
    s,
  )
  // Shimmer beams are clipped bars with moving fills.
  assert_true(json.contains("\"clip\":true"))
  assert_true(json.contains("row0") || json.contains("think"))
}

///|
fn parity_example(name : String) -> Unit raise {
  let example = @MotionExamples.find(name).unwrap()
  let (ox, oy, s) = fit_scene(example.scene, pane_w, stage_h)
  // Same letterbox for a given scene size — CA Placement and Web share this.
  let (ox2, oy2, s2) = fit_scene(example.scene, pane_w, stage_h)
  assert_eq(ox, ox2)
  assert_eq(oy, oy2)
  assert_eq(s, s2)
  let times = parity_times(example)
  assert_true(times.length() >= 3)
  let mut checked = 0
  for t in times {
    let frame = replay_frame(example, t)
    assert_json_tracks_metrics(frame, example.scene, ox, oy, s)
    let metrics = web_node_metrics(frame)
    // At least one visible content node at most times.
    let visible = metrics.filter(m => m.visible && m.mask_of is None)
    assert_true(visible.length() > 0, msg="\{name} @ \{t}: no visible nodes")
    checked += 1
  }
  assert_true(checked >= 3)
}

///|
test "web paint inputs track core frames: toggle" {
  parity_example("toggle")
}

///|
test "web paint inputs track core frames: shimmer" {
  parity_example("shimmer")
}

///|
test "web paint inputs track core frames: gallery" {
  parity_example("gallery")
}

///|
test "web paint inputs track core frames: like-button" {
  parity_example("like-button")
}

///|
test "fit_scene letterboxes the same for equal panes" {
  let example = @MotionExamples.find("shimmer").unwrap()
  let (ox, oy, s) = fit_scene(example.scene, pane_w, stage_h)
  // Scene 320x220 into 500x560 → scale limited by width or height.
  let expect_s = pane_w / example.scene.size.0
  let alt = stage_h / example.scene.size.1
  let expect = if expect_s < alt { expect_s } else { alt }
  assert_true((s - expect).abs() < 1.0e-9)
  assert_true(ox >= 0.0 && oy >= 0.0)
  assert_true(ox + example.scene.size.0 * s <= pane_w + 1.0e-6)
  assert_true(oy + example.scene.size.1 * s <= stage_h + 1.0e-6)
}

///|
test "shimmer beam world.e advances across the loop" {
  let example = @MotionExamples.find("shimmer").unwrap()
  let a = replay_frame(example, 0.2).find("row0.beam").unwrap()
  let b = replay_frame(example, 1.0).find("row0.beam").unwrap()
  assert_true((a.world.e - b.world.e).abs() > 0.5)
  let ja = frame_json(
    replay_frame(example, 0.2),
    example.scene.size.0,
    example.scene.size.1,
    example.scene.background,
    0.0,
    0.0,
    1.0,
  )
  let jb = frame_json(
    replay_frame(example, 1.0),
    example.scene.size.0,
    example.scene.size.1,
    example.scene.background,
    0.0,
    0.0,
    1.0,
  )
  // Encoded translation must differ when the beam moves.
  assert_true(ja != jb)
}

///|
test "like-button burst tint is non-white in frame_json" {
  let example = @MotionExamples.find("like-button").unwrap()
  // After like fires, sparks/dots are scaled up with replicator tint.
  let frame = replay_frame(example, 0.55)
  let json = frame_json(
    frame,
    example.scene.size.0,
    example.scene.size.1,
    example.scene.background,
    0.0,
    0.0,
    1.0,
  )
  let bursts = web_node_metrics(frame).filter(m => {
    m.key.contains("dot") || m.key.contains("spark")
  })
  assert_true(bursts.length() > 0, msg="expected replicated bursts")
  let mut tinted = 0
  for m in bursts {
    // White fill × pink/amber tint → tint channels not all 1.
    let non_white = (m.tint_r - 1.0).abs() > 0.01 ||
      (m.tint_g - 1.0).abs() > 0.01 ||
      (m.tint_b - 1.0).abs() > 0.01
    if non_white {
      tinted += 1
      assert_true(
        json.contains(
          "\"tint\":[\{json_num(m.tint_r)},\{json_num(m.tint_g)},\{json_num(m.tint_b)},\{json_num(m.tint_a)}]",
        ),
        msg="tint json for \{m.key}",
      )
    }
  }
  assert_true(tinted > 0, msg="like-button bursts should carry replicator tint")
}

///|
test "progress-ring encodes centered text, maskOf, and trim" {
  let example = @MotionExamples.find("progress-ring").unwrap()
  let frame = replay_frame(example, 1.2)
  let (ox, oy, s) = fit_scene(example.scene, pane_w, stage_h)
  assert_json_tracks_metrics(frame, example.scene, ox, oy, s)
  let json = frame_json(
    frame,
    example.scene.size.0,
    example.scene.size.1,
    example.scene.background,
    ox,
    oy,
    s,
  )
  assert_true(json.contains("\"maskOf\":"), msg="arc masks the gradient face")
  assert_true(json.contains("\"align\":\"center\""), msg="percent is centered")
  // Arc trim should be mid-progress (not 0..0 or 0..1 exactly at 1.2).
  let arc = frame.find("ring.arc").unwrap()
  assert_true(arc.trim.1 > 0.2 && arc.trim.1 < 0.999)
  assert_true(
    json.contains(
      "\"trim\":[\{json_num(round3(arc.trim.0))},\{json_num(round3(arc.trim.1))}]",
    ),
  )
  let percent = frame.find("ring.percent").unwrap()
  assert_true(percent.visible)
  assert_true(percent.world_opacity > 0.5)
  assert_true(percent.content.contains("%"))
}

///|
test "tab-bar labels serialize center align and fontSize" {
  let example = @MotionExamples.find("tab-bar").unwrap()
  let frame = replay_frame(example, 0.8)
  let json = frame_json(
    frame,
    example.scene.size.0,
    example.scene.size.1,
    example.scene.background,
    0.0,
    0.0,
    1.0,
  )
  let home = web_node_metrics(frame).filter(m => m.text == "Home")
  assert_true(home.length() >= 1)
  assert_eq(home[0].align, "center")
  assert_true(home[0].font_size > 8.0)
  assert_true(json.contains("\"align\":\"center\""))
  assert_true(json.contains("\"fontSize\":\{json_num(home[0].font_size)}"))
}

///|
test "incomplete progress keeps percent opacity high" {
  let example = @MotionExamples.find("progress-ring").unwrap()
  let frame = replay_frame(example, 0.8)
  let percent = frame.find("ring.percent").unwrap()
  let check = frame.find("ring.check").unwrap()
  assert_true(percent.world_opacity > 0.8)
  // Check path should still be trimmed closed (trim_end near 0) while running.
  assert_true(check.trim.1 < 0.05)
  let json = frame_json(
    frame,
    example.scene.size.0,
    example.scene.size.1,
    example.scene.background,
    0.0,
    0.0,
    1.0,
  )
  assert_true(json.contains(json_str(percent.content)))
  assert_true(json.contains("\"o\":\{json_num(round3(percent.world_opacity))}"))
}
