///|
test "DeepLinkHost buffers up to 16 startup URLs and replays on first listener" {
  let host = @app_links.DeepLinkHost::new()
  for i = 0; i < 20; i = i + 1 {
    host.push_url("app://open/\{i}")
  }
  assert_eq(host.unheard_count(), 16)
  assert_eq(host.app_url(), Some("app://open/19"))

  let seen : Array[String] = []
  let sub = host.on_open(fn(u) { seen.push(u) })
  assert_eq(seen.length(), 16)
  assert_eq(seen[0], "app://open/4")
  assert_eq(seen[15], "app://open/19")
  assert_eq(host.unheard_count(), 0)

  host.push_url("app://open/live")
  assert_eq(seen.length(), 17)
  assert_eq(host.off_open(sub), true)
}

///|
test "SingleInstanceHost lock acquisition and second instance forwarding" {
  let drv = @app_links.MemorySingleInstanceDriver::new()
  let primary = @app_links.SingleInstanceHost::new("dev.example.app", drv)
  let secondary = @app_links.SingleInstanceHost::new("dev.example.app", drv)
  assert_eq(primary.acquire_or_forward(["--main"]), Ok(true))
  assert_eq(
    secondary.acquire_or_forward(["app://doc/1"], cwd="/tmp"),
    Ok(false),
  )
  assert_eq(drv.forwarded_count(), 1)
  primary.release()
  assert_eq(secondary.acquire_or_forward(["--now-primary"]), Ok(true))
}

///|
test "LoginItemHost toggles startup login state" {
  let host = @app_links.LoginItemHost::new(
    "dev.example.app",
    @app_links.MemoryLoginItemDriver::new(),
  )
  assert_eq(host.is_enabled(), false)
  assert_eq(host.set_enabled(true), Ok(()))
  assert_eq(host.is_enabled(), true)
}

///|
test "DeepLinkHost::seed_from_cli_args seeds positional URI and ignores flag values" {
  let host = @app_links.DeepLinkHost::new()
  host.seed_from_cli_args(
    ["app", "--dev-server", "http://127.0.0.1:4173", "--frames", "10"][:],
  )
  assert_eq(host.app_url(), None)

  host.seed_from_cli_args(["app", "--frames", "10", "app://item/7"][:])
  assert_eq(host.app_url(), Some("app://item/7"))
  let received : Array[String] = []
  ignore(host.on_open(fn(u) { received.push(u) }))
  assert_eq(received, ["app://item/7"])
}
