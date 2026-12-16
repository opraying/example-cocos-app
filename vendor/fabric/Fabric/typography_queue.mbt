///|
/// Frame-budgeted priority scheduler with epoch cancellation and relayout diff
/// filtering for off-main-thread typography (`native+js`).

///|
/// A single text measurement request registered during UI mount or layout.
#derive(Eq, Debug)
pub(all) struct TextMeasureRequest {
  key : String
  text : String
  font_size : Double
  font_weight : Int32
  max_w : Double
  line_height : Double
  max_lines : Int32
  priority : Int32
}

///|
/// Constructs a `TextMeasureRequest` with sensible typography defaults.
pub fn TextMeasureRequest::new(
  key : String,
  text : String,
  font_size~ : Double = 14.0,
  font_weight~ : Int32 = 400,
  max_w~ : Double = 0.0,
  line_height~ : Double = 0.0,
  max_lines~ : Int32 = 0,
  priority~ : Int32 = 0,
) -> TextMeasureRequest {
  {
    key,
    text,
    font_size,
    font_weight,
    max_w,
    line_height,
    max_lines,
    priority,
  }
}

///|
/// Frame-1 fallback estimate assigned to deferred items until background
/// shaping returns exact platform metrics.
#derive(Eq, Debug)
pub(all) struct EstimatedEntry {
  request : TextMeasureRequest
  est_w : Double
  est_h : Double
}

///|
/// Output of `AsyncTextPrewarmQueue::split_sync_and_async`.
#derive(Eq, Debug)
pub(all) struct SplitResult {
  epoch : UInt64
  sync_items : Array[TextMeasureRequest]
  async_estimates : Array[EstimatedEntry]
  queued_count : Int32
  estimated_sync_ms : Double
}

///|
/// Exact box dimensions returned by a synchronous or background shaping worker.
#derive(Eq, Debug)
pub(all) struct MeasuredResult {
  key : String
  width : Double
  height : Double
}

///|
/// Relayout delta emitted only when `|new - old| > relayout_epsilon`.
#derive(Eq, Debug)
pub(all) struct DirtyLayoutDiff {
  key : String
  old_w : Double
  old_h : Double
  new_w : Double
  new_h : Double
}

///|
/// Summary produced by `AsyncTextPrewarmQueue::ingest_measured_batch`.
#derive(Eq, Debug)
pub(all) struct IngestReport {
  stale_discarded : Bool
  epoch : UInt64
  applied_count : Int32
  unchanged_count : Int32
  dirty_diffs : Array[DirtyLayoutDiff]
}

///|
/// Maximum number of historical wrap widths learned per text template (FIFO).
pub const MAX_LEARNED_WIDTHS : Int32 = 3

///|
/// Number of viewports ahead of scroll direction to prewarm in background shaping.
pub const PREWARM_VIEWPORTS_AHEAD : Double = 4.0

///|
/// Number of viewports behind scroll direction to keep prewarmed.
pub const PREWARM_VIEWPORTS_BEHIND : Double = 3.0

///|
/// Compute the `[start_y, end_y]` prewarm range for a viewport at
/// `[viewport_top, viewport_top + viewport_height]` using ahead-4 / behind-3
/// viewport windowing along the active scroll direction.
pub fn prewarm_viewport_window(
  viewport_top : Double,
  viewport_height : Double,
  scrolling_down~ : Bool = true,
  total_height? : Double,
) -> (Double, Double) {
  let h = if viewport_height > 0.0 { viewport_height } else { 0.0 }
  let (ahead, behind) = if scrolling_down {
    (PREWARM_VIEWPORTS_AHEAD, PREWARM_VIEWPORTS_BEHIND)
  } else {
    (PREWARM_VIEWPORTS_BEHIND, PREWARM_VIEWPORTS_AHEAD)
  }
  let raw_start = viewport_top - behind * h
  let raw_end = viewport_top + h + ahead * h
  let start = if raw_start < 0.0 { 0.0 } else { raw_start }
  let end_clamped = match total_height {
    Some(th) => {
      let cap = if th < 0.0 { 0.0 } else { th }
      if raw_end > cap {
        cap
      } else {
        raw_end
      }
    }
    None => if raw_end < start { start } else { raw_end }
  }
  let final_end = if end_clamped < start { start } else { end_clamped }
  (start, final_end)
}

