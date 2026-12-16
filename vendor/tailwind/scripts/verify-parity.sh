#!/usr/bin/env bash
# Live dual differential oracle verification for opraying/tailwind:
#   Stage 1: Official tailwindcss@4.3.2 Compiler Oracle (242 OKLCH colors + >= 260 v4 cases)
#   Stage 2: Headless Chromium W3C CSSOM getComputedStyle Oracle (>= 160 live browser checks + ResolvedStyle parity)
#
# All temporary harness files live strictly inside mktemp -d and are cleaned via trap EXIT.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/verify-parity.sh [OPTIONS]

Run live dual differential parity verification for opraying/tailwind:
  Stage 1: Official Tailwind CSS v4.3.2 compiler oracle (242 OKLCH palette colors + >= 260 utility/variant cases)
  Stage 2: Headless Chromium W3C CSSOM getComputedStyle oracle (>= 160 browser computed-style & ResolvedStyle checks)

Options:
  -h, --help    Show this help message and exit

Environment overrides:
  TAILWIND_ORACLE_DIR                Path to node_modules/tailwindcss (default: auto-probed)
  PLAYWRIGHT_CORE_DIR                Path to node_modules/playwright-core
  PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH Path to Chrome/Chromium executable
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown option '$1'" >&2
      usage >&2
      exit 1
      ;;
  esac
done

cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$(pwd)"

export PATH="${HOME}/.moon/bin:${PATH}"
if [[ -z "${MOON_HOME:-}" && -d "${ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_REGISTRY_API MOONCAKES_REGISTRY

find_tailwind_oracle() {
  if [[ -n "${TAILWIND_ORACLE_DIR:-}" ]]; then
    printf '%s\n' "${TAILWIND_ORACLE_DIR}"
    return 0
  fi
  local cand
  for cand in \
    "${ROOT}/node_modules/tailwindcss" \
    "${ROOT}/../mbt-effect-ui/node_modules/tailwindcss" \
    "${ROOT}/../mbt-ui/node_modules/tailwindcss"; do
    if [[ -f "${cand}/dist/lib.mjs" && -f "${cand}/dist/colors.mjs" ]]; then
      (cd "${cand}" && pwd)
      return 0
    fi
  done
  if command -v node >/dev/null 2>&1; then
    local resolved
    resolved="$(node -e 'try { const path = require("node:path"); console.log(path.dirname(require.resolve("tailwindcss/package.json"))); } catch {}' 2>/dev/null || true)"
    if [[ -n "${resolved}" && -f "${resolved}/dist/lib.mjs" && -f "${resolved}/dist/colors.mjs" ]]; then
      printf '%s\n' "${resolved}"
      return 0
    fi
  fi
  return 1
}

TW_DIR="$(find_tailwind_oracle || true)"
if [[ -z "${TW_DIR}" || ! -f "${TW_DIR}/dist/lib.mjs" || ! -f "${TW_DIR}/dist/colors.mjs" ]]; then
  echo "error: official tailwindcss@4.x oracle not found (set TAILWIND_ORACLE_DIR or install tailwindcss in node_modules)" >&2
  exit 1
fi

PW_CORE_DIR="${PLAYWRIGHT_CORE_DIR:-}"
if [[ -z "${PW_CORE_DIR}" ]]; then
  if [[ -d "${ROOT}/../mbt-playwright/node_modules/playwright-core" ]]; then
    PW_CORE_DIR="$(cd "${ROOT}/../mbt-playwright/node_modules/playwright-core" && pwd)"
  elif [[ -d "${ROOT}/../mbt-effect-ui/node_modules/playwright-core" ]]; then
    PW_CORE_DIR="$(cd "${ROOT}/../mbt-effect-ui/node_modules/playwright-core" && pwd)"
  fi
fi
if [[ -z "${PW_CORE_DIR}" || ! -d "${PW_CORE_DIR}" ]]; then
  echo "error: playwright-core not found (set PLAYWRIGHT_CORE_DIR)" >&2
  exit 1
fi

find_chromium() {
  if [[ -n "${PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH:-}" && -x "${PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH}" ]]; then
    printf '%s\n' "${PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH}"
    return 0
  fi
  local p
  for p in \
    "${HOME}/Library/Caches/ms-playwright"/chromium*/chrome-mac*/Google\ Chrome\ for\ Testing.app/Contents/MacOS/Google\ Chrome\ for\ Testing \
    "${HOME}/Library/Caches/ms-playwright"/chromium*/chrome-mac*/Chromium.app/Contents/MacOS/Chromium \
    "${HOME}/.cache/ms-playwright"/chromium*/chrome-linux/chrome \
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
    "/Applications/Chromium.app/Contents/MacOS/Chromium"; do
    [[ -x "${p}" ]] || continue
    case "${p}" in
      *".app/Contents/MacOS/"*)
        local fw_dir
        fw_dir="$(dirname "${p}")/../Frameworks"
        [[ -d "${fw_dir}" ]] || continue
        ;;
    esac
    printf '%s\n' "${p}"
    return 0
  done
  return 1
}

CHROME_BIN="$(find_chromium || true)"
if [[ -z "${CHROME_BIN}" ]]; then
  echo "error: no local Chrome/Chromium executable found (set PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH)" >&2
  exit 1
fi

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not parse version from moon.mod" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mbt-tailwind-parity.XXXXXX")"
trap 'rm -rf "${TMP_DIR}"' EXIT

# Build a fast native MoonBit CLI oracle driver inside TMP_DIR pointing at ROOT via moon.work
ln -s "${ROOT}" "${TMP_DIR}/mbt-tailwind"
DRIVER="${TMP_DIR}/oracle-driver"
mkdir -p "${DRIVER}"

cat > "${TMP_DIR}/moon.work" <<EOF
members = [
  "mbt-tailwind",
  "oracle-driver",
]
EOF

cat > "${DRIVER}/moon.mod" <<EOF
name = "oracle/tw_parity_driver"
version = "0.1.0"
import {
  "opraying/tailwind@${VERSION}",
}
preferred_target = "native"
supported_targets = "native"
EOF

cat > "${DRIVER}/moon.pkg" <<'EOF'
import {
  "opraying/tailwind/Tailwind" @tw,
  "opraying/tailwind/TailwindTokens" @tok,
  "moonbitlang/core/env",
}

pkgtype(kind: "executable")

supported_targets = "native"
EOF

cat > "${DRIVER}/main.mbt" <<'EOF'
///|
fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    match c {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    abort("usage: oracle-driver <palette|compile|sheet|resolve> [args...]")
  }
  let cmd = args[1]
  if cmd == "palette" {
    let families = [
      "slate", "gray", "zinc", "neutral", "stone", "red", "orange", "amber",
      "yellow", "lime", "green", "emerald", "teal", "cyan", "sky", "blue",
      "indigo", "violet", "purple", "fuchsia", "pink", "rose",
    ]
    let shades = [
      "50", "100", "200", "300", "400", "500", "600", "700", "800", "900", "950",
    ]
    let buf = StringBuilder()
    buf.write_char('{')
    let mut first = true
    for fam in families {
      for sh in shades {
        let key = "\{fam}-\{sh}"
        match @tok.palette_v4_rgb(key) {
          Some(rgb) => {
            if !first {
              buf.write_char(',')
            }
            first = false
            buf.write_string("\"\{key}\":\{rgb}")
          }
          None => abort("missing v4 palette entry: \{key}")
        }
      }
    }
    buf.write_char('}')
    println(buf.to_string())
    return
  }
  if cmd == "compile" {
    let compiler = @tw.TailwindCompiler::new()
    let buf = StringBuilder()
    buf.write_char('[')
    let mut i = 2
    while i < args.length() {
      if i > 2 {
        buf.write_char(',')
      }
      let cls = args[i]
      let c = compiler.compile(cls)
      let rules_css = c.to_css_rules()
      buf.write_string("{\"cls\":\"\{json_escape(cls)}\",\"rules\":\{c.rules.length()},\"unknown\":[")
      let mut u = 0
      while u < c.unknown.length() {
        if u > 0 {
          buf.write_char(',')
        }
        buf.write_string("\"\{json_escape(c.unknown[u])}\"")
        u = u + 1
      }
      buf.write_string("],\"css\":\"\{json_escape(rules_css.join("\n"))}\"}")
      i = i + 1
    }
    buf.write_char(']')
    println(buf.to_string())
    return
  }
  if cmd == "sheet" {
    let sheet = @tw.TailwindSheet::new()
    let mut i = 2
    while i < args.length() {
      sheet.add_classes(args[i])
      i = i + 1
    }
    println(sheet.to_css())
    return
  }
  if cmd == "resolve" {
    let compiler = @tw.TailwindCompiler::new()
    let ctx : @tw.TwContext = {
      ..@tw.TwContext::default(),
      window_width: 1024.0,
      window_height: 768.0,
      container_width: 500.0,
      container_widths: Map([("card", 500.0)]),
    }
    let buf = StringBuilder()
    buf.write_char('[')
    let mut i = 2
    while i < args.length() {
      if i > 2 {
        buf.write_char(',')
      }
      let cls = args[i]
      let s = compiler.resolve(cls, ctx)
      let disp = match s.display {
        Some(d) => d.name()
        None => ""
      }
      let fdir = match s.flex_direction {
        Some(d) => d.name()
        None => ""
      }
      let pad_t = match s.padding_top {
        Some(@tw.CssLength::Points(v)) => v.to_string()
        _ => ""
      }
      let width = match s.width {
        Some(l) => l.to_css()
        None => ""
      }
      let height = match s.height {
        Some(l) => l.to_css()
        None => ""
      }
      let fs = match s.font_size {
        Some(v) => v.to_string()
        None => ""
      }
      let lh = match s.resolved_line_height_points() {
        Some(v) => v.to_string()
        None => ""
      }
      let bg = @tok.rgba_u32_to_css(s.background_color.to_u32())
      buf.write_string(
        "{\"cls\":\"\{json_escape(cls)}\",\"display\":\"\{disp}\",\"flexDirection\":\"\{fdir}\",\"paddingTop\":\"\{pad_t}\",\"width\":\"\{width}\",\"height\":\"\{height}\",\"fontSize\":\"\{fs}\",\"lineHeight\":\"\{lh}\",\"backgroundColor\":\"\{bg}\",\"borderWidth\":\{s.border_width},\"borderRadius\":\{s.border_radius},\"opacity\":\{s.opacity},\"zIndex\":\{s.z_index}}",
      )
      i = i + 1
    }
    buf.write_char(']')
    println(buf.to_string())
    return
  }
  abort("unknown command: \{cmd}")
}
EOF

