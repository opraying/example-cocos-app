///|
let next_surface_slot_id : Ref[Int32] = Ref(1)

///|
/// Zero-FFI strongly-typed witness key for recovering a live platform surface
/// `S` (such as `AppKitSurface`, `GtkSurface`, `UIKitSurface`, or `MockNativeHost`)
/// from an erased `HostOps[Node]` / `UiHostSession[Node]` without unsafe casts.
pub struct SurfaceSlot[S] {
  priv id : Int32
  name : String
  priv cell : Ref[S?]
}

///|
/// Type-erased surface box produced by `SurfaceSlot::pack`, recoverable only
/// through the originating `SurfaceSlot[S]`.
pub struct SurfaceDyn {
  priv slot_id : Int32
  priv write : () -> Unit
}

///|
pub fn[S] SurfaceSlot::new(name : String) -> SurfaceSlot[S] {
  let id = next_surface_slot_id.val
  next_surface_slot_id.val = id + 1
  { id, name, cell: Ref(None), }
}

///|
pub fn[S] SurfaceSlot::id(self : SurfaceSlot[S]) -> Int32 {
  self.id
}

///|
pub fn[S] SurfaceSlot::name(self : SurfaceSlot[S]) -> String {
  self.name
}

///|
pub fn[S] SurfaceSlot::pack(self : SurfaceSlot[S], value : S) -> SurfaceDyn {
  let cell = self.cell
  { slot_id: self.id, write: fn() { cell.val = Some(value) }, }
}

///|
pub fn[S] SurfaceSlot::unpack(self : SurfaceSlot[S], box : SurfaceDyn) -> S? {
  if box.slot_id != self.id {
    return None
  }
  self.cell.val = None
  (box.write)()
  let out = self.cell.val
  self.cell.val = None
  out
}
