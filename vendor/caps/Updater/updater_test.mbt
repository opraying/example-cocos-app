///|
/// Pure-MoonBit (`native+js`) tests for `opraying/caps/Updater`:
/// canonical ustar `.tar`, delta patches, Ed25519 manifest feed, HTTP Range
/// partial download verification, and virtual-FS install/swap/leftover flows.

///|
fn utf8_b(s : String) -> Bytes {
  @utf8.encode(s)
}

///|
fn make_big_payload(len : Int32) -> Bytes {
  let arr = Array::make(len, b'\x00')
  for i in 0..<len {
    arr[i] = ((i * 131 + 17) & 0xFF).to_byte()
  }
  Bytes::from_array(arr[:])
}

///|
test "canonical tar skips AppleDouble/staging files, normalizes metadata, and sorts paths" {
  let e1 = [
    @updater.TarEntry::file("z.txt", utf8_b("hello"), executable=true),
    @updater.TarEntry::dir("assets"),
    @updater.TarEntry::file("assets/app.js", utf8_b("console.log(1)")),
    @updater.TarEntry::symlink("assets/cur", "app.js"),
    @updater.TarEntry::file("assets/._app.js", utf8_b("apple-double")),
    @updater.TarEntry::file(".updater-old-12", utf8_b("staging")),
  ]
  let e2 = [
    @updater.TarEntry::file("assets/app.js", utf8_b("console.log(1)")),
    @updater.TarEntry::dir("assets"),
    @updater.TarEntry::file("z.txt", utf8_b("hello"), executable=false),
    @updater.TarEntry::symlink("assets/cur", "app.js"),
  ]
  let (b1, h1) = @updater.serialize_base_tar(e1)
  let (b2, h2) = @updater.serialize_base_tar(e2)
  assert_eq(h1, h2)
  assert_eq(b1, b2)
  assert_true(@updater.is_ustar_tar(b1))

  // mtime (136..148), uid (108..116), gid (116..124) are all zeroed ('0000000\0').
  assert_eq(b1[108], b'0')
  assert_eq(b1[116], b'0')
  assert_eq(b1[136], b'0')

  // Tree tar preserves executable bit on z.txt while base tar normalizes to 0644.
  let (t1, th1) = @updater.serialize_tree_tar("MyApp.app", e1)
  assert_true(th1 != h1)
  let parsed = @updater.parse_tar_entries(t1)
  let paths : Array[String] = []
  let mut z_exec = false
  for ent in parsed {
    paths.push(ent.path)
    if ent.path == "MyApp.app/z.txt" {
      z_exec = ent.executable
    }
  }
  assert_eq(z_exec, true)
  assert_eq(paths, [
    "MyApp.app", "MyApp.app/assets", "MyApp.app/assets/app.js", "MyApp.app/assets/cur",
    "MyApp.app/z.txt",
  ])
}

///|
test "canonical tar handles ustar prefix split for long paths" {
  let long_dir = "Contents/Resources/assets/nested/deep/subpath/for/ustar/prefix/testing"
  let long_file = "\{long_dir}/component_bundle_entry_file.js"
  let (tar_b, _) = @updater.serialize_tree_tar("App.app", [
    @updater.TarEntry::file(long_file, utf8_b("ok")),
  ])
  let parsed = @updater.parse_tar_entries(tar_b)
  assert_eq(parsed[1].path, "App.app/\{long_file}")
  assert_eq(parsed[1].data, utf8_b("ok"))
}

