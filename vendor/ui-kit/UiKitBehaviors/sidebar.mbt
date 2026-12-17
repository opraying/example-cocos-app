///|
/// Headless sidebar shell state (`Plain` / `Inset`, collapsible sidebar,
/// collapsible sections, selection, keyboard navigation, and active-window state).

///|
#derive(Eq, Debug)
pub(all) enum SidebarStyle {
  Plain
  Inset
}

///|
/// Responsive presentation mode for `SidebarShell`:
/// - `Auto`: `< breakpoint` renders as a slide-over `Drawer` with backdrop,
///   `>= breakpoint` renders side-by-side `Split`.
/// - `Split`: persistent side-by-side rail (default for desktop / embedded).
/// - `Drawer`: always overlay drawer with dimmed backdrop.
/// - `NativeSplit`: reserves native split presentation (falls back to `Split`).
#derive(Eq, Debug)
pub(all) enum SidebarMode {
  Auto
  Split
  Drawer
  NativeSplit
}

///|
pub type SidebarPresentation = SidebarMode

///|
#derive(Eq, Debug)
pub(all) struct SidebarItem {
  id : String
  label : String
  badge : String
  disabled : Bool
}

///|
pub fn SidebarItem::new(
  id : String,
  label : String,
  badge~ : String = "",
  disabled~ : Bool = false,
) -> SidebarItem {
  { id, label, badge, disabled, }
}

///|
#derive(Eq, Debug)
pub(all) struct SidebarSection {
  id : String
  title : String
  collapsible : Bool
  mut open : Bool
  items : Array[SidebarItem]
}

///|
pub fn SidebarSection::new(
  id : String,
  title : String,
  items : Array[SidebarItem],
  collapsible~ : Bool = true,
  open~ : Bool = true,
) -> SidebarSection {
  { id, title, collapsible, open, items, }
}

///|
pub struct SidebarShellState {
  style : SidebarStyle
  mut mode : SidebarMode
  mut collapsed : Bool
  mut drawer_open : Bool
  breakpoint : Double
  mut width : Double
  min_width : Double
  max_width : Double
  mut selected_id : String
  sections : Array[SidebarSection]
  mut window_active : Bool
}

///|
pub fn SidebarShellState::new(
  sections : Array[SidebarSection],
  selected_id~ : String = "",
  style~ : SidebarStyle = Plain,
  mode~ : SidebarMode = Split,
  collapsed~ : Bool = false,
  drawer_open~ : Bool = false,
  breakpoint~ : Double = 640.0,
  width~ : Double = 240.0,
  min_width~ : Double = 180.0,
  max_width~ : Double = 400.0,
) -> SidebarShellState {
  {
    style,
    mode,
    collapsed,
    drawer_open,
    breakpoint: if breakpoint > 0.0 {
      breakpoint
    } else {
      640.0
    },
    width: width.max(min_width).min(max_width),
    min_width,
    max_width,
    selected_id,
    sections: sections.copy(),
    window_active: true,
  }
}

///|
pub fn SidebarShellState::effective_mode(
  self : SidebarShellState,
  viewport_w : Double,
) -> SidebarMode {
  match self.mode {
    Auto => if viewport_w < self.breakpoint { Drawer } else { Split }
    NativeSplit => Split
    explicit => explicit
  }
}

///|
pub fn SidebarShellState::is_drawer(
  self : SidebarShellState,
  viewport_w : Double,
) -> Bool {
  self.effective_mode(viewport_w) == Drawer
}

///|
pub fn SidebarShellState::set_mode(
  self : SidebarShellState,
  mode : SidebarMode,
) -> Unit {
  self.mode = mode
}

///|
pub fn SidebarShellState::open_drawer(self : SidebarShellState) -> Unit {
  self.drawer_open = true
}

///|
pub fn SidebarShellState::close_drawer(self : SidebarShellState) -> Unit {
  self.drawer_open = false
}

///|
pub fn SidebarShellState::toggle_drawer(self : SidebarShellState) -> Bool {
  self.drawer_open = !self.drawer_open
  self.drawer_open
}

///|
pub fn SidebarShellState::set_selected_id(
  self : SidebarShellState,
  id : String,
) -> Unit {
  self.selected_id = id
}

///|
pub fn SidebarShellState::set_window_active(
  self : SidebarShellState,
  active : Bool,
) -> Unit {
  self.window_active = active
}

///|
pub fn SidebarShellState::toggle_collapsed(self : SidebarShellState) -> Bool {
  self.collapsed = !self.collapsed
  self.collapsed
}

///|
pub fn SidebarShellState::set_width(
  self : SidebarShellState,
  w : Double,
) -> Double {
  self.width = w.max(self.min_width).min(self.max_width)
  self.width
}

///|
pub fn SidebarShellState::select(self : SidebarShellState, id : String) -> Bool {
  for sec in self.sections {
    for it in sec.items {
      if it.id == id && !it.disabled {
        self.selected_id = id
        return true
      }
    }
  }
  false
}

///|
pub fn SidebarShellState::toggle_section(
  self : SidebarShellState,
  sec_id : String,
) -> Bool {
  for sec in self.sections {
    if sec.id == sec_id && sec.collapsible {
      sec.open = !sec.open
      return sec.open
    }
  }
  false
}

///|
pub fn SidebarShellState::visible_items(
  self : SidebarShellState,
) -> Array[SidebarItem] {
  let out : Array[SidebarItem] = []
  for sec in self.sections {
    if sec.open || !sec.collapsible {
      for it in sec.items {
        out.push(it)
      }
    }
  }
  out
}

///|
pub fn SidebarShellState::move_selection(
  self : SidebarShellState,
  delta : Int32,
) -> String {
  let vis = self.visible_items()
  if vis.length() == 0 {
    return self.selected_id
  }
  let mut cur = -1
  for i in 0..<vis.length() {
    if vis[i].id == self.selected_id {
      cur = i
      break
    }
  }
  let step = if delta >= 0 { 1 } else { -1 }
  let start = if cur < 0 {
    if step > 0 {
      0
    } else {
      vis.length() - 1
    }
  } else {
    cur + step
  }
  let mut i = start
  while i >= 0 && i < vis.length() {
    if !vis[i].disabled {
      self.selected_id = vis[i].id
      return self.selected_id
    }
    i += step
  }
  self.selected_id
}
