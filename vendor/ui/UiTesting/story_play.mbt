/// - **Overlay**: raii-async — Zero-FFI `StoryCursor`, `TestHost`, `TestRoot`, and semantic `Locator`s (`native + js`).

///|
/// Semantic element locator matching rendered nodes inside `TestRoot`.
#derive(Eq, Debug)
pub(all) enum Locator {
  ByTestId(String)
  ByText(String, exact~ : Bool)
  ByAttr(String, value~ : String?)
  ByRole(String, name~ : String?)
  ByClassName(String)
  And(Locator, Locator)
  Not(Locator)
  Inside(Locator, Locator)
}

///|
/// Match elements by `data-testid="..."`.
pub fn Locator::test_id(id : String) -> Locator {
  ByTestId(id)
}

///|
/// Match elements by visible text content (`exact~ = false` matches substrings).
pub fn Locator::text(text : String, exact~ : Bool = false) -> Locator {
  ByText(text, exact~)
}

///|
/// Match elements by attribute name and optional exact value.
pub fn Locator::attr(name : String, value? : String) -> Locator {
  ByAttr(name, value~)
}

///|
/// Match elements by ARIA `role` and optional accessible name (`aria-label` or text).
pub fn Locator::role(role : String, name? : String) -> Locator {
  ByRole(role, name~)
}

///|
/// Match elements containing CSS class token `name` in their `class` attribute.
pub fn Locator::class_name(name : String) -> Locator {
  ByClassName(name)
}

///|
/// Match elements satisfying both `self` and `other` locators (`loc.and_(other)` or `Locator::and_(a, b)`).
pub fn Locator::and_(self : Locator, other : Locator) -> Locator {
  And(self, other)
}

///|
/// Match elements NOT satisfying `self` (`loc.not_()` or `Locator::not_(loc)`).
pub fn Locator::not_(self : Locator) -> Locator {
  Not(self)
}

///|
/// Narrow `inner` to descendants inside an element matching `container` (`Locator::inside(container, inner)`).
pub fn Locator::inside(container : Locator, inner : Locator) -> Locator {
  Inside(container, inner)
}

///|
fn rendered_text(node : @Ui.RenderedNode) -> String {
  let buf = StringBuilder()
  fn go(n : @Ui.RenderedNode) {
    match n {
      REmpty => ()
      RText(s) => buf.write_string(s)
      RDynText(compute) => buf.write_string(compute())
      RFragment(xs) =>
        for c in xs {
          go(c)
        }
      RElement(children~, ..) =>
        for c in children {
          go(c)
        }
    }
  }
  go(node)
  buf.to_string()
}

///|
fn attr_of(
  attrs : Array[(String, String)],
  dyn_attrs : Array[(String, () -> String)],
  name : String,
) -> String? {
  for pair in dyn_attrs {
    if pair.0 == name {
      return Some((pair.1)())
    }
  }
  for pair in attrs {
    if pair.0 == name {
      return Some(pair.1)
    }
  }
  None
}

///|
fn matches_locator(node : @Ui.RenderedNode, loc : Locator) -> Bool {
  match node {
    RElement(attrs~, dyn_attrs~, ..) =>
      match loc {
        ByTestId(id) => attr_of(attrs, dyn_attrs, "data-testid") == Some(id)
        ByText(target, exact~) => {
          let t = rendered_text(node)
          if exact {
            t == target
          } else {
            t.contains(target)
          }
        }
        ByAttr(name, value~) =>
          match value {
            Some(v) => attr_of(attrs, dyn_attrs, name) == Some(v)
            None => attr_of(attrs, dyn_attrs, name) is Some(_)
          }
        ByRole(role, name~) =>
          if attr_of(attrs, dyn_attrs, "role") != Some(role) {
            false
          } else {
            match name {
              Some(expected) =>
                attr_of(attrs, dyn_attrs, "aria-label") == Some(expected) ||
                rendered_text(node) == expected
              None => true
            }
          }
        ByClassName(cls) =>
          match attr_of(attrs, dyn_attrs, "class") {
            Some(c) => {
              let mut found = false
              for tok in c.split(" ") {
                if tok == cls[:] {
                  found = true
                  break
                }
              }
              found
            }
            None => false
          }
        And(a, b) => matches_locator(node, a) && matches_locator(node, b)
        Not(inner) => !matches_locator(node, inner)
        Inside(_, _) => false
      }
    _ => false
  }
}