///|
test "delta patch make, PatchPlan::apply, and strict SHA-256 rejection" {
  let big1 = make_big_payload(16384)
  let big2_arr = Array::make(16384, b'\x00')
  for i in 0..<16384 {
    big2_arr[i] = big1[i]
  }
  for i in 4000..<4016 {
    big2_arr[i] = b'X'
  }
  let big2 = Bytes::from_array(big2_arr[:])
  let (base_tar, base_sha) = @updater.serialize_base_tar([
    @updater.TarEntry::file("bin/app", big1),
    @updater.TarEntry::file("assets/app.js", utf8_b("v1")),
  ])
  let (target_tar, target_sha) = @updater.serialize_tree_tar("CapsApp", [
    @updater.TarEntry::file("bin/app", big2, executable=true),
    @updater.TarEntry::file("assets/app.js", utf8_b("v2")),
    @updater.TarEntry::file("assets/new.txt", utf8_b("added")),
  ])
  let patch = @updater.make_delta_patch(base_tar, target_tar)
  assert_true(patch.length() * 4 < target_tar.length())

  let hdr = @updater.parse_patch_header(patch)
  assert_eq(hdr.kind, @updater.CapsDelta1)
  assert_eq(hdr.base_size, base_tar.length().to_int64())
  assert_eq(hdr.new_size, target_tar.length().to_int64())

  let plan : @updater.PatchPlan = {
    from_version: "1.0.0",
    base_sha256: base_sha,
    patch_sha256: @updater.sha256_hex(patch),
    patch_size: patch.length().to_int64(),
    result_sha256: target_sha,
  }
  let applied = plan.apply(base_tar, patch)
  assert_eq(applied, target_tar)

  // Reject wrong base hash and wrong result hash cleanly
  let bad_base : Result[Bytes, @updater.UpdaterError] = Ok(
    plan.apply(target_tar, patch),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_base is Err(@updater.PatchError(_)))

  let bad_result_plan = { ..plan, result_sha256: "0000", }
  let bad_res : Result[Bytes, @updater.UpdaterError] = Ok(
    bad_result_plan.apply(base_tar, patch),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_res is Err(@updater.PatchError(_)))

  // Zstd header parsing & zstd_decode hook with strict SHA-256 verification
  let zstd_stub = Bytes::from_array([
    b'\x28', b'\xb5', b'\x2f', b'\xfd', b'\x20', b'\x00',
  ])
  let z_hdr = @updater.parse_patch_header(zstd_stub)
  assert_eq(z_hdr.kind, @updater.ZstdRef)
  let z_plan : @updater.PatchPlan = {
    from_version: "1.0.0",
    base_sha256: base_sha,
    patch_sha256: @updater.sha256_hex(zstd_stub),
    patch_size: zstd_stub.length().to_int64(),
    result_sha256: target_sha,
  }
  let z_unsup : Result[Bytes, @updater.UpdaterError] = Ok(
    z_plan.apply(base_tar, zstd_stub),
  ) catch {
    e => Err(e)
  }
  assert_true(z_unsup is Err(@updater.Unsupported(_)))

  let z_ok = z_plan.apply(
    base_tar,
    zstd_stub,
    zstd_decode=Some(fn(_b, _p) { Ok(target_tar) }),
  )
  assert_eq(z_ok, target_tar)

  let z_bad : Result[Bytes, @updater.UpdaterError] = Ok(
    z_plan.apply(
      base_tar,
      zstd_stub,
      zstd_decode=Some(fn(_b, _p) { Ok(base_tar) }),
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(z_bad is Err(@updater.PatchError(_)))
}

///|
test "BSDIFF40 header parsing and non-tar output rejection" {
  let base = utf8_b("hello!")
  let target = utf8_b("hallo world")
  let p : Array[Byte] = [
    b'B', b'S', b'D', b'I', b'F', b'F', b'4', b'0', b'\x18', b'\x00', b'\x00', b'\x00',
    b'\x00', b'\x00', b'\x00', b'\x00', b'\x05', b'\x00', b'\x00', b'\x00', b'\x00',
    b'\x00', b'\x00', b'\x00', b'\x0b', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
    b'\x00', b'\x00', b'\x05', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
    b'\x00', b'\x06', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
    b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
    b'\xfc', b'\x00', b'\x00', b'\x00', b' ', b'w', b'o', b'r', b'l', b'd',
  ]
  let patch = Bytes::from_array(p[:])
  let hdr = @updater.parse_patch_header(patch)
  assert_eq(hdr.kind, @updater.Bsdiff40)
  assert_eq(hdr.ctrl_len, 24L)
  assert_eq(hdr.diff_len, 5L)
  assert_eq(hdr.new_size, 11L)

  let plan : @updater.PatchPlan = {
    from_version: "1.0.0",
    base_sha256: @updater.sha256_hex(base),
    patch_sha256: @updater.sha256_hex(patch),
    patch_size: patch.length().to_int64(),
    result_sha256: @updater.sha256_hex(target),
  }
  let res : Result[Bytes, @updater.UpdaterError] = Ok(plan.apply(base, patch)) catch {
    e => Err(e)
  }
  assert_true(res is Err(@updater.PatchError(_)))
}

///|
test "feed JSON parser, Ed25519 signature verifier, and Range partial download" {
  let pk_hex = "755c4cb9256ca7cdc4acfdc6cfeeda849017e5b9f9514e99191bd67e0b0d4276"
  let sig_hex = "7d0f978d1fc1feee940b0aad26f604a8f4095fe38c01098c31cd010fb4d9f39eaa74d5e2ae366cedf642d9d7a6cb2632c3537b54e872c8a7ec17231e0d282406"
  let pk_b64 = @updater.base64_encode(@crypto.hex_to_bytes(pk_hex))
  let sig_b64 = @updater.base64_encode(@crypto.hex_to_bytes(sig_hex))
  @updater.verify_manifest_ed25519(
    pk_b64,
    b"app-enclosure-bytes",
    sig_b64,
    context=b"",
  )
  let bad_sig : Result[Unit, @updater.UpdaterError] = try {
    @updater.verify_manifest_ed25519(
      pk_b64,
      b"tampered-bytes",
      sig_b64,
      context=b"",
    )
    Ok(())
  } catch {
    e => Err(e)
  }
  assert_true(bad_sig is Err(@updater.SignatureError(_)))

  let manifest_json = "{\"id\":\"com.example.app\",\"version\":\"2.1.0\",\"notes\":\"Fast\",\"localizedNotes\":{\"zh-TW\":{\"url\":\"notes.zh-TW.md\",\"sha256\":\"aa\"}},\"platforms\":{\"macos-arm64\":{\"url\":\"app-2.1.0.tar\",\"sha256\":\"bb\",\"size\":1024,\"deltas\":[{\"from\":\"2.0.0\",\"base\":\"11\",\"url\":\"from-2.0.0.patch\",\"sha256\":\"22\",\"size\":64,\"result\":\"33\"}]}}}"
  let rel = @updater.parse_update_release(utf8_b(manifest_json))
  assert_eq(rel.id, "com.example.app")
  assert_eq(rel.version, "2.1.0")
  let cfg : @updater.UpdaterConfig = {
    id: "com.example.app",
    version: "2.0.0",
    manifest_url: "https://updates.example.com/releases/latest.json",
    public_key: None,
  }
  let avail = @updater.check_release(
    cfg,
    utf8_b(manifest_json),
    None,
    "macos-arm64",
  ).unwrap()
  assert_eq(avail.url, "https://updates.example.com/releases/app-2.1.0.tar")
  assert_eq(
    avail.delta.unwrap().url,
    "https://updates.example.com/releases/from-2.0.0.patch",
  )

  let signed_cfg = { ..cfg, public_key: Some(pk_b64), }
  let unsigned_res : Result[@updater.AvailableUpdate?, @updater.UpdaterError] = Ok(
    @updater.check_release(
      signed_cfg,
      utf8_b(manifest_json),
      None,
      "macos-arm64",
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(unsigned_res is Err(@updater.SignatureError(_)))

  assert_eq(@updater.range_header(0L, 5L), ("Range", "bytes=0-4"))
  assert_eq(@updater.range_header(5L, 7L), ("Range", "bytes=5-11"))
  let neg_range : Result[(String, String), @updater.UpdaterError] = Ok(
    @updater.range_header(-1L, 4L),
  ) catch {
    e => Err(e)
  }
  assert_true(neg_range is Err(@updater.DownloadError(_)))

  let full = utf8_b("hello world!")
  let verifier = @updater.PartialDownloadVerifier::new(
    @updater.sha256_hex(full),
    Some(12L),
  )
  assert_eq(verifier.push_range_chunk("bytes 0-4/12", utf8_b("hello")), 5L)
  let dup_chunk : Result[Int64, @updater.UpdaterError] = Ok(
    verifier.push_range_chunk("bytes 0-4/12", utf8_b("hello")),
  ) catch {
    e => Err(e)
  }
  assert_true(dup_chunk is Err(@updater.DownloadError(_)))
  assert_eq(verifier.push_range_chunk("bytes 5-11/12", utf8_b(" world!")), 12L)
  assert_eq(verifier.finish(), full)
}

///|
fn setup_mem_app(
  fs : @updater.MemoryUpdaterFs,
  root : String,
  exe_rel : String,
  res_assets_rel : String,
  app_json_rel : String,
  id : String,
  version : String,
  config_bytes : Bytes,
) -> String raise @updater.UpdaterError {
  let exe_path = @updater.path_join(root, exe_rel)
  @updater.UpdaterFs::create_dir_all(fs, @updater.path_parent(exe_path))
  @updater.UpdaterFs::create_dir_all(
    fs,
    @updater.path_join(root, res_assets_rel),
  )
  @updater.UpdaterFs::write_file(fs, exe_path, utf8_b(version), executable=true)
  @updater.UpdaterFs::write_file(
    fs,
    @updater.path_join(root, "\{res_assets_rel}/\{@updater.CONFIG_ASSET}"),
    config_bytes,
    executable=false,
  )
  @updater.UpdaterFs::write_file(
    fs,
    @updater.path_join(root, app_json_rel),
    utf8_b("{\"id\":\"\{id}\",\"version\":\"\{version}\"}"),
    executable=false,
  )
  exe_path
}

///|
test "virtual FS macOS .app install, bundle rename, codesign hook, and leftovers" {
  let fs = @updater.MemoryUpdaterFs::new()
  let cfg = utf8_b("{\"id\":\"com.example.pal\"}")
  let exe = setup_mem_app(
    fs, "/Apps/Pal.app", "Contents/MacOS/Pal", "Contents/Resources/assets", "Contents/Resources/app.json",
    "com.example.pal", "1.0.0", cfg,
  )
  @updater.UpdaterFs::create_dir_all(fs, "/Apps/.updater-staged-1-Pal.app")
  @updater.UpdaterFs::create_dir_all(fs, "/Apps/.updater-staged-1-Other.app")

  let inst = @updater.Installation::of(
    fs,
    exe,
    "com.example.pal",
    cfg,
    platform=@updater.MacOS,
    pid=42,
  )
  assert_true(inst.can_install())
  let (_, base_sha) = inst.delta_base()
  assert_eq(base_sha.length(), 64)

  let (new_tar, _) = @updater.serialize_tree_tar("Endless.app", [
    @updater.TarEntry::file(
      "Contents/MacOS/Endless",
      utf8_b("2.0.0"),
      executable=true,
    ),
    @updater.TarEntry::file(
      "Contents/Info.plist",
      utf8_b(
        "<plist><dict><key>CFBundleExecutable</key><string>Endless</string></dict></plist>",
      ),
    ),
    @updater.TarEntry::file(
      "Contents/Resources/assets/\{@updater.CONFIG_ASSET}",
      cfg,
    ),
    @updater.TarEntry::file(
      "Contents/Resources/app.json",
      utf8_b("{\"id\":\"com.example.endless\",\"version\":\"2.0.0\"}"),
    ),
  ])

  let fail_inst = @updater.Installation::of(
    fs,
    exe,
    "com.example.pal",
    cfg,
    platform=@updater.MacOS,
    pid=42,
    codesign_check=fn(_) raise @updater.UpdaterError {
      raise @updater.InstallError("bad codesign")
    },
  )
  let stage_fail : Result[Unit, @updater.UpdaterError] = try {
    ignore(fail_inst.stage(new_tar))
    Ok(())
  } catch {
    e => Err(e)
  }
  assert_true(stage_fail is Err(@updater.InstallError(_)))
  assert_eq(@updater.UpdaterFs::read_file(fs, exe), utf8_b("1.0.0"))

  let new_exe = inst.install(new_tar)
  assert_eq(new_exe, "/Apps/Endless.app/Contents/MacOS/Endless")
  assert_eq(@updater.UpdaterFs::read_file(fs, new_exe), utf8_b("2.0.0"))
  assert_false(@updater.UpdaterFs::exists(fs, "/Apps/Pal.app"))
  assert_false(
    @updater.UpdaterFs::exists(fs, "/Apps/.updater-staged-1-Pal.app"),
  )
  assert_true(
    @updater.UpdaterFs::exists(fs, "/Apps/.updater-staged-1-Other.app"),
  )
}

///|
test "virtual FS Linux (deleted) exe and Windows entry swap with rollback" {
  let lfs = @updater.MemoryUpdaterFs::new()
  let cfg = utf8_b("{cfg}")
  let lexe = setup_mem_app(
    lfs, "/opt/app", "app", "assets", "app.json", "com.example.cli", "1.0.0", cfg,
  )
  let linst = @updater.Installation::of(
    lfs,
    lexe + " (deleted)",
    "com.example.cli",
    cfg,
    platform=@updater.Linux,
    pid=77,
  )
  let (ltar, _) = @updater.serialize_tree_tar("app", [
    @updater.TarEntry::file("app", utf8_b("2.0.0"), executable=true),
    @updater.TarEntry::file("assets/\{@updater.CONFIG_ASSET}", cfg),
    @updater.TarEntry::file(
      "app.json",
      utf8_b("{\"id\":\"com.example.cli\",\"version\":\"2.0.0\"}"),
    ),
  ])
  let staged = linst.stage(ltar)
  assert_eq(@updater.UpdaterFs::read_file(lfs, lexe), utf8_b("1.0.0"))
  let lnew = staged.finish()
  assert_eq(lnew, "/opt/app/app")
  assert_eq(@updater.UpdaterFs::read_file(lfs, lnew), utf8_b("2.0.0"))

  let wfs = @updater.MemoryUpdaterFs::new()
  @updater.UpdaterFs::create_dir_all(wfs, "/win/app/bin")
  @updater.UpdaterFs::create_dir_all(wfs, "/win/app/assets")
  @updater.UpdaterFs::write_file(
    wfs,
    "/win/app/bin/old.exe",
    utf8_b("old"),
    executable=true,
  )
  @updater.UpdaterFs::write_file(
    wfs,
    "/win/app/bin/stale.dll",
    utf8_b("s"),
    executable=false,
  )
  @updater.UpdaterFs::write_file(
    wfs,
    "/win/app/assets/x.txt",
    utf8_b("v1"),
    executable=false,
  )

  let winst = @updater.Installation::directory(
    wfs,
    "/win/app",
    "/win/app/bin/old.exe",
    platform=@updater.Windows,
    pid=88,
  )
  let (wtar, _) = @updater.serialize_tree_tar("app", [
    @updater.TarEntry::file("bin/new.exe", utf8_b("new"), executable=true),
    @updater.TarEntry::file("assets/x.txt", utf8_b("v2")),
  ])

  wfs.set_fail_rename_on(Some("/win/app/bin/new.exe"))
  let fail_w : Result[String, @updater.UpdaterError] = Ok(winst.install(wtar)) catch {
    e => Err(e)
  }
  assert_true(fail_w is Err(_))
  assert_eq(
    @updater.UpdaterFs::read_file(wfs, "/win/app/bin/old.exe"),
    utf8_b("old"),
  )
  assert_true(@updater.UpdaterFs::exists(wfs, "/win/app/bin/stale.dll"))
  wfs.set_fail_rename_on(None)

  let wnew = winst.install(wtar)
  assert_eq(wnew, "/win/app/bin/new.exe")
  assert_eq(@updater.UpdaterFs::read_file(wfs, wnew), utf8_b("new"))
  assert_false(@updater.UpdaterFs::exists(wfs, "/win/app/bin/old.exe"))
  assert_false(@updater.UpdaterFs::exists(wfs, "/win/app/bin/stale.dll"))
  assert_eq(
    @updater.UpdaterFs::read_file(wfs, "/win/app/assets/x.txt"),
    utf8_b("v2"),
  )
}

///|
test "UpdaterHost + MemoryUpdaterDriver + NoopUpdaterDriver" {
  let noop = @updater.UpdaterHost::new(@updater.NoopUpdaterDriver::new())
  assert_false(noop.is_supported())
  let noop_err = try {
    ignore(noop.install("/app", "/app/bin", b""))
    false
  } catch {
    @updater.Unsupported(_) => true
    _ => false
  }
  assert_true(noop_err)

  let mem = @updater.MemoryUpdaterDriver::new(platform=@updater.Linux)
  let mfs = mem.fs()
  let cfg_bytes = utf8_b("{\"id\":\"com.example.app\",\"version\":\"1.0.0\"}")
  let exe = setup_mem_app(
    mfs, "/opt/app", "app", "assets", "app.json", "com.example.app", "1.0.0", cfg_bytes,
  )
  let (tar_b, _) = @updater.serialize_tree_tar("app", [
    @updater.TarEntry::file("app", utf8_b("2.0.0"), executable=true),
    @updater.TarEntry::file("assets/\{@updater.CONFIG_ASSET}", cfg_bytes),
    @updater.TarEntry::file(
      "app.json",
      utf8_b("{\"id\":\"com.example.app\",\"version\":\"2.0.0\"}"),
    ),
  ])
  let host = @updater.UpdaterHost::new(mem)
  assert_true(host.is_supported())
  assert_eq(host.platform(), @updater.Linux)
  let next = host.install("/opt/app", exe, tar_b)
  assert_eq(next, "/opt/app/app")
  assert_eq(mem.install_count(), 1)
  assert_eq(mem.last_installed_exe(), Some("/opt/app/app"))
}

///|
test "compare_lex_utf8 matches bytewise UTF-8 across supplementary emoji, BMP above-surrogates, and empty inputs" {
  // BMP U+FF00 (UTF-8 EF BC 80) has higher UTF-16 code unit (0xFF00) than high surrogate 0xD83D,
  // yet sorts BEFORE supplementary emoji U+1F600 (UTF-8 F0 9F 98 80) in UTF-8 byte order!
  let bmp_high = "\uFF00"
  let emoji = "😀"
  assert_eq(@updater.compare_lex_utf8(bmp_high, emoji), -1)
  assert_eq(@updater.compare_lex_utf8(emoji, bmp_high), 1)
  assert_eq(@updater.compare_lex_utf8("", ""), 0)
  assert_eq(@updater.compare_lex_utf8("", "a"), -1)
  assert_eq(@updater.compare_lex_utf8("a", ""), 1)
  assert_eq(@updater.compare_lex_utf8("dir/α", "dir/β"), -1)
  assert_eq(@updater.compare_lex_utf8("dir/😀/a", "dir/😀/a"), 0)
}

///|
test "verify_executable_magic validates Mach-O, PE, and ELF headers and rejects corrupt bytes" {
  let macho64 = Bytes::from_array([b'\xCF', b'\xFA', b'\xED', b'\xFE', b'\x00'])
  let macho_fat = Bytes::from_array([
    b'\xCA', b'\xFE', b'\xBA', b'\xBE', b'\x00',
  ])
  let pe = Bytes::from_array([b'M', b'Z', b'\x90', b'\x00'])
  let elf = Bytes::from_array([b'\x7F', b'E', b'L', b'F', b'\x02'])

  @updater.verify_executable_magic(@updater.MacOS, macho64)
  @updater.verify_executable_magic(@updater.MacOS, macho_fat)
  @updater.verify_executable_magic(@updater.Windows, pe)
  @updater.verify_executable_magic(@updater.Linux, elf)

  let bad_mac : Result[Unit, @updater.UpdaterError] = Ok(
    @updater.verify_executable_magic(@updater.MacOS, elf),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_mac is Err(@updater.SignatureError(_)))

  let bad_win : Result[Unit, @updater.UpdaterError] = Ok(
    @updater.verify_executable_magic(@updater.Windows, macho64),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_win is Err(@updater.SignatureError(_)))

  let bad_lin : Result[Unit, @updater.UpdaterError] = Ok(
    @updater.verify_executable_magic(@updater.Linux, pe),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_lin is Err(@updater.SignatureError(_)))

  let too_short : Result[Unit, @updater.UpdaterError] = Ok(
    @updater.verify_executable_magic(@updater.Linux, b"\x7F"),
  ) catch {
    e => Err(e)
  }
  assert_true(too_short is Err(@updater.SignatureError(_)))
}
