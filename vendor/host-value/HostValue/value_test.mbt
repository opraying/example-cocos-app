///|
test "HostErrorCode names round-trip" {
  for
    code in [
      @HostValue.HostErrorCode::UnsupportedOp,
      BadArgs,
      Denied,
      NotFound,
      Io,
      Closed,
      Internal,
    ] {
    assert_eq(@HostValue.HostErrorCode::from_name(code.name()), Some(code))
  }
  assert_eq(@HostValue.HostErrorCode::from_name("nope"), None)
}

///|
test "HostError display" {
  let e = @HostValue.HostError::unsupported_op("ui.fly")
  assert_eq(e.to_string(), "unsupported_op: unsupported op: ui.fly")
  assert_eq(e.code, UnsupportedOp)
}

///|
test "arg accessors" {
  let args : Array[@HostValue.HostArg] = [
    Str("a"),
    Number(2.0),
    Bool(true),
    Bytes(b"\x01"),
  ]
  assert_eq(@HostValue.arg_str(args[:], 0), "a")
  assert_eq(@HostValue.arg_str(args[:], 1), "")
  assert_eq(@HostValue.arg_number(args[:], 1), Some(2.0))
  assert_eq(@HostValue.arg_bool(args[:], 2), Some(true))
  assert_eq(@HostValue.arg_bytes(args[:], 3), Some(b"\x01"))
  assert_eq(@HostValue.arg_number(args[:], 9), None)
}

///|
test "HostRet show" {
  let r : @HostValue.HostRet = Numbers([1.0, 2.0])
  assert_eq(r.to_string(), "Numbers(len=2)")
  let x : @HostValue.HostRet = ExternalBytes(b"\x00\x01")
  assert_eq(x.to_string(), "ExternalBytes(len=2)")
}
