# opraying/host-value

Engine-neutral host <-> guest value model for MoonBit hosts and embedded or external JavaScript engines (`native` and `js`, zero FFI, zero external dependencies).

## Packages

| Package | Role |
| --- | --- |
| `opraying/host-value/HostValue` | `HostArg` (`Undef`, `Null`, `Bool`, `Number`, `Str`, `Bytes`), `HostRet` (adds `Void`, `Int`, `Numbers`, `ExternalBytes`), `HostError`, `HostErrorCode`, and positional argument helpers (`arg_bool`, `arg_bytes`, `arg_number`, `arg_str`) |

## Usage

Add `"opraying/host-value"` to your `moon.mod` and import `opraying/host-value/HostValue` in `moon.pkg`:

```moonbit
fn handle_echo(args : ArrayView[@HostValue.HostArg]) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  let msg = @HostValue.arg_str(args, 0)
  if msg.is_empty() {
    Err(@HostValue.HostError::bad_args("expected non-empty string"))
  } else {
    Ok(@HostValue.HostRet::Str(msg))
  }
}
```

## Design

Hosts and JS engine bindings share `HostArg`, `HostRet`, and `HostError` so capability handlers can be written once and served to multiple runtimes. `HostErrorCode` exposes stable snake-case names via `name()` and `from_name(...)` (`unsupported_op`, `bad_args`, `denied`, `not_found`, `io`, `closed`, `internal`) for guest error branching. Declarative capability tables and `.d.ts` emission belong to higher-level capability modules rather than this package.

## Changelog & License

See [`CHANGELOG.md`](CHANGELOG.md) for release notes. Licensed under Apache-2.0 (see [`LICENSE`](LICENSE)).
