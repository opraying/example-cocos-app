/// - **Overlay**: builder-values — CSS shorthand parsers (grid templates, areas, repeat/minmax, table, writing modes) for `LayoutStyle`.

///|
/// `LayoutStyle::with_writing_direction` layout helper.
pub fn LayoutStyle::with_writing_direction(
  self : LayoutStyle,
  writing_direction : WritingDirection,
) -> LayoutStyle {
  { ..self, writing_direction, }
}

///|
/// `LayoutStyle::with_writing_mode` layout helper.
pub fn LayoutStyle::with_writing_mode(
  self : LayoutStyle,
  writing_mode : WritingMode,
) -> LayoutStyle {
  { ..self, writing_mode, }
}

///|
/// Inline-start X for a placed box in a horizontal writing mode (physical).
pub fn inline_start_x(
  content_w : Double,
  pad_left : Double,
  placed_w : Double,
  margin_left : Double,
  margin_right : Double,
  rtl : Bool,
) -> Double {
  if rtl {
    pad_left + content_w - placed_w - margin_right
  } else {
    pad_left + margin_left
  }
}

///|
/// `layout_style_clips` layout helper.
pub fn layout_style_clips(style : LayoutStyle) -> Bool {
  fn axis(o : LayoutOverflow) -> Bool {
    match o {
      Visible => false
      Hidden | Clip | Scroll => true
    }
  }
  axis(style.overflow_x) || axis(style.overflow_y)
}

///|
/// `LayoutStyle::with_border_collapse` layout helper.
pub fn LayoutStyle::with_border_collapse(
  self : LayoutStyle,
  border_collapse : BorderCollapse,
) -> LayoutStyle {
  { ..self, border_collapse, }
}

///|
/// `LayoutStyle::with_border` layout helper.
pub fn LayoutStyle::with_border(
  self : LayoutStyle,
  border : Edges,
) -> LayoutStyle {
  { ..self, border, }
}

///|
/// `LayoutStyle::with_colspan` layout helper.
pub fn LayoutStyle::with_colspan(
  self : LayoutStyle,
  colspan : Int32,
) -> LayoutStyle {
  let n = if colspan < 1 { 1 } else { colspan }
  { ..self, colspan: n, }
}

///|
/// `LayoutStyle::with_rowspan` layout helper.
pub fn LayoutStyle::with_rowspan(
  self : LayoutStyle,
  rowspan : Int32,
) -> LayoutStyle {
  let n = if rowspan < 1 { 1 } else { rowspan }
  { ..self, rowspan: n, }
}

///|
/// `LayoutStyle::with_caption_side` layout helper.
pub fn LayoutStyle::with_caption_side(
  self : LayoutStyle,
  caption_side : CaptionSide,
) -> LayoutStyle {
  { ..self, caption_side, }
}

///|
/// `LayoutStyle::with_vertical_align` layout helper.
pub fn LayoutStyle::with_vertical_align(
  self : LayoutStyle,
  vertical_align : VerticalAlign,
) -> LayoutStyle {
  { ..self, vertical_align, }
}

///|
/// `LayoutStyle::with_table_layout` layout helper.
pub fn LayoutStyle::with_table_layout(
  self : LayoutStyle,
  table_layout : TableLayout,
) -> LayoutStyle {
  { ..self, table_layout, }
}

///|
/// `LayoutStyle::with_empty_cells` layout helper.
pub fn LayoutStyle::with_empty_cells(
  self : LayoutStyle,
  empty_cells : EmptyCells,
) -> LayoutStyle {
  { ..self, empty_cells, }
}

///|
/// `LayoutStyle::with_visibility` layout helper.
pub fn LayoutStyle::with_visibility(
  self : LayoutStyle,
  visibility : Visibility,
) -> LayoutStyle {
  { ..self, visibility, }
}

///|
/// `LayoutStyle::with_border_style` layout helper.
pub fn LayoutStyle::with_border_style(
  self : LayoutStyle,
  border_style : BorderStyle,
) -> LayoutStyle {
  { ..self, border_style, }
}

///|
/// `LayoutStyle::with_border_color` layout helper.
pub fn LayoutStyle::with_border_color(
  self : LayoutStyle,
  border_color : UInt32,
) -> LayoutStyle {
  { ..self, border_color, }
}

