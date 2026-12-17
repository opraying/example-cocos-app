///|
/// Generic MoonBit `--target js` guest facade codegen from `CapTable` / `AnyMountedCap`.

///|
fn mbt_snake_case(s : String) -> String {
  let sb = StringBuilder()
  let mut prev_sep = true
  let mut prev_lower_or_digit = false
  for c in s {
    if c == '.' || c == '-' || c == '_' || c == ' ' {
      if !prev_sep {
        sb.write_char('_')
        prev_sep = true
      }
      prev_lower_or_digit = false
    } else if c >= 'A' && c <= 'Z' {
      if !prev_sep && prev_lower_or_digit {
        sb.write_char('_')
      }
      sb.write_char(Int32::unsafe_to_char(c.to_int() + 32))
      prev_sep = false
      prev_lower_or_digit = false
    } else {
      sb.write_char(c)
      prev_sep = false
      prev_lower_or_digit = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
    }
  }
  let out = sb.to_string()
  if out.has_suffix("_") {
    out.unsafe_substring(start=0, end=out.length() - 1)
  } else {
    out
  }
}

///|
/// Convert a capability namespace (e.g. `"com.acme.camera_ai"`) to a clean
/// MoonBit snake_case identifier prefix (using `__` between dotted segments).
pub fn mbt_ns_prefix(ns : String) -> String {
  if !ns.contains(".") {
    let s = mbt_snake_case(ns)
    return if s.is_empty() { "cap" } else { s }
  }
  let segs : Array[String] = []
  for seg in ns.split(".") {
    let s = mbt_snake_case(seg.to_owned())
    if !s.is_empty() {
      segs.push(s)
    }
  }
  if segs.is_empty() {
    "cap"
  } else {
    segs.join("__")
  }
}

///|
/// Compute a session-unique MoonBit namespace prefix for `ns`, disambiguating
/// case/separator collisions (e.g. `"appLinks"` vs `"app_links"`).
pub fn unique_mbt_ns_prefix(ns : String, used : Map[String, Bool]) -> String {
  unique_ident(mbt_ns_prefix(ns), used)
}

///|
let mbt_reserved_idents : Array[String] = [
  "as", "async", "break", "catch", "const", "continue", "declare", "defer", "derive",
  "else", "enum", "errdefer", "extern", "false", "fn", "fnalias", "for", "guard",
  "if", "impl", "import", "in", "init", "is", "let", "lexmatch", "loop", "main",
  "match", "mut", "noraise", "open", "priv", "pub", "raise", "readonly", "ref", "return",
  "self", "Self", "struct", "suberror", "test", "throw", "trait", "traitalias", "true",
  "try", "type", "typealias", "using", "virtual", "where", "while", "with",
]

///|
fn mbt_safe_ident(raw : String) -> String {
  let snake = mbt_snake_case(raw)
  let base = if snake.is_empty() { "arg" } else { snake }
  let prefixed = if base[0] >= '0' && base[0] <= '9' {
    "p_" + base
  } else {
    base
  }
  if mbt_reserved_idents.contains(prefixed) {
    prefixed + "_"
  } else {
    prefixed
  }
}

///|
fn unique_ident(candidate : String, used : Map[String, Bool]) -> String {
  if !used.contains(candidate) {
    used[candidate] = true
    return candidate
  }
  let mut n = 2
  while true {
    let cand = "\{candidate}_\{n}"
    if !used.contains(cand) {
      used[cand] = true
      return cand
    }
    n += 1
  }
  candidate
}

///|
fn write_mbt_doc(sb : StringBuilder, doc : String) -> Unit {
  if doc.is_empty() {
    return
  }
  let cleaned = doc.replace_all(old="\r\n", new="\n")
  for line in cleaned.split("\n") {
    sb.write_string("/// \{line}\n")
  }
}

///|
fn resolve_facade_type(ty : TypeDesc, types : ArrayView[NamedType]) -> TypeDesc {
  match resolve(ty, types) {
    Ok(resolved) => resolved
    Err(_) => Str
  }
}

///|
/// Flatten one `Opt` layer after resolving `Ref`s; nested `Opt(Opt(_))` collapses
/// to optional `String` (JSON text) so `T?` never appears in `extern "js" fn`.
fn unwrap_opt_type(
  ty : TypeDesc,
  types : ArrayView[NamedType],
) -> (Bool, TypeDesc) {
  match resolve_facade_type(ty, types) {
    Opt(inner) =>
      match resolve_facade_type(inner, types) {
        Opt(_) => (true, Str)
        other => (true, other)
      }
    other => (false, other)
  }
}

