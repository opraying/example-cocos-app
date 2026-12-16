# BUILD.md — `opraying/colors`

Ring-0 pure-MoonBit color standard library (`native + wasm + js`). Zero FFI, zero external dependencies.

## Check & Test

```bash
# Format & public interface generation
moon fmt
moon info

# 0-warning multi-target check
moon check --deny-warn --target native
moon check --deny-warn --target js
moon check --deny-warn --target wasm

# Debug + release tests (native + js)
moon test --target native
moon test --target js
moon test --release --target native
moon test --release --target js

# Full CI gate (fmt + 3 targets + debug/release tests + SDK tarball + standalone consumer)
./scripts/ci.sh
```

## Consumer SDK & API Baselines

```bash
./scripts/pack-sdk.sh --check
./scripts/test-sdk-consumer.sh
./scripts/api-snapshot.sh save
./scripts/api-snapshot.sh diff
```