///|
/// `LayoutStyle::with_justify_content` layout helper.
pub fn LayoutStyle::with_justify_content(
  self : LayoutStyle,
  justify_content : AlignContent,
) -> LayoutStyle {
  { ..self, justify_content, }
}

///|
/// `LayoutStyle::with_grid_auto_flow` layout helper.
pub fn LayoutStyle::with_grid_auto_flow(
  self : LayoutStyle,
  grid_auto_flow : GridAutoFlow,
) -> LayoutStyle {
  { ..self, grid_auto_flow, }
}

///|
/// `LayoutStyle::with_grid_template_areas` layout helper.
pub fn LayoutStyle::with_grid_template_areas(
  self : LayoutStyle,
  grid_template_areas : ArrayView[GridTemplateArea],
) -> LayoutStyle {
  { ..self, grid_template_areas: grid_template_areas.to_owned(), }
}

///|
/// Parse CSS `grid-template-areas` and assign it onto this style.
pub fn LayoutStyle::with_grid_template_areas_css(
  self : LayoutStyle,
  css : StringView,
) -> LayoutStyle {
  { ..self, grid_template_areas: parse_grid_template_areas(css), }
}

///|
/// Set explicit named grid column lines.
pub fn LayoutStyle::with_grid_template_column_names(
  self : LayoutStyle,
  names : ArrayView[Array[String]],
) -> LayoutStyle {
  { ..self, grid_template_column_names: names.to_owned(), }
}

///|
/// Set explicit named grid row lines.
pub fn LayoutStyle::with_grid_template_row_names(
  self : LayoutStyle,
  names : ArrayView[Array[String]],
) -> LayoutStyle {
  { ..self, grid_template_row_names: names.to_owned(), }
}

///|
/// Parse CSS `grid-template-columns` with optional bracketed `[line-name]` lists.
pub fn LayoutStyle::with_named_grid_template_columns_css(
  self : LayoutStyle,
  css : StringView,
) -> LayoutStyle {
  let (tracks, names) = parse_named_grid_tracks(css)
  { ..self, grid_template_columns: tracks, grid_template_column_names: names, }
}

///|
/// Parse CSS `grid-template-rows` with optional bracketed `[line-name]` lists.
pub fn LayoutStyle::with_named_grid_template_rows_css(
  self : LayoutStyle,
  css : StringView,
) -> LayoutStyle {
  let (tracks, names) = parse_named_grid_tracks(css)
  { ..self, grid_template_rows: tracks, grid_template_row_names: names, }
}

///|
/// `LayoutStyle::with_grid_column_line` layout helper.
pub fn LayoutStyle::with_grid_column_line(
  self : LayoutStyle,
  start : GridLine,
  end : GridLine,
) -> LayoutStyle {
  { ..self, grid_column_start: start, grid_column_end: end, }
}

///|
/// `LayoutStyle::with_grid_row_line` layout helper.
pub fn LayoutStyle::with_grid_row_line(
  self : LayoutStyle,
  start : GridLine,
  end : GridLine,
) -> LayoutStyle {
  { ..self, grid_row_start: start, grid_row_end: end, }
}

///|
/// `LayoutStyle::with_grid_area` layout helper.
pub fn LayoutStyle::with_grid_area(
  self : LayoutStyle,
  area : String?,
) -> LayoutStyle {
  { ..self, grid_area: area, }
}

///|
fn parse_signed_int_token(raw : String) -> Int32? {
  let s = raw.trim().to_owned()
  if s.length() == 0 {
    return None
  }
  let mut neg = false
  let mut idx = 0
  let mut acc = 0
  let mut digits = 0
  for c in s {
    if idx == 0 && (c == '-' || c == '+') {
      neg = c == '-'
      idx = idx + 1
      continue
    }
    let code = c.to_int()
    if code >= 48 && code <= 57 {
      acc = acc * 10 + (code - 48)
      digits = digits + 1
    } else {
      return None
    }
    idx = idx + 1
  }
  if digits == 0 {
    None
  } else if neg {
    Some(-acc)
  } else {
    Some(acc)
  }
}

