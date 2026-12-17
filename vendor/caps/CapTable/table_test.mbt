///|
priv struct Counter {
  mut n : Int32
  mut last : String
}

///|
fn sample_table() -> @CapTable.CapTable[Counter] {
  @CapTable.CapTable::new(
    "counter",
    doc="A test counter.",
    types=[
      @CapTable.NamedType::new(
        "Mode",
        Enum(["up", "down"]),
        doc="Counting direction.",
      ),
      @CapTable.NamedType::new(
        "Step",
        Record([
          @CapTable.Field::new("by", Int, doc="Amount."),
          @CapTable.Field::new("label", Opt(Str)),
          @CapTable.Field::new("children", Opt(List(Ref("Step")))),
        ]),
        doc="One step.",
      ),
      @CapTable.NamedType::new(
        "CounterEvent",
        Tagged("type", [
          @CapTable.Variant::new(
            "changed",
            [@CapTable.Field::new("value", Int)],
            doc="The value changed.",
          ),
          @CapTable.Variant::new("reset", []),
        ]),
      ),
    ],
    [
      @CapTable.OpSpec::new(
        "add",
        args=[("by", Int), ("note", Opt(Str))],
        ret=Int,
        doc="Add to the counter.",
        fn(c, args) {
          c.n += @CapTable.arg_int(args, 0)
          c.last = @CapTable.arg_opt_str(args, 1).unwrap_or("-")
          Ok(Int(c.n))
        },
      ),
      @CapTable.OpSpec::new(
        "steps",
        args=[("steps", List(Ref("Step"))), ("mode", Ref("Mode"))],
        ret=Bool,
        fn(c, args) {
          guard @CapTable.arg_json(args, 0) is Array(xs) else {
            return Err(@HostValue.HostError::internal("not an array"))
          }
          c.last = @HostValue.arg_str(args, 1)
          c.n += xs.length()
          Ok(Bool(true))
        },
      ),
      @CapTable.OpSpec::new(
        "flag",
        args=[("on", Bool), ("bytes", Opt(Bytes))],
        ret=Opt(Str),
        fn(_c, args) {
          Ok(
            Str(
              if @HostValue.arg_bool(args, 0) is Some(true) {
                "on"
              } else {
                "off"
              },
            ),
          )
        },
      ),
      @CapTable.OpSpec::new("pollEvents", ret=Json, hidden=true, fn(_c, _args) {
        Ok(Str("[]"))
      }),
    ],
    events=[
      @CapTable.EventSpec::new(
        "counter",
        Ref("CounterEvent"),
        poll_op=Some("pollEvents"),
        doc="Counter changes.",
      ),
      @CapTable.EventSpec::new(
        "deep_link",
        Record([@CapTable.Field::new("url", Str)]),
        kind=State,
      ),
    ],
  )
}

///|
test "names lists every op, hidden ones included" {
  assert_eq(sample_table().names().join(","), "add,steps,flag,pollEvents")
}

///|
test "dispatch validates then runs the handler" {
  let t = sample_table()
  let c : Counter = { n: 0, last: "", }
  assert_eq(t.dispatch(c, "add", [Number(2.0)]), Ok(Int(2)))
  assert_eq(c.last, "-")
  assert_eq(t.dispatch(c, "add", [Number(3.0), Str("x")]), Ok(Int(5)))
  assert_eq(c.last, "x")
  assert_eq(
    t.dispatch(c, "steps", [
      Str("[{\"by\":1},{\"by\":2,\"children\":[{\"by\":3}]}]"),
      Str("down"),
    ]),
    Ok(Bool(true)),
  )
  assert_eq(c.n, 7)
  assert_eq(c.last, "down")
}

///|
test "unknown op is unsupported_op" {
  let t = sample_table()
  let c : Counter = { n: 0, last: "", }
  match t.dispatch(c, "nope", []) {
    Err(e) => {
      assert_eq(e.code, UnsupportedOp)
      inspect(e, content="unsupported_op: unsupported op: counter.nope")
    }
    Ok(_) => fail("expected an error")
  }
}

