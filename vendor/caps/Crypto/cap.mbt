///|
priv struct CallbackCryptoDriver {
  rb : (Int32) -> Result[Bytes, String]
}

///|
impl CryptoDriver for CallbackCryptoDriver with fn fill_random(self, len) {
  match (self.rb)(len) {
    Ok(b) => b
    Err(e) => raise CryptoError::OperationError(e)
  }
}

///|
/// Per-session capability host wrapping `CryptoSession` plus WebCrypto dispatch
/// error/meta state and optional custom `sha256` / `randomBytes` providers.
pub struct CryptoCapHost {
  priv session : CryptoSession
  priv sha256 : (Bytes) -> Bytes
  priv random_bytes : ((Int32) -> Result[Bytes, String])?
  priv use_driver_random : Bool
  priv mut rng_ctr : UInt64
  priv mut last_error : String
  priv mut last_meta_json : String
}

///|
pub fn CryptoCapHost::new(
  driver~ : &CryptoDriver? = None,
  sha256~ : ((Bytes) -> Bytes)? = None,
  random_bytes~ : ((Int32) -> Result[Bytes, String])? = None,
) -> CryptoCapHost {
  let (session, use_driver_random) = match driver {
    Some(cd) => (CryptoSession::new_dyn(cd), true)
    None =>
      match random_bytes {
        Some(rb) =>
          (CryptoSession::new_dyn(CallbackCryptoDriver::{ rb, }), false)
        None => (CryptoSession::new_memory(), false)
      }
  }
  let sha256_impl = match sha256 {
    Some(f) => f
    None => sha256_bytes
  }
  {
    session,
    sha256: sha256_impl,
    random_bytes,
    use_driver_random,
    rng_ctr: 1UL,
    last_error: "",
    last_meta_json: "",
  }
}

///|
pub fn CryptoCapHost::session(self : CryptoCapHost) -> CryptoSession {
  self.session
}

///|
pub fn CryptoCapHost::sha256_hex(self : CryptoCapHost, input : Bytes) -> String {
  bytes_to_hex((self.sha256)(input))
}

///|
pub fn CryptoCapHost::random_bytes(
  self : CryptoCapHost,
  n : Int32,
) -> Result[Bytes, String] {
  let len = if n < 0 { 0 } else if n > 65536 { 65536 } else { n }
  if self.use_driver_random {
    Ok(self.session.get_random_values(len)) catch {
      err => Err("\{err}")
    }
  } else {
    match self.random_bytes {
      Some(f) => f(len)
      None => {
        let seed = (self.sha256)(@utf8.encode("\{self.rng_ctr}"))
        self.rng_ctr += 1UL
        let out = Bytes::makei(len, fn(i) { seed[i % seed.length()] })
        Ok(out)
      }
    }
  }
}

///|
pub fn CryptoCapHost::get_random_values(
  self : CryptoCapHost,
  len : Int32,
) -> Result[Bytes, String] {
  try {
    let out = self.session.get_random_values(len)
    self.last_error = ""
    self.last_meta_json = ""
    Ok(out)
  } catch {
    err => {
      let msg = "\{err}"
      self.last_error = msg
      self.last_meta_json = ""
      Err(msg)
    }
  }
}

///|
pub fn CryptoCapHost::random_uuid(
  self : CryptoCapHost,
) -> Result[String, String] {
  try {
    let u = self.session.random_uuid()
    self.last_error = ""
    self.last_meta_json = ""
    Ok(u)
  } catch {
    err => {
      let msg = "\{err}"
      self.last_error = msg
      self.last_meta_json = ""
      Err(msg)
    }
  }
}

///|
pub fn CryptoCapHost::dispatch(
  self : CryptoCapHost,
  req_json : String,
  data : Bytes,
  extra : Bytes,
) -> Result[Bytes, String] {
  try {
    let (meta, out) = self.session.dispatch(req_json, data, extra)
    self.last_error = ""
    self.last_meta_json = meta
    Ok(out)
  } catch {
    err => {
      let msg = "\{err}"
      self.last_error = msg
      self.last_meta_json = ""
      Err(msg)
    }
  }
}

