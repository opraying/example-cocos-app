# opraying/host-value — Consumer Guide

Engine-neutral host <-> guest value and structured error model (`native+js`, zero FFI, stdlib-only) shared between MoonBit capability hosts and JavaScript engine bindings.

## Architecture

Single-package value layer (`HostValue`) defining owned argument variants (`HostArg`), return variants (`HostRet`), and structured failures (`HostError` / `HostErrorCode`). It contains no engine imports, no FFI, and no capability dispatch tables so host handlers stay decoupled from specific JS runtimes.

## Packages

- `opraying/host-value/HostValue`: `HostArg`, `HostRet`, `HostError`, `HostErrorCode`, `arg_bool`, `arg_bytes`, `arg_number`, `arg_str`.

## Common Usage Patterns

```moonbit
// Decode positional arguments with typed helpers (0-based Int32 index)
fn add_op(args : ArrayView[@HostValue.HostArg]) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  match (@HostValue.arg_number(args, 0), @HostValue.arg_number(args, 1)) {
    (Some(a), Some(b)) => Ok(Number(a + b))
    _ => Err(@HostValue.HostError::bad_args("expected two numbers"))
  }
}

// Round-trip error codes across guest boundaries by stable name
let code = @HostValue.HostErrorCode::from_name("not_found") // Some(NotFound)
let err = @HostValue.HostError::new(NotFound, "missing key")
```

## Consumer Invariants & Pitfalls

- **Stable error code strings**: Guests branch on `HostErrorCode::name()` (`unsupported_op`, `bad_args`, `denied`, `not_found`, `io`, `closed`, `internal`). Construct errors with `HostError::bad_args`, `denied`, `not_found`, `io`, `closed`, `unsupported_op`, or `internal` instead of free-form string prefixes.
- **Total positional accessors**: `arg_number`, `arg_bool`, and `arg_bytes` return `None` when out of bounds or mismatched; `arg_str` returns `""` when missing or non-string. Check length or match explicitly if `""` is meaningful.
- **`Bytes` vs `ExternalBytes` in `HostRet`**: `HostRet::Bytes` copies bytes to the guest, whereas `HostRet::ExternalBytes` signals zero-copy/external backing where supported by the host engine; `Int(Int32)` and `Numbers(Array[Double])` avoid extra allocations for numeric results.
- **Value model only**: Capability routing, schema metadata, and TypeScript declarations belong to higher-level capability packages, not `HostValue`.
