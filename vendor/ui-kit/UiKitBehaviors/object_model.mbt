///|
/// Portable lazy JSON / `ObjectValue` / `ObjectNode` tree-flattening & filtering model
/// with `[Circular]` guard, budget truncation, `"… N more"` pagination, and path copy
/// (`supported_targets = "native+js"`, zero UI/devtools dependency).

///|
#derive(Eq, Debug)
pub(all) enum ValueKind {
  StrKind
  NumKind
  BoolKind
  NullKind
  ArrKind
  ObjKind
  LazyKind
}

///|
pub(all) enum ObjectValue {
  VStr(String)
  VNum(Double)
  VBool(Bool)
  VNull
  VArr(Array[ObjectValue])
  VObj(Array[(String, ObjectValue)])
  VLazy(
    id~ : String,
    kind~ : ValueKind,
    preview~ : String,
    children~ : Array[(String, ObjectValue)]?,
  )
}

///|
pub fn ObjectValue::kind(self : ObjectValue) -> ValueKind {
  match self {
    VStr(_) => StrKind
    VNum(_) => NumKind
    VBool(_) => BoolKind
    VNull => NullKind
    VArr(_) => ArrKind
    VObj(_) => ObjKind
    VLazy(kind~, ..) => kind
  }
}

///|
pub fn ObjectValue::from_json(j : Json) -> ObjectValue {
  match j {
    Null => VNull
    True => VBool(true)
    False => VBool(false)
    Number(n, ..) => VNum(n)
    String(s) => VStr(s)
    Array(items) => VArr(items.map(ObjectValue::from_json))
    Object(map) => {
      let out : Array[(String, ObjectValue)] = []
      map.each(fn(k, v) { out.push((k, ObjectValue::from_json(v))) })
      VObj(out)
    }
  }
}

///|
pub fn ObjectValue::from_json_string(
  raw : String,
) -> Result[ObjectValue, String] {
  let parsed = @json.parse(raw) catch { _ => return Err("invalid JSON") }
  Ok(ObjectValue::from_json(parsed))
}

///|
fn truncate_str(s : String, max_len : Int32) -> String {
  if s.length() <= max_len {
    s
  } else if max_len <= 1 {
    "…"
  } else {
    s[:max_len - 1].to_owned() + "…"
  }
}

///|
fn short_preview(val : ObjectValue) -> String {
  match val {
    VStr(s) => truncate_str("\"" + s + "\"", 40)
    VNum(n) => "\{n}"
    VBool(b) => if b { "true" } else { "false" }
    VNull => "null"
    VArr(items) => "Array(\{items.length()})"
    VObj(entries) => if entries.length() == 0 { "{}" } else { "{…}" }
    VLazy(preview~, ..) => truncate_str(preview, 40)
  }
}

