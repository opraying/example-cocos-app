///|
/// Pluggable `CryptoDriver`, `CryptoKey` handle registry, UUIDv4 / CSPRNG, and
/// JSON/byte `CryptoSession::dispatch` (`supported_targets = "native+js"`).

///|
fn splitmix64(x : UInt64) -> UInt64 {
  let mut z = x + 0x9E3779B97F4A7C15UL
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
fn chacha_qr(
  s : FixedArray[UInt32],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
) -> Unit {
  s[a] = s[a] + s[b]
  s[d] = rotl32(s[d] ^ s[a], 16)
  s[c] = s[c] + s[d]
  s[b] = rotl32(s[b] ^ s[c], 12)
  s[a] = s[a] + s[b]
  s[d] = rotl32(s[d] ^ s[a], 8)
  s[c] = s[c] + s[d]
  s[b] = rotl32(s[b] ^ s[c], 7)
}

///|
priv struct ChaCha20Rng {
  key : FixedArray[UInt32]
  nonce : FixedArray[UInt32]
  mut counter : UInt32
}

///|
fn ChaCha20Rng::new(seed : UInt64) -> ChaCha20Rng {
  let key = FixedArray::make(8, 0U)
  let mut cur = seed
  for i in 0..<4 {
    cur = splitmix64(cur)
    key[i * 2] = (cur & 0xFFFFFFFFUL).to_uint()
    key[i * 2 + 1] = ((cur >> 32) & 0xFFFFFFFFUL).to_uint()
  }
  cur = splitmix64(cur)
  let nonce = FixedArray::make(3, 0U)
  nonce[0] = (cur & 0xFFFFFFFFUL).to_uint()
  nonce[1] = ((cur >> 32) & 0xFFFFFFFFUL).to_uint()
  nonce[2] = (splitmix64(cur) & 0xFFFFFFFFUL).to_uint()
  { key, nonce, counter: 1U, }
}

///|
fn ChaCha20Rng::next_block(self : ChaCha20Rng) -> FixedArray[Byte] {
  let init : FixedArray[UInt32] = [
    0x61707865U,
    0x3320646EU,
    0x79622D32U,
    0x6B206574U,
    self.key[0],
    self.key[1],
    self.key[2],
    self.key[3],
    self.key[4],
    self.key[5],
    self.key[6],
    self.key[7],
    self.counter,
    self.nonce[0],
    self.nonce[1],
    self.nonce[2],
  ]
  self.counter += 1U
  let st = FixedArray::makei(16, fn(i) { init[i] })
  for _r in 0..<10 {
    chacha_qr(st, 0, 4, 8, 12)
    chacha_qr(st, 1, 5, 9, 13)
    chacha_qr(st, 2, 6, 10, 14)
    chacha_qr(st, 3, 7, 11, 15)
    chacha_qr(st, 0, 5, 10, 15)
    chacha_qr(st, 1, 6, 11, 12)
    chacha_qr(st, 2, 7, 8, 13)
    chacha_qr(st, 3, 4, 9, 14)
  }
  let out = FixedArray::make(64, b'\x00')
  for i in 0..<16 {
    let w = st[i] + init[i]
    out[i * 4] = (w & 0xFFU).to_byte()
    out[i * 4 + 1] = ((w >> 8) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((w >> 16) & 0xFFU).to_byte()
    out[i * 4 + 3] = ((w >> 24) & 0xFFU).to_byte()
  }
  out
}

///|
fn ChaCha20Rng::fill_bytes(self : ChaCha20Rng, len : Int32) -> Bytes {
  if len <= 0 {
    return Bytes::make(0, b'\x00')
  }
  let out = FixedArray::make(len, b'\x00')
  let mut pos = 0
  while pos < len {
    let blk = self.next_block()
    let take = if len - pos < 64 { len - pos } else { 64 }
    for i in 0..<take {
      out[pos + i] = blk[i]
    }
    pos += take
  }
  Bytes::makei(len, fn(i) { out[i] })
}

///|
/// Entropy source trait allowing OS hardware CSPRNG (`BCryptGenRandom`,
/// `SecRandomCopyBytes`, `/dev/urandom`) or deterministic test drivers.
pub(open) trait CryptoDriver {
  fn fill_random(Self, Int32) -> Bytes raise CryptoError
}

///|
/// Deterministic ChaCha20 CSPRNG driver for pure unit tests and offline sandboxes.
pub struct MemoryCryptoDriver {
  priv rng : ChaCha20Rng
}

///|
pub fn MemoryCryptoDriver::new(
  seed~ : UInt64 = 0x243F6A8885A308D3UL,
) -> MemoryCryptoDriver {
  { rng: ChaCha20Rng::new(seed), }
}

///|
pub extend MemoryCryptoDriver with CryptoDriver::{fill_random}

///|
pub impl CryptoDriver for MemoryCryptoDriver with fn fill_random(self, len) {
  self.rng.fill_bytes(len)
}

///|
/// W3C `CryptoKey.type`.
#derive(Eq, Debug)
pub(all) enum CryptoKeyType {
  Secret
  Public
  Private
}

///|
pub extend CryptoKeyType with Eq::{equal, not_equal}

///|
pub extend CryptoKeyType with @debug.Debug::{to_repr}

///|
fn CryptoKeyType::to_wire(self : CryptoKeyType) -> String {
  match self {
    Secret => "secret"
    Public => "public"
    Private => "private"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CryptoKeyAlg {
  Hmac(HashAlgorithm)
  AesGcm(Int32)
  Hkdf
  Pbkdf2
  Ed25519
}

///|
pub extend CryptoKeyAlg with Eq::{equal, not_equal}

///|
pub extend CryptoKeyAlg with @debug.Debug::{to_repr}

///|
priv struct CryptoKeyRecord {
  id : Int32
  key_type : CryptoKeyType
  alg : CryptoKeyAlg
  extractable : Bool
  usages : Array[String]
  secret_bytes : Bytes
  public_bytes : Bytes
}

///|
fn has_usage(rec : CryptoKeyRecord, usage : String) -> Bool {
  for u in rec.usages {
    if u == usage {
      return true
    }
  }
  false
}

///|
fn key_alg_json(alg : CryptoKeyAlg, secret_len : Int32) -> Json {
  let m : Map[String, Json] = Map([])
  match alg {
    Hmac(h) => {
      m.set("name", Json::string("HMAC"))
      let hm : Map[String, Json] = Map([])
      hm.set("name", Json::string(h.name()))
      m.set("hash", Json::object(hm))
      m.set("length", Json::number((secret_len * 8).to_double()))
    }
    AesGcm(bits) => {
      m.set("name", Json::string("AES-GCM"))
      m.set("length", Json::number(bits.to_double()))
    }
    Hkdf => m.set("name", Json::string("HKDF"))
    Pbkdf2 => m.set("name", Json::string("PBKDF2"))
    Ed25519 => m.set("name", Json::string("Ed25519"))
  }
  Json::object(m)
}

///|
fn key_meta_json(rec : CryptoKeyRecord) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("keyId", Json::number(rec.id.to_double()))
  obj.set("type", Json::string(rec.key_type.to_wire()))
  obj.set("extractable", Json::boolean(rec.extractable))
  obj.set("algorithm", key_alg_json(rec.alg, rec.secret_bytes.length()))
  let us : Array[Json] = []
  for u in rec.usages {
    us.push(Json::string(u))
  }
  obj.set("usages", Json::array(us))
  Json::object(obj)
}

///|
/// Isolated `CryptoSession` managing CSPRNG entropy and `CryptoKey` handles.
pub struct CryptoSession {
  priv driver : &CryptoDriver
  priv keys : Map[Int32, CryptoKeyRecord]
  priv mut next_key_id : Int32
}

///|
pub fn[D : CryptoDriver] CryptoSession::new(driver : D) -> CryptoSession {
  { driver, keys: Map([]), next_key_id: 1, }
}

///|
pub fn CryptoSession::new_dyn(driver : &CryptoDriver) -> CryptoSession {
  { driver, keys: Map([]), next_key_id: 1, }
}

///|
pub fn CryptoSession::new_memory(
  seed~ : UInt64 = 0x243F6A8885A308D3UL,
) -> CryptoSession {
  CryptoSession::new(MemoryCryptoDriver::new(seed~))
}

///|
/// Releases all key handles (e.g. during HMR guest reload or session close).
pub fn CryptoSession::clear_keys(self : CryptoSession) -> Unit {
  self.keys.clear()
  self.next_key_id = 1
}

///|
pub fn CryptoSession::key_count(self : CryptoSession) -> Int32 {
  self.keys.length()
}

///|
fn CryptoSession::alloc_key(
  self : CryptoSession,
  key_type : CryptoKeyType,
  alg : CryptoKeyAlg,
  extractable : Bool,
  usages : Array[String],
  secret_bytes : Bytes,
  public_bytes : Bytes,
) -> CryptoKeyRecord {
  let id = self.next_key_id
  self.next_key_id += 1
  let rec : CryptoKeyRecord = {
    id,
    key_type,
    alg,
    extractable,
    usages,
    secret_bytes,
    public_bytes,
  }
  self.keys.set(id, rec)
  rec
}

///|
fn CryptoSession::get_key(
  self : CryptoSession,
  id : Int32,
) -> CryptoKeyRecord raise CryptoError {
  match self.keys.get(id) {
    Some(r) => r
    None => raise CryptoError::DataError("Unknown CryptoKey id \{id}")
  }
}

///|
/// Implements `crypto.getRandomValues(len)` enforcing the W3C 65,536-byte quota.
pub fn CryptoSession::get_random_values(
  self : CryptoSession,
  len : Int32,
) -> Bytes raise CryptoError {
  if len < 0 || len > 65536 {
    raise CryptoError::QuotaExceededError(
      "getRandomValues length \{len} exceeds 65536 byte quota",
    )
  }
  if len == 0 {
    return Bytes::make(0, b'\x00')
  }
  self.driver.fill_random(len)
}

///|
/// Generates an RFC 4122 version-4 UUID string.
pub fn CryptoSession::random_uuid(
  self : CryptoSession,
) -> String raise CryptoError {
  let raw = self.driver.fill_random(16)
  if raw.length() != 16 {
    raise CryptoError::OperationError(
      "CryptoDriver returned \{raw.length()} bytes instead of 16",
    )
  }
  let arr = FixedArray::makei(16, fn(i) { raw[i] })
  arr[6] = ((arr[6].to_int() & 0x0F) | 0x40).to_byte()
  arr[8] = ((arr[8].to_int() & 0x3F) | 0x80).to_byte()
  let b = Bytes::makei(16, fn(i) { arr[i] })
  let h = bytes_to_hex(b)
  let sb = StringBuilder()
  let mut idx = 0
  for ch in h {
    if idx == 8 || idx == 12 || idx == 16 || idx == 20 {
      sb.write_char('-')
    }
    sb.write_char(ch)
    idx += 1
  }
  sb.to_string()
}

///|
fn json_parse_obj(s : String) -> Map[String, Json] raise CryptoError {
  let parsed = @json.parse(s) catch {
    err => raise CryptoError::InvalidJson("Invalid JSON: \{err}")
  }
  match parsed {
    Object(m) => m
    _ => raise CryptoError::InvalidJson("Expected JSON object")
  }
}

///|
fn j_req_str(m : Map[String, Json], key : String) -> String raise CryptoError {
  match m.get(key) {
    Some(String(s)) => s
    _ => raise CryptoError::InvalidJson("Missing string field '\{key}'")
  }
}

///|
fn j_opt_str(m : Map[String, Json], key : String) -> String? raise CryptoError {
  match m.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ => raise CryptoError::InvalidJson("Expected string for '\{key}'")
  }
}

///|
fn j_req_int(m : Map[String, Json], key : String) -> Int32 raise CryptoError {
  match m.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => raise CryptoError::InvalidJson("Missing number field '\{key}'")
  }
}

///|
fn j_opt_int(
  m : Map[String, Json],
  key : String,
  default : Int32,
) -> Int32 raise CryptoError {
  match m.get(key) {
    None | Some(Null) => default
    Some(Number(n, ..)) => n.to_int()
    _ => raise CryptoError::InvalidJson("Expected number for '\{key}'")
  }
}

///|
fn j_opt_bool(
  m : Map[String, Json],
  key : String,
  default : Bool,
) -> Bool raise CryptoError {
  match m.get(key) {
    None | Some(Null) => default
    Some(True) => true
    Some(False) => false
    _ => raise CryptoError::InvalidJson("Expected boolean for '\{key}'")
  }
}

///|
fn j_req_usages(
  m : Map[String, Json],
  key : String,
) -> Array[String] raise CryptoError {
  match m.get(key) {
    None | Some(Null) => []
    Some(Array(xs)) => {
      let out : Array[String] = []
      for x in xs {
        match x {
          String(s) => out.push(s)
          _ => raise CryptoError::InvalidJson("Usage entries must be strings")
        }
      }
      out
    }
    _ => raise CryptoError::InvalidJson("Expected array for '\{key}'")
  }
}

///|
fn j_bytes_from_hex_opt(
  m : Map[String, Json],
  key : String,
) -> Bytes raise CryptoError {
  match j_opt_str(m, key) {
    Some(h) if h != "" => hex_to_bytes(h)
    _ => Bytes::make(0, b'\x00')
  }
}

///|
fn normalize_alg_name(name : String) -> String {
  let sb = StringBuilder()
  for c in name {
    let cp = c.to_int()
    if cp >= 97 && cp <= 122 {
      sb.write_char(Int32::unsafe_to_char(cp - 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Dispatches a JSON `SubtleCrypto` / `Crypto` request (`op` + binary `data`
/// + optional `extra` AAD/signature bytes) and returns `(meta_json, out_bytes)`.
pub fn CryptoSession::dispatch(
  self : CryptoSession,
  req_json : String,
  data : Bytes,
  extra : Bytes,
) -> (String, Bytes) raise CryptoError {
  let req = json_parse_obj(req_json)
  let op = j_req_str(req, "op")
  match op {
    "randomUUID" => {
      let uuid = self.random_uuid()
      let obj : Map[String, Json] = Map([])
      obj.set("uuid", Json::string(uuid))
      (Json::object(obj).stringify(), Bytes::make(0, b'\x00'))
    }
    "digest" => {
      let hash = parse_hash_alg_or_raise(j_req_str(req, "hash"))
      ("", hash_bytes_alg(hash, data))
    }
    "generateKey" => {
      let alg = normalize_alg_name(j_req_str(req, "algorithm"))
      let extractable = j_opt_bool(req, "extractable", true)
      let usages = j_req_usages(req, "usages")
      match alg {
        "HMAC" => {
          let hash = parse_hash_alg_or_raise(j_req_str(req, "hash"))
          let bits = j_opt_int(req, "length", hash.block_len() * 8)
          if bits <= 0 || bits % 8 != 0 {
            raise CryptoError::OperationError(
              "Invalid HMAC key bit length \{bits}",
            )
          }
          let raw = self.driver.fill_random(bits / 8)
          let rec = self.alloc_key(
            Secret,
            Hmac(hash),
            extractable,
            usages,
            raw,
            Bytes::make(0, b'\x00'),
          )
          (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
        }
        "AES-GCM" => {
          let bits = j_opt_int(req, "length", 256)
          if bits != 128 && bits != 192 && bits != 256 {
            raise CryptoError::OperationError(
              "AES-GCM length must be 128, 192, or 256",
            )
          }
          let raw = self.driver.fill_random(bits / 8)
          let rec = self.alloc_key(
            Secret,
            AesGcm(bits),
            extractable,
            usages,
            raw,
            Bytes::make(0, b'\x00'),
          )
          (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
        }
        "ED25519" => {
          let seed = self.driver.fill_random(32)
          let pub_key = ed25519_public_key_from_seed(seed)
          let pub_usages : Array[String] = []
          let priv_usages : Array[String] = []
          for u in usages {
            if u == "verify" {
              pub_usages.push(u)
            } else if u == "sign" {
              priv_usages.push(u)
            }
          }
          let pub_rec = self.alloc_key(
            Public,
            Ed25519,
            true,
            pub_usages,
            Bytes::make(0, b'\x00'),
            pub_key,
          )
          let priv_rec = self.alloc_key(
            Private,
            Ed25519,
            extractable,
            priv_usages,
            seed,
            pub_key,
          )
          let pair : Map[String, Json] = Map([])
          pair.set("publicKey", key_meta_json(pub_rec))
          pair.set("privateKey", key_meta_json(priv_rec))
          (Json::object(pair).stringify(), Bytes::make(0, b'\x00'))
        }
        _ =>
          raise CryptoError::NotSupported(
            "Unsupported generateKey algorithm: \{alg}",
          )
      }
    }
    "importKey" => {
      let fmt = j_req_str(req, "format")
      let alg = normalize_alg_name(j_req_str(req, "algorithm"))
      let extractable = j_opt_bool(req, "extractable", true)
      let usages = j_req_usages(req, "usages")
      match alg {
        "HMAC" => {
          if fmt != "raw" {
            raise CryptoError::NotSupported(
              "HMAC importKey only supports 'raw' format",
            )
          }
          if data.length() == 0 {
            raise CryptoError::DataError("HMAC key data must not be empty")
          }
          let hash = parse_hash_alg_or_raise(j_req_str(req, "hash"))
          let rec = self.alloc_key(
            Secret,
            Hmac(hash),
            extractable,
            usages,
            data,
            Bytes::make(0, b'\x00'),
          )
          (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
        }
        "AES-GCM" => {
          if fmt != "raw" {
            raise CryptoError::NotSupported(
              "AES-GCM importKey only supports 'raw' format",
            )
          }
          let bits = data.length() * 8
          if bits != 128 && bits != 192 && bits != 256 {
            raise CryptoError::DataError(
              "AES-GCM raw key must be 16, 24, or 32 bytes",
            )
          }
          let rec = self.alloc_key(
            Secret,
            AesGcm(bits),
            extractable,
            usages,
            data,
            Bytes::make(0, b'\x00'),
          )
          (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
        }
        "HKDF" => {
          if fmt != "raw" {
            raise CryptoError::NotSupported(
              "HKDF importKey only supports 'raw' format",
            )
          }
          let rec = self.alloc_key(
            Secret,
            Hkdf,
            false,
            usages,
            data,
            Bytes::make(0, b'\x00'),
          )
          (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
        }
        "PBKDF2" => {
          if fmt != "raw" {
            raise CryptoError::NotSupported(
              "PBKDF2 importKey only supports 'raw' format",
            )
          }
          let rec = self.alloc_key(
            Secret,
            Pbkdf2,
            false,
            usages,
            data,
            Bytes::make(0, b'\x00'),
          )
          (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
        }
        "ED25519" =>
          match fmt {
            "raw" => {
              if data.length() != 32 {
                raise CryptoError::DataError(
                  "Ed25519 raw public key must be 32 bytes",
                )
              }
              let rec = self.alloc_key(
                Public,
                Ed25519,
                extractable,
                usages,
                Bytes::make(0, b'\x00'),
                data,
              )
              (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
            }
            "spki" => {
              let pk = ed25519_unwrap_spki(data)
              let rec = self.alloc_key(
                Public,
                Ed25519,
                extractable,
                usages,
                Bytes::make(0, b'\x00'),
                pk,
              )
              (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
            }
            "pkcs8" => {
              let seed = ed25519_unwrap_pkcs8(data)
              let pk = ed25519_public_key_from_seed(seed)
              let rec = self.alloc_key(
                Private,
                Ed25519,
                extractable,
                usages,
                seed,
                pk,
              )
              (key_meta_json(rec).stringify(), Bytes::make(0, b'\x00'))
            }
            _ =>
              raise CryptoError::NotSupported(
                "Unsupported Ed25519 import format: \{fmt}",
              )
          }
        _ =>
          raise CryptoError::NotSupported(
            "Unsupported importKey algorithm: \{alg}",
          )
      }
    }
    "exportKey" => {
      let fmt = j_req_str(req, "format")
      let rec = self.get_key(j_req_int(req, "keyId"))
      if !rec.extractable {
        raise CryptoError::InvalidAccessError("CryptoKey is not extractable")
      }
      match (rec.alg, fmt) {
        (Hmac(_), "raw") | (AesGcm(_), "raw") => ("", rec.secret_bytes)
        (Ed25519, "raw") =>
          match rec.key_type {
            Public => ("", rec.public_bytes)
            _ =>
              raise CryptoError::InvalidAccessError(
                "Cannot raw-export Ed25519 private key",
              )
          }
        (Ed25519, "spki") =>
          match rec.key_type {
            Public => ("", ed25519_wrap_spki(rec.public_bytes))
            _ =>
              raise CryptoError::InvalidAccessError(
                "SPKI export requires an Ed25519 public key",
              )
          }
        (Ed25519, "pkcs8") =>
          match rec.key_type {
            Private => ("", ed25519_wrap_pkcs8(rec.secret_bytes))
            _ =>
              raise CryptoError::InvalidAccessError(
                "PKCS#8 export requires an Ed25519 private key",
              )
          }
        _ =>
          raise CryptoError::NotSupported("Unsupported export format '\{fmt}'")
      }
    }
    "sign" => {
      let alg = normalize_alg_name(j_req_str(req, "algorithm"))
      let rec = self.get_key(j_req_int(req, "keyId"))
      if !has_usage(rec, "sign") {
        raise CryptoError::InvalidAccessError("Key does not allow 'sign' usage")
      }
      match (alg, rec.alg) {
        ("HMAC", Hmac(h)) => ("", hmac_bytes_alg(h, rec.secret_bytes, data))
        ("ED25519", Ed25519) =>
          match rec.key_type {
            Private => ("", ed25519_sign(rec.secret_bytes, data))
            _ =>
              raise CryptoError::InvalidAccessError(
                "Ed25519 sign requires private key",
              )
          }
        _ =>
          raise CryptoError::InvalidAccessError(
            "Key algorithm mismatch for sign(\{alg})",
          )
      }
    }
    "verify" => {
      let alg = normalize_alg_name(j_req_str(req, "algorithm"))
      let rec = self.get_key(j_req_int(req, "keyId"))
      if !has_usage(rec, "verify") {
        raise CryptoError::InvalidAccessError(
          "Key does not allow 'verify' usage",
        )
      }
      let ok = match (alg, rec.alg) {
        ("HMAC", Hmac(h)) => hmac_verify(h, rec.secret_bytes, data, extra)
        ("ED25519", Ed25519) =>
          match rec.key_type {
            Public => ed25519_verify(rec.public_bytes, data, extra)
            _ =>
              raise CryptoError::InvalidAccessError(
                "Ed25519 verify requires public key",
              )
          }
        _ =>
          raise CryptoError::InvalidAccessError(
            "Key algorithm mismatch for verify(\{alg})",
          )
      }
      let obj : Map[String, Json] = Map([])
      obj.set("verified", Json::boolean(ok))
      (Json::object(obj).stringify(), Bytes::make(0, b'\x00'))
    }
    "encrypt" => {
      let alg = normalize_alg_name(j_req_str(req, "algorithm"))
      let rec = self.get_key(j_req_int(req, "keyId"))
      if !has_usage(rec, "encrypt") {
        raise CryptoError::InvalidAccessError(
          "Key does not allow 'encrypt' usage",
        )
      }
      match (alg, rec.alg) {
        ("AES-GCM", AesGcm(_)) => {
          let iv = hex_to_bytes(j_req_str(req, "ivHex"))
          let tag_bits = j_opt_int(req, "tagLength", 128)
          (
            "",
            aes_gcm_encrypt_with_tag(
              rec.secret_bytes,
              iv,
              data,
              extra,
              tag_bits~,
            ),
          )
        }
        _ =>
          raise CryptoError::InvalidAccessError(
            "Key algorithm mismatch for encrypt(\{alg})",
          )
      }
    }
    "decrypt" => {
      let alg = normalize_alg_name(j_req_str(req, "algorithm"))
      let rec = self.get_key(j_req_int(req, "keyId"))
      if !has_usage(rec, "decrypt") {
        raise CryptoError::InvalidAccessError(
          "Key does not allow 'decrypt' usage",
        )
      }
      match (alg, rec.alg) {
        ("AES-GCM", AesGcm(_)) => {
          let iv = hex_to_bytes(j_req_str(req, "ivHex"))
          let tag_bits = j_opt_int(req, "tagLength", 128)
          (
            "",
            aes_gcm_decrypt_with_tag(
              rec.secret_bytes,
              iv,
              data,
              extra,
              tag_bits~,
            ),
          )
        }
        _ =>
          raise CryptoError::InvalidAccessError(
            "Key algorithm mismatch for decrypt(\{alg})",
          )
      }
    }
    "deriveBits" => {
      let alg = normalize_alg_name(j_req_str(req, "algorithm"))
      let rec = self.get_key(j_req_int(req, "keyId"))
      if !has_usage(rec, "deriveBits") {
        raise CryptoError::InvalidAccessError(
          "Key does not allow 'deriveBits' usage",
        )
      }
      let hash = parse_hash_alg_or_raise(j_req_str(req, "hash"))
      let bit_length = j_req_int(req, "length")
      let salt = j_bytes_from_hex_opt(req, "saltHex")
      match (alg, rec.alg) {
        ("HKDF", Hkdf) => {
          let info = j_bytes_from_hex_opt(req, "infoHex")
          ("", hkdf_derive_bits(hash, rec.secret_bytes, salt, info, bit_length))
        }
        ("PBKDF2", Pbkdf2) => {
          let iterations = j_req_int(req, "iterations")
          (
            "",
            pbkdf2_derive_bits(
              hash,
              rec.secret_bytes,
              salt,
              iterations,
              bit_length,
            ),
          )
        }
        _ =>
          raise CryptoError::InvalidAccessError(
            "Key algorithm mismatch for deriveBits(\{alg})",
          )
      }
    }
    "deriveKey" => {
      let alg = normalize_alg_name(j_req_str(req, "algorithm"))
      let rec = self.get_key(j_req_int(req, "keyId"))
      if !has_usage(rec, "deriveKey") {
        raise CryptoError::InvalidAccessError(
          "Key does not allow 'deriveKey' usage",
        )
      }
      let hash = parse_hash_alg_or_raise(j_req_str(req, "hash"))
      let salt = j_bytes_from_hex_opt(req, "saltHex")
      let derived_alg_name = normalize_alg_name(
        j_req_str(req, "derivedAlgorithm"),
      )
      let extractable = j_opt_bool(req, "extractable", true)
      let usages = j_req_usages(req, "usages")
      let (derived_alg, bit_length) = match derived_alg_name {
        "AES-GCM" => {
          let bits = j_opt_int(req, "derivedLength", 256)
          if bits != 128 && bits != 192 && bits != 256 {
            raise CryptoError::OperationError(
              "Invalid derived AES-GCM length \{bits}",
            )
          }
          (AesGcm(bits), bits)
        }
        "HMAC" => {
          let dh = parse_hash_alg_or_raise(j_req_str(req, "derivedHash"))
          let bits = j_opt_int(req, "derivedLength", dh.block_len() * 8)
          (Hmac(dh), bits)
        }
        _ =>
          raise CryptoError::NotSupported(
            "Unsupported derived key algorithm: \{derived_alg_name}",
          )
      }
      let raw = match (alg, rec.alg) {
        ("HKDF", Hkdf) => {
          let info = j_bytes_from_hex_opt(req, "infoHex")
          hkdf_derive_bits(hash, rec.secret_bytes, salt, info, bit_length)
        }
        ("PBKDF2", Pbkdf2) => {
          let iterations = j_req_int(req, "iterations")
          pbkdf2_derive_bits(
            hash,
            rec.secret_bytes,
            salt,
            iterations,
            bit_length,
          )
        }
        _ =>
          raise CryptoError::InvalidAccessError(
            "Key algorithm mismatch for deriveKey(\{alg})",
          )
      }
      let drec = self.alloc_key(
        Secret,
        derived_alg,
        extractable,
        usages,
        raw,
        Bytes::make(0, b'\x00'),
      )
      (key_meta_json(drec).stringify(), Bytes::make(0, b'\x00'))
    }
    "destroyKey" => {
      let id = j_req_int(req, "keyId")
      self.keys.remove(id)
      ("{\"ok\":true}", Bytes::make(0, b'\x00'))
    }
    _ => raise CryptoError::NotSupported("Unsupported crypto op: \{op}")
  }
}

// ============================================================================
// JS ESM Bridge State & Exports
// ============================================================================

///|
let default_crypto_session : Ref[CryptoSession] = Ref(
  CryptoSession::new_memory(),
)

///|
let last_err_state : Ref[String] = Ref("")

///|
let last_meta_state : Ref[String] = Ref("")

///|
pub fn bridge_last_error() -> String {
  last_err_state.val
}

///|
pub fn bridge_last_meta_json() -> String {
  last_meta_state.val
}

///|
pub fn crypto_reset_session(seed_lo : Int32, seed_hi : Int32) -> Unit {
  let seed = (seed_hi.reinterpret_as_uint().to_uint64() << 32) |
    seed_lo.reinterpret_as_uint().to_uint64()
  default_crypto_session.val = CryptoSession::new_memory(seed~)
  last_err_state.val = ""
  last_meta_state.val = ""
}

///|
pub fn crypto_get_random_values(len : Int32) -> Bytes {
  try {
    let out = default_crypto_session.val.get_random_values(len)
    last_err_state.val = ""
    last_meta_state.val = ""
    out
  } catch {
    err => {
      last_err_state.val = "\{err}"
      last_meta_state.val = ""
      Bytes::make(0, b'\x00')
    }
  }
}

///|
pub fn crypto_random_uuid() -> String {
  try {
    let out = default_crypto_session.val.random_uuid()
    last_err_state.val = ""
    last_meta_state.val = ""
    out
  } catch {
    err => {
      last_err_state.val = "\{err}"
      last_meta_state.val = ""
      ""
    }
  }
}

///|
pub fn crypto_dispatch(req_json : String, data : Bytes, extra : Bytes) -> Bytes {
  try {
    let (meta, out) = default_crypto_session.val.dispatch(req_json, data, extra)
    last_err_state.val = ""
    last_meta_state.val = meta
    out
  } catch {
    err => {
      last_err_state.val = "\{err}"
      last_meta_state.val = ""
      Bytes::make(0, b'\x00')
    }
  }
}
