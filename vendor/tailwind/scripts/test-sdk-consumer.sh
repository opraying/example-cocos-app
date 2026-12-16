#!/usr/bin/env bash
# Unpack a packed SDK tarball into a temporary workspace and verify a standalone
# consumer app via moon.work on both --target native and --target js.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

export PATH="${HOME}/.moon/bin:${PATH}"
ROOT="$(pwd)"
if [[ -z "${MOON_HOME:-}" && -d "${ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_REGISTRY_API MOONCAKES_REGISTRY

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not parse version from moon.mod" >&2
  exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/mbt-tailwind-sdk-consumer.XXXXXX")"
trap 'rm -rf "${WORK}"' EXIT

mkdir -p _release
TARBALL="${ROOT}/_release/tailwind-${VERSION}.tar.gz"
if [[ "${TAILWIND_SDK_REUSE:-0}" != 1 || ! -f "${TARBALL}" ]]; then
  echo "==> packing SDK (${VERSION})"
  ./scripts/pack-sdk.sh
fi

SDK="tailwind-${VERSION}"
tar -xzf "${TARBALL}" -C "${WORK}"

for excluded in examples bench tests scripts node_modules flake.nix flake.lock .zed .envrc .mooncakes; do
  if [[ -e "${WORK}/${SDK}/${excluded}" ]]; then
    echo "error: packed SDK contains excluded path '${excluded}'" >&2
    exit 1
  fi
done

DEMO="${WORK}/hello-consumer"
mkdir -p "${DEMO}"

cat > "${WORK}/moon.work" <<EOF
members = [
  "${SDK}",
  "hello-consumer",
]
EOF

cat > "${DEMO}/moon.mod" <<EOF
name = "demo/hello_consumer"
version = "0.1.0"
import {
  "opraying/tailwind@${VERSION}",
}
preferred_target = "native"
supported_targets = "native+js"
EOF

cat > "${DEMO}/moon.pkg" <<'EOF'
import {
  "opraying/tailwind/Tailwind",
}

pkgtype(kind: "executable")

supported_targets = "native+js"
EOF

cat > "${DEMO}/main.mbt" <<'EOF'
///|
fn main {
  let merged = @Tailwind.cn_merge("p-2 px-4 p-6")
  let compiler = @Tailwind.TailwindCompiler::new()
  let compiled = compiler.compile(merged)
  let style = compiled.resolve(@Tailwind.TwContext::default())
  let pad = match style.padding_top {
    Some(@Tailwind.CssLength::Points(v)) => v.to_int().to_string()
    _ => "0"
  }
  println("mbt-tailwind sdk consumer: ok (" + @Tailwind.version() + ", " + pad + ")")
}
EOF

EXPECTED="mbt-tailwind sdk consumer: ok (${VERSION}, 24)"

echo "==> native consumer check + run"
NATIVE_OUT="$(cd "${DEMO}" && moon check . --target native --deny-warn >/dev/null && moon run . --target native)"
if [[ "${NATIVE_OUT}" != "${EXPECTED}" ]]; then
  echo "error: native output mismatch: ${NATIVE_OUT}" >&2
  exit 1
fi

echo "==> js consumer check + run"
JS_OUT="$(cd "${DEMO}" && moon check . --target js --deny-warn >/dev/null && moon run . --target js)"
if [[ "${JS_OUT}" != "${EXPECTED}" ]]; then
  echo "error: js output mismatch: ${JS_OUT}" >&2
  exit 1
fi

echo "mbt-tailwind sdk consumer: ok (native + js)"
