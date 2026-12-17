///|
/// Deterministic canonical ustar `.tar` serializer/parser, SHA-256 hashing,
/// patch header parsing (`CAPSDLT1` / `BSDIFF40` / `Zstd`), pure-MoonBit
/// compact delta patch maker/applier, and strict `PatchPlan` verification.

///|
pub const STAGING_PREFIX : String = ".updater-"

///|
pub const TAR_BLOCK_SIZE : Int32 = 512

///|
#derive(Eq, Debug)
pub(all) enum TarEntryKind {
  Regular
  Directory
  Symlink
}

///|
#derive(Eq, Debug)
pub(all) struct TarEntry {
  path : String
  kind : TarEntryKind
  executable : Bool
  data : Bytes
  link_target : String
}

///|
pub fn TarEntry::dir(path : String) -> TarEntry {
  { path, kind: Directory, executable: false, data: b"", link_target: "", }
}

///|
pub fn TarEntry::file(
  path : String,
  data : Bytes,
  executable~ : Bool = false,
) -> TarEntry {
  { path, kind: Regular, executable, data, link_target: "", }
}

///|
pub fn TarEntry::symlink(path : String, target : String) -> TarEntry {
  { path, kind: Symlink, executable: false, data: b"", link_target: target, }
}

///|
fn tar_should_skip_name(name : String) -> Bool {
  name.has_prefix("._") || name.has_prefix(STAGING_PREFIX)
}

///|
pub fn tar_should_skip_path(path : String) -> Bool {
  for seg in path.split("/") {
    let s = seg.to_owned()
    if s != "" && tar_should_skip_name(s) {
      return true
    }
  }
  false
}

///|
fn normalize_tar_rel(path : String) -> String {
  let mut p = path
  while p.has_prefix("./") {
    p = p.clamped_view(start=2).to_owned()
  }
  while p.has_prefix("/") {
    p = p.clamped_view(start=1).to_owned()
  }
  while p.has_suffix("/") && p.length() > 0 {
    p = p.clamped_view(end=p.length() - 1).to_owned()
  }
  p
}

///|
fn write_ascii_bytes(
  buf : Array[Byte],
  off : Int32,
  max_len : Int32,
  raw : Bytes,
) -> Bool {
  if raw.length() > max_len {
    return false
  }
  for i in 0..<raw.length() {
    buf[off + i] = raw[i]
  }
  true
}

///|
fn write_octal_field(
  buf : Array[Byte],
  off : Int32,
  width : Int32,
  val : Int64,
) -> Unit raise UpdaterError {
  if val < 0L {
    raise TarError("negative tar numeric field")
  }
  let digits = width - 1
  let mut v = val
  for i = digits - 1; i >= 0; i = i - 1 {
    buf[off + i] = ('0'.to_int() + (v % 8L).to_int()).to_byte()
    v = v / 8L
  }
  if v != 0L {
    raise TarError("tar numeric value overflows \{digits} octal digits")
  }
  buf[off + digits] = b'\x00'
}

///|
fn split_ustar_name(full_name : String) -> (Bytes, Bytes) raise UpdaterError {
  let raw = @utf8.encode(full_name)
  if raw.length() <= 100 {
    return (b"", raw)
  }
  if raw.length() > 256 {
    raise TarError("tar path exceeds ustar 256-byte limit: \{full_name}")
  }
  let mut split_at = -1
  for i in 0..<raw.length() {
    if raw[i] == b'/' {
      let prefix_len = i
      let name_len = raw.length() - i - 1
      if prefix_len > 0 && prefix_len <= 155 && name_len > 0 && name_len <= 100 {
        split_at = i
      }
    }
  }
  if split_at < 0 {
    raise TarError("tar path cannot split into ustar prefix+name: \{full_name}")
  }
  (raw[0:split_at].to_owned(), raw[split_at + 1:raw.length()].to_owned())
}

