/// - **Overlay**: higher-order — Scoped layout-animation transition bookkeeping (`LayoutScope`, `LayoutScopeBook`, `layout_scope_split_frames`).

///|
/// Scoped layout-animation transition bookkeeping (`LayoutScope`, `LayoutScopeBook`).

///|
/// A queued scope: animate frames moved by `key` (or own-only).
#derive(Eq, Debug)
pub(all) struct LayoutScope {
  key : Int32
  /// Ancestors nearest-first; empty when `own_only`.
  ancestors : Array[Int32]
  transition : Int32
  own_only : Bool
}

///|
/// Collect ancestors of `key` until root (`NO_KEY` = -1 sentinel).
pub fn layout_scope_ancestors(
  key : Int32,
  parent_of : (Int32) -> Int32?,
  own_only~ : Bool,
) -> Array[Int32] {
  let out : Array[Int32] = []
  if own_only {
    return out
  }
  let mut k = parent_of(key)
  while true {
    match k {
      None => break
      Some(p) => {
        out.push(p)
        k = parent_of(p)
      }
    }
  }
  out
}

///|
/// Whether `scope`'s change moves frame of `key` (`moves`).
/// `resized` must be sorted ascending for binary search.
pub fn layout_scope_moves(
  scope : LayoutScope,
  key : Int32,
  parent_of : (Int32) -> Int32?,
  resized : ArrayView[Int32],
) -> Bool {
  fn resized_has(v : Int32) -> Bool {
    let n = resized.length()
    fn bs(lo : Int32, hi : Int32) -> Bool {
      if lo >= hi {
        false
      } else {
        let mid = (lo + hi) / 2
        let x = resized[mid]
        if x == v {
          true
        } else if x < v {
          bs(mid + 1, hi)
        } else {
          bs(lo, mid)
        }
      }
    }
    bs(0, n)
  }
  fn anc_has(p : Int32) -> Bool {
    for a in scope.ancestors {
      if a == p {
        return true
      }
    }
    false
  }
  let mut k = key
  let mut carried = true
  while true {
    if k == scope.key {
      return true
    }
    match parent_of(k) {
      None => return false
      Some(parent) => {
        if carried && anc_has(parent) {
          return true
        }
        carried = carried && resized_has(parent)
        k = parent
      }
    }
  }
  false
}

///|
/// Which transition (if any) should lead a Frame for `key`.
pub fn layout_scope_wanted(
  scopes : ArrayView[LayoutScope],
  key : Int32,
  parent_of : (Int32) -> Int32?,
  resized : ArrayView[Int32],
) -> Int32? {
  for s in scopes {
    if layout_scope_moves(s, key, parent_of, resized) {
      return Some(s.transition)
    }
  }
  None
}

///|
/// Pending scopes + resized keys for one commit.
pub(all) struct LayoutScopeBook {
  mut scoped : Array[(Int32, Int32, Bool)]
  mut resized : Array[Int32]
}

///|
/// `LayoutScopeBook::new` layout helper.
pub fn LayoutScopeBook::new() -> LayoutScopeBook {
  { scoped: [], resized: [], }
}

///|
/// `LayoutScopeBook::scope_layout` layout helper.
pub fn LayoutScopeBook::scope_layout(
  self : LayoutScopeBook,
  id : Int32,
  transition : Int32,
) -> Unit {
  self.scoped.push((id, transition, false))
}

///|
/// `LayoutScopeBook::scope_frame` layout helper.
pub fn LayoutScopeBook::scope_frame(
  self : LayoutScopeBook,
  id : Int32,
  transition : Int32,
) -> Unit {
  self.scoped.push((id, transition, true))
}

///|
/// `LayoutScopeBook::note_resized` layout helper.
pub fn LayoutScopeBook::note_resized(
  self : LayoutScopeBook,
  key : Int32,
  resized~ : Bool,
) -> Unit {
  if resized && self.scoped.length() > 0 {
    self.resized.push(key)
  }
}

///|
/// Take requested scopes resolved with ancestors; clear queues.
/// Caller skips if batch already has a root LayoutAnimation.
pub fn LayoutScopeBook::take_scopes(
  self : LayoutScopeBook,
  resolve_key : (Int32) -> Int32?,
  parent_of : (Int32) -> Int32?,
) -> (Array[LayoutScope], Array[Int32]) {
  let req = self.scoped
  self.scoped = []
  let resized = self.resized
  self.resized = []
  resized.sort()
  resized.dedup()
  let scopes : Array[LayoutScope] = []
  for item in req {
    let (id, transition, own) = item
    match resolve_key(id) {
      None => ()
      Some(key) => {
        let ancestors = layout_scope_ancestors(key, parent_of, own_only=own)
        scopes.push({ key, ancestors, transition, own_only: own, })
      }
    }
  }
  (scopes, resized)
}

///|
/// A mount-batch item for [`layout_scope_split_frames`] (Frame vs other).
#derive(Eq, Debug)
pub(all) enum ScopedItem {
  ScopedFrame(Int32)
  ScopedOther
}

///|
/// Split output: a leading LayoutAnimation, then the original item.
#derive(Eq, Debug)
pub(all) enum ScopedOut {
  ScopedLead(Int32?)
  ScopedKeep(ScopedItem)
}

///|
/// Lead each run of frames with the layout animation it takes
/// (`split_scoped_frames`). `already_has_root_anim` skips (root layout
/// animation already in the batch).
pub fn layout_scope_split_frames(
  items : ArrayView[ScopedItem],
  scopes : ArrayView[LayoutScope],
  parent_of : (Int32) -> Int32?,
  resized : ArrayView[Int32],
  already_has_root_anim~ : Bool,
) -> Array[ScopedOut] {
  if scopes.length() == 0 || already_has_root_anim {
    let out : Array[ScopedOut] = []
    for it in items {
      out.push(ScopedKeep(it))
    }
    return out
  }
  let out : Array[ScopedOut] = []
  let mut current : Int32? = None
  let mut started = false
  for it in items {
    match it {
      ScopedFrame(key) => {
        let wanted = layout_scope_wanted(scopes, key, parent_of, resized)
        if !started || wanted != current {
          out.push(ScopedLead(wanted))
          current = wanted
          started = true
        }
        out.push(ScopedKeep(it))
      }
      ScopedOther => out.push(ScopedKeep(it))
    }
  }
  out
}
