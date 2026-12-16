///|
/// Native target no-op cache hooks: avoids unsynchronized module-global mutable
/// `Map` state across multi-threaded native SSR / worker contexts.
fn cn_merge_cache_get(_key : String) -> String? {
  None
}

///|
fn cn_merge_cache_put(_key : String, _val : String) -> Unit {
  ()
}