///|
fn mbt_nonopt_type(ty : TypeDesc) -> String {
  match ty {
    Void => "Unit"
    Bool => "Bool"
    Int => "Int32"
    Int53 | Num => "Double"
    Bytes | BytesOrStr => "Bytes"
    Opt(_) => "String"
    Str | Enum(_) | Record(_) | List(_) | Tagged(_, _) | Ref(_) | Json =>
      "String"
  }
}

///|
fn mbt_native_nonopt_type(ty : TypeDesc) -> String {
  match ty {
    Int53 => "Int64"
    Num => "Double"
    _ => mbt_nonopt_type(ty)
  }
}

///|
fn mbt_default_expr(ty : TypeDesc) -> String {
  match ty {
    Void => "()"
    Bool => "false"
    Int => "0"
    Int53 | Num => "0.0"
    Bytes | BytesOrStr => "b\"\""
    _ => "\"\""
  }
}

///|
fn js_copy_bytes_expr(expr : String) -> String {
  "(\{expr} instanceof Uint8Array ? ((\{expr}.byteOffset === 0 && \{expr}.byteLength === \{expr}.buffer.byteLength) ? \{expr} : new Uint8Array(\{expr})) : ArrayBuffer.isView(\{expr}) ? new Uint8Array(\{expr}.buffer.slice(\{expr}.byteOffset, \{expr}.byteOffset + \{expr}.byteLength)) : \{expr} instanceof ArrayBuffer ? new Uint8Array(\{expr}.slice(0)) : new Uint8Array(0))"
}

///|
fn needs_ret_normalize(ty : TypeDesc, types : ArrayView[NamedType]) -> Bool {
  ty is Bytes ||
  ty is BytesOrStr ||
  ty is Int ||
  ty is Bool ||
  ty is Json ||
  ty.is_structured(types~)
}

///|
fn js_normalize_ret(
  expr : String,
  ty : TypeDesc,
  types : ArrayView[NamedType],
) -> String {
  match ty {
    Bytes | BytesOrStr => js_copy_bytes_expr(expr)
    Int => "((\{expr}) | 0)"
    Bool => "Boolean(\{expr})"
    _ if ty.is_structured(types~) || ty is Json =>
      "(typeof (\{expr}) === \"string\" ? (\{expr}) : (JSON.stringify(\{expr}) ?? \"null\"))"
    _ => expr
  }
}

///|
fn has_any_opt(
  args : Array[(String, TypeDesc)],
  ret : TypeDesc,
  types : ArrayView[NamedType],
) -> Bool {
  if unwrap_opt_type(ret, types).0 {
    return true
  }
  for a in args {
    if unwrap_opt_type(a.1, types).0 {
      return true
    }
  }
  false
}