///|
test "bad arity and types are bad_args with a clear message" {
  let t = sample_table()
  let c : Counter = { n: 0, last: "", }
  let msg = fn(op : String, args : Array[@HostValue.HostArg]) -> String {
    match t.dispatch(c, op, args) {
      Ok(r) => "ok \{r}"
      Err(e) => e.to_string()
    }
  }
  inspect(
    msg("add", []),
    content="bad_args: counter.add: argument 1 (by) expects integer, got undefined",
  )
  inspect(
    msg("add", [Number(1.5)]),
    content="bad_args: counter.add: argument 1 (by) expects integer, got 1.5",
  )
  inspect(
    msg("add", [Str("1")]),
    content="bad_args: counter.add: argument 1 (by) expects integer, got string",
  )
  inspect(
    msg("add", [Number(1.0), Str("a"), Null]),
    content="bad_args: counter.add: expects at most 2 argument(s), got 3",
  )
  inspect(
    msg("steps", [Str("{\"by\":1}"), Str("up")]),
    content="bad_args: counter.steps: argument 1 (steps) is not array of Step: value: expected array of Step, got object",
  )
  inspect(
    msg("steps", [
      Str("[{\"by\":1,\"children\":[{\"label\":\"x\"}]}]"),
      Str("up"),
    ]),
    content="bad_args: counter.steps: argument 1 (steps) is not array of Step: value[0].children[0].by: missing required field",
  )
  inspect(
    msg("steps", [Str("[1"), Str("up")]),
    content="bad_args: counter.steps: argument 1 (steps) expects array of Step as JSON, got invalid JSON",
  )
  inspect(
    msg("steps", [Str("[]"), Str("sideways")]),
    content=(
      #|bad_args: counter.steps: argument 2 (mode) expects one of "up", "down", got "sideways"
    ),
  )
  inspect(
    msg("flag", [Number(1.0), Str("x")]),
    content="bad_args: counter.flag: argument 2 (bytes) expects bytes, got string",
  )
  assert_eq(c.n, 0)
}

///|
test "legacy boolean spellings are normalized" {
  let t = sample_table()
  assert_eq(t.check_args("flag", [Str("false")]), Ok([Bool(false), Undef]))
  assert_eq(t.check_args("flag", [Number(1.0), Null]), Ok([Bool(true), Undef]))
  assert_eq(
    t.check_args("flag", [Bool(true), Bytes(b"\x01")]),
    Ok([Bool(true), Bytes(b"\x01")]),
  )
  assert_true(t.check_args("flag", [Str("yes")]) is Err(_))
}

///|
test "event payloads check against the channel descriptor" {
  let t = sample_table()
  assert_eq(
    t.check_payload("counter", { "type": "changed", "value": 3 }),
    Ok(()),
  )
  assert_eq(t.check_payload("counter", { "type": "reset" }), Ok(()))
  let err = fn(payload : Json) -> String {
    match t.check_payload("counter", payload) {
      Ok(_) => "ok"
      Err(e) => e
    }
  }
  inspect(
    err({ "type": "changed" }),
    content="counter.value: missing required field",
  )
  inspect(
    err({ "type": "boom" }),
    content=(
      #|counter.type: expected one of "changed", "reset", got "boom"
    ),
  )
  assert_true(t.check_payload("nope", Json::null()) is Err(_))
}

///|
test "helper names are on<Channel>Event" {
  let t = sample_table()
  assert_eq(t.events.map(fn(e) { e.helper_name() }), [
    "onCounterEvent", "onDeepLinkEvent",
  ])
}

///|
test "to_dts snapshot" {
  inspect(
    sample_table().to_dts(),
    content=(
      #|// Generated from the `counter` CapTable (opraying/caps). Do not edit.
      #|
      #|/** A test counter. */
      #|export declare namespace counter {
      #|  /** Counting direction. */
      #|  type Mode = "up" | "down";
      #|
      #|  /** One step. */
      #|  interface Step {
      #|    /** Amount. */
      #|    by: number;
      #|    label?: string;
      #|    children?: Step[];
      #|  }
      #|
      #|  type CounterEvent =
      #|    /** The value changed. */
      #|    | { type: "changed"; value: number }
      #|    | { type: "reset" };
      #|
      #|  /** Add to the counter. */
      #|  function add(by: number, note?: string): number;
      #|  function steps(steps: readonly Step[], mode: Mode): boolean;
      #|  function flag(on: boolean, bytes?: ArrayBufferView | ArrayBuffer): string | null;
      #|  /** Counter changes. Returns the unsubscribe function. */
      #|  function onCounterEvent(cb: (event: CounterEvent) => void): () => void;
      #|  /** Subscribe to `deep_link` events; returns the unsubscribe function. */
      #|  function onDeepLinkEvent(cb: (event: { url: string }) => void): () => void;
      #|}
      #|
    ),
  )
}

