///|
/// Handles of the hold-to-delete button, for tests.
pub struct HoldDelete {
  pill : @Motion.Node
  fill : @Motion.Node
  inverse : @Motion.Node
  icon : @Motion.Node
  label : @Motion.Node
  pressed : @Motion.BoolInput
}

///|
let delete_red : @Motion.Color = @Motion.hex(0xD93B30)

///|
/// A trash can as two open contours (lid, can) and the handle; contour
/// order matches `delete_check`, so the lid becomes the check's long stroke
/// and the can its short one.
fn delete_trash() -> @Motion.Path {
  @Motion.Path::new()
  .move_to(-7.5, -5.5)
  .line_to(7.5, -5.5)
  .move_to(-5.5, -5.5)
  .line_to(-4.5, 8.0)
  .line_to(4.5, 8.0)
  .line_to(5.5, -5.5)
  .move_to(-2.5, -5.5)
  .line_to(-2.5, -8.5)
  .line_to(2.5, -8.5)
  .line_to(2.5, -5.5)
}

///|
fn delete_check() -> @Motion.Path {
  @Motion.Path::new()
  .move_to(-2.0, 5.0)
  .line_to(7.5, -5.5)
  .move_to(-7.0, 0.0)
  .line_to(-2.0, 5.0)
}

