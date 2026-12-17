///|
/// Additional headless primitives (`Carousel`, `Resizable`, `Pagination`,
/// `Command`, `Tree`, `Table*`, `AccordionHeader`/`Trigger`/`Panel`) and
/// structural container/layout patterns over `@Ui.ViewNode[Msg, R]` (`opraying/ui-kit/UiKitBase`).

///|
pub fn[Msg, R] accordion_header(
  level~ : Int32 = 3,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_hstack,
    "accordion-header",
    role="heading",
    class~,
    id~,
    testid?,
    key?,
  )
  .attr("aria-level", level.to_string())
  .children(children)
}

///|
pub fn[Msg, R] accordion_trigger(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_press~ : (() -> Unit)? = None,
  on_press_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "accordion-trigger",
    role="button",
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  b = b.on_ex("click", fn(_) {
    match on_press {
      Some(cb) => cb()
      None => ()
    }
    on_press_msg
  })
  b.children(children)
}

///|
pub fn[Msg, R] accordion_panel(
  reveal~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  if !reveal {
    return @Ui.ViewNode::empty()
  }
  headless_el(
    tag_vstack,
    "accordion-content",
    role="region",
    state="open",
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  ).children(children)
}

///|
pub fn[Msg, R] carousel(
  index : () -> Int32,
  axis~ : String = "horizontal",
  looping~ : Bool = false,
  gap~ : Double = 0.0,
  pagination~ : Bool = true,
  content_class~ : String = "",
  slide_class~ : String = "",
  previous_class~ : String = "",
  next_class~ : String = "",
  pagination_class~ : String = "",
  dot_class~ : String = "",
  indicator_class~ : String = "",
  previous~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  next~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((Int32) -> Unit)? = None,
  on_change_msg? : (Int32) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (
    axis, looping, pagination, slide_class, previous_class, next_class, pagination_class,
    dot_class, indicator_class,
  )
  let kids : Array[@Ui.ViewNode[Msg, R]] = []
  for p in previous {
    kids.push(p)
  }
  kids.push(
    headless_el(tag_hstack, "carousel-content", class=content_class)
    .prop_num("spacing", gap)
    .children(children),
  )
  for n in next {
    kids.push(n)
  }
  headless_el(
    tag_vstack,
    "carousel-root",
    role="region",
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  .dyn_attr("ui_prop:num_value", fn() { index().to_string() })
  .on_ex("change", fn(p) {
    match parse_base_int(p.value()) {
      Some(idx) => {
        match on_change {
          Some(cb) => cb(idx)
          None => ()
        }
        match on_change_msg {
          Some(f) => Some(f(idx))
          None => None
        }
      }
      None => None
    }
  })
  .children(kids)
}

///|
pub fn[Msg, R] resizable(
  sizes : () -> String,
  axis~ : String = "horizontal",
  min~ : Double = 0.0,
  disabled~ : Bool = false,
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let tag = if axis == "vertical" { tag_vstack } else { tag_hstack }
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag,
      "resizable-root",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
    )
    .attr("data-axis", axis)
    .prop_num("min", min)
    .dyn_attr("ui_prop:value", sizes)
  if !disabled {
    b = b.on_ex("change", fn(p) {
      let next = p.value()
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    })
  }
  b.to_node()
}

///|
pub fn[Msg, R] pagination(
  page : () -> Int32,
  total_pages~ : Int32 = 1,
  visible_pages~ : Int32 = 5,
  compact~ : Bool = false,
  disabled~ : Bool = false,
  item_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((Int32) -> Unit)? = None,
  on_change_msg? : (Int32) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (visible_pages, compact, item_class)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_hstack,
      "pagination-row",
      role="navigation",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .attr("data-total-pages", total_pages.to_string())
    .dyn_attr("ui_prop:num_value", fn() { page().to_string() })
  if !disabled {
    b = b.on_ex("change", fn(p) {
      match parse_base_int(p.value()) {
        Some(next) => {
          match on_change {
            Some(cb) => cb(next)
            None => ()
          }
          match on_change_msg {
            Some(f) => Some(f(next))
            None => None
          }
        }
        None => None
      }
    })
  }
  b.children(children)
}

