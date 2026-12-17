///|
fn[Msg, R] apply_style_props(
  builder : @Ui.ViewBuilder[Msg, R],
  class? : String,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  match class {
    Some(c) if !c.is_empty() => {
      b = b.prop_str("class", c)
      if !c.contains("appearance-auto") {
        b = b.prop_str("chrome", encode_chrome_mode(Styled))
      }
    }
    _ => ()
  }
  b
}

///|
fn[Msg, R] apply_identity(
  builder : @Ui.ViewBuilder[Msg, R],
  key : String?,
  testid : String?,
  ref_ : @Ui.ElemRef[Unit]?,
  tooltip : String?,
  disabled : Bool?,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  match key {
    Some(k) if !k.is_empty() => b = b.key(k)
    _ => ()
  }
  match testid {
    Some(id) if !id.is_empty() =>
      b = b.attr("data-testid", id).prop_str("testid", id)
    _ => ()
  }
  match ref_ {
    Some(r) => b = b.ref_(r)
    Option::None => ()
  }
  match tooltip {
    Some(t) => b = b.attr("title", t).prop_str("tooltip", t)
    Option::None => ()
  }
  match disabled {
    Some(d) => b = b.bool_attr("disabled", d).prop_bool("disabled", d)
    Option::None => ()
  }
  b
}

///|
fn parse_scroll_pair(raw : String) -> (Double, Double)? {
  let parts : Array[StringView] = []
  for part in raw.split(",") {
    parts.push(part)
  }
  if parts.length() != 2 {
    return Option::None
  }
  match (parse_double_wire(parts[0]), parse_double_wire(parts[1])) {
    (Some(x), Some(y)) => Some((x, y))
    _ => Option::None
  }
}

///|
fn[Msg, R] apply_layout(
  builder : @Ui.ViewBuilder[Msg, R],
  padding? : Insets,
  spacing? : Double,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  fill_cross? : Bool,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  match padding {
    Some(p) =>
      b = b
        .prop_num("pad_top", p.top)
        .prop_num("pad_right", p.right)
        .prop_num("pad_bottom", p.bottom)
        .prop_num("pad_left", p.left)
    Option::None => ()
  }
  match spacing {
    Some(s) => b = b.prop_num("spacing", s)
    Option::None => ()
  }
  match grow {
    Some(g) => b = b.prop_bool("grow", g)
    Option::None => ()
  }
  match flex_grow {
    Some(fg) => b = b.prop_num("flex_grow", fg)
    Option::None => ()
  }
  match flex_shrink {
    Some(fs) => b = b.prop_num("flex_shrink", fs)
    Option::None => ()
  }
  match fill_cross {
    Some(fc) => b = b.prop_bool("fill_cross", fc)
    Option::None => ()
  }
  match align {
    Some(a) => b = b.prop_str("align", a.to_token())
    Option::None => ()
  }
  match justify {
    Some(j) => b = b.prop_str("justify", j.to_token())
    Option::None => ()
  }
  match wrap {
    Some(w) => b = b.prop_str("wrap", w.to_token())
    Option::None => ()
  }
  match width {
    Some(w) => b = b.prop_num("width", w)
    Option::None => ()
  }
  match height {
    Some(h) => b = b.prop_num("height", h)
    Option::None => ()
  }
  match min_width {
    Some(mw) => b = b.prop_num("min_width", mw)
    Option::None => ()
  }
  match max_width {
    Some(mw) => b = b.prop_num("max_width", mw)
    Option::None => ()
  }
  match min_height {
    Some(mh) => b = b.prop_num("min_height", mh)
    Option::None => ()
  }
  match max_height {
    Some(mh) => b = b.prop_num("max_height", mh)
    Option::None => ()
  }
  match surface {
    Some(s) => b = b.prop_str("surface", s.to_token())
    Option::None => ()
  }
  match corner_radius {
    Some(r) => b = b.prop_num("corner_radius", r)
    Option::None => ()
  }
  match border {
    Some(flag) => b = b.prop_bool("border", flag)
    Option::None => ()
  }
  match titlebar_safe_area {
    Some(flag) => b = b.prop_bool("titlebar_safe_area", flag)
    Option::None => ()
  }
  b
}

