///|
/// Portable OS PTY traits (`PtyDriver`, `PtyHandle`), deterministic `MemoryPtyDriver`,
/// and `PtyHost` coordinator (`caps/terminal`).

///|
#derive(Eq)
pub(all) struct PtySize {
  cols : Int32
  rows : Int32
}

///|
pub fn PtySize::new(cols~ : Int32 = 80, rows~ : Int32 = 24) -> PtySize {
  {
    cols: if cols > 0 {
      cols
    } else {
      80
    },
    rows: if rows > 0 {
      rows
    } else {
      24
    },
  }
}

///|
pub(all) struct PtySpawnSpec {
  program : String
  args : Array[String]
  cwd : String?
  env : Map[String, String]
  cols : Int32
  rows : Int32
}

///|
pub fn PtySpawnSpec::new(
  program : String,
  args~ : Array[String] = [],
  cwd~ : String? = None,
  env~ : Map[String, String] = Map([]),
  cols~ : Int32 = 80,
  rows~ : Int32 = 24,
) -> PtySpawnSpec {
  {
    program,
    args,
    cwd,
    env,
    cols: if cols > 0 {
      cols
    } else {
      80
    },
    rows: if rows > 0 {
      rows
    } else {
      24
    },
  }
}

///|
pub(open) trait PtyHandle {
  fn pid(Self) -> Int32
  fn write(Self, Bytes) -> Result[Int32, String]
  fn read(Self, Int32) -> Bytes
  fn resize(Self, Int32, Int32) -> Result[Unit, String]
  fn try_wait(Self) -> Int32?
  fn close(Self) -> Unit
}

///|
pub(open) trait PtyDriver {
  fn is_supported(Self) -> Bool
  fn backend_name(Self) -> String
  fn spawn(Self, PtySpawnSpec) -> Result[&PtyHandle, String]
}

///|
pub struct MemoryPtyHandle {
  priv proc_id : Int32
  priv mut size : PtySize
  priv writes : Array[Bytes]
  priv mut output_buf : Bytes
  priv mut exit_code : Int32?
  priv mut closed : Bool
}

///|
pub fn MemoryPtyHandle::new(
  pid : Int32,
  cols : Int32,
  rows : Int32,
) -> MemoryPtyHandle {
  {
    proc_id: pid,
    size: PtySize::new(cols~, rows~),
    writes: [],
    output_buf: b"",
    exit_code: None,
    closed: false,
  }
}

///|
pub fn MemoryPtyHandle::push_output(
  self : MemoryPtyHandle,
  data : Bytes,
) -> Unit {
  if data.length() == 0 {
    return
  }
  let a = self.output_buf
  let total = a.length() + data.length()
  self.output_buf = Bytes::makei(total, fn(i) {
    if i < a.length() {
      a[i]
    } else {
      data[i - a.length()]
    }
  })
}

///|
pub fn MemoryPtyHandle::size(self : MemoryPtyHandle) -> PtySize {
  self.size
}

///|
pub fn MemoryPtyHandle::written_chunks(self : MemoryPtyHandle) -> Array[Bytes] {
  self.writes.copy()
}

///|
pub impl PtyHandle for MemoryPtyHandle with fn pid(self) {
  self.proc_id
}

///|
pub impl PtyHandle for MemoryPtyHandle with fn write(self, data) {
  if self.closed {
    return Err("pty closed")
  }
  self.writes.push(data)
  // Echo written bytes to output buffer for deterministic loopback tests
  self.push_output(data)
  Ok(data.length())
}

///|
pub impl PtyHandle for MemoryPtyHandle with fn read(self, max_bytes) {
  if max_bytes <= 0 || self.output_buf.length() == 0 {
    return b""
  }
  let n = if max_bytes < self.output_buf.length() {
    max_bytes
  } else {
    self.output_buf.length()
  }
  let head = self.output_buf[0:n].to_owned()
  self.output_buf = self.output_buf[n:].to_owned()
  head
}

