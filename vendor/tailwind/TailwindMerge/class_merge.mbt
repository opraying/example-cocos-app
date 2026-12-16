/// - **Overlay**: builder-values — Zero-alloc `StringView`-scanning conflict-group Tailwind class deduplication preserving variant prefixes and important modifiers.

///|
#inline
fn is_ws_cu(cu : UInt16) -> Bool {
  cu == 32 || cu == 9 || cu == 10 || cu == 13
}

///|
/// Single-pass scan for top-level `:` in `token` (outside `[...]` / `(...)`).
/// Returns `-1` when no top-level `:` exists; otherwise returns `last_colon`
/// in low 30 bits with bit 30 (`0x40000000`) set if more than one top-level
/// `:` was seen (chained variant prefix).
#inline
fn scan_top_level_colons(token : StringView) -> Int32 {
  let len = token.length()
  let mut depth = 0
  let mut last_colon = -1
  let mut multi = false
  for i in 0..<len {
    let cu = token.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 58 && depth == 0 {
      if last_colon >= 0 {
        multi = true
      }
      last_colon = i
    }
  }
  if last_colon < 0 {
    -1
  } else if multi {
    last_colon | 0x40000000
  } else {
    last_colon
  }
}

///|
/// `true` when a `text-size` body carries a `/leading` modifier
/// (`text-lg/7`), which also supersedes `leading-*`.
fn has_text_lh_modifier(body : StringView) -> Bool {
  let unmarked = unmark_important_view(body)
  let bare = if unmarked.length() > 1 && unmarked.unsafe_get(0) == 45 {
    unmarked.clamped_view(start=1)
  } else {
    unmarked
  }
  bare.has_prefix("text-") &&
  find_top_level_slash_cu(bare.clamped_view(start=5)) >= 0
}

///|
/// Canonicalize a chained variant prefix (`hover:md` and `md:hover` -> `hover:md:`)
/// so differently ordered equivalent variant chains deduplicate properly.
/// Callers pass a non-empty prefix with a top-level `:`; a single variant's
/// canonical form is just `prefix:` and is taken from the token directly.
fn canonicalize_prefix_colon(prefix : StringView) -> String {
  let len = prefix.length()
  let segs : Array[StringView] = Array(capacity=4)
  let mut seg_start = 0
  let mut depth = 0
  for i in 0..<len {
    let cu = prefix.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 58 && depth == 0 {
      segs.push(prefix.clamped_view(start=seg_start, end=i))
      seg_start = i + 1
    }
  }
  segs.push(prefix.clamped_view(start=seg_start))
  segs.sort_by(fn(a, b) { a.compare(b) })
  let buf = StringBuilder(capacity=len + 1)
  for i = 0; i < segs.length(); i = i + 1 {
    buf.write_view(segs[i])
    buf.write_char(':')
  }
  buf.to_string()
}

///|
/// Number of conflict-key hash buckets (power of two).
const MERGE_BUCKETS : Int32 = 64

///|
/// Code unit `i` of the virtual conflict key `canon ++ family`.
#inline
fn key_cu(canon : StringView, family : String, i : Int32) -> Int32 {
  let cl = canon.length()
  if i < cl {
    canon.unsafe_get(i).to_int()
  } else {
    family.unsafe_get(i - cl).to_int()
  }
}

///|
/// Bucket of the virtual conflict key `canon ++ family`, where `canon` is the
/// canonical variant prefix including its trailing `:` (or `""`). Depends only
/// on the concatenated text (length, edge, and mid code units), never on where
/// it is split, so it matches the concatenated key hash.
#inline
fn key_bucket(canon : StringView, family : String) -> Int32 {
  let len = canon.length() + family.length()
  if len == 0 {
    return 0
  }
  let h = len * 31 +
    key_cu(canon, family, 0) +
    key_cu(canon, family, len >> 1) * 13 +
    key_cu(canon, family, len - 1) * 7 +
    (if len > 1 { key_cu(canon, family, len - 2) * 3 } else { 0 })
  h & (MERGE_BUCKETS - 1)
}

///|
/// `canon_a ++ family_a == canon_b ++ family_b` without building either string.
#inline
fn key_eq(
  canon_a : StringView,
  family_a : String,
  canon_b : StringView,
  family_b : String,
) -> Bool {
  let len = canon_a.length() + family_a.length()
  if len != canon_b.length() + family_b.length() {
    return false
  }
  if canon_a.length() == canon_b.length() {
    return canon_a == canon_b &&
      (physical_equal(family_a, family_b) || family_a == family_b)
  }
  for i in 0..<len {
    if key_cu(canon_a, family_a, i) != key_cu(canon_b, family_b, i) {
      return false
    }
  }
  true
}

