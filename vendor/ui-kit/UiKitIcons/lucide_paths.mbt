///|
/// Compact static vector path command in a 24x24 Lucide viewBox (zero XML parsing).
#derive(Eq, Debug)
pub(all) enum PathCmd {
  MoveTo(Double, Double)
  LineTo(Double, Double)
  HLineTo(Double)
  VLineTo(Double)
  CubicTo(Double, Double, Double, Double, Double, Double)
  QuadTo(Double, Double, Double, Double)
  ArcTo(Double, Double, Double, Bool, Bool, Double, Double)
  Close
  Rect(Double, Double, Double, Double, Double)
  Circle(Double, Double, Double)
  Line(Double, Double, Double, Double)
}

///|
/// Static icon specification including Lucide vector commands and optional SF Symbol.
#derive(Eq, Debug)
pub(all) struct IconSpec {
  id : IconId
  view_box : Double
  cmds : Array[PathCmd]
  sf_symbol : String?
  default_stroke_width : Double
}

///|
fn spec_of(id : IconId, cmds : Array[PathCmd]) -> IconSpec {
  {
    id,
    view_box: 24.0,
    cmds,
    sf_symbol: id.sf_symbol(),
    default_stroke_width: 2.0,
  }
}

///|
/// Static Lucide vector path table for all supported icons (zero XML runtime parsing).
pub fn lucide_spec(id : IconId) -> IconSpec {
  match id {
    Check =>
      spec_of(id, [MoveTo(20.0, 6.0), LineTo(9.0, 17.0), LineTo(4.0, 12.0)])
    X => spec_of(id, [Line(18.0, 6.0, 6.0, 18.0), Line(6.0, 6.0, 18.0, 18.0)])
    Plus =>
      spec_of(id, [Line(5.0, 12.0, 19.0, 12.0), Line(12.0, 5.0, 12.0, 19.0)])
    Minus => spec_of(id, [Line(5.0, 12.0, 19.0, 12.0)])
    Search =>
      spec_of(id, [Circle(11.0, 11.0, 8.0), Line(21.0, 21.0, 16.65, 16.65)])
    Filter =>
      spec_of(id, [
        MoveTo(22.0, 3.0),
        LineTo(2.0, 3.0),
        LineTo(10.0, 12.46),
        LineTo(10.0, 19.0),
        LineTo(14.0, 21.0),
        LineTo(14.0, 12.46),
        Close,
      ])
    Settings =>
      spec_of(id, [
        Circle(12.0, 12.0, 3.0),
        Circle(12.0, 12.0, 8.5),
        Line(12.0, 1.5, 12.0, 3.5),
        Line(12.0, 20.5, 12.0, 22.5),
        Line(1.5, 12.0, 3.5, 12.0),
        Line(20.5, 12.0, 22.5, 12.0),
      ])
    Sliders =>
      spec_of(id, [
        Line(4.0, 21.0, 4.0, 14.0),
        Line(4.0, 10.0, 4.0, 3.0),
        Line(12.0, 21.0, 12.0, 12.0),
        Line(12.0, 8.0, 12.0, 3.0),
        Line(20.0, 21.0, 20.0, 16.0),
        Line(20.0, 12.0, 20.0, 3.0),
        Line(2.0, 14.0, 6.0, 14.0),
        Line(10.0, 8.0, 14.0, 8.0),
        Line(18.0, 16.0, 22.0, 16.0),
      ])
    Menu =>
      spec_of(id, [
        Line(4.0, 6.0, 20.0, 6.0),
        Line(4.0, 12.0, 20.0, 12.0),
        Line(4.0, 18.0, 20.0, 18.0),
      ])
    MoreHorizontal =>
      spec_of(id, [
        Circle(12.0, 12.0, 1.0),
        Circle(19.0, 12.0, 1.0),
        Circle(5.0, 12.0, 1.0),
      ])
    MoreVertical =>
      spec_of(id, [
        Circle(12.0, 12.0, 1.0),
        Circle(12.0, 5.0, 1.0),
        Circle(12.0, 19.0, 1.0),
      ])
    Trash =>
      spec_of(id, [
        Line(3.0, 6.0, 21.0, 6.0),
        MoveTo(19.0, 6.0),
        LineTo(19.0, 20.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 17.0, 22.0),
        LineTo(7.0, 22.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 5.0, 20.0),
        LineTo(5.0, 6.0),
        MoveTo(8.0, 6.0),
        LineTo(8.0, 4.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 10.0, 2.0),
        LineTo(14.0, 2.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 16.0, 4.0),
        LineTo(16.0, 6.0),
      ])
    Edit =>
      spec_of(id, [
        MoveTo(17.0, 3.0),
        ArcTo(2.85, 2.83, 0.0, true, true, 21.0, 7.0),
        LineTo(7.5, 20.5),
        LineTo(2.0, 22.0),
        LineTo(3.5, 16.5),
        Close,
      ])
    Copy =>
      spec_of(id, [
        Rect(9.0, 9.0, 13.0, 13.0, 2.0),
        MoveTo(5.0, 15.0),
        LineTo(4.0, 15.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 2.0, 13.0),
        LineTo(2.0, 4.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 4.0, 2.0),
        LineTo(13.0, 2.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 15.0, 4.0),
        LineTo(15.0, 5.0),
      ])
    Clipboard =>
      spec_of(id, [
        Rect(8.0, 2.0, 8.0, 4.0, 1.0),
        MoveTo(16.0, 4.0),
        LineTo(18.0, 4.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 20.0, 6.0),
        LineTo(20.0, 20.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 18.0, 22.0),
        LineTo(6.0, 22.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 4.0, 20.0),
        LineTo(4.0, 6.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 6.0, 4.0),
        LineTo(8.0, 4.0),
      ])
    CheckCheck =>
      spec_of(id, [
        MoveTo(18.0, 6.0),
        LineTo(7.0, 17.0),
        LineTo(2.0, 12.0),
        MoveTo(22.0, 10.0),
        LineTo(14.5, 17.5),
        LineTo(13.0, 16.0),
      ])
    Save =>
      spec_of(id, [
        MoveTo(19.0, 21.0),
        LineTo(5.0, 21.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 3.0, 19.0),
        LineTo(3.0, 5.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 5.0, 3.0),
        LineTo(16.0, 3.0),
        LineTo(21.0, 8.0),
        LineTo(21.0, 19.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 19.0, 21.0),
        Close,
        Rect(7.0, 13.0, 10.0, 8.0, 0.0),
        Rect(7.0, 3.0, 8.0, 5.0, 0.0),
      ])
    Download =>
      spec_of(id, [
        MoveTo(21.0, 15.0),
        LineTo(21.0, 19.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 19.0, 21.0),
        LineTo(5.0, 21.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 3.0, 19.0),
        LineTo(3.0, 15.0),
        MoveTo(7.0, 10.0),
        LineTo(12.0, 15.0),
        LineTo(17.0, 10.0),
        Line(12.0, 15.0, 12.0, 3.0),
      ])
    Upload =>
      spec_of(id, [
        MoveTo(21.0, 15.0),
        LineTo(21.0, 19.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 19.0, 21.0),
        LineTo(5.0, 21.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 3.0, 19.0),
        LineTo(3.0, 15.0),
        MoveTo(17.0, 8.0),
        LineTo(12.0, 3.0),
        LineTo(7.0, 8.0),
        Line(12.0, 3.0, 12.0, 15.0),
      ])
    Share =>
      spec_of(id, [
        MoveTo(4.0, 12.0),
        LineTo(4.0, 20.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 6.0, 22.0),
        LineTo(18.0, 22.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 20.0, 20.0),
        LineTo(20.0, 12.0),
        MoveTo(16.0, 6.0),
        LineTo(12.0, 2.0),
        LineTo(8.0, 6.0),
        Line(12.0, 2.0, 12.0, 15.0),
      ])
    ExternalLink =>
      spec_of(id, [
        MoveTo(15.0, 3.0),
        LineTo(21.0, 3.0),
        LineTo(21.0, 9.0),
        Line(10.0, 14.0, 21.0, 3.0),
        MoveTo(18.0, 13.0),
        LineTo(18.0, 19.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 16.0, 21.0),
        LineTo(5.0, 21.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 3.0, 19.0),
        LineTo(3.0, 8.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 5.0, 6.0),
        LineTo(11.0, 6.0),
      ])
    Refresh | RotateCw =>
      spec_of(id, [
        MoveTo(21.0, 12.0),
        ArcTo(9.0, 9.0, 0.0, true, true, 18.36, 5.64),
        MoveTo(21.0, 3.0),
        LineTo(21.0, 8.0),
        LineTo(16.0, 8.0),
      ])
    RotateCcw =>
      spec_of(id, [
        MoveTo(3.0, 12.0),
        ArcTo(9.0, 9.0, 0.0, true, false, 5.64, 5.64),
        MoveTo(3.0, 3.0),
        LineTo(3.0, 8.0),
        LineTo(8.0, 8.0),
      ])
    Undo =>
      spec_of(id, [
        MoveTo(3.0, 7.0),
        LineTo(3.0, 13.0),
        LineTo(9.0, 13.0),
        MoveTo(21.0, 17.0),
        ArcTo(9.0, 9.0, 0.0, false, false, 6.0, 10.0),
        LineTo(3.0, 13.0),
      ])
    Redo =>
      spec_of(id, [
        MoveTo(21.0, 7.0),
        LineTo(21.0, 13.0),
        LineTo(15.0, 13.0),
        MoveTo(3.0, 17.0),
        ArcTo(9.0, 9.0, 0.0, false, true, 18.0, 10.0),
        LineTo(21.0, 13.0),
      ])
    Lock =>
      spec_of(id, [
        Rect(3.0, 11.0, 18.0, 11.0, 2.0),
        MoveTo(7.0, 11.0),
        LineTo(7.0, 7.0),
        ArcTo(5.0, 5.0, 0.0, false, true, 17.0, 7.0),
        LineTo(17.0, 11.0),
      ])
    Unlock =>
      spec_of(id, [
        Rect(3.0, 11.0, 18.0, 11.0, 2.0),
        MoveTo(7.0, 11.0),
        LineTo(7.0, 7.0),
        ArcTo(5.0, 5.0, 0.0, false, true, 16.9, 6.0),
      ])
    Eye =>
      spec_of(id, [
        MoveTo(2.0, 12.0),
        CubicTo(4.0, 7.0, 8.0, 5.0, 12.0, 5.0),
        CubicTo(16.0, 5.0, 20.0, 7.0, 22.0, 12.0),
        CubicTo(20.0, 17.0, 16.0, 19.0, 12.0, 19.0),
        CubicTo(8.0, 19.0, 4.0, 17.0, 2.0, 12.0),
        Close,
        Circle(12.0, 12.0, 3.0),
      ])
    EyeOff =>
      spec_of(id, [
        MoveTo(2.0, 12.0),
        CubicTo(4.0, 7.0, 8.0, 5.0, 12.0, 5.0),
        CubicTo(16.0, 5.0, 20.0, 7.0, 22.0, 12.0),
        CubicTo(20.0, 17.0, 16.0, 19.0, 12.0, 19.0),
        CubicTo(8.0, 19.0, 4.0, 17.0, 2.0, 12.0),
        Close,
        Line(2.0, 2.0, 22.0, 22.0),
      ])
    Bell =>
      spec_of(id, [
        MoveTo(6.0, 8.0),
        ArcTo(6.0, 6.0, 0.0, false, true, 18.0, 8.0),
        CubicTo(18.0, 15.0, 21.0, 17.0, 21.0, 17.0),
        LineTo(3.0, 17.0),
        CubicTo(3.0, 17.0, 6.0, 15.0, 6.0, 8.0),
        MoveTo(10.3, 21.0),
        ArcTo(1.94, 1.94, 0.0, false, false, 13.7, 21.0),
      ])
    Bookmark =>
      spec_of(id, [
        MoveTo(19.0, 21.0),
        LineTo(12.0, 17.0),
        LineTo(5.0, 21.0),
        LineTo(5.0, 5.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 7.0, 3.0),
        LineTo(17.0, 3.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 19.0, 5.0),
        Close,
      ])
    Star =>
      spec_of(id, [
        MoveTo(12.0, 2.0),
        LineTo(15.09, 8.26),
        LineTo(22.0, 9.27),
        LineTo(17.0, 14.14),
        LineTo(18.18, 21.02),
        LineTo(12.0, 17.77),
        LineTo(5.82, 21.02),
        LineTo(7.0, 14.14),
        LineTo(2.0, 9.27),
        LineTo(8.91, 8.26),
        Close,
      ])
    Heart =>
      spec_of(id, [
        MoveTo(19.0, 14.0),
        CubicTo(20.49, 12.54, 22.0, 10.79, 22.0, 8.5),
        ArcTo(5.5, 5.5, 0.0, false, false, 16.5, 3.0),
        CubicTo(14.74, 3.0, 13.5, 3.5, 12.0, 5.0),
        CubicTo(10.5, 3.5, 9.26, 3.0, 7.5, 3.0),
        ArcTo(5.5, 5.5, 0.0, false, false, 2.0, 8.5),
        CubicTo(2.0, 10.8, 3.5, 12.55, 5.0, 14.0),
        LineTo(12.0, 21.0),
        Close,
      ])
    Pin =>
      spec_of(id, [
        Line(12.0, 17.0, 12.0, 22.0),
        MoveTo(5.0, 17.0),
        LineTo(19.0, 17.0),
        LineTo(17.0, 12.0),
        LineTo(17.0, 5.0),
        LineTo(18.0, 3.0),
        LineTo(6.0, 3.0),
        LineTo(7.0, 5.0),
        LineTo(7.0, 12.0),
        Close,
      ])
    Tag =>
      spec_of(id, [
        MoveTo(12.586, 2.586),
        LineTo(2.0, 13.172),
        LineTo(10.828, 22.0),
        LineTo(21.414, 11.414),
        LineTo(21.414, 2.586),
        Close,
        Circle(16.5, 7.5, 1.0),
      ])
    Flag =>
      spec_of(id, [
        MoveTo(4.0, 15.0),
        LineTo(19.0, 15.0),
        LineTo(16.0, 9.5),
        LineTo(19.0, 4.0),
        LineTo(4.0, 4.0),
        Line(4.0, 22.0, 4.0, 4.0),
      ])
    Home =>
      spec_of(id, [
        MoveTo(3.0, 9.0),
        LineTo(12.0, 2.0),
        LineTo(21.0, 9.0),
        LineTo(21.0, 20.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 19.0, 22.0),
        LineTo(5.0, 22.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 3.0, 20.0),
        Close,
        MoveTo(9.0, 22.0),
        LineTo(9.0, 12.0),
        LineTo(15.0, 12.0),
        LineTo(15.0, 22.0),
      ])
    User =>
      spec_of(id, [
        MoveTo(19.0, 21.0),
        LineTo(19.0, 19.0),
        ArcTo(4.0, 4.0, 0.0, false, false, 15.0, 15.0),
        LineTo(9.0, 15.0),
        ArcTo(4.0, 4.0, 0.0, false, false, 5.0, 19.0),
        LineTo(5.0, 21.0),
        Circle(12.0, 7.0, 4.0),
      ])
    Users =>
      spec_of(id, [
        MoveTo(16.0, 21.0),
        LineTo(16.0, 19.0),
        ArcTo(4.0, 4.0, 0.0, false, false, 12.0, 15.0),
        LineTo(6.0, 15.0),
        ArcTo(4.0, 4.0, 0.0, false, false, 2.0, 19.0),
        LineTo(2.0, 21.0),
        Circle(9.0, 7.0, 4.0),
        MoveTo(22.0, 21.0),
        LineTo(22.0, 19.0),
        ArcTo(4.0, 4.0, 0.0, false, false, 19.0, 15.13),
        MoveTo(16.0, 3.13),
        ArcTo(4.0, 4.0, 0.0, false, true, 16.0, 10.88),
      ])
    ArrowUp =>
      spec_of(id, [
        Line(12.0, 19.0, 12.0, 5.0),
        MoveTo(5.0, 12.0),
        LineTo(12.0, 5.0),
        LineTo(19.0, 12.0),
      ])
    ArrowDown =>
      spec_of(id, [
        Line(12.0, 5.0, 12.0, 19.0),
        MoveTo(19.0, 12.0),
        LineTo(12.0, 19.0),
        LineTo(5.0, 12.0),
      ])
    ArrowLeft =>
      spec_of(id, [
        Line(19.0, 12.0, 5.0, 12.0),
        MoveTo(12.0, 19.0),
        LineTo(5.0, 12.0),
        LineTo(12.0, 5.0),
      ])
    ArrowRight =>
      spec_of(id, [
        Line(5.0, 12.0, 19.0, 12.0),
        MoveTo(12.0, 5.0),
        LineTo(19.0, 12.0),
        LineTo(12.0, 19.0),
      ])
    ChevronUp =>
      spec_of(id, [MoveTo(18.0, 15.0), LineTo(12.0, 9.0), LineTo(6.0, 15.0)])
    ChevronDown =>
      spec_of(id, [MoveTo(6.0, 9.0), LineTo(12.0, 15.0), LineTo(18.0, 9.0)])
    ChevronLeft =>
      spec_of(id, [MoveTo(15.0, 18.0), LineTo(9.0, 12.0), LineTo(15.0, 6.0)])
    ChevronRight =>
      spec_of(id, [MoveTo(9.0, 18.0), LineTo(15.0, 12.0), LineTo(9.0, 6.0)])
    ChevronsUpDown =>
      spec_of(id, [
        MoveTo(7.0, 15.0),
        LineTo(12.0, 20.0),
        LineTo(17.0, 15.0),
        MoveTo(7.0, 9.0),
        LineTo(12.0, 4.0),
        LineTo(17.0, 9.0),
      ])
    CornerDownLeft =>
      spec_of(id, [
        MoveTo(9.0, 10.0),
        LineTo(4.0, 15.0),
        LineTo(9.0, 20.0),
        MoveTo(20.0, 4.0),
        LineTo(20.0, 11.0),
        ArcTo(4.0, 4.0, 0.0, false, true, 16.0, 15.0),
        LineTo(4.0, 15.0),
      ])
    File =>
      spec_of(id, [
        MoveTo(15.0, 2.0),
        LineTo(6.0, 2.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 4.0, 4.0),
        LineTo(4.0, 20.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 6.0, 22.0),
        LineTo(18.0, 22.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 20.0, 20.0),
        LineTo(20.0, 7.0),
        Close,
        MoveTo(14.0, 2.0),
        LineTo(14.0, 8.0),
        LineTo(20.0, 8.0),
      ])
    FileText =>
      spec_of(id, [
        MoveTo(15.0, 2.0),
        LineTo(6.0, 2.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 4.0, 4.0),
        LineTo(4.0, 20.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 6.0, 22.0),
        LineTo(18.0, 22.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 20.0, 20.0),
        LineTo(20.0, 7.0),
        Close,
        MoveTo(14.0, 2.0),
        LineTo(14.0, 8.0),
        LineTo(20.0, 8.0),
        Line(16.0, 13.0, 8.0, 13.0),
        Line(16.0, 17.0, 8.0, 17.0),
        Line(10.0, 9.0, 8.0, 9.0),
      ])
    FileCode =>
      spec_of(id, [
        MoveTo(15.0, 2.0),
        LineTo(6.0, 2.0),
        LineTo(4.0, 4.0),
        LineTo(4.0, 20.0),
        LineTo(6.0, 22.0),
        LineTo(18.0, 22.0),
        LineTo(20.0, 20.0),
        LineTo(20.0, 7.0),
        Close,
        MoveTo(10.0, 12.5),
        LineTo(8.0, 15.0),
        LineTo(10.0, 17.5),
        MoveTo(14.0, 12.5),
        LineTo(16.0, 15.0),
        LineTo(14.0, 17.5),
      ])
    FilePlus =>
      spec_of(id, [
        MoveTo(15.0, 2.0),
        LineTo(6.0, 2.0),
        LineTo(4.0, 4.0),
        LineTo(4.0, 20.0),
        LineTo(6.0, 22.0),
        LineTo(18.0, 22.0),
        LineTo(20.0, 20.0),
        LineTo(20.0, 7.0),
        Close,
        Line(9.0, 15.0, 15.0, 15.0),
        Line(12.0, 12.0, 12.0, 18.0),
      ])
    Folder =>
      spec_of(id, [
        MoveTo(20.0, 20.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 22.0, 18.0),
        LineTo(22.0, 8.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 20.0, 6.0),
        LineTo(12.1, 6.0),
        LineTo(10.0, 3.5),
        LineTo(4.0, 3.5),
        ArcTo(2.0, 2.0, 0.0, false, false, 2.0, 5.5),
        LineTo(2.0, 18.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 4.0, 20.0),
        Close,
      ])
    FolderOpen =>
      spec_of(id, [
        MoveTo(4.0, 20.0),
        LineTo(20.0, 20.0),
        LineTo(22.0, 10.0),
        LineTo(6.0, 10.0),
        Close,
        MoveTo(4.0, 20.0),
        LineTo(4.0, 5.0),
        LineTo(10.0, 5.0),
        LineTo(12.0, 7.0),
        LineTo(20.0, 7.0),
        LineTo(20.0, 10.0),
      ])
    FolderPlus =>
      spec_of(id, [
        MoveTo(20.0, 20.0),
        LineTo(4.0, 20.0),
        LineTo(2.0, 18.0),
        LineTo(2.0, 5.0),
        LineTo(4.0, 3.5),
        LineTo(10.0, 3.5),
        LineTo(12.0, 6.0),
        LineTo(20.0, 6.0),
        LineTo(22.0, 8.0),
        LineTo(22.0, 18.0),
        Close,
        Line(12.0, 10.0, 12.0, 16.0),
        Line(9.0, 13.0, 15.0, 13.0),
      ])
    Code =>
      spec_of(id, [
        MoveTo(16.0, 18.0),
        LineTo(22.0, 12.0),
        LineTo(16.0, 6.0),
        MoveTo(8.0, 6.0),
        LineTo(2.0, 12.0),
        LineTo(8.0, 18.0),
      ])
    Terminal =>
      spec_of(id, [
        MoveTo(4.0, 17.0),
        LineTo(10.0, 11.0),
        LineTo(4.0, 5.0),
        Line(12.0, 19.0, 20.0, 19.0),
      ])
    GitBranch =>
      spec_of(id, [
        Line(6.0, 3.0, 6.0, 15.0),
        Circle(18.0, 6.0, 3.0),
        Circle(6.0, 18.0, 3.0),
        MoveTo(18.0, 9.0),
        ArcTo(9.0, 9.0, 0.0, false, true, 9.0, 18.0),
      ])
    GitCommit =>
      spec_of(id, [
        Circle(12.0, 12.0, 3.0),
        Line(3.0, 12.0, 9.0, 12.0),
        Line(15.0, 12.0, 21.0, 12.0),
      ])
    GitMerge =>
      spec_of(id, [
        Circle(18.0, 18.0, 3.0),
        Circle(6.0, 6.0, 3.0),
        MoveTo(6.0, 21.0),
        LineTo(6.0, 9.0),
        ArcTo(9.0, 9.0, 0.0, false, false, 15.0, 18.0),
      ])
    GitPullRequest =>
      spec_of(id, [
        Circle(18.0, 18.0, 3.0),
        Circle(6.0, 6.0, 3.0),
        MoveTo(13.0, 6.0),
        LineTo(16.0, 6.0),
        ArcTo(2.0, 2.0, 0.0, false, true, 18.0, 8.0),
        LineTo(18.0, 15.0),
        Line(6.0, 9.0, 6.0, 21.0),
      ])
    Bug =>
      spec_of(id, [
        Rect(8.0, 6.0, 8.0, 14.0, 4.0),
        Line(12.0, 6.0, 12.0, 20.0),
        Line(4.0, 10.0, 8.0, 11.0),
        Line(20.0, 10.0, 16.0, 11.0),
        Line(3.0, 15.0, 8.0, 15.0),
        Line(21.0, 15.0, 16.0, 15.0),
      ])
    Cpu =>
      spec_of(id, [
        Rect(4.0, 4.0, 16.0, 16.0, 2.0),
        Rect(9.0, 9.0, 6.0, 6.0, 0.0),
        Line(9.0, 2.0, 9.0, 4.0),
        Line(15.0, 2.0, 15.0, 4.0),
        Line(9.0, 20.0, 9.0, 22.0),
        Line(15.0, 20.0, 15.0, 22.0),
        Line(2.0, 9.0, 4.0, 9.0),
        Line(2.0, 15.0, 4.0, 15.0),
        Line(20.0, 9.0, 22.0, 9.0),
        Line(20.0, 15.0, 22.0, 15.0),
      ])
    Database =>
      spec_of(id, [
        MoveTo(3.0, 5.0),
        CubicTo(3.0, 3.0, 21.0, 3.0, 21.0, 5.0),
        CubicTo(21.0, 7.0, 3.0, 7.0, 3.0, 5.0),
        MoveTo(3.0, 5.0),
        LineTo(3.0, 19.0),
        CubicTo(3.0, 21.0, 21.0, 21.0, 21.0, 19.0),
        LineTo(21.0, 5.0),
        MoveTo(3.0, 12.0),
        CubicTo(3.0, 14.0, 21.0, 14.0, 21.0, 12.0),
      ])
    Layers =>
      spec_of(id, [
        MoveTo(12.0, 2.0),
        LineTo(2.0, 7.0),
        LineTo(12.0, 12.0),
        LineTo(22.0, 7.0),
        Close,
        MoveTo(2.0, 17.0),
        LineTo(12.0, 22.0),
        LineTo(22.0, 17.0),
        MoveTo(2.0, 12.0),
        LineTo(12.0, 17.0),
        LineTo(22.0, 12.0),
      ])
    Layout =>
      spec_of(id, [
        Rect(3.0, 3.0, 7.0, 7.0, 1.0),
        Rect(14.0, 3.0, 7.0, 7.0, 1.0),
        Rect(14.0, 14.0, 7.0, 7.0, 1.0),
        Rect(3.0, 14.0, 7.0, 7.0, 1.0),
      ])
    Sidebar | PanelLeft =>
      spec_of(id, [Rect(3.0, 3.0, 18.0, 18.0, 2.0), Line(9.0, 3.0, 9.0, 21.0)])
    PanelRight =>
      spec_of(id, [Rect(3.0, 3.0, 18.0, 18.0, 2.0), Line(15.0, 3.0, 15.0, 21.0)])
    PanelBottom =>
      spec_of(id, [Rect(3.0, 3.0, 18.0, 18.0, 2.0), Line(3.0, 15.0, 21.0, 15.0)])
    Columns =>
      spec_of(id, [Rect(3.0, 3.0, 18.0, 18.0, 2.0), Line(12.0, 3.0, 12.0, 21.0)])
    Maximize =>
      spec_of(id, [
        MoveTo(15.0, 3.0),
        LineTo(21.0, 3.0),
        LineTo(21.0, 9.0),
        MoveTo(9.0, 21.0),
        LineTo(3.0, 21.0),
        LineTo(3.0, 15.0),
        Line(21.0, 3.0, 14.0, 10.0),
        Line(3.0, 21.0, 10.0, 14.0),
      ])
    Minimize =>
      spec_of(id, [
        MoveTo(4.0, 14.0),
        LineTo(10.0, 14.0),
        LineTo(10.0, 20.0),
        MoveTo(20.0, 10.0),
        LineTo(14.0, 10.0),
        LineTo(14.0, 4.0),
        Line(14.0, 10.0, 21.0, 3.0),
        Line(3.0, 21.0, 10.0, 14.0),
      ])
    Command =>
      spec_of(id, [
        MoveTo(15.0, 6.0),
        LineTo(15.0, 18.0),
        ArcTo(3.0, 3.0, 0.0, true, false, 18.0, 15.0),
        LineTo(6.0, 15.0),
        ArcTo(3.0, 3.0, 0.0, true, false, 9.0, 18.0),
        LineTo(9.0, 6.0),
        ArcTo(3.0, 3.0, 0.0, true, false, 6.0, 9.0),
        LineTo(18.0, 9.0),
        ArcTo(3.0, 3.0, 0.0, true, false, 15.0, 6.0),
        Close,
      ])
    Play =>
      spec_of(id, [
        MoveTo(6.0, 3.0),
        LineTo(20.0, 12.0),
        LineTo(6.0, 21.0),
        Close,
      ])
    Pause =>
      spec_of(id, [
        Rect(6.0, 4.0, 4.0, 16.0, 1.0),
        Rect(14.0, 4.0, 4.0, 16.0, 1.0),
      ])
    StopSquare => spec_of(id, [Rect(3.0, 3.0, 18.0, 18.0, 2.0)])
    SkipBack =>
      spec_of(id, [
        MoveTo(19.0, 20.0),
        LineTo(9.0, 12.0),
        LineTo(19.0, 4.0),
        Close,
        Line(5.0, 19.0, 5.0, 5.0),
      ])
    SkipForward =>
      spec_of(id, [
        MoveTo(5.0, 4.0),
        LineTo(15.0, 12.0),
        LineTo(5.0, 20.0),
        Close,
        Line(19.0, 5.0, 19.0, 19.0),
      ])
    Volume2 =>
      spec_of(id, [
        MoveTo(11.0, 5.0),
        LineTo(6.0, 9.0),
        LineTo(2.0, 9.0),
        LineTo(2.0, 15.0),
        LineTo(6.0, 15.0),
        LineTo(11.0, 19.0),
        Close,
        MoveTo(15.54, 8.46),
        ArcTo(5.0, 5.0, 0.0, false, true, 15.54, 15.54),
        MoveTo(19.07, 4.93),
        ArcTo(10.0, 10.0, 0.0, false, true, 19.07, 19.07),
      ])
    VolumeX =>
      spec_of(id, [
        MoveTo(11.0, 5.0),
        LineTo(6.0, 9.0),
        LineTo(2.0, 9.0),
        LineTo(2.0, 15.0),
        LineTo(6.0, 15.0),
        LineTo(11.0, 19.0),
        Close,
        Line(22.0, 9.0, 16.0, 15.0),
        Line(16.0, 9.0, 22.0, 15.0),
      ])
    Image =>
      spec_of(id, [
        Rect(3.0, 3.0, 18.0, 18.0, 2.0),
        Circle(9.0, 9.0, 2.0),
        MoveTo(21.0, 15.0),
        LineTo(16.0, 10.0),
        LineTo(5.0, 21.0),
      ])
    Video =>
      spec_of(id, [
        Rect(2.0, 6.0, 14.0, 12.0, 2.0),
        MoveTo(22.0, 7.0),
        LineTo(16.0, 12.0),
        LineTo(22.0, 17.0),
        Close,
      ])
    Mic =>
      spec_of(id, [
        Rect(9.0, 2.0, 6.0, 11.0, 3.0),
        MoveTo(19.0, 10.0),
        LineTo(19.0, 12.0),
        ArcTo(7.0, 7.0, 0.0, false, true, 5.0, 12.0),
        LineTo(5.0, 10.0),
        Line(12.0, 19.0, 12.0, 22.0),
      ])
    Info =>
      spec_of(id, [
        Circle(12.0, 12.0, 10.0),
        Line(12.0, 16.0, 12.0, 12.0),
        Line(12.0, 8.0, 12.01, 8.0),
      ])
    AlertCircle =>
      spec_of(id, [
        Circle(12.0, 12.0, 10.0),
        Line(12.0, 8.0, 12.0, 12.0),
        Line(12.0, 16.0, 12.01, 16.0),
      ])
    AlertTriangle =>
      spec_of(id, [
        MoveTo(10.29, 3.86),
        LineTo(1.82, 18.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 3.53, 21.0),
        LineTo(20.47, 21.0),
        ArcTo(2.0, 2.0, 0.0, false, false, 22.18, 18.0),
        LineTo(13.71, 3.86),
        ArcTo(2.0, 2.0, 0.0, false, false, 10.29, 3.86),
        Close,
        Line(12.0, 9.0, 12.0, 13.0),
        Line(12.0, 17.0, 12.01, 17.0),
      ])
    HelpCircle =>
      spec_of(id, [
        Circle(12.0, 12.0, 10.0),
        MoveTo(9.09, 9.0),
        ArcTo(3.0, 3.0, 0.0, false, true, 14.92, 10.0),
        CubicTo(14.92, 12.0, 12.0, 13.0, 12.0, 13.0),
        Line(12.0, 17.0, 12.01, 17.0),
      ])
    CheckCircle =>
      spec_of(id, [
        Circle(12.0, 12.0, 10.0),
        MoveTo(9.0, 12.0),
        LineTo(11.0, 14.0),
        LineTo(15.0, 10.0),
      ])
    XCircle =>
      spec_of(id, [
        Circle(12.0, 12.0, 10.0),
        Line(15.0, 9.0, 9.0, 15.0),
        Line(9.0, 9.0, 15.0, 15.0),
      ])
    Loader =>
      spec_of(id, [
        Line(12.0, 2.0, 12.0, 6.0),
        Line(12.0, 18.0, 12.0, 22.0),
        Line(4.93, 4.93, 7.76, 7.76),
        Line(16.24, 16.24, 19.07, 19.07),
        Line(2.0, 12.0, 6.0, 12.0),
        Line(18.0, 12.0, 22.0, 12.0),
        Line(4.93, 19.07, 7.76, 16.24),
        Line(16.24, 7.76, 19.07, 4.93),
      ])
    Sparkles =>
      spec_of(id, [
        MoveTo(12.0, 3.0),
        LineTo(14.0, 9.0),
        LineTo(20.0, 11.0),
        LineTo(14.0, 13.0),
        LineTo(12.0, 19.0),
        LineTo(10.0, 13.0),
        LineTo(4.0, 11.0),
        LineTo(10.0, 9.0),
        Close,
      ])
    Sun =>
      spec_of(id, [
        Circle(12.0, 12.0, 4.0),
        Line(12.0, 2.0, 12.0, 4.0),
        Line(12.0, 20.0, 12.0, 22.0),
        Line(4.93, 4.93, 6.34, 6.34),
        Line(17.66, 17.66, 19.07, 19.07),
        Line(2.0, 12.0, 4.0, 12.0),
        Line(20.0, 12.0, 22.0, 12.0),
        Line(6.34, 17.66, 4.93, 19.07),
        Line(19.07, 4.93, 17.66, 6.34),
      ])
    Moon =>
      spec_of(id, [
        MoveTo(12.0, 3.0),
        ArcTo(6.0, 6.0, 0.0, false, false, 21.0, 12.0),
        ArcTo(9.0, 9.0, 0.0, true, true, 12.0, 3.0),
        Close,
      ])
    Zap =>
      spec_of(id, [
        MoveTo(13.0, 2.0),
        LineTo(3.0, 14.0),
        LineTo(12.0, 14.0),
        LineTo(11.0, 22.0),
        LineTo(21.0, 10.0),
        LineTo(12.0, 10.0),
        Close,
      ])
    Clock =>
      spec_of(id, [
        Circle(12.0, 12.0, 10.0),
        MoveTo(12.0, 6.0),
        LineTo(12.0, 12.0),
        LineTo(16.0, 14.0),
      ])
    Calendar =>
      spec_of(id, [
        Rect(3.0, 4.0, 18.0, 18.0, 2.0),
        Line(16.0, 2.0, 16.0, 6.0),
        Line(8.0, 2.0, 8.0, 6.0),
        Line(3.0, 10.0, 21.0, 10.0),
      ])
    Palette =>
      spec_of(id, [
        Circle(12.0, 12.0, 10.0),
        Circle(13.5, 6.5, 0.8),
        Circle(17.5, 10.5, 0.8),
        Circle(8.5, 7.5, 0.8),
        Circle(6.5, 12.5, 0.8),
      ])
    Pipette =>
      spec_of(id, [
        MoveTo(2.0, 22.0),
        LineTo(3.0, 18.0),
        LineTo(14.0, 7.0),
        LineTo(17.0, 10.0),
        LineTo(6.0, 21.0),
        Close,
        MoveTo(12.0, 5.0),
        LineTo(19.0, 12.0),
        MoveTo(16.0, 6.0),
        LineTo(18.5, 3.5),
        ArcTo(2.12, 2.12, 0.0, false, true, 20.5, 6.5),
        LineTo(18.0, 9.0),
      ])
  }
}
