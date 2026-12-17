/// - **Overlay**: schema — Pure-MoonBit Model JSON structural diff, time-travel ring buffer, pause/resume, exclusion filters, and MountedTree causal Inspector.

///|
/// Structural JSON difference kind emitted by `diff_json`.
#derive(Eq, Debug)
pub(all) enum DiffKind {
  Added(Json)
  Removed(Json)
  Changed(Json, Json)
}

///|
pub impl Show for DiffKind with fn output(self, logger) {
  match self {
    Added(v) => {
      logger.write_string("Added(")
      logger.write_string(v.stringify())
      logger.write_string(")")
    }
    Removed(v) => {
      logger.write_string("Removed(")
      logger.write_string(v.stringify())
      logger.write_string(")")
    }
    Changed(before, after) => {
      logger.write_string("Changed(")
      logger.write_string(before.stringify())
      logger.write_string(" -> ")
      logger.write_string(after.stringify())
      logger.write_string(")")
    }
  }
}

///|
/// Single path-addressed entry in a JSON diff.
#derive(Eq, Debug)
pub struct DiffEntry {
  priv path_val : String
  priv kind_val : DiffKind
}

///|
/// Return the dotted/indexed JSON path of this diff entry.
pub fn DiffEntry::path(self : DiffEntry) -> String {
  self.path_val
}

///|
/// Return the `DiffKind` of this diff entry.
pub fn DiffEntry::kind(self : DiffEntry) -> DiffKind {
  self.kind_val
}

///|
fn join_path(prefix : String, key : String) -> String {
  if prefix == "" {
    key
  } else {
    prefix + "." + key
  }
}

///|
fn collect_diff(
  path : String,
  before : Json,
  after : Json,
  out : Array[DiffEntry],
) -> Unit {
  if before == after {
    return
  }
  match (before, after) {
    (Object(bm), Object(am)) => {
      let keys : Array[String] = []
      for k, _ in bm {
        keys.push(k)
      }
      for k, _ in am {
        if !bm.contains(k) {
          keys.push(k)
        }
      }
      keys.sort_by(fn(a, b) { a.lexical_compare(b) })
      for k in keys {
        let next_path = join_path(path, k)
        match (bm.get(k), am.get(k)) {
          (Some(bv), Some(av)) => collect_diff(next_path, bv, av, out)
          (Some(bv), None) =>
            out.push({ path_val: next_path, kind_val: Removed(bv), })
          (None, Some(av)) =>
            out.push({ path_val: next_path, kind_val: Added(av), })
          (None, None) => ()
        }
      }
    }
    (Array(ba), Array(aa)) => {
      let max_len = if ba.length() > aa.length() {
        ba.length()
      } else {
        aa.length()
      }
      for i in 0..<max_len {
        let next_path = path + "[\{i}]"
        if i >= ba.length() {
          out.push({ path_val: next_path, kind_val: Added(aa[i]), })
        } else if i >= aa.length() {
          out.push({ path_val: next_path, kind_val: Removed(ba[i]), })
        } else {
          collect_diff(next_path, ba[i], aa[i], out)
        }
      }
    }
    _ => out.push({ path_val: path, kind_val: Changed(before, after), })
  }
}

///|
/// Compute a deterministic structural diff between two `Json` snapshots.
pub fn diff_json(before : Json, after : Json) -> Array[DiffEntry] {
  let out : Array[DiffEntry] = []
  collect_diff("", before, after, out)
  out
}

///|
/// Component or subtree exclusion filter suppressing noisy components from DevTools history and logs.
#derive(Eq, Debug)
pub(all) enum Exclusion {
  ComponentName(String)
  PathExact(String)
  SubtreePrefix(String)
}

///|
/// Construct an `Exclusion` matching events from a component named `name`.
pub fn Exclusion::component_name(name : String) -> Exclusion {
  ComponentName(name)
}

///|
/// Construct an `Exclusion` matching events at exact instance `path`.
pub fn Exclusion::path_exact(path : String) -> Exclusion {
  PathExact(path)
}

///|
/// Construct an `Exclusion` matching events at or under instance path prefix `prefix`.
pub fn Exclusion::subtree_prefix(prefix : String) -> Exclusion {
  SubtreePrefix(prefix)
}