///|
fn collect_matching_elements(
  node : @Ui.RenderedNode,
  loc : Locator,
  out : Array[@Ui.RenderedNode],
) -> Unit {
  match loc {
    Inside(container, inner) => {
      let containers : Array[@Ui.RenderedNode] = []
      collect_matching_elements(node, container, containers)
      for c in containers {
        match c {
          RElement(children~, ..) =>
            for child in children {
              collect_matching_elements(child, inner, out)
            }
          _ => ()
        }
      }
    }
    _ =>
      match node {
        REmpty | RText(_) | RDynText(_) => ()
        RFragment(xs) =>
          for c in xs {
            collect_matching_elements(c, loc, out)
          }
        RElement(children~, ..) => {
          let before_len = out.length()
          for c in children {
            collect_matching_elements(c, loc, out)
          }
          if matches_locator(node, loc) {
            match loc {
              ByText(_, ..) => if out.length() == before_len { out.push(node) }
              _ => out.push(node)
            }
          }
        }
      }
  }
}

///|
/// Find the deepest matching element for `loc` so `ByText` hits the clickable leaf (e.g. `<button>`).
fn find_matching_element(
  node : @Ui.RenderedNode,
  loc : Locator,
) -> @Ui.RenderedNode? {
  let matches : Array[@Ui.RenderedNode] = []
  collect_matching_elements(node, loc, matches)
  if matches.is_empty() {
    None
  } else {
    Some(matches[0])
  }
}

///|
/// Pure synchronous cursor driving component `init` / `update` transitions and pending commands in `Story`.
pub struct StoryCursor[Props, Model, Msg, R] {
  priv comp : @Ui.UiComp[Props, Model, Msg, R]
  priv props : Props
  priv mut model_val : Model
  priv queries_map : Map[String, @Ui.Dyn]
  priv pending_cmds : Array[@Ui.IssuedCmd[Msg, R]]
  priv invalidated : Array[@Ui.QueryTarget]
}

///|
/// Open a synchronous `StoryCursor` for `comp` with initial `props`.
pub fn[Props, Model, Msg, R] story_open(
  comp : @Ui.UiComp[Props, Model, Msg, R],
  props : Props,
) -> StoryCursor[Props, Model, Msg, R] {
  let (m, cmds) = comp.run_init(props)
  {
    comp,
    props,
    model_val: m,
    queries_map: Map([]),
    pending_cmds: cmds,
    invalidated: [],
  }
}

///|
/// Read the current `Model` in this `StoryCursor`.
pub fn[Props, Model, Msg, R] StoryCursor::model(
  self : StoryCursor[Props, Model, Msg, R],
) -> Model {
  self.model_val
}

///|
/// Seed a `QuerySlot` with a deterministic `AsyncResult` for subsequent `update` / `view` checks.
pub fn[Props, Model, Msg, R, Args, A, E] StoryCursor::set_query(
  self : StoryCursor[Props, Model, Msg, R],
  slot : @Ui.QuerySlot[Props, Model, A, E],
  key : @Ui.QueryKey[Args, A, E],
  result : @Ui.AsyncResult[A, E],
) -> Unit {
  self.queries_map[slot.name()] = key.pack_result(result)
}

///|
/// Dispatch `msg` synchronously into `update`, queuing any issued commands for inspection/resolution.
pub fn[Props, Model, Msg, R] StoryCursor::send(
  self : StoryCursor[Props, Model, Msg, R],
  msg : Msg,
) -> Unit {
  let (next, cmds) = self.comp.run_update(
    self.props,
    self.model_val,
    msg,
    self.queries_map,
  )
  self.model_val = next
  for c in cmds {
    self.pending_cmds.push(c)
  }
}