///|
/// Budget-aware queue partitioning Frame-1 sync shaping vs deferred async chunks
/// across epochs, with per-template learned wrap widths and generation invalidation.
pub struct AsyncTextPrewarmQueue {
  priv policy : TextPrewarmPolicy
  priv mut epoch : UInt64
  priv mut generation : UInt64
  priv mut pending : Array[TextMeasureRequest]
  priv mut cursor : Int32
  priv cached : Map[String, (Double, Double)]
  priv learned_widths : Map[String, Array[Double]]
}

///|
/// Creates an empty `AsyncTextPrewarmQueue`.
pub fn AsyncTextPrewarmQueue::new(
  policy~ : TextPrewarmPolicy = TextPrewarmPolicy::default(),
) -> AsyncTextPrewarmQueue {
  {
    policy,
    epoch: 1UL,
    generation: 1UL,
    pending: [],
    cursor: 0,
    cached: Map([]),
    learned_widths: Map([]),
  }
}

///|
pub fn AsyncTextPrewarmQueue::policy(
  self : AsyncTextPrewarmQueue,
) -> TextPrewarmPolicy {
  self.policy
}

///|
pub fn AsyncTextPrewarmQueue::current_epoch(
  self : AsyncTextPrewarmQueue,
) -> UInt64 {
  self.epoch
}

///|
/// Return the current invalidation generation token (incremented on font/locale/layout invalidation).
pub fn AsyncTextPrewarmQueue::generation(
  self : AsyncTextPrewarmQueue,
) -> UInt64 {
  self.generation
}

///|
/// Check whether a captured worker `gen` token still matches the active generation.
pub fn AsyncTextPrewarmQueue::is_generation_current(
  self : AsyncTextPrewarmQueue,
  gen : UInt64,
) -> Bool {
  gen == self.generation
}

///|
/// Increment the invalidation generation token, advance the epoch (dropping pending chunks),
/// and optionally clear cached boxes and learned wrap widths.
pub fn AsyncTextPrewarmQueue::bump_generation(
  self : AsyncTextPrewarmQueue,
  clear_cache~ : Bool = true,
  clear_learned~ : Bool = false,
) -> UInt64 {
  self.generation += 1UL
  ignore(self.bump_epoch(clear_cache~))
  if clear_learned {
    self.learned_widths.clear()
  }
  self.generation
}

///|
/// Record an observed wrap width for `template_id` into a FIFO ring capped at `MAX_LEARNED_WIDTHS` (3).
/// Ignores non-positive widths and near-duplicate entries within `0.5px`.
pub fn AsyncTextPrewarmQueue::learn_width(
  self : AsyncTextPrewarmQueue,
  template_id : String,
  width : Double,
) -> Unit {
  if width <= 0.0 {
    return
  }
  let widths = match self.learned_widths.get(template_id) {
    Some(arr) => arr
    None => {
      let arr : Array[Double] = []
      self.learned_widths.set(template_id, arr)
      arr
    }
  }
  for existing in widths {
    if (existing - width).abs() <= 0.5 {
      return
    }
  }
  widths.push(width)
  while widths.length() > MAX_LEARNED_WIDTHS {
    ignore(widths.remove(0))
  }
}

///|
/// Return a copy of the learned historical wrap widths for `template_id` (at most 3, oldest first).
pub fn AsyncTextPrewarmQueue::learned_widths_for(
  self : AsyncTextPrewarmQueue,
  template_id : String,
) -> Array[Double] {
  match self.learned_widths.get(template_id) {
    Some(arr) => arr.copy()
    None => []
  }
}

