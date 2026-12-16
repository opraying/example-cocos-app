/// - **Overlay**: builder-values — Debug tree formatter (`LayoutTree::print_tree`) matching Taffy's `print_tree` utility.

///|
fn print_tree_display_label(tree : LayoutTree, node : NodeId) -> String {
  let style = tree.require(node).style
  if style.display == DisplayNone {
    return "NONE"
  }
  if tree.child_count(node) == 0 {
    return "LEAF"
  }
  match style.display {
    Flex => "FLEX"
    Grid => "GRID"
    Block => "BLOCK"
    FlowRoot => "FLOW_ROOT"
    Table => "TABLE"
    TableRow => "TABLE_ROW"
    TableCell => "TABLE_CELL"
    TableCaption => "TABLE_CAPTION"
    TableHeaderGroup => "TABLE_HEADER_GROUP"
    TableRowGroup => "TABLE_ROW_GROUP"
    TableFooterGroup => "TABLE_FOOTER_GROUP"
    TableColumn => "TABLE_COLUMN"
    TableColumnGroup => "TABLE_COLUMN_GROUP"
    DisplayNone => "NONE"
  }
}

///|
/// Format a human-readable debug representation of the computed layout subtree
/// rooted at `root` (matching Taffy's `print_tree` output).
pub fn LayoutTree::print_tree(self : LayoutTree, root : NodeId) -> String {
  let buf = StringBuilder()
  buf.write_string("TREE\n")
  fn write_node(
    tree : LayoutTree,
    nid : NodeId,
    has_sibling : Bool,
    prefix : String,
    buf : StringBuilder,
  ) -> Unit {
    let layout = tree.unrounded_layout(nid)
    let label = print_tree_display_label(tree, nid)
    let fork = if has_sibling { "├── " } else { "└── " }
    buf.write_string(prefix)
    buf.write_string(fork)
    buf.write_string(label)
    buf.write_string(" [x: ")
    buf.write_string(layout.x.to_string())
    buf.write_string(" y: ")
    buf.write_string(layout.y.to_string())
    buf.write_string(" w: ")
    buf.write_string(layout.width.to_string())
    buf.write_string(" h: ")
    buf.write_string(layout.height.to_string())
    buf.write_string("] (NodeId(")
    buf.write_string(nid.key().to_string())
    buf.write_string("))\n")
    let bar = if has_sibling { "│   " } else { "    " }
    let next_prefix = prefix + bar
    let children = tree.children(nid)
    let n = children.length()
    for i in 0..<n {
      write_node(tree, children[i], i < n - 1, next_prefix, buf)
    }
  }
  write_node(self, root, false, "", buf)
  buf.to_string()
}