///|
/// Resolve the first pending command matching `svc` with success `value`, recording invalidations.
pub fn[Props, Model, Msg, R, Args, A, E, SR] StoryCursor::resolve_service(
  self : StoryCursor[Props, Model, Msg, R],
  svc : @Ui.CmdService[Args, A, E, SR],
  value : A,
) -> Unit {
  let target_id = svc.id()
  for i, cmd in self.pending_cmds {
    match cmd.payload() {
      ServiceCall(service_id~, on_success~, invalidates~, ..) if service_id ==
        target_id => {
        ignore(self.pending_cmds.remove(i))
        for inv in invalidates {
          self.invalidated.push(inv)
        }
        match on_success(svc.pack_ok(value)) {
          Some(msg) => self.send(msg)
          None => ()
        }
        return
      }
      _ => ()
    }
  }
  abort("StoryCursor::resolve_service: no pending call for " + svc.key())
}

///|
/// Reject the first pending command matching `svc` with failure `err`.
pub fn[Props, Model, Msg, R, Args, A, E, SR] StoryCursor::fail_service(
  self : StoryCursor[Props, Model, Msg, R],
  svc : @Ui.CmdService[Args, A, E, SR],
  err : E,
) -> Unit {
  let target_id = svc.id()
  for i, cmd in self.pending_cmds {
    match cmd.payload() {
      ServiceCall(service_id~, on_failure~, ..) if service_id == target_id => {
        ignore(self.pending_cmds.remove(i))
        match on_failure(svc.pack_err(err)) {
          Some(msg) => self.send(msg)
          None => ()
        }
        return
      }
      _ => ()
    }
  }
  abort("StoryCursor::fail_service: no pending call for " + svc.key())
}

///|
/// Resolve the first pending inline synchronous command.
pub fn[Props, Model, Msg, R] StoryCursor::resolve_cmd(
  self : StoryCursor[Props, Model, Msg, R],
) -> Unit {
  for i, cmd in self.pending_cmds {
    match cmd.payload() {
      InlineSync(run~, ..) => {
        ignore(self.pending_cmds.remove(i))
        self.send(run())
        return
      }
      _ => ()
    }
  }
  abort("StoryCursor::resolve_cmd: no pending inline sync command")
}

///|
/// Return whether `target` was invalidated by a resolved `CmdService`.
pub fn[Props, Model, Msg, R] StoryCursor::was_invalidated(
  self : StoryCursor[Props, Model, Msg, R],
  target : @Ui.QueryTarget,
) -> Bool {
  self.invalidated.contains(target)
}

///|
/// Return the names of all currently pending commands in this `StoryCursor`.
pub fn[Props, Model, Msg, R] StoryCursor::pending_cmd_names(
  self : StoryCursor[Props, Model, Msg, R],
) -> Array[String] {
  self.pending_cmds.map(cmd_payload_name)
}

///|
/// Assert a state invariant predicate over the cursor's current `Model`.
pub fn[Props, Model, Msg, R] StoryCursor::check(
  self : StoryCursor[Props, Model, Msg, R],
  invariant : (Model) -> Bool,
  message~ : String = "StoryCursor::check invariant failed",
) -> Unit {
  if !invariant(self.model_val) {
    abort(message)
  }
}

///|
/// Dispatch `msg` and assert a state-transition invariant `invariant(before, after)`.
pub fn[Props, Model, Msg, R] StoryCursor::send_checked(
  self : StoryCursor[Props, Model, Msg, R],
  msg : Msg,
  invariant : (Model, Model) -> Bool,
  message~ : String = "StoryCursor::send_checked transition invariant failed",
) -> Unit {
  let before = self.model_val
  self.send(msg)
  if !invariant(before, self.model_val) {
    abort(message)
  }
}

