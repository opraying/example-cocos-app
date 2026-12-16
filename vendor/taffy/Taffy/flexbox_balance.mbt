/// - **Overlay**: c-procedural — CSS Flexbox Level 2 `flex-wrap: balance` line-breaking DP (Taffy 0.16.0 `flexbox::balance`).

///|
const BAL_INF : Double = 1.0e308

///|
fn bal_is_inf(v : Double) -> Bool {
  v >= 1.0e300
}

///|
fn bal_to_size(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 3.4e38 {
    3.4e38
  } else {
    v
  }
}

///|
/// Compute the balanced number of items per line for `flex-wrap: balance`
/// (CSS Flexbox Level 2 / Taffy 0.16.0 `balance::balanced_line_item_counts`),
/// minimizing sum of squared line sizes with zero-sized item gluing and
/// earliest-line tie-breaking.
pub fn flex_balanced_line_item_counts(
  item_sizes : ArrayView[Double],
  line_limit : Double,
  gap : Double,
  min_line_count : Int32,
) -> Array[Int32] {
  let n = item_sizes.length()
  if n == 0 {
    return []
  }
  let g = bal_to_size(gap)
  // Match greedy wrap's 1e-6 IEEE-754 ULP tolerance across padding/roundtrip boundaries
  let limit = line_limit + 1.0e-6
  let prefix : Array[Double] = Array::make(n, 0.0)
  let is_zero : Array[Bool] = Array::make(n, false)
  let mut acc = 0.0
  for i in 0..<n {
    let sz = bal_to_size(item_sizes[i])
    acc = acc + sz + g
    prefix[i] = acc
    is_zero[i] = sz == 0.0
  }
  fn line_size(s : Int32, e : Int32) -> Double {
    let prev = if s == 0 { 0.0 } else { prefix[s - 1] }
    prefix[e] - prev - g
  }
  fn line_cost(s : Int32, e : Int32) -> Double {
    let sz = line_size(s, e)
    if e > s && sz > limit {
      BAL_INF
    } else {
      sz * sz
    }
  }
  // Suffix greedy line counts = minimum valid lines for each suffix `start..n`.
  let suffix_greedy : Array[Int32] = Array::make(n + 1, 0)
  let mut line_end = n
  let mut st = n - 1
  while st >= 0 {
    while line_end > st + 1 && line_size(st, line_end - 1) > limit {
      line_end = line_end - 1
    }
    suffix_greedy[st] = 1 + suffix_greedy[line_end]
    st = st - 1
  }
  let min_lc_clamped = if min_line_count < 1 {
    1
  } else if min_line_count > n {
    n
  } else {
    min_line_count
  }
  let line_count = if suffix_greedy[0] > min_lc_clamped {
    suffix_greedy[0]
  } else {
    min_lc_clamped
  }
  if line_count == n {
    return Array::make(n, 1)
  }
  if line_count == 1 {
    return [n]
  }
  // Precompute fit_ends[s]: largest e >= s with line_size(s, e) <= limit.
  let fit_ends : Array[Int32] = Array::make(n, 0)
  let mut fe = 0
  for s in 0..<n {
    if fe < s {
      fe = s
    }
    while fe + 1 < n && line_size(s, fe + 1) <= limit {
      fe = fe + 1
    }
    fit_ends[s] = fe
  }
  // DP: prev[s] = min squared cost dividing items s..n into (lines - 1) lines.
  let mut prev : Array[Double] = Array::make(n, BAL_INF)
  for s in 0..<n {
    prev[s] = line_cost(s, n - 1)
  }
  let opts : Array[Int32] = Array::make((line_count - 1) * n, 0)
  for lines in 2..<=line_count {
    let max_end = n - lines
    let cur : Array[Double] = Array::make(n, BAL_INF)
    let row_off = (lines - 2) * n
    for s in 0..<=max_end {
      if suffix_greedy[s] > lines {
        continue
      }
      let mut best_cost = BAL_INF
      let mut best_end = s
      let zero_allowed_end = if fit_ends[s] < max_end {
        fit_ends[s]
      } else {
        max_end
      }
      for e in s..<=max_end {
        // Zero-sized item gluing rule: an end immediately preceding a zero item is only valid
        // at `zero_allowed_end` (extended as far as limit & remaining budget allow).
        if is_zero[e + 1] && e != zero_allowed_end {
          continue
        }
        let lc = line_cost(s, e)
        if bal_is_inf(lc) {
          if e > s {
            break
          }
        }
        let tail = prev[e + 1]
        if bal_is_inf(tail) {
          continue
        }
        let total = lc + tail
        // `<=` picks largest `e` on ties (assigns most items to earliest lines).
        if total <= best_cost {
          best_cost = total
          best_end = e
        }
      }
      cur[s] = best_cost
      opts[row_off + s] = best_end
    }
    prev = cur
  }
  // Read back line item counts.
  let counts : Array[Int32] = []
  let mut pos = 0
  let mut rem = line_count
  while rem > 1 {
    let e = opts[(rem - 2) * n + pos]
    counts.push(e - pos + 1)
    pos = e + 1
    rem = rem - 1
  }
  counts.push(n - pos)
  counts
}

///|
/// Collect flex items into balanced lines directly inside `line_pool` (`FlexWrap::Balanced`).
fn flex_collect_balanced_lines_slots_into(
  items : ArrayView[FlexSlot],
  known_main_size_is_definite : Bool,
  main_available : CompactAvail,
  gap_main : Double,
  flex_line_count : Int32?,
  line_pool : Array[FlexLineSlot],
) -> Int32 {
  let n = items.length()
  let mut line_count = 0
  if n == 0 {
    return 0
  }
  if main_available.tag == 1 {
    for i in 0..<n {
      line_count = push_flex_line_slot(line_pool, line_count, i, 1)
    }
    return line_count
  }
  let eff_avail : CompactAvail = if known_main_size_is_definite {
    main_available
  } else {
    CompactAvail::max_content()
  }
  if eff_avail.tag == 1 {
    for i in 0..<n {
      line_count = push_flex_line_slot(line_pool, line_count, i, 1)
    }
    return line_count
  }
  let line_limit = if eff_avail.tag == 0 { eff_avail.val } else { BAL_INF }
  let min_lines = match flex_line_count {
    Some(c) => if c < 1 { 1 } else { c }
    None => 1
  }
  let sizes : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    sizes[i] = items[i].hypothetical_outer_main
  }
  let counts = flex_balanced_line_item_counts(
    sizes, line_limit, gap_main, min_lines,
  )
  let mut start = 0
  for cnt in counts {
    line_count = push_flex_line_slot(line_pool, line_count, start, cnt)
    start = start + cnt
  }
  line_count
}