///|
pub fn[Msg, R] command(
  items_json : Json,
  query : () -> String,
  placeholder~ : String = "Type a command...",
  searchable~ : Bool = true,
  filterable~ : Bool = true,
  search_bar_class~ : String = "",
  search_class~ : String = "",
  list_class~ : String = "",
  item_class~ : String = "",
  group_class~ : String = "",
  separator_class~ : String = "",
  header~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  footer~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  empty~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_select~ : ((String) -> Unit)? = None,
  on_query_change~ : ((String) -> Unit)? = None,
  on_cancel~ : (() -> Unit)? = None,
  on_select_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (
    filterable, list_class, item_class, group_class, separator_class, on_cancel,
  )
  let kids : Array[@Ui.ViewNode[Msg, R]] = header.to_owned()
  if searchable {
    kids.push(
      headless_el(tag_hstack, "command-search-bar", class=search_bar_class).children([
          search_field(
            query,
            placeholder~,
            on_change=on_query_change,
            class=search_class,
          ),
        ],
      ),
    )
  }
  for c in empty {
    kids.push(c)
  }
  for c in footer {
    kids.push(c)
  }
  headless_el(
    tag_vstack,
    "command-panel",
    role="dialog",
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  .prop_str("items", items_json.stringify())
  .dyn_attr("ui_prop:value", query)
  .on_ex("select", fn(p) {
    let val = p.value()
    match on_select {
      Some(cb) => cb(val)
      None => ()
    }
    match on_select_msg {
      Some(f) => Some(f(val))
      None => None
    }
  })
  .children(kids)
}

///|
pub fn[Msg, R] tree_view(
  items_json : Json,
  expanded : () -> Array[String],
  selected : () -> String?,
  disabled~ : Bool = false,
  list_class~ : String = "",
  item_class~ : String = "",
  accessibility_label~ : String? = None,
  on_expanded_change~ : ((Array[String]) -> Unit)? = None,
  on_selected_change~ : ((String) -> Unit)? = None,
  on_action~ : ((String) -> Unit)? = None,
  on_select_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (list_class, item_class, on_expanded_change, on_action)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_vstack,
      "tree-root",
      role="tree",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_str("items", items_json.stringify())
    .dyn_attr("data-expanded", fn() { expanded().join(",") })
    .dyn_attr("ui_prop:selected", fn() { selected().unwrap_or("") })
  if !disabled {
    b = b.on_ex("select", fn(p) {
      let val = p.value()
      match on_selected_change {
        Some(cb) => cb(val)
        None => ()
      }
      match on_select_msg {
        Some(f) => Some(f(val))
        None => None
      }
    })
  }
  b.to_node()
}

///|
pub fn[Msg, R] table(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "table-root",
    role="table",
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  ).children(children)
}

///|
pub fn[Msg, R] table_header(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "table-header",
    role="rowgroup",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] table_body(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "table-body",
    role="rowgroup",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] table_footer(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "table-footer",
    role="rowgroup",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] table_row(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_hstack, "table-row", role="row", class~, id~, testid?, key?).children(
    children,
  )
}

///|
pub fn[Msg, R] table_head(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_hstack,
    "table-head-cell",
    role="columnheader",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] table_cell(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_hstack, "table-cell", role="cell", class~, id~, testid?, key?).children(
    children,
  )
}

///|
pub fn[Msg, R] table_caption(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_hstack, "table-caption", class~, id~, testid?, key?).children(
    children,
  )
}

///|
pub fn[Msg, R] menubar(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "flex-row items-center gap-1",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  toolbar(axis="horizontal", children~, class~, key?, testid?, id~)
}

///|
pub fn[Msg, R] navigation_menu(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "flex-row items-center gap-1",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  toolbar(axis="horizontal", children~, class~, key?, testid?, id~)
}

///|
pub fn[Msg, R] drawer(
  open : () -> Bool,
  side~ : String = "bottom",
  close_on_swipe~ : Bool = true,
  panel_class~ : String = "",
  backdrop_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_open_change~ : ((Bool) -> Unit)? = None,
  on_cancel~ : (() -> Unit)? = None,
  on_dismiss_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  sheet(
    open,
    side~,
    close_on_swipe~,
    panel_class~,
    backdrop_class~,
    children~,
    on_open_change~,
    on_cancel~,
    on_dismiss_msg?,
    class~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] sonner(
  open : () -> Bool,
  placement~ : String = "bottom",
  align~ : String = "end",
  popup_class~ : String = "",
  item_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_change~ : ((Bool) -> Unit)? = None,
  on_dismiss~ : ((String) -> Unit)? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  toast_stack(
    open,
    placement~,
    align~,
    popup_class~,
    item_class~,
    children~,
    on_change~,
    on_dismiss~,
    class~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] data_table(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  table(children~, accessibility_label~, class~, key?, testid?, id~)
}

///|
pub fn[Msg, R] aspect_ratio(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_vstack, "aspect-ratio-root", class~, id~, testid?, key?).children(
    children,
  )
}

///|
pub fn[Msg, R] alert(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "alert-root",
    role="alert",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] card(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "card-root",
    role="region",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] kbd(
  text : String,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_hstack, "kbd-root", class~, id~, testid?, key?).children([
    base_label(text),
  ])
}

///|
pub fn[Msg, R] empty(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "empty-root",
    role="status",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] skeleton(
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_vstack, "skeleton-root", class~, id~, testid?, key?).to_node()
}

///|
pub fn[Msg, R] spinner(
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_progress,
    "spinner-root",
    role="progressbar",
    state="indeterminate",
    class~,
    id~,
    testid?,
    key?,
  )
  .prop_bool("indeterminate", true)
  .to_node()
}

///|
pub fn[Msg, R] typography(
  text : String,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_label, "typography-root", class~, id~, testid?, key?)
  .prop_str("text", text)
  .text_child(text)
}

///|
pub fn[Msg, R] field(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "field-root",
    role="group",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] input_group(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "flex-row items-center",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_hstack, "input-group-root", class~, id~, testid?, key?).children(
    children,
  )
}

///|
pub fn[Msg, R] chart(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_vstack, "chart-root", class~, id~, testid?, key?).children(
    children,
  )
}

///|
pub fn[Msg, R] sidebar(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "flex-col",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "sidebar-root",
    role="navigation",
    class~,
    id~,
    testid?,
    key?,
  ).children(children)
}

///|
pub fn[Msg, R] direction(
  dir~ : String = "ltr",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(tag_vstack, "direction-root", class~, id~, testid?, key?)
  .attr("dir", dir)
  .children(children)
}
