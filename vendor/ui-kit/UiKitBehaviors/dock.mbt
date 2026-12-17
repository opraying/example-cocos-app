///|
/// Headless dock layout state (`DockAreaState`) & JSON codec.

///|
pub const DOCK_MIN_SIZE : Double = 120.0

///|
pub const DOCK_DEFAULT_SIZE : Double = 260.0

///|
#derive(Eq, Debug)
pub(all) enum DockPlacement {
  Center
  Left
  Right
  Bottom
}

///|
pub fn DockPlacement::name(self : DockPlacement) -> String {
  match self {
    Center => "center"
    Left => "left"
    Right => "right"
    Bottom => "bottom"
  }
}

///|
pub fn DockPlacement::parse(s : String) -> DockPlacement {
  match s {
    "left" => Left
    "right" => Right
    "bottom" => Bottom
    _ => Center
  }
}

///|
#derive(Eq, Debug)
pub(all) enum DockPanelInfo {
  Stack(sizes~ : Array[Double], axis~ : SplitAxis)
  Tabs(active_index~ : Int32)
  Panel(id~ : String)
}

///|
#derive(Eq, Debug)
pub(all) struct DockPanelState {
  panel_name : String
  children : Array[DockPanelState]
  info : DockPanelInfo
}

///|
pub fn DockPanelState::leaf(id : String) -> DockPanelState {
  { panel_name: "Panel", children: [], info: Panel(id~), }
}

///|
pub fn DockPanelState::tabs(
  panels : Array[String],
  active_index~ : Int32 = 0,
) -> DockPanelState {
  let children = panels.map(fn(id) { DockPanelState::leaf(id) })
  let clamped = if children.length() == 0 {
    0
  } else {
    active_index.max(0).min(children.length() - 1)
  }
  { panel_name: "TabPanel", children, info: Tabs(active_index=clamped), }
}

///|
pub fn DockPanelState::stack(
  axis : SplitAxis,
  sizes : Array[Double],
  children : Array[DockPanelState],
) -> DockPanelState {
  { panel_name: "StackPanel", children, info: Stack(sizes~, axis~), }
}

///|
#derive(Eq, Debug)
pub(all) struct DockEdgeState {
  panel : DockPanelState
  placement : DockPlacement
  size : Double
  open : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct DockAreaState {
  version : Int32?
  center : DockPanelState
  left_dock : DockEdgeState?
  right_dock : DockEdgeState?
  bottom_dock : DockEdgeState?
}

///|
pub fn DockAreaState::new(
  center : DockPanelState,
  left_dock~ : DockEdgeState? = None,
  right_dock~ : DockEdgeState? = None,
  bottom_dock~ : DockEdgeState? = None,
  version~ : Int32? = Some(1),
) -> DockAreaState {
  { version, center, left_dock, right_dock, bottom_dock, }
}

///|
pub fn DockAreaState::toggle_dock(
  self : DockAreaState,
  placement : DockPlacement,
) -> DockAreaState {
  match placement {
    Left =>
      match self.left_dock {
        Some(d) => { ..self, left_dock: Some({ ..d, open: !d.open, }), }
        None => self
      }
    Right =>
      match self.right_dock {
        Some(d) => { ..self, right_dock: Some({ ..d, open: !d.open, }), }
        None => self
      }
    Bottom =>
      match self.bottom_dock {
        Some(d) => { ..self, bottom_dock: Some({ ..d, open: !d.open, }), }
        None => self
      }
    Center => self
  }
}

///|
pub fn DockAreaState::resize_dock(
  self : DockAreaState,
  placement : DockPlacement,
  size : Double,
) -> DockAreaState {
  let clamped = size.max(DOCK_MIN_SIZE)
  match placement {
    Left =>
      match self.left_dock {
        Some(d) => { ..self, left_dock: Some({ ..d, size: clamped, }), }
        None => self
      }
    Right =>
      match self.right_dock {
        Some(d) => { ..self, right_dock: Some({ ..d, size: clamped, }), }
        None => self
      }
    Bottom =>
      match self.bottom_dock {
        Some(d) => { ..self, bottom_dock: Some({ ..d, size: clamped, }), }
        None => self
      }
    Center => self
  }
}

///|
fn dock_panel_to_json(p : DockPanelState) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("panel_name", Json::string(p.panel_name))
  let kids = p.children.map(dock_panel_to_json)
  obj.set("children", Json::array(kids))
  let info_obj : Map[String, Json] = Map([])
  match p.info {
    Stack(sizes~, axis~) => {
      let s_obj : Map[String, Json] = Map([])
      s_obj.set("sizes", Json::array(sizes.map(fn(s) { Json::number(s) })))
      s_obj.set(
        "axis",
        Json::number(
          match axis {
            Horizontal => 0.0
            Vertical => 1.0
          },
        ),
      )
      info_obj.set("stack", Json::object(s_obj))
    }
    Tabs(active_index~) => {
      let t_obj : Map[String, Json] = Map([])
      t_obj.set("active_index", Json::number(active_index.to_double()))
      info_obj.set("tabs", Json::object(t_obj))
    }
    Panel(id~) => {
      let p_obj : Map[String, Json] = Map([])
      p_obj.set("id", Json::string(id))
      info_obj.set("panel", Json::object(p_obj))
    }
  }
  obj.set("info", Json::object(info_obj))
  Json::object(obj)
}

