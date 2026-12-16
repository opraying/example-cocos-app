///|
/// Handles of the tab bar, for tests.
pub struct TabBar {
  lead : @Motion.Node
  trail : @Motion.Node
  icons : Array[@Motion.Node]
  labels : Array[@Motion.Node]
  tab : @Motion.ChoiceInput
  centers : Array[Double]
}

///|
/// The stroke nodes of tab icon `i`, centred on the origin of `group`.
fn tab_icon(
  s : @Motion.Builder,
  i : Int32,
  group : @Motion.Node,
  name : String,
) -> Array[@Motion.Node] {
  let stroke = (p : @Motion.Path, k : Int32) => {
    s.path(
      p,
      name="\{name}.\{k}",
      parent=group,
      stroke=pal_muted,
      stroke_width=2.4,
      cap=Round,
      join=Round,
    )
  }
  match i {
    0 =>
      [
        stroke(
          @Motion.Path::polygon(
            [
              (-10.0, 0.0),
              (0.0, -9.0),
              (10.0, 0.0),
              (10.0, 10.0),
              (-10.0, 10.0),
            ],
            closed=true,
          ),
          0,
        ),
        stroke(
          @Motion.Path::new()
          .move_to(-3.0, 10.0)
          .line_to(-3.0, 3.0)
          .line_to(3.0, 3.0)
          .line_to(3.0, 10.0),
          1,
        ),
      ]
    1 =>
      [
        s.circle(
          name="\{name}.0",
          parent=group,
          radius=7.0,
          at=(-2.0, -2.0),
          stroke=pal_muted,
          stroke_width=2.4,
        ),
        stroke(@Motion.Path::new().move_to(3.0, 3.0).line_to(9.0, 9.0), 1),
      ]
    2 =>
      [
        stroke(
          @Motion.Path::new()
          .move_to(-9.0, 7.0)
          .cubic_to(-6.0, 4.0, -6.0, 0.0, -6.0, -3.0)
          .cubic_to(-6.0, -11.0, 6.0, -11.0, 6.0, -3.0)
          .cubic_to(6.0, 0.0, 6.0, 4.0, 9.0, 7.0)
          .close(),
          0,
        ),
        stroke(@Motion.Path::new().move_to(-2.5, 11.0).line_to(2.5, 11.0), 1),
      ]
    _ =>
      [
        s.circle(
          name="\{name}.0",
          parent=group,
          radius=4.5,
          at=(0.0, -5.0),
          stroke=pal_muted,
          stroke_width=2.4,
        ),
        stroke(
          @Motion.Path::new()
          .move_to(-9.0, 10.0)
          .cubic_to(-9.0, 1.0, 9.0, 1.0, 9.0, 10.0),
          1,
        ),
      ]
  }
}

///|
/// A four-tab bar driven by the `tab` choice. The indicator is two pills
/// on different springs: the leading one snaps ahead and the trailing one
/// lags, so the union stretches in the direction of travel and relaxes on
/// arrival. The active icon scales up, tints and rises while its label
/// fades in; the others fade out.
pub fn tab_bar(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "tabs",
) -> TabBar {
  let (x, y) = at
  let width = 296.0
  let names = ["home", "search", "alerts", "profile"]
  let titles = ["Home", "Search", "Alerts", "Profile"]
  let centers = Array::makei(4, i => {
    x - width / 2.0 + width / 4.0 * (i.to_double() + 0.5)
  })
  s.rect(
    name="\{name}.bar",
    size=(width, 64.0),
    radius=32.0,
    at~,
    fill=Solid(pal_panel),
    shadow=@Motion.shadow(opacity=0.4, radius=12.0, y=6.0),
  )
  |> ignore
  let pill = (suffix : String) => {
    s.rect(
      name="\{name}.\{suffix}",
      size=(62.0, 48.0),
      radius=24.0,
      at=(centers[0], y),
      fill=Solid(@Motion.hex(0x2F6BFF)),
    )
  }
  let trail = pill("trail")
  let lead = pill("pill")
  let tab = s.choice("tab", names)
  let icons = []
  let labels = []
  let strokes = []
  for i in 0..<4 {
    let g = s.group(name="\{name}.icon\{i}", at=(centers[i], y))
    strokes.push(tab_icon(s, i, g, "\{name}.icon\{i}"))
    icons.push(g)
    labels.push(
      s.text(
        titles[i],
        name="\{name}.label\{i}",
        size=10.5,
        weight=700.0,
        color=pal_snow,
        at=(centers[i], y + 17.0),
        box=(60.0, 14.0),
        opacity=0.0,
      ),
    )
  }
  // The indicator: one layer per body, one state per tab.
  let glide = (n : @Motion.Node, ease : @Motion.Ease, layer_name : String) => {
    let layer = s.layer("\{name}.\{layer_name}")
    let states = names.mapi((i, nm) => {
      layer.state(nm, set=[n.position.set((centers[i], y))])
    })
    for i in 0..<4 {
      layer.from_any(states[i], when=[tab.equals(names[i])], ease~)
    }
  }
  glide(lead, @Motion.spring(duration=0.4, bounce=0.18), "lead")
  glide(trail, @Motion.spring(duration=0.52, bounce=0.0), "trail")
  // Icons and labels.
  let lively = @Motion.spring(duration=0.42, bounce=0.3)
  for i in 0..<4 {
    let layer = s.layer("\{name}.tab\{i}")
    let idle = layer.state(
      "idle",
      set=[
        icons[i].scale.set(1.0),
        icons[i].position.set((centers[i], y)),
        labels[i].opacity.set(0.0),
        labels[i].position.set((centers[i], y + 21.0)),
        ..strokes[i].map(n => n.stroke.set(pal_muted)),
      ],
    )
    let active = layer.state(
      "active",
      set=[
        icons[i].scale.set(1.22),
        icons[i].position.set((centers[i], y - 7.0)),
        labels[i].opacity.set(1.0),
        labels[i].position.set((centers[i], y + 17.0)),
        ..strokes[i].map(n => n.stroke.set(pal_snow)),
      ],
    )
    if i == 0 {
      layer.initial(active)
    }
    layer.transition(idle, active, when=[tab.equals(names[i])], ease=lively)
    layer.transition(active, idle, when=[tab.is_not(names[i])], ease=lively)
  }
  // Hit areas on top.
  for i in 0..<4 {
    let hit = s.rect(
      name="\{name}.hit\{i}",
      size=(width / 4.0, 64.0),
      at=(centers[i], y),
      fill=hit_fill,
    )
    s.listen(hit, Click, [tab.set(names[i])])
  }
  { lead, trail, icons, labels, tab, centers, }
}

///|
pub fn tabs() -> (@Motion.Scene, TabBar) {
  let s = @Motion.scene(width=320, height=120, background=pal_bg)
  let t = tab_bar(s, at=(160.0, 60.0))
  (s.build(), t)
}

///|
/// Alerts, profile, a long trip home interrupted by search, then home.
pub let tabs_script : Array[@Motion.Event] = [
  ..@Motion.click(0.5, 197, 60, hold=0.08),
  ..@Motion.click(1.4, 271, 60, hold=0.08),
  ..@Motion.click(2.3, 49, 60, hold=0.08),
  ..@Motion.click(2.52, 123, 60, hold=0.08),
  ..@Motion.click(3.4, 49, 60, hold=0.08),
]

///|
fn tabs_example() -> Example {
  {
    name: "tab-bar",
    about: "pill indicator on two springs stretches towards the target; icons scale, tint and rise; labels crossfade",
    scene: tabs().0,
    script: tabs_script,
    cycle: 4.4,
  }
}
