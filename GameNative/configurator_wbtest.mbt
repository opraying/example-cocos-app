///|
/// Configurator pure-logic tests: finish/temperature tables, the
/// overlay status label, halo seed/position math (the CPU mirror of
/// the TypeGPU kernel), and the lowered halo WGSL shape. No GPU.

///|
#cfg(target="native")
test "configurator: finish and temp tables are distinct and in range" {
  let finishes = [0, 1, 2, 3].map(i => configurator_finish_params(i))
  for i in 0..<finishes.length() {
    let ((sr, sg, sb), rough, _metal, cc, _ccr, _, _, _) = finishes[i]
    assert_true(sr >= 0.0 && sg >= 0.0 && sb >= 0.0)
    assert_true(rough > 0.0 && rough <= 1.0)
    assert_true(cc >= 0.0 && cc <= 1.0)
  }
  let shade0 = finishes[0].0
  let shade2 = finishes[2].0
  assert_true(shade0 != shade2)
  let temps = [0, 1, 2].map(i => configurator_temp_params(i))
  assert_true(temps[0].1 != temps[2].1)
  assert_true(temps[0].2 > temps[2].2)
}

///|
#cfg(target="native")
test "configurator: status label names finish, temp and spin" {
  let state : ConfiguratorState = {
    finish: { val: 2, },
    temp: { val: 1, },
    auto_rotate: { val: true, },
  }
  let label = configurator_status_label(state)
  assert_true(label.has_prefix("Ember Copper"))
  assert_true(label.contains("Neutral 4000K"))
  assert_true(label.contains("auto-rotate on"))
  state.auto_rotate.val = false
  assert_true(configurator_status_label(state).contains("auto-rotate off"))
}

///|
#cfg(target="native")
test "configurator: halo seeds and positions stay in the halo shell" {
  for i in 0..<configurator_halo_count {
    let seed = configurator_halo_seed(i)
    let (angle, radius, speed, phase) = seed
    assert_true(angle >= 0.0 && angle < @libm.PI * 2.0)
    assert_true(radius >= 0.62 && radius <= 1.47)
    assert_true(speed.abs() >= 0.25 && speed.abs() <= 1.0)
    assert_true(phase >= 0.0 && phase < @libm.PI * 2.0)
    for t in [0.0, 1.7, 12.3] {
      let (x, y, z, s) = configurator_halo_position(seed, t)
      let r = (x * x + z * z).sqrt()
      assert_true((r - radius).abs() < 0.000001)
      assert_true(y > 0.7 && y < 1.95)
      assert_true(s > 0.2 && s < 0.9)
    }
  }
  // Determinism: same index, same seed.
  assert_eq(configurator_halo_seed(42), configurator_halo_seed(42))
}

///|
#cfg(target="native")
test "configurator: halo TypeGPU kernel lowers to compute WGSL" {
  let wgsl = configurator_halo_gpu_fn().to_wgsl()
  assert_true(wgsl.contains("@compute @workgroup_size(64, 1, 1)"))
  assert_true(wgsl.contains("fn halo_step("))
  assert_true(wgsl.contains("@builtin(global_invocation_id) gid: vec3u"))
  assert_true(wgsl.contains("var<storage, read> seeds: array<f32>"))
  assert_true(wgsl.contains("mats"))
  assert_true(wgsl.contains("mat4x4"))
  assert_true(wgsl.contains("halo_step_u_params.time"))
}
