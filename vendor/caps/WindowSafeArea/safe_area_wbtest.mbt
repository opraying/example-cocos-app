///|
fn insets(t : Double, r : Double, b : Double, l : Double) -> Insets {
  { t, r, b, l, }
}

///|
test "named edge list drops the other sides" {
  let safe = insets(52.0, 8.0, 34.0, 87.0)
  assert_eq(inset_for_edges(None, safe), safe)
  assert_eq(
    inset_for_edges(Some(["top", "bottom"]), safe),
    insets(52.0, 0.0, 34.0, 0.0),
  )
  assert_eq(inset_for_edges(Some([]), safe), zero)
}

///|
test "parses axis utilities and the arbitrary scale" {
  let p = padding_from_class
  assert_eq(p(Some("pt-2 pr-3 pb-4 pl-1")), insets(8.0, 12.0, 16.0, 4.0))
  assert_eq(p(Some(" p-[10px] px-[-2.5] flex")), insets(10.0, -2.5, 10.0, -2.5))
  assert_eq(p(Some("p-x pz-2 p-")), zero)
  assert_eq(p(None), zero)
}

///|
test "safe area samples: increase now, shrink on repeat" {
  let zero = zero
  let bar = insets(52.0, 0.0, 0.0, 0.0)
  let next = next_safe_insets
  assert_eq(next(zero, bar, None), (bar, None))
  let (held, pending) = next(bar, zero, None)
  assert_eq((held, pending), (bar, Some(zero)))
  assert_eq(next(held, bar, pending), (bar, None))
  assert_eq(next(held, zero, pending), (zero, None))
}

///|
test "keyboard height maps to the avoiding bottom padding" {
  let p = keyboard_avoid_padding
  assert_eq(p(336.0), 336.0)
  assert_eq(p(0.0), 0.0)
  assert_eq(p(-4.0), 0.0)
  assert_eq(p(0.0 / 0.0), 0.0)
}
