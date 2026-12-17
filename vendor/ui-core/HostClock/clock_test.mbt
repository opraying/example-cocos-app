///|
test "HostClock monotonic advance and ms_to_us conversion" {
  let clock = @clock.HostClock::new(initial_us=1000L)
  assert_eq(clock.now_us(), 1000L)
  assert_eq(clock.now_ms(), 1.0)
  assert_eq(@clock.ms_to_us(16.5), 16500L)
  assert_eq(@clock.ms_to_us(-2.25), -2250L)

  // Backward target clamps monotonically.
  assert_eq(clock.advance_to(500L), 0)
  assert_eq(clock.now_us(), 1000L)

  assert_eq(clock.advance_to(16_500L), 0)
  assert_eq(clock.now_us(), 16_500L)
  assert_eq(clock.now_ms(), 16.5)
}

///|
test "HostClock fires due timers in strict (due_us, seq) ascending order" {
  let clock = @clock.HostClock::new()
  let log : Array[String] = []
  ignore(clock.schedule_after(20_000L, fn() { log.push("t20-a") }))
  ignore(clock.schedule_after(10_000L, fn() { log.push("t10-a") }))
  ignore(clock.schedule_after(20_000L, fn() { log.push("t20-b") }))
  ignore(clock.schedule_after(10_000L, fn() { log.push("t10-b") }))
  ignore(clock.schedule_after(-500L, fn() { log.push("t0") }))
  ignore(clock.schedule_after(30_000L, fn() { log.push("t30") }))

  assert_eq(clock.pending_timer_count(), 6)
  assert_eq(clock.next_due_us(), Some(0L))

  let fired = clock.advance_to(20_000L)
  assert_eq(fired, 5)
  assert_eq(log, ["t0", "t10-a", "t10-b", "t20-a", "t20-b"])
  assert_eq(clock.pending_timer_count(), 1)
  assert_eq(clock.next_due_us(), Some(30_000L))

  assert_eq(clock.advance_to(30_000L), 1)
  assert_eq(log, ["t0", "t10-a", "t10-b", "t20-a", "t20-b", "t30"])
  assert_eq(clock.pending_timer_count(), 0)
  assert_eq(clock.next_due_us(), None)
}

///|
test "HostClock repeating schedule_every and safe non-positive interval" {
  let clock = @clock.HostClock::new()
  let ticks : Array[Int64] = []
  let rep_id = clock.schedule_every(10_000L, fn() { ticks.push(clock.now_us()) })
  let once_log : Array[String] = []
  ignore(clock.schedule_every(0L, fn() { once_log.push("zero") }))
  ignore(clock.schedule_every(-100L, fn() { once_log.push("neg") }))

  // First advance to 25ms fires zero, neg, and two repeating ticks (10ms, 20ms).
  let n1 = clock.advance_to(25_000L)
  assert_eq(n1, 4)
  assert_eq(once_log, ["zero", "neg"])
  assert_eq(ticks.length(), 2)
  assert_eq(clock.next_due_us(), Some(30_000L))

  // Cancel repeating timer cleanly stops future ticks.
  assert_true(clock.cancel(rep_id))
  assert_false(clock.cancel(rep_id))
  assert_eq(clock.advance_to(100_000L), 0)
  assert_eq(ticks.length(), 2)
}

