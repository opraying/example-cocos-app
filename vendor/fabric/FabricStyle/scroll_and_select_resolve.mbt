///|
/// Cascade extraction of `UserSelectMode` and `ScrollStyleSpec` from compiled
/// `@Tailwind.CompiledClassList` rules plus thin `StyleEngine` query helpers.

///|
fn parse_css_double_opt(s : StringView) -> Double? {
  let trimmed = s.trim()
  if trimmed.is_empty() {
    return None
  }
  Some(@string.parse_double(trimmed)) catch {
    _ => None
  }
}

///|
fn parse_css_px_value(raw : StringView) -> Double? {
  let s = raw.trim()
  if s.is_empty() {
    return None
  }
  match s.strip_suffix("px") {
    Some(n) => return parse_css_double_opt(n)
    None => ()
  }
  match s.strip_suffix("rem") {
    Some(n) => return parse_css_double_opt(n).map(fn(v) { v * 16.0 })
    None => ()
  }
  match s.strip_suffix("pt") {
    Some(n) => return parse_css_double_opt(n)
    None => ()
  }
  parse_css_double_opt(s)
}

///|
priv struct ScrollStyleBuf {
  mut behavior : ScrollBehaviorMode
  mut snap_axis : ScrollSnapAxis
  mut snap_strictness : ScrollSnapStrictness
  mut snap_align : ScrollSnapAlign
  mut snap_stop : ScrollSnapStop
  mut overscroll : OverscrollMode
  mut overscroll_x : OverscrollMode
  mut overscroll_y : OverscrollMode
  mut pad_top : Double?
  mut pad_right : Double?
  mut pad_bottom : Double?
  mut pad_left : Double?
  mut margin_top : Double?
  mut margin_right : Double?
  mut margin_bottom : Double?
  mut margin_left : Double?
}

///|
fn ScrollStyleBuf::default() -> ScrollStyleBuf {
  {
    behavior: Default,
    snap_axis: Default,
    snap_strictness: Proximity,
    snap_align: Default,
    snap_stop: Default,
    overscroll: Default,
    overscroll_x: Default,
    overscroll_y: Default,
    pad_top: None,
    pad_right: None,
    pad_bottom: None,
    pad_left: None,
    margin_top: None,
    margin_right: None,
    margin_bottom: None,
    margin_left: None,
  }
}

///|
fn ScrollStyleBuf::to_spec(self : ScrollStyleBuf) -> ScrollStyleSpec {
  let strictness = if self.snap_axis == Default || self.snap_axis == None_ {
    ScrollSnapStrictness::Proximity
  } else {
    self.snap_strictness
  }
  {
    behavior: self.behavior,
    snap_axis: self.snap_axis,
    snap_strictness: strictness,
    snap_align: self.snap_align,
    snap_stop: self.snap_stop,
    overscroll: self.overscroll,
    overscroll_x: self.overscroll_x,
    overscroll_y: self.overscroll_y,
    pad_top: self.pad_top,
    pad_right: self.pad_right,
    pad_bottom: self.pad_bottom,
    pad_left: self.pad_left,
    margin_top: self.margin_top,
    margin_right: self.margin_right,
    margin_bottom: self.margin_bottom,
    margin_left: self.margin_left,
  }
}

///|
fn apply_snap_type_css_into(cur : ScrollStyleBuf, raw : StringView) -> Unit {
  let s = raw.trim()
  if sv_eq(s, "none") {
    cur.snap_axis = None_
    return
  }
  if s.contains("var(--tw-scroll-snap-strictness") {
    if s.has_prefix("x ") {
      cur.snap_axis = X
      return
    } else if s.has_prefix("y ") {
      cur.snap_axis = Y
      return
    } else if s.has_prefix("both ") {
      cur.snap_axis = Both
      return
    }
  }
  if sv_eq(s, "x") || sv_eq(s, "x proximity") {
    cur.snap_axis = X
    cur.snap_strictness = Proximity
  } else if sv_eq(s, "x mandatory") {
    cur.snap_axis = X
    cur.snap_strictness = Mandatory
  } else if sv_eq(s, "y") || sv_eq(s, "y proximity") {
    cur.snap_axis = Y
    cur.snap_strictness = Proximity
  } else if sv_eq(s, "y mandatory") {
    cur.snap_axis = Y
    cur.snap_strictness = Mandatory
  } else if sv_eq(s, "both") || sv_eq(s, "both proximity") {
    cur.snap_axis = Both
    cur.snap_strictness = Proximity
  } else if sv_eq(s, "both mandatory") {
    cur.snap_axis = Both
    cur.snap_strictness = Mandatory
  }
}

