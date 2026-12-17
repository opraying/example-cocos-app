///|
/// Portable OS Menu Bar, Dock Menu, Window Menu, and Context Menu capability
/// (`caps/menu`, `supported_targets = "native+js"`).

///|
#derive(Eq, Debug)
pub(all) enum MenuItemKind {
  Normal
  Separator
  Submenu
  Checkbox
  Radio
}

///|
#derive(Eq, Debug)
pub(all) struct MenuItemSpec {
  id : String
  label : String
  accelerator : String?
  enabled : Bool
  checked : Bool
  kind : MenuItemKind
  role : String?
  submenu : Array[MenuItemSpec]
}

///|
pub fn MenuItemSpec::new(
  id : String,
  label : String,
  accelerator~ : String? = None,
  enabled~ : Bool = true,
  checked~ : Bool = false,
  kind~ : MenuItemKind = Normal,
  role~ : String? = None,
  submenu~ : Array[MenuItemSpec] = [],
) -> MenuItemSpec {
  { id, label, accelerator, enabled, checked, kind, role, submenu, }
}

///|
pub fn MenuItemSpec::separator(id~ : String = "sep") -> MenuItemSpec {
  {
    id,
    label: "",
    accelerator: None,
    enabled: false,
    checked: false,
    kind: Separator,
    role: None,
    submenu: [],
  }
}

///|
#derive(Eq, Debug)
pub(all) struct MenuSpec {
  id : String
  items : Array[MenuItemSpec]
}

///|
pub fn MenuSpec::new(id : String, items : Array[MenuItemSpec]) -> MenuSpec {
  { id, items, }
}

///|
pub fn parse_menu_spec_json(raw : String) -> Result[MenuSpec, String] {
  let parsed : Result[Json, _] = Ok(@json.parse(raw)) catch { e => Err(e) }
  let obj = match parsed {
    Ok(Object(m)) => m
    _ => return Err("menu spec must be a JSON object")
  }
  let id = match obj.get("id") {
    Some(String(s)) => s
    _ => "menu"
  }
  fn parse_items(arr : Array[Json]) -> Array[MenuItemSpec] {
    let out : Array[MenuItemSpec] = []
    for x in arr {
      match x {
        Object(im) => {
          let iid = match im.get("id") {
            Some(String(s)) => s
            _ => ""
          }
          let label = match im.get("label") {
            Some(String(s)) => s
            _ => ""
          }
          let accel = match im.get("accelerator") {
            Some(String(s)) if s != "" => Some(s)
            _ => None
          }
          let enabled = match im.get("enabled") {
            Some(False) => false
            _ => true
          }
          let checked = match im.get("checked") {
            Some(True) => true
            _ => false
          }
          let kind = match im.get("kind") {
            Some(String("separator")) => MenuItemKind::Separator
            Some(String("submenu")) => MenuItemKind::Submenu
            Some(String("checkbox")) => MenuItemKind::Checkbox
            Some(String("radio")) => MenuItemKind::Radio
            _ => MenuItemKind::Normal
          }
          let role = match im.get("role") {
            Some(String(s)) if s != "" => Some(s)
            _ => None
          }
          let submenu = match im.get("submenu") {
            Some(Array(sub)) => parse_items(sub)
            _ => []
          }
          out.push({
            id: iid,
            label,
            accelerator: accel,
            enabled,
            checked,
            kind,
            role,
            submenu,
          })
        }
        _ => ()
      }
    }
    out
  }
  let items = match obj.get("items") {
    Some(Array(arr)) => parse_items(arr)
    _ => []
  }
  Ok({ id, items, })
}

///|
pub(open) trait MenuDriver {
  fn is_supported(Self) -> Bool
  fn set_app_menu(Self, MenuSpec, (String) -> Unit) -> Result[Unit, String]
  fn set_dock_menu(Self, MenuSpec, (String) -> Unit) -> Result[Unit, String]
  fn set_window_menu(Self, String, MenuSpec, (String) -> Unit) -> Result[
    Unit,
    String,
  ]
  fn popup_context_menu(
    Self,
    String,
    Double,
    Double,
    MenuSpec,
    (String) -> Unit,
  ) -> Result[Unit, String]
}

///|
pub struct NoopMenuDriver(Unit)

///|
pub fn NoopMenuDriver::new() -> NoopMenuDriver {
  NoopMenuDriver(())
}

///|
pub impl MenuDriver for NoopMenuDriver with fn is_supported(_self) {
  false
}

///|
pub impl MenuDriver for NoopMenuDriver with fn set_app_menu(
  _self,
  _menu,
  _on_click,
) {
  Err("menus unsupported on this platform")
}

///|
pub impl MenuDriver for NoopMenuDriver with fn set_dock_menu(
  _self,
  _menu,
  _on_click,
) {
  Err("dock menu unsupported on this platform")
}

