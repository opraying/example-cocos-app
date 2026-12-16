///|
test "cielab_to_u32 fast path matches slow path across Lab sweep" {
  let alphas : Array[Int32] = [255, 128]
  for alpha in alphas {
    for li in 0..<=40 {
      let l = li.to_double() * 2.5
      for ai in -25..<=25 {
        let a = ai.to_double() * 5.0
        for bi in -25..<=25 {
          let b = bi.to_double() * 5.0
          assert_eq(
            cielab_to_u32(l, a, b, alpha),
            cielab_to_u32_slow(l, a, b, alpha),
          )
        }
      }
    }
  }
  // Gamut edges and near-boundary points
  let edges : Array[(Double, Double, Double, Int32)] = [
    (0.0, 0.0, 0.0, 255),
    (100.0, 0.0, 0.0, 255),
    (53.23288, 80.1093, 67.22006, 255),
    (87.73703, -86.1846, 83.18116, 255),
    (32.30258, 79.19666, -107.86368, 255),
    (50.0, 120.0, -120.0, 200),
    (0.5, 0.0, 0.0, 255),
    (99.9, 0.1, -0.1, 255),
  ]
  for pt in edges {
    let (l, a, b, alpha) = pt
    assert_eq(cielab_to_u32(l, a, b, alpha), cielab_to_u32_slow(l, a, b, alpha))
  }
}

///|
test "wide sRGB gamma fast LUT accuracy (<1e-6) and exact 8-bit round-trip" {
  fn exact_srgb_to_linear_ext(c : Double) -> Double {
    let abs_c = c.abs()
    let v = if abs_c <= 0.04045 {
      abs_c / 12.92
    } else {
      @math.pow((abs_c + 0.055) / 1.055, 2.4)
    }
    sign_d(c) * v
  }

  fn exact_linear_to_srgb_ext(c : Double) -> Double {
    let abs_c = c.abs()
    let v = if abs_c <= 0.0031308 {
      abs_c * 12.92
    } else {
      1.055 * @math.pow(abs_c, 1.0 / 2.4) - 0.055
    }
    sign_d(c) * v
  }

  let samples = 10000
  let mut max_err_fwd = 0.0
  let mut max_err_inv = 0.0
  for i in 0..<=samples {
    let x = -1.5 + 3.0 * i.to_double() / samples.to_double()
    let e_fwd = (srgb_to_linear_ext(x) - exact_srgb_to_linear_ext(x)).abs()
    let e_inv = (linear_to_srgb_ext(x) - exact_linear_to_srgb_ext(x)).abs()
    if e_fwd > max_err_fwd {
      max_err_fwd = e_fwd
    }
    if e_inv > max_err_inv {
      max_err_inv = e_inv
    }
  }
  assert_true(max_err_fwd < 1.0e-6)
  assert_true(max_err_inv < 1.0e-6)
  for u in 0..<=255 {
    let c = u.to_double() / 255.0
    let rt = (linear_to_srgb_ext(srgb_to_linear_ext(c)) * 255.0 + 0.5).to_int()
    assert_eq(rt, u)
  }
}