///|
fn build_ustar_header(
  entry_name : String,
  kind : TarEntryKind,
  mode : Int64,
  size : Int64,
  link_target : String,
) -> Array[Byte] raise UpdaterError {
  let hdr = Array::make(TAR_BLOCK_SIZE, b'\x00')
  let (prefix_b, name_b) = split_ustar_name(entry_name)
  if !write_ascii_bytes(hdr, 0, 100, name_b) {
    raise TarError("name exceeds 100 bytes")
  }
  write_octal_field(hdr, 100, 8, mode)
  // Normalized uid=0, gid=0, mtime=0
  write_octal_field(hdr, 108, 8, 0L)
  write_octal_field(hdr, 116, 8, 0L)
  write_octal_field(hdr, 124, 12, size)
  write_octal_field(hdr, 136, 12, 0L)
  for i in 148..<156 {
    hdr[i] = b' '
  }
  hdr[156] = match kind {
    Regular => b'0'
    Symlink => b'2'
    Directory => b'5'
  }
  if kind is Symlink {
    let link_b = @utf8.encode(link_target)
    if !write_ascii_bytes(hdr, 157, 100, link_b) {
      raise TarError("symlink target exceeds 100 bytes")
    }
  }
  ignore(write_ascii_bytes(hdr, 257, 6, b"ustar\x00"))
  ignore(write_ascii_bytes(hdr, 263, 2, b"00"))
  ignore(write_ascii_bytes(hdr, 345, 155, prefix_b))
  let mut sum = 0L
  for i in 0..<TAR_BLOCK_SIZE {
    sum = sum + hdr[i].to_int().to_int64()
  }
  let mut v = sum
  for i = 5; i >= 0; i = i - 1 {
    hdr[148 + i] = ('0'.to_int() + (v % 8L).to_int()).to_byte()
    v = v / 8L
  }
  hdr[154] = b'\x00'
  hdr[155] = b' '
  hdr
}

///|
fn append_padded_blocks(out : Array[Byte], data : Bytes) -> Unit {
  for i in 0..<data.length() {
    out.push(data[i])
  }
  let rem = data.length() % TAR_BLOCK_SIZE
  if rem != 0 {
    for _ in 0..<(TAR_BLOCK_SIZE - rem) {
      out.push(b'\x00')
    }
  }
}

///|
pub fn compare_lex_utf8(a : String, b : String) -> Int32 {
  let alen = a.length()
  let blen = b.length()
  let mut i = 0
  let mut j = 0
  while i < alen && j < blen {
    let ua = a.code_unit_at(i).to_int()
    let ub = b.code_unit_at(j).to_int()
    if ua == ub && (ua < 0xD800 || ua > 0xDFFF) {
      i = i + 1
      j = j + 1
      continue
    }
    let (cpa, step_a) = if ua >= 0xD800 && ua <= 0xDBFF {
      if i + 1 < alen {
        let la = a.code_unit_at(i + 1).to_int()
        if la >= 0xDC00 && la <= 0xDFFF {
          (0x10000 + ((ua - 0xD800) << 10) + (la - 0xDC00), 2)
        } else {
          (0xFFFD, 1)
        }
      } else {
        (0xFFFD, 1)
      }
    } else if ua >= 0xDC00 && ua <= 0xDFFF {
      (0xFFFD, 1)
    } else {
      (ua, 1)
    }
    let (cpb, step_b) = if ub >= 0xD800 && ub <= 0xDBFF {
      if j + 1 < blen {
        let lb = b.code_unit_at(j + 1).to_int()
        if lb >= 0xDC00 && lb <= 0xDFFF {
          (0x10000 + ((ub - 0xD800) << 10) + (lb - 0xDC00), 2)
        } else {
          (0xFFFD, 1)
        }
      } else {
        (0xFFFD, 1)
      }
    } else if ub >= 0xDC00 && ub <= 0xDFFF {
      (0xFFFD, 1)
    } else {
      (ub, 1)
    }
    if cpa != cpb {
      return if cpa < cpb { -1 } else { 1 }
    }
    i = i + step_a
    j = j + step_b
  }
  if i < alen {
    1
  } else if j < blen {
    -1
  } else {
    0
  }
}

