///|
/// `GuestUi` over the shared retained kernel. Ids are kernel node ids, so
/// DevTools / layout audit see the same tree a native app would produce.
pub struct HostGuestUi[Node] {
  session : @UiHost.UiHostSession[Node]
  priv outbox : Array[@ui_core_guest.GuestEvent]
  priv listening : Set[Int32]
  priv mut components : &@ui_core_guest.ComponentHost?
  priv slots : Map[Int32, String]
  priv child_to_component_parent : Map[Int32, Int32]
  priv mut unsubscribe : (() -> Unit)?
}

///|
/// Subscribes to the session-wide event stream once (no per-node closures); only
/// nodes the guest listens to reach the outbox.
pub fn[Node] HostGuestUi::new(
  session : @UiHost.UiHostSession[Node],
) -> HostGuestUi[Node] {
  let self = {
    session,
    outbox: [],
    listening: Set([]),
    components: None,
    slots: {},
    child_to_component_parent: {},
    unsubscribe: None,
  }
  // One subscriber among many (DevTools, recorders) on the session.
  self.unsubscribe = Some(
    session.add_global_event_sink(fn(id, ev) {
      if self.listening.contains(id) {
        self.outbox.push(@ui_core_guest.lower_event(id, ev))
      }
    }),
  )
  self
}

///|
/// Stop receiving kernel events. The session itself is owned by the caller.
pub fn[Node] HostGuestUi::detach_events(self : HostGuestUi[Node]) -> Unit {
  match self.unsubscribe {
    Some(f) => {
      f()
      self.unsubscribe = None
    }
    None => ()
  }
}

///|
/// Route component-name tags (every non-`ui:` tag) and component instances to `host`.
pub fn[Node] HostGuestUi::set_component_host(
  self : HostGuestUi[Node],
  host : &@ui_core_guest.ComponentHost,
) -> Unit {
  self.components = Some(host)
}

///|
fn[Node] HostGuestUi::component_of(
  self : HostGuestUi[Node],
  id : Int32,
) -> &@ui_core_guest.ComponentHost? {
  match self.components {
    Some(c) if c.is_component(id) => Some(c)
    _ => None
  }
}

///|
pub fn[Node] HostGuestUi::session(
  self : HostGuestUi[Node],
) -> @UiHost.UiHostSession[Node] {
  self.session
}

