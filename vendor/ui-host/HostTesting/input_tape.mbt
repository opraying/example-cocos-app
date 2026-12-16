///|
/// Deterministic `InputTape` for recording and replaying pointer, key, scroll,
/// focus, hover, edit, frame-tick, and viewport resize sequences against
/// `@UiHost.UiHostSession` (and `MockNativeHost`).

///|
/// A single deterministic input/lifecycle step in an `InputTape`.
#derive(Eq, Debug)
pub(all) enum InputStep {
  PointerDown(testid~ : String, x~ : Double, y~ : Double, time_ms~ : Double)
  PointerMove(testid~ : String, x~ : Double, y~ : Double, time_ms~ : Double)
  PointerUp(testid~ : String, x~ : Double, y~ : Double, time_ms~ : Double)
  PointerCancel(testid~ : String)
  PressIn(testid~ : String)
  PressOut(testid~ : String)
  Click(testid~ : String)
  Hover(testid~ : String, entered~ : Bool)
  Focus(testid~ : String, focused~ : Bool)
  KeyDown(testid~ : String, key~ : String)
  Edit(testid~ : String, value~ : String)
  Scroll(testid~ : String, x~ : Double, y~ : Double)
  Pan(
    testid~ : String,
    phase~ : @UiHostCore.PanPhase,
    gesture~ : @UiHostCore.PanGesture,
  )
  Resize(width~ : Double, height~ : Double, scale~ : Double)
  AdvanceFrame(dt_ms~ : Double)
  Flush
}

///|
pub impl Show for InputStep with fn output(self, logger) {
  match self {
    PointerDown(testid~, x~, y~, time_ms~) =>
      logger.write_string("PointerDown(\{testid}, \{x}, \{y}, t=\{time_ms})")
    PointerMove(testid~, x~, y~, time_ms~) =>
      logger.write_string("PointerMove(\{testid}, \{x}, \{y}, t=\{time_ms})")
    PointerUp(testid~, x~, y~, time_ms~) =>
      logger.write_string("PointerUp(\{testid}, \{x}, \{y}, t=\{time_ms})")
    PointerCancel(testid~) => logger.write_string("PointerCancel(\{testid})")
    PressIn(testid~) => logger.write_string("PressIn(\{testid})")
    PressOut(testid~) => logger.write_string("PressOut(\{testid})")
    Click(testid~) => logger.write_string("Click(\{testid})")
    Hover(testid~, entered~) =>
      logger.write_string("Hover(\{testid}, \{entered})")
    Focus(testid~, focused~) =>
      logger.write_string("Focus(\{testid}, \{focused})")
    KeyDown(testid~, key~) => logger.write_string("KeyDown(\{testid}, \{key})")
    Edit(testid~, value~) => logger.write_string("Edit(\{testid}, \{value})")
    Scroll(testid~, x~, y~) =>
      logger.write_string("Scroll(\{testid}, \{x}, \{y})")
    Pan(testid~, phase~, gesture~) =>
      logger.write_string("Pan(\{testid}, \{phase}, \{gesture})")
    Resize(width~, height~, scale~) =>
      logger.write_string("Resize(\{width}x\{height}@\{scale})")
    AdvanceFrame(dt_ms~) => logger.write_string("AdvanceFrame(\{dt_ms}ms)")
    Flush => logger.write_string("Flush")
  }
}

///|
/// Deterministic sequence of UI input & resize events that can be recorded from
/// a live `@UiHost.UiHostSession` and replayed identically on headless or native
/// sessions.
pub struct InputTape {
  priv steps : Array[InputStep]
}

///|
/// Create an empty `InputTape`.
pub fn InputTape::new(steps~ : Array[InputStep] = []) -> InputTape {
  { steps: steps.copy(), }
}

///|
/// Return the number of recorded steps in `self`.
pub fn InputTape::length(self : InputTape) -> Int32 {
  self.steps.length()
}

///|
/// Return whether `self` has no steps.
pub fn InputTape::is_empty(self : InputTape) -> Bool {
  self.steps.is_empty()
}

///|
/// Return a copy of all steps in `self`.
pub fn InputTape::steps(self : InputTape) -> Array[InputStep] {
  self.steps.copy()
}

///|
/// Clear all steps from `self`.
pub fn InputTape::clear(self : InputTape) -> Unit {
  self.steps.clear()
}

///|
/// Append an `InputStep` to `self`.
pub fn InputTape::push(self : InputTape, step : InputStep) -> Unit {
  self.steps.push(step)
}

///|
/// Append a `PointerDown` step.
pub fn InputTape::pointer_down(
  self : InputTape,
  testid : String,
  x : Double,
  y : Double,
  time_ms~ : Double = 0.0,
) -> Unit {
  self.steps.push(PointerDown(testid~, x~, y~, time_ms~))
}