///|
test "is_structured follows refs and options" {
  let t = sample_table()
  let structured = t.ops.map(fn(op) {
    op.args.map(fn(a) { a.1.is_structured(types=t.types) })
  })
  assert_eq(structured, [[false, false], [true, false], [false, false], []])
  assert_true(@CapTable.TypeDesc::Opt(Ref("Step")).is_structured(types=t.types))
  assert_false(@CapTable.TypeDesc::Json.is_structured())
}

///|
test "validate_cap_ns accepts valid names and rejects malformed namespaces" {
  assert_true(@CapTable.validate_cap_ns("tray") is Ok(_))
  assert_true(@CapTable.validate_cap_ns("appLinks") is Ok(_))
  assert_true(@CapTable.validate_cap_ns("com.acme.camera_ai") is Ok(_))
  assert_true(@CapTable.validate_cap_ns("_internal.v2") is Ok(_))
  assert_true(@CapTable.validate_cap_ns("") is Err(_))
  assert_true(@CapTable.validate_cap_ns(".leading") is Err(_))
  assert_true(@CapTable.validate_cap_ns("trailing.") is Err(_))
  assert_true(@CapTable.validate_cap_ns("com..acme") is Err(_))
  assert_true(@CapTable.validate_cap_ns("com.123bad") is Err(_))
  assert_true(@CapTable.validate_cap_ns("com.acme-bad") is Err(_))
  assert_true(@CapTable.validate_cap_ns("com acme") is Err(_))
}

///|
test "multi-hop Ref resolution, cycle guard, and Ref-to-scalar dts/facade generation" {
  let t : @CapTable.CapTable[Counter] = @CapTable.CapTable::new(
    "com.acme.camera_ai",
    version="1.2.0",
    doc="Line 1\nLine 2 */",
    types=[
      @CapTable.NamedType::new("RawMs", Int),
      @CapTable.NamedType::new("FrameId", Ref("RawMs")),
      @CapTable.NamedType::new("CycleA", Ref("CycleB")),
      @CapTable.NamedType::new("CycleB", Ref("CycleA")),
    ],
    [
      @CapTable.OpSpec::new(
        "detectFrame",
        args=[("frame", Bytes), ("type", Opt(Str)), ("guard", Bool)],
        ret=Opt(Ref("FrameId")),
        doc="Detect frame\nsecond line",
        fn(_c, _args) { Ok(Int(1)) },
      ),
      @CapTable.OpSpec::new("onDetectionEvent", ret=Void, fn(_c, _args) {
        Ok(Void)
      }),
      @CapTable.OpSpec::new("legacyPoll", hidden=true, ret=Str, fn(_c, _args) {
        Ok(Str("[]"))
      }),
    ],
    events=[
      @CapTable.EventSpec::new(
        "detection",
        Record([@CapTable.Field::new("score", Num)]),
        survives_reload=true,
      ),
    ],
  )
  // Cycle guard catches cyclic Refs cleanly without stack overflow.
  assert_true(
    @CapTable.TypeDesc::Ref("CycleA").check_json(
      Json::string("x"),
      types=t.types,
    )
    is Err(_),
  )
  // Multi-hop Ref("FrameId") -> Ref("RawMs") -> Int resolves properly.
  assert_true(
    @CapTable.TypeDesc::Ref("FrameId").check_json(
      Json::number(10.0),
      types=t.types,
    )
    is Ok(_),
  )

  let dts = t.to_dts()
  assert_true(dts.contains("export declare namespace com__acme__camera_ai {"))
  assert_true(dts.contains("Line 2 *\\/"))
  assert_true(
    dts.contains(
      "detectFrame(frame: ArrayBufferView | ArrayBuffer, type: string | undefined, guard: boolean): FrameId | null;",
    ),
  )

  let facade = t.to_mbt_js_facade()
  assert_true(facade.contains("/// Detect frame\n/// second line\n"))
  assert_true(
    facade.contains("extern \"js\" fn __ffi_com__acme__camera_ai_detect_frame("),
  )
  assert_false(facade.contains("priv extern"))
  assert_true(
    facade.contains(
      "pub fn com__acme__camera_ai_detect_frame(frame : Bytes, type_ : String?, guard_ : Bool) -> Int32?",
    ),
  )
  assert_true(facade.contains("new Uint8Array(__p0)"))
  assert_true(facade.contains("((__r) | 0)"))
  // Method named `onDetectionEvent` and channel `detection` must not emit duplicate function names.
  assert_true(
    facade.contains(
      "pub extern \"js\" fn com__acme__camera_ai_on_detection_event_2(",
    ),
  )
  assert_false(facade.contains("legacyPoll"))
}