///|
fn dock_edge_to_json(d : DockEdgeState) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("panel", dock_panel_to_json(d.panel))
  obj.set("placement", Json::string(d.placement.name()))
  obj.set("size", Json::number(d.size))
  obj.set("open", Json::boolean(d.open))
  Json::object(obj)
}

///|
pub fn DockAreaState::to_json_string(self : DockAreaState) -> String {
  let root : Map[String, Json] = Map([])
  match self.version {
    Some(v) => root.set("version", Json::number(v.to_double()))
    None => root.set("version", Json::null())
  }
  root.set("center", dock_panel_to_json(self.center))
  match self.left_dock {
    Some(d) => root.set("left_dock", dock_edge_to_json(d))
    None => ()
  }
  match self.right_dock {
    Some(d) => root.set("right_dock", dock_edge_to_json(d))
    None => ()
  }
  match self.bottom_dock {
    Some(d) => root.set("bottom_dock", dock_edge_to_json(d))
    None => ()
  }
  Json::object(root).stringify()
}

///|
fn json_panel_from(j : Json) -> Result[DockPanelState, String] {
  let obj = match j {
    Object(m) => m
    _ => return Err("dock panel must be an object")
  }
  let panel_name = match obj.get("panel_name") {
    Some(String(s)) => s
    _ => "Panel"
  }
  let children : Array[DockPanelState] = []
  match obj.get("children") {
    Some(Array(arr)) =>
      for item in arr {
        match json_panel_from(item) {
          Ok(c) => children.push(c)
          Err(e) => return Err(e)
        }
      }
    _ => ()
  }
  let info_obj = match obj.get("info") {
    Some(Object(m)) => m
    _ => return Err("dock panel info must be an object")
  }
  let info = if info_obj.contains("stack") {
    match info_obj.get("stack") {
      Some(Object(sm)) => {
        let sizes : Array[Double] = []
        match sm.get("sizes") {
          Some(Array(arr)) =>
            for item in arr {
              match item {
                Number(v, ..) => sizes.push(v)
                _ => ()
              }
            }
          _ => ()
        }
        let axis = match sm.get("axis") {
          Some(Number(v, ..)) if v.round().to_int() != 0 => SplitAxis::Vertical
          _ => SplitAxis::Horizontal
        }
        Stack(sizes~, axis~)
      }
      _ => return Err("invalid dock stack info")
    }
  } else if info_obj.contains("tabs") {
    match info_obj.get("tabs") {
      Some(Object(tm)) => {
        let active_index = match tm.get("active_index") {
          Some(Number(v, ..)) => v.round().to_int()
          _ => 0
        }
        Tabs(active_index~)
      }
      _ => return Err("invalid dock tabs info")
    }
  } else if info_obj.contains("panel") {
    let id = match info_obj.get("panel") {
      Some(Object(pm)) =>
        match pm.get("id") {
          Some(String(s)) => s
          _ => panel_name
        }
      _ => panel_name
    }
    Panel(id~)
  } else {
    return Err("dock panel info must contain stack, tabs, or panel")
  }
  Ok({ panel_name, children, info, })
}

///|
fn json_edge_from(j : Json) -> Result[DockEdgeState, String] {
  let obj = match j {
    Object(m) => m
    _ => return Err("dock edge must be an object")
  }
  let panel = match obj.get("panel") {
    Some(p) =>
      match json_panel_from(p) {
        Ok(ps) => ps
        Err(e) => return Err(e)
      }
    None => return Err("dock edge missing panel")
  }
  let placement = match obj.get("placement") {
    Some(String(s)) => DockPlacement::parse(s)
    _ => Center
  }
  let size = match obj.get("size") {
    Some(Number(v, ..)) => v.max(DOCK_MIN_SIZE)
    _ => DOCK_DEFAULT_SIZE
  }
  let open = match obj.get("open") {
    Some(True) => true
    _ => false
  }
  Ok({ panel, placement, size, open, })
}

///|
pub fn DockAreaState::from_json_string(
  raw : String,
) -> Result[DockAreaState, String] {
  let parsed = @json.parse(raw) catch {
    _ => return Err("dock JSON parse error")
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("dock JSON root must be an object")
  }
  let version : Int32? = match obj.get("version") {
    Some(Number(v, ..)) => Some(v.round().to_int())
    _ => None
  }
  let center = match obj.get("center") {
    Some(c) =>
      match json_panel_from(c) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
    None => return Err("dock JSON missing center")
  }
  let left_dock = match obj.get("left_dock") {
    Some(Null) | None => None
    Some(d) =>
      match json_edge_from(d) {
        Ok(e) => Some(e)
        Err(err) => return Err(err)
      }
  }
  let right_dock = match obj.get("right_dock") {
    Some(Null) | None => None
    Some(d) =>
      match json_edge_from(d) {
        Ok(e) => Some(e)
        Err(err) => return Err(err)
      }
  }
  let bottom_dock = match obj.get("bottom_dock") {
    Some(Null) | None => None
    Some(d) =>
      match json_edge_from(d) {
        Ok(e) => Some(e)
        Err(err) => return Err(err)
      }
  }
  Ok({ version, center, left_dock, right_dock, bottom_dock, })
}
