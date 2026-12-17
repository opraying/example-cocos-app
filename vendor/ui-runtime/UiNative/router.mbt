/// - **Overlay**: builder-values — `NativeRouter`, `RouteStack`, `Stack`, `StackTransition`, and `StackSwipe` connecting `@Ui.TypedRoutes` with `DeviceHub` deep links and LIFO `BackHandler`.

///|
/// Extract the route path from `url` if it matches one of `prefixes` (`@effect/ui-native/NativeRouter.pathOf`).
/// Enforces delimiter boundary rules so `"https://example.com"` does not match `"https://example.community"`.
pub fn path_of(prefixes : ArrayView[String], url : String) -> String? {
  for prefix in prefixes {
    if !url.has_prefix(prefix) {
      continue
    }
    let rest = url[prefix.length():].to_owned()
    if !rest.is_empty() && !prefix.has_suffix("/") {
      let first = rest[0]
      if first != '/' && first != '?' && first != '#' {
        continue
      }
    }
    if rest.has_prefix("/") {
      return Some(rest)
    } else {
      return Some("/" + rest)
    }
  }
  Option::None
}

///|
/// A single mounted screen entry in a `NativeRouter` history stack.
#derive(Eq, Debug)
pub(all) struct RouteEntry[Route] {
  id : Int32
  route : Route
  url : String
}

///|
/// In-memory navigation stack backing `NativeRouter` and `stack_transition`.
pub struct RouteStack[Route] {
  priv entries : Array[RouteEntry[Route]]
  priv next_id : Int32
}

///|
/// Create a `RouteStack` seeded with a single initial `(route, url)` entry.
pub fn[Route] RouteStack::singleton(
  route : Route,
  url : String,
) -> RouteStack[Route] {
  { entries: [{ id: 1, route, url, }], next_id: 2, }
}

///|
/// Return all stack entries from bottom to top.
pub fn[Route] RouteStack::entries(
  self : RouteStack[Route],
) -> Array[RouteEntry[Route]] {
  self.entries.copy()
}

///|
/// Return the number of screens currently on the stack.
pub fn[Route] RouteStack::length(self : RouteStack[Route]) -> Int32 {
  self.entries.length()
}

///|
/// Return the top-most active entry, if any.
pub fn[Route] RouteStack::current(
  self : RouteStack[Route],
) -> RouteEntry[Route]? {
  if self.entries.is_empty() {
    Option::None
  } else {
    Some(self.entries[self.entries.length() - 1])
  }
}

///|
/// Whether popping back would return to a previous screen (`length() > 1`).
pub fn[Route] RouteStack::can_go_back(self : RouteStack[Route]) -> Bool {
  self.entries.length() > 1
}

///|
/// Return a new `RouteStack` with `(route, url)` pushed onto the top.
pub fn[Route] RouteStack::push(
  self : RouteStack[Route],
  route : Route,
  url : String,
) -> RouteStack[Route] {
  let next = self.entries.copy()
  next.push({ id: self.next_id, route, url, })
  { entries: next, next_id: self.next_id + 1, }
}

///|
/// Return a new `RouteStack` with the top entry replaced by `(route, url)`.
pub fn[Route] RouteStack::replace(
  self : RouteStack[Route],
  route : Route,
  url : String,
) -> RouteStack[Route] {
  let next = self.entries.copy()
  let entry : RouteEntry[Route] = { id: self.next_id, route, url, }
  if next.is_empty() {
    next.push(entry)
  } else {
    next[next.length() - 1] = entry
  }
  { entries: next, next_id: self.next_id + 1, }
}

///|
/// Return `(popped_entry, next_stack)` if `can_go_back() == true`, otherwise `None`.
pub fn[Route] RouteStack::pop(
  self : RouteStack[Route],
) -> (RouteEntry[Route], RouteStack[Route])? {
  if self.entries.length() <= 1 {
    return Option::None
  }
  let next = self.entries.copy()
  match next.pop() {
    Some(popped) => Some((popped, { entries: next, next_id: self.next_id, }))
    Option::None => Option::None
  }
}

