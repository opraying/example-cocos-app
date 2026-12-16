/// - **Overlay**: builder-values — Lightweight `FlexNode` facade tree node for single-pass flex layout.

///|
/// One node in the lightweight flex facade tree. `frame` is populated by [`measure`].
#derive(Debug)
pub(all) struct FlexNode {
  id : Int32
  flags : NodeFlags
  text : String
  style : FlexStyle
  children : Array[FlexNode]
  mut frame : Rect
}

///|
/// Create a leaf `FlexNode` with optional flags and text payload.
pub fn FlexNode::leaf(
  id~ : Int32,
  flags~ : NodeFlags = NodeFlags::default(),
  style~ : FlexStyle,
  text~ : String,
) -> FlexNode {
  { id, flags, text, style, children: [], frame: Rect::zero(), }
}

///|
/// Create a branch `FlexNode` holding `children`.
pub fn FlexNode::branch(
  id~ : Int32,
  flags~ : NodeFlags = NodeFlags::default(),
  style~ : FlexStyle,
  children~ : ArrayView[FlexNode],
) -> FlexNode {
  {
    id,
    flags,
    text: "",
    style,
    children: children.to_owned(),
    frame: Rect::zero(),
  }
}

///|
/// Depth-first walk over `self` and descendants (parents before children).
pub fn FlexNode::for_each(self : FlexNode, f : (FlexNode) -> Unit) -> Unit {
  f(self)
  for child in self.children {
    child.for_each(f)
  }
}