///|
/// Clear all per-template learned wrap widths.
pub fn AsyncTextPrewarmQueue::forget_learned_widths(
  self : AsyncTextPrewarmQueue,
) -> Unit {
  self.learned_widths.clear()
}

///|
pub fn AsyncTextPrewarmQueue::pending_len(
  self : AsyncTextPrewarmQueue,
) -> Int32 {
  self.pending.length() - self.cursor
}

///|
pub fn AsyncTextPrewarmQueue::cached_len(self : AsyncTextPrewarmQueue) -> Int32 {
  self.cached.length()
}

///|
pub fn AsyncTextPrewarmQueue::lookup_box(
  self : AsyncTextPrewarmQueue,
  key : String,
) -> (Double, Double)? {
  self.cached.get(key)
}

///|
/// Increments the active epoch and drops all queued work.
pub fn AsyncTextPrewarmQueue::bump_epoch(
  self : AsyncTextPrewarmQueue,
  clear_cache~ : Bool = false,
) -> UInt64 {
  self.epoch += 1UL
  self.pending = []
  self.cursor = 0
  if clear_cache {
    self.cached.clear()
  }
  self.epoch
}

///|
fn sort_requests_by_priority_stable(
  requests : Array[TextMeasureRequest],
) -> Array[TextMeasureRequest] {
  let n = requests.length()
  if n <= 1 {
    return requests
  }
  let mut already_ordered = true
  for i = 1; i < n; i = i + 1 {
    if requests[i].priority > requests[i - 1].priority {
      already_ordered = false
      break
    }
  }
  if already_ordered {
    return requests
  }
  let arr = requests.copy()
  let tmp = requests.copy()
  let mut width = 1
  while width < n {
    let mut left = 0
    while left < n {
      let mid = if left + width < n { left + width } else { n }
      let right = if left + width * 2 < n { left + width * 2 } else { n }
      let mut i = left
      let mut j = mid
      let mut k = left
      while i < mid && j < right {
        if arr[i].priority >= arr[j].priority {
          tmp[k] = arr[i]
          i += 1
        } else {
          tmp[k] = arr[j]
          j += 1
        }
        k += 1
      }
      while i < mid {
        tmp[k] = arr[i]
        i += 1
        k += 1
      }
      while j < right {
        tmp[k] = arr[j]
        j += 1
        k += 1
      }
      left += width * 2
    }
    for idx = 0; idx < n; idx = idx + 1 {
      arr[idx] = tmp[idx]
    }
    width *= 2
  }
  arr
}

///|
/// Partitions incoming `requests` (ordered by descending `priority`) into
/// Frame-1 synchronous work bounded by `sync_batch_cap` and `sync_budget_ms`,
/// plus deferred items backed immediately by `estimate_text_box` fallback
/// dimensions.
pub fn AsyncTextPrewarmQueue::split_sync_and_async(
  self : AsyncTextPrewarmQueue,
  requests : Array[TextMeasureRequest],
) -> SplitResult {
  let ordered = sort_requests_by_priority_stable(requests)
  let sync_items : Array[TextMeasureRequest] = []
  let async_estimates : Array[EstimatedEntry] = []
  let mut sync_ms = 0.0
  let eps = 1.0e-9
  let mut stop_sync = false
  for req in ordered {
    let est_cost = self.policy.estimate_item_ms(req.text.length())
    if !stop_sync &&
      sync_items.length() < self.policy.sync_batch_cap &&
      sync_ms + est_cost <= self.policy.sync_budget_ms + eps {
      sync_items.push(req)
      sync_ms += est_cost
    } else {
      stop_sync = true
      let (est_w, est_h) = estimate_text_box(
        req.text,
        req.font_size,
        req.font_weight,
        req.max_w,
        req.line_height,
        req.max_lines,
      )
      self.cached.set(req.key, (est_w, est_h))
      self.pending.push(req)
      async_estimates.push({ request: req, est_w, est_h, })
    }
  }
  {
    epoch: self.epoch,
    sync_items,
    async_estimates,
    queued_count: async_estimates.length(),
    estimated_sync_ms: sync_ms,
  }
}