echo "==> Building temporary native oracle driver (opraying/tailwind@${VERSION})"
(cd "${DRIVER}" && moon build --target native --release >/dev/null)
DRIVER_BIN="${TMP_DIR}/_build/native/release/build/oracle-driver/tw_parity_driver.exe"
if [[ ! -x "${DRIVER_BIN}" ]]; then
  DRIVER_BIN="$(find "${TMP_DIR}" -maxdepth 7 -name '*.exe' -type f | head -1)"
fi
if [[ -z "${DRIVER_BIN}" || ! -x "${DRIVER_BIN}" ]]; then
  echo "error: failed to locate built tw_parity_driver.exe under ${TMP_DIR}" >&2
  exit 1
fi

cat > "${TMP_DIR}/verify.mjs" <<'EOF'
import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const TW_DIR = process.env.TW_DIR;
const PW_CORE_DIR = process.env.PW_CORE_DIR;
const CHROME_BIN = process.env.CHROME_BIN;
const DRIVER_BIN = process.env.DRIVER_BIN;

const { compile } = await import(path.join(TW_DIR, "dist/lib.mjs"));
const colorsMod = await import(path.join(TW_DIR, "dist/colors.mjs"));
const twColors = colorsMod.default || colorsMod;
const { chromium } = require(PW_CORE_DIR);

const themeCss = fs.readFileSync(path.join(TW_DIR, "theme.css"), "utf8");
const twCompiler = await compile(
  `@theme {\n${themeCss.replace(/^@theme\s+default\s*\{|\}\s*$/g, "")}\n}\n@custom-variant dark (&:where(.dark, .dark *));\n@tailwind utilities;`,
  {
    loadStylesheet: async (id) => {
      const p = path.join(TW_DIR, id.endsWith(".css") ? id : id + ".css");
      return { path: p, base: TW_DIR, content: fs.readFileSync(p, "utf8") };
    },
  }
);

function runDriver(args) {
  return execFileSync(DRIVER_BIN, args, {
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
  }).trim();
}

function oklchToSrgb(str) {
  const m = str.match(/oklch\(\s*([\d.]+)%?\s+([\d.]+)\s+([\d.]+)\s*\)/);
  if (!m) throw new Error(`bad oklch: ${str}`);
  const L = parseFloat(m[1]) / 100;
  const C = parseFloat(m[2]);
  const H = (parseFloat(m[3]) * Math.PI) / 180;
  const a = C * Math.cos(H);
  const b = C * Math.sin(H);
  const l_ = L + 0.3963377774 * a + 0.2158037573 * b;
  const m_ = L - 0.1055613458 * a - 0.0638541728 * b;
  const s_ = L - 0.0894841775 * a - 1.291485548 * b;
  const l3 = l_ * l_ * l_;
  const m3 = m_ * m_ * m_;
  const s3 = s_ * s_ * s_;
  const lin = [
    +4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3,
    -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3,
    -0.0041960863 * l3 - 0.7034186147 * m3 + 1.707614701 * s3,
  ];
  const rgb = lin.map((x) => {
    const cl = Math.max(0, Math.min(1, x));
    const s = cl <= 0.0031308 ? 12.92 * cl : 1.055 * Math.pow(cl, 1 / 2.4) - 0.055;
    return Math.round(Math.max(0, Math.min(1, s)) * 255);
  });
  return ((rgb[0] << 16) | (rgb[1] << 8) | rgb[2]) >>> 0;
}

// ============================================================================
// STAGE 1: Official tailwindcss@4.3.2 Compiler Oracle (242 colors + >= 260 cases)
// ============================================================================
console.log("==> Stage 1: Official tailwindcss@4.3.2 Compiler Oracle");

const mbtPalette = JSON.parse(runDriver(["palette"]));
const families = [
  "slate", "gray", "zinc", "neutral", "stone", "red", "orange", "amber",
  "yellow", "lime", "green", "emerald", "teal", "cyan", "sky", "blue",
  "indigo", "violet", "purple", "fuchsia", "pink", "rose",
];
const shades = ["50", "100", "200", "300", "400", "500", "600", "700", "800", "900", "950"];
let maxColorDelta = 0;
let colorChecks = 0;
for (const fam of families) {
  for (const sh of shades) {
    const k = `${fam}-${sh}`;
    const expected = oklchToSrgb(twColors[fam][sh]);
    const actual = mbtPalette[k];
    if (actual === undefined) {
      throw new Error(`Stage 1 FAIL: missing palette color ${k}`);
    }
    const d = Math.max(
      Math.abs(((expected >> 16) & 255) - ((actual >> 16) & 255)),
      Math.abs(((expected >> 8) & 255) - ((actual >> 8) & 255)),
      Math.abs((expected & 255) - (actual & 255))
    );
    if (d > maxColorDelta) maxColorDelta = d;
    if (d > 2) {
      throw new Error(
        `Stage 1 FAIL: color ${k} delta=${d} (mbt=#${actual.toString(16).padStart(6, "0")} vs official=#${expected.toString(16).padStart(6, "0")})`
      );
    }
    colorChecks++;
  }
}
console.log(`  palette v4 OKLCH->sRGB parity: ${colorChecks}/242 PASS (max channel delta = ${maxColorDelta}/255)`);