///|
pub impl PtyHandle for MemoryPtyHandle with fn resize(self, cols, rows) {
  if cols <= 0 || rows <= 0 {
    return Err("invalid PTY dimensions")
  }
  self.size = { cols, rows, }
  Ok(())
}

///|
pub impl PtyHandle for MemoryPtyHandle with fn try_wait(self) {
  self.exit_code
}

///|
pub impl PtyHandle for MemoryPtyHandle with fn close(self) {
  self.closed = true
  self.exit_code = Some(0)
}

///|
pub struct MemoryPtyDriver {
  priv mut next_pid : Int32
  priv spawned : Array[PtySpawnSpec]
}

///|
pub fn MemoryPtyDriver::new() -> MemoryPtyDriver {
  { next_pid: 2000, spawned: [], }
}

///|
pub fn MemoryPtyDriver::spawned_specs(
  self : MemoryPtyDriver,
) -> Array[PtySpawnSpec] {
  self.spawned.copy()
}

///|
pub impl PtyDriver for MemoryPtyDriver with fn is_supported(_self) {
  true
}

///|
pub impl PtyDriver for MemoryPtyDriver with fn backend_name(_self) {
  "memory-pty"
}

///|
pub impl PtyDriver for MemoryPtyDriver with fn spawn(self, spec) {
  if spec.program == "" {
    return Err("pty program must not be empty")
  }
  self.spawned.push(spec)
  let pid = self.next_pid
  self.next_pid += 1
  Ok(MemoryPtyHandle::new(pid, spec.cols, spec.rows))
}

///|
pub struct PtyHost {
  priv driver : &PtyDriver
  priv mut next_id : Int32
  priv handles : Map[Int32, &PtyHandle]
}

///|
pub fn[D : PtyDriver] PtyHost::new(driver : D) -> PtyHost {
  { driver, next_id: 1, handles: Map([]), }
}

///|
pub fn PtyHost::new_dyn(driver : &PtyDriver) -> PtyHost {
  { driver, next_id: 1, handles: Map([]), }
}

///|
pub fn PtyHost::backend_name(self : PtyHost) -> String {
  self.driver.backend_name()
}

///|
pub fn PtyHost::active_count(self : PtyHost) -> Int32 {
  self.handles.length()
}

///|
pub fn PtyHost::open(
  self : PtyHost,
  spec : PtySpawnSpec,
) -> Result[Int32, String] {
  match self.driver.spawn(spec) {
    Ok(h) => {
      let id = self.next_id
      self.next_id += 1
      self.handles.set(id, h)
      Ok(id)
    }
    Err(e) => Err(e)
  }
}

///|
pub fn PtyHost::write(
  self : PtyHost,
  id : Int32,
  data : Bytes,
) -> Result[Int32, String] {
  match self.handles.get(id) {
    Some(h) => h.write(data)
    None => Err("unknown pty id \{id}")
  }
}

///|
pub fn PtyHost::read(
  self : PtyHost,
  id : Int32,
  max_bytes~ : Int32 = 4096,
) -> Bytes {
  match self.handles.get(id) {
    Some(h) => h.read(max_bytes)
    None => b""
  }
}

///|
pub fn PtyHost::resize(
  self : PtyHost,
  id : Int32,
  cols : Int32,
  rows : Int32,
) -> Result[Unit, String] {
  match self.handles.get(id) {
    Some(h) => h.resize(cols, rows)
    None => Err("unknown pty id \{id}")
  }
}

///|
pub fn PtyHost::try_wait(self : PtyHost, id : Int32) -> Int32? {
  match self.handles.get(id) {
    Some(h) => h.try_wait()
    None => None
  }
}

///|
pub fn PtyHost::close(self : PtyHost, id : Int32) -> Bool {
  match self.handles.get(id) {
    Some(h) => {
      h.close()
      ignore(self.handles.remove(id))
      true
    }
    None => false
  }
}

///|
pub fn PtyHost::close_all(self : PtyHost) -> Unit {
  self.handles.each(fn(_id, h) { h.close() })
  self.handles.clear()
}