///|
fn[Node] HostGuestUi::missing(
  self : HostGuestUi[Node],
  id : Int32,
  op : String,
) -> @HostValue.HostError? {
  match self.session.get_node(id) {
    Some(n) if !n.disposed => None
    _ => Some(@HostValue.HostError::not_found("\{op}: node \{id}"))
  }
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn root(self) {
  self.session.root_node().id
}

///|
/// Element tags are the `ui:` vocabulary (`ui:vstack`, `ui:custom:<name>`);
/// every other tag is a component name — bare built-in (`Dialog`) or
/// namespaced third-party (`acme:Counter`) — and routes to the
/// `@ui_core_guest.ComponentHost`, which owns component naming and validation.
fn is_component_tag(tag : String) -> Bool {
  !tag.has_prefix("ui:")
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn create(
  self,
  tag,
) {
  if is_component_tag(tag) {
    return match self.components {
      Some(c) => c.create(tag)
      None =>
        Err(
          @HostValue.HostError::unsupported_op(
            "create \{tag}: no component host",
          ),
        )
    }
  }
  match @ui_core_guest.parse_kind(tag) {
    Some(kind) => Ok(self.session.create_node(kind))
    None => Err(@HostValue.HostError::bad_args("create: unknown kind \{tag}"))
  }
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn set_prop(
  self,
  id,
  key,
  value,
) {
  if self.missing(id, "set_prop") is Some(e) {
    return Err(e)
  }
  if key == "slot" {
    match value {
      Str(s) => {
        self.slots.set(id, s)
        match self.child_to_component_parent.get(id) {
          Some(parent_id) =>
            match self.component_of(parent_id) {
              Some(c) => {
                ignore(c.remove(parent_id, id))
                return c.insert(parent_id, id, Some(s), None)
              }
              None => ()
            }
          None => ()
        }
      }
      _ =>
        return Err(@HostValue.HostError::bad_args("prop slot: expected string"))
    }
    return Ok(())
  }
  if self.component_of(id) is Some(c) {
    return c.set_prop(id, key, value)
  }
  if key == "class" {
    match value {
      Str(s) => {
        self.session.set_class(id, s)
        return Ok(())
      }
      _ =>
        return Err(
          @HostValue.HostError::bad_args("prop class: expected string"),
        )
    }
  }
  match @ui_core_guest.to_prop_value(key, value) {
    Ok(v) => {
      self.session.set_raw_prop(id, key, v)
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn unset_prop(
  self,
  id,
  key,
) {
  if self.missing(id, "unset_prop") is Some(e) {
    return Err(e)
  }
  if key == "slot" {
    self.slots.remove(id)
    match self.child_to_component_parent.get(id) {
      Some(parent_id) =>
        match self.component_of(parent_id) {
          Some(c) => {
            ignore(c.remove(parent_id, id))
            return c.insert(parent_id, id, None, None)
          }
          None => ()
        }
      None => ()
    }
    return Ok(())
  }
  if self.component_of(id) is Some(c) {
    return c.unset_prop(id, key)
  }
  self.session.remove_prop(id, key)
  Ok(())
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn insert_before(
  self,
  parent,
  child,
  before,
) {
  if self.missing(parent, "insert_before") is Some(e) {
    return Err(e)
  }
  if self.missing(child, "insert_before") is Some(e) {
    return Err(e)
  }
  if self.component_of(parent) is Some(c) {
    match c.insert(parent, child, self.slots.get(child), before) {
      Ok(_) => {
        self.child_to_component_parent.set(child, parent)
        return Ok(())
      }
      err => return err
    }
  }
  self.child_to_component_parent.remove(child)
  match before {
    Some(b) => {
      if self.missing(b, "insert_before") is Some(e) {
        return Err(e)
      }
      self.session.insert_before(parent, child, before_id=b)
    }
    None => self.session.insert_before(parent, child)
  }
  Ok(())
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn detach(
  self,
  id,
) {
  if self.missing(id, "detach") is Some(e) {
    return Err(e)
  }
  match self.child_to_component_parent.get(id) {
    Some(parent_id) => {
      self.child_to_component_parent.remove(id)
      match self.component_of(parent_id) {
        Some(c) => return c.remove(parent_id, id)
        None => ()
      }
    }
    None => ()
  }
  self.session.detach_node(id)
  Ok(())
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn destroy(
  self,
  id,
) {
  if self.component_of(id) is Some(c) && self.session.get_node(id) is None {
    self.listening.remove(id)
    self.slots.remove(id)
    self.child_to_component_parent.remove(id)
    let stale : Array[Int32] = []
    for k, v in self.child_to_component_parent {
      if v == id {
        stale.push(k)
      }
    }
    for k in stale {
      self.child_to_component_parent.remove(k)
    }
    c.destroy(id)
    return Ok(())
  }
  if self.missing(id, "destroy") is Some(e) {
    return Err(e)
  }
  self.listening.remove(id)
  self.slots.remove(id)
  match self.child_to_component_parent.get(id) {
    Some(parent_id) => {
      self.child_to_component_parent.remove(id)
      match self.component_of(parent_id) {
        Some(c) => ignore(c.remove(parent_id, id))
        None => ()
      }
    }
    None => ()
  }
  if self.component_of(id) is Some(c) {
    let stale : Array[Int32] = []
    for k, v in self.child_to_component_parent {
      if v == id {
        stale.push(k)
      }
    }
    for k in stale {
      self.child_to_component_parent.remove(k)
    }
    c.destroy(id)
    return Ok(())
  }
  self.session.destroy_node(id)
  Ok(())
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn listen(
  self,
  id,
  on,
) {
  if self.missing(id, "listen") is Some(e) {
    return Err(e)
  }
  if on {
    self.listening.add(id)
  } else {
    self.listening.remove(id)
  }
  self.session.set_node_events(id, on)
  Ok(())
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn command(
  self,
  name,
  target,
  arg,
) {
  match target {
    Some(id) => {
      if self.missing(id, "command \{name}") is Some(e) {
        return Err(e)
      }
      if self.component_of(id) is Some(c) {
        return c
          .command(id, name, Str(arg))
          .bind(fn(r) { @ui_core_guest.ret_to_string(name, r) })
      }
      Ok(self.session.run_host_effect(name, target_id=id, arg))
    }
    None => Ok(self.session.run_host_effect(name, arg))
  }
}

///|
/// Session ops (`"ns:op"`, registered with `UiHostSession::register_op_namespace`)
/// and node commands (`target`) with a typed argument; `Bytes` round-trips.
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn run_op(
  self,
  name,
  target,
  arg,
) {
  match target {
    Some(id) => {
      if self.missing(id, "op \{name}") is Some(e) {
        return Err(e)
      }
      if self.component_of(id) is Some(c) {
        return c.command(id, name, arg)
      }
    }
    None => ()
  }
  let pv : @UiHostCore.HostPropValue = match arg {
    Str(s) => Str(s)
    Number(n) => Num(n)
    Bool(b) => Bool(b)
    Bytes(b) => Bytes(b)
    Undef | Null => Str("")
  }
  match self.session.run_op(name, target_id?=target, arg=pv) {
    Ok(v) => Ok(@ui_core_guest.prop_value_to_ret(v))
    Err(msg) => Err(@HostValue.HostError::internal(msg))
  }
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn drain_events(
  self,
) {
  match self.components {
    Some(c) => self.outbox.push_iter(c.drain_events().iter())
    None => ()
  }
  let out = self.outbox.copy()
  self.outbox.clear()
  out
}

///|
pub impl[Node] @ui_core_guest.GuestUi for HostGuestUi[Node] with fn flush(self) {
  self.session.flush()
}