///|
test "to_dts and to_mbt_js_facade handle structured Record/List/Tagged/Ref returns while keeping Json as string" {
  let t : @CapTable.CapTable[Counter] = @CapTable.CapTable::new(
    "com.acme.vision",
    types=[
      @CapTable.NamedType::new(
        "Det",
        Record([@CapTable.Field::new("label", Str)]),
      ),
      @CapTable.NamedType::new("RawJson", Json),
    ],
    [
      @CapTable.OpSpec::new("detect", ret=List(Ref("Det")), fn(_c, _args) {
        Ok(Str("[]"))
      }),
      @CapTable.OpSpec::new(
        "summary",
        ret=Record([@CapTable.Field::new("ok", Bool)]),
        fn(_c, _args) { Ok(Str("{\"ok\":true}")) },
      ),
      @CapTable.OpSpec::new(
        "stateEvent",
        ret=Tagged("kind", [@CapTable.Variant::new("idle", [])]),
        fn(_c, _args) { Ok(Str("{\"kind\":\"idle\"}")) },
      ),
      @CapTable.OpSpec::new("lastDet", ret=Opt(Ref("Det")), fn(_c, _args) {
        Ok(Undef)
      }),
      @CapTable.OpSpec::new(
        "rawEcho",
        args=[("payload", Ref("RawJson"))],
        ret=Ref("RawJson"),
        fn(_c, args) { Ok(Str(@CapTable.arg_json(args, 0).stringify())) },
      ),
      @CapTable.OpSpec::new("rawInfo", ret=Ref("RawJson"), fn(_c, _args) {
        Ok(Str("{}"))
      }),
    ],
  )
  let dts = t.to_dts()
  assert_true(dts.contains("function detect(): Det[];"))
  assert_true(dts.contains("function summary(): { ok: boolean };"))
  assert_true(dts.contains("function stateEvent(): { kind: \"idle\" };"))
  assert_true(dts.contains("function lastDet(): Det | null;"))
  assert_true(dts.contains("function rawEcho(payload: string): string;"))
  assert_true(dts.contains("function rawInfo(): string;"))
  assert_true(
    @CapTable.TypeDesc::Ref("DetOptAlias").is_opt(types=[
      @CapTable.NamedType::new("DetOptAlias", Opt(Ref("Det"))),
    ]),
  )
  assert_false(@CapTable.TypeDesc::Ref("Det").is_opt(types=t.types))

  let facade = t.to_mbt_js_facade()
  assert_true(
    facade.contains(
      "typeof (__r) === \"string\" ? (__r) : (JSON.stringify(__r) ?? \"null\")",
    ),
  )
  assert_true(
    facade.contains("typeof __op.__raw === \"function\" ? __op.__raw : __op"),
  )

  let bytes_table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "bytes.test",
    [
      @CapTable.OpSpec::new("echoBytes", args=[("data", Bytes)], ret=Bytes, fn(
        _,
        args,
      ) {
        Ok(Bytes(@HostValue.arg_bytes(args, 0).unwrap_or(b"")))
      }),
    ],
    events=[@CapTable.EventSpec::new("frame", Str)],
  )
  let def_facade = bytes_table.to_mbt_js_facade()
  assert_true(def_facade.contains("h[\"echoBytes\"](new Uint8Array(__p0))"))
  assert_true(
    def_facade.contains(
      "__r instanceof Uint8Array ? ((__r.byteOffset === 0 && __r.byteLength === __r.buffer.byteLength) ? __r",
    ),
  )
  assert_true(def_facade.contains("bytes__test_on_frame_event"))
  assert_true(def_facade.contains("bytes__test_on_frame_batch"))
  assert_true(def_facade.contains("__fn.__rawBatch"))

  let zc_facade = bytes_table.to_mbt_js_facade(zero_copy_input_bytes=true)
  assert_true(zc_facade.contains("h[\"echoBytes\"](__p0)"))
  assert_false(zc_facade.contains("new Uint8Array(__p0)"))
}

