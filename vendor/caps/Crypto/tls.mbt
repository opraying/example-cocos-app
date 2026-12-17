///|
/// Zero-OpenSSL `TlsDriver` & `TlsSession` contracts retiring
/// `posix/tls_stream.c` (1,274 LOC OpenSSL `dlopen`).

///|
#derive(Eq, Debug)
pub(all) enum TlsVersion {
  Tls12
  Tls13
}

///|
#derive(Eq, Debug)
pub(all) enum TlsTrustPolicy {
  SystemRoots
  CustomCaPem(String)
  Sha256SpkiPins(Array[String])
}

///|
#derive(Eq, Debug)
pub(all) struct TlsClientConfig {
  host : String
  port : Int32
  alpn_protocols : Array[String]
  min_version : TlsVersion
  trust_policy : TlsTrustPolicy
  timeout_ms : Int32
}

///|
pub fn TlsClientConfig::default(host : String, port : Int32) -> TlsClientConfig {
  {
    host,
    port,
    alpn_protocols: ["http/1.1"],
    min_version: Tls12,
    trust_policy: SystemRoots,
    timeout_ms: 10000,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum TlsStreamState {
  Handshaking
  Open
  Shutdown
  Closed
}

///|
#derive(Eq, Debug)
pub(all) suberror TlsError {
  InvalidConfig(String)
  HandshakeFailed(String)
  CertificateRejected(String)
  PinMismatch(String)
  IoFailed(String)
  Closed(String)
}

///|
pub(open) trait TlsSession {
  fn peer_host(Self) -> String
  fn negotiated_alpn(Self) -> String?
  fn tls_version(Self) -> TlsVersion
  fn state(Self) -> TlsStreamState
  fn write(Self, data : Bytes) -> Int32 raise TlsError
  fn read(Self, max_bytes : Int32) -> Bytes raise TlsError
  fn shutdown(Self) -> Unit raise TlsError
  fn close(Self) -> Unit
}

///|
pub(open) trait TlsDriver {
  fn backend_name(Self) -> String
  fn connect(Self, config : TlsClientConfig) -> &TlsSession raise TlsError
}

///|
#derive(Eq, Debug)
pub(all) struct PlatformTlsCryptoMapping {
  target : String
  crypto_owner : String
  tls_owner : String
  retires_openssl_dlopen : Bool
  retires_private_cc_gcm_spi : Bool
  sdk_gap : String
}

///|
pub fn platform_tls_crypto_mappings() -> Array[PlatformTlsCryptoMapping] {
  [
    {
      target: "macos/ios (opraying/objc2)",
      crypto_owner: "Public CommonCrypto (CC_SHA*/CCHmac/CCKeyDerivationPBKDF) + SecRandomCopyBytes + pure-MoonBit AES-GCM (zero CCCryptorGCM SPI)",
      tls_owner: "@Foundation.NSURLSession (HTTPS/SSE/WS) + @Network.{nw_parameters_create_secure_tcp,nw_tls_create_options} + @Security.SecTrust",
      retires_openssl_dlopen: true,
      retires_private_cc_gcm_spi: true,
      sdk_gap: "CryptoKit is Swift-only (no ObjC header); expose 40-LOC @objc/C-ABI AES.GCM wrapper or use Apple Security SecKey/CommonCrypto + pure MoonBit AES-GCM",
    },
    {
      target: "android (opraying/jni)",
      crypto_owner: "javax.crypto.{Cipher(AES/GCM/NoPadding),Mac,SecretKeyFactory(PBKDF2WithHmacSHA256)} + @JavaSecurity.SecureRandom",
      tls_owner: "@JavaxNetSsl.{HttpsURLConnection,SSLSocket,SSLContext,TrustManager}",
      retires_openssl_dlopen: true,
      retires_private_cc_gcm_spi: true,
      sdk_gap: "Add javax.crypto + javax.crypto.spec to mbt-jni DEFAULT_GEN_PKGS (currently JavaSecurity/JavaxNetSsl are generated, javax.crypto is missing)",
    },
    {
      target: "windows (opraying/win32)",
      crypto_owner: "@Bcrypt.{sha256,hmac_sha256,random_bytes,b_crypt_encrypt(AES-GCM),BCryptDeriveKeyPBKDF2}",
      tls_owner: "@Winhttp (WinHTTP + SChannel) and moonbitlang/async/tls SChannel backend (schannel.c)",
      retires_openssl_dlopen: true,
      retires_private_cc_gcm_spi: true,
      sdk_gap: "Add typed BCrypt AES-GCM + PBKDF2/HKDF wrappers in mbt-win32/Bcrypt and merge Wave 10 WIN32_TARGET prebuild fix",
    },
    {
      target: "linux (opraying/linux)",
      crypto_owner: "@GLib.{compute_checksum_for_bytes,compute_hmac_for_bytes} + C11 mbedTLS/Monocypher (or GnuTLS/Nettle) for AES-GCM/HKDF/PBKDF2",
      tls_owner: "@Gio.TlsClientConnection (glib-networking GnuTLS) + @Soup.Session",
      retires_openssl_dlopen: true,
      retires_private_cc_gcm_spi: true,
      sdk_gap: "GLib lacks AES-GCM/PBKDF2; bundle tiny C11 Monocypher/mbedTLS static stub or GnuTLS link via zig cc",
    },
    {
      target: "web (opraying/js)",
      crypto_owner: "@Crypto.{Crypto,SubtleCrypto} (SHA-*/HMAC/AES-GCM/HKDF/PBKDF2/getRandomValues)",
      tls_owner: "@Fetch.fetch + @WebSocket.WebSocket (browser TLS stack)",
      retires_openssl_dlopen: true,
      retires_private_cc_gcm_spi: true,
      sdk_gap: "SubtleCrypto async bindings already complete in api-baselines/js/0.1.0/Crypto.mbti",
    },
  ]
}

///|
/// Deterministic in-process TLS driver for testing SPKI pinning, ALPN
/// negotiation, TLS 1.3 handshake checks, and bidirectional stream framing.
pub(all) struct LoopbackTlsDriver {
  server_spki_pin : String
  supported_alpn : Array[String]
}

///|
pub fn LoopbackTlsDriver::new(
  server_spki_pin : String,
  supported_alpn~ : Array[String] = ["h2", "http/1.1"],
) -> LoopbackTlsDriver {
  { server_spki_pin, supported_alpn, }
}

///|
pub struct LoopbackTlsSession {
  host : String
  alpn : String?
  mut cur_state : TlsStreamState
  inbox : Array[Byte]
}

///|
pub impl TlsDriver for LoopbackTlsDriver with fn backend_name(_) {
  "loopback-tls13-contract"
}

///|
pub impl TlsDriver for LoopbackTlsDriver with fn connect(self, config) {
  if config.host == "" || config.port <= 0 || config.port > 65535 {
    raise TlsError::InvalidConfig("invalid host or port")
  }
  match config.trust_policy {
    Sha256SpkiPins(pins) => {
      let mut matched = false
      for p in pins {
        if p == self.server_spki_pin {
          matched = true
          break
        }
      }
      if !matched {
        raise TlsError::PinMismatch("server SPKI pin not in allowlist")
      }
    }
    CustomCaPem(pem) =>
      if !pem.contains("BEGIN CERTIFICATE") {
        raise TlsError::CertificateRejected("malformed CA PEM")
      }
    SystemRoots => ()
  }
  let mut chosen : String? = None
  for client_proto in config.alpn_protocols {
    if self.supported_alpn.contains(client_proto) {
      chosen = Some(client_proto)
      break
    }
  }
  LoopbackTlsSession::{
    host: config.host,
    alpn: chosen,
    cur_state: Open,
    inbox: [],
  }
}

///|
pub impl TlsSession for LoopbackTlsSession with fn peer_host(self) {
  self.host
}

///|
pub impl TlsSession for LoopbackTlsSession with fn negotiated_alpn(self) {
  self.alpn
}

///|
pub impl TlsSession for LoopbackTlsSession with fn tls_version(_) {
  Tls13
}

///|
pub impl TlsSession for LoopbackTlsSession with fn state(self) {
  self.cur_state
}

///|
pub impl TlsSession for LoopbackTlsSession with fn write(self, data) {
  if self.cur_state != Open {
    raise TlsError::Closed("TLS stream is not open for write")
  }
  for i in 0..<data.length() {
    self.inbox.push(data[i])
  }
  data.length()
}

///|
pub impl TlsSession for LoopbackTlsSession with fn read(self, max_bytes) {
  if self.cur_state == Closed {
    raise TlsError::Closed("TLS stream is closed")
  }
  if max_bytes <= 0 || self.inbox.length() == 0 {
    return b""
  }
  let take = if max_bytes < self.inbox.length() {
    max_bytes
  } else {
    self.inbox.length()
  }
  let out = Array::make(take, b'\x00')
  for i in 0..<take {
    out[i] = self.inbox.remove(0)
  }
  Bytes::from_array(out[:])
}

///|
pub impl TlsSession for LoopbackTlsSession with fn shutdown(self) {
  if self.cur_state == Open {
    self.cur_state = Shutdown
  }
}

///|
pub impl TlsSession for LoopbackTlsSession with fn close(self) {
  self.cur_state = Closed
  self.inbox.clear()
}

///|
pub extend LoopbackTlsDriver with TlsDriver::{backend_name, connect}

///|
pub extend LoopbackTlsSession with TlsSession::{
  peer_host,
  negotiated_alpn,
  tls_version,
  state,
  write,
  read,
  shutdown,
  close,
}
