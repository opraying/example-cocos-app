///|
/// Where a type appears; argument, result and field positions render
/// structured and optional types differently.
priv enum Pos {
  Arg
  Ret
  Data
}

///|
fn needs_parens(s : String) -> Bool {
  s.contains(" | ") || s.contains("=>")
}

///|
fn ts_type(
  ty : TypeDesc,
  pos : Pos,
  indent : String,
  types : ArrayView[NamedType],
) -> String {
  match ty {
    Void => "void"
    Str => "string"
    Int | Int53 | Num => "number"
    Bool => "boolean"
    Bytes =>
      match pos {
        Arg => "ArrayBufferView | ArrayBuffer"
        _ => "Uint8Array"
      }
    BytesOrStr =>
      match pos {
        Arg => "ArrayBufferView | ArrayBuffer | string"
        _ => "Uint8Array | string"
      }
    Opt(inner) => {
      let t = ts_type(inner, pos, indent, types)
      match pos {
        Ret => t + " | null"
        _ => t + " | undefined"
      }
    }
    Enum(cases) =>
      if cases.is_empty() {
        "never"
      } else {
        cases.map(fn(c) { Json::string(c).stringify() }).join(" | ")
      }
    Record(fields) => inline_fields(fields, [], indent, types)
    List(item) => {
      let t = ts_type(item, Data, indent, types)
      let t = if needs_parens(t) { "(\{t})" } else { t }
      match pos {
        Arg => "readonly \{t}[]"
        _ => "\{t}[]"
      }
    }
    Tagged(tag, variants) =>
      variants
      .map(fn(v) {
        inline_fields(
          v.fields,
          [(tag, Json::string(v.tag).stringify())],
          indent,
          types,
        )
      })
      .join(" | ")
    Ref(name) =>
      match pos {
        Arg | Ret =>
          match resolve(Ref(name), types) {
            Ok(Json) => "string"
            Ok(_) => name
            Err(_) => "string"
          }
        _ => name
      }
    Json =>
      match pos {
        Data => "unknown"
        _ => "string"
      }
  }
}

///|
fn field_decl(
  f : Field,
  indent : String,
  types : ArrayView[NamedType],
) -> String {
  match f.ty {
    Opt(inner) => "\{f.name}?: \{ts_type(inner, Data, indent, types)}"
    ty => "\{f.name}: \{ts_type(ty, Data, indent, types)}"
  }
}

///|
fn inline_fields(
  fields : Array[Field],
  leading : Array[(String, String)],
  indent : String,
  types : ArrayView[NamedType],
) -> String {
  let parts : Array[String] = leading.map(fn(p) { "\{p.0}: \{p.1}" })
  for f in fields {
    parts.push(field_decl(f, indent, types))
  }
  if parts.is_empty() {
    "{}"
  } else {
    "{ " + parts.join("; ") + " }"
  }
}

///|
fn write_doc(sb : StringBuilder, indent : String, doc : String) -> Unit {
  if doc != "" {
    let safe = doc.replace_all(old="*/", new="*\\/")
    sb.write_string("\{indent}/** \{safe} */\n")
  }
}

///|
fn write_named(
  sb : StringBuilder,
  nt : NamedType,
  indent : String,
  types : ArrayView[NamedType],
) -> Unit {
  write_doc(sb, indent, nt.doc)
  match nt.ty {
    Record(fields) => {
      sb.write_string("\{indent}interface \{nt.name} {\n")
      for f in fields {
        write_doc(sb, indent + "  ", f.doc)
        sb.write_string("\{indent}  \{field_decl(f, indent + "  ", types)};\n")
      }
      sb.write_string("\{indent}}\n")
    }
    Tagged(tag, variants) => {
      sb.write_string("\{indent}type \{nt.name} =\n")
      for i, v in variants {
        write_doc(sb, indent + "  ", v.doc)
        let body = inline_fields(
          v.fields,
          [(tag, Json::string(v.tag).stringify())],
          indent + "  ",
          types,
        )
        let end = if i == variants.length() - 1 { ";" } else { "" }
        sb.write_string("\{indent}  | \{body}\{end}\n")
      }
    }
    ty =>
      sb.write_string(
        "\{indent}type \{nt.name} = \{ts_type(ty, Data, indent, types)};\n",
      )
  }
}

///|
fn ts_output_arg_type(ty : TypeDesc, types : ArrayView[NamedType]) -> String? {
  match ty {
    Bytes => Some("Uint8Array")
    Opt(inner) => ts_output_arg_type(inner, types)
    Ref(_) =>
      match resolve(ty, types) {
        Ok(resolved) => ts_output_arg_type(resolved, types)
        Err(_) => None
      }
    _ => None
  }
}

///|
fn is_int53_param(ty : TypeDesc, types : ArrayView[NamedType]) -> Bool {
  match ty {
    Int53 => true
    Opt(inner) => is_int53_param(inner, types)
    Ref(_) =>
      match resolve(ty, types) {
        Ok(resolved) => is_int53_param(resolved, types)
        Err(_) => false
      }
    _ => false
  }
}

///|
fn format_op_doc(
  op_doc : String,
  args : Array[(String, TypeDesc)],
  types : ArrayView[NamedType],
) -> String {
  let notes : Array[String] = []
  for a in args {
    if is_int53_param(a.1, types) {
      notes.push(
        "@param \{a.0} Safe 53-bit integer (non-negative for byte offsets/sizes).",
      )
    }
  }
  if notes.is_empty() {
    op_doc
  } else if op_doc == "" {
    notes.join(" ")
  } else {
    op_doc + " " + notes.join(" ")
  }
}