///|
/// Serialize `entries` deterministically into a canonical ustar `.tar` under
/// `root_name` (skipping `._*` and `.updater-*`, sorting paths by UTF-8
/// byte order, and normalizing `mtime=0`, `uid=0`, `gid=0`).
/// When `preserve_exec` is false (`delta::base`), regular files get `0o644`.
pub fn serialize_canonical_tar(
  root_name : String,
  entries : Array[TarEntry],
  preserve_exec~ : Bool = true,
) -> (Bytes, String) raise UpdaterError {
  let root = normalize_tar_rel(root_name)
  if root == "" {
    raise TarError("root_name must not be empty")
  }
  let cleaned : Array[TarEntry] = []
  for e in entries {
    let rel = normalize_tar_rel(e.path)
    if rel == "" {
      continue
    }
    if tar_should_skip_path(rel) {
      continue
    }
    cleaned.push({ ..e, path: rel, })
  }
  cleaned.sort_by(fn(a, b) { compare_lex_utf8(a.path, b.path) })
  let out : Array[Byte] = []
  let root_hdr = build_ustar_header("\{root}/", Directory, 0o755L, 0L, "")
  for b in root_hdr {
    out.push(b)
  }
  for e in cleaned {
    let full = "\{root}/\{e.path}"
    match e.kind {
      Directory => {
        let hdr = build_ustar_header("\{full}/", Directory, 0o755L, 0L, "")
        for b in hdr {
          out.push(b)
        }
      }
      Symlink => {
        let hdr = build_ustar_header(full, Symlink, 0o777L, 0L, e.link_target)
        for b in hdr {
          out.push(b)
        }
      }
      Regular => {
        let mode = if preserve_exec && e.executable { 0o755L } else { 0o644L }
        let sz = e.data.length().to_int64()
        let hdr = build_ustar_header(full, Regular, mode, sz, "")
        for b in hdr {
          out.push(b)
        }
        append_padded_blocks(out, e.data)
      }
    }
  }
  for _ in 0..<(TAR_BLOCK_SIZE * 2) {
    out.push(b'\x00')
  }
  let tar_bytes = Bytes::from_array(out[:])
  (tar_bytes, sha256_hex(tar_bytes))
}

///|
/// Serialize `entries` as canonical patch reference base (`root = "app"`, modes normalized).
pub fn serialize_base_tar(
  entries : Array[TarEntry],
) -> (Bytes, String) raise UpdaterError {
  serialize_canonical_tar("app", entries, preserve_exec=false)
}

///|
/// Serialize `entries` as installable canonical tree (`root = root_name`, preserving executable bit).
pub fn serialize_tree_tar(
  root_name : String,
  entries : Array[TarEntry],
) -> (Bytes, String) raise UpdaterError {
  serialize_canonical_tar(root_name, entries, preserve_exec=true)
}

///|
fn is_zero_block(tar : Bytes, off : Int32) -> Bool {
  for cur = tar[off:off + TAR_BLOCK_SIZE] {
    match cur {
      [u64le(a), u64le(b), u64le(c), u64le(d), .. rest] => {
        if (a | b | c | d) != 0UL {
          return false
        }
        continue rest
      }
      _ => break true
    }
  }
}

///|
fn read_c_string(tar : Bytes, off : Int32, max_len : Int32) -> String {
  let mut end = max_len
  for i in 0..<max_len {
    if tar[off + i] == b'\x00' {
      end = i
      break
    }
  }
  if end == 0 {
    return ""
  }
  @utf8.decode_lossy(tar[off:off + end])
}

///|
fn parse_octal_field(
  tar : Bytes,
  off : Int32,
  width : Int32,
) -> Int64 raise UpdaterError {
  let mut acc = 0L
  let mut saw_digit = false
  for i in 0..<width {
    let b = tar[off + i]
    if b == b'\x00' || b == b' ' {
      if saw_digit {
        break
      }
      continue
    }
    let c = b.to_int()
    if c < '0'.to_int() || c > '7'.to_int() {
      raise TarError("invalid octal digit in tar header")
    }
    saw_digit = true
    acc = (acc << 3) + (c - '0'.to_int()).to_int64()
  }
  acc
}

