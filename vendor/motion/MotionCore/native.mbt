///|
/// Where a property's displayed value comes from, for native lowering: a
/// constant, a timeline read from scene time `origin` (`start` resolves
/// `Start` keys), or drive `index` whose input last changed at `since`.
#derive(Eq, Debug)
pub(all) enum Base {
  Still(Value)
  Timed(Timeline, Double, Value)
  Driven(Int32, Double)
}

///|
/// A blend offset on top of the base, started at `at`: components of
/// `template` decaying from `delta` (with `velocity`) to zero, or for a
/// discrete hold, `hold` shown until `until`.
#derive(Eq, Debug)
pub(all) struct Decay {
  at : Double
  template : Value
  delta : Array[Double]
  velocity : Array[Double]
  blend : Blend
  hold : Value?
  until : Double
}

///|
/// The offset components `s` seconds after the decay started.
pub fn Decay::offset(self : Decay, s : Double) -> Array[Double] {
  match spring_of(self.blend) {
    Some(spring) =>
      Array::makei(self.delta.length(), i => {
        spring.motion(self.delta[i], self.velocity[i], s).0
      })
    None => {
      let k = self.blend.remaining(s)
      self.delta.map(d => k * d)
    }
  }
}

///|
fn decay_of(o : Offset, at : Double) -> Decay {
  {
    at,
    template: o.template,
    delta: o.delta,
    velocity: o.velocity,
    blend: o.blend,
    hold: o.hold,
    until: o.until,
  }
}

///|
fn Player::ground_parts(self : Player, node : Int32, prop : Prop) -> Base {
  let base = self.scene.nodes[node].base_value(prop)
  if self.scene.autoplay.touches(node, prop) {
    Timed(self.scene.autoplay, 0.0, base)
  } else {
    Still(base)
  }
}

///|
fn Player::layer_parts(
  self : Player,
  layer : Int32,
  node : Int32,
  prop : Prop,
  t : Double,
) -> (Base, Array[Decay]) {
  let (below_base, below_decays) = if layer == 0 {
    (self.ground_parts(node, prop), [])
  } else {
    self.layer_parts(layer - 1, node, prop, t)
  }
  let mut base = below_base
  let mut decays : Array[Decay] = below_decays
  let e = entry_at(self.entries[layer], t)
  let state = self.scene.layers[layer].states[e.state]
  let s = slot(node, prop)
  for target in state.set {
    if target.node == node && target.prop == prop {
      base = Still(target.value)
      decays = []
    }
  }
  if state.play is Some(timeline) && timeline.touches(node, prop) {
    let start = match e.starts.get(s) {
      Some(v) => v
      None => self.below(layer, node, prop, t)
    }
    base = Timed(timeline, e.at, start)
    decays = []
  }
  if e.offsets.get(s) is Some(o) {
    decays = [..decays, decay_of(o, e.at)]
  }
  (base, decays)
}

///|
/// How the displayed value of a property is built at `t` (until the next
/// event or exit-time pass): `value(t) = base(t) + sum of decays(t)`.
pub fn Player::parts(
  self : Player,
  node : Int32,
  prop : Prop,
  t : Double,
) -> (Base, Array[Decay]) {
  let layers = self.scene.layers.length()
  let mut out = if layers == 0 {
    (self.ground_parts(node, prop), [])
  } else {
    self.layer_parts(layers - 1, node, prop, t)
  }
  for i, drive in self.scene.drives {
    let hit = match drive.target {
      SetProp(n, p, _, _, _) => n == node && p == prop
      Scrub(timeline) => timeline.touches(node, prop)
      Label(n, _) => n == node && prop == Content
    }
    if hit {
      let list = self.smooth[drive.input]
      let mut k = list.length() - 1
      while k > 0 && list[k].at > t {
        k -= 1
      }
      out = (Driven(i, list[k].at), [])
    }
  }
  let s = slot(node, prop)
  for k = self.fires.length() - 1; k >= 0; k = k - 1 {
    let fire = self.fires[k]
    let timeline = self.scene.oneshots[fire.shot].timeline
    if fire.at > t || !timeline.index.contains(s) {
      continue
    }
    let start = match fire.starts.get(s) {
      Some(x) => x
      None => self.value(node, prop, t)
    }
    out = (Timed(timeline, fire.at, start), [])
    break
  }
  out
}

///|
/// Time of the next exit-time pass at or before `limit`, if any.
pub fn Player::next_pass(self : Player, limit : Double) -> Double? {
  self.next_exit(limit)
}

///|
/// Runs the exit-time passes up to `t` (as `frame` and `send` do).
pub fn Player::advance_to(self : Player, t : Double) -> Unit {
  self.advance(t)
}
