///|
/// Portable OS platform/host facts returned by host bundles and `MemoryCapSource`.
pub(all) struct AppSysInfo {
  platform : String
  arch : String
  hostname : String
  locale : String
  os_version : String
  cpu_count : Int32
}

///|
/// Fine-grained persistent key-value store driver (`origin` / `defaults`).
pub(open) trait KvStorageDriver {
  fn kv_get(Self, String) -> String?
  fn kv_set(Self, String, String) -> Unit
  fn kv_remove(Self, String) -> Unit
  fn kv_clear(Self) -> Unit
  fn kv_keys(Self) -> Array[String]
}

///|
/// Deterministic in-memory `KvStorageDriver` for headless hosts and tests.
pub struct MemoryKvStorageDriver {
  priv entries : Map[String, String]
}

///|
pub fn MemoryKvStorageDriver::new() -> MemoryKvStorageDriver {
  { entries: Map([]), }
}

///|
pub extend MemoryKvStorageDriver with KvStorageDriver::{
  kv_get,
  kv_set,
  kv_remove,
  kv_clear,
  kv_keys,
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_get(self, k) {
  self.entries.get(k)
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_set(self, k, v) {
  self.entries[k] = v
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_remove(self, k) {
  self.entries.remove(k)
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_clear(self) {
  self.entries.clear()
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_keys(self) {
  let out : Array[String] = []
  self.entries.each(fn(k, _) { out.push(k) })
  out.sort()
  out
}

///|
/// Fine-grained platform keychain / encrypted secret store driver (`secrets`).
pub(open) trait SecretStoreDriver {
  fn secret_get(Self, String) -> Result[String?, String]
  fn secret_set(Self, String, String) -> Result[Unit, String]
  fn secret_delete(Self, String) -> Result[Bool, String]
}

///|
/// Deterministic in-memory `SecretStoreDriver` for headless hosts and tests.
pub struct MemorySecretStoreDriver {
  priv entries : Map[String, String]
}

///|
pub fn MemorySecretStoreDriver::new() -> MemorySecretStoreDriver {
  { entries: Map([]), }
}

///|
pub extend MemorySecretStoreDriver with SecretStoreDriver::{
  secret_get,
  secret_set,
  secret_delete,
}

///|
pub impl SecretStoreDriver for MemorySecretStoreDriver with fn secret_get(
  self,
  k,
) {
  Ok(self.entries.get(k))
}

///|
pub impl SecretStoreDriver for MemorySecretStoreDriver with fn secret_set(
  self,
  k,
  v,
) {
  self.entries[k] = v
  Ok(())
}

///|
pub impl SecretStoreDriver for MemorySecretStoreDriver with fn secret_delete(
  self,
  k,
) {
  let had = self.entries.contains(k)
  self.entries.remove(k)
  Ok(had)
}

///|
/// Fine-grained HTTP & streaming socket/WebSocket transport driver (`net` / `io`).
pub(open) trait NetIoDriver {
  fn net_start(Self, String, Bytes) -> Int32
  fn net_poll(Self) -> String?
  fn net_take_buffer(Self, Int32) -> Bytes?
  fn net_cancel(Self, Int32) -> Unit = _
  fn net_last_error(Self) -> String
  fn has_pending_io(Self) -> Bool
  fn io_open(Self, String, String, String) -> Int32
  fn io_send_text(Self, Int32, String) -> Unit
  fn io_send_bytes(Self, Int32, Bytes) -> Unit
  fn io_close(Self, Int32, Int32, String) -> Unit
  fn io_poll(Self) -> String?
  fn io_consume(Self, Int32) -> Unit = _
  fn io_bytes(Self, Int32) -> Bytes?
}

///|
impl NetIoDriver with fn net_cancel(_self, _handle) {
  ()
}

///|
impl NetIoDriver with fn io_consume(_self, _count) {
  ()
}

///|
/// Fine-grained native open/save file panel & streamed slice driver (`files`).
pub(open) trait FilePanelDriver {
  fn file_panel_open(Self, String) -> String
  fn file_panel_save(Self, String) -> String
  fn file_panel_info(Self) -> String
  fn file_panel_read_bytes(Self, Int32, Int64, Int32) -> Bytes
  /// Write `data` to picked file `index` at byte `offset`:
  /// - `offset == 0L` replaces/truncates the file with `data`;
  /// - `offset > 0L` patches/overwrites in-place starting at `offset`, preserving surrounding bytes.
  fn file_panel_write(Self, Int32, Int64, Bytes) -> Int32
  fn file_panel_poll_done(Self) -> String?
  fn file_panel_release(Self) -> Unit = _
  fn file_panel_has_pending(Self) -> Bool = _
}

///|
impl FilePanelDriver with fn file_panel_release(_self) {
  ()
}

///|
impl FilePanelDriver with fn file_panel_has_pending(_self) {
  false
}