///|
/// Append a `PointerMove` step.
pub fn InputTape::pointer_move(
  self : InputTape,
  testid : String,
  x : Double,
  y : Double,
  time_ms~ : Double = 16.0,
) -> Unit {
  self.steps.push(PointerMove(testid~, x~, y~, time_ms~))
}

///|
/// Append a `PointerUp` step.
pub fn InputTape::pointer_up(
  self : InputTape,
  testid : String,
  x : Double,
  y : Double,
  time_ms~ : Double = 32.0,
) -> Unit {
  self.steps.push(PointerUp(testid~, x~, y~, time_ms~))
}

///|
/// Append a `PointerCancel` step.
pub fn InputTape::pointer_cancel(self : InputTape, testid : String) -> Unit {
  self.steps.push(PointerCancel(testid~))
}

///|
/// Append a `Click` (`Press`) step.
pub fn InputTape::click(self : InputTape, testid : String) -> Unit {
  self.steps.push(Click(testid~))
}

///|
/// Append a `Hover` step.
pub fn InputTape::hover(
  self : InputTape,
  testid : String,
  entered : Bool,
) -> Unit {
  self.steps.push(Hover(testid~, entered~))
}

///|
/// Append a `Focus` step.
pub fn InputTape::focus(
  self : InputTape,
  testid : String,
  focused : Bool,
) -> Unit {
  self.steps.push(Focus(testid~, focused~))
}

///|
/// Append a `KeyDown` step.
pub fn InputTape::key_down(
  self : InputTape,
  testid : String,
  key : String,
) -> Unit {
  self.steps.push(KeyDown(testid~, key~))
}

///|
/// Append an `Edit` step.
pub fn InputTape::edit(
  self : InputTape,
  testid : String,
  value : String,
) -> Unit {
  self.steps.push(Edit(testid~, value~))
}

///|
/// Append a `Scroll` step.
pub fn InputTape::scroll(
  self : InputTape,
  testid : String,
  x : Double,
  y : Double,
) -> Unit {
  self.steps.push(Scroll(testid~, x~, y~))
}

///|
/// Append a `Resize` step.
pub fn InputTape::resize(
  self : InputTape,
  width : Double,
  height : Double,
  scale~ : Double = 1.0,
) -> Unit {
  self.steps.push(Resize(width~, height~, scale~))
}

///|
/// Append an `AdvanceFrame` step.
pub fn InputTape::advance_frame(self : InputTape, dt_ms : Double) -> Unit {
  self.steps.push(AdvanceFrame(dt_ms~))
}

///|
/// Append a `Flush` step.
pub fn InputTape::flush(self : InputTape) -> Unit {
  self.steps.push(Flush)
}

///|
/// Subscribe to `session`'s global event sink (and optionally `device_hub`
/// dimension changes) to record pointer, key, scroll, focus, hover, edit, and
/// resize steps into `self`. Returns an unsubscribe closure.
pub fn[Node] InputTape::record(
  self : InputTape,
  session : @UiHost.UiHostSession[Node],
  device_hub? : @UiHostCore.HostDeviceHub,
) -> () -> Unit {
  let unsub_ev = session.add_global_event_sink(fn(node_id, ev) {
    let tid = session.node_testid_of(node_id).unwrap_or("#\{node_id}")
    match ev {
      PointerDown(x, y, time_ms) =>
        self.steps.push(PointerDown(testid=tid, x~, y~, time_ms~))
      PointerMove(x, y, time_ms) =>
        self.steps.push(PointerMove(testid=tid, x~, y~, time_ms~))
      PointerUp(x, y, time_ms) =>
        self.steps.push(PointerUp(testid=tid, x~, y~, time_ms~))
      PointerCancel => self.steps.push(PointerCancel(testid=tid))
      PressIn => self.steps.push(PressIn(testid=tid))
      PressOut => self.steps.push(PressOut(testid=tid))
      Press => self.steps.push(Click(testid=tid))
      Hover(entered) => self.steps.push(Hover(testid=tid, entered~))
      Focus(focused) => self.steps.push(Focus(testid=tid, focused~))
      KeyDown(key) => self.steps.push(KeyDown(testid=tid, key~))
      Edit(value) => self.steps.push(Edit(testid=tid, value~))
      Scroll(x, y) => self.steps.push(Scroll(testid=tid, x~, y~))
      Pan(phase, gesture) => self.steps.push(Pan(testid=tid, phase~, gesture~))
      _ => ()
    }
  })
  let unsub_dim = match device_hub {
    Some(hub) =>
      hub.on_dimensions(fn(dims) {
        self.steps.push(
          Resize(width=dims.width, height=dims.height, scale=dims.scale),
        )
      })
    None => fn() { () }
  }
  fn() {
    unsub_ev()
    unsub_dim()
  }
}

