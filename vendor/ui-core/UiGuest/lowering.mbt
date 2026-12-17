///|
/// Guest kind tags are the kernel's canonical `ui:*` tags (`ui:vstack`,
/// `ui:button`, `ui:custom:<name>`), shared with `UiKitBase` and native apps.
pub fn parse_kind(tag : String) -> @UiHostCore.NativeKind? {
  @UiHostCore.NativeKind::from_tag(tag)
}

///|
pub fn to_prop_value(
  key : String,
  v : @HostValue.HostArg,
) -> Result[@UiHostCore.HostPropValue, @HostValue.HostError] {
  match v {
    Str(s) => Ok(Str(s))
    Number(n) => Ok(Num(n))
    Bool(b) => Ok(Bool(b))
    Bytes(b) => Ok(Bytes(b))
    _ =>
      Err(
        @HostValue.HostError::bad_args(
          "prop \{key}: expected string, number, bool or bytes",
        ),
      )
  }
}

///|
/// Lower a kernel prop value to an engine-neutral `HostArg`.
pub fn from_prop_value(v : @UiHostCore.HostPropValue) -> @HostValue.HostArg {
  match v {
    Str(s) => Str(s)
    Num(n) => Number(n)
    Bool(b) => Bool(b)
    Bytes(b) => Bytes(b)
  }
}

///|
pub fn prop_value_to_ret(v : @UiHostCore.HostPropValue) -> @HostValue.HostRet {
  match v {
    Str(s) => Str(s)
    Num(n) => Number(n)
    Bool(b) => Bool(b)
    Bytes(b) => Bytes(b)
  }
}

///|
/// Narrow a component's typed result to the string-only `GuestUi::command`
/// surface. Non-scalar results are an explicit error (use `run_op`), never `""`.
pub fn ret_to_string(
  name : String,
  r : @HostValue.HostRet,
) -> Result[String, @HostValue.HostError] {
  match r {
    Str(s) => Ok(s)
    Number(n) => Ok(n.to_string())
    Int(i) => Ok(i.to_string())
    Bool(b) => Ok(b.to_string())
    Void | Undef | Null => Ok("")
    Numbers(_) | Bytes(_) | ExternalBytes(_) =>
      Err(
        @HostValue.HostError::bad_args(
          "command \{name}: non-scalar result, use run_op",
        ),
      )
  }
}

///|
pub fn lower_event(node : Int32, ev : @UiHostCore.HostEvent) -> GuestEvent {
  let (name, args) : (String, Array[@HostValue.HostArg]) = match ev {
    Press => ("press", [])
    PressIn => ("press_in", [])
    PressOut => ("press_out", [])
    Hover(b) => ("hover", [Bool(b)])
    Focus(b) => ("focus", [Bool(b)])
    Edit(s) => ("edit", [Str(s)])
    ChangeBool(b) => ("change", [Bool(b)])
    ChangeStr(s) => ("change", [Str(s)])
    ChangeNum(n) => ("change", [Number(n)])
    Dismiss => ("dismiss", [])
    KeyDown(k) => ("key_down", [Str(k)])
    Scroll(x, y) => ("scroll", [Number(x), Number(y)])
    Refresh => ("refresh", [])
    PointerDown(x, y, t) => ("pointer_down", [Number(x), Number(y), Number(t)])
    PointerMove(x, y, t) => ("pointer_move", [Number(x), Number(y), Number(t)])
    PointerUp(x, y, t) => ("pointer_up", [Number(x), Number(y), Number(t)])
    PointerCancel => ("pointer_cancel", [])
    Pan(phase, g) => {
      let p = match phase {
        Start => "start"
        Move => "move"
        End => "end"
        Cancel => "cancel"
      }
      (
        "pan",
        [
          Str(p),
          Number(g.dx),
          Number(g.dy),
          Number(g.vx),
          Number(g.vy),
          Number(g.active_touches.to_double()),
        ],
      )
    }
    Custom(name, args) => (name, args.map(from_prop_value))
  }
  { node, name, args, }
}
