///|
/// Generated thin functions (P4b/P4c "migration skeleton"): one
/// prefix-free entry per prop-bag catalog component. Each assembles a
/// `PropBag` from labelled arguments, maps component events to the typed
/// callbacks, and mounts the entry registered under the component name in
/// the nearest `KitEnv` (falling back to the static catalog entry).
/// Callbacks are `Unit` closures (§3.2); state is owned by the caller
/// (controlled), so `sync` patches are not applied here.
/// Regenerate with the table in COMPONENT_AUTHORING_PROGRESS.md (P4c).

///|
fn pairs_value(items : Array[(String, String)]) -> @spec.PropValue {
  Json(
    Json::array(
      items.map(fn(p) { Json::array([Json::string(p.0), Json::string(p.1)]) }),
    ),
  )
}

///|
let fallback_cache : Ref[@UiKitAuthoring.ComponentRegistry?] = Ref(None)

///|
fn fallback_entry(name : String) -> @UiKitAuthoring.RegistryEntry {
  let reg = match fallback_cache.val {
    Some(r) => r
    None => {
      let r = catalog_registry()
      fallback_cache.val = Some(r)
      r
    }
  }
  match reg.get(name) {
    Some(e) => e
    None => abort("UiKitComponents: " + name + " is not a catalog entry")
  }
}

///|
fn common_props(
  bag : @spec.PropBag,
  testid : String,
  class : String,
) -> @spec.PropBag {
  let b1 = if testid.is_empty() { bag } else { bag.set("testid", Str(testid)) }
  if class.is_empty() {
    b1
  } else {
    b1.set("class", Str(class))
  }
}