///|
/// Native router connecting `@Ui.TypedRoutes[Route]`, in-memory `RouteStack`,
/// `DeviceHub` deep links (`linking_sub`), and LIFO `BackHandler` (`back_handler_sub`).
pub struct NativeRouter[Route] {
  priv routes : @Ui.TypedRoutes[Route]
  priv prefixes : Array[String]
  priv default_route : Route
}

///|
/// Construct a `NativeRouter[Route]` from `routes`, `default_route`, and optional deep-link `prefixes`.
pub fn[Route] NativeRouter::new(
  routes : @Ui.TypedRoutes[Route],
  default_route~ : Route,
  prefixes~ : ArrayView[String] = [],
) -> NativeRouter[Route] {
  let pf : Array[String] = Array(capacity=prefixes.length())
  for p in prefixes {
    pf.push(p)
  }
  { routes, prefixes: pf, default_route, }
}

///|
/// Create the initial `RouteStack`, resolving `initial_url` (or deep link) if valid and falling back to `default_route`.
pub fn[Route] NativeRouter::initial_stack(
  self : NativeRouter[Route],
  initial_url~ : String = "",
) -> RouteStack[Route] {
  if !initial_url.is_empty() {
    match self.resolve_url(initial_url) {
      Some((r, url)) => return RouteStack::singleton(r, url)
      Option::None => ()
    }
  }
  RouteStack::singleton(
    self.default_route,
    self.routes.print(self.default_route),
  )
}

///|
/// Parse either a raw route path or a prefixed deep link URL into `(Route, canonical_path)`.
pub fn[Route] NativeRouter::resolve_url(
  self : NativeRouter[Route],
  url : String,
) -> (Route, String)? {
  let path = match path_of(self.prefixes, url) {
    Some(p) => p
    Option::None => url
  }
  match self.routes.parse(path) {
    Some(r) => Some((r, self.routes.print(r)))
    Option::None => Option::None
  }
}

///|
/// Push a typed `route` onto `stack`.
pub fn[Route] NativeRouter::push_route(
  self : NativeRouter[Route],
  stack : RouteStack[Route],
  route : Route,
) -> RouteStack[Route] {
  stack.push(route, self.routes.print(route))
}

///|
/// Replace the top of `stack` with a typed `route`.
pub fn[Route] NativeRouter::replace_route(
  self : NativeRouter[Route],
  stack : RouteStack[Route],
  route : Route,
) -> RouteStack[Route] {
  stack.replace(route, self.routes.print(route))
}

///|
/// Route an incoming deep link or href onto `stack`, returning `Some(next_stack)` if recognized.
pub fn[Route] NativeRouter::push_url(
  self : NativeRouter[Route],
  stack : RouteStack[Route],
  url : String,
) -> RouteStack[Route]? {
  match self.resolve_url(url) {
    Some((r, canonical)) => Some(stack.push(r, canonical))
    Option::None => Option::None
  }
}

///|
/// Pop the top entry of `stack` if `can_go_back() == true`, returning `Some(next_stack)`.
pub fn[Route] NativeRouter::go_back(
  self : NativeRouter[Route],
  stack : RouteStack[Route],
) -> RouteStack[Route]? {
  ignore(self)
  match stack.pop() {
    Some((_, next)) => Some(next)
    Option::None => Option::None
  }
}

///|
/// Subscribe to incoming `DeviceHub` deep links that match this router's `prefixes` & `TypedRoutes`.
pub fn[Route, Msg, R] NativeRouter::deep_link_sub(
  self : NativeRouter[Route],
  hub : DeviceHub,
  to_msg : (Route) -> Msg,
  key~ : String = "native_router:deep_link",
) -> @Ui.SubItem[Msg, R] {
  @Ui.SubItem::make_sync(key, fn(emit) {
    hub.on_deep_link(fn(url) {
      match path_of(self.prefixes, url) {
        Some(path) =>
          match self.routes.parse(path) {
            Some(r) => emit(to_msg(r))
            Option::None => ()
          }
        Option::None => ()
      }
    })
  })
}

