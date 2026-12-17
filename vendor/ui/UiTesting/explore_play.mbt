/// - **Overlay**: raii-async — Bounded `StoryCursor::explore` interleaving model checker and fluent `PlaySteps` runner over `TestRoot` (`native + js`).

///|
fn[Msg, R] cmd_payload_name(cmd : @Ui.IssuedCmd[Msg, R]) -> String {
  match cmd.payload() {
    InlineSync(name~, ..) => name
    InlineAsync(name~, ..) => name
    ServiceCall(name~, ..) => name
    HostEffect(kind~, ..) => "host:" + kind
    SharedSend(slot_name~, ..) => "shared:" + slot_name
  }
}

///|
/// Configured outcome branch explored by `StoryCursor::explore` when a matching `CmdService` is pending.
pub struct ExploreServiceOutcome {
  priv service_id : Int32
  priv label : String
  priv is_ok : Bool
  priv payload : @Ui.Dyn
}

///|
/// Build a success outcome branch for `svc` explored during `StoryCursor::explore`.
pub fn[Args, A, E, SR] ExploreServiceOutcome::ok(
  svc : @Ui.CmdService[Args, A, E, SR],
  value : A,
  label~ : String = "ok",
) -> ExploreServiceOutcome {
  {
    service_id: svc.id(),
    label: svc.key() + ":" + label,
    is_ok: true,
    payload: svc.pack_ok(value),
  }
}

///|
/// Build a failure outcome branch for `svc` explored during `StoryCursor::explore`.
pub fn[Args, A, E, SR] ExploreServiceOutcome::err(
  svc : @Ui.CmdService[Args, A, E, SR],
  err : E,
  label~ : String = "err",
) -> ExploreServiceOutcome {
  {
    service_id: svc.id(),
    label: svc.key() + ":" + label,
    is_ok: false,
    payload: svc.pack_err(err),
  }
}

///|
/// Shortest counterexample recorded when `StoryCursor::explore` discovers an invariant violation.
#derive(Eq, Debug)
pub(all) struct ExploreViolation {
  state_key : String
  trace : Array[String]
}

///|
/// Summary report returned by `StoryCursor::explore`.
#derive(Eq, Debug)
pub(all) struct ExploreReport {
  states_visited : Int32
  transitions : Int32
  max_depth_reached : Int32
  closed : Bool
  violation : ExploreViolation?
}

///|
/// Abort with the counterexample trace if `ExploreReport` found an invariant violation.
pub fn ExploreReport::assert_ok(self : ExploreReport) -> Unit {
  match self.violation {
    None => ()
    Some(v) =>
      abort(
        "StoryCursor::explore invariant violated at state '" +
        v.state_key +
        "' via trace: " +
        v.trace.join(" -> "),
      )
  }
}

///|
priv struct ExploreNode[Model, Msg, R] {
  model : Model
  pending : Array[@Ui.IssuedCmd[Msg, R]]
  depth : Int32
  trace : Array[String]
}

///|
fn[Model, Msg, R] explore_full_key(
  state_key : (Model) -> String,
  model : Model,
  pending : Array[@Ui.IssuedCmd[Msg, R]],
) -> String {
  let names = pending.map(cmd_payload_name)
  state_key(model) + "|pending=[" + names.join(",") + "]"
}