///|
fn parse_double_token(raw : String) -> Double? {
  let s = raw.trim().to_owned()
  if s.length() == 0 {
    return None
  }
  let mut neg = false
  let mut idx = 0
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_div = 1.0
  let mut in_frac = false
  let mut digits = 0
  for c in s {
    if idx == 0 && (c == '-' || c == '+') {
      neg = c == '-'
      idx = idx + 1
      continue
    }
    if c == '.' && !in_frac {
      in_frac = true
      idx = idx + 1
      continue
    }
    let code = c.to_int()
    if code >= 48 && code <= 57 {
      let d = (code - 48).to_double()
      if in_frac {
        frac_div = frac_div * 10.0
        frac_part = frac_part + d / frac_div
      } else {
        int_part = int_part * 10.0 + d
      }
      digits = digits + 1
    } else {
      return None
    }
    idx = idx + 1
  }
  if digits == 0 {
    None
  } else {
    let v = int_part + frac_part
    Some(if neg { -v } else { v })
  }
}

///|
fn split_ws_tokens(s : StringView) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  let mut has = false
  for c in s {
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      if has {
        out.push(cur.to_string())
        cur.reset()
        has = false
      }
    } else {
      cur.write_char(c)
      has = true
    }
  }
  if has {
    out.push(cur.to_string())
  }
  out
}

///|
/// Parse a single CSS grid line token (`auto`, `2`, `-1`, `span 2`, `header-start`, `col 2`).
pub fn GridLine::parse(raw : StringView) -> GridLine {
  let toks = split_ws_tokens(raw)
  if toks.length() == 0 {
    return GridLineAuto
  }
  if toks.length() == 1 {
    let t = toks[0]
    if t == "auto" {
      return GridLineAuto
    }
    if t.has_prefix("span_") || t.has_prefix("span-") {
      let rest = t.clamped_view(start=5).to_owned()
      match parse_signed_int_token(rest) {
        Some(n) if n >= 1 => return GridLineSpan(n)
        _ => ()
      }
    }
    match parse_signed_int_token(t) {
      Some(n) => return if n == 0 { GridLineAuto } else { GridLineIndex(n) }
      None => return GridLineNamed(t, 0)
    }
  }
  if toks.length() == 2 {
    if toks[0] == "span" {
      match parse_signed_int_token(toks[1]) {
        Some(n) if n >= 1 => return GridLineSpan(n)
        None => return GridLineNamedSpan(toks[1], 1)
        _ => ()
      }
    } else if toks[1] == "span" {
      match parse_signed_int_token(toks[0]) {
        Some(n) if n >= 1 => return GridLineSpan(n)
        None => return GridLineNamedSpan(toks[0], 1)
        _ => ()
      }
    }
    match parse_signed_int_token(toks[0]) {
      Some(occ) if occ != 0 => return GridLineNamed(toks[1], occ)
      _ => ()
    }
    match parse_signed_int_token(toks[1]) {
      Some(occ) if occ != 0 => return GridLineNamed(toks[0], occ)
      _ => ()
    }
  }
  if toks.length() == 3 {
    if toks[0] == "span" {
      match parse_signed_int_token(toks[1]) {
        Some(n) if n >= 1 => return GridLineNamedSpan(toks[2], n)
        _ => ()
      }
      match parse_signed_int_token(toks[2]) {
        Some(n) if n >= 1 => return GridLineNamedSpan(toks[1], n)
        _ => ()
      }
    } else if toks[2] == "span" {
      match parse_signed_int_token(toks[0]) {
        Some(n) if n >= 1 => return GridLineNamedSpan(toks[1], n)
        _ => ()
      }
      match parse_signed_int_token(toks[1]) {
        Some(n) if n >= 1 => return GridLineNamedSpan(toks[0], n)
        _ => ()
      }
    }
  }
  GridLineAuto
}

///|
/// Parse CSS `grid-column` / `grid-row` shorthand (`start / end` or single token).
pub fn parse_grid_line_pair(raw : StringView) -> (GridLine, GridLine) {
  let parts : Array[String] = []
  let cur = StringBuilder()
  for c in raw {
    if c == '/' {
      parts.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(c)
    }
  }
  parts.push(cur.to_string())
  if parts.length() == 1 {
    let s = GridLine::parse(parts[0])
    // In CSS Grid, `grid-column: header` (custom-ident) sets BOTH start & end
    // to that ident so `header-start` / `header-end` implicit lines work!
    match s {
      GridLineNamed(name, 0) | GridLineNamed(name, 1) =>
        (GridLineNamed(name, 0), GridLineNamed(name, 0))
      _ => (s, GridLineAuto)
    }
  } else {
    (GridLine::parse(parts[0]), GridLine::parse(parts[1]))
  }
}