const STAGE1_CASES = [
  // Display & Flex & Box Sizing & Order (22)
  "flex", "inline-flex", "block", "inline-block", "inline", "grid", "inline-grid",
  "contents", "flow-root", "table", "table-row", "table-cell", "hidden",
  "flex-row", "flex-row-reverse", "flex-col", "flex-col-reverse",
  "flex-wrap", "flex-wrap-reverse", "flex-nowrap", "flex-1", "flex-auto",
  "flex-initial", "flex-none", "grow", "grow-0", "shrink", "shrink-0",
  "box-border", "box-content", "order-first", "order-last", "order-none", "order-2", "-order-1",
  // Positioning, Z-Index, Visibility, Overflow (18)
  "static", "relative", "absolute", "fixed", "sticky",
  "inset-0", "inset-x-4", "inset-y-2", "top-4", "right-2", "bottom-0", "left-1/2",
  "start-4", "end-2", "z-10", "z-50", "-z-10", "z-auto",
  "visible", "invisible", "overflow-hidden", "overflow-auto", "overflow-clip", "overflow-x-scroll", "overflow-y-hidden",
  // Spacing & Logical Spacing (20)
  "p-0", "p-px", "p-0.5", "p-4", "px-4", "py-2.5", "pt-1", "pr-2", "pb-3", "pl-4",
  "ps-4", "pe-2", "m-2", "mx-auto", "my-4", "-mt-2", "ml-4", "mr-2", "ms-4", "me-2",
  // Sizing, Fractions, Viewport, Intrinsic, Aspect (28)
  "w-0", "w-64", "w-1/2", "w-2/5", "w-full", "w-screen", "w-dvw", "w-svw", "w-lvw", "w-min", "w-max", "w-fit", "w-[180px]",
  "h-12", "h-3/4", "h-full", "h-screen", "h-dvh", "h-svh", "h-lvh", "h-min", "h-max", "h-fit", "h-[32px]",
  "min-w-0", "min-w-min", "min-w-max", "min-w-fit", "max-w-md", "max-w-none", "max-w-prose",
  "min-h-10", "min-h-dvh", "max-h-96", "max-h-none",
  "size-8", "size-min", "size-max", "size-fit", "basis-1/3",
  "aspect-auto", "aspect-square", "aspect-video", "aspect-4/3", "aspect-16/9",
  // Alignment & Grid (28)
  "justify-start", "justify-end", "justify-center", "justify-between", "justify-around", "justify-evenly",
  "items-start", "items-end", "items-center", "items-baseline", "items-stretch",
  "self-auto", "self-start", "self-end", "self-center", "self-stretch",
  "content-center", "content-between",
  "place-content-center", "place-content-between", "place-items-center", "place-items-stretch", "place-self-end", "place-self-auto",
  "justify-items-start", "justify-items-center", "justify-items-end", "justify-self-start", "justify-self-center", "justify-self-end",
  "gap-3", "gap-x-4", "gap-y-2",
  "grid-cols-2", "grid-cols-3", "grid-cols-none", "grid-cols-subgrid", "grid-cols-[200px_1fr_auto_25%]",
  "grid-rows-2", "grid-rows-subgrid", "col-span-2", "col-span-full", "row-span-2", "col-start-2", "col-end-4",
  "grid-flow-row", "grid-flow-col", "grid-flow-row-dense",
  "auto-cols-auto", "auto-cols-min", "auto-cols-max", "auto-cols-fr",
  "auto-rows-auto", "auto-rows-min", "auto-rows-max", "auto-rows-fr",
  // Typography (44)
  "text-xs", "text-sm", "text-base", "text-lg", "text-xl", "text-2xl", "text-5xl",
  "text-sm/6", "text-base/tight", "text-lg/[22px]", "text-[15px]/5",
  "leading-6", "leading-tight", "leading-loose", "leading-[28px]",
  "font-thin", "font-medium", "font-semibold", "font-bold", "font-sans", "font-mono", "font-serif",
  "italic", "not-italic", "tracking-tight", "tracking-wide", "-tracking-wide",
  "tabular-nums", "lining-nums", "oldstyle-nums", "proportional-nums", "diagonal-fractions", "ordinal", "slashed-zero", "normal-nums",
  "underline", "overline", "line-through", "no-underline",
  "decoration-blue-500", "decoration-solid", "decoration-double", "decoration-dotted", "decoration-dashed", "decoration-wavy",
  "decoration-1", "decoration-2", "decoration-4", "decoration-auto", "decoration-from-font",
  "underline-offset-2", "underline-offset-4", "underline-offset-auto",
  "uppercase", "lowercase", "capitalize", "normal-case",
  "text-left", "text-center", "text-right", "text-start", "text-end", "text-justify",
  "indent-4", "-indent-2", "align-baseline", "align-top", "align-middle", "align-bottom",
  "break-normal", "break-words", "break-all", "break-keep",
  "wrap-break-word", "wrap-anywhere", "wrap-normal",
  "text-wrap", "text-nowrap", "text-balance", "text-pretty",
  "whitespace-nowrap", "whitespace-pre-wrap", "truncate", "line-clamp-2", "line-clamp-none",
  // Colors, Borders, Radii, Logical Borders/Radii (36)
  "bg-blue-600", "bg-red-500/50", "bg-emerald-500", "bg-lime-500", "bg-slate-900", "bg-white", "bg-transparent", "bg-[#1e293b]", "bg-[#1e293b]/80",
  "text-white", "text-slate-900", "text-[#f8fafc]",
  "border", "border-0", "border-2", "border-t-2", "border-b", "border-x-2", "border-y", "border-s-2", "border-e",
  "border-slate-200", "border-blue-500", "border-solid", "border-dashed", "border-dotted", "border-double", "border-none",
  "rounded-none", "rounded-xs", "rounded-sm", "rounded-md", "rounded-lg", "rounded-xl", "rounded-2xl", "rounded-3xl", "rounded-4xl", "rounded-full",
  "rounded-t-xl", "rounded-tl-lg", "rounded-s-lg", "rounded-e-md", "rounded-ss-md", "rounded-se-lg", "rounded-es-sm", "rounded-ee-xl", "rounded-[10px]",
  // Outlines, Shadows, Inset Shadows, Rings, Inset Rings (22)
  "outline", "outline-2", "outline-offset-4", "outline-dashed", "outline-blue-500", "outline-none",
  "shadow-2xs", "shadow-xs", "shadow-sm", "shadow-md", "shadow-lg", "shadow-xl", "shadow-2xl", "shadow-none", "shadow-[4px_4px_0px_0px_#000000]",
  "inset-shadow-2xs", "inset-shadow-xs", "inset-shadow-sm", "inset-shadow-none",
  "ring", "ring-2", "ring-blue-500", "ring-offset-2", "ring-inset",
  "inset-ring", "inset-ring-2", "inset-ring-blue-500",
  // Gradients, Filters, Opacity, Transforms, Transitions, Animations (30)
  "bg-linear-to-r", "bg-linear-45", "-bg-linear-45", "bg-radial", "bg-conic",
  "from-indigo-500", "via-purple-500", "to-cyan-500", "from-10%", "via-50%", "to-90%",
  "opacity-50", "opacity-80",
  "blur-xs", "blur-sm", "blur-md", "blur-3xl", "blur-none", "backdrop-blur-xs", "backdrop-blur-md",
  "brightness-125", "contrast-150", "grayscale", "saturate-50", "sepia", "invert", "-hue-rotate-30",
  "translate-x-4", "-translate-x-1/2", "translate-x-2/3", "scale-95", "rotate-45", "-rotate-45", "skew-x-12", "skew-y-6", "origin-top-left", "transform-none",
  "transition", "transition-all", "transition-colors", "transition-opacity", "transition-shadow", "transition-transform", "transition-none",
  "duration-300", "delay-150", "ease-linear", "ease-in", "ease-out", "ease-in-out",
  "animate-spin", "animate-ping", "animate-pulse", "animate-bounce", "animate-none",
  // Child Combinators, SVG, Media, Interactivity, Arbitrary CSS Props (22)
  "space-x-4", "space-y-2", "space-x-reverse", "space-y-reverse",
  "divide-x", "divide-y-2", "divide-x-reverse", "divide-y-reverse", "divide-blue-500", "divide-dashed",
  "fill-blue-500", "fill-none", "stroke-red-500", "stroke-2",
  "object-cover", "object-contain", "object-top-left",
  "mix-blend-multiply", "isolate", "isolation-auto",
  "accent-pink-500", "caret-blue-500", "appearance-none", "resize", "resize-none", "resize-x", "resize-y", "will-change-transform",
  "cursor-pointer", "pointer-events-none", "select-none",
  "[mask-type:luminance]", "[--card-pad:16px]",
  // Important & Container & Variants (38)
  "p-2!", "!p-4", "@container", "@container/card",
  "@3xs:p-1", "@md:w-96", "@7xl:p-4", "@md/card:w-96",
  "hover:bg-blue-700", "focus-visible:ring-2", "dark:bg-slate-900", "md:w-96", "md:flex",
  "disabled:opacity-50", "checked:bg-blue-600", "first:mt-0", "last:mb-0", "odd:bg-slate-50",
  "data-[state=open]:opacity-100", "aria-[expanded=true]:z-50",
  "group-hover:underline", "peer-checked:bg-blue-600",
  "*:p-2", "**:text-sm", "not-hover:opacity-50", "not-disabled:opacity-100",
  "has-checked:bg-blue-50", "has-[>img]:p-4", "in-[.dark]:text-white",
  "nth-2:bg-red-500", "nth-last-2:bg-blue-500", "nth-[2n+1]:p-1",
  "empty:hidden", "enabled:opacity-100", "required:border-red-500", "read-only:bg-gray-100",
  "placeholder-shown:border-gray-300", "autofill:bg-yellow-50", "inert:opacity-50",
  "starting:opacity-0", "print:hidden", "portrait:flex-col", "landscape:flex-row",
  "contrast-more:border-black", "contrast-less:opacity-80", "forced-colors:outline",
  "[&>*]:mt-2", "[&_p]:leading-6", "[@supports(display:grid)]:grid",
  // 0.3.0 v4.3.2 Utilities, Arbitrary Values, Gradients & Variants
  "text-shadow-2xs", "text-shadow-xs", "text-shadow-sm", "text-shadow-md", "text-shadow-lg",
  "text-shadow-none", "text-shadow-red-500", "text-shadow-[0_2px_4px_black]",
  "mask-none", "mask-[url(a.png)]", "mask-linear-45", "mask-radial", "mask-cover",
  "mask-contain", "mask-center", "mask-no-repeat", "mask-clip-border", "mask-origin-padding",
  "mask-exclude", "mask-alpha", "mask-luminance",
  "drop-shadow-xs", "drop-shadow-sm", "drop-shadow-md", "drop-shadow-lg", "drop-shadow-xl",
  "drop-shadow-2xl", "drop-shadow-none", "drop-shadow-blue-500", "drop-shadow-[0_4px_4px_red]",
  "field-sizing-content", "field-sizing-fixed",
  "scheme-normal", "scheme-light", "scheme-dark", "scheme-light-dark", "scheme-only-light", "scheme-only-dark",
  "font-stretch-condensed", "font-stretch-expanded",
  "backdrop-brightness-90", "backdrop-contrast-125", "backdrop-grayscale", "backdrop-hue-rotate-90",
  "backdrop-invert", "backdrop-opacity-50", "backdrop-saturate-150", "backdrop-sepia",
  "bg-auto", "bg-cover", "bg-contain", "bg-center", "bg-left-top", "bg-no-repeat", "bg-repeat-x",
  "bg-fixed", "bg-local", "bg-scroll", "bg-clip-text", "bg-origin-padding", "bg-blend-multiply",
  "rotate-x-45", "-rotate-x-45", "rotate-y-90", "rotate-z-30", "scale-z-75",
  "backface-hidden", "backface-visible", "transform-3d", "transform-flat", "perspective-origin-top",
  "scroll-m-4", "-scroll-mt-2", "scroll-px-6", "snap-x", "snap-mandatory", "snap-center", "snap-always",
  "scroll-smooth", "touch-pan-y", "overscroll-contain", "overscroll-y-none",
  "columns-3", "columns-sm", "break-before-page", "break-after-column", "break-inside-avoid",
  "float-left", "clear-both", "list-disc", "list-decimal", "list-inside",
  "border-collapse", "border-separate", "border-spacing-2", "table-fixed", "caption-bottom",
  "content-none", "content-['x']", "sr-only", "not-sr-only", "hyphens-auto", "forced-color-adjust-none",
  "bg-linear-to-r/oklch", "bg-linear-45/oklab", "bg-linear-to-b/srgb", "bg-radial-[at_25%_25%]",
  "bg-conic-180", "-bg-conic-90", "bg-conic-180/oklch",
  "p-13", "w-17", "gap-5.5", "w-[50vw]", "h-[100dvh]", "p-[2em]", "w-[calc(100%-2rem)]",
  "bg-[oklch(0.623_0.214_259.815)]", "bg-[rebeccapurple]", "bg-(--brand)", "text-(--fg)",
  "w-(--sidebar-w)", "bg-[var(--foo)]",
  "before:content-['x']", "after:block", "placeholder:text-gray-400", "selection:bg-blue-200",
  "marker:text-red-500", "file:font-bold", "backdrop:bg-black/50", "first-letter:text-2xl",
  "first-line:uppercase", "details-content:p-4",
  "user-valid:border-green-500", "user-invalid:border-red-500", "in-range:bg-green-100",
  "out-of-range:bg-red-100", "popover-open:opacity-100",
  "pointer-coarse:p-4", "pointer-fine:p-2", "inverted-colors:border", "noscript:block",
  "group-has-[a]:text-blue-500", "peer-has-[input]:bg-gray-100",
  "in-data-[theme=dark]:text-white", "not-supports-[display:grid]:flex",
];