///|
pub impl MenuDriver for NoopMenuDriver with fn set_window_menu(
  _self,
  _win_id,
  _menu,
  _on_click,
) {
  Err("window menu unsupported on this platform")
}

///|
pub impl MenuDriver for NoopMenuDriver with fn popup_context_menu(
  _self,
  _win_id,
  _x,
  _y,
  _menu,
  _on_click,
) {
  Err("context menu unsupported on this platform")
}

///|
pub struct MemoryMenuDriver {
  priv mut app_menu_val : MenuSpec?
  priv mut dock_menu_val : MenuSpec?
  priv window_menus : Map[String, MenuSpec]
  priv context_popups : Array[(String, Double, Double, MenuSpec)]
  priv mut last_handler : ((String) -> Unit)?
}

///|
pub fn MemoryMenuDriver::new() -> MemoryMenuDriver {
  {
    app_menu_val: None,
    dock_menu_val: None,
    window_menus: Map([]),
    context_popups: [],
    last_handler: None,
  }
}

///|
pub fn MemoryMenuDriver::app_menu(self : MemoryMenuDriver) -> MenuSpec? {
  self.app_menu_val
}

///|
pub fn MemoryMenuDriver::dock_menu(self : MemoryMenuDriver) -> MenuSpec? {
  self.dock_menu_val
}

///|
pub fn MemoryMenuDriver::window_menu(
  self : MemoryMenuDriver,
  window_id : String,
) -> MenuSpec? {
  self.window_menus.get(window_id)
}

///|
pub fn MemoryMenuDriver::context_popup_count(self : MemoryMenuDriver) -> Int32 {
  self.context_popups.length()
}

///|
pub fn MemoryMenuDriver::simulate_click(
  self : MemoryMenuDriver,
  item_id : String,
) -> Bool {
  match self.last_handler {
    Some(cb) => {
      cb(item_id)
      true
    }
    None => false
  }
}

///|
pub impl MenuDriver for MemoryMenuDriver with fn is_supported(_self) {
  true
}

///|
pub impl MenuDriver for MemoryMenuDriver with fn set_app_menu(
  self,
  menu,
  on_click,
) {
  self.app_menu_val = Some(menu)
  self.last_handler = Some(on_click)
  Ok(())
}

///|
pub impl MenuDriver for MemoryMenuDriver with fn set_dock_menu(
  self,
  menu,
  on_click,
) {
  self.dock_menu_val = Some(menu)
  self.last_handler = Some(on_click)
  Ok(())
}

///|
pub impl MenuDriver for MemoryMenuDriver with fn set_window_menu(
  self,
  win_id,
  menu,
  on_click,
) {
  self.window_menus.set(win_id, menu)
  self.last_handler = Some(on_click)
  Ok(())
}

///|
pub impl MenuDriver for MemoryMenuDriver with fn popup_context_menu(
  self,
  win_id,
  x,
  y,
  menu,
  on_click,
) {
  self.context_popups.push((win_id, x, y, menu))
  self.last_handler = Some(on_click)
  Ok(())
}

///|
pub struct MenuHost {
  priv driver : &MenuDriver
  priv clicks : Array[String]
}

///|
pub fn[D : MenuDriver] MenuHost::new(driver : D) -> MenuHost {
  { driver, clicks: [], }
}

///|
pub fn MenuHost::new_dyn(driver : &MenuDriver) -> MenuHost {
  { driver, clicks: [], }
}

///|
pub fn MenuHost::is_supported(self : MenuHost) -> Bool {
  self.driver.is_supported()
}

///|
pub fn MenuHost::set_app_menu(
  self : MenuHost,
  menu : MenuSpec,
) -> Result[Unit, String] {
  self.driver.set_app_menu(menu, fn(id) { self.clicks.push(id) })
}

///|
pub fn MenuHost::set_dock_menu(
  self : MenuHost,
  menu : MenuSpec,
) -> Result[Unit, String] {
  self.driver.set_dock_menu(menu, fn(id) { self.clicks.push(id) })
}

///|
pub fn MenuHost::set_window_menu(
  self : MenuHost,
  window_id : String,
  menu : MenuSpec,
) -> Result[Unit, String] {
  self.driver.set_window_menu(window_id, menu, fn(id) { self.clicks.push(id) })
}

///|
pub fn MenuHost::popup_context_menu(
  self : MenuHost,
  window_id : String,
  x : Double,
  y : Double,
  menu : MenuSpec,
) -> Result[Unit, String] {
  self.driver.popup_context_menu(window_id, x, y, menu, fn(id) {
    self.clicks.push(id)
  })
}

///|
pub fn MenuHost::drain_clicks(self : MenuHost) -> Array[String] {
  let out = self.clicks.copy()
  self.clicks.clear()
  out
}