///|
/// Render a thin MoonBit `--target js` guest facade (for Mode 1 `.hbc` & Mode 2
/// `shermes -emit-c` guests) bound to `globalThis.__host[ns]`.
pub fn render_mbt_js_facade(
  ns : String,
  doc : String,
  types : Array[NamedType],
  ops : Array[(String, Array[(String, TypeDesc)], TypeDesc, String, Bool)],
  events : Array[EventSpec],
  zero_copy_input_bytes~ : Bool = false,
  variadic_tails~ : Array[TypeDesc?] = [],
  output_args~ : Array[Int32] = [],
  ns_prefix~ : String = "",
) -> String {
  let prefix = if ns_prefix.is_empty() { mbt_ns_prefix(ns) } else { ns_prefix }
  let ns_json = Json::string(ns).stringify()
  let used_fns : Map[String, Bool] = Map([])
  let sb = StringBuilder()
  sb.write_string(
    "// Generated from the `\{ns}` CapTable (opraying/caps). Do not edit.\n",
  )
  write_mbt_doc(sb, doc)
  for op_idx, op in ops {
    let (op_name, args, ret, op_doc, hidden) = op
    if hidden {
      continue
    }
    let tail_ty = if op_idx < variadic_tails.length() {
      variadic_tails[op_idx]
    } else {
      None
    }
    let out_arg = if op_idx < output_args.length() {
      output_args[op_idx]
    } else {
      -1
    }
    let op_ident = mbt_snake_case(op_name)
    let fn_name = unique_ident(
      "\{prefix}_\{if op_ident.is_empty() { "op" } else { op_ident }}",
      used_fns,
    )
    let op_json = Json::string(op_name).stringify()
    let err_lit = Json::string("capability not mounted: \{ns}.\{op_name}").stringify()
    let (ret_is_opt, ret_inner) = unwrap_opt_type(ret, types)
    let needs_wrapper = has_any_opt(args, ret, types)
    sb.write_string("\n///|\n")
    write_mbt_doc(sb, op_doc)
    let used_params : Map[String, Bool] = Map([])
    if !needs_wrapper {
      let sig_params : Array[String] = []
      let js_params : Array[String] = []
      let call_args : Array[String] = []
      for i, a in args {
        let (_, arg_ty) = unwrap_opt_type(a.1, types)
        let pname = unique_ident(mbt_safe_ident(a.0), used_params)
        let is_output = i == out_arg
        let mty = if is_output {
          "FixedArray[Byte]"
        } else {
          mbt_nonopt_type(arg_ty)
        }
        sig_params.push("\{pname} : \{mty}")
        let jp = "__p\{i}"
        js_params.push(jp)
        if is_output {
          call_args.push(jp)
        } else if arg_ty is Bytes || arg_ty is BytesOrStr {
          call_args.push(
            if zero_copy_input_bytes {
              jp
            } else {
              "new Uint8Array(\{jp})"
            },
          )
        } else {
          call_args.push(jp)
        }
      }
      if tail_ty is Some(raw_tail) {
        let (_, tail_inner) = unwrap_opt_type(raw_tail, types)
        let tail_mbt = mbt_nonopt_type(tail_inner)
        let rest_name = unique_ident("rest", used_params)
        sig_params.push("\{rest_name} : Array[\{tail_mbt}]")
        js_params.push("__rest")
        if tail_inner is Bytes || tail_inner is BytesOrStr {
          call_args.push(
            if zero_copy_input_bytes {
              "...__rest"
            } else {
              "...__rest.map((__b) => new Uint8Array(__b))"
            },
          )
        } else {
          call_args.push("...__rest")
        }
      }
      let ret_ty = mbt_nonopt_type(ret_inner)
      sb.write_string(
        "pub extern \"js\" fn \{fn_name}(\{sig_params.join(", ")}) -> \{ret_ty} =\n",
      )
      sb.write_string("  #| (\{js_params.join(", ")}) => {\n")
      sb.write_string(
        "  #|   const h = globalThis.__host && globalThis.__host[\{ns_json}];\n",
      )
      sb.write_string(
        "  #|   if (!h || typeof h[\{op_json}] !== \"function\") {\n",
      )
      sb.write_string("  #|     throw new Error(\{err_lit});\n")
      sb.write_string("  #|   }\n")
      let call_expr = if ret_inner.is_structured(types~) || ret_inner is Json {
        sb.write_string(
          "  #|   const __op = h[\{op_json}];\n  #|   const __fn = typeof __op.__raw === \"function\" ? __op.__raw : __op;\n",
        )
        let call_args_with_this = ["h"]
        call_args_with_this.append(call_args)
        "__fn.call(\{call_args_with_this.join(", ")})"
      } else {
        "h[\{op_json}](\{call_args.join(", ")})"
      }
      if ret_inner is Void {
        sb.write_string("  #|   \{call_expr};\n")
      } else if needs_ret_normalize(ret_inner, types) {
        sb.write_string("  #|   const __r = \{call_expr};\n")
        sb.write_string(
          "  #|   return \{js_normalize_ret("__r", ret_inner, types)};\n",
        )
      } else {
        sb.write_string("  #|   return \{call_expr};\n")
      }
      sb.write_string("  #| }\n")
    } else {
      let ffi_name = unique_ident("__ffi_\{fn_name}", used_fns)
      let ffi_params : Array[String] = []
      let js_params : Array[String] = []
      let call_args : Array[String] = []
      let pub_params : Array[String] = []
      let wrapper_args : Array[String] = []
      for i, a in args {
        let (is_opt, inner_ty) = unwrap_opt_type(a.1, types)
        let pname = unique_ident(mbt_safe_ident(a.0), used_params)
        let is_output = i == out_arg
        let mty = if is_output {
          "FixedArray[Byte]"
        } else {
          mbt_nonopt_type(inner_ty)
        }
        if is_opt {
          let def_expr = if is_output {
            "FixedArray::make(0, b'\\x00')"
          } else {
            mbt_default_expr(inner_ty)
          }
          pub_params.push("\{pname} : \{mty}?")
          ffi_params.push("__has_p\{i} : Bool")
          ffi_params.push("__val_p\{i} : \{mty}")
          let jp_ok = "__p\{i}_ok"
          let jp_v = "__p\{i}_v"
          js_params.push(jp_ok)
          js_params.push(jp_v)
          if is_output {
            call_args.push("\{jp_ok} ? \{jp_v} : undefined")
          } else if inner_ty is Bytes || inner_ty is BytesOrStr {
            call_args.push(
              if zero_copy_input_bytes {
                "\{jp_ok} ? \{jp_v} : undefined"
              } else {
                "\{jp_ok} ? new Uint8Array(\{jp_v}) : undefined"
              },
            )
          } else {
            call_args.push("\{jp_ok} ? \{jp_v} : undefined")
          }
          wrapper_args.push("\{pname} is Some(_)")
          wrapper_args.push("\{pname}.unwrap_or(\{def_expr})")
        } else {
          pub_params.push("\{pname} : \{mty}")
          ffi_params.push("__val_p\{i} : \{mty}")
          let jp = "__p\{i}"
          js_params.push(jp)
          if is_output {
            call_args.push(jp)
          } else if inner_ty is Bytes || inner_ty is BytesOrStr {
            call_args.push(
              if zero_copy_input_bytes {
                jp
              } else {
                "new Uint8Array(\{jp})"
              },
            )
          } else {
            call_args.push(jp)
          }
          wrapper_args.push(pname)
        }
      }
      if tail_ty is Some(raw_tail) {
        let (_, tail_inner) = unwrap_opt_type(raw_tail, types)
        let tail_mbt = mbt_nonopt_type(tail_inner)
        let rest_name = unique_ident("rest", used_params)
        pub_params.push("\{rest_name} : Array[\{tail_mbt}]")
        ffi_params.push("__val_rest : Array[\{tail_mbt}]")
        js_params.push("__rest")
        wrapper_args.push(rest_name)
        if tail_inner is Bytes || tail_inner is BytesOrStr {
          call_args.push(
            if zero_copy_input_bytes {
              "...__rest"
            } else {
              "...__rest.map((__b) => new Uint8Array(__b))"
            },
          )
        } else {
          call_args.push("...__rest")
        }
      }
      let ret_inner_mbt = mbt_nonopt_type(ret_inner)
      let pub_ret = if ret_is_opt { "\{ret_inner_mbt}?" } else { ret_inner_mbt }
      let ffi_ret = if ret_is_opt { "Unit" } else { ret_inner_mbt }
      if ret_is_opt {
        ffi_params.push("__on_some : (\{ret_inner_mbt}) -> Unit")
        ffi_params.push("__on_none : () -> Unit")
        js_params.push("__on_some")
        js_params.push("__on_none")
      }
      sb.write_string(
        "extern \"js\" fn \{ffi_name}(\{ffi_params.join(", ")}) -> \{ffi_ret} =\n",
      )
      sb.write_string("  #| (\{js_params.join(", ")}) => {\n")
      sb.write_string(
        "  #|   const h = globalThis.__host && globalThis.__host[\{ns_json}];\n",
      )
      sb.write_string(
        "  #|   if (!h || typeof h[\{op_json}] !== \"function\") {\n",
      )
      sb.write_string("  #|     throw new Error(\{err_lit});\n")
      sb.write_string("  #|   }\n")
      let call_expr = if ret_inner.is_structured(types~) || ret_inner is Json {
        sb.write_string(
          "  #|   const __op = h[\{op_json}];\n  #|   const __fn = typeof __op.__raw === \"function\" ? __op.__raw : __op;\n",
        )
        let call_args_with_this = ["h"]
        call_args_with_this.append(call_args)
        "__fn.call(\{call_args_with_this.join(", ")})"
      } else {
        "h[\{op_json}](\{call_args.join(", ")})"
      }
      if ret_is_opt {
        sb.write_string("  #|   const __r = \{call_expr};\n")
        sb.write_string(
          "  #|   if (__r === null || __r === undefined) { __on_none(); return; }\n",
        )
        sb.write_string(
          "  #|   __on_some(\{js_normalize_ret("__r", ret_inner, types)});\n",
        )
      } else if ret_inner is Void {
        sb.write_string("  #|   \{call_expr};\n")
      } else if needs_ret_normalize(ret_inner, types) {
        sb.write_string("  #|   const __r = \{call_expr};\n")
        sb.write_string(
          "  #|   return \{js_normalize_ret("__r", ret_inner, types)};\n",
        )
      } else {
        sb.write_string("  #|   return \{call_expr};\n")
      }
      sb.write_string("  #| }\n\n")
      sb.write_string("///|\n")
      sb.write_string(
        "pub fn \{fn_name}(\{pub_params.join(", ")}) -> \{pub_ret} {\n",
      )
      if ret_is_opt {
        sb.write_string("  let __res : Ref[\{pub_ret}] = { val: None, }\n")
        let all_args = wrapper_args.copy()
        all_args.push("fn(v) { __res.val = Some(v) }")
        all_args.push("fn() { __res.val = None }")
        sb.write_string("  \{ffi_name}(\{all_args.join(", ")})\n")
        sb.write_string("  __res.val\n")
      } else {
        sb.write_string("  \{ffi_name}(\{wrapper_args.join(", ")})\n")
      }
      sb.write_string("}\n")
    }
  }
  for ev in events {
    let helper = ev.helper_name()
    let ch_ident = mbt_snake_case(ev.channel)
    let fn_name = unique_ident(
      "\{prefix}_on_\{if ch_ident.is_empty() { "event" } else { ch_ident }}_event",
      used_fns,
    )
    let helper_json = Json::string(helper).stringify()
    let err_lit = Json::string("capability not mounted: \{ns}.\{helper}").stringify()
    sb.write_string("\n///|\n")
    let ev_doc = if ev.doc == "" {
      "Subscribe to `\{ev.channel}` JSON event payloads; returns the unsubscribe function."
    } else {
      ev.doc + "\nReceives JSON-encoded event payload strings."
    }
    write_mbt_doc(sb, ev_doc)
    sb.write_string(
      "pub extern \"js\" fn \{fn_name}(cb : (String) -> Unit) -> () -> Unit =\n",
    )
    sb.write_string("  #| (cb) => {\n")
    sb.write_string(
      "  #|   const h = globalThis.__host && globalThis.__host[\{ns_json}];\n",
    )
    sb.write_string(
      "  #|   if (!h || typeof h[\{helper_json}] !== \"function\") {\n",
    )
    sb.write_string("  #|     throw new Error(\{err_lit});\n")
    sb.write_string("  #|   }\n")
    sb.write_string("  #|   return h[\{helper_json}]((ev) => {\n")
    sb.write_string("  #|     const __s = JSON.stringify(ev);\n")
    sb.write_string("  #|     cb(__s === undefined ? \"null\" : __s);\n")
    sb.write_string("  #|   });\n")
    sb.write_string("  #| }\n")
    let ch_batch_ident = mbt_snake_case(ev.channel)
    let batch_fn_name = unique_ident(
      "\{prefix}_on_\{if ch_batch_ident.is_empty() { "event" } else { ch_batch_ident }}_batch",
      used_fns,
    )
    sb.write_string("\n///|\n")
    write_mbt_doc(
      sb,
      "Subscribe to raw JSON-array batches of `\{ev.channel}` (zero JS JSON.parse round-trip via `__rawBatch` when hosted on Hermes).",
    )
    sb.write_string(
      "pub extern \"js\" fn \{batch_fn_name}(cb : (String) -> Unit) -> () -> Unit =\n",
    )
    sb.write_string("  #| (cb) => {\n")
    sb.write_string(
      "  #|   const h = globalThis.__host && globalThis.__host[\{ns_json}];\n",
    )
    sb.write_string(
      "  #|   if (!h || typeof h[\{helper_json}] !== \"function\") {\n",
    )
    sb.write_string("  #|     throw new Error(\{err_lit});\n")
    sb.write_string("  #|   }\n")
    sb.write_string("  #|   const __fn = h[\{helper_json}];\n")
    sb.write_string(
      "  #|   if (typeof __fn.__rawBatch === \"function\") return __fn.__rawBatch(cb);\n",
    )
    sb.write_string("  #|   return __fn((ev) => {\n")
    sb.write_string("  #|     const __s = JSON.stringify(ev);\n")
    sb.write_string(
      "  #|     cb(\"[\" + (__s === undefined ? \"null\" : __s) + \"]\");\n",
    )
    sb.write_string("  #|   });\n")
    sb.write_string("  #| }\n")
  }
  sb.to_string()
}