///|
/// Return whether this `Exclusion` matches an entry with `(path, detail)`.
pub fn Exclusion::matches(
  self : Exclusion,
  path : String,
  detail : String,
) -> Bool {
  match self {
    ComponentName(name) => detail == name
    PathExact(p) => path == p
    SubtreePrefix(prefix) =>
      path == prefix || path.has_prefix(prefix + "/") || path.has_prefix(prefix)
  }
}

///|
/// Recorded time-travel snapshot stored inside `Inspector`'s bounded ring buffer.
#derive(Eq, Debug)
pub(all) struct HistoryEntry {
  seq : Int32
  path : String
  kind : String
  detail : String
  snapshot : Json
}

///|
fn is_excluded(
  exclusions : Array[Exclusion],
  path : String,
  detail : String,
) -> Bool {
  for ex in exclusions {
    if ex.matches(path, detail) {
      return true
    }
  }
  false
}

///|
/// Pure-MoonBit DevTools inspector attached to a live `@Ui.MountedTree`,
/// providing structural diffs, causal logs, exclusion filters, pause/resume,
/// and a bounded time-travel history ring buffer over `Codec[Model]` JSON snapshots.
pub struct Inspector[Model, Msg] {
  priv tree : @Ui.MountedTree[Model, Msg]
  priv capacity : Int32
  priv history_buf : Array[HistoryEntry]
  priv exclusions : Array[Exclusion]
  priv paused_ref : Ref[Bool]
  priv scrubbing_ref : Ref[Bool]
  priv cursor_ref : Ref[Int32]
  priv next_seq_ref : Ref[Int32]
  priv detach_fn : () -> Unit
}

///|
/// Attach a DevTools `Inspector` to a mounted component tree with an optional ring-buffer `capacity`
/// and component/subtree `exclusions`. Captures an initial snapshot at index `0`.
pub fn[Model, Msg] Inspector::attach(
  tree : @Ui.MountedTree[Model, Msg],
  capacity~ : Int32 = 64,
  exclusions~ : ArrayView[Exclusion] = [],
) -> Inspector[Model, Msg] {
  let cap = if capacity < 1 { 1 } else { capacity }
  let history_buf : Array[HistoryEntry] = []
  let ex_arr : Array[Exclusion] = exclusions.to_owned()
  let paused_ref = Ref(false)
  let scrubbing_ref = Ref(false)
  let cursor_ref = Ref(0)
  let next_seq_ref = Ref(1)
  history_buf.push({
    seq: 0,
    path: "root",
    kind: "init",
    detail: "attach",
    snapshot: tree.export_state_json(),
  })
  let push_entry = fn(path : String, kind : String, detail : String) {
    if paused_ref.val || scrubbing_ref.val {
      return
    }
    if is_excluded(ex_arr, path, detail) {
      return
    }
    let seq = next_seq_ref.val
    next_seq_ref.val = seq + 1
    history_buf.push({
      seq,
      path,
      kind,
      detail,
      snapshot: tree.export_state_json(),
    })
    while history_buf.length() > cap {
      ignore(history_buf.remove(0))
    }
    cursor_ref.val = history_buf.length() - 1
  }
  let detach_fn = tree
    .runtime()
    .add_lifecycle_listener(fn(entry) {
      push_entry(entry.path, entry.kind, entry.detail)
    })
  {
    tree,
    capacity: cap,
    history_buf,
    exclusions: ex_arr,
    paused_ref,
    scrubbing_ref,
    cursor_ref,
    next_seq_ref,
    detach_fn,
  }
}

///|
/// Capture the current dehydrated JSON state snapshot (`models` + `"~query"`).
pub fn[Model, Msg] Inspector::snapshot_json(
  self : Inspector[Model, Msg],
) -> Json {
  self.tree.export_state_json()
}

///|
/// Compute the structural JSON diff between a `previous` snapshot and the current tree state.
pub fn[Model, Msg] Inspector::diff_since(
  self : Inspector[Model, Msg],
  previous : Json,
) -> Array[DiffEntry] {
  diff_json(previous, self.tree.export_state_json())
}

///|
/// Return a copy of all causal `MessageLogEntry` records on the underlying runtime.
pub fn[Model, Msg] Inspector::log_entries(
  self : Inspector[Model, Msg],
) -> Array[@Ui.MessageLogEntry] {
  self.tree.runtime().log_entries()
}

