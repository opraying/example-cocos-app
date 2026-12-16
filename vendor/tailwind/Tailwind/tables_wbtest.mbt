///|
fn[V] assert_sorted_kv(
  name : String,
  table : ReadOnlyArray[(String, V)],
) -> Unit raise {
  for i in 1..<table.length() {
    let prev = table[i - 1].0
    let cur = table[i].0
    if sv_cmp_str(prev, cur) >= 0 {
      fail("\{name} out of order at \{i}: '\{prev}' >= '\{cur}'")
    }
  }
}

///|
fn[A, B] assert_sorted_kv2(
  name : String,
  table : ReadOnlyArray[(String, A, B)],
) -> Unit raise {
  for i in 1..<table.length() {
    let prev = table[i - 1].0
    let cur = table[i].0
    if sv_cmp_str(prev, cur) >= 0 {
      fail("\{name} out of order at \{i}: '\{prev}' >= '\{cur}'")
    }
  }
}

///|
fn assert_sorted_set(
  name : String,
  table : ReadOnlyArray[String],
) -> Unit raise {
  for i in 1..<table.length() {
    let prev = table[i - 1]
    let cur = table[i]
    if sv_cmp_str(prev, cur) >= 0 {
      fail("\{name} out of order at \{i}: '\{prev}' >= '\{cur}'")
    }
  }
}

///|
fn assert_prefix_list_valid(
  name : String,
  prefixes : Array[String],
) -> Unit raise {
  for i in 0..<prefixes.length() {
    let pi = prefixes[i]
    if pi.length() == 0 {
      fail("\{name} has empty prefix at \{i}")
    }
    for j in (i + 1)..<prefixes.length() {
      let pj = prefixes[j]
      if pj.has_prefix(pi) {
        fail(
          "\{name} prefix shadowing: '\{pi}' at \{i} shadows '\{pj}' at \{j}",
        )
      }
    }
  }
}

///|
fn[V] assert_prefix_kv_valid(
  name : String,
  table : ReadOnlyArray[(String, V)],
) -> Unit raise {
  let prefixes : Array[String] = []
  for entry in table {
    prefixes.push(entry.0)
  }
  assert_prefix_list_valid(name, prefixes)
}

///|
test "all Tailwind prefix tables are non-empty and free of prefix shadowing" {
  let length_prefixes : Array[String] = []
  for entry in length_prop_table {
    length_prefixes.push(entry.0)
  }
  assert_prefix_list_valid("length_prop_table", length_prefixes)
  let filter_prefixes : Array[String] = []
  for entry in pct_filter_table {
    filter_prefixes.push(entry.0)
  }
  assert_prefix_list_valid("pct_filter_table", filter_prefixes)
  assert_prefix_kv_valid("translate_prefix_table", translate_prefix_table)
  assert_prefix_kv_valid("border_prefix_table", border_prefix_table)
  assert_prefix_kv_valid("rounded_prefix_table", rounded_prefix_table)
  assert_prefix_kv_valid("scroll_spacing_prefixes", scroll_spacing_prefixes)
  assert_prefix_kv_valid("size_prop_table", size_prop_table)
  assert_prefix_kv_valid("grid_pos_table", grid_pos_table)
}

///|
test "all Tailwind sorted lookup tables are strictly UTF-16 lexicographically ordered" {
  assert_sorted_kv("keyword_utility_table", keyword_utility_table)
  assert_sorted_kv("special_keyword_table", special_keyword_table)
  assert_sorted_kv("keyword_multi_table", keyword_multi_table)
  assert_sorted_kv("bare_utility_table", bare_utility_table)
  assert_sorted_kv("size_keyword_table", size_keyword_table)
  assert_sorted_kv2("rel_state_table", rel_state_table)
  assert_sorted_kv("simple_pseudo_table", simple_pseudo_table)
  assert_sorted_kv2("simple_variant_table", simple_variant_table)
  assert_sorted_kv2("mask_css_prop_table", mask_css_prop_table)
  assert_sorted_kv2("bg_extra_prop_table", bg_extra_prop_table)
  assert_sorted_kv2("v4_css_prop_table", v4_css_prop_table)
  assert_sorted_set("align_keyword_table", align_keyword_table)
  assert_sorted_kv("origin_keyword_table", origin_keyword_table)
  assert_sorted_kv("object_keyword_table", object_keyword_table)
  assert_sorted_kv("will_change_table", will_change_table)
  assert_sorted_set("font_stretch_table", font_stretch_table)
  assert_sorted_kv("columns_keyword_table", columns_keyword_table)
}