///|
fn verify_ustar_checksum(tar : Bytes, off : Int32) -> Unit raise UpdaterError {
  let expected = parse_octal_field(tar, off + 148, 8)
  let mut sum = 0L
  for i in 0..<TAR_BLOCK_SIZE {
    let b = if i >= 148 && i < 156 { b' ' } else { tar[off + i] }
    sum = sum + b.to_int().to_int64()
  }
  if sum != expected {
    raise TarError(
      "tar header checksum mismatch: got \{sum}, expected \{expected}",
    )
  }
}

///|
pub fn is_ustar_tar(data : Bytes) -> Bool {
  if data.length() < TAR_BLOCK_SIZE {
    return false
  }
  data[257] == b'u' &&
  data[258] == b's' &&
  data[259] == b't' &&
  data[260] == b'a' &&
  data[261] == b'r'
}

///|
/// Parse a ustar `.tar` archive into `TarEntry` records, validating checksums
/// and rejecting path-traversal (`..`) or absolute paths. Skips `._*` AppleDouble
/// entries.
pub fn parse_tar_entries(tar : Bytes) -> Array[TarEntry] raise UpdaterError {
  if tar.length() < TAR_BLOCK_SIZE || tar.length() % TAR_BLOCK_SIZE != 0 {
    raise TarError("tar length must be a non-zero multiple of 512")
  }
  let entries : Array[TarEntry] = []
  let mut off = 0
  while off + TAR_BLOCK_SIZE <= tar.length() {
    if is_zero_block(tar, off) {
      break
    }
    if !(tar[off + 257] == b'u' &&
      tar[off + 258] == b's' &&
      tar[off + 259] == b't' &&
      tar[off + 260] == b'a' &&
      tar[off + 261] == b'r') {
      raise TarError("missing ustar magic at offset \{off}")
    }
    verify_ustar_checksum(tar, off)
    let name_part = read_c_string(tar, off, 100)
    let prefix_part = read_c_string(tar, off + 345, 155)
    let full_raw = if prefix_part == "" {
      name_part
    } else {
      "\{prefix_part}/\{name_part}"
    }
    let mode = parse_octal_field(tar, off + 100, 8)
    let size = parse_octal_field(tar, off + 124, 12)
    let typeflag = tar[off + 156]
    let link_target = read_c_string(tar, off + 157, 100)
    off = off + TAR_BLOCK_SIZE
    let data_blocks = ((size + TAR_BLOCK_SIZE.to_int64() - 1L) /
      TAR_BLOCK_SIZE.to_int64()).to_int() *
      TAR_BLOCK_SIZE
    if off + data_blocks > tar.length() {
      raise TarError("truncated tar payload")
    }
    let payload = if size > 0L {
      tar[off:off + size.to_int()].to_owned()
    } else {
      b""
    }
    off = off + data_blocks
    if full_raw.has_prefix("/") {
      raise TarError("absolute tar path rejected: \{full_raw}")
    }
    let norm = normalize_tar_rel(full_raw)
    if norm == "" {
      continue
    }
    for seg in norm.split("/") {
      if seg.to_owned() == ".." {
        raise TarError("parent traversal rejected in tar: \{full_raw}")
      }
    }
    if tar_should_skip_path(norm) {
      continue
    }
    let kind = if typeflag == b'5' || full_raw.has_suffix("/") {
      Directory
    } else if typeflag == b'2' {
      Symlink
    } else {
      Regular
    }
    let executable = (mode & 0o111L) != 0L
    entries.push({ path: norm, kind, executable, data: payload, link_target, })
  }
  entries
}

///|
#derive(Eq, Debug)
pub(all) enum PatchKind {
  CapsDelta1
  Bsdiff40
  ZstdRef
}

