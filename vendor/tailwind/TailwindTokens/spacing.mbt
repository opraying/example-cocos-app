/// - **Overlay**: builder-values — Tailwind spacing and typography scale lookup tables.

///|
/// Resolve a default Tailwind spacing scale step (`"0"`, `"px"`, `"0.5"`..`"96"`) to CSS pixels (`1rem = 16px`).
pub fn spacing_px(scale : StringView) -> Double? {
  match scale {
    "0" => Some(0.0)
    "px" => Some(1.0)
    "0.5" => Some(2.0)
    "1" => Some(4.0)
    "1.5" => Some(6.0)
    "2" => Some(8.0)
    "2.5" => Some(10.0)
    "3" => Some(12.0)
    "3.5" => Some(14.0)
    "4" => Some(16.0)
    "5" => Some(20.0)
    "6" => Some(24.0)
    "7" => Some(28.0)
    "8" => Some(32.0)
    "9" => Some(36.0)
    "10" => Some(40.0)
    "11" => Some(44.0)
    "12" => Some(48.0)
    "14" => Some(56.0)
    "16" => Some(64.0)
    "20" => Some(80.0)
    "24" => Some(96.0)
    "28" => Some(112.0)
    "32" => Some(128.0)
    "36" => Some(144.0)
    "40" => Some(160.0)
    "44" => Some(176.0)
    "48" => Some(192.0)
    "52" => Some(208.0)
    "56" => Some(224.0)
    "60" => Some(240.0)
    "64" => Some(256.0)
    "72" => Some(288.0)
    "80" => Some(320.0)
    "96" => Some(384.0)
    _ => None
  }
}

///|
/// Return the default 35-entry Tailwind spacing table as `(token, px)` pairs.
pub fn spacing_defaults() -> Array[(String, Double)] {
  [
    ("0", 0.0),
    ("px", 1.0),
    ("0.5", 2.0),
    ("1", 4.0),
    ("1.5", 6.0),
    ("2", 8.0),
    ("2.5", 10.0),
    ("3", 12.0),
    ("3.5", 14.0),
    ("4", 16.0),
    ("5", 20.0),
    ("6", 24.0),
    ("7", 28.0),
    ("8", 32.0),
    ("9", 36.0),
    ("10", 40.0),
    ("11", 44.0),
    ("12", 48.0),
    ("14", 56.0),
    ("16", 64.0),
    ("20", 80.0),
    ("24", 96.0),
    ("28", 112.0),
    ("32", 128.0),
    ("36", 144.0),
    ("40", 160.0),
    ("44", 176.0),
    ("48", 192.0),
    ("52", 208.0),
    ("56", 224.0),
    ("60", 240.0),
    ("64", 256.0),
    ("72", 288.0),
    ("80", 320.0),
    ("96", 384.0),
  ]
}

///|
/// Resolve a legacy Tailwind `text-*` font-size token (`xs`..`9xl`) to CSS pixels.
/// Note: `5xl` returns `54.0` for legacy compatibility; use `text_scale_entry` for Tailwind v4 (`48.0`).
pub fn text_size_px(scale : StringView) -> Double? {
  match scale {
    "xs" => Some(12.0)
    "sm" => Some(14.0)
    "base" => Some(16.0)
    "lg" => Some(18.0)
    "xl" => Some(20.0)
    "2xl" => Some(24.0)
    "3xl" => Some(30.0)
    "4xl" => Some(36.0)
    "5xl" => Some(54.0)
    "6xl" => Some(60.0)
    "7xl" => Some(72.0)
    "8xl" => Some(96.0)
    "9xl" => Some(128.0)
    _ => None
  }
}

///|
/// Resolve a Tailwind v4 paired `(font_size_px, line_height_px)` typography scale entry (`xs`..`9xl`).
pub fn text_scale_entry(scale : StringView) -> (Double, Double)? {
  match scale {
    "xs" => Some((12.0, 16.0))
    "sm" => Some((14.0, 20.0))
    "base" => Some((16.0, 24.0))
    "lg" => Some((18.0, 28.0))
    "xl" => Some((20.0, 28.0))
    "2xl" => Some((24.0, 32.0))
    "3xl" => Some((30.0, 36.0))
    "4xl" => Some((36.0, 40.0))
    "5xl" => Some((48.0, 48.0))
    "6xl" => Some((60.0, 60.0))
    "7xl" => Some((72.0, 72.0))
    "8xl" => Some((96.0, 96.0))
    "9xl" => Some((128.0, 128.0))
    _ => None
  }
}

///|
/// Return the default Tailwind v4 paired typography scale entries as `(name, font_size_px, line_height_px)`.
pub fn text_scale_v4_defaults() -> Array[(String, Double, Double)] {
  [
    ("xs", 12.0, 16.0),
    ("sm", 14.0, 20.0),
    ("base", 16.0, 24.0),
    ("lg", 18.0, 28.0),
    ("xl", 20.0, 28.0),
    ("2xl", 24.0, 32.0),
    ("3xl", 30.0, 36.0),
    ("4xl", 36.0, 40.0),
    ("5xl", 48.0, 48.0),
    ("6xl", 60.0, 60.0),
    ("7xl", 72.0, 72.0),
    ("8xl", 96.0, 96.0),
    ("9xl", 128.0, 128.0),
  ]
}
