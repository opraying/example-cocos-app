///|
/// Export composition Lottie / vector SVG without AppKit / objc2.
/// Usage: emit-vector --composition a,b --transition flip --transition-duration 0.35 --out DIR [--lottie] [--vector] [--captions]
/// Cursor samples match MotionFilm composition export (Pointer glide + click rings).
/// `--captions` adds the film-style input pill overlay (off by default).

///|
#borrow(path, data)
extern "C" fn mbt_emit_write_file(
  path : Bytes,
  data : Bytes,
  len : Int32,
) -> Unit = "mbt_emit_write_file"

///|
fn write_text(path : String, text : String) -> Unit {
  let path_b = @utf8.encode(path + "\u0000")
  let data_b = @utf8.encode(text)
  mbt_emit_write_file(path_b, data_b, data_b.length())
}

///|
let ring_hold : Double = 0.25

///|
let travel : Double = 0.35

///|
priv struct Pointer {
  events : Array[(Double, Double, Double, @MotionCore.PointerKind)]
  start : (Double, Double)
}

///|
fn fmin(a : Double, b : Double) -> Double { if a < b { a } else { b } }

///|
fn fmax(a : Double, b : Double) -> Double { if a > b { a } else { b } }

///|
fn Pointer::from_script(
  script : Array[@MotionCore.Event],
  width : Double,
  height : Double,
) -> Pointer {
  let events = []
  for e in script {
    if e.kind is Pointer(kind, x, y) {
      events.push((e.at, x, y, kind))
    }
  }
  let start = match events.get(0) {
    Some((_, x, y, _)) => (fmin(x + 56.0, width), fmin(y + 44.0, height))
    None => (0.0, 0.0)
  }
  { events, start, }
}

///|
fn Pointer::first(self : Pointer) -> Double? {
  self.events.get(0).map(e => e.0 - 0.45)
}

///|
fn Pointer::last(self : Pointer) -> Double? {
  self.events.last().map(e => e.0)
}

///|
fn Pointer::at(self : Pointer, t : Double) -> (Double, Double)? {
  guard self.first() is Some(first) && self.last() is Some(last) else {
    return None
  }
  if t < first || t > last + 0.7 {
    return None
  }
  let mut from = self.start
  let mut prev = first
  for k, e in self.events {
    let (at, x, y, _) = e
    if t <= at {
      let begin = if k == 0 { first } else { fmax(prev, at - travel) }
      if t < begin {
        return Some(from)
      }
      let u = ((t - begin) / (at - begin)).clamp(min=0.0, max=1.0)
      let s = u * u * (3.0 - 2.0 * u)
      return Some((from.0 + (x - from.0) * s, from.1 + (y - from.1) * s))
    }
    from = (x, y)
    prev = at
  }
  Some(from)
}

///|
fn Pointer::clicking(self : Pointer, t : Double) -> Bool {
  self.events.any(e => e.3 is Press && t >= e.0 && t < e.0 + ring_hold)
}

///|
fn sample_cursors(
  comp : @MotionCore.Composition,
  fps : Double,
) -> Array[@MotionCore.VectorCursor] {
  let pointers = comp.shots.map(shot =>
    Pointer::from_script(shot.events, shot.scene.size.0, shot.scene.size.1)
  )
  let duration = comp.duration()
  let mut frames = (duration * fps).ceil().to_int()
  if frames < 1 {
    frames = 1
  }
  let cursor_samples : Array[@MotionCore.VectorCursor] = []
  for f in 0..<frames {
    let t = f.to_double() / fps
    let view = comp.frame_at(t)
    let pointer_shot = match view.incoming {
      Some(i) =>
        if view.outgoing is Some(o) && view.progress < 0.5 {
          Some(o)
        } else {
          Some(i)
        }
      None => None
    }
    let sample = match pointer_shot {
      Some(i) => {
        let local_t = comp.shot_time(i, t)
        let (ox, oy) = comp.origin(i)
        match pointers[i].at(local_t) {
          Some((x, y)) =>
            ({
              x: x + ox,
              y: y + oy,
              visible: true,
              click: pointers[i].clicking(local_t),
            } : @MotionCore.VectorCursor)
          None =>
            ({ x: 0.0, y: 0.0, visible: false, click: false } : @MotionCore.VectorCursor)
        }
      }
      None =>
        ({ x: 0.0, y: 0.0, visible: false, click: false } : @MotionCore.VectorCursor)
    }
    cursor_samples.push(sample)
  }
  cursor_samples
}

