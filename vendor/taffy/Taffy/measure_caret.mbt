/// - **Overlay**: builder-values — Caret page-bounds projection (`locate_caret`), measurement reports, and scroll/zoom page-walk evaluation (`measure_page_walk`).

///|
/// Remaining `measure.rs` surface: `valid`, `to_json` report, `locate_caret`,
/// and the page-position walk with scroll/zoom / modal / overlay breaks.

///|
pub fn measurement_valid(frame : Rect) -> Bool {
  !(frame.x.is_nan() || frame.y.is_nan() || frame.w.is_nan() || frame.h.is_nan())
}

///|
/// JS object `ref.measure()` resolves to (`Measurement::to_json` fields).
#derive(Eq, Debug)
pub(all) struct MeasurementReport {
  origin_x : Double
  origin_y : Double
  width : Double
  height : Double
  page_x : Double
  page_y : Double
}

///|
/// `Measurement::to_report` layout helper.
pub fn Measurement::to_report(self : Measurement) -> MeasurementReport {
  {
    origin_x: self.frame.x,
    origin_y: self.frame.y,
    width: self.frame.w,
    height: self.frame.h,
    page_x: self.page.x,
    page_y: self.page.y,
  }
}

///|
/// Null answer when the node is not laid out (`answer_measure`).
pub fn measurement_answer(m : Measurement?) -> MeasurementReport? {
  match m {
    None => None
    Some(got) => Some(got.to_report())
  }
}

///|
/// Caret `bounds` moved by the input's page position (`locate_caret`).
#derive(Eq, Debug)
pub(all) struct CaretLocated {
  bounds_x : Double
  bounds_y : Double
  bounds_w : Double
  bounds_h : Double
  page_x : Double
  page_y : Double
  page_w : Double
  page_h : Double
}

///|
/// Completes `onCaretMove` `pageBounds` from platform `bounds` + measure page.
/// Missing caret bounds become an empty box (platform could not place it).
pub fn locate_caret(page : Point, caret : Rect?) -> CaretLocated {
  let c = match caret {
    Some(b) => b
    None => Rect::new(x=0.0, y=0.0, w=0.0, h=0.0)
  }
  {
    bounds_x: c.x,
    bounds_y: c.y,
    bounds_w: c.w,
    bounds_h: c.h,
    page_x: page.x + c.x,
    page_y: page.y + c.y,
    page_w: c.w,
    page_h: c.h,
  }
}

///|
/// One hop of the page-position walk (`Core::measure` loop).
#derive(Eq, Debug)
pub(all) struct MeasureWalkStep {
  origin_x : Double
  origin_y : Double
  valid : Bool
  /// Modal / HeaderItem / InputAccessory / overlay: stop after adding this.
  breaks_page : Bool
  /// Parent is a scroll view: apply zoom then subtract offset.
  scroll_zoom : Double?
  scroll_ox : Double
  scroll_oy : Double
}

///|
/// Sum origins with scroll zoom/offset and modal/overlay breaks.
pub fn measure_page_walk(steps : ArrayView[MeasureWalkStep]) -> Point {
  let mut x = 0.0
  let mut y = 0.0
  for s in steps {
    if s.valid {
      x = x + s.origin_x
      y = y + s.origin_y
    }
    if s.breaks_page {
      break
    }
    match s.scroll_zoom {
      None => ()
      Some(z) => {
        x = x * z - s.scroll_ox
        y = y * z - s.scroll_oy
      }
    }
  }
  Point::new(x~, y~)
}
