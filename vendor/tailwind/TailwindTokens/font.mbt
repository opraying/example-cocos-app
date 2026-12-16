/// - **Overlay**: builder-values — Static font face slot index table for compact text-style encoding.

///|
/// Slot index for 16px regular — default text face when no size/weight utility applies.
pub const DEFAULT_FONT_SLOT : Int32 = 2

///|
/// Decoded font face metadata returned by `font_slot_info`.
#derive(Eq, Debug)
pub(all) struct FontFace {
  px : Double
  bold : Bool
  mono : Bool
  weight : Int32
}

///|
fn font_px_index(px : Int32) -> Int32? {
  match px {
    12 => Some(0)
    14 => Some(1)
    16 => Some(2)
    18 => Some(3)
    20 => Some(4)
    24 => Some(5)
    36 => Some(6)
    _ => None
  }
}

///|
fn mono_px_index(px : Int32) -> Int32? {
  match px {
    12 => Some(0)
    14 => Some(1)
    16 => Some(2)
    _ => None
  }
}

///|
/// Resolve a compact font slot index for `(px, bold, mono)`. Returns `None` for unsupported sizes.
pub fn font_slot_for(px : Int32, bold : Bool, mono : Bool) -> Int32? {
  font_slot_for_weight(px, if bold { 700 } else { 400 }, mono)
}

///|
/// Resolve a compact font slot index for `(px, weight, mono)`.
pub fn font_slot_for_weight(px : Int32, weight : Int32, mono : Bool) -> Int32? {
  if mono {
    match mono_px_index(px) {
      Some(i) => Some(16 + i)
      None => None
    }
  } else if px == 14 && weight == 500 {
    Some(21)
  } else if px == 14 && weight == 600 {
    Some(22)
  } else {
    let bold = weight >= 700
    if px == 54 {
      Some(if bold { 15 } else { 14 })
    } else if px == 30 {
      Some(if bold { 20 } else { 19 })
    } else {
      match font_px_index(px) {
        Some(i) => Some(if bold { 7 + i } else { i })
        None => None
      }
    }
  }
}

///|
/// Decode a compact font slot index back into its `FontFace` descriptor.
pub fn font_slot_info(slot : Int32) -> FontFace? {
  match slot {
    21 => Some({ px: 14.0, bold: false, mono: false, weight: 500, })
    22 => Some({ px: 14.0, bold: false, mono: false, weight: 600, })
    19 => Some({ px: 30.0, bold: false, mono: false, weight: 400, })
    20 => Some({ px: 30.0, bold: true, mono: false, weight: 700, })
    16 => Some({ px: 12.0, bold: false, mono: true, weight: 400, })
    17 => Some({ px: 14.0, bold: false, mono: true, weight: 400, })
    18 => Some({ px: 16.0, bold: false, mono: true, weight: 400, })
    14 => Some({ px: 54.0, bold: false, mono: false, weight: 400, })
    15 => Some({ px: 54.0, bold: true, mono: false, weight: 700, })
    0 => Some({ px: 12.0, bold: false, mono: false, weight: 400, })
    1 => Some({ px: 14.0, bold: false, mono: false, weight: 400, })
    2 => Some({ px: 16.0, bold: false, mono: false, weight: 400, })
    3 => Some({ px: 18.0, bold: false, mono: false, weight: 400, })
    4 => Some({ px: 20.0, bold: false, mono: false, weight: 400, })
    5 => Some({ px: 24.0, bold: false, mono: false, weight: 400, })
    6 => Some({ px: 36.0, bold: false, mono: false, weight: 400, })
    7 => Some({ px: 12.0, bold: true, mono: false, weight: 700, })
    8 => Some({ px: 14.0, bold: true, mono: false, weight: 700, })
    9 => Some({ px: 16.0, bold: true, mono: false, weight: 700, })
    10 => Some({ px: 18.0, bold: true, mono: false, weight: 700, })
    11 => Some({ px: 20.0, bold: true, mono: false, weight: 700, })
    12 => Some({ px: 24.0, bold: true, mono: false, weight: 700, })
    13 => Some({ px: 36.0, bold: true, mono: false, weight: 700, })
    _ => None
  }
}
