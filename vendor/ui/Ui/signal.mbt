/// - **Overlay**: raii-async — Zero-FFI universal existential witness (`SlotKey`/`Dyn`) and re-exported `opraying/reactive` push-pull reactive graph (`Graph`, `Signal`, `ReadSignal`, `Memo`, `LazyMemo`, `PathStore`, `Owner`, `batch`, `select`).

///|
let next_slot_key_id : Ref[Int32] = Ref(1)

///|
/// Allocate a fresh monotonic unique integer id for keys, commands, queries, or instances.
pub fn alloc_id() -> Int32 {
  let id = next_slot_key_id.val
  next_slot_key_id.val = id + 1
  id
}

///|
/// Zero-FFI type-safe existential witness key (`native + js`).
/// Packs and unpacks values of type `T` through a private typed cell in O(1) without `%identity`.
pub struct SlotKey[T] {
  priv id : Int32
  priv cell : Ref[T?]
}

///|
/// Type-erased value produced by `SlotKey::pack`, recoverable only by the originating `SlotKey[T]`.
pub struct Dyn {
  priv key_id : Int32
  priv write : () -> Unit
}

///|
/// Create a unique `SlotKey[T]` witness.
pub fn[T] SlotKey::new() -> SlotKey[T] {
  { id: alloc_id(), cell: Ref(None), }
}

///|
/// Return the unique numeric identifier of this `SlotKey`.
pub fn[T] SlotKey::id(self : SlotKey[T]) -> Int32 {
  self.id
}

///|
/// Pack a typed `value` into a `Dyn` container keyed by `self`.
pub fn[T] SlotKey::pack(self : SlotKey[T], value : T) -> Dyn {
  let cell = self.cell
  { key_id: self.id, write: () => cell.val = Some(value), }
}

///|
/// Unpack `box` back into `T` if and only if it was packed by `self`.
pub fn[T] SlotKey::unpack(self : SlotKey[T], box : Dyn) -> T? {
  if box.key_id != self.id {
    return None
  }
  self.cell.val = None
  (box.write)()
  let out = self.cell.val
  self.cell.val = None
  out
}

///|
pub using @Reactive {
  type ContextKey,
  type Graph,
  type Kind,
  type LazyMemo,
  type Memo,
  type NodeInfo,
  type Owner,
  type PathNode,
  type PathStep,
  type PathStore,
  type PathVal,
  type ReactiveEffect,
  type ReadSignal,
  type Signal,
  type Stats,
  batch,
  create_effect,
  create_render_effect,
  longest_increasing_subsequence,
  on_cleanup,
  provide_context,
  unowned,
  untrack,
  use_context,
  with_owner,
  with_root,
}
