///|
/// Host-provided mutable destination byte buffer for ops declaring `output_arg`.
/// `write(data)` MUST return `Err(...)` (writing 0 bytes) when `data.length()`
/// exceeds `byte_length()`, matching native engine JSI output buffer bounds.
pub(all) struct OutputBuffer {
  byte_length : () -> Result[Int32, String]
  write : (Bytes) -> Result[Int32, String]
}

///|
priv struct ActiveJsonCache {
  args_len : Int32
  raw_texts : Array[String?]
  parsed : Array[Json?]
}

///|
let active_output_buf : Ref[OutputBuffer?] = Ref(None)

///|
let active_parsed_json : Ref[ActiveJsonCache?] = Ref(None)

///|
/// Return the currently scoped `OutputBuffer` inside a `dispatch_ordinal_with_output` call.
pub fn active_output_buffer() -> OutputBuffer? {
  active_output_buf.val
}

///|
/// One op of a capability namespace: its typed signature and handler.
///
/// `dispatch` checks the guest arguments against `args` before calling
/// `handler`, so the handler reads them with the `arg_*` helpers without
/// re-validating. A `hidden` op is served but left out of the TypeScript
/// declaration (compatibility ops such as `pollEvents`).
pub(all) struct OpSpec[H] {
  name : String
  args : Array[(String, TypeDesc)]
  variadic_tail : TypeDesc?
  ret : TypeDesc
  doc : String
  hidden : Bool
  output_arg : Int32
  handler : (H, Array[@HostValue.HostArg]) -> Result[
    @HostValue.HostRet,
    @HostValue.HostError,
  ]
}

///|
pub fn[H] OpSpec::new(
  name : String,
  args~ : Array[(String, TypeDesc)] = [],
  variadic_tail~ : TypeDesc? = None,
  ret~ : TypeDesc = Void,
  doc~ : String = "",
  hidden~ : Bool = false,
  output_arg~ : Int32 = -1,
  handler : (H, Array[@HostValue.HostArg]) -> Result[
    @HostValue.HostRet,
    @HostValue.HostError,
  ],
) -> OpSpec[H] {
  if output_arg < -1 || output_arg >= args.length() {
    abort(
      "OpSpec::new(\{name}): output_arg \{output_arg} out of range for \{args.length()} args",
    )
  }
  if output_arg >= 0 {
    match args[output_arg].1 {
      Bytes => ()
      _ =>
        abort(
          "OpSpec::new(\{name}): output_arg \{output_arg} must have non-optional type Bytes",
        )
    }
  }
  { name, args, variadic_tail, ret, doc, hidden, output_arg, handler, }
}

///|
/// How a channel's events are delivered.
#derive(Eq, Debug)
pub(all) enum EventKind {
  /// Only the latest payload matters; undelivered older ones are dropped.
  State
  /// Every payload is delivered, in order.
  Stream
}

///|
/// One host-to-guest event channel of a capability.
///
/// - `payload`: the shape of one event (validated in tests and debug paths).
/// - `buffer`: how many undelivered events the engine keeps for the channel
///   while the guest has no listener; the oldest are dropped first.
/// - `survives_reload`: whether undelivered events are kept across a guest
///   reload (`false` drops them).
/// - `poll_op`: name of a compatibility pull op that returns the channel's
///   undelivered events as a JSON array (`None` when push only).
#derive(Eq, Debug)
pub(all) struct EventSpec {
  channel : String
  kind : EventKind
  payload : TypeDesc
  buffer : Int32
  survives_reload : Bool
  poll_op : String?
  /// When true, bridges emit string payloads verbatim without wrapping in a JSON-array batch.
  raw_payload : Bool
  doc : String
}

///|
pub fn EventSpec::new(
  channel : String,
  payload : TypeDesc,
  kind~ : EventKind = Stream,
  buffer~ : Int32 = 256,
  survives_reload~ : Bool = false,
  poll_op~ : String? = None,
  raw_payload~ : Bool = false,
  doc~ : String = "",
) -> EventSpec {
  {
    channel,
    kind,
    payload,
    buffer,
    survives_reload,
    poll_op,
    raw_payload,
    doc,
  }
}

