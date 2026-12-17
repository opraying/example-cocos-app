///|
test "NetProxyResolver loopback, env precedence, and 5s TTL OS cache" {
  let now = Ref(1000L)
  let env_map : Map[String, String] = Map([])
  let drv = @netproxy.MemoryProxyResolverDriver::new(os_proxy={
    scheme: @netproxy.ProxyScheme::Http,
    url: Some("http://corp-proxy:8080"),
    source: "os",
  })
  let resolver = @netproxy.NetProxyResolver::new(
    drv,
    env_lookup=fn(k) { env_map.get(k) },
    now_ms=fn() { now.val },
  )

  // Loopback always direct
  assert_eq(
    resolver.resolve("http://127.0.0.1:8080/api").scheme,
    @netproxy.ProxyScheme::Direct,
  )
  assert_eq(
    resolver.resolve("http://localhost:3000/").scheme,
    @netproxy.ProxyScheme::Direct,
  )
  assert_eq(drv.os_lookup_count(), 0)

  // OS proxy cached for 5s
  let p1 = resolver.resolve("https://example.com/a")
  assert_eq(p1.url, Some("http://corp-proxy:8080"))
  assert_eq(drv.os_lookup_count(), 1)

  now.val = 5000L
  let _ = resolver.resolve("https://example.com/b")
  assert_eq(drv.os_lookup_count(), 1)

  now.val = 6500L
  let _ = resolver.resolve("https://example.com/c")
  assert_eq(drv.os_lookup_count(), 2)

  // Env overrides OS
  env_map.set("HTTPS_PROXY", "socks5://10.0.0.2:1080")
  let p_env = resolver.resolve("https://example.com/d")
  assert_eq(p_env.scheme, @netproxy.ProxyScheme::Socks5)
  assert_eq(p_env.source, "env")
}