///|
/// Perform bounded BFS exploration of message dispatches and pending command drain interleavings
/// starting from the cursor's current state, verifying `invariant(model, pending_cmd_names)` at every state.
/// Does not mutate `self`.
pub fn[Props, Model, Msg, R] StoryCursor::explore(
  self : StoryCursor[Props, Model, Msg, R],
  messages~ : (Model) -> Array[(String, Msg)],
  state_key~ : (Model) -> String,
  invariant~ : (Model, ArrayView[String]) -> Bool,
  service_outcomes~ : ArrayView[ExploreServiceOutcome] = [],
  max_states~ : Int32 = 256,
  max_depth~ : Int32 = 12,
) -> ExploreReport {
  let visited : Map[String, Bool] = Map([])
  let queue : Array[ExploreNode[Model, Msg, R]] = [
    {
      model: self.model_val,
      pending: self.pending_cmds.copy(),
      depth: 0,
      trace: [],
    },
  ]
  let init_key = explore_full_key(state_key, self.model_val, self.pending_cmds)
  visited[init_key] = true
  let mut states_visited = 0
  let mut transitions = 0
  let mut max_depth_reached = 0
  let mut closed = true
  let mut head = 0
  while head < queue.length() {
    let cur = queue[head]
    head += 1
    states_visited += 1
    if cur.depth > max_depth_reached {
      max_depth_reached = cur.depth
    }
    let pending_names = cur.pending.map(cmd_payload_name)
    if !invariant(cur.model, pending_names[:]) {
      return {
        states_visited,
        transitions,
        max_depth_reached,
        closed: false,
        violation: Some({ state_key: state_key(cur.model), trace: cur.trace, }),
      }
    }
    if cur.depth >= max_depth {
      closed = false
      continue
    }
    let enqueue = fn(
      next_model : Model,
      next_pending : Array[@Ui.IssuedCmd[Msg, R]],
      step_label : String,
    ) {
      transitions += 1
      let fkey = explore_full_key(state_key, next_model, next_pending)
      if !visited.contains(fkey) {
        if visited.length() >= max_states {
          closed = false
        } else {
          visited[fkey] = true
          let next_trace = cur.trace.copy()
          next_trace.push(step_label)
          queue.push({
            model: next_model,
            pending: next_pending,
            depth: cur.depth + 1,
            trace: next_trace,
          })
        }
      }
    }
    // 1. Explore user/event message branches
    for pair in messages(cur.model) {
      let (next_m, new_cmds) = self.comp.run_update(
        self.props,
        cur.model,
        pair.1,
        self.queries_map,
      )
      let next_pending = cur.pending.copy()
      for c in new_cmds {
        next_pending.push(c)
      }
      enqueue(next_m, next_pending, "msg:" + pair.0)
    }
    // 2. Explore pending command completion interleavings (any pending index i)
    for i, cmd in cur.pending {
      match cmd.payload() {
        InlineSync(name~, run~, ..) => {
          let rem = cur.pending.copy()
          ignore(rem.remove(i))
          let (next_m, new_cmds) = self.comp.run_update(
            self.props,
            cur.model,
            run(),
            self.queries_map,
          )
          for c in new_cmds {
            rem.push(c)
          }
          enqueue(next_m, rem, "cmd:" + name)
        }
        ServiceCall(service_id~, on_success~, on_failure~, ..) =>
          for out in service_outcomes {
            if out.service_id == service_id {
              let rem = cur.pending.copy()
              ignore(rem.remove(i))
              let msg_opt = if out.is_ok {
                on_success(out.payload)
              } else {
                on_failure(out.payload)
              }
              match msg_opt {
                Some(msg) => {
                  let (next_m, new_cmds) = self.comp.run_update(
                    self.props,
                    cur.model,
                    msg,
                    self.queries_map,
                  )
                  for c in new_cmds {
                    rem.push(c)
                  }
                  enqueue(next_m, rem, "svc:" + out.label)
                }
                None => enqueue(cur.model, rem, "svc:" + out.label)
              }
            }
          }
        _ => ()
      }
    }
  }
  { states_visited, transitions, max_depth_reached, closed, violation: None, }
}

// ---------------------------------------------------------------------------
// PlaySteps fluent step runner over TestRoot
// ---------------------------------------------------------------------------

///|
/// Fluent settle-before-and-after test step runner over a live in-memory `TestRoot`.
pub struct PlaySteps[Model, Msg] {
  priv root_val : TestRoot[Model, Msg]
}

///|
/// Wrap an existing `TestRoot[Model, Msg]` into a fluent `PlaySteps` runner.
pub fn[Model, Msg] PlaySteps::from_root(
  root : TestRoot[Model, Msg],
) -> PlaySteps[Model, Msg] {
  { root_val: root, }
}

///|
/// Mount `comp` on a fresh in-memory `TestHost`, settle initial effects, and return a `PlaySteps` runner.
pub async fn[Props, Model, Msg] play_open(
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  initial_url~ : String = "/",
  hydrated_state? : Json,
) -> PlaySteps[Model, Msg] {
  let root = mount_test_root(comp, props, initial_url~, hydrated_state?)
  root.settle()
  { root_val: root, }
}

///|
/// Access the underlying `TestRoot[Model, Msg]`.
pub fn[Model, Msg] PlaySteps::root(
  self : PlaySteps[Model, Msg],
) -> TestRoot[Model, Msg] {
  self.root_val
}

///|
/// Read the current root `Model`.
pub fn[Model, Msg] PlaySteps::model(self : PlaySteps[Model, Msg]) -> Model {
  self.root_val.model()
}