///|
/// Name of the TypeScript subscription helper of a stream channel:
/// `on<Channel>Event` (`tray` -> `onTrayEvent`, `deep_link` ->
/// `onDeepLinkEvent`).
pub fn EventSpec::helper_name(self : EventSpec) -> String {
  "on" + pascal_case(self.channel) + "Event"
}

///|
fn is_ascii_alpha_or_underscore(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ascii_alnum_or_underscore(c : Char) -> Bool {
  is_ascii_alpha_or_underscore(c) || (c >= '0' && c <= '9')
}

///|
/// Validate a capability namespace (`"tray"` or reverse-DNS `"com.acme.camera_ai"`):
/// non-empty, dot-separated identifier segments `[A-Za-z_][A-Za-z0-9_]*`.
pub fn validate_cap_ns(ns : String) -> Result[Unit, String] {
  if ns.is_empty() {
    return Err("capability namespace must not be empty")
  }
  for seg in ns.split(".") {
    if seg.is_empty() {
      return Err("invalid capability namespace '\{ns}': empty segment")
    }
    let mut first = true
    for c in seg {
      if first {
        if !is_ascii_alpha_or_underscore(c) {
          return Err(
            "invalid capability namespace '\{ns}': segment '\{seg}' must start with ASCII letter or '_'",
          )
        }
        first = false
      } else if !is_ascii_alnum_or_underscore(c) {
        return Err(
          "invalid capability namespace '\{ns}': segment '\{seg}' contains unsupported character '\{c}'",
        )
      }
    }
  }
  Ok(())
}

///|
/// Declarative description of one capability namespace: its ops, events and
/// named types. Engines mount it generically; `to_dts` derives the guest
/// TypeScript declaration from the same data.
pub(all) struct CapTable[H] {
  ns : String
  version : String
  doc : String
  types : Array[NamedType]
  ops : Array[OpSpec[H]]
  events : Array[EventSpec]
}

///|
pub fn[H] CapTable::new(
  ns : String,
  ops : Array[OpSpec[H]],
  events~ : Array[EventSpec] = [],
  types~ : Array[NamedType] = [],
  doc~ : String = "",
  version~ : String = "0.1.0",
) -> CapTable[H] {
  { ns, version, doc, types, ops, events, }
}

///|
/// Every op name, in table order (hidden ops included: they are served).
pub fn[H] CapTable::names(self : CapTable[H]) -> Array[String] {
  self.ops.map(fn(op) { op.name })
}

///|
pub fn[H] CapTable::find(self : CapTable[H], op : String) -> OpSpec[H]? {
  for spec in self.ops {
    if spec.name == op {
      return Some(spec)
    }
  }
  None
}

///|
/// Return the zero-based table ordinal for op `op`, or `None` when absent.
pub fn[H] CapTable::op_index(self : CapTable[H], op : String) -> Int32? {
  for i = 0; i < self.ops.length(); i = i + 1 {
    if self.ops[i].name == op {
      return Some(i)
    }
  }
  None
}

///|
pub fn[H] CapTable::event(self : CapTable[H], channel : String) -> EventSpec? {
  for ev in self.events {
    if ev.channel == channel {
      return Some(ev)
    }
  }
  None
}

///|
/// Check `args` against op `op` and return them normalized: one entry per
/// declared argument (absent optional ones as `Undef`), legacy boolean
/// spellings (`1` / `0`, `"true"` / `"false"`) as `Bool`.
pub fn[H] CapTable::check_args(
  self : CapTable[H],
  op : String,
  args : Array[@HostValue.HostArg],
  has_output~ : Bool = false,
) -> Result[Array[@HostValue.HostArg], @HostValue.HostError] {
  match self.find(op) {
    Some(spec) =>
      match
        check_op_args(
          self.ns,
          spec.name,
          spec.args,
          spec.variadic_tail,
          args,
          self.types,
          output_arg=spec.output_arg,
          has_output~,
        ) {
        Ok((checked, _)) => Ok(checked)
        Err(e) => Err(e)
      }
    None => Err(@HostValue.HostError::unsupported_op("\{self.ns}.\{op}"))
  }
}

///|
/// Validate `args` and invoke `op` using an explicit helper shared with `dispatch_ordinal`.
fn[H] dispatch_spec(
  ns : String,
  spec : OpSpec[H],
  host : H,
  args : Array[@HostValue.HostArg],
  types : Array[NamedType],
  output~ : OutputBuffer? = None,
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  match
    check_op_args(
      ns,
      spec.name,
      spec.args,
      spec.variadic_tail,
      args,
      types,
      output_arg=spec.output_arg,
      has_output=output is Some(_),
    ) {
    Ok((checked, parsed)) => {
      let prev_json = active_parsed_json.val
      let prev_out = active_output_buf.val
      active_parsed_json.val = parsed
      active_output_buf.val = if spec.output_arg >= 0 { output } else { None }
      defer {
        active_parsed_json.val = prev_json
        active_output_buf.val = prev_out
      }
      (spec.handler)(host, checked)
    }
    Err(e) => Err(e)
  }
}

///|
/// Validate the arguments, then run the op's handler. An unknown op is
/// `unsupported_op`; bad arity or types are `bad_args`.
pub fn[H] CapTable::dispatch(
  self : CapTable[H],
  host : H,
  op : String,
  args : Array[@HostValue.HostArg],
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  match self.find(op) {
    Some(spec) => dispatch_spec(self.ns, spec, host, args, self.types)
    None => Err(@HostValue.HostError::unsupported_op("\{self.ns}.\{op}"))
  }
}

///|
/// O(1) ordinal-indexed dispatch into `self.ops[ord]`, avoiding linear op-name search.
pub fn[H] CapTable::dispatch_ordinal(
  self : CapTable[H],
  host : H,
  ord : Int32,
  args : Array[@HostValue.HostArg],
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  self.dispatch_ordinal_with_output(host, ord, args, None)
}

///|
/// O(1) ordinal-indexed dispatch with an optional mutable host output buffer
/// scoped to `active_output_buffer()` for ops declaring `output_arg >= 0`.
pub fn[H] CapTable::dispatch_ordinal_with_output(
  self : CapTable[H],
  host : H,
  ord : Int32,
  args : Array[@HostValue.HostArg],
  output : OutputBuffer?,
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  if ord < 0 || ord >= self.ops.length() {
    return Err(@HostValue.HostError::unsupported_op("\{self.ns}.#\{ord}"))
  }
  dispatch_spec(self.ns, self.ops[ord], host, args, self.types, output~)
}

///|
/// Check an event payload against its channel's descriptor.
pub fn[H] CapTable::check_payload(
  self : CapTable[H],
  channel : String,
  payload : Json,
) -> Result[Unit, String] {
  match self.event(channel) {
    Some(ev) => ev.payload.check_json(payload, types=self.types, at=channel)
    None => Err("unknown event channel \{self.ns}.\{channel}")
  }
}

///|
fn same_checked_arg_shape(
  a : @HostValue.HostArg,
  b : @HostValue.HostArg,
) -> Bool {
  match (a, b) {
    (Undef, Undef) | (Null, Null) => true
    (Bool(x), Bool(y)) => x == y
    (Number(x), Number(y)) => x == y
    (Str(_), Str(_)) | (Bytes(_), Bytes(_)) => true
    _ => false
  }
}

///|
fn check_op_args(
  ns : String,
  op : String,
  params : Array[(String, TypeDesc)],
  variadic_tail : TypeDesc?,
  args : Array[@HostValue.HostArg],
  types : Array[NamedType],
  output_arg~ : Int32 = -1,
  has_output~ : Bool = false,
) -> Result[(Array[@HostValue.HostArg], ActiveJsonCache?), @HostValue.HostError] {
  let n = params.length()
  if variadic_tail is None && args.length() > n {
    return Err(
      @HostValue.HostError::bad_args(
        "\{ns}.\{op}: expects at most \{n} argument(s), got \{args.length()}",
      ),
    )
  }
  if n == 0 && args.is_empty() {
    return Ok((args, None))
  }
  let mut copied : Array[@HostValue.HostArg]? = None
  let mut raw_slots : Array[String?]? = None
  let mut parsed_slots : Array[Json?]? = None
  let record_parsed = fn(idx : Int32, v : @HostValue.HostArg, pj : Json?) {
    if pj is Some(_) {
      let raw = match v {
        Str(s) => s
        _ => return
      }
      let (raws, slots) = match (raw_slots, parsed_slots) {
        (Some(r), Some(s)) => (r, s)
        _ => {
          let r : Array[String?] = []
          let s : Array[Json?] = []
          raw_slots = Some(r)
          parsed_slots = Some(s)
          (r, s)
        }
      }
      while slots.length() <= idx {
        raws.push(None)
        slots.push(None)
      }
      raws[idx] = Some(raw)
      slots[idx] = pj
    }
  }
  for i = 0; i < n; i = i + 1 {
    let (name, ty) = params[i]
    let arg = if i < args.length() { args[i] } else { Undef }
    if has_output && i == output_arg {
      if i >= args.length() {
        return Err(
          @HostValue.HostError::bad_args(
            "\{ns}.\{op}: argument \{i + 1} (\{name}) expects output buffer, got undefined",
          ),
        )
      }
      if copied is Some(out) {
        out.push(arg)
      }
      continue
    }
    match check_arg(ty, arg, types) {
      Ok((v, pj)) => {
        record_parsed(i, v, pj)
        match copied {
          Some(out) => out.push(v)
          None =>
            if i >= args.length() || !same_checked_arg_shape(v, arg) {
              let out : Array[@HostValue.HostArg] = []
              for j = 0; j < i; j = j + 1 {
                out.push(args[j])
              }
              out.push(v)
              copied = Some(out)
            }
        }
      }
      Err(why) =>
        return Err(
          @HostValue.HostError::bad_args(
            "\{ns}.\{op}: argument \{i + 1} (\{name}) \{why}",
          ),
        )
    }
  }
  if variadic_tail is Some(tail_ty) {
    for k = n; k < args.length(); k = k + 1 {
      let arg = args[k]
      match check_arg(tail_ty, arg, types) {
        Ok((v, pj)) => {
          record_parsed(k, v, pj)
          match copied {
            Some(out) => out.push(v)
            None =>
              if !same_checked_arg_shape(v, arg) {
                let out : Array[@HostValue.HostArg] = []
                for j = 0; j < k; j = j + 1 {
                  out.push(args[j])
                }
                out.push(v)
                copied = Some(out)
              }
          }
        }
        Err(why) =>
          return Err(
            @HostValue.HostError::bad_args(
              "\{ns}.\{op}: argument \{k + 1} (rest) \{why}",
            ),
          )
      }
    }
  }
  let final_args = match copied {
    Some(out) => out
    None => args
  }
  let cache = match (raw_slots, parsed_slots) {
    (Some(raws), Some(parsed)) =>
      Some({ args_len: final_args.length(), raw_texts: raws, parsed, })
    _ => None
  }
  Ok((final_args, cache))
}

///|
fn arg_kind(arg : @HostValue.HostArg) -> String {
  match arg {
    Undef => "undefined"
    Null => "null"
    Bool(_) => "boolean"
    Number(_) => "number"
    Str(_) => "string"
    Bytes(_) => "bytes"
  }
}

///|
fn check_arg(
  ty : TypeDesc,
  arg : @HostValue.HostArg,
  types : Array[NamedType],
) -> Result[(@HostValue.HostArg, Json?), String] {
  let resolved = match resolve(ty, types) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let expected = fn() { Err("expects \{ty.label()}, got \{arg_kind(arg)}") }
  match (resolved, arg) {
    (Opt(_), Undef | Null) => Ok((Undef, None))
    (Opt(inner), _) => check_arg(inner, arg, types)
    (Str, Str(_)) => Ok((arg, None))
    (Num, Number(_)) => Ok((arg, None))
    (Int, Number(n)) =>
      if is_int32(n) {
        Ok((arg, None))
      } else {
        Err("expects integer, got \{n}")
      }
    (Int53, Number(n)) =>
      if is_int53(n) {
        Ok((arg, None))
      } else {
        Err("expects safe integer, got \{n}")
      }
    (Bool, Bool(_)) => Ok((arg, None))
    // Legacy wire spellings of a boolean (string-only bridges, 0/1 flags).
    (Bool, Number(n)) => Ok((Bool(n != 0.0), None))
    (Bool, Str("true")) => Ok((Bool(true), None))
    (Bool, Str("false")) => Ok((Bool(false), None))
    (Bytes, Bytes(_)) => Ok((arg, None))
    (BytesOrStr, Bytes(_)) | (BytesOrStr, Str(_)) => Ok((arg, None))
    (Enum(cases), Str(s)) =>
      if cases.contains(s) {
        Ok((arg, None))
      } else {
        Err("expects \{resolved.label()}, got \"\{s}\"")
      }
    (Json | Record(_) | List(_) | Tagged(_, _), Str(text)) => {
      let parsed : Json = @json.parse(text) catch {
        _ => return Err("expects \{ty.label()} as JSON, got invalid JSON")
      }
      match resolved.check_json(parsed, types~, at="value") {
        Ok(_) => Ok((arg, Some(parsed)))
        Err(e) => Err("is not \{ty.label()}: \{e}")
      }
    }
    _ => expected()
  }
}

///|
/// The checked argument at `index` as an `Int` (0 when absent).
pub fn arg_int(args : ArrayView[@HostValue.HostArg], index : Int32) -> Int32 {
  match @HostValue.arg_number(args, index) {
    Some(n) => n.to_int()
    None => 0
  }
}

///|
/// The checked argument at `index` as an `Int64` (0L when absent).
pub fn arg_int64(args : ArrayView[@HostValue.HostArg], index : Int32) -> Int64 {
  match @HostValue.arg_number(args, index) {
    Some(n) => n.to_int64()
    None => 0L
  }
}

///|
/// The checked argument at `index` as a string, `None` when absent.
pub fn arg_opt_str(
  args : ArrayView[@HostValue.HostArg],
  index : Int32,
) -> String? {
  if index >= 0 && index < args.length() && args[index] is Str(s) {
    Some(s)
  } else {
    None
  }
}

///|
/// The checked structured argument at `index` (JSON text) parsed, `Null`
/// when absent.
pub fn arg_json(args : ArrayView[@HostValue.HostArg], index : Int32) -> Json {
  match arg_opt_str(args, index) {
    Some(text) => {
      if active_parsed_json.val is Some(cache) &&
        args.length() == cache.args_len &&
        index >= 0 &&
        index < cache.parsed.length() {
        if (cache.raw_texts[index], cache.parsed[index])
          is (Some(raw), Some(parsed)) &&
          physical_equal(text, raw) {
          return parsed
        }
      }
      @json.parse(text) catch {
        _ => Json::null()
      }
    }
    None => Json::null()
  }
}

///|
fn pascal_case(s : String) -> String {
  let sb = StringBuilder()
  let mut upper = true
  for c in s {
    if c == '_' || c == '-' || c == '.' || c == ' ' {
      upper = true
    } else if upper {
      sb.write_char(
        if c >= 'a' && c <= 'z' {
          Int32::unsafe_to_char(c.to_int() - 32)
        } else {
          c
        },
      )
      upper = false
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}
