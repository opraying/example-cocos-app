/// - **Overlay**: c-procedural — CSS 2.1 `border-collapse` conflict resolution and empty-cells paint metadata.

///|
/// Relative HSL lightness of a packed `0xRRGGBBAAU` RGBA color (`0.0` dark .. `1.0` light).
fn rgba_luminance(rgba : UInt32) -> Double {
  let r = ((rgba >> 24) & 0xFFU).reinterpret_as_int().to_double() / 255.0
  let g = ((rgba >> 16) & 0xFFU).reinterpret_as_int().to_double() / 255.0
  let b = ((rgba >> 8) & 0xFFU).reinterpret_as_int().to_double() / 255.0
  let hi = r.max(g).max(b)
  let lo = r.min(g).min(b)
  (hi + lo) * 0.5
}

///|
/// Table paint deepen: empty-cells chrome suppress + border-collapse conflict
/// resolution (width → style rank → darker color). Results live on
/// `DetailedLayoutInfo::TableCellPaint`.

///|
fn table_border_style_rank(style : BorderStyle) -> Int32 {
  match style {
    BorderHidden => 100
    Double => 80
    Solid => 70
    Dashed => 60
    Dotted => 50
    Ridge => 40
    Outset => 30
    Groove => 20
    Inset => 10
    BorderNone => 0
  }
}

///|
/// CSS 2.1 border-collapse conflict: hidden > none loses > wider > style > darker.
pub fn table_border_conflict(
  a : TableBorderPaint,
  b : TableBorderPaint,
) -> TableBorderPaint {
  match (a.style, b.style) {
    (BorderHidden, _) => return a
    (_, BorderHidden) => return b
    (BorderNone, BorderNone) => return a
    (BorderNone, _) => return b
    (_, BorderNone) => return a
    (_, _) => ()
  }
  if a.width > b.width {
    a
  } else if b.width > a.width {
    b
  } else {
    let ra = table_border_style_rank(a.style)
    let rb = table_border_style_rank(b.style)
    if ra > rb {
      a
    } else if rb > ra {
      b
    } else if rgba_luminance(a.color) < rgba_luminance(b.color) {
      a
    } else if rgba_luminance(b.color) < rgba_luminance(a.color) {
      b
    } else {
      a
    }
  }
}

///|
fn table_style_border_paint(
  style : LayoutStyle,
  width : Double,
) -> TableBorderPaint {
  TableBorderPaint::from_style(width, style.border_style, style.border_color)
}

///|
/// Stamp empty-cells suppress + (collapse) resolved edge winners onto `cell`.
pub fn table_stamp_cell_paint(
  tree : LayoutTree,
  cell : NodeId,
  suppress_chrome : Bool,
  top : TableBorderPaint,
  right : TableBorderPaint,
  bottom : TableBorderPaint,
  left : TableBorderPaint,
) -> Unit {
  tree.set_detailed(
    cell,
    TableCellPaint({
      suppress_chrome,
      border_top: top,
      border_right: right,
      border_bottom: bottom,
      border_left: left,
    }),
  )
}

///|
/// Read table cell paint info when stamped; else None.
pub fn table_cell_paint_info(
  tree : LayoutTree,
  cell : NodeId,
) -> TableCellPaintInfo? {
  match tree.detailed(cell) {
    TableCellPaint(info) => Some(info)
    DetailedNone | DetailedGrid(_) => None
  }
}