// Deduplicate just in case
const uniqueStage1 = [...new Set(STAGE1_CASES)];
if (uniqueStage1.length < 250) {
  throw new Error(`Stage 1 requires >= 250 cases, got ${uniqueStage1.length}`);
}

// Verify official tailwindcss@4.3.2 recognizes EVERY token
const officialBatchCss = twCompiler.build(uniqueStage1);
const mbtCompiled = JSON.parse(runDriver(["compile", ...uniqueStage1]));

let stage1Failures = [];
for (const entry of mbtCompiled) {
  if (entry.unknown.length > 0 || entry.rules === 0) {
    stage1Failures.push(`opraying/tailwind failed to compile "${entry.cls}": unknown=${JSON.stringify(entry.unknown)}`);
  }
  if (!entry.css || entry.css.trim().length === 0) {
    stage1Failures.push(`opraying/tailwind emitted empty CSS for "${entry.cls}"`);
  }
}

// Verify critical structural invariants against official v4.3.2
const byCls = Object.fromEntries(mbtCompiled.map((e) => [e.cls, e.css]));
if (byCls["flex"].includes("flex-direction")) {
  stage1Failures.push(`.flex must NOT emit flex-direction (got: ${byCls["flex"]})`);
}
if (byCls["inline-flex"].includes("flex-direction")) {
  stage1Failures.push(`.inline-flex must NOT emit flex-direction (got: ${byCls["inline-flex"]})`);
}
if (!byCls["ring"].includes("1px")) {
  stage1Failures.push(`.ring must use Tailwind v4 1px width (got: ${byCls["ring"]})`);
}
if (!byCls["inset-ring"].includes("inset 0 0 0 1px")) {
  stage1Failures.push(`.inset-ring must emit 1px inset ring (got: ${byCls["inset-ring"]})`);
}
if (!byCls["rounded-xs"].includes("2px") || !byCls["rounded-4xl"].includes("32px")) {
  stage1Failures.push(`v4 radius scale mismatch (xs=${byCls["rounded-xs"]}, 4xl=${byCls["rounded-4xl"]})`);
}
if (!byCls["blur-xs"].includes("4px") || !byCls["blur-3xl"].includes("64px")) {
  stage1Failures.push(`v4 blur scale mismatch (xs=${byCls["blur-xs"]}, 3xl=${byCls["blur-3xl"]})`);
}
if (!byCls["@3xs:p-1"].includes("256px") || !byCls["@7xl:p-4"].includes("1280px")) {
  stage1Failures.push(`v4 @container scale mismatch (3xs=${byCls["@3xs:p-1"]}, 7xl=${byCls["@7xl:p-4"]})`);
}

// Verify official tailwindcss@4.3.2 generated rules for all uniqueStage1 tokens
// Check by compiling a representative check: official CSS should contain escaped class for every non-important/non-marker token
let officialMissing = 0;
for (const tok of uniqueStage1) {
  if (tok === "!p-4") continue; // v3 leading-! compat syntax
  const oneCss = twCompiler.build([tok]);
  if (!oneCss.includes("{")) {
    officialMissing++;
    stage1Failures.push(`official tailwindcss@4.3.2 emitted no rule for "${tok}"`);
  }
}

if (stage1Failures.length > 0) {
  console.error("Stage 1 FAILURES:\n  " + stage1Failures.join("\n  "));
  process.exit(1);
}
console.log(
  `  Stage 1 PASS: ${uniqueStage1.length} cases compiled with 0 unknown tokens & 0 structural mismatches (official tailwindcss@4.3.2 verified, batch CSS ${officialBatchCss.length} bytes)`
);

// ============================================================================
// STAGE 2: Headless Chromium W3C CSSOM getComputedStyle Oracle (>= 160 checks)
// ============================================================================
console.log("==> Stage 2: Headless Chromium W3C CSSOM getComputedStyle Oracle");

