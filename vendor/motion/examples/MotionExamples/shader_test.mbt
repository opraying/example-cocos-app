///|
test "voice-orb: the level drives glow and size through a spring" {
  let (scene, v) = @MotionExamples.voice_orb()
  let p = @MotionCore.Player::new(scene)
  for e in @MotionExamples.voice_orb_script(v) {
    p.send(e)
  }
  let intensity = (t : Double) => {
    p.frame(t).node(v.orb.node.id).uniforms[1].num()
  }
  assert_eq(intensity(0.0), 0.2)
  // 1.0 at 1.05 overshoots before settling back toward 0.35 at 1.35.
  let mut most = 0.0
  for k in 0..<30 {
    let x = intensity(1.05 + k.to_double() / 100.0)
    if x > most {
      most = x
    }
  }
  assert_true(most > 0.9, msg="\{most}")
  assert_true((intensity(3.5) - 0.2).abs() < 0.01)
  let orb = p.frame(1.3).node(v.orb.node.id)
  assert_true(orb.scale.0 > 1.0 && orb.scale.0 < 1.1)
  // No jumps: smoothing keeps every step small.
  let mut worst = 0.0
  for k in 0..<3600 {
    let t = k.to_double() / 1000.0
    worst = @cmp.maximum(worst, (intensity(t + 0.001) - intensity(t)).abs())
  }
  assert_true(worst < 0.02, msg="\{worst}")
}

///|
test "voice-orb: rings pulse on a staggered loop" {
  let (scene, v) = @MotionExamples.voice_orb()
  let p = @MotionCore.Player::new(scene)
  let ring = (i : Int32, t : Double) => p.frame(t).node(v.rings[i].id)
  assert_eq(ring(1, 0.3).opacity, 0.0)
  assert_true(ring(0, 0.5).scale.0 > 1.2)
  for t in [0.7, 1.3, 2.9] {
    let a = ring(0, t)
    let b = ring(0, t + 1.8)
    assert_true((a.scale.0 - b.scale.0).abs() < 1.0e-9)
    assert_true((a.opacity - b.opacity).abs() < 1.0e-9)
  }
  assert_true((ring(1, 1.0).scale.0 - ring(0, 0.4).scale.0).abs() < 1.0e-9)
}

///|
test "glass-card: a press ripples and dips the card, hover lights the rim" {
  let (scene, g) = @MotionExamples.glass_card()
  let p = @MotionCore.Player::new(scene)
  for e in @MotionExamples.find("glass-card").unwrap().script {
    p.send(e)
  }
  let progress = (t : Double) => {
    p.frame(t).node(g.ripple.node.id).uniforms[2].num()
  }
  assert_eq(progress(0.5), 0.0)
  assert_true(progress(0.9) > 0.3 && progress(0.9) < 1.0)
  assert_true(progress(1.65) > 0.99)
  // A finished one-shot holds its end value (progress 1: the ripple has
  // faded out) until fired again.
  assert_true(progress(1.8) > 0.99)
  assert_true(progress(2.0) < 0.3)
  assert_true(p.frame(0.68).node(g.card.id).scale.0 < 0.99)
  assert_true((p.frame(1.6).node(g.card.id).scale.0 - 1.0).abs() < 0.01)
  let highlight = (t : Double) => {
    p.frame(t).node(g.glass.node.id).uniforms[2].num()
  }
  assert_eq(highlight(0.2), 0.6)
  assert_true(highlight(0.4) > 0.6 && highlight(0.4) < 1.4)
  assert_eq(highlight(1.0), 1.4)
  assert_eq(p.frame(1.0).states, [("rim", "lit")])
  assert_true((highlight(3.6) - 0.6).abs() < 1.0e-9)
  // Shader nodes are hit as boxes; masks are not hit.
  assert_true(p.frame(1.0).hit(60, 50).contains(g.glass.node.id))
  assert_true(!p.frame(1.0).hit(20, 20).contains(g.glass.node.id))
}