///|
/// Subscribe to `DeviceHub` Back presses at bottom priority so screen-level `back_handler_sub`s
/// run first, then the router pops `stack` while `can_go_back()` is true, and leaves Back unhandled
/// (closing the app) once on the root screen.
pub fn[Route, Msg, R] NativeRouter::back_sub(
  self : NativeRouter[Route],
  hub : DeviceHub,
  can_go_back~ : Bool,
  on_pop~ : Msg,
  key~ : String = "native_router:back",
) -> @Ui.SubItem[Msg, R] {
  ignore(self)
  let eff_key = if can_go_back { key + ":active" } else { key + ":root" }
  back_handler_sub(
    hub,
    fn() { if can_go_back { Some(on_pop) } else { Option::None } },
    key=eff_key,
    bottom=true,
  )
}

///|
/// Transition style for `stack` / `stack_transition` (`@effect/ui-native/kit/StackTransition`).
#derive(Eq, Debug)
pub(all) enum StackTransition {
  None
  Slide(duration_ms~ : Double, under_parallax~ : Double)
  Fade(duration_ms~ : Double)
}

///|
pub impl Show for StackTransition with fn output(self, logger) {
  match self {
    None => logger.write_string("None")
    Slide(duration_ms~, under_parallax~) =>
      logger.write_string(
        "Slide(duration_ms=\{duration_ms}, under_parallax=\{under_parallax})",
      )
    Fade(duration_ms~) =>
      logger.write_string("Fade(duration_ms=\{duration_ms})")
  }
}

///|
/// Default horizontal slide stack transition (`280ms`, `-0.3` parallax on underlying screen).
pub fn stack_transition_slide(
  duration_ms~ : Double = 280.0,
  under_parallax~ : Double = -0.3,
) -> StackTransition {
  Slide(duration_ms~, under_parallax~)
}

///|
/// Default cross-fade stack transition (`220ms`).
pub fn stack_transition_fade(duration_ms~ : Double = 220.0) -> StackTransition {
  Fade(duration_ms~)
}

///|
/// Edge swipe-back gesture configuration for `stack_swipe` (`@effect/ui-native/kit/StackSwipe`).
#derive(Eq, Debug)
pub(all) struct StackSwipeConfig {
  edge_width : Double
  commit_ratio : Double
  velocity_weight_ms : Double
}

///|
/// Construct a `StackSwipeConfig` (`edge_width=50.0`, `commit_ratio=0.5`, `velocity_weight_ms=200.0`).
pub fn StackSwipeConfig::make(
  edge_width~ : Double = 50.0,
  commit_ratio~ : Double = 0.5,
  velocity_weight_ms~ : Double = 200.0,
) -> StackSwipeConfig {
  { edge_width, commit_ratio, velocity_weight_ms, }
}

///|
/// Evaluate whether a completed edge swipe `gesture` over a stack of `stack_width` commits a back pop.
pub fn StackSwipeConfig::should_commit(
  self : StackSwipeConfig,
  gesture : PanGesture,
  stack_width : Double,
) -> Bool {
  if gesture.x0 > self.edge_width || gesture.dx <= 0.0 || stack_width <= 0.0 {
    return false
  }
  gesture.dx + gesture.vx * self.velocity_weight_ms >=
  stack_width * self.commit_ratio
}

