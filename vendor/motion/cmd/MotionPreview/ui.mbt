///|
/// Preview window geometry: left control rail, two equal stage panes
/// (Core Animation | Web) letterboxed the same way on the right.
let win_w : Double = 1320.0

///|
let win_h : Double = 760.0

///|
/// Left rail holds picker, transport, scrub, inputs, and states.
let rail_x : Double = 12.0

///|
let rail_w : Double = 248.0

///|
/// Alias used by dynamic input widgets (same as rail).
let side_x : Double = 12.0

///|
let side_w : Double = 248.0

///|
/// Width of one stage pane (CA or Web). Equal panes, shared letterbox.
let pane_w : Double = 500.0

///|
let pane_gap : Double = 16.0

///|
/// rail_x + rail_w + gutter
let panes_x : Double = 276.0

///|
/// Bottom of the stage area (AppKit y-up). Thin captions sit above panes.
let stage_y : Double = 40.0

///|
let stage_h : Double = 560.0

///|
/// Inputs in the rail start below the fixed transport/scrub block.
let inputs_top_y : Double = 470.0

///|
/// States / readout block near the bottom of the rail.
let states_top_y : Double = 210.0

///|
/// Pane plate behind letterboxed scene (#1c1c1e).
fn pane_plate_color() -> @AppKit.NSColor {
  @AppKit.NSColor::color_with_srgb_red(
    28.0 / 255.0,
    green=28.0 / 255.0,
    blue=30.0 / 255.0,
    alpha=1.0,
  )
}