///|
/// Merge state shared by `cn_merge` / `cn_merge_all`: a small chained hash
/// table over the kept tokens, keyed by the virtual conflict key
/// `canon ++ family`. `meta[i]` packs `(next + 1) << 2 | important << 1 | alive`;
/// dropped tokens stay in their chain with `alive` cleared.
priv struct MergeState {
  kept : Array[StringView]
  canon : Array[StringView]
  family : Array[String]
  meta : Array[Int32]
  head : FixedArray[Int32]
  dirty_buckets : Array[Int32]
  mut live : Int32
  mut had_drop : Bool
  mut in_use : Bool
}

///|
fn MergeState::new(tokens : Int32) -> MergeState {
  {
    kept: Array(capacity=tokens),
    canon: Array(capacity=tokens),
    family: Array(capacity=tokens),
    meta: Array(capacity=tokens),
    head: FixedArray::make(MERGE_BUCKETS, -1),
    dirty_buckets: Array(capacity=tokens),
    live: 0,
    had_drop: false,
    in_use: false,
  }
}

///|
priv struct MergeScratch {
  mut state : MergeState?
}

///|
let merge_scratch : MergeScratch = { state: None, }

///|
fn acquire_merge_state(tokens : Int32) -> MergeState {
  match merge_scratch.state {
    None => {
      let st = MergeState::new(16)
      st.in_use = true
      merge_scratch.state = Some(st)
      st
    }
    Some(st) =>
      if !st.in_use {
        st.in_use = true
        st
      } else {
        MergeState::new(tokens)
      }
  }
}

///|
fn release_merge_state(st : MergeState) -> Unit {
  match merge_scratch.state {
    Some(s) if physical_equal(st, s) => {
      st.reset()
      st.in_use = false
    }
    _ => ()
  }
}

///|
fn MergeState::reset(self : MergeState) -> Unit {
  for i = 0; i < self.dirty_buckets.length(); i = i + 1 {
    let b = self.dirty_buckets[i]
    self.head.unsafe_set(b, -1)
  }
  self.dirty_buckets.clear()
  self.kept.clear()
  self.canon.clear()
  self.family.clear()
  self.meta.clear()
  self.live = 0
  self.had_drop = false
}

///|
/// Position of the live kept token whose key is `canon ++ family`, or `-1`.
fn MergeState::find(
  self : MergeState,
  canon : StringView,
  family : String,
  bucket : Int32,
) -> Int32 {
  let mut j = self.head.unsafe_get(bucket)
  while j >= 0 {
    let m = self.meta.unsafe_get(j)
    if (m & 1) != 0 &&
      key_eq(self.canon.unsafe_get(j), self.family.unsafe_get(j), canon, family) {
      return j
    }
    j = (m >> 2) - 1
  }
  -1
}

///|
#inline
fn MergeState::is_important_at(self : MergeState, at : Int32) -> Bool {
  (self.meta.unsafe_get(at) & 2) != 0
}

///|
fn MergeState::drop_at(self : MergeState, at : Int32) -> Unit {
  self.meta.unsafe_set(at, self.meta.unsafe_get(at) & -2)
  self.live = self.live - 1
  self.had_drop = true
}

///|
fn MergeState::push(
  self : MergeState,
  token : StringView,
  canon : StringView,
  family : String,
  bucket : Int32,
  important : Bool,
) -> Unit {
  let at = self.kept.length()
  let prev_head = self.head.unsafe_get(bucket)
  if prev_head < 0 {
    self.dirty_buckets.push(bucket)
  }
  self.kept.push(token)
  self.canon.push(canon)
  self.family.push(family)
  self.meta.push(((prev_head + 1) << 2) | (if important { 2 } else { 0 }) | 1)
  self.head.unsafe_set(bucket, at)
  self.live = self.live + 1
}