///|
#derive(Eq, Debug)
pub(all) struct PatchHeader {
  kind : PatchKind
  base_size : Int64
  new_size : Int64
  ctrl_len : Int64
  diff_len : Int64
  window_log : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PatchPlan {
  from_version : String
  base_sha256 : String
  patch_sha256 : String
  patch_size : Int64
  result_sha256 : String
}

///|
fn read_u64_le(b : Bytes, off : Int32) -> UInt64 {
  let mut v = 0UL
  for i in 0..<8 {
    v = v | (b[off + i].to_uint64() << (i * 8))
  }
  v
}

///|
fn write_u64_le(out : Array[Byte], v : UInt64) -> Unit {
  for i in 0..<8 {
    out.push(((v >> (i * 8)) & 0xFFUL).to_int().to_byte())
  }
}

///|
fn read_bsdiff_offtin(b : Bytes, off : Int32) -> Int64 {
  let mut y = (b[off + 7].to_int64() & 0x7FL) << 56
  for i in 0..<7 {
    y = y | (b[off + i].to_int64() << (i * 8))
  }
  if (b[off + 7].to_int() & 0x80) != 0 {
    -y
  } else {
    y
  }
}

///|
/// Parse patch header (`CAPSDLT1` compact delta, `BSDIFF40`, or Zstandard frame).
pub fn parse_patch_header(patch : Bytes) -> PatchHeader raise UpdaterError {
  if patch.length() >= 4 &&
    patch[0] == b'\x28' &&
    patch[1] == b'\xb5' &&
    patch[2] == b'\x2f' &&
    patch[3] == b'\xfd' {
    if patch.length() < 5 {
      raise PatchError("truncated zstd frame header")
    }
    let fhd = patch[4].to_int()
    let single_seg = (fhd & 0x20) != 0
    let fcs_flag = (fhd >> 6) & 0x03
    let dict_flag = fhd & 0x03
    let mut pos = 5
    let mut window_log = 20
    if !single_seg {
      if pos >= patch.length() {
        raise PatchError("truncated zstd window descriptor")
      }
      let wd = patch[pos].to_int()
      window_log = 10 + (wd >> 3)
      pos = pos + 1
    }
    let dict_bytes = match dict_flag {
      0 => 0
      1 => 1
      2 => 2
      _ => 4
    }
    pos = pos + dict_bytes
    let fcs_bytes = match fcs_flag {
      0 => if single_seg { 1 } else { 0 }
      1 => 2
      2 => 4
      _ => 8
    }
    if pos + fcs_bytes > patch.length() {
      raise PatchError("truncated zstd frame content size")
    }
    let mut new_size = -1L
    if fcs_bytes == 1 {
      new_size = patch[pos].to_int64()
    } else if fcs_bytes == 2 {
      new_size = (patch[pos].to_int64() | (patch[pos + 1].to_int64() << 8)) +
        256L
    } else if fcs_bytes == 4 {
      new_size = patch[pos].to_int64() |
        (patch[pos + 1].to_int64() << 8) |
        (patch[pos + 2].to_int64() << 16) |
        (patch[pos + 3].to_int64() << 24)
    } else if fcs_bytes == 8 {
      new_size = read_u64_le(patch, pos).reinterpret_as_int64()
    }
    return {
      kind: ZstdRef,
      base_size: -1L,
      new_size,
      ctrl_len: 0L,
      diff_len: 0L,
      window_log,
    }
  }
  if patch.length() >= 40 &&
    patch[0] == b'H' &&
    patch[1] == b'O' &&
    patch[2] == b'L' &&
    patch[3] == b'T' &&
    patch[4] == b'D' &&
    patch[5] == b'L' &&
    patch[6] == b'T' &&
    patch[7] == b'1' {
    let base_size = read_u64_le(patch, 8).reinterpret_as_int64()
    let new_size = read_u64_le(patch, 16).reinterpret_as_int64()
    let ctrl_len = read_u64_le(patch, 24).reinterpret_as_int64()
    let diff_len = read_u64_le(patch, 32).reinterpret_as_int64()
    if base_size < 0L || new_size < 0L || ctrl_len < 0L || diff_len < 0L {
      raise PatchError("invalid negative size in CAPSDLT1 header")
    }
    return {
      kind: CapsDelta1,
      base_size,
      new_size,
      ctrl_len,
      diff_len,
      window_log: 0,
    }
  }
  if patch.length() >= 32 &&
    patch[0] == b'B' &&
    patch[1] == b'S' &&
    patch[2] == b'D' &&
    patch[3] == b'I' &&
    patch[4] == b'F' &&
    patch[5] == b'F' &&
    patch[6] == b'4' &&
    patch[7] == b'0' {
    let ctrl_len = read_bsdiff_offtin(patch, 8)
    let diff_len = read_bsdiff_offtin(patch, 16)
    let new_size = read_bsdiff_offtin(patch, 24)
    if ctrl_len < 0L || diff_len < 0L || new_size < 0L {
      raise PatchError("invalid BSDIFF40 header lengths")
    }
    return {
      kind: Bsdiff40,
      base_size: -1L,
      new_size,
      ctrl_len,
      diff_len,
      window_log: 0,
    }
  }
  raise PatchError("unrecognized patch magic header")
}

///|
/// Build a compact pure-MoonBit `CAPSDLT1` patch transforming `base` into `target`.
pub fn make_delta_patch(base : Bytes, target : Bytes) -> Bytes {
  let block = 32
  let index : Map[UInt64, Int32] = Map([])
  fn hash32(b : Bytes, off : Int32) -> UInt64 {
    let mut h = 14695981039346656037UL
    for i in 0..<32 {
      h = h ^ b[off + i].to_uint64()
      h = h * 1099511628211UL
    }
    h
  }
  if base.length() >= block {
    let mut i = 0
    while i + block <= base.length() {
      let h = hash32(base, i)
      if !index.contains(h) {
        index.set(h, i)
      }
      i = i + block
    }
  }
  let ctrl_buf : Array[Byte] = []
  let diff_buf : Array[Byte] = []
  let extra_buf : Array[Byte] = []
  let mut ctrl_count = 0UL
  let mut pos = 0
  let mut pending_extra_start = 0
  let mut old_cursor = 0
  while pos < target.length() {
    let mut matched_old = -1
    if pos + block <= target.length() {
      let h = hash32(target, pos)
      match index.get(h) {
        Some(cand) => {
          let mut eq = true
          for k in 0..<block {
            if base[cand + k] != target[pos + k] {
              eq = false
              break
            }
          }
          if eq {
            matched_old = cand
          }
        }
        None => ()
      }
    }
    if matched_old >= 0 {
      let mut copy_len = block
      while pos + copy_len < target.length() &&
            matched_old + copy_len < base.length() &&
            base[matched_old + copy_len] == target[pos + copy_len] {
        copy_len = copy_len + 1
      }
      let extra_len = pos - pending_extra_start
      for j in pending_extra_start..<pos {
        extra_buf.push(target[j])
      }
      write_u64_le(ctrl_buf, matched_old.to_uint64())
      write_u64_le(ctrl_buf, copy_len.to_uint64())
      write_u64_le(ctrl_buf, 0UL)
      write_u64_le(ctrl_buf, extra_len.to_uint64())
      ctrl_count = ctrl_count + 1UL
      pos = pos + copy_len
      old_cursor = matched_old + copy_len
      pending_extra_start = pos
    } else {
      if old_cursor + block <= base.length() && pos + block <= target.length() {
        let mut same = 0
        for k in 0..<block {
          if base[old_cursor + k] == target[pos + k] {
            same = same + 1
          }
        }
        if same >= 16 {
          let extra_len = pos - pending_extra_start
          for j in pending_extra_start..<pos {
            extra_buf.push(target[j])
          }
          let diff_len = block
          for k in 0..<diff_len {
            let d = (target[pos + k].to_int() - base[old_cursor + k].to_int()) &
              0xFF
            diff_buf.push(d.to_byte())
          }
          write_u64_le(ctrl_buf, old_cursor.to_uint64())
          write_u64_le(ctrl_buf, 0UL)
          write_u64_le(ctrl_buf, diff_len.to_uint64())
          write_u64_le(ctrl_buf, extra_len.to_uint64())
          ctrl_count = ctrl_count + 1UL
          pos = pos + diff_len
          old_cursor = old_cursor + diff_len
          pending_extra_start = pos
          continue
        }
      }
      pos = pos + 1
      if old_cursor < base.length() {
        old_cursor = old_cursor + 1
      }
    }
  }
  if pending_extra_start < target.length() {
    let extra_len = target.length() - pending_extra_start
    for j in pending_extra_start..<target.length() {
      extra_buf.push(target[j])
    }
    write_u64_le(ctrl_buf, 0UL)
    write_u64_le(ctrl_buf, 0UL)
    write_u64_le(ctrl_buf, 0UL)
    write_u64_le(ctrl_buf, extra_len.to_uint64())
    ctrl_count = ctrl_count + 1UL
  }
  let out : Array[Byte] = [b'H', b'O', b'L', b'T', b'D', b'L', b'T', b'1']
  write_u64_le(out, base.length().to_uint64())
  write_u64_le(out, target.length().to_uint64())
  write_u64_le(out, ctrl_count)
  write_u64_le(out, diff_buf.length().to_uint64())
  for b in ctrl_buf {
    out.push(b)
  }
  for b in diff_buf {
    out.push(b)
  }
  for b in extra_buf {
    out.push(b)
  }
  Bytes::from_array(out[:])
}

///|
fn apply_capsdlt1(
  base : Bytes,
  patch : Bytes,
  hdr : PatchHeader,
) -> Bytes raise UpdaterError {
  if hdr.base_size != base.length().to_int64() {
    raise PatchError(
      "patch base size mismatch: patch expects \{hdr.base_size}, got \{base.length()}",
    )
  }
  let ctrl_bytes = hdr.ctrl_len.to_int() * 32
  let diff_off = 40 + ctrl_bytes
  let extra_off = diff_off + hdr.diff_len.to_int()
  if diff_off > patch.length() || extra_off > patch.length() {
    raise PatchError("truncated CAPSDLT1 patch streams")
  }
  let out = Array::make(hdr.new_size.to_int(), b'\x00')
  let mut out_pos = 0
  let mut diff_pos = diff_off
  let mut extra_pos = extra_off
  let n_ctrl = hdr.ctrl_len.to_int()
  for i in 0..<n_ctrl {
    let rec = 40 + i * 32
    let old_off = read_u64_le(patch, rec).to_int()
    let copy_len = read_u64_le(patch, rec + 8).to_int()
    let diff_len = read_u64_le(patch, rec + 16).to_int()
    let extra_len = read_u64_le(patch, rec + 24).to_int()
    if extra_pos + extra_len > patch.length() ||
      out_pos + extra_len + copy_len + diff_len > out.length() ||
      old_off + copy_len + diff_len > base.length() ||
      diff_pos + diff_len > extra_off {
      raise PatchError("out-of-bounds CAPSDLT1 control record")
    }
    for j in 0..<extra_len {
      out[out_pos + j] = patch[extra_pos + j]
    }
    out_pos = out_pos + extra_len
    extra_pos = extra_pos + extra_len
    for j in 0..<copy_len {
      out[out_pos + j] = base[old_off + j]
    }
    out_pos = out_pos + copy_len
    for j in 0..<diff_len {
      out[out_pos + j] = ((
        base[old_off + copy_len + j].to_int() + patch[diff_pos + j].to_int()
      ) &
      0xFF).to_byte()
    }
    out_pos = out_pos + diff_len
    diff_pos = diff_pos + diff_len
  }
  if out_pos != out.length() {
    raise PatchError(
      "CAPSDLT1 output size mismatch: wrote \{out_pos}, expected \{out.length()}",
    )
  }
  Bytes::from_array(out[:])
}

///|
fn apply_raw_bsdiff40(
  base : Bytes,
  patch : Bytes,
  hdr : PatchHeader,
) -> Bytes raise UpdaterError {
  let ctrl_off = 32
  let diff_off = ctrl_off + hdr.ctrl_len.to_int()
  let extra_off = diff_off + hdr.diff_len.to_int()
  if extra_off > patch.length() {
    raise PatchError("truncated BSDIFF40 patch")
  }
  if hdr.ctrl_len >= 3 &&
    patch[ctrl_off] == b'B' &&
    patch[ctrl_off + 1] == b'Z' &&
    patch[ctrl_off + 2] == b'h' {
    raise Unsupported(
      "bzip2-compressed BSDIFF40 requires external bzip2 decoder",
    )
  }
  if hdr.ctrl_len % 24L != 0L {
    raise PatchError("raw BSDIFF40 ctrl_len must be multiple of 24")
  }
  let out = Array::make(hdr.new_size.to_int(), b'\x00')
  let mut old_pos = 0
  let mut new_pos = 0
  let mut c_pos = ctrl_off
  let mut d_pos = diff_off
  let mut e_pos = extra_off
  while new_pos < out.length() {
    if c_pos + 24 > diff_off {
      raise PatchError("BSDIFF40 control stream exhausted")
    }
    let add_len = read_bsdiff_offtin(patch, c_pos).to_int()
    let extra_len = read_bsdiff_offtin(patch, c_pos + 8).to_int()
    let seek_delta = read_bsdiff_offtin(patch, c_pos + 16).to_int()
    c_pos = c_pos + 24
    if add_len < 0 ||
      extra_len < 0 ||
      new_pos + add_len + extra_len > out.length() ||
      old_pos < 0 ||
      old_pos + add_len > base.length() ||
      d_pos + add_len > extra_off ||
      e_pos + extra_len > patch.length() {
      raise PatchError("BSDIFF40 out-of-bounds operation")
    }
    for i in 0..<add_len {
      out[new_pos + i] = ((
        base[old_pos + i].to_int() + patch[d_pos + i].to_int()
      ) &
      0xFF).to_byte()
    }
    new_pos = new_pos + add_len
    old_pos = old_pos + add_len
    d_pos = d_pos + add_len
    for i in 0..<extra_len {
      out[new_pos + i] = patch[e_pos + i]
    }
    new_pos = new_pos + extra_len
    e_pos = e_pos + extra_len
    old_pos = old_pos + seek_delta
  }
  Bytes::from_array(out[:])
}

///|
/// Apply a patch (`CAPSDLT1`, raw `BSDIFF40`, or `ZstdRef` with optional
/// `zstd_decode(base, patch)`) and enforce strict SHA-256 verification of base,
/// patch, and resulting canonical `.tar`.
pub fn PatchPlan::apply(
  self : PatchPlan,
  base_tar : Bytes,
  patch_bytes : Bytes,
  zstd_decode~ : ((Bytes, Bytes) -> Result[Bytes, String])? = None,
) -> Bytes raise UpdaterError {
  let actual_base_sha = sha256_hex(base_tar)
  if actual_base_sha != ascii_lowercase(self.base_sha256) {
    raise PatchError(
      "base SHA-256 mismatch: actual \{actual_base_sha}, expected \{self.base_sha256}",
    )
  }
  if self.patch_size > 0L && patch_bytes.length().to_int64() != self.patch_size {
    raise PatchError(
      "patch size mismatch: actual \{patch_bytes.length()}, expected \{self.patch_size}",
    )
  }
  let actual_patch_sha = sha256_hex(patch_bytes)
  if actual_patch_sha != ascii_lowercase(self.patch_sha256) {
    raise PatchError(
      "patch SHA-256 mismatch: actual \{actual_patch_sha}, expected \{self.patch_sha256}",
    )
  }
  let hdr = parse_patch_header(patch_bytes)
  let result_tar = match hdr.kind {
    CapsDelta1 => apply_capsdlt1(base_tar, patch_bytes, hdr)
    Bsdiff40 => apply_raw_bsdiff40(base_tar, patch_bytes, hdr)
    ZstdRef =>
      match zstd_decode {
        Some(decoder) =>
          match decoder(base_tar, patch_bytes) {
            Ok(b) => b
            Err(msg) => raise PatchError("zstd decoder failed: \{msg}")
          }
        None =>
          raise Unsupported(
            "zstd reference-prefix patch requires zstd_decode hook",
          )
      }
  }
  let actual_result_sha = sha256_hex(result_tar)
  if actual_result_sha != ascii_lowercase(self.result_sha256) {
    raise PatchError(
      "patched output SHA-256 mismatch: actual \{actual_result_sha}, expected \{self.result_sha256}",
    )
  }
  if !is_ustar_tar(result_tar) {
    raise PatchError("patched output is not a valid ustar .tar")
  }
  result_tar
}
