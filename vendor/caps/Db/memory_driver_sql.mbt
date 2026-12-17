///|
fn execute_single_sql(
  conn : WebOpfsMockConn,
  raw_stmt : String,
  bindings : Array[SqlValue],
) -> Array[SqlRow] raise DbError {
  let mut s = strip_sql_comments(raw_stmt)
  while s.has_suffix(";") {
    s = s[:s.length() - 1].trim().to_owned()
  }
  if s == "" {
    return []
  }
  match check_sql_authorizer(s) {
    Ok(_) => ()
    Err(e) => raise DbError::AuthorizerDenied(e)
  }
  let up = s.to_upper()
  if up.contains("FAIL_MIGRATION") {
    raise DbError::StepFailed("injected migration failure")
  }
  if up.has_prefix("SYNTAX ERROR") {
    raise DbError::PrepareFailed("syntax error near \"\{s}\"")
  }
  // Transactions / Savepoints
  if up == "BEGIN" || up.has_prefix("BEGIN ") || up == "BEGIN TRANSACTION" {
    conn.tx_depth = conn.tx_depth + 1
    conn.begin_savepoint("__caps_tx_\{conn.tx_depth}")
    return []
  }
  if up == "COMMIT" ||
    up == "COMMIT TRANSACTION" ||
    up == "END" ||
    up == "END TRANSACTION" {
    if conn.tx_depth > 0 {
      let sp = "__caps_tx_\{conn.tx_depth}"
      conn.tx_depth = conn.tx_depth - 1
      conn.release_savepoint(sp) catch {
        _ => ()
      }
    }
    conn.notify_mutate()
    return []
  }
  if up == "ROLLBACK" || up == "ROLLBACK TRANSACTION" {
    if conn.tx_depth > 0 {
      let sp = "__caps_tx_\{conn.tx_depth}"
      conn.tx_depth = conn.tx_depth - 1
      conn.rollback_to_savepoint(sp) catch {
        _ => ()
      }
      conn.release_savepoint(sp) catch {
        _ => ()
      }
    }
    return []
  }
  if up.has_prefix("SAVEPOINT ") {
    let sp = unquote_ident(s[10:].trim().to_owned())
    conn.begin_savepoint(sp)
    return []
  }
  if up.has_prefix("RELEASE SAVEPOINT ") {
    let sp = unquote_ident(s[18:].trim().to_owned())
    conn.release_savepoint(sp)
    return []
  }
  if up.has_prefix("RELEASE ") {
    let sp = unquote_ident(s[8:].trim().to_owned())
    conn.release_savepoint(sp)
    return []
  }
  if up.has_prefix("ROLLBACK TO SAVEPOINT ") {
    let sp = unquote_ident(s[20:].trim().to_owned())
    conn.rollback_to_savepoint(sp)
    return []
  }
  if up.has_prefix("ROLLBACK TO ") {
    let sp = unquote_ident(s[12:].trim().to_owned())
    conn.rollback_to_savepoint(sp)
    return []
  }
  // PRAGMA user_version
  if up.has_prefix("PRAGMA ") {
    let body = s[7:].trim().to_owned()
    let b_up = body.to_upper()
    if b_up.has_prefix("USER_VERSION") {
      match body.find("=") {
        Some(eq) => {
          let val_s = body[eq + 1:].trim().to_owned()
          let v = match parse_i64_opt(val_s) {
            Some(n) => n.to_int()
            None => raise DbError::StepFailed("invalid user_version")
          }
          conn.user_ver = v
          conn.notify_mutate()
          return []
        }
        None =>
          return [
            {
              columns: ["user_version"],
              values: [Int64(conn.user_ver.to_int64())],
            },
          ]
      }
    }
    return []
  }
  if up == "SELECT SQLITE_VERSION()" || up.has_prefix("SELECT SQLITE_VERSION()") {
    return [{ columns: ["sqlite_version()"], values: [Text("3.45.0-app")], }]
  }
  if up.has_prefix("CREATE TABLE ") {
    parse_create_table_stmt(conn, s)
    return []
  }
  if up.has_prefix("CREATE INDEX ") || up.has_prefix("CREATE UNIQUE INDEX ") {
    return []
  }
  if up.has_prefix("DROP TABLE ") {
    let mut rest = s[11:].trim().to_owned()
    if rest.to_upper().has_prefix("IF EXISTS ") {
      rest = rest[10:].trim().to_owned()
    }
    let key = unquote_ident(rest).to_lower()
    conn.tables.remove(key)
    conn.notify_mutate()
    return []
  }
  // INSERT
  if up.has_prefix("INSERT ") {
    let mut or_replace = false
    let mut or_ignore = false
    let into_idx = match find_keyword_ci(s, "INTO") {
      Some(i) => i
      None => raise DbError::PrepareFailed("INSERT missing INTO")
    }
    let prefix_up = s[:into_idx].to_upper()
    if prefix_up.contains("OR REPLACE") {
      or_replace = true
    } else if prefix_up.contains("OR IGNORE") {
      or_ignore = true
    }
    let after_into = s[into_idx + 4:].trim().to_owned()
    let values_idx = match find_keyword_ci(after_into, "VALUES") {
      Some(v) => v
      None => raise DbError::PrepareFailed("INSERT missing VALUES")
    }
    let head = after_into[:values_idx].trim().to_owned()
    let (tname, target_cols) : (String, Array[String]?) = match head.find("(") {
      Some(p0) => {
        let p1 = find_matching_paren(head, p0).unwrap_or(head.length())
        let cols : Array[String] = []
        for c in split_top_level_commas(head[p0 + 1:p1].to_owned()) {
          cols.push(unquote_ident(c))
        }
        (unquote_ident(head[:p0].to_owned()), Some(cols))
      }
      None => (unquote_ident(head), None)
    }
    let tbl = match conn.tables.get(tname.to_lower()) {
      Some(t) => t
      None => raise DbError::StepFailed("no such table: \{tname}")
    }
    let mut vals_part = after_into[values_idx + 6:].trim().to_owned()
    match find_keyword_ci(vals_part, "ON") {
      Some(on_idx) => {
        let after_on = vals_part[on_idx + 2:].trim().to_upper()
        if after_on.has_prefix("CONFLICT") {
          or_replace = true
          vals_part = vals_part[:on_idx].trim().to_owned()
        }
      }
      None => ()
    }
    let bind_cursor = Ref(0)
    let mut pos = 0
    let mut chg = 0
    while pos < vals_part.length() {
      let open_p = match vals_part[pos:].find("(") {
        Some(rel) => pos + rel
        None => break
      }
      let close_p = match find_matching_paren(vals_part, open_p) {
        Some(cp) => cp
        None => raise DbError::PrepareFailed("unclosed VALUES (...)")
      }
      let tuple_s = vals_part[open_p + 1:close_p].to_owned()
      let raw_exprs = split_top_level_commas(tuple_s)
      let row_vals : Array[SqlValue] = Array::make(tbl.columns.length(), Null)
      match target_cols {
        Some(tcols) =>
          for ei in 0..<raw_exprs.length() {
            let v = eval_sql_expr(raw_exprs[ei], bindings, bind_cursor, [], [])
            if ei < tcols.length() {
              let tc = tcols[ei].to_lower()
              for ci in 0..<tbl.columns.length() {
                if tbl.columns[ci].to_lower() == tc {
                  row_vals[ci] = v
                  break
                }
              }
            }
          }
        None =>
          for ei in 0..<raw_exprs.length() {
            let v = eval_sql_expr(raw_exprs[ei], bindings, bind_cursor, [], [])
            if ei < row_vals.length() {
              row_vals[ei] = v
            }
          }
      }
      if tbl.auto_inc && tbl.pk_cols.length() == 1 {
        let pk_i = tbl.pk_cols[0]
        if pk_i < row_vals.length() && row_vals[pk_i] is Null {
          row_vals[pk_i] = Int64(tbl.next_rowid)
          conn.last_rowid = tbl.next_rowid
          tbl.next_rowid = tbl.next_rowid + 1L
        } else if pk_i < row_vals.length() {
          match row_vals[pk_i] {
            Int64(v) => {
              conn.last_rowid = v
              if v >= tbl.next_rowid {
                tbl.next_rowid = v + 1L
              }
            }
            _ => {
              conn.last_rowid = tbl.next_rowid
              tbl.next_rowid = tbl.next_rowid + 1L
            }
          }
        }
      } else {
        conn.last_rowid = tbl.next_rowid
        tbl.next_rowid = tbl.next_rowid + 1L
      }
      let mut dup_idx : Int32? = None
      if tbl.pk_cols.length() > 0 {
        for ri in 0..<tbl.rows.length() {
          let existing = tbl.rows[ri]
          let mut match_pk = true
          for pk_i in tbl.pk_cols {
            if sql_val_cmp(existing[pk_i], row_vals[pk_i]) != 0 {
              match_pk = false
              break
            }
          }
          if match_pk {
            dup_idx = Some(ri)
            break
          }
        }
      }
      match dup_idx {
        Some(ri) =>
          if or_replace {
            tbl.rows[ri] = row_vals
            chg = chg + 1
          } else if !or_ignore {
            raise DbError::ConstraintViolation(
              "UNIQUE constraint failed on \{tname}",
            )
          }
        None => {
          tbl.rows.push(row_vals)
          chg = chg + 1
        }
      }
      pos = close_p + 1
    }
    conn.changes_count = chg
    conn.notify_mutate()
    return []
  }
  // SELECT
  if up.has_prefix("SELECT ") {
    let from_idx = match find_keyword_ci(s, "FROM") {
      Some(i) => i
      None => {
        // Constant projection e.g. SELECT 1, ?
        let proj = split_top_level_commas(s[7:].trim().to_owned())
        let cols : Array[String] = []
        let vals : Array[SqlValue] = []
        let bc = Ref(0)
        for p in proj {
          let (expr, col_alias) = match find_keyword_ci(p, "AS") {
            Some(ai) =>
              (p[:ai].trim().to_owned(), unquote_ident(p[ai + 2:].to_owned()))
            None => (p, p)
          }
          cols.push(col_alias)
          vals.push(eval_sql_expr(expr, bindings, bc, [], []))
        }
        return [{ columns: cols, values: vals, }]
      }
    }
    let proj_s = s[7:from_idx].trim().to_owned()
    let after_from = s[from_idx + 4:].trim().to_owned()
    let where_idx = find_keyword_ci(after_from, "WHERE")
    let order_idx = find_keyword_ci(after_from, "ORDER")
    let limit_idx = find_keyword_ci(after_from, "LIMIT")
    let mut tbl_end = after_from.length()
    match where_idx {
      Some(w) if w < tbl_end => tbl_end = w
      _ => ()
    }
    match order_idx {
      Some(o) if o < tbl_end => tbl_end = o
      _ => ()
    }
    match limit_idx {
      Some(l) if l < tbl_end => tbl_end = l
      _ => ()
    }
    let tbl_ref = after_from[:tbl_end].trim().to_owned()
    let tname = match tbl_ref.find(" ") {
      Some(sp) => unquote_ident(tbl_ref[:sp].to_owned())
      None => unquote_ident(tbl_ref)
    }
    let tbl = match conn.tables.get(tname.to_lower()) {
      Some(t) => t
      None => raise DbError::StepFailed("no such table: \{tname}")
    }
    let bc = Ref(0)
    let where_groups : Array[Array[WherePred]] = match where_idx {
      Some(wi) => {
        let mut w_end = after_from.length()
        match order_idx {
          Some(oi) if oi > wi && oi < w_end => w_end = oi
          _ => ()
        }
        match limit_idx {
          Some(li) if li > wi && li < w_end => w_end = li
          _ => ()
        }
        compile_where_clauses(
          after_from[wi + 5:w_end].trim().to_owned(),
          bindings,
          bc,
        )
      }
      None => []
    }
    let matched : Array[Array[SqlValue]] = []
    for r in tbl.rows {
      if eval_where_row(where_groups, tbl.columns, r) {
        matched.push(r)
      }
    }
    // ORDER BY
    match order_idx {
      Some(oi) => {
        let ob_body_start = match find_keyword_ci(after_from, "BY", start=oi) {
          Some(bi) => bi + 2
          None => oi + 5
        }
        let ob_end = match limit_idx {
          Some(li) if li > ob_body_start => li
          _ => after_from.length()
        }
        let order_spec = after_from[ob_body_start:ob_end].trim().to_owned()
        let first_item = split_top_level_commas(order_spec)[0]
        let desc = first_item.to_upper().has_suffix(" DESC")
        let ocol = if desc {
          unquote_ident(first_item[:first_item.length() - 5].to_owned())
        } else if first_item.to_upper().has_suffix(" ASC") {
          unquote_ident(first_item[:first_item.length() - 4].to_owned())
        } else {
          unquote_ident(first_item)
        }
        let ocol_l = ocol.to_lower()
        let mut o_ci = -1
        for i in 0..<tbl.columns.length() {
          if tbl.columns[i].to_lower() == ocol_l {
            o_ci = i
            break
          }
        }
        if o_ci >= 0 {
          matched.sort_by(fn(a, b) {
            let va = if o_ci < a.length() { a[o_ci] } else { Null }
            let vb = if o_ci < b.length() { b[o_ci] } else { Null }
            let c = sql_val_cmp(va, vb)
            if desc {
              -c
            } else {
              c
            }
          })
        }
      }
      None => ()
    }
    // LIMIT / OFFSET
    let mut lim : Int32? = None
    let mut off = 0
    match limit_idx {
      Some(li) => {
        let lim_s = after_from[li + 5:].trim().to_owned()
        match find_keyword_ci(lim_s, "OFFSET") {
          Some(ofi) => {
            lim = match
              eval_sql_expr(lim_s[:ofi].to_owned(), bindings, bc, [], []) {
              Int64(n) => Some(n.to_int())
              _ => None
            }
            off = match
              eval_sql_expr(lim_s[ofi + 6:].to_owned(), bindings, bc, [], []) {
              Int64(n) => n.to_int()
              _ => 0
            }
          }
          None =>
            lim = match eval_sql_expr(lim_s, bindings, bc, [], []) {
              Int64(n) => Some(n.to_int())
              _ => None
            }
        }
      }
      None => ()
    }
    let sliced : Array[Array[SqlValue]] = []
    for idx in off..<matched.length() {
      match lim {
        Some(l) if sliced.length() >= l => break
        _ => sliced.push(matched[idx])
      }
    }
    let proj_up = proj_s.to_upper()
    if proj_up == "COUNT(*)" || proj_up.has_prefix("COUNT(*) ") {
      return [
        { columns: ["COUNT(*)"], values: [Int64(matched.length().to_int64())], },
      ]
    }
    if proj_s == "*" {
      let out : Array[SqlRow] = []
      for r in sliced {
        out.push({ columns: tbl.columns.copy(), values: r.copy(), })
      }
      return out
    }
    let items = split_top_level_commas(proj_s)
    let out_cols : Array[String] = []
    for it in items {
      match find_keyword_ci(it, "AS") {
        Some(ai) => out_cols.push(unquote_ident(it[ai + 2:].to_owned()))
        None => {
          let id = unquote_ident(it)
          let clean = match id.rev_find(".") {
            Some(d) => id[d + 1:].to_owned()
            None => id
          }
          out_cols.push(clean)
        }
      }
    }
    let out : Array[SqlRow] = []
    for r in sliced {
      let row_vals : Array[SqlValue] = []
      for it in items {
        let expr = match find_keyword_ci(it, "AS") {
          Some(ai) => it[:ai].trim().to_owned()
          None => it.trim().to_owned()
        }
        row_vals.push(eval_sql_expr(expr, bindings, bc, tbl.columns, r))
      }
      out.push({ columns: out_cols.copy(), values: row_vals, })
    }
    return out
  }
  // UPDATE
  if up.has_prefix("UPDATE ") {
    let set_idx = match find_keyword_ci(s, "SET") {
      Some(i) => i
      None => raise DbError::PrepareFailed("UPDATE missing SET")
    }
    let tname = unquote_ident(s[7:set_idx].to_owned())
    let tbl = match conn.tables.get(tname.to_lower()) {
      Some(t) => t
      None => raise DbError::StepFailed("no such table: \{tname}")
    }
    let after_set = s[set_idx + 3:].trim().to_owned()
    let (assign_s, where_s) = match find_keyword_ci(after_set, "WHERE") {
      Some(wi) =>
        (
          after_set[:wi].trim().to_owned(),
          Some(after_set[wi + 5:].trim().to_owned()),
        )
      None => (after_set, None)
    }
    let assigns : Array[(Int32, String)] = []
    let bc = Ref(0)
    let assign_vals : Array[(Int32, SqlValue)] = []
    for part in split_top_level_commas(assign_s) {
      match part.find("=") {
        Some(ei) => {
          let cname = unquote_ident(part[:ei].to_owned()).to_lower()
          let v = eval_sql_expr(
            part[ei + 1:].trim().to_owned(),
            bindings,
            bc,
            [],
            [],
          )
          for ci in 0..<tbl.columns.length() {
            if tbl.columns[ci].to_lower() == cname {
              assigns.push((ci, part[ei + 1:].trim().to_owned()))
              assign_vals.push((ci, v))
              break
            }
          }
        }
        None => ()
      }
    }
    ignore(assigns)
    let where_groups = match where_s {
      Some(ws) => compile_where_clauses(ws, bindings, bc)
      None => []
    }
    let mut chg = 0
    for r in tbl.rows {
      if eval_where_row(where_groups, tbl.columns, r) {
        for av in assign_vals {
          let (ci, v) = av
          if ci < r.length() {
            r[ci] = v
          }
        }
        chg = chg + 1
      }
    }
    conn.changes_count = chg
    conn.notify_mutate()
    return []
  }
  // DELETE
  if up.has_prefix("DELETE ") {
    let from_idx = match find_keyword_ci(s, "FROM") {
      Some(i) => i
      None => raise DbError::PrepareFailed("DELETE missing FROM")
    }
    let after_from = s[from_idx + 4:].trim().to_owned()
    let (tname_s, where_s) = match find_keyword_ci(after_from, "WHERE") {
      Some(wi) =>
        (
          after_from[:wi].trim().to_owned(),
          Some(after_from[wi + 5:].trim().to_owned()),
        )
      None => (after_from, None)
    }
    let tname = unquote_ident(tname_s)
    let tbl = match conn.tables.get(tname.to_lower()) {
      Some(t) => t
      None => raise DbError::StepFailed("no such table: \{tname}")
    }
    let bc = Ref(0)
    let where_groups = match where_s {
      Some(ws) => compile_where_clauses(ws, bindings, bc)
      None => []
    }
    let kept : Array[Array[SqlValue]] = []
    let mut chg = 0
    for r in tbl.rows {
      if eval_where_row(where_groups, tbl.columns, r) {
        chg = chg + 1
      } else {
        kept.push(r)
      }
    }
    tbl.rows.clear()
    for r in kept {
      tbl.rows.push(r)
    }
    conn.changes_count = chg
    conn.notify_mutate()
    return []
  }
  raise DbError::PrepareFailed("unsupported statement: \{s}")
}

///|
