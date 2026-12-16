///|
/// A decaying difference between what was shown and a new target.
priv struct Offset {
  template : Value
  delta : Array[Double]
  velocity : Array[Double]
  blend : Blend
  hold : Value?
  until : Double
}

///|
priv struct Entry {
  at : Double
  state : Int32
  starts : Map[Int32, Value]
  offsets : Map[Int32, Offset]
}

///|
priv struct Smooth {
  at : Double
  raw : Double
  delta : Double
  velocity : Double
}

///|
priv struct Fire {
  at : Double
  shot : Int32
  starts : Map[Int32, Value]
}

///|
/// Runs a scene's state machine over an event trace. Events must arrive in
/// time order; any time can be queried, and the answer depends only on the
/// events at or before it.
pub struct Player {
  scene : Scene
  priv entries : Array[Array[Entry]]
  priv inputs : Array[Array[(Double, Double)]]
  priv smooth : Array[Array[Smooth]]
  priv fires : Array[Fire]
  priv fired : @set.Set[Int32]
  priv mut hovered : Array[Int32]
  priv mut pressed : Array[Int32]
  priv mut last_pass : Double
  priv touched : Array[Array[@set.Set[Int32]]]
}

///|
fn spring_of(blend : Blend) -> Spring? {
  match blend.ease {
    Spring(s) => Some(s)
    _ => None
  }
}

///|
/// Seconds until a blend is over (springs: until settled).
pub fn Blend::length(self : Blend) -> Double {
  match spring_of(self) {
    Some(s) => s.settling()
    None => self.duration
  }
}

///|
fn Blend::is_cut(self : Blend) -> Bool {
  spring_of(self) is None && self.duration <= 0.0
}

///|
/// Multiplier of the remaining difference after `s` seconds of a tween.
fn Blend::remaining(self : Blend, s : Double) -> Double {
  if s >= self.duration {
    0.0
  } else {
    1.0 - self.ease.at(s / self.duration, duration=self.duration)
  }
}

///|
fn Offset::apply(
  self : Offset,
  target : Value,
  s : Double,
  t : Double,
) -> Value {
  if self.hold is Some(h) {
    return if t < self.until { h } else { target }
  }
  let (aligned, _) = align(target, self.template)
  guard same_shape(aligned, self.template) &&
    aligned.components() is Some(comps) else {
    return target
  }
  match spring_of(self.blend) {
    Some(spring) => {
      for i in 0..<comps.length() {
        comps[i] = comps[i] +
          spring.displacement(self.delta[i], self.velocity[i], s)
      }
      aligned.with_components(comps)
    }
    None => {
      let k = self.blend.remaining(s)
      if k == 0.0 {
        return target
      }
      for i in 0..<comps.length() {
        comps[i] = comps[i] + k * self.delta[i]
      }
      aligned.with_components(comps)
    }
  }
}

///|
fn comps_like(v : Value, template : Value) -> Array[Double]? {
  let (a, _) = align(v, template)
  if same_shape(a, template) {
    a.components()
  } else {
    None
  }
}

///|
fn input_init(input : Input) -> Double {
  match input.kind {
    BoolIn(b) => if b { 1.0 } else { 0.0 }
    NumberIn(min~, max~, init~, ..) => clamp(init, min, max)
    TriggerIn => 0.0
    ChoiceIn(_, i) => i.to_double()
  }
}

///|
fn state_slots(state : State) -> @set.Set[Int32] {
  let out = @set.Set([])
  for target in state.set {
    out.add(slot(target.node, target.prop))
  }
  if state.play is Some(t) {
    for track in t.tracks {
      out.add(slot(track.node, track.prop))
    }
  }
  out
}

///|
fn unslot(s : Int32) -> (Int32, Prop) {
  (s / 64, Prop::of_index(s % 64))
}

