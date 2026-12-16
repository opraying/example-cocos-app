///| Perceptual color difference metrics: Delta E OK, Delta E 76, and CIEDE2000.

///|
pub fn delta_e_ok_oklab(a : @Colors.Oklab, b : @Colors.Oklab) -> Double {
  let dl = a.l - b.l
  let da = a.a - b.a
  let db = a.b - b.b
  (dl * dl + da * da + db * db).sqrt()
}

///|
/// Fast perceptual Euclidean distance in OKLab space.
pub fn delta_e_ok(a : @Colors.Rgba, b : @Colors.Rgba) -> Double {
  delta_e_ok_oklab(a.to_oklab(), b.to_oklab())
}

///|
/// Classic CIE76 Delta E in CIE Lab space.
pub fn delta_e_76(a : @Colors.Rgba, b : @Colors.Rgba) -> Double {
  let l1 = a.to_lab()
  let l2 = b.to_lab()
  let dl = l1.l - l2.l
  let da = l1.a - l2.a
  let db = l1.b - l2.b
  (dl * dl + da * da + db * db).sqrt()
}

///|
const POW_25_7 : Double = 6103515625.0

///|
fn pow7(x : Double) -> Double {
  let x2 = x * x
  let x4 = x2 * x2
  x4 * x2 * x
}

///|
fn de2000_hp(bv : Double, ap : Double) -> Double {
  if bv == 0.0 && ap == 0.0 {
    0.0
  } else {
    wrap360(@math.atan2(bv, ap) * 57.29577951308232)
  }
}

///|
/// Industry-standard CIEDE2000 perceptual color difference.
pub fn delta_e_2000(a : @Colors.Rgba, b : @Colors.Rgba) -> Double {
  let l1 = a.to_lab()
  let l2 = b.to_lab()
  let deg2rad = 0.017453292519943295
  let c1 = (l1.a * l1.a + l1.b * l1.b).sqrt()
  let c2 = (l2.a * l2.a + l2.b * l2.b).sqrt()
  let c_bar = (c1 + c2) * 0.5
  let c_bar7 = pow7(c_bar)
  let g = 0.5 * (1.0 - (c_bar7 / (c_bar7 + POW_25_7)).sqrt())
  let a1p = (1.0 + g) * l1.a
  let a2p = (1.0 + g) * l2.a
  let c1p = (a1p * a1p + l1.b * l1.b).sqrt()
  let c2p = (a2p * a2p + l2.b * l2.b).sqrt()
  let h1p = de2000_hp(l1.b, a1p)
  let h2p = de2000_hp(l2.b, a2p)
  let dlp = l2.l - l1.l
  let dcp = c2p - c1p
  let c12p = c1p * c2p
  let dhp_deg = if c12p == 0.0 {
    0.0
  } else {
    let diff = h2p - h1p
    if diff.abs() <= 180.0 {
      diff
    } else if diff > 180.0 {
      diff - 360.0
    } else {
      diff + 360.0
    }
  }
  let dhp = 2.0 * c12p.sqrt() * @math.sin(dhp_deg * 0.5 * deg2rad)
  let lp_bar = (l1.l + l2.l) * 0.5
  let cp_bar = (c1p + c2p) * 0.5
  let hp_bar = if c12p == 0.0 {
    h1p + h2p
  } else if (h1p - h2p).abs() <= 180.0 {
    (h1p + h2p) * 0.5
  } else if h1p + h2p < 360.0 {
    (h1p + h2p + 360.0) * 0.5
  } else {
    (h1p + h2p - 360.0) * 0.5
  }
  // Compute all 4 harmonic cosines via Chebyshev identities from a single (sin, cos) pair.
  let h_rad = hp_bar * deg2rad
  let c1h = @math.cos(h_rad)
  let s1h = @math.sin(h_rad)
  let c2h = 2.0 * c1h * c1h - 1.0
  let s2h = 2.0 * s1h * c1h
  let c3h = 4.0 * c1h * c1h * c1h - 3.0 * c1h
  let s3h = 3.0 * s1h - 4.0 * s1h * s1h * s1h
  let c4h = 2.0 * c2h * c2h - 1.0
  let s4h = 2.0 * s2h * c2h
  // cos(h - 30°), cos(2h), cos(3h + 6°), cos(4h - 63°)
  let cos_h_m30 = c1h * 0.8660254037844387 + s1h * 0.5
  let cos_3h_p6 = c3h * 0.9945218953682733 - s3h * 0.10452846326765347
  let cos_4h_m63 = c4h * 0.4539904997395468 + s4h * 0.8910065241883678
  let t = 1.0 -
    0.17 * cos_h_m30 +
    0.24 * c2h +
    0.32 * cos_3h_p6 -
    0.20 * cos_4h_m63
  let dt_norm = (hp_bar - 275.0) * 0.04
  let dtheta = 30.0 * @math.exp(-(dt_norm * dt_norm))
  let cp_bar7 = pow7(cp_bar)
  let rc = 2.0 * (cp_bar7 / (cp_bar7 + POW_25_7)).sqrt()
  let lp50 = (lp_bar - 50.0) * (lp_bar - 50.0)
  let sl = 1.0 + 0.015 * lp50 / (20.0 + lp50).sqrt()
  let sc = 1.0 + 0.045 * cp_bar
  let sh = 1.0 + 0.015 * cp_bar * t
  let rt = -@math.sin(2.0 * dtheta * deg2rad) * rc
  let tl = dlp / sl
  let tc = dcp / sc
  let th = dhp / sh
  (tl * tl + tc * tc + th * th + rt * tc * th).sqrt()
}