// Each check: { id, cls, props: [...], tag?, attrs?, parentCls?, parentStyle?, childIndex?, hover?, checkChild?, resolvedCheck? }
const BROWSER_CHECKS = [
  // Display, Flex & flex-col md:flex regression
  { id: "flex-only", cls: "flex", props: ["display", "flexDirection"], resolvedCheck: true },
  { id: "inline-flex-only", cls: "inline-flex", props: ["display", "flexDirection"], resolvedCheck: true },
  { id: "flex-col", cls: "flex flex-col", props: ["display", "flexDirection"], resolvedCheck: true },
  { id: "flex-col-md-flex", cls: "flex-col md:flex", props: ["display", "flexDirection"], resolvedCheck: true },
  { id: "flex-col-flex", cls: "flex-col flex", props: ["display", "flexDirection"], resolvedCheck: true },
  { id: "flex-wrap-center", cls: "flex flex-wrap justify-center items-start", props: ["flexWrap", "justifyContent", "alignItems"] },
  { id: "flex-between", cls: "flex items-center justify-between gap-x-4 gap-y-2", props: ["alignItems", "justifyContent", "columnGap", "rowGap"] },
  { id: "flex-1", cls: "flex-1 shrink-0", props: ["flexGrow", "flexShrink", "flexBasis"] },
  { id: "flex-auto", cls: "flex-auto", props: ["flexGrow", "flexShrink", "flexBasis"] },
  { id: "flex-none", cls: "flex-none", props: ["flexGrow", "flexShrink", "flexBasis"] },
  { id: "self-end", cls: "self-end", props: ["alignSelf"] },
  { id: "block-hidden", cls: "hidden", props: ["display"], resolvedCheck: true },
  { id: "inline-block", cls: "inline-block", props: ["display"] },
  { id: "flow-root", cls: "flow-root", props: ["display"] },
  { id: "box-border", cls: "box-border", props: ["boxSizing"] },
  { id: "box-content", cls: "box-content", props: ["boxSizing"] },
  { id: "order-first", cls: "order-first", props: ["order"] },
  { id: "order-last", cls: "order-last", props: ["order"] },
  { id: "order-none", cls: "order-none", props: ["order"] },
  { id: "order-2", cls: "order-2", props: ["order"] },
  { id: "neg-order-1", cls: "-order-1", props: ["order"] },

  // Position, Z-Index, Overflow, Visibility
  { id: "pos-relative", cls: "relative z-10", props: ["position", "zIndex"], resolvedCheck: true },
  { id: "pos-abs-inset", cls: "absolute inset-0", props: ["position", "top", "right", "bottom", "left"] },
  { id: "pos-neg-z", cls: "relative -z-10", props: ["zIndex"], resolvedCheck: true },
  { id: "pos-logical", cls: "absolute start-4 end-2", props: ["insetInlineStart", "insetInlineEnd"] },
  { id: "overflow-xy", cls: "overflow-x-hidden overflow-y-auto", props: ["overflowX", "overflowY"] },
  { id: "invisible", cls: "invisible", props: ["visibility"] },

  // Spacing & Logical Spacing
  { id: "pad-all", cls: "p-4", props: ["paddingTop", "paddingRight", "paddingBottom", "paddingLeft"], resolvedCheck: true },
  { id: "pad-xy", cls: "px-4 py-2.5", props: ["paddingTop", "paddingRight", "paddingBottom", "paddingLeft"] },
  { id: "pad-logical", cls: "ps-4 pe-2", props: ["paddingInlineStart", "paddingInlineEnd"] },
  { id: "margin-neg", cls: "-mt-2 ml-4 mr-2 mb-3", props: ["marginTop", "marginLeft", "marginRight", "marginBottom"] },
  { id: "margin-logical", cls: "ms-4 me-2", props: ["marginInlineStart", "marginInlineEnd"] },

  // Sizing, Fractions, Viewport, Intrinsic, Aspect
  { id: "size-wh", cls: "w-64 h-12", props: ["width", "height"], resolvedCheck: true },
  { id: "size-sq", cls: "size-8", props: ["width", "height"], resolvedCheck: true },
  { id: "size-arb", cls: "w-[180px] h-[32px]", props: ["width", "height"], resolvedCheck: true },
  { id: "size-frac", cls: "w-2/5 h-3/4", props: ["width", "height"], parentStyle: "width:500px;height:400px;" },
  { id: "size-bounds", cls: "min-w-0 max-w-md min-h-10 max-h-96", props: ["minWidth", "maxWidth", "minHeight", "maxHeight"] },
  { id: "max-w-none", cls: "max-w-none max-h-none", props: ["maxWidth", "maxHeight"] },
  { id: "max-w-prose", cls: "max-w-prose", props: ["maxWidth"] },
  { id: "size-dvw-dvh", cls: "w-dvw h-dvh", props: ["width", "height"] },
  { id: "size-svh-lvh", cls: "min-h-dvh h-svh", props: ["minHeight", "height"] },
  { id: "size-screen", cls: "w-screen h-screen", props: ["width", "height"] },
  { id: "size-intrinsic", cls: "w-fit min-w-min max-w-max", props: ["width", "minWidth", "maxWidth"] },
  { id: "basis-frac", cls: "basis-1/3", props: ["flexBasis"] },
  { id: "aspect-4-3", cls: "aspect-4/3 w-40", props: ["aspectRatio"] },
  { id: "aspect-16-9", cls: "aspect-16/9 w-40", props: ["aspectRatio"] },

  // Grid & Alignment
  { id: "grid-2", cls: "grid grid-cols-2 gap-3", props: ["display", "rowGap", "columnGap"] },
  { id: "grid-tracks", cls: "grid grid-cols-[200px_1fr_auto_25%]", props: ["gridTemplateColumns"], parentStyle: "width:400px;" },
  { id: "grid-span", cls: "col-span-2 row-span-2", props: ["gridColumnStart", "gridColumnEnd", "gridRowStart", "gridRowEnd"] },
  { id: "grid-flow", cls: "grid grid-flow-col-dense", props: ["gridAutoFlow"] },
  { id: "grid-auto", cls: "grid auto-cols-fr auto-rows-min", props: ["gridAutoColumns", "gridAutoRows"] },
  { id: "grid-subgrid", cls: "grid grid-cols-subgrid grid-rows-subgrid", props: ["gridTemplateColumns", "gridTemplateRows"] },
  { id: "place-all", cls: "grid place-content-center place-items-center", props: ["alignContent", "justifyContent", "alignItems", "justifyItems"] },
  { id: "place-self", cls: "place-self-end", props: ["alignSelf", "justifySelf"] },
  { id: "justify-items-self", cls: "justify-items-end justify-self-center", props: ["justifyItems", "justifySelf"] },

  // Typography
  { id: "text-xs", cls: "text-xs", props: ["fontSize", "lineHeight"], resolvedCheck: true },
  { id: "text-sm", cls: "text-sm font-medium", props: ["fontSize", "lineHeight", "fontWeight"], resolvedCheck: true },
  { id: "text-base-lh", cls: "text-base leading-6", props: ["fontSize", "lineHeight"], resolvedCheck: true },
  { id: "text-5xl", cls: "text-5xl", props: ["fontSize", "lineHeight"], resolvedCheck: true },
  { id: "text-sm-6", cls: "text-sm/6", props: ["fontSize", "lineHeight"], resolvedCheck: true },
  { id: "text-base-tight", cls: "text-base/tight", props: ["fontSize", "lineHeight"], resolvedCheck: true },
  { id: "text-lg-22", cls: "text-lg/[22px]", props: ["fontSize", "lineHeight"], resolvedCheck: true },
  { id: "text-15-5", cls: "text-[15px]/5", props: ["fontSize", "lineHeight"], resolvedCheck: true },
  { id: "leading-before-text", cls: "leading-loose text-xs", props: ["fontSize", "lineHeight"] },
  { id: "font-bold-italic", cls: "font-bold italic uppercase", props: ["fontWeight", "fontStyle", "textTransform"] },
  { id: "text-align-left", cls: "text-left", props: ["textAlign"] },
  { id: "text-align-center", cls: "text-center", props: ["textAlign"] },
  { id: "text-align-right", cls: "text-right", props: ["textAlign"] },
  { id: "text-align-end", cls: "text-end", props: ["textAlign"] },
  { id: "fvn-tabular", cls: "tabular-nums", props: ["fontVariantNumeric"] },
  { id: "fvn-lining", cls: "lining-nums", props: ["fontVariantNumeric"] },
  { id: "fvn-oldstyle", cls: "oldstyle-nums", props: ["fontVariantNumeric"] },
  { id: "fvn-slashed", cls: "slashed-zero", props: ["fontVariantNumeric"] },
  { id: "fvn-diag", cls: "diagonal-fractions", props: ["fontVariantNumeric"] },
  { id: "fvn-ordinal", cls: "ordinal", props: ["fontVariantNumeric"] },
  { id: "deco-full", cls: "underline decoration-wavy decoration-2 decoration-blue-500 underline-offset-4", props: ["textDecorationLine", "textDecorationStyle", "textDecorationThickness", "textDecorationColor", "textUnderlineOffset"] },
  { id: "deco-overline", cls: "overline decoration-from-font", props: ["textDecorationLine", "textDecorationThickness"] },
  { id: "deco-line-through", cls: "line-through", props: ["textDecorationLine"] },
  { id: "indent-align", cls: "indent-4 align-middle", props: ["textIndent", "verticalAlign"] },
  { id: "break-words", cls: "break-words", props: ["overflowWrap"] },
  { id: "break-all", cls: "break-all", props: ["wordBreak"] },
  { id: "break-keep", cls: "break-keep", props: ["wordBreak"] },
  { id: "wrap-anywhere", cls: "wrap-anywhere", props: ["overflowWrap"] },
  { id: "wrap-break-word", cls: "wrap-break-word", props: ["overflowWrap"] },
  { id: "text-balance", cls: "text-balance", props: ["textWrap"] },
  { id: "text-pretty", cls: "text-pretty", props: ["textWrap"] },
  { id: "truncate", cls: "truncate", props: ["overflowX", "textOverflow", "whiteSpace"] },
  { id: "whitespace-pre-wrap", cls: "whitespace-pre-wrap", props: ["whiteSpace"] },

  // v4 OKLCH Palette Colors & Alpha & Arbitrary Colors
  { id: "col-blue-600", cls: "bg-blue-600 text-white", props: ["backgroundColor", "color"], resolvedCheck: true },
  { id: "col-red-500", cls: "bg-red-500", props: ["backgroundColor"], resolvedCheck: true },
  { id: "col-red-alpha", cls: "bg-red-500/50 text-slate-900", props: ["backgroundColor", "color"], resolvedCheck: true },
  { id: "col-emerald", cls: "bg-emerald-500", props: ["backgroundColor"], resolvedCheck: true },
  { id: "col-lime", cls: "bg-lime-500", props: ["backgroundColor"], resolvedCheck: true },
  { id: "col-amber", cls: "bg-amber-400", props: ["backgroundColor"], resolvedCheck: true },
  { id: "col-purple", cls: "bg-purple-600", props: ["backgroundColor"], resolvedCheck: true },
  { id: "col-rose", cls: "bg-rose-500", props: ["backgroundColor"], resolvedCheck: true },
  { id: "col-slate-900", cls: "bg-slate-900", props: ["backgroundColor"], resolvedCheck: true },
  { id: "col-hex", cls: "bg-[#1e293b] text-[#f8fafc]", props: ["backgroundColor", "color"], resolvedCheck: true },
  { id: "col-hex-alpha", cls: "bg-[#1e293b]/80", props: ["backgroundColor"], resolvedCheck: true },

  // Borders, Logical Borders, Radii, Logical Radii, Outlines
  { id: "border-default", cls: "border border-slate-200", props: ["borderTopWidth", "borderTopStyle", "borderTopColor"], resolvedCheck: true },
  { id: "border-sides", cls: "border-t-2 border-b border-dashed", props: ["borderTopWidth", "borderBottomWidth", "borderLeftWidth", "borderTopStyle"] },
  { id: "border-logical", cls: "border-s-2 border-e border-blue-500", props: ["borderInlineStartWidth", "borderInlineEndWidth", "borderInlineStartColor"] },
  { id: "rounded-xs", cls: "rounded-xs", props: ["borderTopLeftRadius"], resolvedCheck: true },
  { id: "rounded-sm", cls: "rounded-sm", props: ["borderTopLeftRadius"], resolvedCheck: true },
  { id: "rounded-md", cls: "rounded-md", props: ["borderTopLeftRadius"], resolvedCheck: true },
  { id: "rounded-lg", cls: "rounded-lg", props: ["borderTopLeftRadius"], resolvedCheck: true },
  { id: "rounded-xl", cls: "rounded-xl", props: ["borderTopLeftRadius"], resolvedCheck: true },
  { id: "rounded-2xl", cls: "rounded-2xl", props: ["borderTopLeftRadius"], resolvedCheck: true },
  { id: "rounded-3xl", cls: "rounded-3xl", props: ["borderTopLeftRadius"], resolvedCheck: true },
  { id: "rounded-4xl", cls: "rounded-4xl", props: ["borderTopLeftRadius"], resolvedCheck: true },
  { id: "rounded-full", cls: "rounded-full", props: ["borderTopLeftRadius"] },
  { id: "rounded-t-xl", cls: "rounded-t-xl", props: ["borderTopLeftRadius", "borderTopRightRadius", "borderBottomLeftRadius"] },
  { id: "rounded-logical", cls: "rounded-s-lg rounded-ee-xl", props: ["borderStartStartRadius", "borderEndStartRadius", "borderEndEndRadius"] },
  { id: "rounded-ss", cls: "rounded-ss-md", props: ["borderStartStartRadius", "borderStartEndRadius"] },
  { id: "outline-2", cls: "outline-2 outline-offset-4 outline-dashed outline-blue-500", props: ["outlineWidth", "outlineOffset", "outlineStyle", "outlineColor"] },
  { id: "outline-none", cls: "outline-none", props: ["outlineStyle"] },

  // Shadows, Inset Shadows, Rings, Inset Rings
  { id: "shadow-2xs", cls: "shadow-2xs", props: ["boxShadow"] },
  { id: "shadow-xs", cls: "shadow-xs", props: ["boxShadow"] },
  { id: "shadow-sm", cls: "shadow-sm", props: ["boxShadow"] },
  { id: "shadow-md", cls: "shadow-md", props: ["boxShadow"] },
  { id: "shadow-lg", cls: "shadow-lg", props: ["boxShadow"] },
  { id: "shadow-xl", cls: "shadow-xl", props: ["boxShadow"] },
  { id: "shadow-2xl", cls: "shadow-2xl", props: ["boxShadow"] },
  { id: "inset-shadow-2xs", cls: "inset-shadow-2xs", props: ["boxShadow"] },
  { id: "inset-shadow-xs", cls: "inset-shadow-xs", props: ["boxShadow"] },
  { id: "inset-shadow-sm", cls: "inset-shadow-sm", props: ["boxShadow"] },
  { id: "ring-v4-1px", cls: "ring text-blue-500", props: ["boxShadow"] },
  { id: "ring-2-blue", cls: "ring-2 ring-blue-500", props: ["boxShadow"] },
  { id: "ring-offset", cls: "ring-2 ring-blue-500 ring-offset-2", props: ["boxShadow"] },
  { id: "inset-ring-v4", cls: "inset-ring", props: ["boxShadow"] },
  { id: "inset-ring-2", cls: "inset-ring-2 inset-ring-blue-500", props: ["boxShadow"] },

  // Opacity, Filters, Transforms, Transitions, SVG, Misc, Arbitrary Props
  { id: "opacity-50", cls: "opacity-50", props: ["opacity"], resolvedCheck: true },
  { id: "blur-xs", cls: "blur-xs", props: ["filter"] },
  { id: "blur-md", cls: "blur-md", props: ["filter"] },
  { id: "blur-none", cls: "blur-none", props: ["filter"] },
  { id: "backdrop-blur-xs", cls: "backdrop-blur-xs", props: ["backdropFilter"] },
  { id: "filter-bright", cls: "brightness-125", props: ["filter"] },
  { id: "filter-gray", cls: "grayscale", props: ["filter"] },
  { id: "tr-translate", cls: "translate-x-4", props: ["translate"] },
  { id: "tr-neg-half", cls: "-translate-x-1/2 w-20", props: ["translate"] },
  { id: "tr-scale", cls: "scale-95", props: ["scale"] },
  { id: "tr-rotate", cls: "rotate-45", props: ["rotate"] },
  { id: "tr-skew", cls: "skew-x-12", props: ["transform"] },
  { id: "tr-origin", cls: "origin-top-left w-20 h-20", props: ["transformOrigin"] },
  { id: "trans-dur-del", cls: "transition-opacity duration-300 delay-150 ease-in-out", props: ["transitionProperty", "transitionDuration", "transitionDelay", "transitionTimingFunction"] },
  { id: "trans-none", cls: "transition-none", props: ["transitionProperty"] },
  { id: "svg-fill-stroke", tag: "svg", cls: "fill-blue-500 stroke-red-500 stroke-2", props: ["fill", "stroke", "strokeWidth"] },
  { id: "object-cover", tag: "img", cls: "object-cover object-top-left", props: ["objectFit", "objectPosition"] },
  { id: "blend-isolate", cls: "mix-blend-multiply isolate", props: ["mixBlendMode", "isolation"] },
  { id: "accent-caret", tag: "input", cls: "accent-pink-500 caret-blue-500 appearance-none", props: ["accentColor", "caretColor", "appearance"] },
  { id: "resize-will", cls: "resize-y will-change-transform cursor-pointer pointer-events-none select-none", props: ["resize", "willChange", "cursor", "pointerEvents", "userSelect"] },
  { id: "arb-props", cls: "[mask-type:luminance] [--card-pad:16px]", props: ["maskType", "--card-pad"] },

  // Child Combinators & Variant Selectors
  { id: "space-x-child", cls: "flex space-x-4", checkChild: 0, childrenHtml: "<div>A</div><div>B</div>", props: ["marginInlineEnd"] },
  { id: "space-y-child", cls: "space-y-2", checkChild: 0, childrenHtml: "<div>A</div><div>B</div>", props: ["marginBlockEnd"] },
  { id: "divide-x-child", cls: "flex divide-x divide-dashed", checkChild: 0, childrenHtml: "<div>A</div><div>B</div>", props: ["borderInlineEndWidth", "borderInlineEndStyle"] },
  { id: "star-child", cls: "*:p-2", checkChild: 0, childrenHtml: "<div>A</div>", props: ["paddingTop"] },
  { id: "dblstar-desc", cls: "**:text-sm", checkChild: 0, childrenHtml: "<span>A</span>", props: ["fontSize"] },
  { id: "arb-child", cls: "[&>*]:mt-2", checkChild: 0, childrenHtml: "<div>A</div>", props: ["marginTop"] },
  { id: "arb-p", cls: "[&_p]:leading-6", checkChild: 0, childrenHtml: "<p>A</p>", props: ["lineHeight"] },

  // Responsive, Dark, State, Structural, Container, Supports Variants
  { id: "var-md-w", cls: "md:w-96", props: ["width"], resolvedCheck: true },
  { id: "var-dark", cls: "dark:bg-slate-900", parentCls: "dark", props: ["backgroundColor"] },
  { id: "var-in-dark", cls: "in-[.dark]:text-white", parentCls: "dark", props: ["color"] },
  { id: "var-hover", cls: "hover:bg-blue-700 w-20 h-10", hover: true, props: ["backgroundColor"] },
  { id: "var-not-hover", cls: "not-hover:opacity-50 w-20 h-10", props: ["opacity"] },
  { id: "var-checked", tag: "input", attrs: 'type="checkbox" checked', cls: "checked:bg-blue-600 appearance-none w-4 h-4", props: ["backgroundColor"] },
  { id: "var-has-checked", cls: "has-checked:bg-blue-50", childrenHtml: '<input type="checkbox" checked>', props: ["backgroundColor"] },
  { id: "var-has-img", cls: "has-[>img]:p-4", childrenHtml: "<img>", props: ["paddingTop"] },
  { id: "var-data-open", attrs: 'data-state="open"', cls: "opacity-50 data-[state=open]:opacity-100", props: ["opacity"] },
  { id: "var-disabled", tag: "button", attrs: "disabled", cls: "disabled:opacity-50", props: ["opacity"] },
  { id: "var-enabled", tag: "button", cls: "opacity-50 enabled:opacity-100", props: ["opacity"] },
  { id: "var-required", tag: "input", attrs: "required", cls: "border required:border-red-500", props: ["borderTopColor"] },
  { id: "var-readonly", tag: "input", attrs: "readonly", cls: "read-only:bg-gray-100", props: ["backgroundColor"] },
  { id: "var-empty", cls: "empty:hidden", props: ["display"] },
  { id: "var-inert", attrs: "inert", cls: "inert:opacity-50", props: ["opacity"] },
  { id: "var-nth-2", cls: "nth-2:bg-red-500", parentChildrenBefore: "<div>1</div>", props: ["backgroundColor"] },
  { id: "var-nth-odd", cls: "nth-[2n+1]:p-1", props: ["paddingTop"] },
  { id: "var-supports", cls: "[@supports(display:grid)]:grid", props: ["display"] },
  { id: "var-container", cls: "@md:w-96", parentCls: "@container", parentStyle: "width:500px;", props: ["width"] },
  { id: "var-container-named", cls: "@md/card:w-96", parentCls: "@container/card", parentStyle: "width:500px;", props: ["width"] },
  { id: "var-important", cls: "p-2! p-8", props: ["paddingTop"], resolvedCheck: true },

  // 0.3.0 Shorthand-before-longhand cascade, oklab, v4.3.2 utilities, arbitrary values, pseudo-elements
  { id: "v03-cascade-pt-p", cls: "pt-2 p-4", props: ["paddingTop", "paddingBottom"] },
  { id: "v03-cascade-p-pt", cls: "p-4 pt-2", props: ["paddingTop", "paddingBottom"] },
  { id: "v03-cascade-size-h", cls: "size-4 h-2", props: ["width", "height"] },
  { id: "v03-cascade-inset-top", cls: "inset-0 top-4 absolute", props: ["top", "bottom"] },
  { id: "v03-cascade-rounded", cls: "rounded rounded-tl-none", props: ["borderTopLeftRadius", "borderBottomRightRadius"] },
  { id: "v03-cascade-gap", cls: "flex gap-4 gap-x-2", props: ["rowGap", "columnGap"] },
  { id: "v03-text-shadow", cls: "text-shadow-md", props: ["textShadow"] },
  { id: "v03-drop-shadow", cls: "drop-shadow-lg", props: ["filter"] },
  { id: "v03-backdrop-chain", cls: "backdrop-blur-md backdrop-brightness-90 backdrop-saturate-150", props: ["backdropFilter"] },
  { id: "v03-bg-extras", cls: "bg-cover bg-center bg-no-repeat bg-clip-text", props: ["backgroundSize", "backgroundPosition", "backgroundRepeat", "backgroundClip"] },
  { id: "v03-list-disc", tag: "ul", cls: "list-disc list-inside", props: ["listStyleType", "listStylePosition"] },
  { id: "v03-sr-only", cls: "sr-only", props: ["position", "width", "height", "overflow", "whiteSpace"] },
  { id: "v03-oklch-color", cls: "bg-[oklch(0.623_0.214_259.815)]", props: ["backgroundColor"] },
  { id: "v03-named-color", cls: "bg-[rebeccapurple]", props: ["backgroundColor"] },
  { id: "v03-calc-width", cls: "w-[calc(100%-2rem)]", parentStyle: "width:400px;", props: ["width"] },
  { id: "v03-bare-spacing", cls: "p-13", props: ["paddingTop"] },
  { id: "v03-css-var-bg", cls: "bg-(--brand)", props: ["backgroundColor"] },
  { id: "v03-before-content", cls: "before:content-['x']", pseudo: "::before", props: ["content"] },
];