///|
fn rect(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> @CoreFoundation.CGRect {
  @CoreFoundation.CGRect::new(x, y, w, h)
}

///|
priv enum Widget {
  CheckBox(@AppKit.NSButton)
  Range(@AppKit.NSSlider, @AppKit.NSTextField)
  Push
  Choice(@AppKit.NSSegmentedControl)
}

///|
/// Where the CA stage sits in its view: scene origin and scale in view
/// coordinates.
priv struct Placement {
  view : @AppKit.NSView
  x : Double
  y : Double
  scale : Double
}

///|
priv struct Ui {
  live : Bool
  window : @AppKit.NSWindow
  content : @AppKit.NSView
  picker : @AppKit.NSPopUpButton
  play : @AppKit.NSButton
  speed : @AppKit.NSSegmentedControl
  scrub : @AppKit.NSSlider
  time_label : @AppKit.NSTextField
  readout : @AppKit.NSTextField
  about : @AppKit.NSTextField
  mut session : Session
  mut stage : @MotionCa.Stage
  mut pane : Placement?
  mut web : WebPane?
  mut dynamic : @AppKit.NSView?
  mut widgets : Array[Widget]
  mut controls : Array[Control]
  /// Scene time the CA live ops currently cover; `-1` means unset.
  mut ca_at : Double
  /// Forward catch-up cursor into `timeline_events` for incremental play.
  mut ca_next : Int32
  mut ca_player : @MotionCore.Player?
}

///|
fn caption(
  text : String,
  x : Double,
  y : Double,
  w : Double,
  h~ : Double = 18.0,
) -> @AppKit.NSTextField {
  let label = @AppKit.NSTextField::label(text)
  label.as_nsview().set_frame(rect(x, y, w, h))
  label
}

///|
fn action_of(widget : @AppKit.NSControl, f : () -> Unit) -> Unit {
  ignore(widget.on_action(fn(_) { f() }))
}

///|
fn fixed(x : Double) -> String {
  ((x * 100.0).round() / 100.0).to_string()
}

///|
/// Builds the window (not shown) with an empty preview of `example`.
fn Ui::new(live : Bool, example : Item) -> Ui {
  let style = @AppKit.NSWindowStyleMask::titled() |
    @AppKit.NSWindowStyleMask::closable() |
    @AppKit.NSWindowStyleMask::miniaturizable()
  let window = @AppKit.NSWindow::buffered_rect(
    rect(0.0, 0.0, win_w, win_h),
    style,
  )
  window.set_title("mbt-motion preview — CA | Web")
  let content = match window.content_view() {
    Some(v) => v
    None => abort("contentView")
  }
  let add = (v : @AppKit.NSView) => content.add_subview(v)
  // Left rail: everything interactive lives here (not split top+right).
  add(caption("Example", rail_x, 728.0, rail_w).as_nsview())
  let picker = @AppKit.NSPopUpButton::new_with_frame(
    rect(rail_x, 698.0, rail_w, 26.0),
  )
  for e in items() {
    picker.add_item_with_title(e.name)
  }
  add(picker.as_nsview())
  let about = caption("", rail_x, 640.0, rail_w, h=52.0)
  about.set_maximum_number_of_lines(0)
  add(about.as_nsview())
  add(caption("Transport", rail_x, 612.0, rail_w).as_nsview())
  let play = @AppKit.NSButton::button_with_title("Pause")
  play.as_nsview().set_frame(rect(rail_x, 580.0, 118.0, 28.0))
  add(play.as_nsview())
  let restart = @AppKit.NSButton::button_with_title("Restart")
  restart.as_nsview().set_frame(rect(rail_x + 126.0, 580.0, 122.0, 28.0))
  add(restart.as_nsview())
  let speed = @AppKit.NSSegmentedControl::segmented_control_with_labels(
    @Foundation.NSArrayOf::from_array(
      speeds.map(s => @Foundation.NSString::of("\{s}x")),
    ),
    tracking_mode=@AppKit.NSSegmentSwitchTracking::select_one(),
  )
  speed.as_nsview().set_frame(rect(rail_x, 544.0, rail_w, 28.0))
  add(speed.as_nsview())
  let time_label = caption("", rail_x, 518.0, rail_w)
  add(time_label.as_nsview())
  let scrub = @AppKit.NSSlider::slider_with_value(
    0.0,
    min_value=0.0,
    max_value=1.0,
  )
  scrub.as_nsview().set_frame(rect(rail_x, 490.0, rail_w, 22.0))
  scrub.as_nscontrol().set_continuous(true)
  add(scrub.as_nsview())
  // Thin equal captions just above the equal panes.
  let caption_y = stage_y + stage_h + 8.0
  add(caption("Core Animation", panes_x, caption_y, pane_w).as_nsview())
  add(
    caption("Web (Canvas2D)", panes_x + pane_w + pane_gap, caption_y, pane_w).as_nsview(),
  )
  add(caption("Inputs", rail_x, inputs_top_y, rail_w).as_nsview())
  add(caption("Active states", rail_x, states_top_y, rail_w).as_nsview())
  let readout = caption("", rail_x, 12.0, rail_w, h=states_top_y - 24.0)
  readout.set_maximum_number_of_lines(0)
  add(readout.as_nsview())
  let ui = {
    live,
    window,
    content,
    picker,
    play,
    speed,
    scrub,
    time_label,
    readout,
    about,
    session: Session::new(example),
    // Headless (not live): shaders render into layer contents, which
    // `renderInContext` draws.
    stage: @MotionCa.Stage::new(example.scene, offscreen=!live),
    pane: None,
    web: None,
    dynamic: None,
    widgets: [],
    controls: [],
    ca_at: -1.0,
    ca_next: 0,
    ca_player: None,
  }
  action_of(picker.as_nscontrol(), () => {
    guard picker.selected_item() is Some(item) else { return }
    guard find_item(item.title()) is Some(e) else { return }
    ui.load(e, None)
  })
  action_of(play.as_nscontrol(), () => {
    ui.session.clock.playing = !ui.session.clock.playing
    ui.sync_native()
    ui.refresh()
  })
  action_of(restart.as_nscontrol(), () => {
    ui.session.restart()
    ui.session.clock.playing = true
    ui.ca_at = -1.0
    ui.sync_native()
    ui.refresh()
  })
  action_of(speed.as_nscontrol(), () => {
    ui.session.clock.speed = speeds[speed
      .selected_segment()
      .to_int()
      .clamp(min=0, max=speeds.length() - 1)]
    ui.sync_native()
    ui.refresh()
  })
  action_of(scrub.as_nscontrol(), () => {
    ui.session.clock.playing = false
    ui.session.clock.seek(scrub.as_nscontrol().double_value())
    ui.sync_native()
    ui.refresh()
  })
  ui.load(example, None)
  ui
}

///|
/// Fit `scene` into a pane of `avail_w` × `avail_h`; returns origin and scale.
fn fit_scene(
  scene : @MotionCore.Scene,
  avail_w : Double,
  avail_h : Double,
) -> (Double, Double, Double) {
  let (sw, sh) = scene.size
  let s = @MotionCore.clamp(
    if avail_w / sw < avail_h / sh {
      avail_w / sw
    } else {
      avail_h / sh
    },
    0.01,
    4.0,
  )
  ((avail_w - sw * s) / 2.0, (avail_h - sh * s) / 2.0, s)
}

///|
/// Swaps in a new example: CA stage, Web pane, input controls and clock.
fn Ui::load(self : Ui, example : Item, saved : Saved?) -> Unit {
  if self.dynamic is Some(old) {
    old.remove_from_superview()
  }
  if self.web is Some(w) {
    w.as_nsview().remove_from_superview()
  }
  let session = Session::new(example)
  self.session = session
  let scene = example.scene
  if saved is Some(s) {
    session.restore(s.inputs)
    session.clock.seek(s.time)
    session.clock.speed = s.speed
    session.clock.playing = s.playing
  }
  let names = items().map(e => e.name)
  self.picker.select_item_at_index(
    names.search(example.name).unwrap_or(0).to_int64(),
  )
  self.about.set_text(example.about)
  self.scrub.set_max_value(session.clock.length)
  self.speed.set_selected_segment(speed_index(session.clock.speed).to_int64())
  let dynamic = @AppKit.NSView::with_frame(rect(0.0, 0.0, win_w, win_h))
  // Below the fixed transport controls: this view spans the whole window,
  // so on top it would swallow their clicks.
  self.content.add_subview_positioned(
    dynamic,
    @AppKit.NSWindowOrderingMode::below(),
  )
  self.dynamic = Some(dynamic)
  self.stage = @MotionCa.Stage::new(scene, offscreen=!self.live)
  let (ox, oy, s) = fit_scene(scene, pane_w, stage_h)
  // Left: Core Animation host — same plate size/color as Web.
  let ca_host = @AppKit.NSView::with_frame(
    rect(panes_x, stage_y, pane_w, stage_h),
  )
  ca_host.set_wants_layer(true)
  dynamic.add_subview(ca_host)
  let host = match ca_host.layer() {
    Some(layer) => layer
    None => abort("layer-backed view")
  }
  host.set_background_color(Some(pane_plate_color().cg_color()))
  let container = self.stage.container
  container.set_position(@CoreFoundation.CGPoint::new(ox, oy))
  container.set_transform({
    ..@QuartzCore.CATransform3D::identity(),
    m11: s,
    m22: s,
  })
  host.add_sublayer(container)
  self.pane = Some({ view: ca_host, x: ox, y: oy, scale: s, })
  // Right: WKWebView Canvas2D pane (identical frame + letterbox).
  let web_frame = rect(panes_x + pane_w + pane_gap, stage_y, pane_w, stage_h)
  let web = WebPane::new(web_frame)
  dynamic.add_subview(web.as_nsview())
  web.load_shell()
  self.web = Some(web)
  self.ca_at = -1.0
  self.ca_next = 0
  self.ca_player = None
  self.build_controls(dynamic)
  self.sync_native()
  self.refresh()
}

///|
fn Ui::build_controls(self : Ui, dynamic : @AppKit.NSView) -> Unit {
  let list = controls(self.session.example.scene)
  self.controls = list
  self.widgets = []
  let mut y = inputs_top_y - 28.0
  for control in list {
    let session = self.session
    let name = control.name()
    match control {
      Check(init~, ..) => {
        let b = @AppKit.NSButton::button_with_title(name)
        b.set_button_type(@AppKit.NSButtonType::switch())
        b.set_state(if init { 1L } else { 0L })
        b.as_nsview().set_frame(rect(side_x, y, side_w, 22.0))
        dynamic.add_subview(b.as_nsview())
        action_of(b.as_nscontrol(), () => {
          session.act(control.action(b.state().to_double()))
          self.ca_at = -1.0
          self.sync_native()
          self.refresh()
        })
        self.widgets.push(CheckBox(b))
        y -= 30.0
      }
      Button(..) => {
        let b = @AppKit.NSButton::button_with_title("Fire \{name}")
        b.as_nsview().set_frame(rect(side_x, y - 4.0, side_w, 28.0))
        dynamic.add_subview(b.as_nsview())
        action_of(b.as_nscontrol(), () => {
          session.act(control.action(1.0))
          self.ca_at = -1.0
          self.sync_native()
          self.refresh()
        })
        self.widgets.push(Push)
        y -= 36.0
      }
      Slider(min~, max~, init~, ..) => {
        let label = caption(name, side_x, y, side_w)
        dynamic.add_subview(label.as_nsview())
        let sl = @AppKit.NSSlider::slider_with_value(
          init,
          min_value=min,
          max_value=max,
        )
        sl.as_nsview().set_frame(rect(side_x, y - 26.0, side_w, 22.0))
        sl.as_nscontrol().set_continuous(true)
        dynamic.add_subview(sl.as_nsview())
        action_of(sl.as_nscontrol(), () => {
          session.act(control.action(sl.as_nscontrol().double_value()))
          self.ca_at = -1.0
          self.sync_native()
          self.refresh()
        })
        self.widgets.push(Range(sl, label))
        y -= 56.0
      }
      Segments(cases~, init~, ..) => {
        dynamic.add_subview(caption(name, side_x, y, side_w).as_nsview())
        let seg = @AppKit.NSSegmentedControl::segmented_control_with_labels(
          @Foundation.NSArrayOf::from_array(cases.map(@Foundation.NSString::of)),
          tracking_mode=@AppKit.NSSegmentSwitchTracking::select_one(),
        )
        seg.set_selected_segment(init.to_int64())
        seg.as_nsview().set_frame(rect(side_x, y - 28.0, side_w, 24.0))
        dynamic.add_subview(seg.as_nsview())
        action_of(seg.as_nscontrol(), () => {
          session.act(control.action(seg.selected_segment().to_double()))
          self.ca_at = -1.0
          self.sync_native()
          self.refresh()
        })
        self.widgets.push(Choice(seg))
        y -= 60.0
      }
    }
  }
}

///|
/// Events the CA live path should take: demo script plus interactive
/// history, in time order.
fn Ui::ca_events(self : Ui) -> Array[@MotionCore.Event] {
  timeline_events(self.session.example, self.session.events)
}

///|
/// Rebuilds CA live ops for `t` from scratch (needed when seeking earlier
/// than the last applied discrete window).
fn Ui::replay_ca(self : Ui, t : Double) -> Unit {
  if !self.live {
    return
  }
  let events = self.ca_events()
  let player = self.stage.replay_live(events, t)
  self.ca_player = Some(player)
  // Count how many scripted/interactive events were consumed.
  let mut next = 0
  while next < events.length() && events[next].at <= t {
    next += 1
  }
  self.ca_next = next
  self.ca_at = t
}

///|
/// Keeps CA live animations aligned with the clock. Seeking earlier than
/// the last applied live op fully re-lowers (discrete label windows do not
/// fill before their begin). Playing forward only applies new reacts.
fn Ui::sync_native(self : Ui) -> Unit {
  if !self.live {
    return
  }
  let clock = self.session.clock
  let t = clock.t
  let events = self.ca_events()
  if self.ca_player is None || t < self.ca_at - 1.0e-9 {
    self.replay_ca(t)
  } else if t > self.ca_at + 1.0e-9 {
    guard self.ca_player is Some(player) else {
      self.replay_ca(t)
      return
    }
    while true {
      let at = if self.ca_next < events.length() {
        events[self.ca_next].at
      } else {
        1.0e9
      }
      let limit = if at <= t { at } else { t }
      if player.next_pass(limit) is Some(x) {
        player.advance_to(x)
        self.stage.apply_react(player, x)
        continue
      }
      if at <= t {
        player.send(events[self.ca_next])
        self.ca_next += 1
        self.stage.apply_react(player, at)
        continue
      }
      break
    }
    self.ca_at = t
  }
  if clock.playing {
    self.stage.play(from=t)
    self.stage.container.as_camediatiming().set_speed(clock.speed)
  } else {
    self.stage.seek(t)
  }
}

///|
/// Draws the frame at the clock's time on CA + Web, and brings every
/// readout and widget in line with the session.
fn Ui::refresh(self : Ui) -> Unit {
  let session = self.session
  let clock = session.clock
  let frame = session.frame()
  @QuartzCore.CATransaction::begin()
  @QuartzCore.CATransaction::set_disable_actions(true)
  self.stage.show(frame)
  // Authoring scrub/seek: always sample label strings from the core frame.
  // Discrete CA Words windows use hold:false; mid-timeline seeks otherwise
  // fall back to the model (initial "0%") — Ray's t≈2.43 / 83% repro.
  if self.live {
    self.stage.sync_words(frame)
  }
  @QuartzCore.CATransaction::commit()
  // Same Frame → Web Canvas2D, same letterbox as CA Placement.
  if self.web is Some(web) {
    let scene = session.example.scene
    let (sw, sh) = scene.size
    let (ox, oy, scale) = match self.pane {
      Some(p) => (p.x, p.y, p.scale)
      None => fit_scene(scene, pane_w, stage_h)
    }
    web.push_frame(frame, sw, sh, scene.background, ox, oy, scale)
  }
  self.play.set_title(if clock.playing { "Pause" } else { "Play" })
  self.scrub.as_nscontrol().set_double_value(clock.t)
  self.time_label.set_text("t \{fixed(clock.t)} / \{fixed(clock.length)} s")
  let lines = []
  for s in frame.states {
    lines.push("\{s.0}: \{s.1}")
  }
  if lines.is_empty() {
    lines.push("(no state machine)")
  }
  lines.push("")
  lines.push(
    match self.pointer() {
      Some((x, y)) => {
        let down = (@AppKit.NSEvent::pressed_mouse_buttons() & 1UL) != 0UL
        let hits = frame
          .hit(x, y)
          .map(i => session.example.scene.nodes[i.to_int()].name)
        "pointer \{fixed(x)}, \{fixed(y)}\{if down { " (down)" } else { "" }} over [\{hits.join(", ")}]"
      }
      None => "pointer outside CA stage"
    },
  )
  for i, input in session.example.scene.inputs {
    lines.push("\{input.name} = \{session.player.input_text(i, clock.t)}")
  }
  self.readout.set_text(lines.join("\n"))
  let values = session.values()
  for i, control in self.controls {
    let value = values.search_by(kv => kv.0 == control.name())
    match (self.widgets[i], control) {
      (CheckBox(b), _) =>
        b.set_state(
          if value is Some(j) && values[j].1 == "true" {
            1L
          } else {
            0L
          },
        )
      (Range(sl, label), _) => {
        let text = match value {
          Some(j) => values[j].1
          None => ""
        }
        sl.as_nscontrol().set_double_value(num(text, 0.0))
        label.set_text("\{control.name()}  \{fixed(num(text, 0.0))}")
      }
      (Choice(seg), Segments(cases~, ..)) =>
        match value {
          Some(j) =>
            seg.set_selected_segment(
              cases.search(values[j].1).unwrap_or(0).to_int64(),
            )
          None => ()
        }
      _ => ()
    }
  }
}

///|
/// Scene coordinates of the mouse if it is over the CA stage.
fn Ui::pointer(self : Ui) -> (Double, Double)? {
  guard self.pane is Some(p) else { return None }
  let at = p.view.convert_point_from_view(
    self.window.mouse_location_outside_of_event_stream(),
  )
  let size = self.session.example.scene.size
  let x = (at.x - p.x) / p.scale
  let y = size.1 - (at.y - p.y) / p.scale
  if x < 0.0 || y < 0.0 || x > size.0 || y > size.1 {
    None
  } else {
    Some((x, y))
  }
}

///|
fn Ui::saved(self : Ui) -> Saved {
  let clock = self.session.clock
  let frame = self.window.frame()
  {
    example: self.session.example.name,
    time: clock.t,
    speed: clock.speed,
    playing: clock.playing,
    inputs: self.session.values(),
    window: Some((frame.origin.x, frame.origin.y)),
  }
}
