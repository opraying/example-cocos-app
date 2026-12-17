///|
/// `.jsbundle` Section 2 policy JSON parser, encoder, and `FileSandbox` hydrator
/// (`native+js` pure MoonBit contract).

///|
#derive(Eq)
pub(all) struct MountPolicySpec {
  name : String
  read : Bool
  write : Bool
  quota_bytes : Int64?
  allowed_prefixes : Array[String]
}

///|
pub fn MountPolicySpec::access_mode(
  self : MountPolicySpec,
) -> AccessMode raise SandboxError {
  if self.read && self.write {
    ReadWrite
  } else if self.read {
    ReadOnly
  } else if self.write {
    WriteOnly
  } else {
    raise AccessDenied("mount '\{self.name}' grants neither read nor write")
  }
}

///|
fn parse_bool_field(
  obj : Map[String, Json],
  key : String,
  default : Bool,
) -> Bool raise SandboxError {
  match obj.get(key) {
    None | Some(Null) => default
    Some(True) => true
    Some(False) => false
    _ => raise AccessDenied("invalid boolean field '\{key}' in mount policy")
  }
}

///|
fn parse_quota_field(obj : Map[String, Json]) -> Int64? raise SandboxError {
  let raw = match obj.get("quotaBytes") {
    Some(v) => Some(v)
    None => obj.get("quota_bytes")
  }
  match raw {
    None | Some(Null) => None
    Some(Number(n, ..)) => {
      if n < 0.0 {
        raise QuotaExceeded(n.to_int64(), 0L)
      }
      Some(n.to_int64())
    }
    _ => raise AccessDenied("invalid 'quotaBytes' in mount policy")
  }
}

///|
fn parse_prefixes_field(
  obj : Map[String, Json],
) -> Array[String] raise SandboxError {
  let raw = match obj.get("allowedPrefixes") {
    Some(v) => Some(v)
    None => obj.get("allowed_prefixes")
  }
  let out : Array[String] = []
  match raw {
    None | Some(Null) => out
    Some(Array(items)) => {
      for item in items {
        match item {
          String(s) => {
            let norm = normalize_sandbox_path(s)
            if norm != "" {
              out.push(norm)
            }
          }
          _ => raise AccessDenied("allowedPrefixes entries must be strings")
        }
      }
      out
    }
    _ => raise AccessDenied("allowedPrefixes must be an array")
  }
}

///|
fn parse_single_mount(
  name_in : String,
  obj : Map[String, Json],
) -> MountPolicySpec raise SandboxError {
  let name = normalize_sandbox_path(name_in)
  if name == "" {
    raise AccessDenied("mount name must be non-empty")
  }
  let read = parse_bool_field(obj, "read", false)
  let write = parse_bool_field(obj, "write", false)
  let quota_bytes = parse_quota_field(obj)
  let allowed_prefixes = parse_prefixes_field(obj)
  let spec : MountPolicySpec = {
    name,
    read,
    write,
    quota_bytes,
    allowed_prefixes,
  }
  ignore(spec.access_mode())
  spec
}

///|
/// Parse `.jsbundle` Section 2 policy JSON (`{"version":1,"mounts":[...]}` or
/// map form `{"mounts":{"appData":{...}}}`).
pub fn parse_policy_specs(
  json_text : String,
) -> Array[MountPolicySpec] raise SandboxError {
  let parsed = @json.parse(json_text) catch {
    _ => raise IoFailed("invalid sandbox policy JSON")
  }
  let root = match parsed {
    Object(m) => m
    _ => raise IoFailed("sandbox policy JSON root must be an object")
  }
  let mounts_val = match root.get("mounts") {
    Some(v) => v
    None => return []
  }
  let out : Array[MountPolicySpec] = []
  match mounts_val {
    Array(items) =>
      for item in items {
        match item {
          Object(m) => {
            let name = match m.get("name") {
              Some(String(s)) => s
              _ => raise AccessDenied("mount entry missing string 'name'")
            }
            out.push(parse_single_mount(name, m))
          }
          _ => raise AccessDenied("mount array item must be an object")
        }
      }
    Object(map) =>
      for k, v in map {
        match v {
          Object(m) => out.push(parse_single_mount(k, m))
          _ => raise AccessDenied("mount map entry '\{k}' must be an object")
        }
      }
    Null => ()
    _ => raise AccessDenied("'mounts' must be an array or object")
  }
  out
}

///|
/// Hydrate named `FileSandbox` instances from Section 2 policy JSON.
pub fn hydrate_policy_sandboxes(
  json_text : String,
  make_backend~ : (String) -> FsBackend = fn(_name) { mem_fs_backend() },
) -> Map[String, FileSandbox] raise SandboxError {
  let specs = parse_policy_specs(json_text)
  let sandboxes : Map[String, FileSandbox] = Map([])
  for spec in specs {
    let mode = spec.access_mode()
    let sb = FileSandbox::new(
      root_name=spec.name,
      mode~,
      quota_bytes=spec.quota_bytes,
      allowed_prefixes=spec.allowed_prefixes,
      backend=make_backend(spec.name),
    )
    sandboxes.set(spec.name, sb)
  }
  sandboxes
}

///|
/// Deterministically encode `MountPolicySpec` list to Section 2 JSON.
pub fn encode_policy_specs_json(specs : Array[MountPolicySpec]) -> String {
  let mount_objs : Array[Json] = []
  for spec in specs {
    let entry : Map[String, Json] = Map([])
    entry.set("name", Json::string(spec.name))
    entry.set("read", Json::boolean(spec.read))
    entry.set("write", Json::boolean(spec.write))
    match spec.quota_bytes {
      Some(q) => entry.set("quotaBytes", Json::number(q.to_double()))
      None => ()
    }
    let pfxs : Array[Json] = []
    for p in spec.allowed_prefixes {
      pfxs.push(Json::string(p))
    }
    entry.set("allowedPrefixes", Json::array(pfxs))
    mount_objs.push(Json::object(entry))
  }
  let root : Map[String, Json] = Map([])
  root.set("version", Json::number(1.0))
  root.set("mounts", Json::array(mount_objs))
  Json::object(root).stringify()
}
