///|
/// Native-only real filesystem tests (`NativeUpdaterFs` + `updater_os.c`):
/// real temp-dir atomic swap (`renameatx_np` / 2-rename), symlinks in canonical
/// `.tar`, Windows-layout entry swap, and leftover cleanup.

///|
test "native temp-dir canonical tar with symlinks, delta patch, atomic swap, and leftover cleanup" {
  let fs = @updater.NativeUpdaterFs::new()
  let base_tmp = @updater.path_join(
    @updater.native_temp_dir(),
    "caps_updater_native_test_\{@updater.current_pid()}",
  )
  @updater.UpdaterFs::remove_dir_all(fs, base_tmp) catch {
    _ => ()
  }
  @updater.UpdaterFs::create_dir_all(fs, base_tmp)
  defer (@updater.UpdaterFs::remove_dir_all(fs, base_tmp) catch { _ => () })

  let cfg = @utf8.encode("{\"id\":\"com.example.native\"}")
  let app_root = @updater.path_join(base_tmp, "App.app")
  let exe_path = @updater.path_join(app_root, "Contents/MacOS/App")
  let res_assets = @updater.path_join(app_root, "Contents/Resources/assets")
  @updater.UpdaterFs::create_dir_all(fs, @updater.path_parent(exe_path))
  @updater.UpdaterFs::create_dir_all(fs, res_assets)
  @updater.UpdaterFs::write_file(
    fs,
    exe_path,
    @utf8.encode("1.0.0"),
    executable=true,
  )
  @updater.UpdaterFs::write_file(
    fs,
    @updater.path_join(res_assets, @updater.CONFIG_ASSET),
    cfg,
    executable=false,
  )
  @updater.UpdaterFs::write_file(
    fs,
    @updater.path_join(app_root, "Contents/Resources/app.json"),
    @utf8.encode("{\"id\":\"com.example.native\",\"version\":\"1.0.0\"}"),
    executable=false,
  )
  @updater.UpdaterFs::write_symlink(
    fs,
    "app.json",
    @updater.path_join(app_root, "Contents/Resources/current.json"),
  )
  @updater.UpdaterFs::write_file(
    fs,
    @updater.path_join(res_assets, "._ignored"),
    @utf8.encode("x"),
    executable=false,
  )

  let inst = @updater.Installation::of(
    fs,
    exe_path,
    "com.example.native",
    cfg,
    platform=@updater.MacOS,
  )
  assert_true(inst.can_install())
  let (base_tar, base_sha) = inst.delta_base()
  assert_true(@updater.is_ustar_tar(base_tar))

  let (v2_tar, v2_sha) = @updater.serialize_tree_tar("App.app", [
    @updater.TarEntry::file(
      "Contents/MacOS/App",
      @utf8.encode("2.0.0"),
      executable=true,
    ),
    @updater.TarEntry::file(
      "Contents/Resources/assets/\{@updater.CONFIG_ASSET}",
      cfg,
    ),
    @updater.TarEntry::file(
      "Contents/Resources/app.json",
      @utf8.encode("{\"id\":\"com.example.native\",\"version\":\"2.0.0\"}"),
    ),
    @updater.TarEntry::symlink("Contents/Resources/current.json", "app.json"),
  ])
  let patch = @updater.make_delta_patch(base_tar, v2_tar)
  let plan : @updater.PatchPlan = {
    from_version: "1.0.0",
    base_sha256: base_sha,
    patch_sha256: @updater.sha256_hex(patch),
    patch_size: patch.length().to_int64(),
    result_sha256: v2_sha,
  }
  let patched_tar = plan.apply(base_tar, patch)

  let crashed_stage = @updater.path_join(
    base_tmp,
    "\{@updater.STAGED_PREFIX}99999-App.app",
  )
  let leftover_old = @updater.path_join(
    app_root,
    "\{@updater.OLD_PREFIX}99999-junk",
  )
  @updater.UpdaterFs::create_dir_all(fs, crashed_stage)
  @updater.UpdaterFs::write_file(
    fs,
    leftover_old,
    @utf8.encode("old"),
    executable=false,
  )
  inst.remove_leftovers()
  assert_false(@updater.UpdaterFs::exists(fs, crashed_stage))
  assert_false(@updater.UpdaterFs::exists(fs, leftover_old))

  let staged = inst.stage(patched_tar)
  assert_eq(@updater.UpdaterFs::read_file(fs, exe_path), @utf8.encode("1.0.0"))
  let restarted_exe = staged.finish()
  assert_eq(restarted_exe, exe_path)
  assert_eq(@updater.UpdaterFs::read_file(fs, exe_path), @utf8.encode("2.0.0"))
  assert_true(
    @updater.UpdaterFs::is_symlink(
      fs,
      @updater.path_join(app_root, "Contents/Resources/current.json"),
    ),
  )

  let beside = @updater.UpdaterFs::list_dir(fs, base_tmp)
  assert_eq(beside, ["App.app"])
}

///|
test "native temp-dir 2-rename swap and Windows-layout entry swap" {
  let fs = @updater.NativeUpdaterFs::new()
  let base_tmp = @updater.path_join(
    @updater.native_temp_dir(),
    "caps_updater_swap_test_\{@updater.current_pid()}",
  )
  @updater.UpdaterFs::remove_dir_all(fs, base_tmp) catch {
    _ => ()
  }
  @updater.UpdaterFs::create_dir_all(fs, base_tmp)
  defer (@updater.UpdaterFs::remove_dir_all(fs, base_tmp) catch { _ => () })

  let lroot = @updater.path_join(base_tmp, "linux-app")
  let lexec = @updater.path_join(lroot, "bin/mycli")
  @updater.UpdaterFs::create_dir_all(fs, @updater.path_parent(lexec))
  @updater.UpdaterFs::write_file(fs, lexec, @utf8.encode("v1"), executable=true)
  let linst = @updater.Installation::directory(
    fs,
    lroot,
    lexec,
    platform=@updater.Linux,
  )
  let (ltar, _) = @updater.serialize_tree_tar("linux-app", [
    @updater.TarEntry::file("bin/mycli", @utf8.encode("v2"), executable=true),
  ])
  assert_eq(linst.install(ltar), lexec)
  assert_eq(@updater.UpdaterFs::read_file(fs, lexec), @utf8.encode("v2"))

  let wroot = @updater.path_join(base_tmp, "win-app")
  let wexec = @updater.path_join(wroot, "bin/app.exe")
  @updater.UpdaterFs::create_dir_all(fs, @updater.path_parent(wexec))
  @updater.UpdaterFs::write_file(fs, wexec, @utf8.encode("w1"), executable=true)
  @updater.UpdaterFs::write_file(
    fs,
    @updater.path_join(wroot, "bin/old_helper.dll"),
    @utf8.encode("d1"),
    executable=false,
  )
  let winst = @updater.Installation::directory(
    fs,
    wroot,
    wexec,
    platform=@updater.Windows,
  )
  let (wtar, _) = @updater.serialize_tree_tar("win-app", [
    @updater.TarEntry::file("bin/app2.exe", @utf8.encode("w2"), executable=true),
  ])
  let wnew = winst.install(wtar)
  assert_eq(wnew, @updater.path_join(wroot, "bin/app2.exe"))
  assert_eq(@updater.UpdaterFs::read_file(fs, wnew), @utf8.encode("w2"))
  assert_false(@updater.UpdaterFs::exists(fs, wexec))
  assert_false(
    @updater.UpdaterFs::exists(
      fs,
      @updater.path_join(wroot, "bin/old_helper.dll"),
    ),
  )
}
