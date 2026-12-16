///|
test "layout_scope_ancestors own_only empty" {
  fn parent_of(k : Int32) -> Int32? {
    match k {
      5 => Some(3)
      3 => Some(1)
      _ => None
    }
  }
  assert_eq(layout_scope_ancestors(5, parent_of, own_only=true), [])
  assert_eq(layout_scope_ancestors(5, parent_of, own_only=false), [3, 1])
}

///|
test "layout_scope_moves subtree and carried sibling" {
  // tree: 1 → 2 → 5 (scope); 1 → 2 → 6 → 7; 1 → 3
  fn parent_of(k : Int32) -> Int32? {
    match k {
      5 | 6 => Some(2)
      7 => Some(6)
      2 | 3 => Some(1)
      _ => None
    }
  }
  let scope : LayoutScope = {
    key: 5,
    ancestors: [2, 1],
    transition: 9,
    own_only: false,
  }
  assert_eq(layout_scope_moves(scope, 5, parent_of, []), true)
  // direct child of ancestor: moved (sibling of scope)
  assert_eq(layout_scope_moves(scope, 6, parent_of, []), true)
  // deeper under sibling: needs resized chain
  assert_eq(layout_scope_moves(scope, 7, parent_of, []), false)
  assert_eq(layout_scope_moves(scope, 7, parent_of, [6]), true)
  // other child of root ancestor
  assert_eq(layout_scope_moves(scope, 3, parent_of, []), true)
}

///|
test "layout_scope_wanted picks first matching" {
  fn parent_of(k : Int32) -> Int32? {
    match k {
      5 => Some(1)
      _ => None
    }
  }
  let scopes : Array[LayoutScope] = [
    { key: 9, ancestors: [], transition: 1, own_only: true, },
    { key: 5, ancestors: [1], transition: 2, own_only: false, },
  ]
  assert_eq(layout_scope_wanted(scopes, 5, parent_of, []), Some(2))
  assert_eq(layout_scope_wanted(scopes, 8, parent_of, []), None)
}

///|
test "LayoutScopeBook take_scopes" {
  let b = LayoutScopeBook::new()
  b.scope_layout(50, 7)
  b.note_resized(2, resized=true)
  fn resolve(id : Int32) -> Int32? {
    Some(id / 10)
  }
  fn parent_of(k : Int32) -> Int32? {
    match k {
      5 => Some(2)
      2 => Some(1)
      _ => None
    }
  }
  let (scopes, resized) = b.take_scopes(resolve, parent_of)
  assert_eq(scopes.length(), 1)
  assert_eq(scopes[0].key, 5)
  assert_eq(scopes[0].ancestors, [2, 1])
  assert_eq(resized, [2])
  assert_eq(b.scoped.length(), 0)
}