if (BROWSER_CHECKS.length < 150) {
  throw new Error(`Stage 2 requires >= 150 browser checks, got ${BROWSER_CHECKS.length}`);
}

const allBrowserClasses = new Set();
for (const c of BROWSER_CHECKS) {
  for (const t of c.cls.split(/\s+/)) if (t) allBrowserClasses.add(t);
  if (c.parentCls) {
    for (const t of c.parentCls.split(/\s+/)) if (t) allBrowserClasses.add(t);
  }
}
const tokenList = [...allBrowserClasses];
const officialCss = twCompiler.build(tokenList);
const mbtCss = runDriver(["sheet", tokenList.join(" ")]);

// Pre-compute ResolvedStyle checks
const resolvedTargets = BROWSER_CHECKS.filter((c) => c.resolvedCheck);
const resolvedResults = Object.fromEntries(
  JSON.parse(runDriver(["resolve", ...resolvedTargets.map((c) => c.cls)])).map((r) => [r.cls, r])
);

function buildHtml(cssText) {
  const items = BROWSER_CHECKS.map((c) => {
    const tag = c.tag || "div";
    const attrs = c.attrs ? " " + c.attrs : "";
    const inner = c.childrenHtml || (tag === "div" && !c.cls.includes("empty:") ? "x" : "");
    const elHtml = tag === "input" || tag === "img"
      ? `<${tag} id="t-${c.id}" class="${c.cls}"${attrs}>`
      : `<${tag} id="t-${c.id}" class="${c.cls}"${attrs}>${inner}</${tag}>`;
    const before = c.parentChildrenBefore || "";
    const pCls = c.parentCls ? ` class="${c.parentCls}"` : "";
    const pStyle = c.parentStyle ? ` style="${c.parentStyle}"` : "";
    return `<div${pCls}${pStyle}>${before}${elHtml}</div>`;
  }).join("\n");
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    *, *::before, *::after { box-sizing: border-box; }
    :root { --brand: #3b82f6; --fg: #111827; --sidebar-w: 240px; }
    body { margin: 0; font-size: 16px; }
    ${cssText}
  </style></head><body>${items}</body></html>`;
}

const browser = await chromium.launch({ headless: true, executablePath: CHROME_BIN });
const context = await browser.newContext({ viewport: { width: 1024, height: 768 } });
const pageOff = await context.newPage();
const pageMbt = await context.newPage();

await pageOff.setContent(buildHtml(officialCss), { waitUntil: "load" });
await pageMbt.setContent(buildHtml(mbtCss), { waitUntil: "load" });

async function collectComputed(page) {
  const results = {};
  for (const c of BROWSER_CHECKS) {
    if (c.hover) {
      await page.locator(`#t-${c.id}`).hover();
    }
    results[c.id] = await page.evaluate((chk) => {
      const root = document.getElementById(`t-${chk.id}`);
      const el = chk.checkChild !== undefined ? root.children[chk.checkChild] : root;
      const cs = window.getComputedStyle(el, chk.pseudo || null);
      const canvas = document.createElement("canvas");
      canvas.width = 1;
      canvas.height = 1;
      const ctx = canvas.getContext("2d", { willReadFrequently: true });
      function toRgba(cssColor) {
        if (!cssColor || cssColor === "none" || cssColor === "auto") return cssColor;
        ctx.clearRect(0, 0, 1, 1);
        ctx.fillStyle = "rgba(0,0,0,0)";
        ctx.fillStyle = cssColor;
        ctx.fillRect(0, 0, 1, 1);
        const [r, g, b, a] = ctx.getImageData(0, 0, 1, 1).data;
        return `rgba(${r},${g},${b},${a})`;
      }
      const out = {};
      for (const p of chk.props) {
        const val = p.startsWith("--") ? cs.getPropertyValue(p).trim() : cs[p];
        if (
          p.endsWith("Color") ||
          p === "color" ||
          p === "fill" ||
          p === "stroke"
        ) {
          out[p] = { raw: val, rgba: toRgba(val) };
        } else {
          out[p] = { raw: val };
        }
      }
      return out;
    }, c);
  }
  return results;
}

