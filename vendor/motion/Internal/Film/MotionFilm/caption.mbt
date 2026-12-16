///|
fn fmax(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn fmin(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// How long a caption stays after its event.
let note_hold : Double = 1.0

///|
/// (time, text) for every non-pointer event: the inputs it changed, found by
/// replaying the script in a second player.
fn captions(example : @MotionExamples.Example) -> Array[(Double, String)] {
  captions_of(example.scene, example.script)
}

///|
fn captions_of(
  scene : @MotionCore.Scene,
  script : Array[@MotionCore.Event],
) -> Array[(Double, String)] {
  let player = @MotionCore.Player::new(scene)
  let notes = []
  for e in script {
    if e.kind is Act(_) {
      let before = player.frame(e.at).inputs
      player.send(e)
      let after = player.frame(e.at).inputs
      let changed = []
      for i, entry in after {
        if before.get(i).map(b => b.1) != Some(entry.1) {
          changed.push("\{entry.0} = \{short_number(entry.1)}")
        }
      }
      if !changed.is_empty() {
        notes.push((e.at, changed.join(", ")))
      }
    } else {
      player.send(e)
    }
  }
  notes
}

///|
/// Length of the recording: one pass of the script, long enough for the last
/// pointer event or caption to play out.
fn duration(
  example : @MotionExamples.Example,
  pointer : Pointer,
  notes : Array[(Double, String)],
) -> Double {
  let mut end = example.cycle
  if pointer.last() is Some(t) {
    end = fmax(end, t + 0.8)
  }
  for n in notes {
    end = fmax(end, n.0 + note_hold)
  }
  fmin(end, 10.0)
}

///|
/// A small pill at the bottom of the scene, drawn by the same layer tree.
priv struct Caption {
  pill : @QuartzCore.CALayer
  text : @QuartzCore.CATextLayer
  width : Double
  height : Double
}

///|
fn Caption::new(
  container : @QuartzCore.CALayer,
  width : Double,
  height : Double,
  scale : Double,
) -> Caption {
  let pill = @QuartzCore.CALayer::new()
  pill.set_corner_radius(9.0)
  pill.set_hidden(true)
  @MotionCa.cg_color(0.0, 0.0, 0.0, 0.62).with_raw(c => {
    pill.set_background_color(Some(c))
  })
  let text = @QuartzCore.CATextLayer::new()
  text.set_font_size(11.0)
  text.as_calayer().set_contents_scale(scale)
  text.set_wrapped(false)
  if @QuartzCore.k_ca_alignment_center() is Some(m) {
    text.set_alignment_mode(m)
  }
  @MotionCa.cg_color(1.0, 1.0, 1.0, 1.0).with_raw(c => {
    text.set_foreground_color(Some(c))
  })
  pill.add_sublayer(text.as_calayer())
  container.add_sublayer(pill)
  { pill, text, width, height, }
}

///|
fn Caption::show(self : Caption, note : (Double, String)?) -> Unit {
  match note {
    None => self.pill.set_hidden(true)
    Some((_, s)) => {
      let w = fmin(s.length().to_double() * 6.6 + 22.0, self.width - 8.0)
      self.pill.set_bounds(@CoreFoundation.CGRect::new(0.0, 0.0, w, 20.0))
      self.pill.set_position(
        @CoreFoundation.CGPoint::new(self.width / 2.0, self.height - 18.0),
      )
      self.text
      .as_calayer()
      .set_bounds(@CoreFoundation.CGRect::new(0.0, 0.0, w, 14.0))
      self.text
      .as_calayer()
      .set_position(@CoreFoundation.CGPoint::new(w / 2.0, 11.0))
      self.text.set_string(Some(@Foundation.NSString::of(s).as_nsobject()))
      self.pill.set_hidden(false)
    }
  }
}

///|
/// Numbers in captions with at most two decimals ("0.2568175..." reads as
/// "0.26"); any other input text is kept as is.
fn short_number(text : String) -> String {
  guard text.contains(".") && !text.contains("e") else { return text }
  let x = @string.parse_double(text) catch { _ => return text }
  let r = (x * 100.0).round() / 100.0
  r.to_string()
}
