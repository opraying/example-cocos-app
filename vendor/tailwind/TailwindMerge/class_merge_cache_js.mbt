///|
/// Bounded two-generation `cn_merge` memo cache for single-threaded JS runtimes
/// (avoids full-clear latency cliffs and incurs zero lock overhead).
let cn_merge_curr : Ref[Map[String, String]] = Ref(Map([], capacity=256))

///|
let cn_merge_prev : Ref[Map[String, String]] = Ref(Map([], capacity=256))

///|
fn cn_merge_cache_get(key : String) -> String? {
  match cn_merge_curr.val.get(key) {
    Some(hit) => Some(hit)
    None =>
      match cn_merge_prev.val.get(key) {
        Some(hit) => {
          cn_merge_cache_put(key, hit)
          Some(hit)
        }
        None => None
      }
  }
}

///|
fn cn_merge_cache_put(key : String, val : String) -> Unit {
  if cn_merge_curr.val.length() >= 1024 {
    cn_merge_prev.val = cn_merge_curr.val
    cn_merge_curr.val = Map([], capacity=256)
  }
  cn_merge_curr.val[key] = val
}