///|
test "CapTable::op_index and dispatch_ordinal run O(1) and reject out-of-range ordinals" {
  let hits = Ref(0)
  let t : @CapTable.CapTable[Ref[Int32]] = @CapTable.CapTable::new("ord.test", [
    @CapTable.OpSpec::new("ping", ret=Str, fn(_, _) { Ok(Str("pong")) }),
    @CapTable.OpSpec::new("add", args=[("n", Int)], ret=Int, fn(h, args) {
      h.val += @CapTable.arg_int(args, 0)
      Ok(Int(h.val))
    }),
  ])
  assert_eq(t.op_index("ping"), Some(0))
  assert_eq(t.op_index("add"), Some(1))
  assert_eq(t.op_index("missing"), None)
  assert_eq(t.dispatch_ordinal(hits, 0, []), Ok(Str("pong")))
  assert_eq(t.dispatch_ordinal(hits, 1, [Number(7.0)]), Ok(Int(7)))
  assert_true(
    t.dispatch_ordinal(hits, -1, []) is Err({ code: UnsupportedOp, .. }),
  )
  assert_true(
    t.dispatch_ordinal(hits, 2, []) is Err({ code: UnsupportedOp, .. }),
  )
}

///|
test "TypeDesc::Int53 validates 53-bit safe integers without 32-bit facade truncation" {
  let t : @CapTable.CapTable[Ref[Int64]] = @CapTable.CapTable::new(
    "fs.offset",
    [
      @CapTable.OpSpec::new("seek", args=[("offset", Int53)], ret=Int53, fn(
        h,
        args,
      ) {
        let v = @CapTable.arg_int64(args, 0)
        h.val = v
        Ok(Number(v.to_double()))
      }),
    ],
  )
  let state : Ref[Int64] = Ref(0L)
  assert_eq(
    t.dispatch_ordinal(state, 0, [Number(9007199254740991.0)]),
    Ok(Number(9007199254740991.0)),
  )
  assert_eq(state.val, 9007199254740991L)
  assert_true(
    t.dispatch_ordinal(state, 0, [Number(9007199254740992.0)])
    is Err({ code: BadArgs, .. }),
  )
  assert_true(
    t.dispatch_ordinal(state, 0, [Number(1.5)]) is Err({ code: BadArgs, .. }),
  )
  let dts = t.to_dts()
  assert_true(dts.contains("function seek(offset: number): number;"))
  let facade = t.to_mbt_js_facade()
  assert_true(
    facade.contains(
      "pub extern \"js\" fn fs__offset_seek(offset : Double) -> Double",
    ),
  )
  assert_false(facade.contains("| 0"))
}

///|
test "TypeDesc::BytesOrStr and OpSpec::variadic_tail validate runtime args and emit dts/facade" {
  let t : @CapTable.CapTable[Ref[Int32]] = @CapTable.CapTable::new("var.test", [
    @CapTable.OpSpec::new("hash", args=[("input", Opt(BytesOrStr))], ret=Str, fn(
      _,
      args,
    ) {
      let len = match args.get(0) {
        Some(Bytes(b)) => b.length()
        Some(Str(s)) => s.length()
        _ => 0
      }
      Ok(Str("len:\{len}"))
    }),
    @CapTable.OpSpec::new(
      "query",
      args=[("sql", Str)],
      variadic_tail=Some(Bytes),
      ret=Int,
      fn(c, args) {
        c.val = args.length() - 1
        Ok(Int(c.val))
      },
    ),
  ])
  let c = Ref(0)
  assert_eq(t.dispatch(c, "hash", [Bytes(b"abc")]), Ok(Str("len:3")))
  assert_eq(t.dispatch(c, "hash", [Str("hello")]), Ok(Str("len:5")))
  assert_eq(t.dispatch(c, "hash", []), Ok(Str("len:0")))
  assert_true(
    t.dispatch(c, "hash", [Number(42.0)]) is Err({ code: BadArgs, .. }),
  )

  assert_eq(t.dispatch(c, "query", [Str("SELECT 1")]), Ok(Int(0)))
  assert_eq(
    t.dispatch(c, "query", [Str("INSERT"), Bytes(b"\x01"), Bytes(b"\x02")]),
    Ok(Int(2)),
  )
  assert_true(
    t.dispatch(c, "query", [Str("INSERT"), Bytes(b"\x01"), Str("bad")])
    is Err({ code: BadArgs, .. }),
  )

  let dts = t.to_dts()
  assert_true(
    dts.contains(
      "function hash(input?: ArrayBufferView | ArrayBuffer | string): string;",
    ),
  )
  assert_true(
    dts.contains(
      "function query(sql: string, ...rest: (ArrayBufferView | ArrayBuffer)[]): number;",
    ),
  )
  let facade = t.to_mbt_js_facade()
  assert_true(
    facade.contains(
      "pub extern \"js\" fn var__test_query(sql : String, rest : Array[Bytes]) -> Int32",
    ),
  )
  assert_true(facade.contains("...__rest.map((__b) => new Uint8Array(__b))"))
  assert_false(@CapTable.EventSpec::new("tick", Str).raw_payload)
  assert_true(
    @CapTable.EventSpec::new("filePanel", Str, raw_payload=true).raw_payload,
  )
}

