///|
/// One guest argument admitted across a host call boundary.
///
/// Values are owned (strings and bytes are copied in), so a handler may keep
/// them past the call. Engines must not coerce guest values (`toString` /
/// `valueOf`) when producing a `HostArg`.
/// Acyclic: variants hold only immutable `String`/`Bytes` or scalars.
#unsafe_cycle_free
#derive(Debug, Eq)
pub(all) enum HostArg {
  Undef
  Null
  Bool(Bool)
  Number(Double)
  Str(String)
  Bytes(Bytes)
}

///|
pub extend HostArg with @debug.Debug::{to_repr}

///|
pub extend HostArg with Eq::{equal, not_equal}

///|
pub impl Show for HostArg with fn output(self, logger) {
  match self {
    Undef => logger.write_string("Undef")
    Null => logger.write_string("Null")
    Bool(b) => {
      logger.write_string("Bool(")
      Show::output(b, logger)
      logger.write_char(')')
    }
    Number(n) => {
      logger.write_string("Number(")
      Show::output(n, logger)
      logger.write_char(')')
    }
    Str(s) => {
      logger.write_string("Str(")
      logger.write_string(s)
      logger.write_char(')')
    }
    Bytes(b) => {
      logger.write_string("Bytes(len=")
      Show::output(b.length(), logger)
      logger.write_char(')')
    }
  }
}

///|
/// Value returned to the guest.
///
/// - `Void` and `Undef` both surface as `undefined`; `Void` marks "no result".
/// - `Int` is a 32-bit integer fast lane (engines may avoid boxing a double).
/// - `Numbers` surfaces as a `Float64Array` (or plain array) of doubles.
/// - `Bytes` surfaces as a fresh `Uint8Array`; `ExternalBytes` lets the engine
///   wrap the buffer without copying when it can.
/// Acyclic: variants hold only immutable `String`/`Bytes` or scalar `Array[Double]`.
#unsafe_cycle_free
#derive(Debug, Eq)
pub(all) enum HostRet {
  Void
  Undef
  Null
  Bool(Bool)
  Number(Double)
  Int(Int32)
  Str(String)
  Numbers(Array[Double])
  Bytes(Bytes)
  ExternalBytes(Bytes)
}

///|
pub extend HostRet with @debug.Debug::{to_repr}

///|
pub extend HostRet with Eq::{equal, not_equal}

///|
pub impl Show for HostRet with fn output(self, logger) {
  match self {
    Void => logger.write_string("Void")
    Undef => logger.write_string("Undef")
    Null => logger.write_string("Null")
    Bool(b) => {
      logger.write_string("Bool(")
      Show::output(b, logger)
      logger.write_char(')')
    }
    Number(n) => {
      logger.write_string("Number(")
      Show::output(n, logger)
      logger.write_char(')')
    }
    Int(n) => {
      logger.write_string("Int(")
      Show::output(n, logger)
      logger.write_char(')')
    }
    Str(s) => {
      logger.write_string("Str(")
      logger.write_string(s)
      logger.write_char(')')
    }
    Numbers(xs) => {
      logger.write_string("Numbers(len=")
      Show::output(xs.length(), logger)
      logger.write_char(')')
    }
    Bytes(b) => {
      logger.write_string("Bytes(len=")
      Show::output(b.length(), logger)
      logger.write_char(')')
    }
    ExternalBytes(b) => {
      logger.write_string("ExternalBytes(len=")
      Show::output(b.length(), logger)
      logger.write_char(')')
    }
  }
}

///|
/// The argument at `index` as a string, or `""` when absent or not a string.
#inline
pub fn arg_str(args : ArrayView[HostArg], index : Int32) -> String {
  if index < 0 || index >= args.length() {
    return ""
  }
  // SAFETY: guarded by `0 <= index < args.length()` above
  match args.unsafe_get(index) {
    Str(s) => s
    _ => ""
  }
}

///|
/// The argument at `index` as a number, or `None` when absent or not a number.
#inline
pub fn arg_number(args : ArrayView[HostArg], index : Int32) -> Double? {
  if index < 0 || index >= args.length() {
    return None
  }
  // SAFETY: guarded by `0 <= index < args.length()` above
  match args.unsafe_get(index) {
    Number(n) => Some(n)
    _ => None
  }
}

///|
/// The argument at `index` as a bool, or `None` when absent or not a bool.
#inline
pub fn arg_bool(args : ArrayView[HostArg], index : Int32) -> Bool? {
  if index < 0 || index >= args.length() {
    return None
  }
  // SAFETY: guarded by `0 <= index < args.length()` above
  match args.unsafe_get(index) {
    Bool(b) => Some(b)
    _ => None
  }
}

///|
/// The argument at `index` as bytes, or `None` when absent or not bytes.
#inline
pub fn arg_bytes(args : ArrayView[HostArg], index : Int32) -> Bytes? {
  if index < 0 || index >= args.length() {
    return None
  }
  // SAFETY: guarded by `0 <= index < args.length()` above
  match args.unsafe_get(index) {
    Bytes(b) => Some(b)
    _ => None
  }
}

///|
pub extend HostArg with Show::{output, to_string}

///|
pub extend HostRet with Show::{output, to_string}