///|
/// A destructive button that has to be held. While pressed, a red fill
/// slides in from the left at hold speed, and the label and icon turn white
/// where it covers them (a second, white copy rides inside the fill's clip,
/// moving against it). Let go early and the fill drains back on a spring
/// that starts with the fill's current speed. Hold to the end and the trash
/// can morphs into a check and the label becomes "Deleted"; after a moment
/// the button resets.
pub fn hold_delete(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "hold",
) -> HoldDelete {
  let w = 200.0
  let h = 52.0
  let pill = s.rect(
    name="\{name}.pill",
    size=(w, h),
    radius=h / 2.0,
    at~,
    clip=true,
    fill=Solid(@Motion.hex(0xFFFFFF)),
    shadow=@Motion.shadow(opacity=0.1, radius=10.0, y=3.0),
  )
  let content = (
    parent : @Motion.Node,
    at : (Double, Double),
    color : @Motion.Color,
    tag : String,
  ) => {
    let g = s.group(name="\{name}.\{tag}", parent~, at~)
    let icon = s.path(
      delete_trash(),
      name="\{name}.\{tag}.icon",
      parent=g,
      at=(-56.0, 0.0),
      stroke=color,
      stroke_width=2.0,
      cap=Round,
      join=Round,
    )
    let label = s.text(
      "Hold to delete",
      name="\{name}.\{tag}.label",
      parent=g,
      size=15.0,
      weight=600.0,
      color~,
      at=(11.0, 0.0),
      box=(130.0, 20.0),
    )
    (g, icon, label)
  }
  content(pill, (w / 2.0, h / 2.0), delete_red, "base") |> ignore
  // Square-edged: the pill's own rounded clip shapes it, so its leading
  // edge stays a straight progress line.
  let fill = s.rect(
    name="\{name}.fill",
    parent=pill,
    size=(w, h),
    at=(-w / 2.0, h / 2.0),
    clip=true,
    fill=Solid(delete_red),
  )
  // The white copy sits at the pill's centre in the fill's coordinates:
  // 3w/2 - fill.x.
  let (inverse, icon, label) = content(
    fill,
    (w * 1.5, h / 2.0),
    @Motion.hex(0xFFFFFF),
    "inverse",
  )
  let slide = (fx : Double) => {
    [fill.position.set((fx, h / 2.0)), inverse.position.set((w - fx, h / 2.0))]
  }
  let pressed = s.bool("\{name}.pressed")
  let held = 1.1
  let arm = s.layer("\{name}.arm")
  let idle = arm.state(
    "idle",
    set=[
      ..slide(-w / 2.0),
      icon.shape.set(delete_trash()),
      icon.position.set((-56.0, 0.0)),
    ],
  )
  let arming = arm.state("arming", set=slide(w / 2.0))
  // The label fades out before the icon moves, and back in after, so the
  // two never overlap while "Hold to delete" and "Deleted" swap.
  let swap = (from : String, text : String, icon_x : Double) => {
    @Motion.seq([
      label.content.jump(from),
      label.opacity.to(0.0, dur=0.08, ease=In),
      label.content.jump(text),
      @Motion.par([
        icon.position.to(
          (icon_x, 0.0),
          ease=@Motion.spring(duration=0.4, bounce=0.2),
        ),
        label.opacity.to(1.0, dur=0.2, ease=Out, delay=0.06),
      ]),
    ])
  }
  let done = arm.state(
    "done",
    set=[..slide(w / 2.0), icon.shape.set(delete_check())],
    play=swap("Hold to delete", "Deleted", -33.0),
  )
  // Resetting swaps the label back first, then drains the fill.
  let drain = @Motion.spring(duration=0.6, bounce=0.0)
  let reset = arm.state(
    "reset",
    set=[..slide(w / 2.0), icon.shape.set(delete_trash())],
    play=@Motion.seq([
      swap("Deleted", "Hold to delete", -56.0),
      @Motion.par([
        // Explicit starts: a tween without one starts from the node's
        // initial value, not from this state's.
        fill.position.to(
          (-w / 2.0, h / 2.0),
          from=(w / 2.0, h / 2.0),
          ease=drain,
        ),
        inverse.position.to(
          (w * 1.5, h / 2.0),
          from=(w / 2.0, h / 2.0),
          ease=drain,
        ),
      ]),
    ]),
  )
  arm.transition(idle, arming, when=[pressed.is_true()], dur=held, ease=Linear)
  arm.transition(
    arming,
    idle,
    when=[pressed.is_false()],
    ease=@Motion.spring(duration=0.55, bounce=0.0),
  )
  arm.transition(
    arming,
    done,
    when=[pressed.is_true()],
    after=held,
    ease=@Motion.spring(duration=0.45, bounce=0.3),
  )
  arm.transition(
    done,
    reset,
    after=1.4,
    ease=@Motion.spring(duration=0.6, bounce=0.0),
  )
  arm.transition(reset, idle, after=2.0, dur=0.0)
  // A slight press-in while the finger is down.
  let press = s.layer("\{name}.press")
  let up = press.state("up", set=[pill.scale.set(1.0)])
  let down = press.state("down", set=[pill.scale.set(0.97)])
  press.transition(up, down, when=[pressed.is_true()], dur=0.12, ease=Out)
  press.transition(
    down,
    up,
    when=[pressed.is_false()],
    ease=@Motion.spring(duration=0.4, bounce=0.4),
  )
  s.listen(pill, Down, [pressed.set(true)])
  s.listen(pill, Up, [pressed.set(false)])
  s.listen(pill, Leave, [pressed.set(false)])
  { pill, fill, inverse, icon, label, pressed, }
}

///|
pub fn hold() -> (@Motion.Scene, HoldDelete) {
  let s = @Motion.scene(width=280, height=140, background=@Motion.hex(0xF1EDE4))
  let d = hold_delete(s, at=(140.0, 70.0))
  (s.build(), d)
}

///|
/// Let go halfway (the fill drains back), then hold to the end.
pub let hold_script : Array[@Motion.Event] = [
  @Motion.hover(0.3, 150, 70),
  ..@Motion.click(0.6, 150, 70, hold=0.55),
  ..@Motion.click(2.0, 150, 70, hold=1.5),
  @Motion.hover(4.2, 260, 125),
]

///|
fn hold_example() -> Example {
  {
    name: "hold-to-delete",
    about: "hold to confirm: the fill tracks the hold, drains on a spring if released early; trash morphs into a check",
    scene: hold().0,
    script: hold_script,
    cycle: 6.8,
  }
}