///|
test "CapTable caches validated Json parse and scopes OutputBuffer across dispatch_ordinal_with_output" {
  let out_storage = FixedArray::make(8, b'\x00')
  let out_buf : @CapTable.OutputBuffer = {
    byte_length: fn() { Ok(out_storage.length()) },
    write: fn(data) {
      if data.length() > out_storage.length() {
        return Err("output buffer overflow")
      }
      for i = 0; i < data.length(); i = i + 1 {
        out_storage[i] = data[i]
      }
      Ok(data.length())
    },
  }
  let json_k = fn(j : Json) {
    match j {
      Object(m) =>
        match m.get("k") {
          Some(String(v)) => v
          _ => "missing"
        }
      _ => "bad"
    }
  }
  let t : @CapTable.CapTable[Ref[Int32]] = @CapTable.CapTable::new("buf.test", [
    @CapTable.OpSpec::new(
      "echoJson",
      args=[("payload", Record([@CapTable.Field::new("k", Str)]))],
      variadic_tail=Some(Str),
      ret=Str,
      fn(_, args) {
        let main_k = json_k(@CapTable.arg_json(args, 0))
        let sub_k = json_k(@CapTable.arg_json(args[1:], 0))
        let local_args : Array[@HostValue.HostArg] = [
          Str("{\"k\":\"other\"}"),
          Undef,
        ]
        let local_k = json_k(@CapTable.arg_json(local_args[:], 0))
        Ok(Str("\{main_k}|\{sub_k}|\{local_k}"))
      },
    ),
    @CapTable.OpSpec::new(
      "fill",
      args=[("dest", Bytes)],
      ret=Int,
      output_arg=0,
      fn(_, _args) {
        match @CapTable.active_output_buffer() {
          Some(buf) =>
            match (buf.write)(b"hi!") {
              Ok(n) => Ok(Int(n))
              Err(e) => Err(@HostValue.HostError::bad_args(e))
            }
          None => Err(@HostValue.HostError::internal("missing output buffer"))
        }
      },
    ),
  ])
  let h = Ref(0)
  assert_eq(
    t.dispatch(h, "echoJson", [
      Str("{\"k\":\"reused\"}"),
      Str("{\"k\":\"tail\"}"),
    ]),
    Ok(Str("reused|tail|other")),
  )
  assert_true(t.check_args("fill", [Undef], has_output=true) is Ok(_))
  assert_true(
    t.check_args("fill", [Undef], has_output=false)
    is Err({ code: BadArgs, .. }),
  )
  assert_true(@CapTable.active_output_buffer() is None)
  assert_eq(
    t.dispatch_ordinal_with_output(h, 1, [Undef], Some(out_buf)),
    Ok(Int(3)),
  )
  assert_eq(out_storage[0], b'h')
  assert_eq(out_storage[1], b'i')
  assert_eq(out_storage[2], b'!')
  assert_true(@CapTable.active_output_buffer() is None)
  assert_true(
    t.dispatch_ordinal_with_output(h, 1, [], Some(out_buf))
    is Err({ code: BadArgs, .. }),
  )
}

