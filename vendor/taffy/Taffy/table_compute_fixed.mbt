/// - **Overlay**: c-procedural — CSS `table-layout: fixed` column-width assignment helper.

///|
/// Fixed table-layout percentage quirks (CSS 2.1 §17.5.2.1 / Tables 3 lite).
/// Length columns lock; % resolves against assignable width (or 0 if indefinite);
/// auto columns share leftover; over-100% % renormalizes; no uniform scale of px+% mix.

///|
#derive(Eq, Debug)
pub(all) enum TableColHintKind {
  ColAuto
  ColLength
  ColPercent
}

///|
fn table_dim_hint_kind(dim : Dimension) -> TableColHintKind {
  match dim {
    Length(_) => ColLength
    Percent(_) => ColPercent
    _ => ColAuto
  }
}

///|
/// First-row / col-seed width Dimension for column `ci` (Auto if unknown).
fn table_fixed_col_dim(
  tree : LayoutTree,
  col_nodes : Array[NodeId],
  places : Array[TableCellPlace],
  ci : Int32,
) -> Dimension {
  if ci < col_nodes.length() {
    let d = tree.require(col_nodes[ci]).style.width
    match d {
      Length(_) | Percent(_) => return d
      _ => ()
    }
  }
  for p in places {
    if p.row_i == 0 && p.col_i <= ci && ci < p.col_i + p.colspan {
      let d = tree.require(p.cell).style.width
      match d {
        Length(v) =>
          if p.colspan == 1 {
            return Length(v)
          } else {
            return Length(v / p.colspan.to_double())
          }
        Percent(pct) =>
          if p.colspan == 1 {
            return Percent(pct)
          } else {
            return Percent(pct / p.colspan.to_double())
          }
        _ => ()
      }
    }
  }
  Auto
}

///|
/// Resolve fixed column tracks into `col_widths` (mutated in place).
/// When `assignable` is None (indefinite table width), Percent → 0.
fn table_fixed_assign_columns(
  tree : LayoutTree,
  col_nodes : Array[NodeId],
  places : Array[TableCellPlace],
  col_widths : Array[Double],
  assignable : Double?,
) -> Unit {
  let n = col_widths.length()
  if n == 0 {
    return
  }
  let kinds : Array[TableColHintKind] = Array::make(n, ColAuto)
  let hints : Array[Double] = Array::make(n, 0.0)
  let basis = match assignable {
    Some(v) => v
    None => 0.0
  }
  for i in 0..<n {
    let dim = table_fixed_col_dim(tree, col_nodes, places, i)
    kinds[i] = table_dim_hint_kind(dim)
    match dim {
      Length(v) => hints[i] = if v < 0.0 { 0.0 } else { v }
      Percent(p) =>
        match assignable {
          None => hints[i] = 0.0
          Some(_) => {
            let v = p * basis
            hints[i] = if v < 0.0 { 0.0 } else { v }
          }
        }
      _ => hints[i] = 0.0
    }
    if hints[i] < col_widths[i] && kinds[i] == ColLength {
      hints[i] = col_widths[i]
    } else if kinds[i] != ColAuto && hints[i] > col_widths[i] {
      ()
    } else if kinds[i] == ColAuto && col_widths[i] > 0.0 {
      match assignable {
        None => hints[i] = col_widths[i]
        Some(_) => ()
      }
    }
  }
  match assignable {
    None =>
      for i in 0..<n {
        col_widths[i] = hints[i]
      }
    Some(target) => {
      let mut sum_len = 0.0
      let mut sum_pct = 0.0
      let mut n_auto = 0
      for i in 0..<n {
        match kinds[i] {
          ColLength => sum_len = sum_len + hints[i]
          ColPercent => sum_pct = sum_pct + hints[i]
          ColAuto => n_auto = n_auto + 1
        }
      }
      let mut rem = target - sum_len
      if rem < 0.0 {
        rem = 0.0
      }
      if sum_pct > rem && sum_pct > 0.0 {
        let scale = rem / sum_pct
        for i in 0..<n {
          if kinds[i] == ColPercent {
            hints[i] = hints[i] * scale
          }
        }
        rem = 0.0
      } else {
        rem = rem - sum_pct
        if rem < 0.0 {
          rem = 0.0
        }
      }
      if n_auto > 0 {
        let each = rem / n_auto.to_double()
        for i in 0..<n {
          if kinds[i] == ColAuto {
            hints[i] = each
          }
        }
      } else if rem > 0.0 {
        if sum_len > 0.0 {
          for i in 0..<n {
            if kinds[i] == ColLength {
              hints[i] = hints[i] + rem * (hints[i] / sum_len)
            }
          }
        } else if sum_pct > 0.0 {
          let mut pct_now = 0.0
          for i in 0..<n {
            if kinds[i] == ColPercent {
              pct_now = pct_now + hints[i]
            }
          }
          if pct_now > 0.0 {
            for i in 0..<n {
              if kinds[i] == ColPercent {
                hints[i] = hints[i] + rem * (hints[i] / pct_now)
              }
            }
          }
        } else {
          let each = rem / n.to_double()
          for i in 0..<n {
            hints[i] = hints[i] + each
          }
        }
      }
      for i in 0..<n {
        col_widths[i] = hints[i]
      }
    }
  }
}