///|
pub fn CryptoCapHost::last_error(self : CryptoCapHost) -> String {
  self.last_error
}

///|
pub fn CryptoCapHost::last_meta_json(self : CryptoCapHost) -> String {
  self.last_meta_json
}

///|
pub fn CryptoCapHost::reset_session(self : CryptoCapHost) -> Unit {
  self.session.clear_keys()
  self.last_error = ""
  self.last_meta_json = ""
}

///|
/// Capability contract of `crypto` (SHA-256, CSPRNG, UUIDv4, and WebCrypto
/// SubtleCrypto handle-backed dispatch).
pub fn crypto_cap_table() -> @cap_table.CapTable[CryptoCapHost] {
  @cap_table.CapTable::new(
    "crypto",
    doc="Cryptographic hashing, CSPRNG, UUIDv4, and session-scoped SubtleCrypto dispatch.",
    [
      @cap_table.OpSpec::new(
        "sha256Hex",
        args=[("input", Opt(BytesOrStr))],
        ret=Str,
        fn(h, args) {
          let input = match args.get(0) {
            Some(Bytes(b)) => b
            Some(Str(s)) => @utf8.encode(s)
            _ => b""
          }
          Ok(Str(h.sha256_hex(input)))
        },
      ),
      @cap_table.OpSpec::new("randomBytes", args=[("length", Int)], ret=Bytes, fn(
        h,
        args,
      ) {
        match h.random_bytes(@cap_table.arg_int(args, 0)) {
          Ok(b) => Ok(Bytes(b))
          Err(e) => Err(@HostValue.HostError::internal(e))
        }
      }),
      @cap_table.OpSpec::new(
        "getRandomValues",
        args=[("length", Int)],
        ret=Bytes,
        fn(h, args) {
          match h.get_random_values(@cap_table.arg_int(args, 0)) {
            Ok(b) => Ok(Bytes(b))
            Err(e) => Err(@HostValue.HostError::internal(e))
          }
        },
      ),
      @cap_table.OpSpec::new("randomUUID", ret=Str, fn(h, _args) {
        match h.random_uuid() {
          Ok(u) => Ok(Str(u))
          Err(e) => Err(@HostValue.HostError::internal(e))
        }
      }),
      @cap_table.OpSpec::new(
        "dispatch",
        args=[("reqJson", Str), ("data", Opt(Bytes)), ("extra", Opt(Bytes))],
        ret=Bytes,
        fn(h, args) {
          let req_json = @HostValue.arg_str(args, 0)
          let data = @HostValue.arg_bytes(args, 1).unwrap_or(b"")
          let extra = @HostValue.arg_bytes(args, 2).unwrap_or(b"")
          match h.dispatch(req_json, data, extra) {
            Ok(out) => Ok(Bytes(out))
            Err(e) => Err(@HostValue.HostError::internal(e))
          }
        },
      ),
      @cap_table.OpSpec::new("lastError", ret=Str, fn(h, _args) {
        Ok(Str(h.last_error()))
      }),
      @cap_table.OpSpec::new("lastMetaJson", ret=Str, fn(h, _args) {
        Ok(Str(h.last_meta_json()))
      }),
      @cap_table.OpSpec::new("resetSession", ret=Void, fn(h, _args) {
        h.reset_session()
        Ok(Void)
      }),
    ],
  )
}

///|
/// Package the `crypto` capability for `CapSession::mount` or Hermes
/// `extension_of`. Reload clears session key handles cleanly.
pub fn crypto_cap_mount(
  driver~ : &CryptoDriver? = None,
  sha256~ : ((Bytes) -> Bytes)? = None,
  random_bytes~ : ((Int32) -> Result[Bytes, String])? = None,
) -> @cap_mount.CapMount[CryptoCapHost] {
  @cap_mount.CapMount::new(
    crypto_cap_table(),
    make_host=fn() { CryptoCapHost::new(driver~, sha256~, random_bytes~) },
    on_reload=Destroy,
    destroy=fn(h) { h.reset_session() },
  )
}