///|
test "render_mbt_js_facade emits mutable FixedArray[Byte] pass-through for output_arg" {
  let t : @CapTable.CapTable[Unit] = @CapTable.CapTable::new("out.facade", [
    @CapTable.OpSpec::new(
      "readIntoDirect",
      args=[("input", Bytes), ("dest", Bytes)],
      ret=Int,
      output_arg=1,
      fn(_, _args) { Ok(Int(0)) },
    ),
    @CapTable.OpSpec::new(
      "readIntoOpt",
      args=[("offset", Opt(Int53)), ("input", Bytes), ("dest", Bytes)],
      ret=Opt(Str),
      output_arg=2,
      fn(_, _args) { Ok(Str("{}")) },
    ),
  ])
  let facade = t.to_mbt_js_facade(zero_copy_input_bytes=false)
  assert_true(
    facade.contains(
      "pub extern \"js\" fn out__facade_read_into_direct(input : Bytes, dest : FixedArray[Byte]) -> Int32",
    ),
  )
  assert_true(
    facade.contains("h[\"readIntoDirect\"](new Uint8Array(__p0), __p1)"),
  )
  assert_false(
    facade.contains(
      "h[\"readIntoDirect\"](new Uint8Array(__p0), new Uint8Array(__p1))",
    ),
  )
  assert_true(
    facade.contains(
      "pub fn out__facade_read_into_opt(offset : Double?, input : Bytes, dest : FixedArray[Byte]) -> String?",
    ),
  )
  assert_true(
    facade.contains(
      "h[\"readIntoOpt\"](__p0_ok ? __p0_v : undefined, new Uint8Array(__p1), __p2)",
    ),
  )
  assert_false(facade.contains("new Uint8Array(__p2)"))
}

///|
test "CapTable::to_mbt_native_facade emits pure-MoonBit CapSession wrappers for ops, Opt, Int53, output_arg, variadic_tail, and events" {
  let t : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "com.acme.native",
    doc="Native facade probe",
    [
      @CapTable.OpSpec::new(
        "ping",
        doc="Ping host",
        args=[("session", Str)],
        ret=Str,
        fn(_, _) { Ok(Str("pong")) },
      ),
      @CapTable.OpSpec::new(
        "seekRead",
        args=[("offset", Int53), ("note", Opt(Str)), ("dest", Bytes)],
        ret=Opt(Int),
        output_arg=2,
        fn(_, _) { Ok(Int(4)) },
      ),
      @CapTable.OpSpec::new(
        "appendAll",
        args=[("tag", Str)],
        variadic_tail=Some(BytesOrStr),
        ret=Void,
        fn(_, _) { Ok(Void) },
      ),
      @CapTable.OpSpec::new("legacyPoll", hidden=true, ret=Str, fn(_, _) {
        Ok(Str("[]"))
      }),
    ],
    events=[@CapTable.EventSpec::new("tick", Int)],
  )
  let facade = t.to_mbt_native_facade()
  assert_false(facade.contains("extern \"js\""))
  assert_false(facade.contains("legacyPoll"))
  // Parameter named `session` must not shadow `session : @CapSession.CapSession`.
  assert_true(
    facade.contains(
      "pub fn com__acme__native_ping(session : @CapSession.CapSession, session_2 : String) -> Result[String, @HostValue.HostError]",
    ),
  )
  assert_true(
    facade.contains("session.dispatch(\"com.acme.native\", \"ping\", __args)"),
  )
  assert_true(
    facade.contains(
      "pub fn com__acme__native_seek_read(session : @CapSession.CapSession, offset : Int64, note : String?, dest : FixedArray[Byte]) -> Result[Int32?, @HostValue.HostError]",
    ),
  )
  assert_true(facade.contains("@HostValue.HostArg::Number(offset.to_double())"))
  assert_true(
    facade.contains(
      "session.dispatch_with_output(\"com.acme.native\", \"seekRead\", __args, Some(__out_buf))",
    ),
  )
  assert_true(facade.contains("Undef | Null => Ok(None)"))
  assert_true(
    facade.contains(
      "pub fn com__acme__native_append_all(session : @CapSession.CapSession, tag : String, rest : Array[Bytes]) -> Result[Unit, @HostValue.HostError]",
    ),
  )
  assert_true(
    facade.contains(
      "pub fn com__acme__native_on_tick_event(\n  session : @CapSession.CapSession,\n  cb : (String) -> Unit,\n  replay_backlog~ : Bool = true,\n) -> () -> Unit",
    ),
  )
  assert_true(
    facade.contains("session.subscribe_ns(\"com.acme.native\", \"tick\""),
  )
}