///|
/// Return causal `MessageLogEntry` records excluding entries matched by configured `Exclusion` filters.
pub fn[Model, Msg] Inspector::filtered_log_entries(
  self : Inspector[Model, Msg],
) -> Array[@Ui.MessageLogEntry] {
  let out : Array[@Ui.MessageLogEntry] = []
  for entry in self.tree.runtime().log_entries() {
    if !is_excluded(self.exclusions, entry.path, entry.detail) {
      out.push(entry)
    }
  }
  out
}

///|
/// Return the number of causal `MessageLogEntry` records observed so far.
pub fn[Model, Msg] Inspector::log_count(self : Inspector[Model, Msg]) -> Int32 {
  self.tree.runtime().log_count()
}

///|
/// Return the number of snapshots currently stored in the time-travel history ring buffer.
pub fn[Model, Msg] Inspector::history_len(
  self : Inspector[Model, Msg],
) -> Int32 {
  self.history_buf.length()
}

///|
/// Return the current time-travel cursor index within `0 ..< history_len()`.
pub fn[Model, Msg] Inspector::history_index(
  self : Inspector[Model, Msg],
) -> Int32 {
  self.cursor_ref.val
}

///|
/// Read the `HistoryEntry` at ring-buffer `index`, if in bounds.
pub fn[Model, Msg] Inspector::history_entry(
  self : Inspector[Model, Msg],
  index : Int32,
) -> HistoryEntry? {
  if index >= 0 && index < self.history_buf.length() {
    Some(self.history_buf[index])
  } else {
    None
  }
}

///|
/// Return a copy of all snapshots currently retained in the ring buffer.
pub fn[Model, Msg] Inspector::history(
  self : Inspector[Model, Msg],
) -> Array[HistoryEntry] {
  self.history_buf.copy()
}

///|
/// Append an explicit checkpoint snapshot to the history ring buffer (respecting `capacity`).
pub fn[Model, Msg] Inspector::record_snapshot(
  self : Inspector[Model, Msg],
  label~ : String = "manual",
) -> Unit {
  let seq = self.next_seq_ref.val
  self.next_seq_ref.val = seq + 1
  self.history_buf.push({
    seq,
    path: "root",
    kind: "manual",
    detail: label,
    snapshot: self.tree.export_state_json(),
  })
  while self.history_buf.length() > self.capacity {
    ignore(self.history_buf.remove(0))
  }
  self.cursor_ref.val = self.history_buf.length() - 1
}

///|
/// Time-travel the mounted tree back (or forward) to ring-buffer `index` using its `Codec[Model]` JSON snapshot.
/// Returns `true` when `index` is valid and the tree state was restored.
pub fn[Model, Msg] Inspector::scrub_to(
  self : Inspector[Model, Msg],
  index : Int32,
) -> Bool {
  if index < 0 || index >= self.history_buf.length() {
    return false
  }
  self.scrubbing_ref.val = true
  let ok = self.tree.restore_state_json(self.history_buf[index].snapshot)
  self.scrubbing_ref.val = false
  if ok {
    self.cursor_ref.val = index
  }
  ok
}

///|
/// Pause automatic history recording until `resume()` is called.
pub fn[Model, Msg] Inspector::pause(self : Inspector[Model, Msg]) -> Unit {
  self.paused_ref.val = true
}

///|
/// Resume automatic history recording after `pause()`.
pub fn[Model, Msg] Inspector::resume_(self : Inspector[Model, Msg]) -> Unit {
  self.paused_ref.val = false
}

///|
/// Return whether automatic history recording is currently paused.
pub fn[Model, Msg] Inspector::is_paused(self : Inspector[Model, Msg]) -> Bool {
  self.paused_ref.val
}

///|
/// Add a component or subtree `Exclusion` filter to this inspector.
pub fn[Model, Msg] Inspector::add_exclusion(
  self : Inspector[Model, Msg],
  exclusion : Exclusion,
) -> Unit {
  self.exclusions.push(exclusion)
}

///|
/// Detach this inspector from the mounted tree's lifecycle notifications.
pub fn[Model, Msg] Inspector::detach(self : Inspector[Model, Msg]) -> Unit {
  (self.detach_fn)()
}
