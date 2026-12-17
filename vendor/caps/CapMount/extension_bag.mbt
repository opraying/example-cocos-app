///|
let next_ext_tag_id : Ref[Int32] = Ref(1)

///|
/// Zero-FFI strongly-typed extension key for attaching optional domain metadata
/// (such as platform views or native addon declarations) onto extensible bags
/// without leaking concrete types across generic capability packages.
pub struct ExtensionTag[T] {
  priv id : Int32
  name : String
  priv cell : Ref[T?]
}

///|
/// Type-erased extension entry stored inside an `ExtensionBag`, recoverable only
/// through its originating `ExtensionTag[T]`.
pub struct AnyExtension {
  priv tag_id : Int32
  name : String
  priv write : () -> Unit
}

///|
pub fn[T] ExtensionTag::new(name : String) -> ExtensionTag[T] {
  let id = next_ext_tag_id.val
  next_ext_tag_id.val = id + 1
  { id, name, cell: Ref(None), }
}

///|
pub fn[T] ExtensionTag::id(self : ExtensionTag[T]) -> Int32 {
  self.id
}

///|
pub fn[T] ExtensionTag::name(self : ExtensionTag[T]) -> String {
  self.name
}

///|
pub fn[T] ExtensionTag::pack(self : ExtensionTag[T], value : T) -> AnyExtension {
  let cell = self.cell
  { tag_id: self.id, name: self.name, write: fn() { cell.val = Some(value) }, }
}

///|
pub fn[T] ExtensionTag::unpack(
  self : ExtensionTag[T],
  ext : AnyExtension,
) -> T? {
  if ext.tag_id != self.id {
    return None
  }
  self.cell.val = None
  (ext.write)()
  let out = self.cell.val
  self.cell.val = None
  out
}

///|
/// Heterogenous collection of typed extension values keyed by `ExtensionTag[T]`.
pub struct ExtensionBag {
  priv entries : Array[AnyExtension]
}

///|
pub fn ExtensionBag::new() -> ExtensionBag {
  { entries: [], }
}

///|
pub fn[T] ExtensionBag::add(
  self : ExtensionBag,
  tag : ExtensionTag[T],
  value : T,
) -> Unit {
  self.entries.push(tag.pack(value))
}

///|
pub fn[T] ExtensionBag::get_all(
  self : ExtensionBag,
  tag : ExtensionTag[T],
) -> Array[T] {
  let out : Array[T] = []
  for ext in self.entries {
    if tag.unpack(ext) is Some(v) {
      out.push(v)
    }
  }
  out
}

///|
/// Return the first attached value matching `tag`, without allocating an array.
pub fn[T] ExtensionBag::get_first(
  self : ExtensionBag,
  tag : ExtensionTag[T],
) -> T? {
  for ext in self.entries {
    if tag.unpack(ext) is Some(v) {
      return Some(v)
    }
  }
  None
}

///|
pub fn ExtensionBag::merge(self : ExtensionBag, other : ExtensionBag) -> Unit {
  if physical_equal(self.entries, other.entries) {
    self.entries.append(other.entries.copy())
    return
  }
  self.entries.append(other.entries)
}

///|
pub fn ExtensionBag::copy(self : ExtensionBag) -> ExtensionBag {
  { entries: self.entries.copy(), }
}

///|
pub fn ExtensionBag::is_empty(self : ExtensionBag) -> Bool {
  self.entries.is_empty()
}

///|
pub fn ExtensionBag::length(self : ExtensionBag) -> Int32 {
  self.entries.length()
}