///|
/// Assert that no pending commands remain in this `StoryCursor`.
pub fn[Props, Model, Msg, R] StoryCursor::expect_none(
  self : StoryCursor[Props, Model, Msg, R],
) -> Unit {
  if !self.pending_cmds.is_empty() {
    abort(
      "StoryCursor::expect_none: " +
      self.pending_cmds.length().to_string() +
      " pending command(s) remain",
    )
  }
}

///|
/// Mounted in-memory `TestHost` root handle (`native + js`).
pub struct TestRoot[Model, Msg] {
  priv tree : @Ui.MountedTree[Model, Msg]
  priv dirty : Ref[Bool]
  priv mut latest : @Ui.RenderedNode
}

///|
fn[Model, Msg] TestRoot::ensure_fresh(self : TestRoot[Model, Msg]) -> Unit {
  if self.dirty.val {
    self.dirty.val = false
    self.latest = self.tree.render()
  }
}

///|
/// Mount a requirement-free `UiComp` onto a fresh in-memory `TestHost` (`native + js`).
pub fn[Props, Model, Msg] mount_test_root(
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  initial_url~ : String = "/",
  hydrated_state? : Json,
) -> TestRoot[Model, Msg] {
  let rt = @Ui.RuntimeContext::new(initial_url~, hydrated_state?)
  let dirty = Ref(false)
  rt.set_on_dirty(() => dirty.val = true)
  let tree = @Ui.MountedTree::mount(comp, props, rt)
  let latest = tree.render()
  { tree, dirty, latest, }
}

///|
/// Mount an isolated component scene with a pre-seeded `SharedSlot[S, InMsg]`.
/// Returns `(root, shared_signal, sent_messages)` so tests can update shared state and assert upward `send_shared` calls.
pub fn[Props, Model, Msg, S, InMsg] mount_scene(
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  slot : @Ui.SharedSlot[S, InMsg],
  initial : S,
  initial_url~ : String = "/",
  hydrated_state? : Json,
) -> (TestRoot[Model, Msg], @Ui.Signal[S], Array[InMsg]) {
  let rt = @Ui.RuntimeContext::new(initial_url~, hydrated_state?)
  let dirty = Ref(false)
  rt.set_on_dirty(() => dirty.val = true)
  let sent : Array[InMsg] = []
  let sig = rt.provide_shared(slot, initial, on_message=fn(m) { sent.push(m) })
  let tree = @Ui.MountedTree::mount(comp, props, rt)
  let latest = tree.render()
  dirty.val = false
  ({ tree, dirty, latest, }, sig, sent)
}

///|
/// Provide an additional `SharedSlot` on an already-mounted `TestRoot`, returning its live `Signal[S]` and captured upward messages.
pub fn[Model, Msg, S, InMsg] TestRoot::provide_shared(
  self : TestRoot[Model, Msg],
  slot : @Ui.SharedSlot[S, InMsg],
  initial : S,
) -> (@Ui.Signal[S], Array[InMsg]) {
  let sent : Array[InMsg] = []
  let sig = self.tree
    .runtime()
    .provide_shared(slot, initial, on_message=fn(m) { sent.push(m) })
  self.dirty.val = true
  (sig, sent)
}

///|
/// Drain all scheduled async commands and queries on `root`, then refresh its rendered tree.
pub async fn[Model, Msg] TestRoot::settle(
  self : TestRoot[Model, Msg],
  budget~ : Int32 = 256,
) -> Unit {
  self.tree.settle(budget~)
  self.latest = self.tree.render()
  // Allow newly rendered children's queries/init commands to settle too.
  self.tree.settle(budget~)
  self.latest = self.tree.render()
  self.dirty.val = false
}

///|
/// Read the concatenated visible text of the mounted tree.
pub fn[Model, Msg] TestRoot::text(self : TestRoot[Model, Msg]) -> String {
  self.ensure_fresh()
  rendered_text(self.latest)
}

///|
/// Read the serialized HTML5 snapshot of the mounted tree.
pub fn[Model, Msg] TestRoot::html(self : TestRoot[Model, Msg]) -> String {
  self.ensure_fresh()
  @UiHtml.render_node_to_html(self.latest)
}