///|
/// Attach an edge swipe-back `Pan` gesture to the top screen of a stack (`@effect/ui-native/kit/StackSwipe`).
/// Calls `on_drag(dx)` during horizontal right drags starting within `config.edge_width` of the left edge,
/// and emits `on_pop` when released past the commit threshold or `on_cancel` when springing back.
pub fn[Msg, R] stack_swipe(
  node : @Ui.ViewNode[Msg, R],
  stack_width~ : Double,
  enabled~ : Bool = true,
  config~ : StackSwipeConfig = StackSwipeConfig::make(),
  on_drag? : (Double) -> Msg,
  on_pop~ : Msg,
  on_cancel? : Msg,
) -> @Ui.ViewNode[Msg, R] {
  if !enabled {
    return node
  }
  pan(
    node,
    threshold=8.0,
    axis=Horizontal,
    capture=true,
    on_start=fn(g) {
      if g.x0 <= config.edge_width && g.dx > 0.0 {
        match on_drag {
          Some(f) => Some(f(g.dx.max(0.0)))
          Option::None => Option::None
        }
      } else {
        Option::None
      }
    },
    on_move?=on_drag.map(fn(f) { fn(g : PanGesture) { f(g.dx.max(0.0)) } }),
    on_end_opt=fn(g) {
      if config.should_commit(g, stack_width) {
        Some(on_pop)
      } else {
        on_cancel
      }
    },
    on_cancel?=on_cancel.map(fn(m) { fn(_g : PanGesture) { m } }),
  )
}

///|
/// Render a screen stack (`@effect/ui-native/kit/Stack`) over keyed `(key, view)` screens,
/// optionally animating push/pop transitions (`transition`, `progress` in `[0.0, 1.0]`, `drag_x`)
/// and attaching left-edge `swipe_back` when `on_back` is provided.
pub fn[Msg, R] stack(
  screens : ArrayView[(String, @Ui.ViewNode[Msg, R])],
  transition~ : StackTransition = None,
  progress~ : Double = 1.0,
  stack_width~ : Double = 390.0,
  drag_x~ : Double = 0.0,
  swipe_back? : StackSwipeConfig,
  on_drag? : (Double) -> Msg,
  on_back? : Msg,
  on_swipe_cancel? : Msg,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let len = screens.length()
  if len == 0 {
    return zstack(align=Stretch, grow=true, key?, testid?, [])
  }
  let p = if progress < 0.0 {
    0.0
  } else if progress > 1.0 {
    1.0
  } else {
    progress
  }
  let drag = drag_x.max(0.0)
  let children : Array[@Ui.ViewNode[Msg, R]] = []
  let show_under = len >= 2 && (p < 1.0 || drag > 0.0)
  if show_under {
    let under_screen = screens[len - 2]
    let base_under = vstack(grow=true, key=under_screen.0, [under_screen.1])
    let styled_under = match transition {
      Slide(under_parallax~, ..) => {
        let ratio = if drag > 0.0 && stack_width > 0.0 {
          (1.0 - drag / stack_width).max(0.0)
        } else {
          p
        }
        with_transform(
          base_under,
          translate_x=stack_width * under_parallax * ratio,
        )
      }
      Fade(..) => with_opacity(base_under, 1.0 - p * 0.5)
      None => base_under
    }
    children.push(styled_under)
  }
  let top = screens[len - 1]
  let mut top_node = vstack(grow=true, key=top.0, [top.1])
  top_node = match transition {
    Slide(..) => {
      let tx = if drag > 0.0 { drag } else { (1.0 - p) * stack_width }
      if tx != 0.0 {
        with_transform(top_node, translate_x=tx)
      } else {
        top_node
      }
    }
    Fade(..) => if p < 1.0 { with_opacity(top_node, p) } else { top_node }
    None => top_node
  }
  match (swipe_back, on_back) {
    (Some(cfg), Some(pop_msg)) if len >= 2 =>
      top_node = stack_swipe(
        top_node,
        stack_width~,
        enabled=true,
        config=cfg,
        on_drag?,
        on_pop=pop_msg,
        on_cancel?=on_swipe_cancel,
      )
    _ => ()
  }
  children.push(top_node)
  zstack(align=Stretch, grow=true, key?, testid?, children)
}
