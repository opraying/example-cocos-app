///|
test "cursor_mode_table is strictly UTF-16 lexicographically sorted" {
  for i in 1..<cursor_mode_table.length() {
    let prev = cursor_mode_table[i - 1].0
    let cur = cursor_mode_table[i].0
    if sv_cmp_str(prev, cur) >= 0 {
      fail("cursor_mode_table out of order at \{i}: '\{prev}' >= '\{cur}'")
    }
  }
}