///|
/// Read the current root `Model`.
pub fn[Model, Msg] TestRoot::model(self : TestRoot[Model, Msg]) -> Model {
  self.tree.model()
}

///|
/// Send a typed `Msg` directly to the mounted root and re-render.
pub fn[Model, Msg] TestRoot::send(
  self : TestRoot[Model, Msg],
  msg : Msg,
) -> Unit {
  self.tree.send(msg)
  self.latest = self.tree.render()
  self.dirty.val = false
}

///|
/// Dispatch a DOM event with a custom `DomEventPayload` onto the first element matching `loc`.
pub fn[Model, Msg] TestRoot::fire_payload(
  self : TestRoot[Model, Msg],
  loc : Locator,
  event : String,
  payload : @Ui.DomEventPayload,
) -> Unit {
  self.ensure_fresh()
  match find_matching_element(self.latest, loc) {
    Some(RElement(events~, ..)) => {
      for ev in events {
        if ev.0 == event {
          (ev.2)(payload)
        }
      }
      self.latest = self.tree.render()
      self.dirty.val = false
    }
    _ => abort("TestRoot::fire: no element matched locator")
  }
}

///|
/// Fire a DOM event (`"click"`, `"submit"`, `"blur"`, ...) on the first element matching `loc`.
pub fn[Model, Msg] TestRoot::fire(
  self : TestRoot[Model, Msg],
  loc : Locator,
  event : String,
) -> Unit {
  self.fire_payload(loc, event, @Ui.DomEventPayload::make())
}

///|
/// Fire a DOM event carrying a string input value (`"input"`, `"change"`) on `loc`.
pub fn[Model, Msg] TestRoot::fire_value(
  self : TestRoot[Model, Msg],
  loc : Locator,
  event : String,
  value : String,
) -> Unit {
  self.fire_payload(loc, event, @Ui.DomEventPayload::make(value~))
}

///|
/// Dispatch a `"keydown"` event with `key` (e.g. `"ArrowRight"`, `"Escape"`, `"Enter"`) on `loc`.
pub fn[Model, Msg] TestRoot::press_key(
  self : TestRoot[Model, Msg],
  loc : Locator,
  key : String,
) -> Unit {
  self.fire_payload(loc, "keydown", @Ui.DomEventPayload::make(key~))
}

///|
/// Click the first element whose visible text contains `label`.
pub fn[Model, Msg] TestRoot::click_text(
  self : TestRoot[Model, Msg],
  label : String,
) -> Unit {
  self.fire(Locator::text(label), "click")
}

///|
/// Count how many rendered elements match `loc`.
pub fn[Model, Msg] TestRoot::count(
  self : TestRoot[Model, Msg],
  loc : Locator,
) -> Int32 {
  self.ensure_fresh()
  let matches : Array[@Ui.RenderedNode] = []
  collect_matching_elements(self.latest, loc, matches)
  matches.length()
}

///|
/// Return whether at least one rendered element matches `loc`.
pub fn[Model, Msg] TestRoot::exists(
  self : TestRoot[Model, Msg],
  loc : Locator,
) -> Bool {
  self.count(loc) > 0
}

///|
/// Update the mounted root component's `Props` in place without remounting and refresh the rendered view.
pub fn[Props, Model, Msg] TestRoot::set_props(
  self : TestRoot[Model, Msg],
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
) -> Unit {
  self.tree.set_props(comp, props)
  self.latest = self.tree.render()
  self.dirty.val = false
}

///|
/// Return the number of recorded `MessageLog` entries.
pub fn[Model, Msg] TestRoot::log_count(self : TestRoot[Model, Msg]) -> Int32 {
  self.tree.runtime().log_count()
}

///|
/// Dispose the mounted test root and all active subscriptions.
pub fn[Model, Msg] TestRoot::dispose(self : TestRoot[Model, Msg]) -> Unit {
  self.tree.dispose()
}