///|
fn parse_nonneg_int32(view : StringView) -> Int32? {
  if view.length() == 0 {
    return None
  }
  let mut acc = 0
  for ch in view {
    let code = ch.to_int()
    if code < 48 || code > 57 {
      return None
    }
    acc = acc * 10 + (code - 48)
  }
  Some(acc)
}

///|
fn[Node] resolve_tape_node_id(
  session : @UiHost.UiHostSession[Node],
  testid : String,
) -> Int32? {
  match session.find_node_by_testid(testid) {
    Some(id) => Some(id)
    None =>
      if testid.has_prefix("#") {
        match parse_nonneg_int32(testid[1:]) {
          Some(parsed) =>
            match session.get_node(parsed) {
              Some(_) => Some(parsed)
              None => None
            }
          None => None
        }
      } else {
        None
      }
  }
}

///|
/// Replay all steps in `self` deterministically against `session`.
/// Returns the count of steps applied (`Resize` invokes `on_resize` + `relayout`).
pub fn[Node] InputTape::replay(
  self : InputTape,
  session : @UiHost.UiHostSession[Node],
  on_resize? : (Double, Double, Double) -> Unit,
) -> Int32 {
  let mut applied = 0
  for step in self.steps {
    match step {
      PointerDown(testid~, x~, y~, time_ms~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, PointerDown(x, y, time_ms))
            applied += 1
          }
          None => ()
        }
      PointerMove(testid~, x~, y~, time_ms~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, PointerMove(x, y, time_ms))
            applied += 1
          }
          None => ()
        }
      PointerUp(testid~, x~, y~, time_ms~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, PointerUp(x, y, time_ms))
            applied += 1
          }
          None => ()
        }
      PointerCancel(testid~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, PointerCancel)
            applied += 1
          }
          None => ()
        }
      PressIn(testid~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, PressIn)
            applied += 1
          }
          None => ()
        }
      PressOut(testid~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, PressOut)
            applied += 1
          }
          None => ()
        }
      Click(testid~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, Press)
            applied += 1
          }
          None => ()
        }
      Hover(testid~, entered~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, Hover(entered))
            applied += 1
          }
          None => ()
        }
      Focus(testid~, focused~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, Focus(focused))
            applied += 1
          }
          None => ()
        }
      KeyDown(testid~, key~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, KeyDown(key))
            applied += 1
          }
          None => ()
        }
      Edit(testid~, value~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, Edit(value))
            applied += 1
          }
          None => ()
        }
      Scroll(testid~, x~, y~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, Scroll(x, y))
            applied += 1
          }
          None => ()
        }
      Pan(testid~, phase~, gesture~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, Pan(phase, gesture))
            applied += 1
          }
          None => ()
        }
      Resize(width~, height~, scale~) => {
        match on_resize {
          Some(cb) => cb(width, height, scale)
          None => ()
        }
        session.relayout()
        applied += 1
      }
      AdvanceFrame(dt_ms~) => {
        ignore(session.advance_frame_ms(dt_ms))
        applied += 1
      }
      Flush => {
        session.flush()
        applied += 1
      }
    }
  }
  applied
}

///|
/// Replay all steps in `self` through `mock` (`MockNativeHost`) + `session` so
/// host-level state (`viewport`, `focused_node`, `pointerEvents` gating,
/// controlled input props, and `PanRecognizer` routing) executes identically to
/// a real platform host.
pub fn InputTape::replay_mock(
  self : InputTape,
  mock : MockNativeHost,
  session : @UiHost.UiHostSession[Int32],
) -> Int32 {
  let mut applied = 0
  for step in self.steps {
    match step {
      PointerDown(testid~, x~, y~, time_ms~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.pointer_down(id, x, y, time_ms~)
            applied += 1
          }
          None => ()
        }
      PointerMove(testid~, x~, y~, time_ms~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.pointer_move(id, x, y, time_ms~)
            applied += 1
          }
          None => ()
        }
      PointerUp(testid~, x~, y~, time_ms~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.pointer_up(id, x, y, time_ms~)
            applied += 1
          }
          None => ()
        }
      PointerCancel(testid~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.pointer_cancel(id)
            applied += 1
          }
          None => ()
        }
      PressIn(testid~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.press_in(id)
            applied += 1
          }
          None => ()
        }
      PressOut(testid~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.press_out(id)
            applied += 1
          }
          None => ()
        }
      Click(testid~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.click(id)
            applied += 1
          }
          None => ()
        }
      Hover(testid~, entered~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.hover(id, entered)
            applied += 1
          }
          None => ()
        }
      Focus(testid~, focused~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.focus(id, focused)
            applied += 1
          }
          None => ()
        }
      KeyDown(testid~, key~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.press_key(id, key)
            applied += 1
          }
          None => ()
        }
      Edit(testid~, value~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.edit_text(id, value)
            applied += 1
          }
          None => ()
        }
      Scroll(testid~, x~, y~) =>
        match mock.node_by_testid(testid) {
          Some(id) => {
            mock.scroll_to(id, x, y)
            applied += 1
          }
          None => ()
        }
      Pan(testid~, phase~, gesture~) =>
        match resolve_tape_node_id(session, testid) {
          Some(id) => {
            session.emit_node_event(id, Pan(phase, gesture))
            applied += 1
          }
          None => ()
        }
      Resize(width~, height~, scale~) => {
        mock.set_viewport(width, height, scale~)
        session.relayout()
        applied += 1
      }
      AdvanceFrame(dt_ms~) => {
        ignore(session.advance_frame_ms(dt_ms))
        applied += 1
      }
      Flush => {
        session.flush()
        applied += 1
      }
    }
  }
  applied
}