///|
/// `Badge` (catalog entry; see `@spec.find_component_spec("Badge")`).
pub fn[PProps, Msg, R] badge(
  h : @Ui.ViewCtx[PProps],
  label~ : String = "Badge",
  tone~ : String = "neutral",
  dot~ : Bool = false,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("label", Str(label)),
    ("tone", Str(tone)),
    ("dot", Bool(dot)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Badge",
    fallback_entry("Badge"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `Tabs` (catalog entry; see `@spec.find_component_spec("Tabs")`).
pub fn[PProps, Msg, R] tabs(
  h : @Ui.ViewCtx[PProps],
  items~ : Array[(String, String)] = [],
  active~ : String = "",
  on_select? : (String) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("items", pairs_value(items)),
    ("active", Str(active)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Tabs",
    fallback_entry("Tabs"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("select", [Str(v), ..]) =>
          match on_select {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Input` (catalog entry; see `@spec.find_component_spec("Input")`).
pub fn[PProps, Msg, R] input(
  h : @Ui.ViewCtx[PProps],
  value~ : String = "",
  placeholder~ : String = "",
  input_type~ : String = "text",
  disabled~ : Bool = false,
  invalid~ : Bool = false,
  on_input? : (String) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("value", Str(value)),
    ("placeholder", Str(placeholder)),
    ("input_type", Str(input_type)),
    ("disabled", Bool(disabled)),
    ("invalid", Bool(invalid)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Input",
    fallback_entry("Input"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("input", [Str(v), ..]) =>
          match on_input {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Field` (catalog entry; see `@spec.find_component_spec("Field")`).
pub fn[PProps, Msg, R] field(
  h : @Ui.ViewCtx[PProps],
  label~ : String = "",
  hint~ : String = "",
  error~ : String = "",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("label", Str(label)),
    ("hint", Str(hint)),
    ("error", Str(error)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Field",
    fallback_entry("Field"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `Slider` (catalog entry; see `@spec.find_component_spec("Slider")`).
pub fn[PProps, Msg, R] slider(
  h : @Ui.ViewCtx[PProps],
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  disabled~ : Bool = false,
  label~ : String = "",
  on_change? : (Double) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("value", Num(value)),
    ("min", Num(min)),
    ("max", Num(max)),
    ("disabled", Bool(disabled)),
    ("label", Str(label)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Slider",
    fallback_entry("Slider"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("change", [Num(v), ..]) =>
          match on_change {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Progress` (catalog entry; see `@spec.find_component_spec("Progress")`).
pub fn[PProps, Msg, R] progress(
  h : @Ui.ViewCtx[PProps],
  value~ : Double = 0.0,
  indeterminate~ : Bool = false,
  label~ : String = "",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("value", Num(value)),
    ("indeterminate", Bool(indeterminate)),
    ("label", Str(label)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Progress",
    fallback_entry("Progress"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `Separator` (catalog entry; see `@spec.find_component_spec("Separator")`).
pub fn[PProps, Msg, R] separator(
  h : @Ui.ViewCtx[PProps],
  vertical~ : Bool = false,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([("vertical", Bool(vertical))])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Separator",
    fallback_entry("Separator"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `Callout` (catalog entry; see `@spec.find_component_spec("Callout")`).
pub fn[PProps, Msg, R] callout(
  h : @Ui.ViewCtx[PProps],
  title~ : String = "",
  body~ : String = "",
  tone~ : String = "neutral",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("title", Str(title)),
    ("body", Str(body)),
    ("tone", Str(tone)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Callout",
    fallback_entry("Callout"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `Skeleton` (catalog entry; see `@spec.find_component_spec("Skeleton")`).
pub fn[PProps, Msg, R] skeleton(
  h : @Ui.ViewCtx[PProps],
  variant~ : String = "block",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([("variant", Str(variant))])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Skeleton",
    fallback_entry("Skeleton"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `Avatar` (catalog entry; see `@spec.find_component_spec("Avatar")`).
pub fn[PProps, Msg, R] avatar(
  h : @Ui.ViewCtx[PProps],
  initials~ : String = "?",
  size~ : String = "md",
  size_px? : Double,
  bg? : UInt32,
  tone~ : String = "accent",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut bag = @spec.PropBag::of([
    ("initials", Str(initials)),
    ("size", Str(size)),
    ("tone", Str(tone)),
  ])
  match size_px {
    Some(px) => bag = bag.set("size_px", Num(px))
    None => ()
  }
  match bg {
    Some(c) => bag = bag.set("bg", Num((c & 0xFFFFFFU).to_double()))
    None => ()
  }
  @UiKitAuthoring.mount_bag_named(
    h,
    "Avatar",
    fallback_entry("Avatar"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `Kbd` (catalog entry; see `@spec.find_component_spec("Kbd")`).
pub fn[PProps, Msg, R] kbd(
  h : @Ui.ViewCtx[PProps],
  text~ : String = "⌘K",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([("text", Str(text))])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Kbd",
    fallback_entry("Kbd"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `Accordion` (catalog entry; see `@spec.find_component_spec("Accordion")`).
pub fn[PProps, Msg, R] accordion(
  h : @Ui.ViewCtx[PProps],
  items~ : Array[(String, String)] = [],
  active~ : String = "",
  open_ids~ : Array[String] = [],
  on_toggle? : (String) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("items", pairs_value(items)),
    ("active", Str(active)),
    ("open_ids", @UiKitAuthoring.encode_str_array(open_ids)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Accordion",
    fallback_entry("Accordion"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("toggle", [Str(v), ..]) =>
          match on_toggle {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Sheet` (catalog entry; see `@spec.find_component_spec("Sheet")`).
pub fn[PProps, Msg, R] sheet(
  h : @Ui.ViewCtx[PProps],
  open~ : Bool = false,
  side~ : String = "right",
  close_on_backdrop~ : Bool = true,
  on_dismiss? : () -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("open", Bool(open)),
    ("side", Str(side)),
    ("close_on_backdrop", Bool(close_on_backdrop)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Sheet",
    fallback_entry("Sheet"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("dismiss", _) =>
          match on_dismiss {
            Some(f) => f()
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Menu` (catalog entry; see `@spec.find_component_spec("Menu")`).
pub fn[PProps, Msg, R] menu(
  h : @Ui.ViewCtx[PProps],
  items~ : Json = Json::array([]),
  open~ : Bool = true,
  highlighted~ : String = "",
  on_select? : (String) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("items", Json(items)),
    ("open", Bool(open)),
    ("highlighted", Str(highlighted)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Menu",
    fallback_entry("Menu"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("select", [Str(v), ..]) =>
          match on_select {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Select` (catalog entry; see `@spec.find_component_spec("Select")`).
pub fn[PProps, Msg, R] select(
  h : @Ui.ViewCtx[PProps],
  options~ : Array[(String, String)] = [],
  value~ : String = "",
  placeholder~ : String = "Select…",
  open~ : Bool = false,
  highlighted~ : String = "",
  disabled~ : Bool = false,
  on_open_change? : (Bool) -> Unit,
  on_select? : (String) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("options", pairs_value(options)),
    ("value", Str(value)),
    ("placeholder", Str(placeholder)),
    ("open", Bool(open)),
    ("highlighted", Str(highlighted)),
    ("disabled", Bool(disabled)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Select",
    fallback_entry("Select"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("open_change", [Bool(v), ..]) =>
          match on_open_change {
            Some(f) => f(v)
            None => ()
          }
        ("select", [Str(v), ..]) =>
          match on_select {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Toast` (catalog entry; see `@spec.find_component_spec("Toast")`).
pub fn[PProps, Msg, R] toast(
  h : @Ui.ViewCtx[PProps],
  title~ : String = "Notification",
  body~ : String = "",
  open~ : Bool = true,
  on_dismiss? : () -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("title", Str(title)),
    ("body", Str(body)),
    ("open", Bool(open)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Toast",
    fallback_entry("Toast"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("dismiss", _) =>
          match on_dismiss {
            Some(f) => f()
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Breadcrumb` (catalog entry; see `@spec.find_component_spec("Breadcrumb")`).
pub fn[PProps, Msg, R] breadcrumb(
  h : @Ui.ViewCtx[PProps],
  items~ : Array[(String, String)] = [],
  separator~ : String = "/",
  on_navigate? : (String) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("items", pairs_value(items)),
    ("separator", Str(separator)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Breadcrumb",
    fallback_entry("Breadcrumb"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("navigate", [Str(v), ..]) =>
          match on_navigate {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `EmptyState` (catalog entry; see `@spec.find_component_spec("EmptyState")`).
pub fn[PProps, Msg, R] empty_state(
  h : @Ui.ViewCtx[PProps],
  title~ : String = "Empty",
  detail~ : String = "",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([("title", Str(title)), ("detail", Str(detail))])
  @UiKitAuthoring.mount_bag_named(
    h,
    "EmptyState",
    fallback_entry("EmptyState"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `NavStack` (catalog entry; see `@spec.find_component_spec("NavStack")`).
pub fn[PProps, Msg, R] nav_stack(
  h : @Ui.ViewCtx[PProps],
  title~ : String = "",
  subtitle~ : String = "",
  back_label~ : String = "Back",
  can_back~ : Bool = false,
  header_hidden~ : Bool = false,
  large_title~ : Bool = false,
  on_back? : () -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("title", Str(title)),
    ("subtitle", Str(subtitle)),
    ("back_label", Str(back_label)),
    ("can_back", Bool(can_back)),
    ("header_hidden", Bool(header_hidden)),
    ("large_title", Bool(large_title)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "NavStack",
    fallback_entry("NavStack"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("back", _) =>
          match on_back {
            Some(f) => f()
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `NavTabs` (catalog entry; see `@spec.find_component_spec("NavTabs")`).
pub fn[PProps, Msg, R] nav_tabs(
  h : @Ui.ViewCtx[PProps],
  items~ : Array[(String, String)] = [],
  active~ : String = "",
  placement~ : String = "top",
  on_change? : (String) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("items", pairs_value(items)),
    ("active", Str(active)),
    ("placement", Str(placement)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "NavTabs",
    fallback_entry("NavTabs"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("change", [Str(v), ..]) =>
          match on_change {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Chip` (catalog entry; see `@spec.find_component_spec("Chip")`).
pub fn[PProps, Msg, R] chip(
  h : @Ui.ViewCtx[PProps],
  label : String,
  selected~ : Bool = false,
  on_press? : () -> Unit,
  on_change? : (Bool) -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("label", Str(label)),
    ("selected", Bool(selected)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Chip",
    fallback_entry("Chip"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      args,
    ) {
      match (ev, args) {
        ("press", _) =>
          match on_press {
            Some(f) => f()
            None => ()
          }
        ("change", [Bool(v), ..]) =>
          match on_change {
            Some(f) => f(v)
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `Spinner` (catalog entry; see `@spec.find_component_spec("Spinner")`).
pub fn[PProps, Msg, R] spinner(
  h : @Ui.ViewCtx[PProps],
  label~ : String = "",
  size~ : Int32 = 24,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("label", Str(label)),
    ("size", Num(size.to_double())),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "Spinner",
    fallback_entry("Spinner"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `StatCard` (catalog entry; see `@spec.find_component_spec("StatCard")`).
pub fn[PProps, Msg, R] stat_card(
  h : @Ui.ViewCtx[PProps],
  title : String,
  value : String,
  accent? : UInt32,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([("title", Str(title)), ("value", Str(value))])
  let bag = match accent {
    Some(c) => bag.set("accent", Num(c.to_double()))
    None => bag
  }
  @UiKitAuthoring.mount_bag_named(
    h,
    "StatCard",
    fallback_entry("StatCard"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `KeyValueTable` (catalog entry; see `@spec.find_component_spec("KeyValueTable")`).
pub fn[PProps, Msg, R] key_value_table(
  h : @Ui.ViewCtx[PProps],
  rows~ : Array[(String, String)] = [],
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([("rows", pairs_value(rows))])
  @UiKitAuthoring.mount_bag_named(
    h,
    "KeyValueTable",
    fallback_entry("KeyValueTable"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `LinkView` (catalog entry; see `@spec.find_component_spec("LinkView")`).
pub fn[PProps, Msg, R] link_view(
  h : @Ui.ViewCtx[PProps],
  label : String,
  href~ : String = "",
  kind~ : String = "inline",
  disabled~ : Bool = false,
  current~ : Bool = false,
  on_press? : () -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("label", Str(label)),
    ("href", Str(href)),
    ("kind", Str(kind)),
    ("disabled", Bool(disabled)),
    ("current", Bool(current)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "LinkView",
    fallback_entry("LinkView"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      _args,
    ) {
      match ev {
        "press" =>
          match on_press {
            Some(f) => f()
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `AvatarGroup` (catalog entry; see `@spec.find_component_spec("AvatarGroup")`).
pub fn[PProps, Msg, R] avatar_group(
  h : @Ui.ViewCtx[PProps],
  items~ : Array[(String, String)] = [],
  max_visible~ : Int32 = 3,
  size~ : Double = 32.0,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("items", pairs_value(items)),
    ("max_visible", Num(max_visible.to_double())),
    ("size", Num(size)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "AvatarGroup",
    fallback_entry("AvatarGroup"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `GlassCard` (catalog entry; see `@spec.find_component_spec("GlassCard")`).
pub fn[PProps, Msg, R] glass_card(
  h : @Ui.ViewCtx[PProps],
  title~ : String = "",
  subtitle~ : String = "",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("title", Str(title)),
    ("subtitle", Str(subtitle)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "GlassCard",
    fallback_entry("GlassCard"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class)),
    key?,
  )
}

///|
/// `ShortcutSheet` (catalog entry; see `@spec.find_component_spec("ShortcutSheet")`).
pub fn[PProps, Msg, R] shortcut_sheet(
  h : @Ui.ViewCtx[PProps],
  entries~ : Json = Json::array([]),
  open~ : Bool = false,
  title~ : String = "Keyboard Shortcuts",
  on_dismiss? : () -> Unit,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let bag = @spec.PropBag::of([
    ("entries", Json(entries)),
    ("open", Bool(open)),
    ("title", Str(title)),
  ])
  @UiKitAuthoring.mount_bag_named(
    h,
    "ShortcutSheet",
    fallback_entry("ShortcutSheet"),
    @UiKitAuthoring.BagProps::new(common_props(bag, testid, class), emit=fn(
      ev,
      _args,
    ) {
      match ev {
        "dismiss" =>
          match on_dismiss {
            Some(f) => f()
            None => ()
          }
        _ => ()
      }
    }),
    key?,
  )
}

///|
/// `NavScreen` (catalog entry; see `@spec.find_component_spec("NavScreen")`).
pub fn[PProps, Msg, R] nav_screen(
  h : @Ui.ViewCtx[PProps],
  content : @Ui.ViewNode[Msg, R],
  screen_key~ : String = "",
  title~ : String = "",
  subtitle~ : String = "",
  header_hidden~ : Bool = false,
  active~ : Bool = true,
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let design = match h.read_shared(@UiKitAuthoring.kit_env_slot) {
    Some(r) =>
      match r.env() {
        Some(env) => env.design()
        None => @skin.default_design()
      }
    None => @skin.default_design()
  }
  let base_cls = if active {
    @skin.part_class(design, "nav.screen", extra=class)
  } else {
    "hidden"
  }
  let mut b : @Ui.ViewBuilder[Msg, R] = @Ui.ViewBuilder::make("ui:vstack")
    .attr("data-slot", "nav-screen-body")
    .attr("role", "region")
    .class_name(base_cls)
    .prop_str("class", base_cls)
    .prop_str("screen_key", screen_key)
    .prop_str("title", title)
    .prop_str("subtitle", subtitle)
    .prop_bool("header_hidden", header_hidden)
    .prop_bool("active", active)
  if !testid.is_empty() {
    b = b
      .attr("id", testid)
      .attr("data-testid", testid)
      .prop_str("testid", testid)
  }
  match key {
    Some(k) => b = b.key(k)
    None => ()
  }
  b.children([content])
}

///|
/// `NavSplit` (catalog entry; see `@spec.find_component_spec("NavSplit")`).
pub fn[PProps, Msg, R] nav_split(
  h : @Ui.ViewCtx[PProps],
  content : @Ui.ViewNode[Msg, R],
  sidebar? : @Ui.ViewNode[Msg, R],
  trailing? : @Ui.ViewNode[Msg, R],
  sidebar_open~ : Bool = true,
  sidebar_width~ : Double = 240.0,
  trailing_open~ : Bool = false,
  trailing_width~ : Double = 280.0,
  title~ : String = "",
  testid~ : String = "",
  class~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let design = match h.read_shared(@UiKitAuthoring.kit_env_slot) {
    Some(r) =>
      match r.env() {
        Some(env) => env.design()
        None => @skin.default_design()
      }
    None => @skin.default_design()
  }
  let panes : Array[@Ui.ViewNode[Msg, R]] = []
  match sidebar {
    Some(sb_node) if sidebar_open => {
      let cls = @skin.part_class(design, "nav.sidebar")
      panes.push(
        @Ui.ViewBuilder::make("ui:vstack")
        .attr("data-slot", "sidebar")
        .attr("role", "complementary")
        .class_name(cls)
        .prop_str("class", cls)
        .prop_num("width", sidebar_width)
        .children([sb_node]),
      )
    }
    _ => ()
  }
  let main_cls = @skin.part_class(design, "nav.content", extra="flex-1 min-w-0")
  panes.push(
    @Ui.ViewBuilder::make("ui:vstack")
    .attr("data-slot", "nav-split-content")
    .class_name(main_cls)
    .prop_str("class", main_cls)
    .children([content]),
  )
  match trailing {
    Some(tr_node) if trailing_open => {
      let cls = @skin.part_class(design, "nav.trailing")
      panes.push(
        @Ui.ViewBuilder::make("ui:vstack")
        .attr("data-slot", "trailing")
        .attr("role", "complementary")
        .class_name(cls)
        .prop_str("class", cls)
        .prop_num("width", trailing_width)
        .children([tr_node]),
      )
    }
    _ => ()
  }
  let root_cls = "w-full h-full flex-row \{class}"
  let mut b : @Ui.ViewBuilder[Msg, R] = @Ui.ViewBuilder::make("ui:hstack")
    .attr("data-slot", "nav-split-root")
    .attr("role", "navigation")
    .class_name(root_cls)
    .prop_str("class", root_cls)
    .prop_str("title", title)
  if !testid.is_empty() {
    b = b
      .attr("id", testid)
      .attr("data-testid", testid)
      .prop_str("testid", testid)
  }
  match key {
    Some(k) => b = b.key(k)
    None => ()
  }
  b.children(panes)
}

///|
/// Generic `TreeView` wrapper over `@UiKitAuthoring.tree_view`, flattening
/// `@UiKitBehaviors.TreeItem[T]` hierarchies with filter-keep-ancestors.
pub fn[PProps, T, Msg, R] tree_view_items(
  h : @Ui.ViewCtx[PProps],
  roots : () -> Array[@behaviors.TreeItem[T]],
  selected_id : @Reactive.Signal[String?],
  expanded_ids? : @Reactive.Signal[Array[String]],
  query~ : () -> String = fn() { "" },
  on_select? : (@behaviors.TreeFlatRow[T]) -> Unit,
  id~ : String = "",
  testid~ : String = "",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let exp_map : Map[String, Bool] = Map([])
  match expanded_ids {
    Some(sig) =>
      for eid in sig.get() {
        exp_map.set(eid, true)
      }
    None => ()
  }
  let q = query().trim().to_owned().to_lower()
  let pred : ((@behaviors.TreeItem[T]) -> Bool)? = if q.is_empty() {
    None
  } else {
    Some(fn(it) { it.label.to_lower().contains(q) })
  }
  let flat_rows = @behaviors.TreeFlat::flatten(
      roots(),
      exp_map,
      filter_pred=pred,
    ).rows
  let rows : Array[@behaviors.TreeViewRow] = []
  for row in flat_rows {
    rows.push({
      id: row.id,
      label: row.label,
      depth: row.depth,
      has_children: row.expandable,
      expanded: row.expanded,
      disabled: row.disabled,
    })
  }
  let toggle_expand = fn(nid : String) {
    match expanded_ids {
      Some(sig) => {
        let next = sig.peek().copy()
        if next.contains(nid) {
          next.retain(fn(x) { x != nid })
        } else {
          next.push(nid)
        }
        ignore(sig.set(next))
      }
      None => ()
    }
  }
  let eff = if !testid.is_empty() { testid } else { id }
  @UiKitAuthoring.tree_view(
    h,
    rows~,
    selected_sig=selected_id,
    row_testid_prefix=if eff.is_empty() { "" } else { "\{eff}-node-" },
    on_toggle=toggle_expand,
    on_select=fn(rid) {
      for r in flat_rows {
        if r.id == rid {
          if r.expandable {
            toggle_expand(rid)
          }
          match on_select {
            Some(cb) => cb(r)
            None => ()
          }
          break
        }
      }
    },
    id~,
    testid~,
    key?,
  )
}

///|
pub using @behaviors {
  type Tone,
  type ToggleItem,
  type DataTableRow,
  type TreeViewRow,
  tone_part_key,
}

///|
/// The prefix-free single facade (§3.5 rule 2, P4b): `Button`, `Switch`
/// and `Dialog` are the typed authoring pilots; the P6a/Phase B batches
/// migrate stateful composites from `UiKitReactive` to typed authoring
/// entries; `with_kit_ctx` bridges pure-Msg views onto the bound `KitEnv`.
pub using @UiKitAuthoring {
  with_kit_ctx,
  button,
  switch,
  dialog,
  segmented_control,
  stepper_control,
  number_input,
  secure_field,
  otp_input,
  calendar_grid,
  date_picker,
  time_field,
  color_picker,
  emoji_picker,
  alert_dialog,
  terminal_view,
  carousel,
  collapsing_header,
  hover_card,
  menu_bar,
  object_inspector,
  collapsible,
  number_roller,
  card,
  aspect_ratio_box,
  popover,
  tooltip,
  checkbox,
  radio_group,
  text_area,
  toggle_group,
  pagination,
  combobox,
  command_palette,
  data_table,
  tree_view,
}
