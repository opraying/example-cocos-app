///|
/// `ui-sdk.dev`-inspired Agent Bridge: programmatic `snapshot`, `query`, and `act`
/// over mounted UI primitives with explicit `ActionSource` auditing (`User` / `Agent` / `Programmatic`).

///|
#derive(Eq, Debug)
pub(all) enum ActionSource {
  User
  Agent
  Programmatic
}

///|
pub fn ActionSource::name(self : ActionSource) -> String {
  match self {
    User => "user"
    Agent => "agent"
    Programmatic => "programmatic"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct AgentNodeSnapshot {
  id : String
  component : String
  role : String
  label : String
  disabled : Bool
  state : Map[String, Json]
  actions : Array[String]
}

///|
pub fn AgentNodeSnapshot::to_json(self : AgentNodeSnapshot) -> Json {
  Json::object(
    Map([
      ("id", Json::string(self.id)),
      ("component", Json::string(self.component)),
      ("role", Json::string(self.role)),
      ("label", Json::string(self.label)),
      ("disabled", Json::boolean(self.disabled)),
      ("state", Json::object(self.state)),
      ("actions", Json::array(self.actions.map(Json::string))),
    ]),
  )
}

///|
#derive(Eq, Debug)
pub(all) enum AgentActionResult {
  Ok(Json)
  Denied(String)
  NotFound(String)
  InvalidAction(String)
}

///|
pub struct AgentTarget {
  snapshot : () -> AgentNodeSnapshot
  invoke : (String, Json, ActionSource) -> AgentActionResult
}

///|
pub fn AgentTarget::new(
  snapshot~ : () -> AgentNodeSnapshot,
  invoke~ : (String, Json, ActionSource) -> AgentActionResult,
) -> AgentTarget {
  { snapshot, invoke, }
}

///|
pub struct AgentRegistry {
  priv targets : Map[String, AgentTarget]
  priv order : Array[String]
}

///|
pub fn AgentRegistry::new() -> AgentRegistry {
  { targets: Map([]), order: [], }
}

///|
pub fn AgentRegistry::register(
  self : AgentRegistry,
  id : String,
  target : AgentTarget,
) -> Unit {
  if !self.targets.contains(id) {
    self.order.push(id)
  }
  self.targets[id] = target
}

///|
pub fn AgentRegistry::unregister(self : AgentRegistry, id : String) -> Unit {
  self.targets.remove(id)
  // Purge every `order` entry for `id` (not just the target): leaving it
  // behind would make a re-register push a duplicate, and snapshots
  // would then duplicate the node.
  self.order.retain(fn(x) { x != id })
}

///|
/// Remove `id` only when the currently registered target is physically
/// the very `AgentTarget` the caller registered (`physical_equal`).
/// A stale instance's cleanup therefore cannot delete a newer
/// instance's registration under the same id.
pub fn AgentRegistry::unregister_if(
  self : AgentRegistry,
  id : String,
  target : AgentTarget,
) -> Unit {
  match self.targets.get(id) {
    Some(current) if physical_equal(current, target) => self.unregister(id)
    _ => ()
  }
}

///|
pub fn AgentRegistry::snapshot(
  self : AgentRegistry,
) -> Array[AgentNodeSnapshot] {
  let out : Array[AgentNodeSnapshot] = []
  for id in self.order {
    match self.targets.get(id) {
      Some(t) => out.push((t.snapshot)())
      None => ()
    }
  }
  out
}

///|
pub fn AgentRegistry::snapshot_json(self : AgentRegistry) -> Json {
  Json::array(self.snapshot().map(fn(s) { s.to_json() }))
}

///|
pub fn AgentRegistry::query(
  self : AgentRegistry,
  component? : String,
  role? : String,
) -> Array[AgentNodeSnapshot] {
  self
  .snapshot()
  .filter(fn(s) {
    let comp_ok = match component {
      Some(c) => s.component == c
      None => true
    }
    let role_ok = match role {
      Some(r) => s.role == r
      None => true
    }
    comp_ok && role_ok
  })
}

///|
pub fn AgentRegistry::act(
  self : AgentRegistry,
  id : String,
  action : String,
  payload~ : Json = Json::null(),
  source~ : ActionSource = Agent,
) -> AgentActionResult {
  match self.targets.get(id) {
    Some(t) => (t.invoke)(action, payload, source)
    None => NotFound("unknown agent node: \{id}")
  }
}