///|
/// Render a pure-MoonBit native facade (over `@CapSession.CapSession`) for a
/// capability table or schema, symmetric to `render_mbt_js_facade`.
fn native_arg_expr(ty : TypeDesc, expr : String) -> String {
  match ty {
    Bool => "@HostValue.HostArg::Bool(\{expr})"
    Int => "@HostValue.HostArg::Number(\{expr}.to_double())"
    Int53 => "@HostValue.HostArg::Number(\{expr}.to_double())"
    Num => "@HostValue.HostArg::Number(\{expr})"
    Bytes | BytesOrStr => "@HostValue.HostArg::Bytes(\{expr})"
    Void => "@HostValue.HostArg::Undef"
    _ => "@HostValue.HostArg::Str(\{expr})"
  }
}

///|
fn write_native_ret_decode(
  sb : StringBuilder,
  ns_json : String,
  op_name : String,
  ret_inner : TypeDesc,
  types : Array[NamedType],
  indent : String,
  wrap_some : Bool,
) -> Unit {
  let emit = fn(pat : String, val_expr : String) {
    let wrapped = if wrap_some {
      "Ok(Some(\{val_expr}))"
    } else {
      "Ok(\{val_expr})"
    }
    sb.write_string("\{indent}\{pat} => \{wrapped}\n")
  }
  let err_lit = Json::string("unexpected return type for \{ns_json}.\{op_name}").stringify()
  let bad_ret = "Err(@HostValue.HostError::internal(\{err_lit}))"
  match ret_inner {
    Void => emit("_", "()")
    Bool => {
      emit("Bool(__b)", "__b")
      emit("Number(__n)", "__n != 0.0")
      emit("Str(\"true\")", "true")
      emit("Str(\"false\")", "false")
      sb.write_string("\{indent}_ => \{bad_ret}\n")
    }
    Int => {
      emit("Int(__n)", "__n")
      emit("Number(__n)", "__n.to_int()")
      sb.write_string("\{indent}_ => \{bad_ret}\n")
    }
    Int53 => {
      emit("Number(__n)", "__n.to_int64()")
      emit("Int(__n)", "__n.to_int64()")
      sb.write_string("\{indent}_ => \{bad_ret}\n")
    }
    Num => {
      emit("Number(__n)", "__n")
      emit("Int(__n)", "__n.to_double()")
      sb.write_string("\{indent}_ => \{bad_ret}\n")
    }
    Bytes | BytesOrStr => {
      emit("Bytes(__b) | ExternalBytes(__b)", "__b")
      sb.write_string("\{indent}_ => \{bad_ret}\n")
    }
    _ if ret_inner.is_structured(types~) || ret_inner is Json => {
      emit("Str(__s)", "__s")
      emit("Null", "\"null\"")
      emit("Bool(__b)", "if __b { \"true\" } else { \"false\" }")
      emit("Int(__n)", "__n.to_string()")
      emit("Number(__n)", "__n.to_string()")
      sb.write_string("\{indent}_ => \{bad_ret}\n")
    }
    _ => {
      emit("Str(__s)", "__s")
      sb.write_string("\{indent}_ => \{bad_ret}\n")
    }
  }
}