///|
/// Vertical stack layout container (`ui:vstack`).
pub fn[Msg, R] vstack(
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  fill_cross? : Bool,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
  window_drag? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = apply_style_props(
    apply_identity(
      apply_layout(
        @Ui.ViewBuilder::make(NativeKind::VStack.tag()),
        padding?,
        spacing?,
        grow?,
        flex_grow?,
        flex_shrink?,
        fill_cross?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  match window_drag {
    Some(true) => b = b.prop_bool("__window_drag", true)
    _ => ()
  }
  b.children(children)
}

///|
/// Horizontal stack layout container (`ui:hstack`).
pub fn[Msg, R] hstack(
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  fill_cross? : Bool,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
  window_drag? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = apply_style_props(
    apply_identity(
      apply_layout(
        @Ui.ViewBuilder::make(NativeKind::HStack.tag()),
        padding?,
        spacing?,
        grow?,
        flex_grow?,
        flex_shrink?,
        fill_cross?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  match window_drag {
    Some(true) => b = b.prop_bool("__window_drag", true)
    _ => ()
  }
  b.children(children)
}

///|
/// Layered overlay stack container (`ui:zstack`).
pub fn[Msg, R] zstack(
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let b = apply_style_props(
    apply_identity(
      apply_layout(
        @Ui.ViewBuilder::make(NativeKind::ZStack.tag()),
        padding?,
        grow?,
        flex_grow?,
        flex_shrink?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.children(children)
}

///|
/// CSS Grid layout container (`ui:grid`).
pub fn[Msg, R] grid(
  columns~ : ArrayView[GridTrack],
  rows? : ArrayView[GridTrack],
  row_gap? : Double,
  column_gap? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Grid.tag()).prop_str(
    "grid_columns",
    encode_grid_tracks(columns),
  )
  match rows {
    Some(rs) => b = b.prop_str("grid_rows", encode_grid_tracks(rs))
    Option::None => ()
  }
  match row_gap {
    Some(rg) => b = b.prop_num("row_gap", rg)
    Option::None => ()
  }
  match column_gap {
    Some(cg) => b = b.prop_num("column_gap", cg)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        padding?,
        grow?,
        flex_grow?,
        flex_shrink?,
        align?,
        justify?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.children(children)
}

///|
/// Scrollable viewport container (`ui:scroll`).
pub fn[Msg, R] scroll(
  spacing? : Double,
  padding? : Insets,
  horizontal? : Bool,
  on_scroll? : (Double, Double) -> Msg,
  on_scroll_end? : Msg,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  titlebar_safe_area? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = apply_style_props(
    apply_identity(
      apply_layout(
        @Ui.ViewBuilder::make(NativeKind::Scroll.tag()),
        padding?,
        spacing?,
        grow?,
        flex_grow?,
        flex_shrink?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  match horizontal {
    Some(h) => b = b.prop_bool("horizontal", h)
    Option::None => ()
  }
  match on_scroll {
    Some(f) =>
      b = b.on_with("scroll", fn(p) {
        match parse_scroll_pair(p.value()) {
          Some((x, y)) => Some(f(x, y))
          Option::None => Option::None
        }
      })
    Option::None => ()
  }
  match on_scroll_end {
    Some(m) => b = b.on("scroll_end", m)
    Option::None => ()
  }
  b.children(children)
}

///|
/// Flexible spacer separating siblings inside stacks (`ui:spacer`).
pub fn[Msg, R] spacer(
  grow~ : Bool = true,
  width? : Double,
  height? : Double,
  min_width? : Double,
  min_height? : Double,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let b = apply_identity(
    apply_layout(
      @Ui.ViewBuilder::make(NativeKind::Spacer.tag()),
      grow~,
      width?,
      height?,
      min_width?,
      min_height?,
    ),
    key,
    testid,
    Option::None,
    Option::None,
    Option::None,
  )
  b.to_node()
}

///|
/// Hairline visual separator (`ui:divider`).
pub fn[Msg, R] divider(
  vertical~ : Bool = false,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let b = apply_identity(
    @Ui.ViewBuilder::make(NativeKind::Divider.tag())
    .attr("role", "separator")
    .prop_bool("vertical", vertical),
    key,
    testid,
    Option::None,
    Option::None,
    Option::None,
  )
  b.to_node()
}

///|
/// Native popover trigger hosting floating `children` when `open` is `true` (`ui:popover`).
pub fn[Msg, R] popover(
  open~ : Bool,
  on_toggle~ : Msg,
  on_dismiss~ : Msg,
  title? : String,
  symbol? : String,
  variant? : String,
  anchor_width? : Double,
  width? : Double,
  height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  disabled? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Popover.tag())
    .attr("role", "dialog")
    .prop_bool("open", open)
    .on_click(on_toggle)
    .on("dismiss", on_dismiss)
  match title {
    Some(t) => b = b.attr("aria-label", t).prop_str("title", t)
    Option::None => ()
  }
  match symbol {
    Some(s) => b = b.prop_str("symbol", s)
    Option::None => ()
  }
  match variant {
    Some(v) => b = b.prop_str("variant", v)
    Option::None => ()
  }
  match anchor_width {
    Some(aw) => b = b.prop_num("anchor_width", aw)
    Option::None => ()
  }
  b = apply_identity(
    apply_layout(b, width?, height?, surface?, corner_radius?),
    key,
    testid,
    ref_,
    tooltip,
    disabled,
  )
  b.children(children)
}

///|
/// Single-line read-only native text label (`ui:label`).
pub fn[Msg, R] label(
  text : String,
  role? : TextRole,
  font_size? : Double,
  weight? : FontWeight,
  color? : ColorToken,
  surface? : SurfaceToken,
  padding? : Insets,
  corner_radius? : Double,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  min_width? : Double,
  max_width? : Double,
  max_height? : Double,
  titlebar_safe_area? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Label.tag()).prop_str(
    "text", text,
  )
  match role {
    Some(r) => b = b.prop_str("text_role", r.to_token())
    Option::None => ()
  }
  match font_size {
    Some(sz) => b = b.prop_num("font_size", sz)
    Option::None => ()
  }
  match weight {
    Some(w) => b = b.prop_str("font_weight", w.to_token())
    Option::None => ()
  }
  match color {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        padding?,
        grow?,
        flex_grow?,
        flex_shrink?,
        align?,
        justify?,
        wrap?,
        width?,
        min_width?,
        max_width?,
        max_height?,
        surface?,
        corner_radius?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.text_child(text)
}

///|
/// Multi-line wrapping native text paragraph (`ui:paragraph`).
pub fn[Msg, R] paragraph(
  text : String,
  role? : TextRole,
  font_size? : Double,
  weight? : FontWeight,
  color? : ColorToken,
  selectable? : Bool,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  min_width? : Double,
  max_width? : Double,
  max_height? : Double,
  titlebar_safe_area? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Paragraph.tag()).prop_str(
    "text", text,
  )
  match role {
    Some(r) => b = b.prop_str("text_role", r.to_token())
    Option::None => ()
  }
  match font_size {
    Some(sz) => b = b.prop_num("font_size", sz)
    Option::None => ()
  }
  match weight {
    Some(w) => b = b.prop_str("font_weight", w.to_token())
    Option::None => ()
  }
  match color {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  match selectable {
    Some(sel) => b = b.prop_bool("selectable", sel)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        grow?,
        flex_grow?,
        flex_shrink?,
        align?,
        justify?,
        wrap?,
        width?,
        min_width?,
        max_width?,
        max_height?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.text_child(text)
}

///|
/// Styled span run inside `@UiNative.rich_text`.
pub using @UiHostCore {
  type TextRun,
  type ResolvedRichRun,
  text_run,
  encode_rich_runs,
  decode_rich_runs,
  encode_resolved_rich_runs,
  decode_resolved_rich_runs,
}

///|
/// Inline rich-text paragraph with mixed styled spans (`ui:paragraph` + `__rich_runs`),
/// sharing one CSS line-box formatting context so inline `<code>`/`<strong>` runs wrap
/// seamlessly without orphan punctuation.
pub fn[Msg, R] rich_text(
  runs : ArrayView[TextRun],
  class? : String,
  selectable? : Bool,
  align? : Align,
  wrap? : WrapMode,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  width? : Double,
  min_width? : Double,
  max_width? : Double,
  max_height? : Double,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let plain = StringBuilder()
  for r in runs {
    plain.write_string(r.text)
  }
  let plain_text = plain.to_string()
  let mut b = @Ui.ViewBuilder::make(NativeKind::Paragraph.tag())
    .prop_str("text", plain_text)
    .prop_str("__rich_runs", encode_rich_runs(runs))
  match selectable {
    Some(sel) => b = b.prop_bool("selectable", sel)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        grow?,
        flex_grow?,
        flex_shrink?,
        align?,
        wrap?,
        width?,
        min_width?,
        max_width?,
        max_height?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.text_child(plain_text)
}

///|
/// Named vector symbol icon (`ui:icon`, e.g. SF Symbols / freedesktop icon names).
pub fn[Msg, R] icon(
  symbol : String,
  size? : Double,
  color? : ColorToken,
  width? : Double,
  height? : Double,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Icon.tag())
    .attr("role", "img")
    .attr("aria-label", symbol)
    .prop_str("symbol", symbol)
  match size {
    Some(sz) => b = b.prop_num("font_size", sz)
    Option::None => ()
  }
  match color {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  b = apply_identity(
    apply_layout(b, width?, height?),
    key,
    testid,
    ref_,
    tooltip,
    Option::None,
  )
  b.to_node()
}

///|
/// Native push / plain / accent button (`ui:button`).
pub fn[Msg, R] button(
  title : String,
  on_press~ : Msg,
  symbol? : String,
  variant? : String,
  color? : ColorToken,
  surface? : SurfaceToken,
  corner_radius? : Double,
  width? : Double,
  height? : Double,
  min_width? : Double,
  min_height? : Double,
  grow? : Bool,
  disabled? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Button.tag())
    .attr("role", "button")
    .attr("aria-label", title)
    .prop_str("title", title)
    .on_click(on_press)
  match symbol {
    Some(s) => b = b.prop_str("symbol", s)
    Option::None => ()
  }
  match variant {
    Some(v) => b = b.prop_str("variant", v)
    Option::None => ()
  }
  match color {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        grow?,
        width?,
        height?,
        min_width?,
        min_height?,
        surface?,
        corner_radius?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  b.text_child(title)
}

///|
/// Clickable horizontal row container (`ui:row_button`), e.g. for navigation lists.
pub fn[Msg, R] row_button(
  on_press~ : Msg,
  selected? : Bool,
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  fill_cross? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  titlebar_safe_area? : Bool,
  disabled? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::RowButton.tag())
    .attr("role", "button")
    .on_click(on_press)
  match selected {
    Some(sel) =>
      b = b
        .attr("aria-selected", if sel { "true" } else { "false" })
        .prop_bool("checked", sel)
    Option::None => ()
  }
  let resolved_surface : SurfaceToken? = match (surface, selected) {
    (Some(s), _) => Some(s)
    (Option::None, Some(true)) => Some(SelectedRow)
    _ => Option::None
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        padding?,
        spacing?,
        grow?,
        flex_grow?,
        flex_shrink?,
        fill_cross?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        min_height?,
        max_height?,
        surface?=resolved_surface,
        corner_radius?,
        border?,
        titlebar_safe_area?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  b.children(children)
}

///|
/// Controlled native checkbox (`ui:checkbox`).
pub fn[Msg, R] checkbox(
  title : String,
  checked~ : Bool,
  on_change~ : (Bool) -> Msg,
  font_size? : Double,
  color? : ColorToken,
  disabled? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Checkbox.tag())
    .attr("role", "checkbox")
    .attr("aria-label", title)
    .attr("aria-checked", if checked { "true" } else { "false" })
    .prop_str("title", title)
    .prop_bool("checked", checked)
    .on_checked(on_change)
  match font_size {
    Some(sz) => b = b.prop_num("font_size", sz)
    Option::None => ()
  }
  match color {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(b, key, testid, ref_, tooltip, disabled),
    class?,
  )
  b.text_child(title)
}

///|
/// Controlled native toggle switch (`ui:switch`).
pub fn[Msg, R] switch(
  checked~ : Bool,
  on_change~ : (Bool) -> Msg,
  title? : String,
  disabled? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Switch.tag())
    .attr("role", "switch")
    .attr("aria-checked", if checked { "true" } else { "false" })
    .prop_bool("checked", checked)
    .on_checked(on_change)
  match title {
    Some(t) => b = b.attr("aria-label", t).prop_str("title", t)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(b, key, testid, ref_, tooltip, disabled),
    class?,
  )
  match title {
    Some(t) => b.text_child(t)
    Option::None => b.to_node()
  }
}

///|
/// Controlled segmented picker (`ui:segmented`) taking `(id, label)` pairs.
pub fn[Msg, R] segmented(
  items : ArrayView[(String, String)],
  selected~ : String,
  on_change~ : (String) -> Msg,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  grow? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let b = apply_style_props(
    apply_identity(
      apply_layout(
        @Ui.ViewBuilder::make(NativeKind::Segmented.tag())
        .attr("role", "radiogroup")
        .prop_str("items", encode_items(items))
        .prop_str("selected", selected)
        .on_with("change", fn(p) { Some(on_change(p.value())) }),
        grow?,
        width?,
        height?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  b.to_node()
}

///|
/// Button opening a native popup menu (`ui:menu_button`) with `(id, label)` items.
///
/// Use `("---", "---")` to insert a native separator, prefix an id with
/// `"__disabled:"` for a disabled item, and pass `selected` to mark the active
/// item on AppKit.
pub fn[Msg, R] menu_button(
  title : String,
  items : ArrayView[(String, String)],
  on_select~ : (String) -> Msg,
  selected? : String,
  symbol? : String,
  variant? : String,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::MenuButton.tag())
    .attr("role", "button")
    .attr("aria-label", title)
    .prop_str("title", title)
    .prop_str("items", encode_items(items))
    .on_with("select", fn(p) { Some(on_select(p.value())) })
  match selected {
    Some(sel) => b = b.prop_str("selected", sel)
    Option::None => ()
  }
  match symbol {
    Some(s) => b = b.prop_str("symbol", s)
    Option::None => ()
  }
  match variant {
    Some(v) => b = b.prop_str("variant", v)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(b, width?, height?),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  b.text_child(title)
}

///|
/// Controlled search input (`ui:search_field`).
pub fn[Msg, R] search_field(
  value~ : String,
  on_edit~ : (String) -> Msg,
  placeholder? : String,
  name? : String,
  autocomplete? : String,
  inputmode? : String,
  on_submit? : (String) -> Msg,
  on_key_down? : (String) -> Msg?,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  grow? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::SearchField.tag())
    .attr("role", "searchbox")
    .prop_str("value", value)
    .on_input(on_edit)
  match placeholder {
    Some(ph) => b = b.attr("placeholder", ph).prop_str("placeholder", ph)
    Option::None => ()
  }
  match name {
    Some(n) => b = b.attr("name", n)
    Option::None => ()
  }
  match autocomplete {
    Some(ac) => b = b.attr("autocomplete", ac)
    Option::None => ()
  }
  match inputmode {
    Some(im) => b = b.attr("inputmode", im)
    Option::None => ()
  }
  match on_submit {
    Some(f) => b = b.on_with("submit", fn(p) { Some(f(p.value())) })
    Option::None => ()
  }
  match on_key_down {
    Some(f) => b = b.on_key_down(f)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(b, grow?, width?, height?, min_width?),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  b.to_node()
}

///|
/// Controlled single-line text input (`ui:text_field`).
pub fn[Msg, R] text_field(
  value~ : String,
  on_edit~ : (String) -> Msg,
  placeholder? : String,
  secure? : Bool,
  name? : String,
  autocomplete? : String,
  inputmode? : String,
  on_submit? : (String) -> Msg,
  on_key_down? : (String) -> Msg?,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  grow? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::TextField.tag())
    .attr("role", "textbox")
    .prop_str("value", value)
    .on_input(on_edit)
  match secure {
    Some(true) => b = b.attr("type", "password").prop_bool("__secure", true)
    Some(false) => b = b.prop_bool("__secure", false)
    Option::None => ()
  }
  match placeholder {
    Some(ph) => b = b.attr("placeholder", ph).prop_str("placeholder", ph)
    Option::None => ()
  }
  match name {
    Some(n) => b = b.attr("name", n)
    Option::None => ()
  }
  match autocomplete {
    Some(ac) => b = b.attr("autocomplete", ac)
    Option::None => ()
  }
  match inputmode {
    Some(im) => b = b.attr("inputmode", im)
    Option::None => ()
  }
  match on_submit {
    Some(f) => b = b.on_with("submit", fn(p) { Some(f(p.value())) })
    Option::None => ()
  }
  match on_key_down {
    Some(f) => b = b.on_key_down(f)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(b, grow?, width?, height?, min_width?),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  b.to_node()
}

///|
/// Controlled numeric range slider (`ui:slider`).
pub fn[Msg, R] slider(
  value~ : Double,
  on_change~ : (Double) -> Msg,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  step? : Double,
  disabled? : Bool,
  width? : Double,
  grow? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Slider.tag())
    .attr("role", "slider")
    .prop_num("num_value", value)
    .prop_num("min", min)
    .prop_num("max", max)
    .on_with("change", fn(p) {
      match parse_double_wire(p.value()[:]) {
        Some(v) => Some(on_change(v))
        Option::None => Option::None
      }
    })
  match step {
    Some(s) => b = b.prop_num("step", s)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(b, grow?, width?),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  b.to_node()
}

///|
/// Determinate or indeterminate progress bar (`ui:progress`).
pub fn[Msg, R] progress(
  value? : Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  indeterminate~ : Bool = false,
  width? : Double,
  height? : Double,
  grow? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Progress.tag())
    .attr("role", "progressbar")
    .prop_num("min", min)
    .prop_num("max", max)
    .prop_bool("indeterminate", indeterminate)
  match value {
    Some(v) => b = b.prop_num("num_value", v)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(b, grow?, width?, height?),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.to_node()
}

///|
/// Semantic hyperlink (`ui:link` -> `<a href=...>` on Web, pressable link natively).
/// Supports `on_press`, legacy `on_navigate(href)`, and optional nested `children`.
pub fn[Msg, R] link(
  label : String,
  href~ : String,
  target? : String,
  rel? : String,
  on_press? : Msg,
  on_navigate? : (String) -> Msg,
  aria_current? : String,
  aria_label? : String,
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  grow? : Bool,
  disabled? : Bool,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children? : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Link.tag()).attr("href", href)
  match target {
    Some(t) => b = b.attr("target", t)
    Option::None => ()
  }
  match rel {
    Some(r) => b = b.attr("rel", r)
    Option::None => ()
  }
  match aria_current {
    Some(cur) => b = b.attr("aria-current", cur)
    Option::None => ()
  }
  match aria_label {
    Some(lbl) => b = b.attr("aria-label", lbl)
    Option::None => ()
  }
  match (on_press, on_navigate) {
    (Some(msg), _) => b = b.on_click(msg)
    (Option::None, Some(nav)) => b = b.on_click(nav(href))
    (Option::None, Option::None) => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        padding?,
        spacing?,
        grow?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        surface?,
        corner_radius?,
        border?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      disabled,
    ),
    class?,
  )
  match children {
    Some(cs) if !cs.is_empty() => b.children(cs)
    _ => b.text_child(label)
  }
}

///|
/// Semantic heading (`ui:heading:<1..6>` -> `<h1>`..`<h6>` on Web, styled headline natively).
pub fn[Msg, R] heading(
  content : String,
  level~ : Int32 = 2,
  role? : TextRole,
  font_size? : Double,
  weight? : FontWeight,
  color? : ColorToken,
  selectable? : Bool,
  align? : Align,
  grow? : Bool,
  width? : Double,
  min_width? : Double,
  max_width? : Double,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let clamped : Int32 = match level {
    n if n <= 1 => 1
    2 => 2
    3 => 3
    4 => 4
    5 => 5
    _ => 6
  }
  let mut b = @Ui.ViewBuilder::make(NativeKind::Heading(clamped).tag()).prop_str(
    "text", content,
  )
  match role {
    Some(r) => b = b.prop_str("text_role", r.to_token())
    Option::None => ()
  }
  match font_size {
    Some(sz) => b = b.prop_num("font_size", sz)
    Option::None => ()
  }
  match weight {
    Some(w) => b = b.prop_str("font_weight", w.to_token())
    Option::None => ()
  }
  match color {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  match selectable {
    Some(sel) => b = b.prop_bool("selectable", sel)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(b, grow?, align?, width?, min_width?, max_width?),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.children([])
}

///|
/// Semantic form container (`ui:form` -> `<form>` on Web with submit handling).
pub fn[Msg, R] form(
  on_submit? : Msg,
  action? : String,
  method_? : String,
  novalidate~ : Bool = false,
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  fill_cross? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  grow? : Bool,
  aria_label? : String,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Form.tag())
  match action {
    Some(a) => b = b.attr("action", a)
    Option::None => ()
  }
  match method_ {
    Some(m) => b = b.attr("method", m)
    Option::None => ()
  }
  if novalidate {
    b = b.bool_attr("novalidate", true)
  }
  match aria_label {
    Some(lbl) => b = b.attr("aria-label", lbl)
    Option::None => ()
  }
  match on_submit {
    Some(msg) => b = b.on_submit(msg)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        padding?,
        spacing?,
        grow?,
        fill_cross?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        surface?,
        corner_radius?,
        border?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.children(children)
}

///|
/// Semantic landmark container (`ui:landmark:<kind>` -> `<main>`, `<nav>`, `<header>`, etc. on Web).
pub fn[Msg, R] landmark(
  kind : LandmarkKind,
  spacing? : Double,
  padding? : Insets,
  align? : Align,
  justify? : Justify,
  wrap? : WrapMode,
  fill_cross? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  grow? : Bool,
  aria_label? : String,
  aria_labelledby? : String,
  class? : String,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Landmark(kind).tag())
  match aria_label {
    Some(lbl) => b = b.attr("aria-label", lbl)
    Option::None => ()
  }
  match aria_labelledby {
    Some(lbl_id) => b = b.attr("aria-labelledby", lbl_id)
    Option::None => ()
  }
  b = apply_style_props(
    apply_identity(
      apply_layout(
        b,
        padding?,
        spacing?,
        grow?,
        fill_cross?,
        align?,
        justify?,
        wrap?,
        width?,
        height?,
        min_width?,
        max_width?,
        surface?,
        corner_radius?,
        border?,
      ),
      key,
      testid,
      ref_,
      tooltip,
      Option::None,
    ),
    class?,
  )
  b.children(children)
}

///|
/// Rich inline paragraph (`<p>`) supporting mixed semantic child nodes (`link`, `inline_code`, `strong_text`, `em_text`, `label`).
pub fn[Msg, R] rich_paragraph(
  children : ArrayView[@Ui.ViewNode[Msg, R]],
  class? : String,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::HStack.tag()).prop_str(
    "__html_tag", "p",
  )
  b = apply_style_props(
    apply_identity(b, key, testid, Option::None, Option::None, Option::None),
    class?,
  )
  b.children(children)
}

///|
/// Inline semantic code span (`<code>`).
pub fn[Msg, R] inline_code(
  text : String,
  class? : String,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Label.tag())
    .prop_str("text", text)
    .prop_str("__html_tag", "code")
  b = apply_style_props(
    apply_identity(b, key, testid, Option::None, Option::None, Option::None),
    class?,
  )
  b.children([])
}

///|
/// Semantic strong emphasis span (`<strong>`).
pub fn[Msg, R] strong_text(
  text : String,
  class? : String,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Label.tag())
    .prop_str("text", text)
    .prop_str("__html_tag", "strong")
  b = apply_style_props(
    apply_identity(b, key, testid, Option::None, Option::None, Option::None),
    class?,
  )
  b.children([])
}

///|
/// Semantic emphasis span (`<em>`).
pub fn[Msg, R] em_text(
  text : String,
  class? : String,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::Label.tag())
    .prop_str("text", text)
    .prop_str("__html_tag", "em")
  b = apply_style_props(
    apply_identity(b, key, testid, Option::None, Option::None, Option::None),
    class?,
  )
  b.children([])
}

///|
/// Semantic preformatted code block (`<pre><code>...</code></pre>`).
pub fn[Msg, R] code_block(
  code : String,
  lang? : String,
  class? : String,
  code_class? : String,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let eff_code_cls = match (lang, code_class) {
    (Some(l), Some(c)) if !l.is_empty() => Some("language-\{l} \{c}")
    (Some(l), None) if !l.is_empty() => Some("language-\{l}")
    (_, c) => c
  }
  let code_el : @Ui.ViewNode[Msg, R] = inline_code(code, class?=eff_code_cls)
  let mut b = @Ui.ViewBuilder::make(NativeKind::VStack.tag()).prop_str(
    "__html_tag", "pre",
  )
  b = apply_style_props(
    apply_identity(b, key, testid, Option::None, Option::None, Option::None),
    class?,
  )
  b.children([code_el])
}

///|
/// Semantic ordered or unordered list container (`<ul>` or `<ol>`).
pub fn[Msg, R] list_view(
  ordered~ : Bool = false,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
  class? : String,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::VStack.tag()).prop_str(
    "__html_tag",
    if ordered {
      "ol"
    } else {
      "ul"
    },
  )
  b = apply_style_props(
    apply_identity(b, key, testid, Option::None, Option::None, Option::None),
    class?,
  )
  b.children(children)
}

///|
/// Semantic list item (`<li>`).
pub fn[Msg, R] list_item(
  children : ArrayView[@Ui.ViewNode[Msg, R]],
  class? : String,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::VStack.tag()).prop_str(
    "__html_tag", "li",
  )
  b = apply_style_props(
    apply_identity(b, key, testid, Option::None, Option::None, Option::None),
    class?,
  )
  b.children(children)
}

///|
/// Semantic blockquote container (`<blockquote>`).
pub fn[Msg, R] blockquote_view(
  children : ArrayView[@Ui.ViewNode[Msg, R]],
  class? : String,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(NativeKind::VStack.tag()).prop_str(
    "__html_tag", "blockquote",
  )
  b = apply_style_props(
    apply_identity(b, key, testid, Option::None, Option::None, Option::None),
    class?,
  )
  b.children(children)
}
