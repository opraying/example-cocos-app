///|
/// Host HTTP fetcher for three's native loaders: caps'
/// `CapsApple.fetch_url_bytes_async` bridged to the synchronous
/// `@loaders.register_host_fetcher` hook (`(String) -> Array[Double]?`,
/// consulted for `http://` / `https://` URLs only).
///
/// Caps survey (September 2026 state): `CapsApple` exposes only an
/// async fetch — `fetch_url_bytes_async(url, on_done, timeout_s~)`
/// over `main_queue_url_session()` (`delegate_queue=mainQueue`), whose
/// file header explicitly forbids synchronously blocking the main
/// thread waiting for its completion (self-deadlock: the completion
/// is queued on `NSOperationQueue.mainQueue`). CapsWeb is likewise
/// async (`@Fetch.fetch` inside `run_async`, poll model) and
/// CapsLinux has no HTTP fetch driver at all (proxy resolution only).
/// There is no synchronous caps API to call directly.
///
/// Threading model: the completion runs on the main queue, so the
/// synchronous bridge must keep the main runloop turning when called
/// from the main thread — a bounded `pump_main_run_loop_ms(10)` loop
/// (the same pattern `CapsMacos`' eyedropper uses for its synchronous
/// fallback), accepting the usual nested-runloop reentrancy for the
/// duration of the fetch. When called from any other thread, the main
/// runloop is free to service the completion (e.g. the app's
/// `NSApp.run()`), so the caller parks on a `DispatchSemaphore` —
/// whose wait releases the MoonBit lock — for the same bounded
/// budget. A background-queue variant (raw `block_id_id_id` +
/// semaphore) was prototyped first and never delivered its
/// completion in the live wbtest, hence this main-queue bridge.
/// On budget expiry the fetcher declines (`None`); a late completion
/// writes only to the captured per-call refs and is discarded.

///|
/// Synchronous GET via caps: response body bytes on success (caps
/// already maps transport errors and HTTP >= 400 to `Err`), `None`
/// on any failure or when the bounded wait budget expires.
pub fn fetch_url_bytes_sync(
  url_str : String,
  timeout_s~ : Double = 30.0,
) -> Bytes? {
  let result : Ref[Bytes?] = { val: None, }
  let done : Ref[Bool] = { val: false, }
  let sem = @Dispatch.DispatchSemaphore::new(value=0L)
  @caps_apple.fetch_url_bytes_async(
    url_str,
    fn(r) {
      match r {
        Ok(bytes) => result.val = Some(bytes)
        Err(_) => result.val = None
      }
      done.val = true
      ignore(sem.signal())
    },
    timeout_s~,
  )
  let budget_ms = (timeout_s * 1000.0).to_int64() + 5000L
  if @Objc2Runtime.is_main_thread() {
    let mut ticks = budget_ms / 10L
    while !done.val && ticks > 0L {
      @Objc2Runtime.pump_main_run_loop_ms(10)
      ticks -= 1L
    }
  } else {
    ignore(sem.wait_ms(budget_ms))
  }
  if done.val {
    result.val
  } else {
    None
  }
}

///|
/// The three loaders' host-fetcher shape: bytes as f64 values, or
/// `None` to decline (the fetch then rejects as without a fetcher).
pub fn host_fetcher(url : String) -> Array[Double]? {
  match fetch_url_bytes_sync(url) {
    Some(bytes) => {
      let out : Array[Double] = []
      for i in 0..<bytes.length() {
        out.push(bytes[i].to_double())
      }
      Some(out)
    }
    None => None
  }
}

///|
/// Register the caps `NSURLSession` fetcher with three's loaders.
/// Call once at host startup, before any `http(s)` load.
pub fn install_caps_http_fetcher() -> Unit {
  @loaders.register_host_fetcher(host_fetcher)
}