///|
/// Drain all pending async commands and queries on the underlying `TestRoot`.
pub async fn[Model, Msg] PlaySteps::settle(
  self : PlaySteps[Model, Msg],
  budget~ : Int32 = 256,
) -> PlaySteps[Model, Msg] {
  self.root_val.settle(budget~)
  self
}

///|
/// Settle, click the element matching `loc`, and settle again.
pub async fn[Model, Msg] PlaySteps::click(
  self : PlaySteps[Model, Msg],
  loc : Locator,
) -> PlaySteps[Model, Msg] {
  self.root_val.settle()
  self.root_val.fire(loc, "click")
  self.root_val.settle()
  self
}

///|
/// Settle, click the element containing visible `label`, and settle again.
pub async fn[Model, Msg] PlaySteps::click_text(
  self : PlaySteps[Model, Msg],
  label : String,
) -> PlaySteps[Model, Msg] {
  self.click(Locator::text(label))
}

///|
/// Settle, fire an `"input"` event with `value` on `loc`, and settle again.
pub async fn[Model, Msg] PlaySteps::type_value(
  self : PlaySteps[Model, Msg],
  loc : Locator,
  value : String,
) -> PlaySteps[Model, Msg] {
  self.root_val.settle()
  self.root_val.fire_value(loc, "input", value)
  self.root_val.settle()
  self
}

///|
/// Settle, dispatch `"keydown"` with `key` on `loc`, and settle again.
pub async fn[Model, Msg] PlaySteps::press_key(
  self : PlaySteps[Model, Msg],
  loc : Locator,
  key : String,
) -> PlaySteps[Model, Msg] {
  self.root_val.settle()
  self.root_val.press_key(loc, key)
  self.root_val.settle()
  self
}

///|
/// Settle, fire `event` with optional `payload` on `loc`, and settle again.
pub async fn[Model, Msg] PlaySteps::fire(
  self : PlaySteps[Model, Msg],
  loc : Locator,
  event : String,
  payload? : @Ui.DomEventPayload,
) -> PlaySteps[Model, Msg] {
  self.root_val.settle()
  match payload {
    Some(p) => self.root_val.fire_payload(loc, event, p)
    None => self.root_val.fire(loc, event)
  }
  self.root_val.settle()
  self
}

///|
/// Settle, dispatch a typed `msg` directly to the root, and settle again.
pub async fn[Model, Msg] PlaySteps::send(
  self : PlaySteps[Model, Msg],
  msg : Msg,
) -> PlaySteps[Model, Msg] {
  self.root_val.settle()
  self.root_val.send(msg)
  self.root_val.settle()
  self
}

///|
/// Assert that the rendered visible text contains `expected`.
pub fn[Model, Msg] PlaySteps::expect_text(
  self : PlaySteps[Model, Msg],
  expected : String,
) -> PlaySteps[Model, Msg] {
  let actual = self.root_val.text()
  if !actual.contains(expected) {
    abort(
      "PlaySteps::expect_text: expected '" +
      expected +
      "' in rendered text '" +
      actual +
      "'",
    )
  }
  self
}

///|
/// Assert that `loc` matches at least one element (or exact `count` when provided).
pub fn[Model, Msg] PlaySteps::expect_match(
  self : PlaySteps[Model, Msg],
  loc : Locator,
  count? : Int32,
) -> PlaySteps[Model, Msg] {
  let found = self.root_val.count(loc)
  match count {
    Some(expected) =>
      if found != expected {
        abort(
          "PlaySteps::expect_match: expected " +
          expected.to_string() +
          " match(es), found " +
          found.to_string(),
        )
      }
    None =>
      if found <= 0 {
        abort("PlaySteps::expect_match: expected at least 1 match, found 0")
      }
  }
  self
}

///|
/// Assert that `loc` matches zero elements.
pub fn[Model, Msg] PlaySteps::expect_absent(
  self : PlaySteps[Model, Msg],
  loc : Locator,
) -> PlaySteps[Model, Msg] {
  self.expect_match(loc, count=0)
}

///|
/// Assert a predicate against the current root `Model`.
pub fn[Model, Msg] PlaySteps::expect_model(
  self : PlaySteps[Model, Msg],
  predicate : (Model) -> Bool,
  message~ : String = "PlaySteps::expect_model failed",
) -> PlaySteps[Model, Msg] {
  if !predicate(self.root_val.model()) {
    abort(message)
  }
  self
}

///|
/// Dispose the underlying `TestRoot`.
pub fn[Model, Msg] PlaySteps::dispose(self : PlaySteps[Model, Msg]) -> Unit {
  self.root_val.dispose()
}