///|
/// Render a pure-MoonBit native facade over `@CapSession.CapSession` for
/// direct MoonBit callers (calling `session.dispatch` / `session.subscribe_ns`).
pub fn render_mbt_native_facade(
  ns : String,
  doc : String,
  types : Array[NamedType],
  ops : Array[(String, Array[(String, TypeDesc)], TypeDesc, String, Bool)],
  events : Array[EventSpec],
  variadic_tails~ : Array[TypeDesc?] = [],
  output_args~ : Array[Int32] = [],
  ns_prefix~ : String = "",
) -> String {
  let prefix = if ns_prefix.is_empty() { mbt_ns_prefix(ns) } else { ns_prefix }
  let ns_json = Json::string(ns).stringify()
  let used_fns : Map[String, Bool] = Map([])
  let sb = StringBuilder()
  sb.write_string(
    "// Generated pure-MoonBit native facade from the `\{ns}` CapTable (opraying/caps). Do not edit.\n",
  )
  write_mbt_doc(sb, doc)
  for op_idx, op in ops {
    let (op_name, args, ret, op_doc, hidden) = op
    if hidden {
      continue
    }
    let tail_ty = if op_idx < variadic_tails.length() {
      variadic_tails[op_idx]
    } else {
      None
    }
    let out_arg = if op_idx < output_args.length() {
      output_args[op_idx]
    } else {
      -1
    }
    let op_ident = mbt_snake_case(op_name)
    let fn_name = unique_ident(
      "\{prefix}_\{if op_ident.is_empty() { "op" } else { op_ident }}",
      used_fns,
    )
    let op_json = Json::string(op_name).stringify()
    let (ret_is_opt, ret_inner) = unwrap_opt_type(ret, types)
    let ret_inner_mbt = mbt_native_nonopt_type(ret_inner)
    let ok_ret = if ret_is_opt { "\{ret_inner_mbt}?" } else { ret_inner_mbt }
    sb.write_string("\n///|\n")
    write_mbt_doc(sb, op_doc)
    let used_params : Map[String, Bool] = Map([])
    used_params["session"] = true
    let sig_params : Array[String] = ["session : @CapSession.CapSession"]
    let arg_names : Array[String] = []
    let arg_infos : Array[(Bool, TypeDesc, Bool)] = []
    let mut out_param_name : String? = None
    let mut out_param_opt = false
    for i, a in args {
      let (is_opt, inner_ty) = unwrap_opt_type(a.1, types)
      let pname = unique_ident(mbt_safe_ident(a.0), used_params)
      let is_output = i == out_arg
      let base_mty = if is_output {
        "FixedArray[Byte]"
      } else {
        mbt_native_nonopt_type(inner_ty)
      }
      let mty = if is_opt { "\{base_mty}?" } else { base_mty }
      sig_params.push("\{pname} : \{mty}")
      arg_names.push(pname)
      arg_infos.push((is_opt, inner_ty, is_output))
      if is_output {
        out_param_name = Some(pname)
        out_param_opt = is_opt
      }
    }
    let mut rest_info : (String, TypeDesc)? = None
    if tail_ty is Some(raw_tail) {
      let (_, tail_inner) = unwrap_opt_type(raw_tail, types)
      let tail_mbt = mbt_native_nonopt_type(tail_inner)
      let rest_name = unique_ident("rest", used_params)
      sig_params.push("\{rest_name} : Array[\{tail_mbt}]")
      rest_info = Some((rest_name, tail_inner))
    }
    sb.write_string(
      "pub fn \{fn_name}(\{sig_params.join(", ")}) -> Result[\{ok_ret}, @HostValue.HostError] {\n",
    )
    sb.write_string("  let __args : Array[@HostValue.HostArg] = [\n")
    for i, pname in arg_names {
      let (is_opt, inner_ty, is_output) = arg_infos[i]
      if is_output {
        sb.write_string("    @HostValue.HostArg::Undef,\n")
      } else if is_opt {
        let some_expr = native_arg_expr(inner_ty, "__v")
        sb.write_string(
          "    match \{pname} {\n      Some(__v) => \{some_expr}\n      None => @HostValue.HostArg::Undef\n    },\n",
        )
      } else {
        sb.write_string("    \{native_arg_expr(inner_ty, pname)},\n")
      }
    }
    sb.write_string("  ]\n")
    if rest_info is Some((rest_name, tail_inner)) {
      let item_expr = native_arg_expr(tail_inner, "__item")
      sb.write_string(
        "  for __item in \{rest_name} {\n    __args.push(\{item_expr})\n  }\n",
      )
    }
    match out_param_name {
      Some(dest_name) =>
        if out_param_opt {
          sb.write_string(
            "  let __out_opt : @CapTable.OutputBuffer? = match \{dest_name} {\n",
          )
          sb.write_string("    Some(__d) =>\n")
          sb.write_string("      Some({\n")
          sb.write_string("        byte_length: fn() { Ok(__d.length()) },\n")
          sb.write_string("        write: fn(__data) {\n")
          sb.write_string("          if __data.length() > __d.length() {\n")
          sb.write_string(
            "            return Err(\"output buffer overflow\")\n",
          )
          sb.write_string("          }\n")
          sb.write_string(
            "          for __i = 0; __i < __data.length(); __i = __i + 1 {\n",
          )
          sb.write_string("            __d[__i] = __data[__i]\n")
          sb.write_string("          }\n")
          sb.write_string("          Ok(__data.length())\n")
          sb.write_string("        },\n")
          sb.write_string("      })\n")
          sb.write_string("    None => None\n")
          sb.write_string("  }\n")
          sb.write_string(
            "  match session.dispatch_with_output(\{ns_json}, \{op_json}, __args, __out_opt) {\n",
          )
        } else {
          sb.write_string("  let __out_buf : @CapTable.OutputBuffer = {\n")
          sb.write_string(
            "    byte_length: fn() { Ok(\{dest_name}.length()) },\n",
          )
          sb.write_string("    write: fn(__data) {\n")
          sb.write_string(
            "      if __data.length() > \{dest_name}.length() {\n",
          )
          sb.write_string("        return Err(\"output buffer overflow\")\n")
          sb.write_string("      }\n")
          sb.write_string(
            "      for __i = 0; __i < __data.length(); __i = __i + 1 {\n",
          )
          sb.write_string("        \{dest_name}[__i] = __data[__i]\n")
          sb.write_string("      }\n")
          sb.write_string("      Ok(__data.length())\n")
          sb.write_string("    },\n")
          sb.write_string("  }\n")
          sb.write_string(
            "  match session.dispatch_with_output(\{ns_json}, \{op_json}, __args, Some(__out_buf)) {\n",
          )
        }
      None =>
        sb.write_string(
          "  match session.dispatch(\{ns_json}, \{op_json}, __args) {\n",
        )
    }
    sb.write_string("    Err(__e) => Err(__e)\n")
    sb.write_string("    Ok(__ret) =>\n")
    sb.write_string("      match __ret {\n")
    if ret_is_opt {
      sb.write_string("        Undef | Null => Ok(None)\n")
      write_native_ret_decode(
        sb, ns, op_name, ret_inner, types, "        ", true,
      )
    } else {
      write_native_ret_decode(
        sb, ns, op_name, ret_inner, types, "        ", false,
      )
    }
    sb.write_string("      }\n")
    sb.write_string("  }\n")
    sb.write_string("}\n")
  }
  for ev in events {
    let ch_ident = mbt_snake_case(ev.channel)
    let fn_name = unique_ident(
      "\{prefix}_on_\{if ch_ident.is_empty() { "event" } else { ch_ident }}_event",
      used_fns,
    )
    let ch_json = Json::string(ev.channel).stringify()
    sb.write_string("\n///|\n")
    let ev_doc = if ev.doc == "" {
      "Subscribe to `\{ev.channel}` JSON event payloads; returns the unsubscribe function."
    } else {
      ev.doc + "\nReceives JSON-encoded event payload strings."
    }
    write_mbt_doc(sb, ev_doc)
    sb.write_string(
      "pub fn \{fn_name}(\n  session : @CapSession.CapSession,\n  cb : (String) -> Unit,\n  replay_backlog~ : Bool = true,\n) -> () -> Unit {\n",
    )
    sb.write_string(
      "  session.subscribe_ns(\{ns_json}, \{ch_json}, fn(__ev) { cb(__ev.stringify()) }, replay_backlog~)\n",
    )
    sb.write_string("}\n")
  }
  sb.to_string()
}

