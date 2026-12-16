///|
/// Closed set of host error categories. Guests branch on the stable
/// `HostErrorCode::name` string (for example `err.code === "unsupported_op"`),
/// never on the message text.
#derive(Debug, Eq)
pub(all) enum HostErrorCode {
  /// The op or namespace is not implemented by this host.
  UnsupportedOp
  /// Wrong argument count, type, or range.
  BadArgs
  /// A permission, grant, or sandbox policy refused the call.
  Denied
  /// The addressed resource (node, file, key, handle) does not exist.
  NotFound
  /// An OS or I/O operation failed.
  Io
  /// The session, handle, or resource was already closed.
  Closed
  /// Any other host-side failure.
  Internal
}

///|
pub extend HostErrorCode with @debug.Debug::{to_repr}

///|
pub extend HostErrorCode with Eq::{equal, not_equal}

///|
/// Stable wire name of the code (snake_case).
#inline
pub fn HostErrorCode::name(self : HostErrorCode) -> String {
  match self {
    UnsupportedOp => "unsupported_op"
    BadArgs => "bad_args"
    Denied => "denied"
    NotFound => "not_found"
    Io => "io"
    Closed => "closed"
    Internal => "internal"
  }
}

///|
/// Parse a wire name produced by `HostErrorCode::name`.
pub fn HostErrorCode::from_name(name : String) -> HostErrorCode? {
  match name {
    "unsupported_op" => Some(UnsupportedOp)
    "bad_args" => Some(BadArgs)
    "denied" => Some(Denied)
    "not_found" => Some(NotFound)
    "io" => Some(Io)
    "closed" => Some(Closed)
    "internal" => Some(Internal)
    _ => None
  }
}

///|
pub impl Show for HostErrorCode with fn output(self, logger) {
  logger.write_string(self.name())
}

///|
/// Structured failure returned from a host call.
#derive(Debug, Eq)
pub(all) struct HostError {
  code : HostErrorCode
  message : String
}

///|
pub extend HostError with @debug.Debug::{to_repr}

///|
pub extend HostError with Eq::{equal, not_equal}

///|
#owned(message)
pub fn HostError::new(code : HostErrorCode, message : String) -> HostError {
  { code, message, }
}

///|
#inline(never)
pub fn HostError::unsupported_op(op : String) -> HostError {
  { code: UnsupportedOp, message: "unsupported op: \{op}", }
}

///|
#inline(never)
#owned(message)
pub fn HostError::bad_args(message : String) -> HostError {
  { code: BadArgs, message, }
}

///|
#inline(never)
#owned(message)
pub fn HostError::denied(message : String) -> HostError {
  { code: Denied, message, }
}

///|
#inline(never)
#owned(message)
pub fn HostError::not_found(message : String) -> HostError {
  { code: NotFound, message, }
}

///|
#inline(never)
#owned(message)
pub fn HostError::io(message : String) -> HostError {
  { code: Io, message, }
}

///|
#inline(never)
#owned(message)
pub fn HostError::closed(message : String) -> HostError {
  { code: Closed, message, }
}

///|
#inline(never)
#owned(message)
pub fn HostError::internal(message : String) -> HostError {
  { code: Internal, message, }
}

///|
/// `"<code>: <message>"`, the form engines put in a guest exception message.
pub impl Show for HostError with fn output(self, logger) {
  logger.write_string(self.code.name())
  logger.write_string(": ")
  logger.write_string(self.message)
}

///|
pub extend HostErrorCode with Show::{output, to_string}

///|
pub extend HostError with Show::{output, to_string}