///|
/// Serialize `self` into deterministic JSON for snapshot/regression fixtures.
pub fn InputTape::to_json(self : InputTape) -> Json {
  let arr : Array[Json] = Array(capacity=self.steps.length())
  for step in self.steps {
    let obj : Map[String, Json] = Map([])
    match step {
      PointerDown(testid~, x~, y~, time_ms~) => {
        obj["op"] = Json::string("pointer_down")
        obj["testid"] = Json::string(testid)
        obj["x"] = Json::number(x)
        obj["y"] = Json::number(y)
        obj["time_ms"] = Json::number(time_ms)
      }
      PointerMove(testid~, x~, y~, time_ms~) => {
        obj["op"] = Json::string("pointer_move")
        obj["testid"] = Json::string(testid)
        obj["x"] = Json::number(x)
        obj["y"] = Json::number(y)
        obj["time_ms"] = Json::number(time_ms)
      }
      PointerUp(testid~, x~, y~, time_ms~) => {
        obj["op"] = Json::string("pointer_up")
        obj["testid"] = Json::string(testid)
        obj["x"] = Json::number(x)
        obj["y"] = Json::number(y)
        obj["time_ms"] = Json::number(time_ms)
      }
      PointerCancel(testid~) => {
        obj["op"] = Json::string("pointer_cancel")
        obj["testid"] = Json::string(testid)
      }
      PressIn(testid~) => {
        obj["op"] = Json::string("press_in")
        obj["testid"] = Json::string(testid)
      }
      PressOut(testid~) => {
        obj["op"] = Json::string("press_out")
        obj["testid"] = Json::string(testid)
      }
      Click(testid~) => {
        obj["op"] = Json::string("click")
        obj["testid"] = Json::string(testid)
      }
      Hover(testid~, entered~) => {
        obj["op"] = Json::string("hover")
        obj["testid"] = Json::string(testid)
        obj["entered"] = Json::boolean(entered)
      }
      Focus(testid~, focused~) => {
        obj["op"] = Json::string("focus")
        obj["testid"] = Json::string(testid)
        obj["focused"] = Json::boolean(focused)
      }
      KeyDown(testid~, key~) => {
        obj["op"] = Json::string("key_down")
        obj["testid"] = Json::string(testid)
        obj["key"] = Json::string(key)
      }
      Edit(testid~, value~) => {
        obj["op"] = Json::string("edit")
        obj["testid"] = Json::string(testid)
        obj["value"] = Json::string(value)
      }
      Scroll(testid~, x~, y~) => {
        obj["op"] = Json::string("scroll")
        obj["testid"] = Json::string(testid)
        obj["x"] = Json::number(x)
        obj["y"] = Json::number(y)
      }
      Pan(testid~, phase~, gesture~) => {
        obj["op"] = Json::string("pan")
        obj["testid"] = Json::string(testid)
        obj["phase"] = Json::string("\{phase}")
        obj["gesture"] = Json::string(gesture.encode())
      }
      Resize(width~, height~, scale~) => {
        obj["op"] = Json::string("resize")
        obj["width"] = Json::number(width)
        obj["height"] = Json::number(height)
        obj["scale"] = Json::number(scale)
      }
      AdvanceFrame(dt_ms~) => {
        obj["op"] = Json::string("advance_frame")
        obj["dt_ms"] = Json::number(dt_ms)
      }
      Flush => obj["op"] = Json::string("flush")
    }
    arr.push(Json::object(obj))
  }
  Json::array(arr)
}