///|
/// Generate a MoonBit `--target js` guest facade for this capability table.
pub fn[H] CapTable::to_mbt_js_facade(
  self : CapTable[H],
  zero_copy_input_bytes~ : Bool = false,
  ns_prefix~ : String = "",
) -> String {
  let op_meta = self.ops.map(fn(op) {
    (op.name, op.args, op.ret, op.doc, op.hidden)
  })
  let variadic_tails = self.ops.map(fn(op) { op.variadic_tail })
  let output_args = self.ops.map(fn(op) { op.output_arg })
  render_mbt_js_facade(
    self.ns,
    self.doc,
    self.types,
    op_meta,
    self.events,
    zero_copy_input_bytes~,
    variadic_tails~,
    output_args~,
    ns_prefix~,
  )
}

///|
/// Generate a pure-MoonBit native facade over `@CapSession.CapSession` for
/// this capability table.
pub fn[H] CapTable::to_mbt_native_facade(
  self : CapTable[H],
  ns_prefix~ : String = "",
) -> String {
  let op_meta = self.ops.map(fn(op) {
    (op.name, op.args, op.ret, op.doc, op.hidden)
  })
  let variadic_tails = self.ops.map(fn(op) { op.variadic_tail })
  let output_args = self.ops.map(fn(op) { op.output_arg })
  render_mbt_native_facade(
    self.ns,
    self.doc,
    self.types,
    op_meta,
    self.events,
    variadic_tails~,
    output_args~,
    ns_prefix~,
  )
}