///|
test "mbt_facade escapes reserved MoonBit idents, deduplicates case-variants, and narrows dts output_arg" {
  let t : @CapTable.CapTable[Unit] = @CapTable.CapTable::new("files.probe", [
    @CapTable.OpSpec::new(
      "readBytesInto",
      args=[
        ("true", Int),
        ("false", Bool),
        ("noraise", Str),
        ("lexmatch", Str),
        ("virtual", Str),
        ("declare", Str),
        ("self", Str),
        ("using", Str),
        ("offset", Int53),
        ("dest", Bytes),
      ],
      ret=Int,
      output_arg=9,
      fn(_, _) { Ok(Int(0)) },
    ),
    @CapTable.OpSpec::new("readFile", ret=Str, fn(_, _) { Ok(Str("")) }),
    @CapTable.OpSpec::new("read_file", ret=Str, fn(_, _) { Ok(Str("")) }),
  ])
  let native_facade = t.to_mbt_native_facade()
  for
    kw in [
      "true_", "false_", "noraise_", "lexmatch_", "virtual_", "declare_", "self_",
      "using_",
    ] {
    assert_true(native_facade.contains("\{kw} : "))
  }
  assert_true(native_facade.contains("offset : Int64"))
  assert_true(native_facade.contains("pub fn files__probe_read_file("))
  assert_true(native_facade.contains("pub fn files__probe_read_file_2("))
  let js_facade = t.to_mbt_js_facade()
  assert_true(
    js_facade.contains("pub extern \"js\" fn files__probe_read_file("),
  )
  assert_true(
    js_facade.contains("pub extern \"js\" fn files__probe_read_file_2("),
  )
  let dts = t.to_dts()
  assert_true(dts.contains("dest: Uint8Array): number;"))
  assert_false(dts.contains("dest: ArrayBufferView | ArrayBuffer"))
  assert_true(dts.contains("@param offset Safe 53-bit integer"))
}

///|
test "CapTable::to_mbt_native_facade maps Int53 to Int64 while keeping Num as Double and JS facade Int53 as Double" {
  let t : @CapTable.CapTable[Unit] = @CapTable.CapTable::new("num.probe", [
    @CapTable.OpSpec::new(
      "seek64",
      args=[("offset", Int53), ("optOffset", Opt(Int53)), ("scale", Num)],
      variadic_tail=Some(Int53),
      ret=Int53,
      fn(_, _) { Ok(Number(5_000_000_000.0)) },
    ),
    @CapTable.OpSpec::new(
      "optSeek64",
      args=[("offset", Opt(Int53))],
      ret=Opt(Int53),
      fn(_, _) { Ok(Null) },
    ),
    @CapTable.OpSpec::new("measure", args=[("x", Num)], ret=Num, fn(_, _) {
      Ok(Number(1.5))
    }),
  ])
  let native_facade = t.to_mbt_native_facade()
  assert_true(
    native_facade.contains(
      "pub fn num__probe_seek64(session : @CapSession.CapSession, offset : Int64, opt_offset : Int64?, scale : Double, rest : Array[Int64]) -> Result[Int64, @HostValue.HostError]",
    ),
  )
  assert_true(
    native_facade.contains("@HostValue.HostArg::Number(offset.to_double())"),
  )
  assert_true(
    native_facade.contains(
      "Some(__v) => @HostValue.HostArg::Number(__v.to_double())",
    ),
  )
  assert_true(native_facade.contains("@HostValue.HostArg::Number(scale)"))
  assert_true(
    native_facade.contains("@HostValue.HostArg::Number(__item.to_double())"),
  )
  assert_true(native_facade.contains("Number(__n) => Ok(__n.to_int64())"))
  assert_true(native_facade.contains("Int(__n) => Ok(__n.to_int64())"))
  assert_true(
    native_facade.contains(
      "pub fn num__probe_opt_seek64(session : @CapSession.CapSession, offset : Int64?) -> Result[Int64?, @HostValue.HostError]",
    ),
  )
  assert_true(native_facade.contains("Number(__n) => Ok(Some(__n.to_int64()))"))
  assert_true(native_facade.contains("Int(__n) => Ok(Some(__n.to_int64()))"))
  assert_true(
    native_facade.contains(
      "pub fn num__probe_measure(session : @CapSession.CapSession, x : Double) -> Result[Double, @HostValue.HostError]",
    ),
  )
  assert_true(native_facade.contains("Number(__n) => Ok(__n)"))
  assert_true(native_facade.contains("Int(__n) => Ok(__n.to_double())"))

  let js_facade = t.to_mbt_js_facade()
  assert_true(
    js_facade.contains(
      "pub fn num__probe_seek64(offset : Double, opt_offset : Double?, scale : Double, rest : Array[Double]) -> Double",
    ),
  )
  assert_true(
    js_facade.contains(
      "pub fn num__probe_opt_seek64(offset : Double?) -> Double?",
    ),
  )
}