///|
fn main {
  let args = @env.args()
  let mut composition : String? = None
  let mut transition_name = "cut"
  let mut transition_duration = 0.35
  let mut transition_duration_set = false
  let mut offset = 0.0
  let mut out = "."
  let mut do_lottie = false
  let mut do_vector = false
  let mut do_captions = false
  let mut fps = 60.0
  let mut i = 1
  while i < args.length() {
    if args[i] == "--composition" && i + 1 < args.length() {
      composition = Some(args[i + 1])
      i += 2
      continue
    }
    if args[i] == "--transition" && i + 1 < args.length() {
      transition_name = args[i + 1]
      i += 2
      continue
    }
    if args[i] == "--transition-duration" && i + 1 < args.length() {
      transition_duration = @string.parse_double(args[i + 1]) catch { _ => 0.35 }
      transition_duration_set = true
      i += 2
      continue
    }
    if args[i] == "--offset" && i + 1 < args.length() {
      offset = @string.parse_double(args[i + 1]) catch { _ => 0.0 }
      i += 2
      continue
    }
    if args[i] == "--out" && i + 1 < args.length() {
      out = args[i + 1]
      i += 2
      continue
    }
    if args[i] == "--fps" && i + 1 < args.length() {
      fps = @string.parse_double(args[i + 1]) catch { _ => 60.0 }
      i += 2
      continue
    }
    if args[i] == "--lottie" {
      do_lottie = true
      i += 1
      continue
    }
    if args[i] == "--vector" {
      do_vector = true
      i += 1
      continue
    }
    if args[i] == "--captions" {
      do_captions = true
      i += 1
      continue
    }
    i += 1
  }
  if !(do_lottie || do_vector) {
    do_lottie = true
    do_vector = true
  }
  guard composition is Some(spec) else {
    println("emit-vector: need --composition a,b")
    @env.exit(1)
    return
  }
  let transition = match @MotionCore.parse_transition(transition_name) {
    Some(kind) => kind
    None => {
      println("emit-vector: unknown transition \{transition_name}")
      @env.exit(1)
      @MotionCore.Cut
    }
  }
  let shot_offset = if transition_duration_set &&
    offset == 0.0 &&
    !(transition is @MotionCore.Cut) {
    -transition_duration
  } else {
    offset
  }
  let names = spec
    .split(",")
    .map(part => part.to_owned())
    .filter(part => part != "")
    .collect()
  let shots : Array[@MotionCore.Shot] = []
  for k, name in names {
    match @MotionExamples.find(name) {
      Some(example) =>
        shots.push({
          name: example.name,
          scene: example.scene,
          events: example.script,
          duration: example.cycle,
          offset: if k == 0 { 0.0 } else { shot_offset },
          transition: if k == 0 { @MotionCore.Cut } else { transition },
          playback_rate: 1.0,
          freeze: None,
        })
      None => {
        println("emit-vector: unknown example \{name}")
        @env.exit(1)
      }
    }
  }
  let comp = @MotionCore.Composition::new(
    names.join("-"),
    shots,
    fps~,
  )
  let cursor = sample_cursors(comp, fps)
  let captions = if do_captions {
    // One timeline for the composition canvas; notes from each shot's local
    // script, shifted by shot start so pill timing matches film.
    let notes : Array[(Double, String)] = []
    let starts = comp.starts()
    for i, shot in comp.shots {
      let shot_notes = @MotionCore.caption_notes(shot.scene, shot.events)
      for n in shot_notes {
        notes.push((starts[i] + n.0, n.1))
      }
    }
    @MotionCore.sample_vector_captions(notes, comp.duration(), fps)
  } else {
    ([] : Array[@MotionCore.VectorCaption])
  }
  if do_vector {
    let emit = @MotionCore.emit_composition_vector_svg(
      comp,
      fps,
      cursor~,
      captions~,
    )
    let path = "\{out}/\{comp.id}.vector.svg"
    write_text(path, emit.output)
    println("emit: \{path} (vector ok=\{emit.ok}, notes=\{emit.notes.length()})")
  }
  if do_lottie {
    let emit = @MotionCore.emit_composition_lottie(comp, fps, cursor~, captions~)
    let path = "\{out}/\{comp.id}.lottie.json"
    write_text(path, emit.output)
    println("emit: \{path} (lottie ok=\{emit.ok}, notes=\{emit.notes.length()})")
  }
}
