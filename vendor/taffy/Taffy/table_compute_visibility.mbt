/// - **Overlay**: c-procedural — CSS `visibility: collapse` helpers for table rows and columns.

///|
/// `visibility:collapse` for table-row / table-column (lite).
/// Collapsed tracks keep ghost preferred sizes for the other axis, but used
/// track size is 0. Differs from `display:none` (which drops the track from the
/// grid) and `visibility:hidden` (full used size, not painted by host).

///|
fn table_row_plan_collapsed(tree : LayoutTree, plan : TableRowPlan) -> Bool {
  match plan.row {
    Some(rn) => tree.require(rn).style.visibility == Visibility::Collapse
    None => false
  }
}

///|
fn table_col_node_collapsed(
  tree : LayoutTree,
  col_nodes : Array[NodeId],
  ci : Int32,
) -> Bool {
  if ci < col_nodes.length() {
    tree.require(col_nodes[ci]).style.visibility == Visibility::Collapse
  } else {
    false
  }
}

///|
/// Used track copy: collapsed → 0, else ghost.
fn table_used_tracks(
  ghost : Array[Double],
  collapsed : Array[Bool],
) -> Array[Double] {
  let n = ghost.length()
  let out : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    if collapsed[i] {
      out[i] = 0.0
    } else {
      out[i] = ghost[i]
    }
  }
  out
}

///|
fn table_sum_used(vals : Array[Double]) -> Double {
  let mut s = 0.0
  for v in vals {
    s = s + v
  }
  s
}