///|
/// Records exact dimensions obtained during Frame-1 synchronous measurement.
pub fn AsyncTextPrewarmQueue::record_sync_measured(
  self : AsyncTextPrewarmQueue,
  results : Array[MeasuredResult],
) -> Unit {
  for r in results {
    self.cached.set(r.key, (r.width, r.height))
  }
}

///|
/// Peeks up to `max_items` (defaulting to `policy.async_chunk_size`) along
/// with the owning `epoch` tag without advancing the queue cursor.
pub fn AsyncTextPrewarmQueue::peek_next_chunk(
  self : AsyncTextPrewarmQueue,
  max_items~ : Int32 = 0,
) -> (UInt64, Array[TextMeasureRequest]) {
  let limit = if max_items <= 0 {
    self.policy.async_chunk_size
  } else {
    max_items
  }
  let avail = self.pending_len()
  if avail <= 0 {
    return (self.epoch, [])
  }
  let take = if avail < limit { avail } else { limit }
  let chunk : Array[TextMeasureRequest] = Array(capacity=take)
  for i = 0; i < take; i = i + 1 {
    chunk.push(self.pending[self.cursor + i])
  }
  (self.epoch, chunk)
}

///|
/// Advances the queue cursor after a peeked chunk has been dispatched.
pub fn AsyncTextPrewarmQueue::consume_pending_prefix(
  self : AsyncTextPrewarmQueue,
  count : Int32,
) -> Unit {
  if count <= 0 {
    return
  }
  let avail = self.pending_len()
  let take = if avail < count { avail } else { count }
  self.cursor += take
  if self.cursor >= self.pending.length() {
    self.pending = []
    self.cursor = 0
  }
}

///|
/// Dequeues up to `max_items` (defaulting to `policy.async_chunk_size`) along
/// with the owning `epoch` tag for background shaping.
pub fn AsyncTextPrewarmQueue::take_next_chunk(
  self : AsyncTextPrewarmQueue,
  max_items~ : Int32 = 0,
) -> (UInt64, Array[TextMeasureRequest]) {
  let (ep, chunk) = self.peek_next_chunk(max_items~)
  self.consume_pending_prefix(chunk.length())
  (ep, chunk)
}

///|
/// Applies a completed worker measurement chunk if `batch_epoch == self.epoch`,
/// returning only entries whose dimensions changed beyond `relayout_epsilon`.
pub fn AsyncTextPrewarmQueue::ingest_measured_batch(
  self : AsyncTextPrewarmQueue,
  batch_epoch : UInt64,
  results : Array[MeasuredResult],
) -> IngestReport {
  if batch_epoch != self.epoch {
    return {
      stale_discarded: true,
      epoch: self.epoch,
      applied_count: 0,
      unchanged_count: 0,
      dirty_diffs: [],
    }
  }
  let dirty_diffs : Array[DirtyLayoutDiff] = []
  let mut applied_count = 0
  let mut unchanged_count = 0
  let eps = self.policy.relayout_epsilon
  for r in results {
    applied_count += 1
    match self.cached.get(r.key) {
      Some((old_w, old_h)) =>
        if (r.width - old_w).abs() > eps || (r.height - old_h).abs() > eps {
          self.cached.set(r.key, (r.width, r.height))
          dirty_diffs.push({
            key: r.key,
            old_w,
            old_h,
            new_w: r.width,
            new_h: r.height,
          })
        } else {
          unchanged_count += 1
        }
      None => {
        self.cached.set(r.key, (r.width, r.height))
        dirty_diffs.push({
          key: r.key,
          old_w: 0.0,
          old_h: 0.0,
          new_w: r.width,
          new_h: r.height,
        })
      }
    }
  }
  {
    stale_discarded: false,
    epoch: self.epoch,
    applied_count,
    unchanged_count,
    dirty_diffs,
  }
}