///|
pub fn Player::new(scene : Scene) -> Player {
  let player = {
    scene,
    entries: scene.layers.map(_ => []),
    inputs: scene.inputs.map(i => [(0.0, input_init(i))]),
    smooth: scene.inputs.map(i => {
      [{ at: 0.0, raw: input_init(i), delta: 0.0, velocity: 0.0, }]
    }),
    fires: [],
    fired: @set.Set([]),
    hovered: [],
    pressed: [],
    last_pass: -1.0,
    touched: scene.layers.map(l => l.states.map(state_slots)),
  }
  for i, layer in scene.layers {
    let state = layer.initial
    player.entries[i].push({
      at: 0.0,
      state,
      starts: player.starts_for(i, layer.states[state], 0.0),
      offsets: Map([]),
    })
  }
  player.pass(0.0)
  player
}

///|
fn Player::starts_for(
  self : Player,
  layer : Int32,
  state : State,
  t : Double,
) -> Map[Int32, Value] {
  let out = Map([])
  if state.play is Some(timeline) {
    for track in timeline.tracks {
      out[slot(track.node, track.prop)] = self.below(
        layer,
        track.node,
        track.prop,
        t,
      )
    }
  }
  out
}

///|
#inline
fn entry_at(list : Array[Entry], t : Double) -> Entry {
  let last = list.length() - 1
  if list[last].at <= t {
    return list[last]
  }
  let mut lo = 0
  let mut hi = last
  while lo < hi {
    let mid = lo + ((hi - lo) >> 1)
    if list[mid].at <= t {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  list[if lo > 0 { lo - 1 } else { 0 }]
}

///|
#inline
fn history_at(list : Array[(Double, Double)], t : Double) -> Double {
  let last = list.length() - 1
  if list[last].0 <= t {
    return list[last].1
  }
  let mut lo = 0
  let mut hi = last
  while lo < hi {
    let mid = lo + ((hi - lo) >> 1)
    if list[mid].0 <= t {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  list[if lo > 0 { lo - 1 } else { 0 }].1
}

///|
/// The base value under the autoplay timeline.
fn Player::ground(
  self : Player,
  node : Int32,
  prop : Prop,
  t : Double,
) -> Value {
  let base = self.scene.nodes[node].base_value(prop)
  match self.scene.autoplay.sample(node, prop, t, base) {
    Some(v) => v
    None => base
  }
}

///|
fn Player::below(
  self : Player,
  layer : Int32,
  node : Int32,
  prop : Prop,
  t : Double,
) -> Value {
  if layer == 0 {
    self.ground(node, prop, t)
  } else {
    self.layer_out(layer - 1, node, prop, t)
  }
}

///|
fn Player::layer_out(
  self : Player,
  layer : Int32,
  node : Int32,
  prop : Prop,
  t : Double,
) -> Value {
  let below = self.below(layer, node, prop, t)
  self.with_entry(layer, entry_at(self.entries[layer], t), node, prop, t, below)
}

///|
fn Player::target(
  self : Player,
  layer : Int32,
  e : Entry,
  node : Int32,
  prop : Prop,
  t : Double,
  below : Value,
) -> Value {
  let state = self.scene.layers[layer].states[e.state]
  let mut v = below
  for target in state.set {
    if target.node == node && target.prop == prop {
      v = target.value
    }
  }
  if state.play is Some(timeline) {
    let start = match e.starts.get(slot(node, prop)) {
      Some(s) => s
      None => below
    }
    if timeline.sample(node, prop, t - e.at, start) is Some(x) {
      v = x
    }
  }
  v
}

///|
fn Player::with_entry(
  self : Player,
  layer : Int32,
  e : Entry,
  node : Int32,
  prop : Prop,
  t : Double,
  below : Value,
) -> Value {
  let target = self.target(layer, e, node, prop, t, below)
  match e.offsets.get(slot(node, prop)) {
    Some(o) => o.apply(target, t - e.at, t)
    None => target
  }
}

///|
/// Raw value of input `i` at time `t` (bools 0/1, choices by index).
pub fn Player::input(self : Player, i : Int32, t : Double) -> Double {
  history_at(self.inputs[i], t)
}

///|
/// A number input after smoothing.
pub fn Player::smoothed(self : Player, i : Int32, t : Double) -> Double {
  let list = self.smooth[i]
  let last = list.length() - 1
  let r = if list[last].at <= t {
    list[last]
  } else {
    let mut lo = 0
    let mut hi = last
    while lo < hi {
      let mid = lo + ((hi - lo) >> 1)
      if list[mid].at <= t {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    list[if lo > 0 { lo - 1 } else { 0 }]
  }
  guard self.scene.inputs[i].kind is NumberIn(smooth=Some(blend), ..) else {
    return r.raw
  }
  let s = t - r.at
  match spring_of(blend) {
    Some(spring) => r.raw + spring.displacement(r.delta, r.velocity, s)
    None => r.raw + r.delta * blend.remaining(s)
  }
}

///|
fn Player::unit(self : Player, i : Int32, t : Double) -> Double {
  guard self.scene.inputs[i].kind is NumberIn(min~, max~, ..) else {
    return self.input(i, t)
  }
  if max == min {
    0.0
  } else {
    (self.smoothed(i, t) - min) / (max - min)
  }
}

///|
/// The displayed value of a property at time `t`.
pub fn Player::value(
  self : Player,
  node : Int32,
  prop : Prop,
  t : Double,
) -> Value {
  let layers = self.scene.layers.length()
  let mut v = if layers == 0 {
    self.ground(node, prop, t)
  } else {
    self.layer_out(layers - 1, node, prop, t)
  }
  for drive in self.scene.drives {
    match drive.target {
      SetProp(n, p, low, high, ease) if n == node && p == prop => {
        let x = self.unit(drive.input, t)
        let q = if x >= 0.0 && x <= 1.0 { ease.at(x) } else { x }
        v = mix(low, high, q)
      }
      Scrub(timeline) =>
        if timeline.sample(
            node,
            prop,
            self.unit(drive.input, t) * timeline.duration,
            v,
          )
          is Some(x) {
          v = x
        }
      Label(n, format) if n == node && prop == Content =>
        v = Text(format(self.smoothed(drive.input, t)))
      _ => ()
    }
  }
  let s = slot(node, prop)
  for k = self.fires.length() - 1; k >= 0; k = k - 1 {
    let fire = self.fires[k]
    if fire.at > t {
      continue
    }
    let timeline = self.scene.oneshots[fire.shot].timeline
    if !timeline.index.contains(s) {
      continue
    }
    // A finished one-shot holds its last value until it fires again.
    let start = match fire.starts.get(s) {
      Some(x) => x
      None => v
    }
    if timeline.sample(node, prop, t - fire.at, start) is Some(x) {
      v = x
    }
    break
  }
  v
}

///|
fn Player::holds(self : Player, cond : Cond) -> Bool {
  let now = (i : Int32) => {
    let list = self.inputs[i]
    list[list.length() - 1].1
  }
  match cond {
    IsTrue(i) => now(i) != 0.0
    IsFalse(i) => now(i) == 0.0
    Above(i, x) => now(i) > x
    Below(i, x) => now(i) < x
    Fired(i) => self.fired.contains(i)
    Is(i, c) => now(i) == c.to_double()
    IsNot(i, c) => now(i) != c.to_double()
  }
}

///|
fn Player::eligible(
  self : Player,
  tr : Transition,
  e : Entry,
  t : Double,
) -> Bool {
  let restart = tr.to == e.state
  if restart && !tr.when.iter().any(c => c is Fired(_)) {
    return false
  }
  if tr.after is Some(a) && t - e.at < a - 1.0e-9 {
    return false
  }
  tr.when.iter().all(c => self.holds(c))
}

///|
fn Player::choose(self : Player, layer : Int32, t : Double) -> Transition? {
  let list = self.entries[layer]
  let e = list[list.length() - 1]
  let transitions = self.scene.layers[layer].transitions
  for tr in transitions {
    if tr.from == Some(e.state) && self.eligible(tr, e, t) {
      return Some(tr)
    }
  }
  for tr in transitions {
    if tr.from is None && self.eligible(tr, e, t) {
      return Some(tr)
    }
  }
  None
}

///|
let h : Double = 1.0e-4

///|
fn Player::switch(
  self : Player,
  layer : Int32,
  tr : Transition,
  t : Double,
) -> Unit {
  let list = self.entries[layer]
  let old = list[list.length() - 1]
  let state = self.scene.layers[layer].states[tr.to]
  let fresh = {
    at: t,
    state: tr.to,
    starts: self.starts_for(layer, state, t),
    offsets: Map([]),
  }
  let slots = @set.Set([])
  for s in self.touched[layer][old.state] {
    slots.add(s)
  }
  for s in self.touched[layer][tr.to] {
    slots.add(s)
  }
  for s, _ in old.offsets {
    slots.add(s)
  }
  let offsets = Map([])
  if !tr.blend.is_cut() {
    for s in slots {
      let (node, prop) = unslot(s)
      let shown = (e : Entry, at : Double) => {
        let below = self.below(layer, node, prop, at)
        self.with_entry(layer, e, node, prop, at, below)
      }
      let cur = shown(old, t)
      let tgt = shown(fresh, t)
      if cur == tgt {
        continue
      }
      let (ca, ta) = align(cur, tgt)
      if prop.is_discrete() || !same_shape(ca, ta) {
        if cur == Flag(true) && tgt == Flag(false) {
          offsets[s] = {
            template: cur,
            delta: [],
            velocity: [],
            blend: tr.blend,
            hold: Some(cur),
            until: t + tr.blend.length(),
          }
        }
        continue
      }
      guard ca.components() is Some(xc) && ta.components() is Some(xt) else {
        continue
      }
      let delta = Array::makei(xc.length(), i => xc[i] - xt[i])
      let velocity = match spring_of(tr.blend) {
        None => Array::make(xc.length(), 0.0)
        Some(_) => {
          let rate = (e : Entry) => {
            match
              (comps_like(shown(e, t + h), ta), comps_like(shown(e, t - h), ta)) {
              (Some(a), Some(b)) =>
                Array::makei(a.length(), i => (a[i] - b[i]) / (2.0 * h))
              _ => Array::make(xc.length(), 0.0)
            }
          }
          let vc = rate(old)
          let vt = rate(fresh)
          Array::makei(xc.length(), i => vc[i] - vt[i])
        }
      }
      offsets[s] = {
        template: ta,
        delta,
        velocity,
        blend: tr.blend,
        hold: None,
        until: t,
      }
    }
  }
  list.push({ ..fresh, offsets, })
}

///|
fn Player::pass(self : Player, t : Double) -> Unit {
  for layer in 0..<self.scene.layers.length() {
    for _ in 0..<8 {
      guard self.choose(layer, t) is Some(tr) else { break }
      let list = self.entries[layer]
      let restart = tr.to == list[list.length() - 1].state
      self.switch(layer, tr, t)
      if restart {
        break
      }
    }
  }
  for k, shot in self.scene.oneshots {
    if self.fired.contains(shot.trigger) {
      let starts = Map([])
      for track in shot.timeline.tracks {
        starts[slot(track.node, track.prop)] = self.value(
          track.node,
          track.prop,
          t,
        )
      }
      self.fires.push({ at: t, shot: k, starts, })
    }
  }
  self.fired.clear()
  self.last_pass = t
}

///|
fn Player::next_exit(self : Player, limit : Double) -> Double? {
  let mut best : Double? = None
  for layer, def in self.scene.layers {
    let list = self.entries[layer]
    let e = list[list.length() - 1]
    for tr in def.transitions {
      guard tr.after is Some(a) else { continue }
      if !(tr.from is None || tr.from == Some(e.state)) || tr.to == e.state {
        continue
      }
      let at = e.at + a
      if at <= self.last_pass || at > limit {
        continue
      }
      if !tr.when.iter().all(c => !(c is Fired(_)) && self.holds(c)) {
        continue
      }
      match best {
        Some(b) if b <= at => ()
        _ => best = Some(at)
      }
    }
  }
  best
}

///|
fn Player::advance(self : Player, t : Double) -> Unit {
  while self.next_exit(t) is Some(at) {
    self.pass(at)
  }
}

///|
fn Player::record(self : Player, i : Int32, value : Double, t : Double) -> Unit {
  if self.scene.inputs[i].kind is NumberIn(smooth=Some(blend), ..) {
    let shown = self.smoothed(i, t)
    let velocity = match spring_of(blend) {
      Some(_) => (self.smoothed(i, t + h) - self.smoothed(i, t - h)) / (2.0 * h)
      None => 0.0
    }
    self.smooth[i].push({ at: t, raw: value, delta: shown - value, velocity, })
  } else {
    self.smooth[i].push({ at: t, raw: value, delta: 0.0, velocity: 0.0, })
  }
  self.inputs[i].push((t, value))
}

///|
fn Player::act(self : Player, action : Action, t : Double) -> Unit {
  let now = (i : Int32) => {
    let list = self.inputs[i]
    list[list.length() - 1].1
  }
  match action {
    SetBool(i, b) => self.record(i, if b { 1.0 } else { 0.0 }, t)
    Toggle(i) => self.record(i, if now(i) != 0.0 { 0.0 } else { 1.0 }, t)
    SetNumber(i, x) => {
      let x = match self.scene.inputs[i].kind {
        NumberIn(min~, max~, ..) => clamp(x, min, max)
        _ => x
      }
      self.record(i, x, t)
    }
    Fire(i) => self.fired.add(i)
    SetChoice(i, c) => self.record(i, c.to_double(), t)
  }
}

///|
fn Player::gesture(
  self : Player,
  nodes : Array[Int32],
  on : Gesture,
  t : Double,
) -> Unit {
  for listener in self.scene.listeners {
    if listener.on == on && nodes.contains(listener.node) {
      for action in listener.actions {
        self.act(action, t)
      }
    }
  }
}

///|
fn Player::pointer(
  self : Player,
  kind : PointerKind,
  x : Double,
  y : Double,
  t : Double,
) -> Unit {
  let under = self.frame(t).hit(x, y)
  let hits = []
  for listener in self.scene.listeners {
    if under.contains(listener.node) && !hits.contains(listener.node) {
      hits.push(listener.node)
    }
  }
  let entered = hits.filter(n => !self.hovered.contains(n))
  let left = self.hovered.filter(n => !hits.contains(n))
  self.gesture(left, Leave, t)
  self.gesture(entered, Enter, t)
  self.hovered = hits
  match kind {
    Move => ()
    Press => {
      self.gesture(hits, Down, t)
      self.pressed = hits
    }
    Release => {
      self.gesture(hits, Up, t)
      self.gesture(hits.filter(n => self.pressed.contains(n)), Click, t)
      self.pressed = []
    }
  }
}

///|
/// Feeds one event. Events must not go back in time.
pub fn Player::send(self : Player, event : Event) -> Unit {
  if event.at < self.last_pass {
    abort("event at \{event.at} is before \{self.last_pass}")
  }
  self.advance(event.at)
  match event.kind {
    Act(action) => self.act(action, event.at)
    Pointer(kind, x, y) => self.pointer(kind, x, y, event.at)
  }
  self.pass(event.at)
}

///|
/// Name of the active state of every layer at `t`.
pub fn Player::states(self : Player, t : Double) -> Array[(String, String)] {
  self.scene.layers.mapi((i, layer) => {
    (layer.name, layer.states[entry_at(self.entries[i], t).state].name)
  })
}

///|
pub fn Player::input_text(self : Player, i : Int32, t : Double) -> String {
  let v = self.input(i, t)
  match self.scene.inputs[i].kind {
    BoolIn(_) => if v != 0.0 { "true" } else { "false" }
    NumberIn(..) => self.smoothed(i, t).to_string()
    TriggerIn => "trigger"
    ChoiceIn(cases, _) => cases[v.to_int()]
  }
}
