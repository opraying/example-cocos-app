///|
/// System proxy resolution:
/// loopback exemption -> env vars -> 5s TTL OS proxy cache.

///|
pub const PROXY_CACHE_TTL_MS : Int64 = 5000L

///|
#derive(Eq, Debug)
pub(all) enum ProxyScheme {
  Direct
  Http
  Https
  Socks5
}

///|
#derive(Eq, Debug)
pub(all) struct ProxyConfig {
  scheme : ProxyScheme
  url : String?
  source : String
}

///|
pub fn ProxyConfig::direct(source~ : String = "direct") -> ProxyConfig {
  { scheme: Direct, url: None, source, }
}

///|
pub(open) trait ProxyResolverDriver {
  fn resolve_os_proxy(Self, String) -> ProxyConfig
}

///|
pub struct NoopProxyResolverDriver(Unit)

///|
pub fn NoopProxyResolverDriver::new() -> NoopProxyResolverDriver {
  NoopProxyResolverDriver(())
}

///|
pub impl ProxyResolverDriver for NoopProxyResolverDriver with fn resolve_os_proxy(
  _self,
  _url,
) {
  ProxyConfig::direct(source="os-none")
}

///|
pub struct MemoryProxyResolverDriver {
  priv mut os_proxy : ProxyConfig
  priv mut calls : Int32
}

///|
pub fn MemoryProxyResolverDriver::new(
  os_proxy~ : ProxyConfig = ProxyConfig::direct(source="os-mem"),
) -> MemoryProxyResolverDriver {
  { os_proxy, calls: 0, }
}

///|
pub fn MemoryProxyResolverDriver::set_os_proxy(
  self : MemoryProxyResolverDriver,
  proxy : ProxyConfig,
) -> Unit {
  self.os_proxy = proxy
}

///|
pub fn MemoryProxyResolverDriver::os_lookup_count(
  self : MemoryProxyResolverDriver,
) -> Int32 {
  self.calls
}

///|
pub impl ProxyResolverDriver for MemoryProxyResolverDriver with fn resolve_os_proxy(
  self,
  _url,
) {
  self.calls += 1
  self.os_proxy
}

///|
fn extract_url_scheme_and_host(raw_url : String) -> (String, String) {
  let trimmed = raw_url.trim().to_owned()
  let lower = trimmed.to_lower()
  let mut scheme = ""
  let mut rest = trimmed
  match lower.find("://") {
    Some(idx) => {
      scheme = lower[0:idx].to_owned()
      rest = trimmed[idx + 3:].to_owned()
    }
    None => ()
  }
  let slash = rest.find("/").unwrap_or(rest.length())
  let auth = rest[0:slash].to_owned()
  let host_port = match auth.find("@") {
    Some(at_idx) => auth[at_idx + 1:].to_owned()
    None => auth
  }
  let host = if host_port.has_prefix("[") {
    match host_port.find("]") {
      Some(end_b) => host_port[1:end_b].to_owned()
      None => host_port
    }
  } else {
    match host_port.find(":") {
      Some(colon) => host_port[0:colon].to_owned()
      None => host_port
    }
  }
  (scheme, host.to_lower())
}

///|
pub fn is_loopback_host(host : String) -> Bool {
  let h = host.trim().to_owned().to_lower()
  h == "localhost" ||
  h == "127.0.0.1" ||
  h == "::1" ||
  h.has_suffix(".localhost")
}

///|
fn host_matches_no_proxy(host : String, no_proxy : String) -> Bool {
  if no_proxy.trim().to_owned() == "" {
    return false
  }
  for entry_v in no_proxy.split(",") {
    let e = entry_v.trim().to_owned().to_lower()
    if e == "" {
      continue
    }
    if e == "*" {
      return true
    }
    let clean = if e.has_prefix(".") { e[1:].to_owned() } else { e }
    if host == clean || host.has_suffix("." + clean) {
      return true
    }
  }
  false
}

///|
fn classify_proxy_url(proxy_url : String, source : String) -> ProxyConfig {
  let low = proxy_url.trim().to_owned().to_lower()
  let scheme = if low.has_prefix("socks5://") || low.has_prefix("socks5h://") {
    ProxyScheme::Socks5
  } else if low.has_prefix("https://") {
    ProxyScheme::Https
  } else {
    ProxyScheme::Http
  }
  { scheme, url: Some(proxy_url.trim().to_owned()), source, }
}

///|
priv struct CachedProxyEntry {
  config : ProxyConfig
  expires_at_ms : Int64
}

///|
pub struct NetProxyResolver {
  priv driver : &ProxyResolverDriver
  priv env_lookup : (String) -> String?
  priv now_ms : () -> Int64
  priv ttl_ms : Int64
  priv cache : Map[String, CachedProxyEntry]
}

///|
pub fn[D : ProxyResolverDriver] NetProxyResolver::new(
  driver : D,
  env_lookup~ : (String) -> String? = fn(_k) { None },
  now_ms~ : () -> Int64 = fn() { 0L },
  ttl_ms~ : Int64 = PROXY_CACHE_TTL_MS,
) -> NetProxyResolver {
  { driver, env_lookup, now_ms, ttl_ms, cache: Map([]), }
}

///|
pub fn NetProxyResolver::new_dyn(
  driver : &ProxyResolverDriver,
  env_lookup~ : (String) -> String? = fn(_k) { None },
  now_ms~ : () -> Int64 = fn() { 0L },
  ttl_ms~ : Int64 = PROXY_CACHE_TTL_MS,
) -> NetProxyResolver {
  { driver, env_lookup, now_ms, ttl_ms, cache: Map([]), }
}

///|
pub fn NetProxyResolver::clear_cache(self : NetProxyResolver) -> Unit {
  self.cache.clear()
}

///|
fn NetProxyResolver::get_env(self : NetProxyResolver, name : String) -> String? {
  match (self.env_lookup)(name) {
    Some(v) if v.trim().to_owned() != "" => Some(v.trim().to_owned())
    _ =>
      match (self.env_lookup)(name.to_lower()) {
        Some(v) if v.trim().to_owned() != "" => Some(v.trim().to_owned())
        _ => None
      }
  }
}

///|
pub fn NetProxyResolver::resolve(
  self : NetProxyResolver,
  target_url : String,
) -> ProxyConfig {
  let (scheme, host) = extract_url_scheme_and_host(target_url)
  if is_loopback_host(host) {
    return ProxyConfig::direct(source="loopback")
  }
  match self.get_env("NO_PROXY") {
    Some(np) if host_matches_no_proxy(host, np) =>
      return ProxyConfig::direct(source="no_proxy")
    _ => ()
  }
  let env_proxy = if scheme == "https" || scheme == "wss" {
    match self.get_env("HTTPS_PROXY") {
      Some(p) => Some(p)
      None => self.get_env("ALL_PROXY")
    }
  } else {
    match self.get_env("HTTP_PROXY") {
      Some(p) => Some(p)
      None => self.get_env("ALL_PROXY")
    }
  }
  match env_proxy {
    Some(p) => return classify_proxy_url(p, "env")
    None => ()
  }
  let now = (self.now_ms)()
  let cache_key = "\{scheme}://\{host}"
  match self.cache.get(cache_key) {
    Some(entry) if now < entry.expires_at_ms => return entry.config
    _ => ()
  }
  let resolved = self.driver.resolve_os_proxy(target_url)
  self.cache.set(cache_key, {
    config: resolved,
    expires_at_ms: now + self.ttl_ms,
  })
  resolved
}