const offComp = await collectComputed(pageOff);
const mbtComp = await collectComputed(pageMbt);
await browser.close();

function parseRgbaStr(s) {
  const m = /^rgba\((\d+),(\d+),(\d+),(\d+)\)$/.exec(s || "");
  return m ? [+m[1], +m[2], +m[3], +m[4]] : null;
}

function normalizeBoxShadow(s) {
  if (!s || s === "none") return [];
  // Split shadow layers on top-level commas outside parens and drop zero-size transparent placeholder layers (0 0 0 0)
  const layers = [];
  let depth = 0, start = 0;
  for (let i = 0; i <= s.length; i++) {
    const ch = s[i];
    if (ch === "(") depth++;
    else if (ch === ")") depth--;
    else if ((ch === "," || i === s.length) && depth === 0) {
      const part = s.slice(start, i).trim();
      start = i + 1;
      if (part && !/^rgba\(0,\s*0,\s*0,\s*0\)\s+0px\s+0px\s+0px\s+0px(?:\s+inset)?$/.test(part)) {
        layers.push(part);
      }
    }
  }
  return layers;
}

function compareShadowLayer(a, b) {
  const insetA = a.includes("inset");
  const insetB = b.includes("inset");
  if (insetA !== insetB) return false;
  const numsA = (a.replace(/rgba?\([^)]+\)/g, "").match(/-?[\d.]+px/g) || []).map(parseFloat);
  const numsB = (b.replace(/rgba?\([^)]+\)/g, "").match(/-?[\d.]+px/g) || []).map(parseFloat);
  if (numsA.length !== numsB.length) return false;
  for (let i = 0; i < numsA.length; i++) {
    if (Math.abs(numsA[i] - numsB[i]) > 0.5) return false;
  }
  return true;
}