///|
fn ts_params(
  params : Array[(String, TypeDesc)],
  types : ArrayView[NamedType],
  variadic_tail~ : TypeDesc? = None,
  output_arg~ : Int32 = -1,
) -> String {
  // An optional parameter renders as `name?` only when every later one is
  // optional too.
  let mut trailing_opt = params.length()
  if variadic_tail is None {
    while trailing_opt > 0 && params[trailing_opt - 1].1 is Opt(_) {
      trailing_opt -= 1
    }
  }
  let parts : Array[String] = []
  for i, p in params {
    let (name, ty) = p
    let out_ty = if i == output_arg {
      ts_output_arg_type(ty, types)
    } else {
      None
    }
    match (ty, out_ty) {
      (Opt(_), Some(t)) if i >= trailing_opt => parts.push("\{name}?: \{t}")
      (Opt(_), Some(t)) => parts.push("\{name}: \{t} | undefined")
      (_, Some(t)) => parts.push("\{name}: \{t}")
      (Opt(inner), None) if i >= trailing_opt =>
        parts.push("\{name}?: \{ts_type(inner, Arg, "", types)}")
      (_, None) => parts.push("\{name}: \{ts_type(ty, Arg, "", types)}")
    }
  }
  if variadic_tail is Some(tail_ty) {
    let t = ts_type(tail_ty, Arg, "", types)
    let elem = if needs_parens(t) { "(\{t})" } else { t }
    parts.push("...rest: \{elem}[]")
  }
  parts.join(", ")
}

///|
fn payload_type_name(ev : EventSpec, types : ArrayView[NamedType]) -> String {
  match ev.payload {
    Ref(name) => name
    ty => ts_type(ty, Data, "  ", types)
  }
}

///|
/// Valid TypeScript namespace identifier for `ns`: simple names stay verbatim,
/// dotted reverse-DNS namespaces replace `.` with `__` so `"com.acme_ai"` and
/// `"com_acme.ai"` remain distinct.
pub fn ts_namespace_ident(ns : String) -> String {
  if !ns.contains(".") {
    return ns
  }
  let sb = StringBuilder()
  for c in ns {
    if c == '.' {
      sb.write_string("__")
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Property key for `HostCaps` (`tray` vs `"com.acme.camera_ai"`).
pub fn ts_host_prop_key(ns : String) -> String {
  if ns.contains(".") {
    Json::string(ns).stringify()
  } else {
    ns
  }
}

///|
/// Render the TypeScript declaration of one capability namespace from metadata.
pub fn render_namespace_dts(
  ns : String,
  doc : String,
  types : Array[NamedType],
  ops : Array[(String, Array[(String, TypeDesc)], TypeDesc, String, Bool)],
  events : Array[EventSpec],
  variadic_tails~ : Array[TypeDesc?] = [],
  output_args~ : Array[Int32] = [],
) -> String {
  let sb = StringBuilder()
  sb.write_string(
    "// Generated from the `\{ns}` CapTable (opraying/caps). Do not edit.\n\n",
  )
  if ns.contains(".") {
    sb.write_string(
      "// Bound at runtime as globalThis.__host[\{Json::string(ns).stringify()}]\n",
    )
  }
  write_doc(sb, "", doc)
  sb.write_string("export declare namespace \{ts_namespace_ident(ns)} {\n")
  for nt in types {
    write_named(sb, nt, "  ", types)
    sb.write_string("\n")
  }
  for i, op in ops {
    let (name, args, ret, op_doc, hidden) = op
    if hidden {
      continue
    }
    let tail_ty = if i < variadic_tails.length() {
      variadic_tails[i]
    } else {
      None
    }
    let out_arg = if i < output_args.length() { output_args[i] } else { -1 }
    write_doc(sb, "  ", format_op_doc(op_doc, args, types))
    sb.write_string(
      "  function \{name}(\{ts_params(args, types, variadic_tail=tail_ty, output_arg=out_arg)}): \{ts_type(ret, Ret, "  ", types)};\n",
    )
  }
  for ev in events {
    let ev_doc = if ev.doc == "" {
      "Subscribe to `\{ev.channel}` events; returns the unsubscribe function."
    } else {
      ev.doc + " Returns the unsubscribe function."
    }
    write_doc(sb, "  ", ev_doc)
    let payload = payload_type_name(ev, types)
    sb.write_string(
      "  function \{ev.helper_name()}(cb: (event: \{payload}) => void): () => void;\n",
    )
  }
  sb.write_string("}\n")
  sb.to_string()
}

///|
/// TypeScript declaration of the namespace: named types, one function per
/// op (hidden ops excluded) and one `on<Channel>Event(cb)` subscription
/// helper per event channel, returning its unsubscribe function.
pub fn[H] CapTable::to_dts(self : CapTable[H]) -> String {
  let op_meta = self.ops.map(fn(op) {
    (op.name, op.args, op.ret, op.doc, op.hidden)
  })
  let variadic_tails = self.ops.map(fn(op) { op.variadic_tail })
  let output_args = self.ops.map(fn(op) { op.output_arg })
  render_namespace_dts(
    self.ns,
    self.doc,
    self.types,
    op_meta,
    self.events,
    variadic_tails~,
    output_args~,
  )
}