///|
fn apply_scroll_edge_prop_into(
  cur : ScrollStyleBuf,
  prop : String,
  px : Double,
  rtl : Bool,
) -> Unit {
  let v = Some(px)
  match prop {
    "scroll-padding" => {
      cur.pad_top = v
      cur.pad_right = v
      cur.pad_bottom = v
      cur.pad_left = v
    }
    "scroll-padding-inline" => {
      cur.pad_left = v
      cur.pad_right = v
    }
    "scroll-padding-block" => {
      cur.pad_top = v
      cur.pad_bottom = v
    }
    "scroll-padding-top" => cur.pad_top = v
    "scroll-padding-right" => cur.pad_right = v
    "scroll-padding-bottom" => cur.pad_bottom = v
    "scroll-padding-left" => cur.pad_left = v
    "scroll-padding-inline-start" =>
      if rtl {
        cur.pad_right = v
      } else {
        cur.pad_left = v
      }
    "scroll-padding-inline-end" =>
      if rtl {
        cur.pad_left = v
      } else {
        cur.pad_right = v
      }
    "scroll-margin" => {
      cur.margin_top = v
      cur.margin_right = v
      cur.margin_bottom = v
      cur.margin_left = v
    }
    "scroll-margin-inline" => {
      cur.margin_left = v
      cur.margin_right = v
    }
    "scroll-margin-block" => {
      cur.margin_top = v
      cur.margin_bottom = v
    }
    "scroll-margin-top" => cur.margin_top = v
    "scroll-margin-right" => cur.margin_right = v
    "scroll-margin-bottom" => cur.margin_bottom = v
    "scroll-margin-left" => cur.margin_left = v
    "scroll-margin-inline-start" =>
      if rtl {
        cur.margin_right = v
      } else {
        cur.margin_left = v
      }
    "scroll-margin-inline-end" =>
      if rtl {
        cur.margin_left = v
      } else {
        cur.margin_right = v
      }
    _ => ()
  }
}

///|
fn apply_compiled_interactivity_list(
  compiled : @Tailwind.CompiledClassList,
  tw_ctx : @Tailwind.TwContext,
  rtl : Bool,
  user_select : Ref[UserSelectMode],
  scroll : ScrollStyleBuf,
  touch_action : Ref[TouchActionSpec],
  pointer_events : Ref[PointerEventsMode?],
  cursor : Ref[CursorMode?],
) -> Unit {
  for rule in compiled.rules {
    if !rule.cond.matches(tw_ctx) {
      continue
    }
    for decl in rule.decls {
      match decl {
        @Tailwind.TwDecl::SetCursor(c) =>
          cursor.val = Some(CursorMode::from_tailwind(c))
        @Tailwind.TwDecl::SetPointerEvents(pe) =>
          pointer_events.val = Some(
            match pe {
              Auto => Auto
              None_ => None_
            },
          )
        @Tailwind.TwDecl::SetUserSelectMode(mode) =>
          user_select.val = match mode {
            None_ => None_
            Text => Text
            Auto => Auto
            All => All
          }
        @Tailwind.TwDecl::SetUserSelect(us) =>
          user_select.val = match us {
            Some(false) => None_
            Some(true) => Text
            None => Auto
          }
        @Tailwind.TwDecl::SetCssProp(prop, val) =>
          match prop {
            "cursor" =>
              if CursorMode::parse(val) is Some(cm) {
                cursor.val = Some(cm)
              }
            "pointer-events" =>
              if PointerEventsMode::parse(val) is Some(pm) {
                pointer_events.val = Some(pm)
              }
            "touch-action" =>
              touch_action.val = touch_action.val.apply_css_value(val)
            "user-select" =>
              if UserSelectMode::parse(val) is Some(m) {
                user_select.val = m
              }
            "scroll-behavior" =>
              if ScrollBehaviorMode::parse(val) is Some(b) {
                scroll.behavior = b
              }
            "--tw-scroll-snap-strictness" => {
              let t = val.trim()
              if sv_eq(t, "mandatory") {
                scroll.snap_strictness = Mandatory
              } else if sv_eq(t, "proximity") {
                scroll.snap_strictness = Proximity
              }
            }
            "scroll-snap-type" => apply_snap_type_css_into(scroll, val)
            "scroll-snap-align" =>
              if ScrollSnapAlign::parse(val) is Some(a) {
                scroll.snap_align = a
              }
            "scroll-snap-stop" =>
              if ScrollSnapStop::parse(val) is Some(st) {
                scroll.snap_stop = st
              }
            "overscroll-behavior" =>
              if OverscrollMode::parse(val) is Some(m) {
                scroll.overscroll = m
                scroll.overscroll_x = Default
                scroll.overscroll_y = Default
              }
            "overscroll-behavior-x" =>
              if OverscrollMode::parse(val) is Some(m) {
                scroll.overscroll_x = m
              }
            "overscroll-behavior-y" =>
              if OverscrollMode::parse(val) is Some(m) {
                scroll.overscroll_y = m
              }
            _ =>
              if prop.has_prefix("scroll-padding") ||
                prop.has_prefix("scroll-margin") {
                if parse_css_px_value(val) is Some(px) {
                  apply_scroll_edge_prop_into(scroll, prop, px, rtl)
                }
              }
          }
        _ => ()
      }
    }
  }
}

