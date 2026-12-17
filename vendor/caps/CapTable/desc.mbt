///|
/// Shape of one value crossing a capability boundary: an op argument, an op
/// result or an event payload.
///
/// Scalars travel as the matching `HostArg` / `HostRet`. Structured types
/// (`Record`, `List`, `Tagged`, `Ref`, `Json`) travel as JSON text: an
/// argument is a `Str` holding JSON (engines may stringify an object the
/// guest passed), a result is a `Str` holding JSON, an event payload is JSON.
#derive(Eq, Debug)
pub(all) enum TypeDesc {
  /// No value: an op result of `undefined`.
  Void
  Str
  /// A number with an integral value in the Int32 range.
  Int
  /// A number with an integral value in the JS safe integer range (`[-(2^53 - 1), 2^53 - 1]`).
  Int53
  Num
  Bool
  /// A byte buffer (`Uint8Array` / `ArrayBuffer`); not valid inside JSON.
  Bytes
  /// A byte buffer or UTF-8 string; not valid inside JSON.
  BytesOrStr
  /// Absent, `undefined` or `null`, or the inner type.
  Opt(TypeDesc)
  /// A string from a closed set (a TS string-literal union).
  Enum(Array[String])
  /// A JSON object with these fields; unknown fields are ignored.
  Record(Array[Field])
  List(TypeDesc)
  /// A tagged union: a JSON object whose `tag` field names the variant.
  Tagged(String, Array[Variant])
  /// A named type declared in `CapTable::types` (allows recursion).
  Ref(String)
  /// Any JSON value (JSON text on the wire).
  Json
}

///|
/// One field of a `Record` or `Tagged` variant. An `Opt` field may be
/// absent.
#derive(Eq, Debug)
pub(all) struct Field {
  name : String
  ty : TypeDesc
  doc : String
}

///|
pub fn Field::new(name : String, ty : TypeDesc, doc~ : String = "") -> Field {
  { name, ty, doc, }
}

///|
/// One variant of a `Tagged` union: the tag value and its payload fields.
#derive(Eq, Debug)
pub(all) struct Variant {
  tag : String
  fields : Array[Field]
  doc : String
}

///|
pub fn Variant::new(
  tag : String,
  fields : Array[Field],
  doc~ : String = "",
) -> Variant {
  { tag, fields, doc, }
}

///|
/// A named type of a table, referenced with `TypeDesc::Ref(name)` and
/// emitted once in the TypeScript declaration.
#derive(Eq, Debug)
pub(all) struct NamedType {
  name : String
  ty : TypeDesc
  doc : String
}

///|
pub fn NamedType::new(
  name : String,
  ty : TypeDesc,
  doc~ : String = "",
) -> NamedType {
  { name, ty, doc, }
}

///|
/// Short human name of a descriptor, for error messages.
pub fn TypeDesc::label(self : TypeDesc) -> String {
  match self {
    Void => "void"
    Str => "string"
    Int => "integer"
    Int53 => "safe integer"
    Num => "number"
    Bool => "boolean"
    Bytes => "bytes"
    BytesOrStr => "bytes or string"
    Opt(t) => "optional \{t.label()}"
    Enum(cases) => "one of " + cases.map(fn(c) { "\"\{c}\"" }).join(", ")
    Record(_) => "object"
    List(t) => "array of \{t.label()}"
    Tagged(tag, _) => "object tagged by '\{tag}'"
    Ref(name) => name
    Json => "JSON"
  }
}

///|
fn json_kind(j : Json) -> String {
  match j {
    Null => "null"
    True | False => "boolean"
    Number(_, ..) => "number"
    String(_) => "string"
    Array(_) => "array"
    Object(_) => "object"
  }
}

///|
/// Resolve `Ref` names recursively against a table's named types, guarding
/// against self/mutual reference cycles.
fn resolve(
  ty : TypeDesc,
  types : ArrayView[NamedType],
) -> Result[TypeDesc, String] {
  let seen : Array[String] = []
  let mut cur = ty
  while cur is Ref(name) {
    if seen.contains(name) {
      return Err("cyclic type reference \{name}")
    }
    seen.push(name)
    let mut found : TypeDesc? = None
    for nt in types {
      if nt.name == name {
        found = Some(nt.ty)
        break
      }
    }
    match found {
      Some(next) => cur = next
      None => return Err("unknown type \{name}")
    }
  }
  Ok(cur)
}