///|
/// Merge tokens from `input` into `st`. Returns `true` iff `input` has no
/// leading/trailing whitespace and every separator is a single ASCII space.
fn merge_into(input : StringView, st : MergeState) -> Bool {
  let len = input.length()
  let mut i = 0
  let mut norm_ws = true
  let mut prev_end = -1
  while i < len {
    let ws_start = i
    while i < len && is_ws_cu(input.unsafe_get(i)) {
      i = i + 1
    }
    if i >= len {
      if i > ws_start {
        norm_ws = false
      }
      break
    }
    if prev_end < 0 {
      if i > 0 {
        norm_ws = false
      }
    } else if i - prev_end != 1 || input.unsafe_get(prev_end) != 32 {
      norm_ws = false
    }
    let start = i
    while i < len && !is_ws_cu(input.unsafe_get(i)) {
      i = i + 1
    }
    prev_end = i
    let token = input.clamped_view(start~, end=i)
    let packed = scan_top_level_colons(token)
    let colon = if packed < 0 { -1 } else { packed & 0x3FFFFFFF }
    let body = if colon >= 0 {
      token.clamped_view(start=colon + 1)
    } else {
      token
    }
    // Canonical variant prefix with its trailing `:`: the token's own
    // `prefix:` for a single variant, sorted segments for a chain.
    let canon : StringView = if colon <= 0 {
      ""
    } else if (packed & 0x40000000) != 0 {
      canonicalize_prefix_colon(token.clamped_view(end=colon))
    } else {
      token.clamped_view(end=colon + 1)
    }
    let incoming = is_important_view(body)
    let family = body_family(body)
    let bucket = key_bucket(canon, family)
    let found = st.find(canon, family, bucket)
    if found >= 0 {
      if @TailwindKernel.merge_blocked(st.is_important_at(found), incoming) {
        // An earlier important utility blocks this plain one.
        st.had_drop = true
        continue
      }
      st.drop_at(found)
    }
    let sup = supersede(
      family,
      family == "text-size" && has_text_lh_modifier(body),
    )
    for k in 0..<sup.length() {
      let other_family = sup[k]
      let other_bucket = key_bucket(canon, other_family)
      if st.head.unsafe_get(other_bucket) < 0 {
        continue
      }
      let other = st.find(canon, other_family, other_bucket)
      if other >= 0 &&
        !@TailwindKernel.merge_blocked(st.is_important_at(other), incoming) {
        st.drop_at(other)
      }
    }
    st.push(token, canon, family, bucket, incoming)
  }
  norm_ws
}

///|
fn join_kept(st : MergeState, size_hint : Int32) -> String {
  let buf = StringBuilder(capacity=size_hint)
  let mut first = true
  for i in 0..<st.kept.length() {
    if (st.meta.unsafe_get(i) & 1) != 0 {
      if !first {
        buf.write_char(' ')
      }
      buf.write_view(st.kept.unsafe_get(i))
      first = false
    }
  }
  buf.to_string()
}

///|
/// Deduplicate conflicting Tailwind utility classes in a whitespace-separated string.
/// Later tokens win within the same variant prefix and conflict group.
/// An earlier `!utility` or `utility!` important token is preserved over a later plain utility.
pub fn cn_merge(input : StringView) -> String {
  if input.length() == 0 {
    return ""
  }
  let key = input.to_owned()
  match cn_merge_cache_get(key) {
    Some(hit) => return hit
    None => ()
  }
  let st = acquire_merge_state(32)
  let norm_ws = merge_into(input, st)
  let out = if st.live == 0 {
    ""
  } else if norm_ws && !st.had_drop {
    key
  } else {
    join_kept(st, input.length())
  }
  release_merge_state(st)
  cn_merge_cache_put(key, out)
  out
}

///|
/// Concatenate and deduplicate conflicting Tailwind utility classes across multiple strings.
pub fn cn_merge_all(inputs : ArrayView[String]) -> String {
  if inputs.length() == 0 {
    return ""
  }
  if inputs.length() == 1 {
    return cn_merge(inputs[0])
  }
  if inputs.length() == 2 {
    let a = inputs[0]
    let b = inputs[1]
    if a.is_empty() {
      return cn_merge(b)
    }
    if b.is_empty() {
      return cn_merge(a)
    }
    let joined = a + " " + b
    match cn_merge_cache_get(joined) {
      Some(hit) => return hit
      None => ()
    }
    let st = acquire_merge_state((a.length() + b.length()) / 4 + 2)
    ignore(merge_into(a, st))
    ignore(merge_into(b, st))
    let out = if st.live == 0 {
      ""
    } else {
      join_kept(st, a.length() + b.length() + 1)
    }
    release_merge_state(st)
    cn_merge_cache_put(joined, out)
    return out
  }
  let mut tokens = 0
  for i in 0..<inputs.length() {
    tokens = tokens + inputs[i].length() / 4 + 1
  }
  let st = acquire_merge_state(tokens)
  let mut total = 0
  for i in 0..<inputs.length() {
    let chunk = inputs[i]
    if chunk.length() > 0 {
      ignore(merge_into(chunk, st))
      total = total + chunk.length() + 1
    }
  }
  let out = if st.live == 0 { "" } else { join_kept(st, total) }
  release_merge_state(st)
  out
}