///|
fn is_null_cell_token(tok : String) -> Bool {
  if tok.length() == 0 {
    return true
  }
  for c in tok {
    if c != '.' {
      return false
    }
  }
  true
}

///|
/// Parse CSS `grid-template-areas` string (`"header header" "nav main" ". footer"`)
/// into rectangular `GridTemplateArea` bounds. Also accepts newline/semicolon-separated rows.
pub fn parse_grid_template_areas(css : StringView) -> Array[GridTemplateArea] {
  let rows : Array[Array[String]] = []
  let mut in_quote : Char? = None
  let cur = StringBuilder()
  let mut saw_quoted = false
  for c in css {
    match in_quote {
      Some(q) =>
        if c == q {
          let row_toks = split_ws_tokens(cur.to_string())
          if row_toks.length() > 0 {
            rows.push(row_toks)
          }
          cur.reset()
          in_quote = None
        } else {
          cur.write_char(c)
        }
      None =>
        if c == '"' || c == '\'' {
          saw_quoted = true
          in_quote = Some(c)
          cur.reset()
        }
    }
  }
  if !saw_quoted {
    let line_buf = StringBuilder()
    for c in css {
      if c == '\n' || c == ';' {
        let toks = split_ws_tokens(line_buf.to_string())
        if toks.length() > 0 {
          rows.push(toks)
        }
        line_buf.reset()
      } else {
        line_buf.write_char(c)
      }
    }
    let tail = split_ws_tokens(line_buf.to_string())
    if tail.length() > 0 {
      rows.push(tail)
    }
  }
  let areas : Array[GridTemplateArea] = []
  let seen : Map[String, Int32] = Map([])
  for r in 0..<rows.length() {
    let row = rows[r]
    for c in 0..<row.length() {
      let name = row[c]
      if is_null_cell_token(name) {
        continue
      }
      match seen.get(name) {
        None => {
          let idx = areas.length()
          seen.set(name, idx)
          areas.push({
            name,
            row_start: r,
            row_end: r + 1,
            column_start: c,
            column_end: c + 1,
          })
        }
        Some(idx) => {
          let prev = areas[idx]
          let rs = if r < prev.row_start { r } else { prev.row_start }
          let re = if r + 1 > prev.row_end { r + 1 } else { prev.row_end }
          let cs = if c < prev.column_start { c } else { prev.column_start }
          let ce = if c + 1 > prev.column_end { c + 1 } else { prev.column_end }
          areas[idx] = {
            name,
            row_start: rs,
            row_end: re,
            column_start: cs,
            column_end: ce,
          }
        }
      }
    }
  }
  areas
}

///|
fn parse_grid_dimension_token(raw : String) -> Dimension {
  let s = raw.trim().to_lower().to_owned()
  if s == "auto" {
    return Auto
  }
  if s == "min-content" {
    return MinContent
  }
  if s == "max-content" {
    return MaxContent
  }
  if s == "fit-content" {
    return FitContentKeyword
  }
  if s == "stretch" {
    return Stretch
  }
  if s.has_prefix("fit-content(") && s.has_suffix(")") {
    let inner = s.clamped_view(start=12, end=s.length() - 1).trim().to_owned()
    if inner.has_suffix("%") {
      let num = inner.clamped_view(end=inner.length() - 1).to_owned()
      match parse_double_token(num) {
        Some(v) => return FitContentPercent(v / 100.0)
        None => ()
      }
    } else if inner.has_suffix("px") {
      let num = inner.clamped_view(end=inner.length() - 2).to_owned()
      match parse_double_token(num) {
        Some(v) => return FitContent(v)
        None => ()
      }
    } else {
      match parse_double_token(inner) {
        Some(v) => return FitContent(v)
        None => ()
      }
    }
  }
  if s.has_suffix("px") {
    let num = s.clamped_view(end=s.length() - 2).to_owned()
    match parse_double_token(num) {
      Some(v) => return Length(v)
      None => ()
    }
  } else if s.has_suffix("fr") {
    let num = s.clamped_view(end=s.length() - 2).to_owned()
    match parse_double_token(num) {
      Some(v) => return Fr(v)
      None => ()
    }
  } else if s.has_suffix("%") {
    let num = s.clamped_view(end=s.length() - 1).to_owned()
    match parse_double_token(num) {
      Some(v) => return Percent(v / 100.0)
      None => ()
    }
  } else {
    match parse_double_token(s) {
      Some(v) => return Length(v)
      None => ()
    }
  }
  Auto
}