///|
fn compiled_has_interactivity_decls(
  compiled : @Tailwind.CompiledClassList,
) -> Bool {
  for rule in compiled.rules {
    for decl in rule.decls {
      match decl {
        @Tailwind.TwDecl::SetCursor(_)
        | @Tailwind.TwDecl::SetPointerEvents(_)
        | @Tailwind.TwDecl::SetUserSelectMode(_)
        | @Tailwind.TwDecl::SetUserSelect(_) => return true
        @Tailwind.TwDecl::SetCssProp(prop, _) =>
          match prop {
            "cursor"
            | "pointer-events"
            | "touch-action"
            | "user-select"
            | "scroll-behavior"
            | "--tw-scroll-snap-strictness"
            | "scroll-snap-type"
            | "scroll-snap-align"
            | "scroll-snap-stop"
            | "overscroll-behavior"
            | "overscroll-behavior-x"
            | "overscroll-behavior-y" => return true
            _ =>
              if prop.has_prefix("scroll-padding") ||
                prop.has_prefix("scroll-margin") {
                return true
              }
          }
        _ => ()
      }
    }
  }
  false
}

///|
fn resolve_interactivity_entries(
  base_entry : ParsedClassEntry?,
  user_entry : ParsedClassEntry,
  tw_ctx : @Tailwind.TwContext,
  rtl : Bool,
) -> InteractivityResolved {
  let tab_index = match user_entry.tab_index {
    Some(_) as ti => ti
    None =>
      match base_entry {
        Some(be) => be.tab_index
        None => None
      }
  }
  let base_has = match base_entry {
    Some(be) => be.has_interactivity_decls
    None => false
  }
  if !user_entry.has_interactivity_decls && !base_has {
    let def_inter = get_default_interactivity_resolved()
    return match tab_index {
      None => def_inter
      Some(_) => { ..def_inter, tab_index, }
    }
  }
  let user_select : Ref[UserSelectMode] = { val: Default, }
  let scroll = ScrollStyleBuf::default()
  let touch_action : Ref[TouchActionSpec] = { val: TouchActionSpec::default(), }
  let pointer_events : Ref[PointerEventsMode?] = { val: None, }
  let cursor : Ref[CursorMode?] = { val: None, }
  if base_entry is Some(be) {
    if be.has_interactivity_decls {
      apply_compiled_interactivity_list(
        be.compiled,
        tw_ctx,
        rtl,
        user_select,
        scroll,
        touch_action,
        pointer_events,
        cursor,
      )
    }
  }
  if user_entry.has_interactivity_decls {
    apply_compiled_interactivity_list(
      user_entry.compiled,
      tw_ctx,
      rtl,
      user_select,
      scroll,
      touch_action,
      pointer_events,
      cursor,
    )
  }
  {
    user_select: user_select.val,
    scroll: scroll.to_spec(),
    touch_action: touch_action.val,
    pointer_events: pointer_events.val,
    cursor: cursor.val,
    tab_index,
  }
}

///|
/// Resolve `ScrollStyleSpec` for `class_str` through the single-track `StyleEngine` cascade.
/// When `inherited` is omitted, evaluates against a mobile-first `0x0` base context (`states = 0`)
/// so unactivated responsive/pseudo variants (`md:*`, `hover:*`, `focus:*`) remain inactive.
pub fn StyleEngine::resolve_scroll_style(
  self : StyleEngine,
  class_str : StringView,
  inherited? : InheritedContext,
  states~ : UInt32 = 0U,
) -> ScrollStyleSpec {
  let inh = inherited.unwrap_or({
    ..InheritedContext::default(),
    viewport_w: 0.0,
    viewport_h: 0.0,
    container_w: 0.0,
  })
  self.resolve(class_str~, inherited=inh, states~).visuals.view.scroll
}

///|
/// Resolve `UserSelectMode` for `class_str` through the single-track `StyleEngine` cascade.
/// When `inherited` is omitted, evaluates against a mobile-first `0x0` base context (`states = 0`)
/// so unactivated responsive/pseudo variants (`md:*`, `hover:*`, `focus:*`) remain inactive.
pub fn StyleEngine::resolve_user_select(
  self : StyleEngine,
  class_str : StringView,
  inherited? : InheritedContext,
  states~ : UInt32 = 0U,
) -> UserSelectMode {
  let inh = inherited.unwrap_or({
    ..InheritedContext::default(),
    viewport_w: 0.0,
    viewport_h: 0.0,
    container_w: 0.0,
  })
  self.resolve(class_str~, inherited=inh, states~).visuals.view.user_select
}