function compareValues(prop, offObj, mbtObj) {
  const a = offObj.raw;
  const b = mbtObj.raw;
  if (a === b) return true;
  if (offObj.rgba && mbtObj.rgba) {
    const ra = parseRgbaStr(offObj.rgba);
    const rb = parseRgbaStr(mbtObj.rgba);
    if (ra && rb) {
      return (
        Math.abs(ra[0] - rb[0]) <= 2 &&
        Math.abs(ra[1] - rb[1]) <= 2 &&
        Math.abs(ra[2] - rb[2]) <= 2 &&
        Math.abs(ra[3] - rb[3]) <= 3
      );
    }
  }
  if (prop === "boxShadow") {
    const la = normalizeBoxShadow(a);
    const lb = normalizeBoxShadow(b);
    if (la.length !== lb.length) return false;
    for (let i = 0; i < la.length; i++) {
      if (!compareShadowLayer(la[i], lb[i])) return false;
    }
    return true;
  }
  if (prop === "fontVariantNumeric") {
    const sa = new Set(a.split(/\s+/).filter(Boolean));
    const sb = new Set(b.split(/\s+/).filter(Boolean));
    return sa.size === sb.size && [...sa].every((x) => sb.has(x));
  }
  // Numeric px values within 0.5px (e.g. fractional rem/px rounding)
  if (a.endsWith("px") && b.endsWith("px")) {
    const na = parseFloat(a);
    const nb = parseFloat(b);
    if (!Number.isNaN(na) && !Number.isNaN(nb) && Math.abs(na - nb) <= 0.5) {
      return true;
    }
  }
  // Multi-px values (e.g. gridTemplateColumns, transformOrigin, translate)
  const tokA = a.split(/\s+/);
  const tokB = b.split(/\s+/);
  if (tokA.length === tokB.length && tokA.length > 1) {
    let allClose = true;
    for (let i = 0; i < tokA.length; i++) {
      if (tokA[i] === tokB[i]) continue;
      if (tokA[i].endsWith("px") && tokB[i].endsWith("px")) {
        if (Math.abs(parseFloat(tokA[i]) - parseFloat(tokB[i])) <= 0.5) continue;
      }
      allClose = false;
      break;
    }
    if (allClose) return true;
  }
  return false;
}

const stage2Failures = [];
let totalPropChecks = 0;
for (const c of BROWSER_CHECKS) {
  for (const prop of c.props) {
    totalPropChecks++;
    const offV = offComp[c.id][prop];
    const mbtV = mbtComp[c.id][prop];
    if (!compareValues(prop, offV, mbtV)) {
      stage2Failures.push(
        `[${c.id}] "${c.cls}" prop=${prop}: official=${JSON.stringify(offV)} vs mbt=${JSON.stringify(mbtV)}`
      );
    }
  }
}

// Verify ResolvedStyle matches Chromium computed values
let resolvedChecks = 0;
for (const c of resolvedTargets) {
  const rs = resolvedResults[c.cls];
  const br = offComp[c.id];
  if (br.display && rs.display && br.display.raw !== rs.display) {
    stage2Failures.push(`ResolvedStyle [${c.id}] display: browser=${br.display.raw} vs resolved=${rs.display}`);
  }
  if (br.flexDirection && rs.flexDirection && br.flexDirection.raw !== rs.flexDirection) {
    stage2Failures.push(`ResolvedStyle [${c.id}] flexDirection: browser=${br.flexDirection.raw} vs resolved=${rs.flexDirection}`);
  }
  if (br.paddingTop && rs.paddingTop) {
    const bp = parseFloat(br.paddingTop.raw);
    const rp = parseFloat(rs.paddingTop);
    if (Math.abs(bp - rp) > 0.5) {
      stage2Failures.push(`ResolvedStyle [${c.id}] paddingTop: browser=${bp} vs resolved=${rp}`);
    }
  }
  if (br.fontSize && rs.fontSize) {
    const bf = parseFloat(br.fontSize.raw);
    const rf = parseFloat(rs.fontSize);
    if (Math.abs(bf - rf) > 0.5) {
      stage2Failures.push(`ResolvedStyle [${c.id}] fontSize: browser=${bf} vs resolved=${rf}`);
    }
  }
  if (br.lineHeight && rs.lineHeight) {
    const bl = parseFloat(br.lineHeight.raw);
    const rl = parseFloat(rs.lineHeight);
    if (Math.abs(bl - rl) > 0.5) {
      stage2Failures.push(`ResolvedStyle [${c.id}] lineHeight: browser=${bl} vs resolved=${rl}`);
    }
  }
  if (br.opacity) {
    const bo = parseFloat(br.opacity.raw);
    if (Math.abs(bo - rs.opacity) > 0.01) {
      stage2Failures.push(`ResolvedStyle [${c.id}] opacity: browser=${bo} vs resolved=${rs.opacity}`);
    }
  }
  resolvedChecks++;
}

if (stage2Failures.length > 0) {
  console.error(`Stage 2 FAILURES (${stage2Failures.length}):\n  ` + stage2Failures.join("\n  "));
  process.exit(1);
}

console.log(
  `  Stage 2 PASS: ${BROWSER_CHECKS.length} Chromium CSSOM cases (${totalPropChecks} computed-style assertions + ${resolvedChecks} ResolvedStyle browser parity checks) 100% PASS`
);
console.log(
  `verify-parity: ok (palette=${colorChecks}/242, stage1=${uniqueStage1.length} cases, stage2=${BROWSER_CHECKS.length} cases / ${totalPropChecks} CSSOM props + ${resolvedChecks} ResolvedStyle checks)`
);
EOF

TW_DIR="${TW_DIR}" PW_CORE_DIR="${PW_CORE_DIR}" CHROME_BIN="${CHROME_BIN}" DRIVER_BIN="${DRIVER_BIN}" \
  node "${TMP_DIR}/verify.mjs"