///|
/// Check that `json` matches `self`; `at` names the position for the
/// error message (for example `items[2].label`). `Ref` names resolve
/// against `types`.
pub fn TypeDesc::check_json(
  self : TypeDesc,
  json : Json,
  types~ : ArrayView[NamedType] = [],
  at~ : String = "value",
) -> Result[Unit, String] {
  let ty = match resolve(self, types) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let mismatch = fn() {
    Err("\{at}: expected \{self.label()}, got \{json_kind(json)}")
  }
  match (ty, json) {
    (Json, _) => Ok(())
    (Void, Null) => Ok(())
    (Str, String(_)) => Ok(())
    (Num, Number(_, ..)) => Ok(())
    (Int, Number(n, ..)) =>
      if is_int32(n) {
        Ok(())
      } else {
        Err("\{at}: expected integer, got \{n}")
      }
    (Int53, Number(n, ..)) =>
      if is_int53(n) {
        Ok(())
      } else {
        Err("\{at}: expected safe integer, got \{n}")
      }
    (Bool, True | False) => Ok(())
    (Opt(_), Null) => Ok(())
    (Opt(inner), _) => inner.check_json(json, types~, at~)
    (Enum(cases), String(s)) =>
      if cases.contains(s) {
        Ok(())
      } else {
        Err("\{at}: expected \{ty.label()}, got \"\{s}\"")
      }
    (List(item), Array(xs)) => {
      for i, x in xs {
        match item.check_json(x, types~, at="\{at}[\{i}]") {
          Ok(_) => ()
          err => return err
        }
      }
      Ok(())
    }
    (Record(fields), Object(obj)) => check_fields(fields, obj, types, at)
    (Tagged(tag, variants), Object(obj)) =>
      match obj.get(tag) {
        Some(String(t)) => {
          for v in variants {
            if v.tag == t {
              return check_fields(v.fields, obj, types, at)
            }
          }
          let names = variants.map(fn(v) { "\"\{v.tag}\"" }).join(", ")
          Err("\{at}.\{tag}: expected one of \{names}, got \"\{t}\"")
        }
        _ => Err("\{at}.\{tag}: missing or non-string tag")
      }
    _ => mismatch()
  }
}

///|
fn check_fields(
  fields : Array[Field],
  obj : Map[String, Json],
  types : ArrayView[NamedType],
  at : String,
) -> Result[Unit, String] {
  for f in fields {
    let path = "\{at}.\{f.name}"
    match obj.get(f.name) {
      None =>
        if !(f.ty is Opt(_)) {
          return Err("\{path}: missing required field")
        }
      Some(v) =>
        match f.ty.check_json(v, types~, at=path) {
          Ok(_) => ()
          err => return err
        }
    }
  }
  Ok(())
}

///|
/// Whether a value of this type travels as JSON text (`Record`, `List`,
/// `Tagged`, or a `Ref` / `Opt` of one). Engines use it to stringify
/// objects the guest passes for such arguments.
pub fn TypeDesc::is_structured(
  self : TypeDesc,
  types~ : ArrayView[NamedType] = [],
) -> Bool {
  match resolve(self, types) {
    Ok(Record(_) | List(_) | Tagged(_, _)) => true
    Ok(Opt(inner)) => inner.is_structured(types~)
    _ => false
  }
}

///|
/// Whether this type resolves to `Opt(_)`.
pub fn TypeDesc::is_opt(
  self : TypeDesc,
  types~ : ArrayView[NamedType] = [],
) -> Bool {
  resolve(self, types) is Ok(Opt(_))
}

///|
fn is_int32(n : Double) -> Bool {
  n == n.floor() && n >= -2147483648.0 && n <= 2147483647.0
}

///|
fn is_int53(n : Double) -> Bool {
  !n.is_nan() &&
  !n.is_inf() &&
  n == n.floor() &&
  n >= -9007199254740991.0 &&
  n <= 9007199254740991.0
}