///|
fn parse_grid_track_token(raw : String) -> GridTrackSize {
  let s = raw.trim().to_owned()
  let lower = s.to_lower()
  if lower.has_prefix("repeat(") && lower.has_suffix(")") {
    let inner = s.clamped_view(start=7, end=s.length() - 1).to_owned()
    let mut comma_idx = -1
    let mut depth = 0
    let mut idx = 0
    for c in inner {
      if c == '(' {
        depth = depth + 1
      } else if c == ')' {
        if depth > 0 {
          depth = depth - 1
        }
      } else if c == ',' && depth == 0 {
        comma_idx = idx
        break
      }
      idx = idx + 1
    }
    if comma_idx > 0 {
      let head = inner
        .clamped_view(start=0, end=comma_idx)
        .trim()
        .to_lower()
        .to_owned()
      let tail = inner.clamped_view(start=comma_idx + 1).trim().to_owned()
      let (sub_tracks, _) = parse_named_grid_tracks(tail)
      if head == "auto-fill" {
        return Repeat(AutoFill, sub_tracks)
      } else if head == "auto-fit" {
        return Repeat(AutoFit, sub_tracks)
      } else {
        match parse_double_token(head) {
          Some(v) => {
            let n = v.to_int()
            return Repeat(Count(if n < 0 { 0 } else { n }), sub_tracks)
          }
          None => ()
        }
      }
    }
  }
  if lower.has_prefix("minmax(") && lower.has_suffix(")") {
    let inner = s.clamped_view(start=7, end=s.length() - 1).to_owned()
    let parts : Array[String] = []
    let cur = StringBuilder()
    let mut depth = 0
    for c in inner {
      if c == '(' {
        depth = depth + 1
        cur.write_char(c)
      } else if c == ')' {
        if depth > 0 {
          depth = depth - 1
        }
        cur.write_char(c)
      } else if c == ',' && depth == 0 {
        parts.push(cur.to_string())
        cur.reset()
      } else {
        cur.write_char(c)
      }
    }
    parts.push(cur.to_string())
    if parts.length() == 2 {
      return GridTrackSize::minmax(
        parse_grid_dimension_token(parts[0]),
        parse_grid_dimension_token(parts[1]),
      )
    }
  }
  GridTrackSize::simple(parse_grid_dimension_token(s))
}

///|
/// Parse CSS `grid-template-columns` / `grid-template-rows` with optional
/// bracketed `[line-name ...]` line name lists into `(tracks, line_names)`.
/// `line_names` has length `tracks.length() + 1` whenever any tracks or names exist.
pub fn parse_named_grid_tracks(
  css : StringView,
) -> (Array[GridTrackSize], Array[Array[String]]) {
  let tracks : Array[GridTrackSize] = []
  let line_names : Array[Array[String]] = []
  let mut pending_names : Array[String] = []
  let mut i = 0
  let chars : Array[Char] = []
  for c in css {
    chars.push(c)
  }
  let len = chars.length()
  while i < len {
    let c = chars[i]
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      i = i + 1
      continue
    }
    if c == '[' {
      i = i + 1
      let buf = StringBuilder()
      while i < len && chars[i] != ']' {
        buf.write_char(chars[i])
        i = i + 1
      }
      if i < len && chars[i] == ']' {
        i = i + 1
      }
      for nm in split_ws_tokens(buf.to_string()) {
        pending_names.push(nm)
      }
    } else {
      let buf = StringBuilder()
      let mut depth = 0
      while i < len {
        let ch = chars[i]
        if ch == '(' {
          depth = depth + 1
          buf.write_char(ch)
          i = i + 1
        } else if ch == ')' {
          if depth > 0 {
            depth = depth - 1
          }
          buf.write_char(ch)
          i = i + 1
        } else if depth == 0 &&
          (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '[') {
          break
        } else {
          buf.write_char(ch)
          i = i + 1
        }
      }
      let tok = buf.to_string()
      if tok.length() > 0 {
        line_names.push(pending_names)
        pending_names = []
        tracks.push(parse_grid_track_token(tok))
      }
    }
  }
  if tracks.length() > 0 || pending_names.length() > 0 {
    line_names.push(pending_names)
  }
  (tracks, line_names)
}
