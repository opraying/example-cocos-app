///|
/// Portable subprocess spawning with allowlist policy, 8 MiB output cap, and
/// process-tree isolation specification (`POSIX setpgid` / `Win32 JobObject`).

///|
pub const DEFAULT_MAX_OUTPUT_BYTES : Int32 = 8 * 1024 * 1024

///|
#derive(Eq, Debug)
pub(all) enum ProcessIsolation {
  ProcessGroup
  JobObject
  None
}

///|
#derive(Eq, Debug)
pub(all) struct ProcessSpec {
  command : String
  args : Array[String]
  cwd : String?
  env : Map[String, String]
  clear_env : Bool
  max_output_bytes : Int32
  timeout_ms : Int32
  isolation : ProcessIsolation
}

///|
pub fn ProcessSpec::new(
  command : String,
  args~ : Array[String] = [],
  cwd~ : String? = None,
  env~ : Map[String, String] = Map([]),
  clear_env~ : Bool = true,
  max_output_bytes~ : Int32 = DEFAULT_MAX_OUTPUT_BYTES,
  timeout_ms~ : Int32 = 30000,
  isolation~ : ProcessIsolation = ProcessGroup,
) -> ProcessSpec {
  {
    command,
    args,
    cwd,
    env,
    clear_env,
    max_output_bytes: if max_output_bytes > 0 {
      max_output_bytes
    } else {
      DEFAULT_MAX_OUTPUT_BYTES
    },
    timeout_ms: if timeout_ms > 0 {
      timeout_ms
    } else {
      30000
    },
    isolation,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ProcessOutput {
  exit_code : Int32
  stdout : Bytes
  stderr : Bytes
  truncated : Bool
}

///|
pub(open) trait ProcessHandle {
  fn pid(Self) -> Int32
  fn isolation(Self) -> ProcessIsolation
  fn write_stdin(Self, Bytes) -> Result[Int32, String]
  fn read_stdout(Self, Int32) -> Bytes
  fn read_stderr(Self, Int32) -> Bytes
  fn try_wait(Self) -> Int32?
  fn kill_tree(Self) -> Bool
}

///|
pub(open) trait ProcessDriver {
  fn is_supported(Self) -> Bool
  fn run(Self, ProcessSpec) -> Result[ProcessOutput, String]
  fn spawn(Self, ProcessSpec) -> Result[&ProcessHandle, String]
}

///|
pub struct MemoryProcessHandle {
  priv proc_id : Int32
  priv iso : ProcessIsolation
  priv mut exit_code : Int32?
  priv stdin_log : Array[Bytes]
  priv mut stdout_buf : Bytes
  priv mut stderr_buf : Bytes
  priv mut killed : Bool
}

///|
pub fn MemoryProcessHandle::new(
  pid : Int32,
  isolation : ProcessIsolation,
  stdout~ : Bytes = b"",
  stderr~ : Bytes = b"",
  exit_code~ : Int32? = Some(0),
) -> MemoryProcessHandle {
  {
    proc_id: pid,
    iso: isolation,
    exit_code,
    stdin_log: [],
    stdout_buf: stdout,
    stderr_buf: stderr,
    killed: false,
  }
}

///|
pub fn MemoryProcessHandle::was_killed(self : MemoryProcessHandle) -> Bool {
  self.killed
}

///|
pub fn MemoryProcessHandle::stdin_writes(
  self : MemoryProcessHandle,
) -> Array[Bytes] {
  self.stdin_log.copy()
}

///|
pub impl ProcessHandle for MemoryProcessHandle with fn pid(self) {
  self.proc_id
}

///|
pub impl ProcessHandle for MemoryProcessHandle with fn isolation(self) {
  self.iso
}

///|
pub impl ProcessHandle for MemoryProcessHandle with fn write_stdin(self, data) {
  if self.killed {
    return Err("process already terminated")
  }
  self.stdin_log.push(data)
  Ok(data.length())
}

///|
fn take_prefix_bytes(buf : Bytes, max_bytes : Int32) -> (Bytes, Bytes) {
  if max_bytes <= 0 || buf.length() == 0 {
    return (b"", buf)
  }
  if buf.length() <= max_bytes {
    (buf, b"")
  } else {
    (buf[0:max_bytes].to_owned(), buf[max_bytes:].to_owned())
  }
}

///|
pub impl ProcessHandle for MemoryProcessHandle with fn read_stdout(
  self,
  max_bytes,
) {
  let (head, rest) = take_prefix_bytes(self.stdout_buf, max_bytes)
  self.stdout_buf = rest
  head
}

///|
pub impl ProcessHandle for MemoryProcessHandle with fn read_stderr(
  self,
  max_bytes,
) {
  let (head, rest) = take_prefix_bytes(self.stderr_buf, max_bytes)
  self.stderr_buf = rest
  head
}

///|
pub impl ProcessHandle for MemoryProcessHandle with fn try_wait(self) {
  self.exit_code
}

///|
pub impl ProcessHandle for MemoryProcessHandle with fn kill_tree(self) {
  self.killed = true
  self.exit_code = Some(-9)
  true
}

///|
pub struct MemoryProcessDriver {
  priv mut next_pid : Int32
  priv canned_outputs : Map[String, ProcessOutput]
  priv ran_specs : Array[ProcessSpec]
}

///|
pub fn MemoryProcessDriver::new() -> MemoryProcessDriver {
  { next_pid: 1000, canned_outputs: Map([]), ran_specs: [], }
}

///|
pub fn MemoryProcessDriver::set_output(
  self : MemoryProcessDriver,
  command : String,
  output : ProcessOutput,
) -> Unit {
  self.canned_outputs.set(command, output)
}

///|
pub fn MemoryProcessDriver::ran_commands(
  self : MemoryProcessDriver,
) -> Array[String] {
  let out : Array[String] = []
  for s in self.ran_specs {
    out.push(s.command)
  }
  out
}

///|
pub impl ProcessDriver for MemoryProcessDriver with fn is_supported(_self) {
  true
}

///|
pub impl ProcessDriver for MemoryProcessDriver with fn run(self, spec) {
  self.ran_specs.push(spec)
  match self.canned_outputs.get(spec.command) {
    Some(out) => {
      let cap = spec.max_output_bytes
      let mut trunc = out.truncated
      let stdout = if out.stdout.length() > cap {
        trunc = true
        out.stdout[0:cap].to_owned()
      } else {
        out.stdout
      }
      let stderr = if out.stderr.length() > cap {
        trunc = true
        out.stderr[0:cap].to_owned()
      } else {
        out.stderr
      }
      Ok({ exit_code: out.exit_code, stdout, stderr, truncated: trunc, })
    }
    None => Ok({ exit_code: 0, stdout: b"", stderr: b"", truncated: false, })
  }
}

///|
pub impl ProcessDriver for MemoryProcessDriver with fn spawn(self, spec) {
  self.ran_specs.push(spec)
  let pid = self.next_pid
  self.next_pid += 1
  let (out_b, err_b, code) = match self.canned_outputs.get(spec.command) {
    Some(o) => (o.stdout, o.stderr, Some(o.exit_code))
    None => (b"", b"", None)
  }
  Ok(
    MemoryProcessHandle::new(
      pid,
      spec.isolation,
      stdout=out_b,
      stderr=err_b,
      exit_code=code,
    ),
  )
}

///|
pub struct ProcessHost {
  priv driver : &ProcessDriver
  priv allowlist : Array[String]
}

///|
pub fn[D : ProcessDriver] ProcessHost::new(
  driver : D,
  allowlist~ : Array[String] = [],
) -> ProcessHost {
  { driver, allowlist: allowlist.copy(), }
}

///|
pub fn ProcessHost::new_dyn(
  driver : &ProcessDriver,
  allowlist~ : Array[String] = [],
) -> ProcessHost {
  { driver, allowlist: allowlist.copy(), }
}

///|
fn ProcessHost::check_policy(
  self : ProcessHost,
  spec : ProcessSpec,
) -> Result[Unit, String] {
  if spec.command == "" || spec.command.contains("\u0000") {
    return Err("invalid process command")
  }
  match spec.cwd {
    Some(c) if c.contains("\u0000") || c.contains("..") =>
      return Err("unsafe cwd path")
    _ => ()
  }
  if self.allowlist.length() > 0 {
    let mut allowed = false
    for item in self.allowlist {
      if item == spec.command {
        allowed = true
        break
      }
    }
    if !allowed {
      return Err("command '\{spec.command}' denied by allowlist")
    }
  }
  Ok(())
}

///|
pub fn ProcessHost::run(
  self : ProcessHost,
  spec : ProcessSpec,
) -> Result[ProcessOutput, String] {
  match self.check_policy(spec) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.driver.run(spec)
}

///|
pub fn ProcessHost::spawn(
  self : ProcessHost,
  spec : ProcessSpec,
) -> Result[&ProcessHandle, String] {
  match self.check_policy(spec) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.driver.spawn(spec)
}
