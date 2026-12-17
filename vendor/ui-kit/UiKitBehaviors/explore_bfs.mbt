///|
/// Bounded Breadth-First Search (BFS) state-space model checker (`explore_bfs`)
/// exploring interleavings of user messages and out-of-order pending async
/// command settlements with state deduplication, depth/state budgets, and
/// guaranteed shortest counterexample traces.

///|
#derive(Eq, Debug)
pub(all) enum ExploreResult[S, M] {
  Passed(explored_states~ : Int32, closed~ : Bool)
  Failed(reason~ : String, shortest_trace~ : Array[M], failing_state~ : S)
}

///|
#derive(Eq, Hash)
priv struct ExploreKey[S, C] {
  state : S
  pending : Array[C]
}

///|
priv struct ExploreNode[S, M, C] {
  state : S
  pending : Array[C]
  trace : Array[M]
  depth : Int32
}

///|
fn[T] array_without_index(items : Array[T], remove_idx : Int32) -> Array[T] {
  let out : Array[T] = []
  for i in 0..<items.length() {
    if i != remove_idx {
      out.push(items[i])
    }
  }
  out
}

///|
fn[T] array_append_one(items : Array[T], extra : T) -> Array[T] {
  let out = items.copy()
  out.push(extra)
  out
}

///|
fn[T] array_concat(base : Array[T], extra : Array[T]) -> Array[T] {
  if extra.length() == 0 {
    return base.copy()
  }
  let out = base.copy()
  for item in extra {
    out.push(item)
  }
  out
}

///|
/// Exhaustively explore reachable states of a state machine up to `max_depth`
/// transitions and `max_states` unique `(state, pending)` configurations.
///
/// At each frontier node, explores:
/// 1. Every user message returned by `messages(state)`.
/// 2. Every out-of-order settlement of every pending command `pending[i]` via
///    `settle(state, pending[i])`.
///
/// Because exploration proceeds strictly breadth-first by depth, the first
/// invariant or transition failure returned is guaranteed to carry a shortest
/// counterexample trace.
pub fn[S : Eq + Hash, M, C : Eq + Hash] explore_bfs(
  initial~ : S,
  initial_pending~ : Array[C] = [],
  messages~ : (S) -> Array[M],
  step~ : (S, M) -> (S, Array[C]),
  settle~ : (S, C) -> Array[M],
  invariant~ : (S) -> String?,
  transition~ : (S, M, S) -> String? = fn(_before, _msg, _after) { None },
  max_depth~ : Int32 = 16,
  max_states~ : Int32 = 4096,
) -> ExploreResult[S, M] {
  match invariant(initial) {
    Some(reason) =>
      return Failed(reason~, shortest_trace=[], failing_state=initial)
    None => ()
  }
  let depth_limit = if max_depth < 0 { 0 } else { max_depth }
  let state_limit = if max_states < 1 { 1 } else { max_states }
  let init_pending = initial_pending.copy()
  let visited : Map[ExploreKey[S, C], Bool] = Map([])
  visited[{ state: initial, pending: init_pending, }] = true
  let queue : Array[ExploreNode[S, M, C]] = [
    { state: initial, pending: init_pending, trace: [], depth: 0, },
  ]
  let mut q_head = 0
  let mut closed = true
  while q_head < queue.length() {
    let node = queue[q_head]
    q_head = q_head + 1
    let candidates : Array[(M, Array[C])] = []
    for msg in messages(node.state) {
      candidates.push((msg, node.pending))
    }
    for i in 0..<node.pending.length() {
      let cmd = node.pending[i]
      let rest_pending = array_without_index(node.pending, i)
      for settle_msg in settle(node.state, cmd) {
        candidates.push((settle_msg, rest_pending))
      }
    }
    if node.depth >= depth_limit {
      for cand in candidates {
        let (msg, base_pending) = cand
        let (next_state, spawned) = step(node.state, msg)
        let next_pending = array_concat(base_pending, spawned)
        let key : ExploreKey[S, C] = {
          state: next_state,
          pending: next_pending,
        }
        if !visited.contains(key) {
          closed = false
          break
        }
      }
      continue
    }
    for cand in candidates {
      let (msg, base_pending) = cand
      let (next_state, spawned) = step(node.state, msg)
      let next_trace = array_append_one(node.trace, msg)
      match transition(node.state, msg, next_state) {
        Some(reason) =>
          return Failed(
            reason~,
            shortest_trace=next_trace,
            failing_state=next_state,
          )
        None => ()
      }
      match invariant(next_state) {
        Some(reason) =>
          return Failed(
            reason~,
            shortest_trace=next_trace,
            failing_state=next_state,
          )
        None => ()
      }
      let next_pending = array_concat(base_pending, spawned)
      let key : ExploreKey[S, C] = { state: next_state, pending: next_pending, }
      if !visited.contains(key) {
        if visited.length() >= state_limit {
          closed = false
        } else {
          visited[key] = true
          queue.push({
            state: next_state,
            pending: next_pending,
            trace: next_trace,
            depth: node.depth + 1,
          })
        }
      }
    }
  }
  Passed(explored_states=visited.length(), closed~)
}

///|
/// Convenience wrapper over `explore_bfs` for pure synchronous state machines
/// that emit no pending async commands.
pub fn[S : Eq + Hash, M] explore_bfs_pure(
  initial~ : S,
  messages~ : (S) -> Array[M],
  step~ : (S, M) -> S,
  invariant~ : (S) -> String?,
  transition~ : (S, M, S) -> String? = fn(_before, _msg, _after) { None },
  max_depth~ : Int32 = 16,
  max_states~ : Int32 = 4096,
) -> ExploreResult[S, M] {
  explore_bfs(
    initial~,
    messages~,
    step=fn(s, m) { (step(s, m), ([] : Array[Unit])) },
    settle=fn(_s, _c) { [] },
    invariant~,
    transition~,
    max_depth~,
    max_states~,
  )
}