///|
pub fn preview_value(val : ObjectValue, budget~ : Int32 = 80) -> String {
  match val {
    VLazy(preview~, ..) => truncate_str(preview, budget)
    VArr(items) => {
      let parts : Array[String] = []
      let mut used = 0
      for item in items {
        let txt = short_preview(item)
        if used + txt.length() > budget {
          parts.push("…")
          break
        }
        parts.push(txt)
        used += txt.length() + 2
      }
      "(\{items.length()}) [" + parts.join(", ") + "]"
    }
    VObj(entries) => {
      let parts : Array[String] = []
      let mut used = 0
      for kv in entries {
        let txt = "\{kv.0}: \{short_preview(kv.1)}"
        if used + txt.length() > budget {
          parts.push("…")
          break
        }
        parts.push(txt)
        used += txt.length() + 2
      }
      "{" + parts.join(", ") + "}"
    }
    _ => short_preview(val)
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ObjectRow {
  path : String
  depth : Int32
  key : String
  kind : ValueKind
  preview : String
  expandable : Bool
  expanded : Bool
  size : Int32
  more_count : Int32
  loading : Bool
  is_circular : Bool
}

///|
/// Hierarchical `ObjectNode` tree built from an `ObjectValue` with `[Circular]` guards.
#derive(Eq, Debug)
pub(all) struct ObjectNode {
  row : ObjectRow
  children : Array[ObjectNode]
}

///|
fn is_simple_ident(s : String) -> Bool {
  if s == "" {
    return false
  }
  let chars = s.to_array()
  let c0 = chars[0]
  if !((c0 >= 'a' && c0 <= 'z') || (c0 >= 'A' && c0 <= 'Z') || c0 == '_') {
    return false
  }
  for c in chars {
    if !((c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_') {
      return false
    }
  }
  true
}

///|
fn child_path(parent_path : String, key : String, is_arr : Bool) -> String {
  if is_arr {
    "\{parent_path}[\{key}]"
  } else if is_simple_ident(key) {
    "\{parent_path}.\{key}"
  } else {
    "\{parent_path}[\"\{key}\"]"
  }
}

///|
fn inspect_value_children(
  current : ObjectValue,
) -> (String?, Bool, Array[(String, ObjectValue)], Bool, Bool) {
  let mut lazy_id : String? = None
  let mut pending = false
  let mut entries : Array[(String, ObjectValue)] = []
  let mut is_arr = false
  let mut is_container = false
  match current {
    VArr(items) => {
      is_container = true
      is_arr = true
      for i in 0..<items.length() {
        entries.push(("\{i}", items[i]))
      }
    }
    VObj(kvs) => {
      is_container = true
      entries = kvs
    }
    VLazy(id~, kind~, children~, ..) => {
      lazy_id = Some(id)
      is_arr = kind == ArrKind
      match children {
        Some(ch) => {
          entries = ch
          is_container = ch.length() > 0
        }
        None => {
          pending = true
          is_container = true
        }
      }
    }
    _ => ()
  }
  (lazy_id, pending, entries, is_arr, is_container)
}

///|
/// Build an `ObjectNode` tree from `root` respecting `expanded` paths, `limit`, and cycles.
pub fn ObjectNode::build(
  root : ObjectValue,
  expanded : Map[String, Bool],
  limit~ : Int32 = 200,
) -> ObjectNode {
  let active_lazy : Map[String, Bool] = Map([])
  fn build_rec(
    current : ObjectValue,
    key : String,
    path : String,
    depth : Int32,
  ) -> ObjectNode {
    let (lazy_id, pending, entries, is_arr, is_container) = inspect_value_children(
      current,
    )
    let is_circular = match lazy_id {
      Some(lid) => active_lazy.contains(lid)
      None => false
    }
    let expandable = is_container &&
      !is_circular &&
      (pending || entries.length() > 0)
    let is_open = expandable && expanded.get(path).unwrap_or(false)
    let shown_preview = if is_circular {
      "[Circular]"
    } else {
      preview_value(current)
    }
    let row : ObjectRow = {
      path,
      depth,
      key,
      kind: current.kind(),
      preview: shown_preview,
      expandable,
      expanded: is_open,
      size: entries.length(),
      more_count: 0,
      loading: false,
      is_circular,
    }
    let children : Array[ObjectNode] = []
    if is_open {
      if pending {
        children.push({
          row: {
            path: path + ".__loading",
            depth: depth + 1,
            key: "",
            kind: NullKind,
            preview: "Loading…",
            expandable: false,
            expanded: false,
            size: 0,
            more_count: 0,
            loading: true,
            is_circular: false,
          },
          children: [],
        })
      } else {
        match lazy_id {
          Some(lid) => active_lazy.set(lid, true)
          None => ()
        }
        let shown_count = entries.length().min(limit.max(1))
        for i in 0..<shown_count {
          let (ck, cv) = entries[i]
          children.push(
            build_rec(cv, ck, child_path(path, ck, is_arr), depth + 1),
          )
        }
        if entries.length() > shown_count {
          let rem = entries.length() - shown_count
          children.push({
            row: {
              path: path + ".__more",
              depth: depth + 1,
              key: "",
              kind: NullKind,
              preview: "… \{rem} more",
              expandable: false,
              expanded: false,
              size: rem,
              more_count: rem,
              loading: false,
              is_circular: false,
            },
            children: [],
          })
        }
        match lazy_id {
          Some(lid) => active_lazy.remove(lid)
          None => ()
        }
      }
    }
    { row, children, }
  }
  build_rec(root, "", "$", 0)
}

///|
fn row_matches_query(r : ObjectRow, q_lower : String) -> Bool {
  r.key.to_lower().contains(q_lower) ||
  r.preview.to_lower().contains(q_lower) ||
  r.path.to_lower().contains(q_lower)
}

///|
/// Filter flattened `ObjectRow`s by `query`, keeping any row whose own content
/// matches OR that is an ancestor prefix of a matching descendant row.
pub fn filter_object_rows(
  rows : Array[ObjectRow],
  query : String,
) -> Array[ObjectRow] {
  let q = query.trim().to_owned().to_lower()
  if q == "" {
    return rows
  }
  let matched : Array[ObjectRow] = []
  for r in rows {
    if row_matches_query(r, q) {
      matched.push(r)
    }
  }
  if matched.length() == 0 {
    return []
  }
  rows.filter(fn(r) {
    if row_matches_query(r, q) {
      return true
    }
    let dot_pfx = r.path + "."
    let arr_pfx = r.path + "["
    matched.any(fn(m) {
      m.path == r.path ||
      m.path.has_prefix(dot_pfx) ||
      m.path.has_prefix(arr_pfx)
    })
  })
}

///|
/// Flatten an `ObjectValue` into expandable inspector rows with `[Circular]`
/// detection for cyclic `VLazy` handles, `limit` pagination, and optional `query` filter.
pub fn object_rows(
  root : ObjectValue,
  expanded : Map[String, Bool],
  limit~ : Int32 = 200,
  hide_root~ : Bool = false,
  query~ : String = "",
) -> Array[ObjectRow] {
  let rows : Array[ObjectRow] = []
  let active_lazy : Map[String, Bool] = Map([])
  fn visit(
    current : ObjectValue,
    key : String,
    path : String,
    depth : Int32,
    show : Bool,
  ) -> Unit {
    let (lazy_id, pending, entries, is_arr, is_container) = inspect_value_children(
      current,
    )
    let is_circular = match lazy_id {
      Some(lid) => active_lazy.contains(lid)
      None => false
    }
    let expandable = is_container &&
      !is_circular &&
      (pending || entries.length() > 0)
    let is_open = expandable && (!show || expanded.get(path).unwrap_or(false))
    let shown_preview = if is_circular {
      "[Circular]"
    } else {
      preview_value(current)
    }
    if show {
      rows.push({
        path,
        depth,
        key,
        kind: current.kind(),
        preview: shown_preview,
        expandable,
        expanded: is_open,
        size: entries.length(),
        more_count: 0,
        loading: false,
        is_circular,
      })
    }
    if !is_open {
      return
    }
    if pending {
      rows.push({
        path: path + ".__loading",
        depth: depth + 1,
        key: "",
        kind: NullKind,
        preview: "Loading…",
        expandable: false,
        expanded: false,
        size: 0,
        more_count: 0,
        loading: true,
        is_circular: false,
      })
      return
    }
    match lazy_id {
      Some(lid) => active_lazy.set(lid, true)
      None => ()
    }
    let shown_count = entries.length().min(limit.max(1))
    for i in 0..<shown_count {
      let (ck, cv) = entries[i]
      visit(
        cv,
        ck,
        child_path(path, ck, is_arr),
        if show {
          depth + 1
        } else {
          depth
        },
        true,
      )
    }
    if entries.length() > shown_count {
      let rem = entries.length() - shown_count
      rows.push({
        path: path + ".__more",
        depth: if show {
          depth + 1
        } else {
          depth
        },
        key: "",
        kind: NullKind,
        preview: "… \{rem} more",
        expandable: false,
        expanded: false,
        size: rem,
        more_count: rem,
        loading: false,
        is_circular: false,
      })
    }
    match lazy_id {
      Some(lid) => active_lazy.remove(lid)
      None => ()
    }
  }
  visit(root, "", "$", 0, !hide_root)
  filter_object_rows(rows, query)
}

///|
/// Return the canonical copyable path string for `row`.
pub fn copy_object_path(row : ObjectRow) -> String {
  row.path
}
