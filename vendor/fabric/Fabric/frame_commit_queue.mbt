///|
/// Zero-FFI single-commit frame coalescing queue (`FrameCommitQueue`):
/// coalesces asynchronous visual deliveries (decoded images, canvas bitmaps,
/// text updates) per node key in insertion order with last-write-wins semantics
/// so at most one native transaction commit runs per frame.

///|
/// Coalesces async visual deliveries per `Int32` node key so at most one
/// host transaction commit executes per frame.
pub struct FrameCommitQueue {
  priv order : Array[Int32]
  /// `key -> index` into `slots` (one hash op per enqueue instead of
  /// `contains` + `set`).
  priv index : Map[Int32, Int32]
  /// Pending actions in first-enqueue order (parallel to `order`).
  priv mut slots : Array[() -> Unit]
  /// Recycled action array from the previous drain (double buffer).
  priv mut spare : Array[() -> Unit]?
  priv mut total_commits : Int32
  priv mut total_actions : Int32
}

///|
/// Construct an empty `FrameCommitQueue`.
pub fn FrameCommitQueue::new() -> FrameCommitQueue {
  {
    order: [],
    index: Map([]),
    slots: [],
    spare: None,
    total_commits: 0,
    total_actions: 0,
  }
}

///|
/// Enqueue an async visual update keyed by `key` (last-write-wins within a frame,
/// preserving first-enqueue insertion order).
pub fn FrameCommitQueue::enqueue(
  self : FrameCommitQueue,
  key : Int32,
  action : () -> Unit,
) -> Unit {
  match self.index.get(key) {
    Some(i) => self.slots[i] = action
    None => {
      self.index.set(key, self.slots.length())
      self.order.push(key)
      self.slots.push(action)
    }
  }
}

///|
/// Return the number of distinct pending node keys queued for the next commit.
pub fn FrameCommitQueue::pending_len(self : FrameCommitQueue) -> Int32 {
  self.order.length()
}

///|
/// Return the cumulative number of non-empty commits drained.
pub fn FrameCommitQueue::total_commits(self : FrameCommitQueue) -> Int32 {
  self.total_commits
}

///|
/// Return the cumulative number of coalesced actions executed.
pub fn FrameCommitQueue::total_actions(self : FrameCommitQueue) -> Int32 {
  self.total_actions
}

///|
/// Discard all pending unexecuted actions without running them.
pub fn FrameCommitQueue::clear(self : FrameCommitQueue) -> Unit {
  self.order.clear()
  self.index.clear()
  self.slots.clear()
}

///|
/// Drain all coalesced deliveries inside a single `commit_scope` (e.g. a quiet
/// Core Animation transaction or batched DOM/GTK/Win32 commit). Returns the
/// number of executed actions (`0` when empty, without invoking `commit_scope`).
pub fn FrameCommitQueue::drain_in_single_commit(
  self : FrameCommitQueue,
  commit_scope : (() -> Unit) -> Unit,
) -> Int32 {
  if self.order.is_empty() {
    return 0
  }
  // Swap the pending actions out (re-entrant enqueues during `commit_scope`
  // land in the next frame) and reuse the previous frame's array.
  let batch = self.slots
  self.slots = match self.spare {
    Some(arr) => {
      self.spare = None
      arr
    }
    None => []
  }
  self.order.clear()
  self.index.clear()
  let count = batch.length()
  commit_scope(fn() {
    for act in batch {
      act()
    }
  })
  batch.clear()
  self.spare = Some(batch)
  self.total_commits += 1
  self.total_actions += count
  count
}