///|
test "HostClock cancel-in-callback and self-cancellation" {
  let clock = @clock.HostClock::new()
  let log : Array[String] = []
  let target_id_ref : Ref[@clock.TimerId?] = { val: None, }
  let self_id_ref : Ref[@clock.TimerId?] = { val: None, }

  let cancel_results : Array[Bool] = []

  let first_id = clock.schedule_after(10_000L, fn() {
    log.push("first")
    match target_id_ref.val {
      Some(tid) => cancel_results.push(clock.cancel(tid))
      None => ()
    }
  })
  assert_true(first_id.raw() > 0L)
  let second_id = clock.schedule_after(10_000L, fn() { log.push("second") })
  target_id_ref.val = Some(second_id)

  let rep_count : Ref[Int32] = { val: 0, }
  self_id_ref.val = Some(
    clock.schedule_every(5_000L, fn() {
      rep_count.val += 1
      log.push("rep-\{rep_count.val}")
      if rep_count.val >= 2 {
        match self_id_ref.val {
          Some(sid) => cancel_results.push(clock.cancel(sid))
          None => ()
        }
      }
    }),
  )

  let count = clock.advance_to(25_000L)
  assert_eq(count, 3)
  assert_eq(cancel_results, [true, true])
  assert_eq(log, ["rep-1", "first", "rep-2"])
  assert_eq(clock.pending_timer_count(), 0)
}

///|
test "HostClock FIFO IoCompletionQueue drains strictly before due timers" {
  let clock = @clock.HostClock::new()
  let log : Array[String] = []

  ignore(clock.schedule_after(0L, fn() { log.push("timer-0") }))
  clock.enqueue_completion(fn() {
    log.push("io-1")
    // Scheduling a 0-delay timer inside a completion runs in the same advance_to.
    ignore(clock.schedule_after(0L, fn() { log.push("timer-from-io") }))
    // Enqueuing a nested completion defers to the next drain/frame turn.
    clock.enqueue_completion(fn() { log.push("io-nested") })
  })
  clock.enqueue_completion(fn() { log.push("io-2") })

  assert_true(clock.has_pending_completions())
  assert_eq(clock.next_wake_ms(0.0), Some(0.0))

  let n = clock.advance_to(0L)
  assert_eq(n, 4)
  assert_eq(log, ["io-1", "io-2", "timer-0", "timer-from-io"])
  assert_true(clock.has_pending_completions())
  assert_eq(clock.next_wake_ms(0.0), Some(0.0))

  assert_eq(clock.drain_completions(), 1)
  assert_eq(log, ["io-1", "io-2", "timer-0", "timer-from-io", "io-nested"])
  assert_false(clock.has_pending_completions())
}

///|
test "HostClock next_wake_ms accuracy and reset hygiene" {
  let clock = @clock.HostClock::new(initial_us=100_000L)
  assert_eq(clock.next_wake_ms(100.0), None)

  let t1 = clock.schedule_after(50_000L, fn() { () })
  let t2 = clock.schedule_after(150_000L, fn() { () })
  assert_eq(clock.next_due_us(), Some(150_000L))
  assert_eq(clock.next_wake_ms(100.0), Some(50.0))
  assert_eq(clock.next_wake_ms(160.0), Some(0.0))

  // Cancelling earliest timer reveals next live timer deadline.
  assert_true(clock.cancel(t1))
  assert_eq(clock.next_due_us(), Some(250_000L))
  assert_eq(clock.next_wake_ms(100.0), Some(150.0))

  // Pending completion forces 0.0 wake regardless of future timer.
  clock.enqueue_completion(fn() { () })
  assert_eq(clock.next_wake_ms(100.0), Some(0.0))

  // Calling reset inside a callback aborts subsequent callbacks in the same advance_to.
  clock.reset(initial_us=0L)
  assert_eq(clock.now_us(), 0L)
  assert_eq(clock.pending_timer_count(), 0)
  assert_false(clock.has_pending_completions())
  assert_false(clock.cancel(t2))

  let after_reset : Array[String] = []
  ignore(
    clock.schedule_after(10_000L, fn() {
      after_reset.push("resetter")
      clock.reset(initial_us=500L)
    }),
  )
  ignore(clock.schedule_after(10_000L, fn() { after_reset.push("skipped") }))
  assert_eq(clock.advance_to(20_000L), 1)
  assert_eq(after_reset, ["resetter"])
  assert_eq(clock.now_us(), 500L)
  assert_eq(clock.pending_timer_count(), 0)
}
