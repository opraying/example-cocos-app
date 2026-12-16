#!/usr/bin/env bash
# Live dual differential parity oracle for opraying/taffy (0.3.0):
#   Stage 1: Rust taffy-0.16.0 (--offline) vs opraying/taffy (native + js)
#            >= 120 layout trees; asserts <= 0.05px unrounded & 0px rounded parity.
#   Stage 2: Headless Chromium W3C CSS Layout Reftest (playwright-core) vs opraying/taffy
#            >= 60 HTML/CSS scenes; asserts <= 0.5px getBoundingClientRect() & scrollWidth/scrollHeight parity.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/verify-parity.sh [OPTIONS]

Run live dual differential layout parity verification:
  Stage 1: Upstream Rust taffy-0.16.0 oracle (>= 120 trees) vs opraying/taffy (native + js)
           Asserts <= 0.05px unrounded and 0px rounded parity on every node.
  Stage 2: Headless Chromium W3C CSS reftest (>= 60 scenes) vs opraying/taffy (native + js)
           Asserts <= 0.5px getBoundingClientRect() and scrollWidth/scrollHeight parity.

Options:
  --stage1-only   Run only Stage 1 (Rust taffy-0.16.0 differential oracle)
  --stage2-only   Run only Stage 2 (Headless Chromium W3C CSS reftest)
  -h, --help      Show this help message and exit
EOF
}

RUN_STAGE1=1
RUN_STAGE2=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stage1-only) RUN_STAGE2=0 ;;
    --stage2-only) RUN_STAGE1=0 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option '$1'" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$(pwd)"

export PATH="${HOME}/.moon/bin:${HOME}/.cargo/bin:${PATH}"
if [[ -z "${MOON_HOME:-}" && -d "${ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_REGISTRY_API MOONCAKES_REGISTRY

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not parse version from moon.mod" >&2
  exit 1
fi

TAFFY_SRC="${TAFFY_SRC_DIR:-}"
if [[ -z "${TAFFY_SRC}" ]]; then
  for cand in \
    "${HOME}/.cargo/registry/src"/index.crates.io-*/taffy-0.16.* \
    "${HOME}/.cargo/registry/src"/*/taffy-0.16.*; do
    if [[ -d "${cand}/src" ]]; then
      TAFFY_SRC="${cand}"
      break
    fi
  done
fi
if [[ "${RUN_STAGE1}" == "1" ]]; then
  if [[ -z "${TAFFY_SRC}" || ! -d "${TAFFY_SRC}/src" ]]; then
    echo "error: local Rust taffy-0.16.x source not found (set TAFFY_SRC_DIR)" >&2
    exit 1
  fi
  if ! command -v cargo >/dev/null 2>&1; then
    echo "error: cargo not found on PATH" >&2
    exit 1
  fi
fi

PW_CORE_DIR=""
CHROME_BIN=""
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

if [[ "${RUN_STAGE2}" == "1" ]]; then
  if [[ -d "${ROOT}/../mbt-playwright/node_modules/playwright-core" ]]; then
    PW_CORE_DIR="$(cd "${ROOT}/../mbt-playwright/node_modules/playwright-core" && pwd)"
  elif [[ -d "${ROOT}/../mbt-effect-ui/node_modules/playwright-core" ]]; then
    PW_CORE_DIR="$(cd "${ROOT}/../mbt-effect-ui/node_modules/playwright-core" && pwd)"
  else
    echo "error: playwright-core not found next to mbt-taffy" >&2
    exit 1
  fi
  CHROME_BIN="$(find_chromium || true)"
  if [[ -z "${CHROME_BIN}" ]]; then
    echo "error: Chromium/Chrome binary not found for Stage 2 reftests" >&2
    exit 1
  fi
fi

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/mbt-taffy-parity.XXXXXX")"
trap 'rm -rf "${WORKDIR}"' EXIT

# Generate canonical Stage 1 (>=120 Taffy trees) & Stage 2 (>=60 Chromium W3C scenes)
# harnesses strictly inside WORKDIR.
python3 - "${WORKDIR}" "${ROOT}" "${VERSION}" "${TAFFY_SRC}" "${PW_CORE_DIR}" "${CHROME_BIN}" "${RUN_STAGE1}" "${RUN_STAGE2}" <<'PYEOF'
import json
import os
import subprocess
import sys

workdir, root, version, taffy_src, pw_core_dir, chrome_bin, run_s1, run_s2 = sys.argv[1:9]
run_s1 = run_s1 == "1"
run_s2 = run_s2 == "1"

# ---------------------------------------------------------------------------
# Helpers for building canonical declarative layout tree specs
# ---------------------------------------------------------------------------
def node(
    *,
    display="flex",
    flex_dir="row",
    flex_wrap="nowrap",
    flex_line_count=None,
    w=None,
    h=None,
    min_w="auto",
    min_h="auto",
    max_w="auto",
    max_h="auto",
    flex_grow=0.0,
    flex_shrink=1.0,
    flex_basis="auto",
    padding=(0, 0, 0, 0),
    margin=(0, 0, 0, 0),  # each element: float or "auto"
    border=(0, 0, 0, 0),
    col_gap=0.0,
    row_gap=0.0,
    justify_content=None,
    align_items=None,
    align_content=None,
    align_self=None,
    justify_items=None,
    justify_self=None,
    box_sizing="border-box",
    overflow=("visible", "visible"),
    scrollbar_width=0.0,
    position="relative",
    inset=("auto", "auto", "auto", "auto"),  # top, right, bottom, left
    aspect_ratio=None,
    direction="ltr",
    css_float="none",
    clear="none",
    grid_cols=None,
    grid_rows=None,
    grid_auto_cols=None,
    grid_auto_rows=None,
    grid_auto_flow="row",
    grid_col=("auto", "auto"),
    grid_row=("auto", "auto"),
    grid_areas=None,
    grid_area=None,
    grid_col_names=None,
    grid_row_names=None,
    check_scroll=False,
    border_collapse="separate",
    table_layout="auto",
    colspan=1,
    sticky_scroll_y=None,
    text_align="auto",
    children=None,
):
    return {
        "display": display,
        "flex_dir": flex_dir,
        "flex_wrap": flex_wrap,
        "flex_line_count": flex_line_count,
        "w": w,
        "h": h,
        "min_w": min_w,
        "min_h": min_h,
        "max_w": max_w,
        "max_h": max_h,
        "flex_grow": float(flex_grow),
        "flex_shrink": float(flex_shrink),
        "flex_basis": flex_basis,
        "padding": padding,
        "margin": margin,
        "border": border,
        "col_gap": col_gap,
        "row_gap": row_gap,
        "justify_content": justify_content,
        "align_items": align_items,
        "align_content": align_content,
        "align_self": align_self,
        "justify_items": justify_items,
        "justify_self": justify_self,
        "box_sizing": box_sizing,
        "overflow": overflow,
        "scrollbar_width": float(scrollbar_width),
        "position": position,
        "inset": inset,
        "aspect_ratio": aspect_ratio,
        "direction": direction,
        "css_float": css_float,
        "clear": clear,
        "grid_cols": grid_cols or [],
        "grid_rows": grid_rows or [],
        "grid_auto_cols": grid_auto_cols or [],
        "grid_auto_rows": grid_auto_rows or [],
        "grid_auto_flow": grid_auto_flow,
        "grid_col": grid_col,
        "grid_row": grid_row,
        "grid_areas": grid_areas or [],
        "grid_area": grid_area,
        "grid_col_names": grid_col_names or [],
        "grid_row_names": grid_row_names or [],
        "check_scroll": check_scroll,
        "border_collapse": border_collapse,
        "table_layout": table_layout,
        "colspan": colspan,
        "sticky_scroll_y": sticky_scroll_y,
        "text_align": text_align,
        "children": children or [],
    }

def leaf(w=None, h=None, **kw):
    return node(w=w, h=h, **kw)

# ---------------------------------------------------------------------------
# STAGE 1: >= 120 trees for live Rust taffy-0.16.0 differential oracle
# ---------------------------------------------------------------------------
def build_stage1_cases():
    cases = []
    def add(name, root_node, vw=400.0, vh=300.0, check_scroll=False):
        cases.append({
            "name": name,
            "root": root_node,
            "vw": float(vw),
            "vh": float(vh),
            "check_scroll": check_scroll,
        })

    # === A. FLEXBOX (38 cases) ===
    for jc in ["flex-start", "flex-end", "center", "space-between", "space-around", "space-evenly"]:
        add(f"flex_row_jc_{jc}", node(
            w=300, h=80, justify_content=jc, align_items="flex-start",
            children=[leaf(40, 20), leaf(60, 30), leaf(50, 25)],
        ))
    for ai in ["flex-start", "flex-end", "center", "stretch"]:
        add(f"flex_row_ai_{ai}", node(
            w=300, h=100, align_items=ai,
            children=[leaf(40, 20), leaf(60, None), leaf(50, 40)],
        ))
    for d in ["row", "row-reverse", "column", "column-reverse"]:
        add(f"flex_dir_{d}", node(
            w=240, h=180, flex_dir=d, col_gap=8, row_gap=6, align_items="flex-start",
            children=[leaf(40, 20), leaf(50, 30), leaf(60, 25)],
        ))
    add("flex_grow_proportional", node(
        w=300, h=60, col_gap=10,
        children=[
            leaf(None, 30, flex_grow=1, flex_basis=0),
            leaf(None, 30, flex_grow=2, flex_basis=0),
            leaf(None, 30, flex_grow=1, flex_basis=40),
        ],
    ))
    add("flex_shrink_weighted", node(
        w=200, h=60,
        children=[
            leaf(100, 30, flex_shrink=1),
            leaf(100, 30, flex_shrink=3),
            leaf(100, 30, flex_shrink=0),
        ],
    ))
    add("flex_wrap_multiline", node(
        w=160, h=140, flex_wrap="wrap", col_gap=10, row_gap=8, align_content="flex-start",
        children=[leaf(70, 25), leaf(70, 30), leaf(70, 20), leaf(70, 35)],
    ))
    add("flex_wrap_reverse", node(
        w=160, h=140, flex_wrap="wrap-reverse", col_gap=10, row_gap=8, align_content="flex-start",
        children=[leaf(70, 25), leaf(70, 30), leaf(70, 20), leaf(70, 35)],
    ))
    add("flex_wrap_reverse_center", node(
        w=160, h=140, flex_wrap="wrap-reverse", col_gap=10, row_gap=8, align_content="center",
        children=[leaf(70, 25), leaf(70, 30), leaf(70, 20)],
    ))
    add("flex_wrap_align_content_space_between", node(
        w=160, h=160, flex_wrap="wrap", col_gap=10, align_content="space-between",
        children=[leaf(70, 20), leaf(70, 20), leaf(70, 30), leaf(70, 30)],
    ))
    add("flex_wrap_align_content_stretch", node(
        w=160, h=160, flex_wrap="wrap", col_gap=10, row_gap=10, align_content="stretch",
        children=[leaf(70, None), leaf(70, None), leaf(70, None), leaf(70, None)],
    ))
    # Balanced flex (`FlexWrap::Balance` in Taffy 0.16.0)
    add("flex_balanced_4_items", node(
        w=220, h=120, flex_wrap="balance", col_gap=10, row_gap=8, align_content="flex-start",
        children=[leaf(60, 20), leaf(60, 20), leaf(60, 20), leaf(60, 20)],
    ))
    add("flex_balanced_5_items_unequal", node(
        w=220, h=140, flex_wrap="balance", col_gap=8, row_gap=6, align_content="flex-start",
        children=[leaf(50, 20), leaf(70, 20), leaf(40, 20), leaf(80, 20), leaf(60, 20)],
    ))
    add("flex_balanced_explicit_line_count", node(
        w=300, h=140, flex_wrap="balance", flex_line_count=3, col_gap=8, row_gap=6, align_content="flex-start",
        children=[leaf(40, 20), leaf(40, 20), leaf(40, 20), leaf(40, 20), leaf(40, 20), leaf(40, 20)],
    ))
    # Taffy #696 / #937 / #1151: margin: auto + gap interaction & overflow
    add("flex_margin_auto_main_center_gap", node(
        w=300, h=80, col_gap=12, align_items="flex-start",
        children=[
            leaf(40, 20, margin=(0, "auto", 0, "auto")),
            leaf(50, 20),
        ],
    ))
    add("flex_margin_auto_push_right_gap", node(
        w=300, h=80, col_gap=10, align_items="flex-start",
        children=[
            leaf(40, 20),
            leaf(50, 20, margin=(0, 0, 0, "auto")),
            leaf(30, 20),
        ],
    ))
    add("flex_margin_auto_cross_center", node(
        w=200, h=100, align_items="flex-start",
        children=[
            leaf(40, 20, margin=("auto", 0, "auto", 0)),
            leaf(40, 20, margin=("auto", 0, 0, 0)),
            leaf(40, 20, margin=(0, 0, "auto", 0)),
        ],
    ))
    add("flex_margin_auto_overflow_no_negative", node(
        w=100, h=60, col_gap=10,
        children=[
            leaf(70, 20, flex_shrink=0, margin=(0, "auto", 0, "auto")),
            leaf(70, 20, flex_shrink=0),
        ],
    ))
    add("flex_overflow_gap_preserved_taffy696", node(
        w=100, h=60, col_gap=20, justify_content="space-between",
        children=[leaf(60, 20, flex_shrink=0), leaf(60, 20, flex_shrink=0)],
    ))
    add("flex_overflow_center_taffy937", node(
        w=100, h=60, col_gap=10, justify_content="center",
        children=[leaf(70, 20, flex_shrink=0), leaf(70, 20, flex_shrink=0)],
    ))
    add("flex_overflow_flex_end_taffy1151", node(
        w=100, h=60, col_gap=10, justify_content="flex-end",
        children=[leaf(70, 20, flex_shrink=0), leaf(70, 20, flex_shrink=0)],
    ))
    # Auto min-size clamped by specified/max/overflow suppression
    add("flex_auto_min_size_clamped_by_overflow_hidden", node(
        w=120, h=60,
        children=[
            node(w=None, h=30, flex_shrink=1, overflow=("hidden", "hidden"), children=[leaf(200, 20, flex_shrink=0)]),
            leaf(60, 30, flex_shrink=0),
        ],
    ))
    add("flex_auto_min_size_visible_resists_shrink", node(
        w=120, h=60,
        children=[
            node(w=None, h=30, flex_shrink=1, children=[leaf(90, 20, flex_shrink=0)]),
            leaf(60, 30, flex_shrink=0),
        ],
    ))
    add("flex_auto_min_size_clamped_by_max_width", node(
        w=120, h=60,
        children=[
            node(w=None, h=30, max_w=50, flex_shrink=1, children=[leaf(100, 20, flex_shrink=0)]),
            leaf(60, 30, flex_shrink=0),
        ],
    ))
    add("flex_aspect_ratio_row_basis", node(
        w=300, h=100, align_items="flex-start",
        children=[
            leaf(None, 40, aspect_ratio=2.0),
            leaf(60, None, aspect_ratio=1.5),
        ],
    ))
    add("flex_aspect_ratio_column", node(
        w=200, h=300, flex_dir="column", align_items="flex-start",
        children=[
            leaf(80, None, aspect_ratio=2.0),
            leaf(None, 50, aspect_ratio=1.5),
        ],
    ))
    add("flex_content_box_padding_border", node(
        w=200, h=100, box_sizing="content-box", padding=(10, 15, 10, 15), border=(5, 5, 5, 5),
        children=[
            leaf(80, 40, box_sizing="content-box", padding=(5, 10, 5, 10), border=(2, 2, 2, 2)),
            leaf(None, 40, flex_grow=1),
        ],
    ))
    add("flex_border_box_padding_border", node(
        w=200, h=100, box_sizing="border-box", padding=(10, 15, 10, 15), border=(5, 5, 5, 5),
        children=[
            leaf(80, 40, box_sizing="border-box", padding=(5, 10, 5, 10), border=(2, 2, 2, 2)),
            leaf(None, 40, flex_grow=1),
        ],
    ))
    add("flex_scrollbar_gutter_reservation", node(
        w=200, h=100, overflow=("scroll", "scroll"), scrollbar_width=15,
        children=[leaf(None, None, flex_grow=1)],
    ))
    add("flex_rtl_row", node(
        w=240, h=80, direction="rtl", col_gap=10, align_items="flex-start",
        children=[leaf(40, 20), leaf(60, 30), leaf(50, 25)],
    ), vw=240.0)
    add("flex_rtl_row_reverse", node(
        w=240, h=80, direction="rtl", flex_dir="row-reverse", col_gap=10, align_items="flex-start",
        children=[leaf(40, 20), leaf(60, 30), leaf(50, 25)],
    ), vw=240.0)
    add("flex_percent_width_height", node(
        w=200, h=100, align_items="flex-start",
        children=[
            leaf("25%", "50%"),
            leaf("50%", "25%"),
        ],
    ))
    add("flex_min_max_clamp_grow", node(
        w=300, h=60,
        children=[
            leaf(None, 30, flex_grow=1, max_w=60),
            leaf(None, 30, flex_grow=1, min_w=100),
            leaf(None, 30, flex_grow=1),
        ],
    ))
    add("flex_nested_column_in_row", node(
        w=300, h=120, col_gap=10,
        children=[
            node(flex_dir="column", flex_grow=1, row_gap=5, children=[leaf(None, 20), leaf(None, None, flex_grow=1)]),
            node(flex_dir="column", w=80, row_gap=5, children=[leaf(None, 30), leaf(None, 40)]),
        ],
    ))
    add("flex_align_self_mix", node(
        w=240, h=100, align_items="flex-start",
        children=[
            leaf(40, 20, align_self="flex-start"),
            leaf(40, 20, align_self="center"),
            leaf(40, 20, align_self="flex-end"),
            leaf(40, None, align_self="stretch"),
        ],
    ))
    add("flex_relative_inset_offset", node(
        w=200, h=100, align_items="flex-start",
        children=[
            leaf(50, 30, position="relative", inset=(10, "auto", "auto", 15)),
            leaf(50, 30, position="relative", inset=("auto", 5, 8, "auto")),
        ],
    ))
    add("flex_display_none_skipped", node(
        w=200, h=60, col_gap=10,
        children=[leaf(40, 20), leaf(99, 99, display="none"), leaf(50, 20)],
    ))
    add("flex_scroll_content_size", node(
        w=100, h=80, overflow=("scroll", "scroll"), padding=(5, 10, 15, 5),
        children=[leaf(150, 120, flex_shrink=0)],
    ), check_scroll=True)
    add("flex_nested_auto_height_wrap", node(
        w=150, h=None, flex_wrap="wrap", col_gap=10, row_gap=10, padding=(8, 8, 8, 8),
        children=[leaf(60, 25), leaf(60, 30), leaf(60, 20)],
    ))

    # === B. CSS GRID (46 cases) ===
    add("grid_basic_fr_fixed", node(
        display="grid", w=300, h=120,
        grid_cols=["1fr", "2fr", 60], grid_rows=[40, "1fr"],
        children=[leaf(), leaf(), leaf(), leaf(), leaf(), leaf()],
    ))
    add("grid_gaps_and_padding", node(
        display="grid", w=320, h=150, padding=(10, 10, 10, 10), col_gap=12, row_gap=8,
        grid_cols=["1fr", "1fr", "1fr"], grid_rows=[40, 50],
        children=[leaf() for _ in range(6)],
    ))
    add("grid_auto_rows_cycling", node(
        display="grid", w=200, h=None,
        grid_cols=[100, 100], grid_auto_rows=[20, 40],
        children=[leaf() for _ in range(6)],
    ))
    add("grid_auto_cols_cycling_column_flow", node(
        display="grid", w=None, h=100, grid_auto_flow="column",
        grid_rows=[50, 50], grid_auto_cols=[30, 60],
        children=[leaf() for _ in range(6)],
    ))
    add("grid_span_col_2_row_2", node(
        display="grid", w=300, h=150, col_gap=6, row_gap=6,
        grid_cols=["1fr", "1fr", "1fr"], grid_rows=[40, 40, 40],
        children=[
            leaf(grid_col=("auto", "span 2"), grid_row=("auto", "span 2")),
            leaf(), leaf(), leaf(), leaf(), leaf(),
        ],
    ))
    add("grid_row_dense_backfill", node(
        display="grid", w=300, h=None, grid_auto_flow="row-dense",
        grid_cols=[100, 100, 100], grid_auto_rows=[30],
        children=[
            leaf(grid_col=("auto", "span 2")),
            leaf(grid_col=("auto", "span 2")),
            leaf(),
            leaf(),
        ],
    ))
    add("grid_col_dense_backfill", node(
        display="grid", w=None, h=150, grid_auto_flow="column-dense",
        grid_rows=[50, 50, 50], grid_auto_cols=[40],
        children=[
            leaf(grid_row=("auto", "span 2")),
            leaf(grid_row=("auto", "span 2")),
            leaf(),
            leaf(),
        ],
    ))
    add("grid_explicit_lines_positive_and_negative", node(
        display="grid", w=300, h=120,
        grid_cols=[100, 100, 100], grid_rows=[40, 40, 40],
        children=[
            leaf(grid_col=(2, -1), grid_row=(1, 2)),
            leaf(grid_col=(-3, -1), grid_row=(-2, -1)),
        ],
    ))
    add("grid_negative_implicit_tracks", node(
        display="grid", w=None, h=None,
        grid_cols=[60, 60], grid_rows=[30, 30], grid_auto_cols=[40], grid_auto_rows=[25],
        children=[
            leaf(grid_col=(-4, -3), grid_row=(1, 2)),
            leaf(grid_col=(1, 2), grid_row=(1, 2)),
        ],
    ))
    add("grid_minmax_fixed_fr", node(
        display="grid", w=300, h=80,
        grid_cols=[("minmax", 120, "1fr"), ("minmax", 50, "1fr"), ("minmax", 50, "1fr")],
        grid_rows=[80],
        children=[leaf(), leaf(), leaf()],
    ))
    add("grid_minmax_narrow_floor", node(
        display="grid", w=200, h=80,
        grid_cols=[("minmax", 120, "1fr"), ("minmax", 60, "1fr"), ("minmax", 60, "1fr")],
        grid_rows=[80],
        children=[leaf(), leaf(), leaf()],
    ))
    add("grid_minmax_mincontent_maxcontent", node(
        display="grid", w=None, h=None,
        grid_cols=[("minmax", "min-content", "max-content"), ("minmax", 50, "max-content")],
        grid_rows=["auto"],
        children=[leaf(80, 30), leaf(120, 40)],
    ))
    add("grid_intrinsic_auto_span1", node(
        display="grid", w=None, h=None,
        grid_cols=["auto", "auto"], grid_rows=["auto", "auto"],
        children=[leaf(40, 20), leaf(90, 30), leaf(70, 25), leaf(50, 45)],
    ))
    add("grid_intrinsic_min_content_tracks", node(
        display="grid", w=None, h=None,
        grid_cols=["min-content", "max-content"], grid_rows=["min-content", "max-content"],
        children=[leaf(60, 20), leaf(80, 35), leaf(50, 30), leaf(90, 25)],
    ))
    add("grid_intrinsic_span2_distribution", node(
        display="grid", w=None, h=None,
        grid_cols=["auto", "auto"], grid_rows=["auto", "auto"],
        children=[
            leaf(40, 20), leaf(40, 20),
            leaf(140, 30, grid_col=(1, 3)),
        ],
    ))
    add("grid_intrinsic_span3_mixed_fixed_auto", node(
        display="grid", w=None, h=None,
        grid_cols=[40, "auto", "auto"], grid_rows=["auto", "auto"],
        children=[
            leaf(40, 20), leaf(30, 20), leaf(50, 20),
            leaf(200, 30, grid_col=(1, 4)),
        ],
    ))
    add("grid_intrinsic_span2_with_gap", node(
        display="grid", w=None, h=None, col_gap=20,
        grid_cols=["auto", "auto"], grid_rows=["auto", "auto"],
        children=[
            leaf(30, 20), leaf(30, 20),
            leaf(140, 25, grid_col=(1, 3)),
        ],
    ))
    add("grid_intrinsic_span_flex_crossing", node(
        display="grid", w=None, h=None,
        grid_cols=["1fr", "2fr"], grid_rows=["auto"],
        children=[leaf(150, 30, grid_col=(1, 3))],
    ))
    add("grid_fit_content_px", node(
        display="grid", w=300, h=None,
        grid_cols=[("fit-content", 80), ("fit-content", 120)],
        grid_rows=["auto"],
        children=[leaf(150, 30), leaf(60, 30)],
    ))
    add("grid_fit_content_percent", node(
        display="grid", w=300, h=None,
        grid_cols=[("fit-content%", 0.25), ("fit-content%", 0.5)],
        grid_rows=["auto"],
        children=[leaf(120, 30), leaf(90, 30)],
    ))
    add("grid_repeat_count", node(
        display="grid", w=300, h=80, col_gap=10,
        grid_cols=[("repeat", 4, ["1fr"])], grid_rows=[80],
        children=[leaf() for _ in range(4)],
    ))
    add("grid_repeat_auto_fill", node(
        display="grid", w=350, h=80, col_gap=10,
        grid_cols=[("repeat", "auto-fill", [80])], grid_rows=[40],
        children=[leaf(), leaf()],
    ))
    add("grid_repeat_auto_fit_collapse_empty", node(
        display="grid", w=350, h=80, col_gap=10,
        grid_cols=[("repeat", "auto-fit", [("minmax", 80, "1fr")])], grid_rows=[40],
        children=[leaf(), leaf()],
    ))
    add("grid_repeat_auto_fit_full", node(
        display="grid", w=350, h=80, col_gap=10,
        grid_cols=[("repeat", "auto-fit", [("minmax", 80, "1fr")])], grid_rows=[40],
        children=[leaf(), leaf(), leaf(), leaf()],
    ))
    add("grid_repeat_auto_fill_minmax", node(
        display="grid", w=350, h=80, col_gap=10,
        grid_cols=[("repeat", "auto-fill", [("minmax", 80, "1fr")])], grid_rows=[40],
        children=[leaf(), leaf()],
    ))
    add("grid_template_areas_holy_grail", node(
        display="grid", w=300, h=200,
        grid_cols=[60, "1fr", 60], grid_rows=[40, "1fr", 30],
        grid_areas=[
            ("header", 0, 1, 0, 3),
            ("nav", 1, 2, 0, 1),
            ("main", 1, 2, 1, 2),
            ("aside", 1, 2, 2, 3),
            ("footer", 2, 3, 0, 3),
        ],
        children=[
            leaf(grid_area="header"),
            leaf(grid_area="nav"),
            leaf(grid_area="main"),
            leaf(grid_area="aside"),
            leaf(grid_area="footer"),
        ],
    ))
    add("grid_named_lines", node(
        display="grid", w=300, h=100,
        grid_cols=[80, 120, 100], grid_rows=[50, 50],
        grid_col_names=[["left"], ["mid"], ["mid"], ["right"]],
        children=[
            leaf(grid_col=("named:left:1", "named:mid:1"), grid_row=(1, 2)),
            leaf(grid_col=("named:mid:2", "named:right:1"), grid_row=(2, 3)),
        ],
    ))
    for jc in ["flex-start", "flex-end", "center", "space-between", "space-around", "space-evenly"]:
        add(f"grid_jc_{jc}", node(
            display="grid", w=300, h=80, justify_content=jc, align_content="center",
            grid_cols=[60, 60, 60], grid_rows=[40],
            children=[leaf(), leaf(), leaf()],
        ))
    add("grid_justify_align_items_center", node(
        display="grid", w=200, h=120, justify_items="center", align_items="center",
        grid_cols=[100, 100], grid_rows=[60, 60],
        children=[leaf(40, 20), leaf(60, 30), leaf(30, 40), leaf(50, 20)],
    ))
    add("grid_justify_align_self_override", node(
        display="grid", w=200, h=120, justify_items="flex-start", align_items="flex-start",
        grid_cols=[100, 100], grid_rows=[60, 60],
        children=[
            leaf(40, 20, justify_self="flex-end", align_self="flex-end"),
            leaf(40, 20, justify_self="center", align_self="center"),
            leaf(None, None, justify_self="stretch", align_self="stretch"),
            leaf(40, 20),
        ],
    ))
    add("grid_item_margin_auto_centering", node(
        display="grid", w=200, h=120,
        grid_cols=[100, 100], grid_rows=[120],
        children=[
            leaf(40, 30, margin=("auto", "auto", "auto", "auto")),
            leaf(40, 30, margin=("auto", 10, 0, "auto")),
        ],
    ))
    add("grid_content_box_and_border", node(
        display="grid", w=200, h=100, box_sizing="content-box",
        padding=(10, 10, 10, 10), border=(5, 5, 5, 5),
        grid_cols=["1fr", "1fr"], grid_rows=["1fr"],
        children=[
            leaf(60, 30, box_sizing="content-box", padding=(5, 5, 5, 5), border=(2, 2, 2, 2)),
            leaf(),
        ],
    ))
    add("grid_aspect_ratio_container", node(
        display="grid", w=200, h=None, aspect_ratio=2.0,
        grid_cols=["1fr", "1fr"], grid_rows=["1fr"],
        children=[leaf(), leaf()],
    ))
    add("grid_aspect_ratio_item", node(
        display="grid", w=200, h=120, align_items="flex-start", justify_items="flex-start",
        grid_cols=[100, 100], grid_rows=[120],
        children=[
            leaf(60, None, aspect_ratio=2.0),
            leaf(None, 40, aspect_ratio=1.5),
        ],
    ))
    add("grid_percent_tracks_indefinite_rerun", node(
        display="grid", w=None, h=None,
        grid_cols=["50%", 100], grid_rows=["50%", 60],
        children=[leaf(60, 20), leaf(100, 40), leaf(40, 60), leaf(80, 60)],
    ))
    add("grid_auto_stretch_align_content", node(
        display="grid", w=200, h=120, align_content="stretch", justify_content="stretch",
        grid_cols=["auto", "auto"], grid_rows=["auto", "auto"],
        children=[leaf(30, 20), leaf(40, 20), leaf(30, 20), leaf(40, 20)],
    ))
    add("grid_fractional_sum_lt_1", node(
        display="grid", w=200, h=60,
        grid_cols=["0.25fr", "0.25fr"], grid_rows=[60],
        children=[leaf(), leaf()],
    ))
    add("grid_rtl_columns", node(
        display="grid", w=300, h=80, direction="rtl", col_gap=10,
        grid_cols=[60, 100, 80], grid_rows=[40],
        children=[leaf(), leaf(), leaf()],
    ), vw=300.0)
    add("grid_scrollbar_gutter", node(
        display="grid", w=200, h=100, overflow=("scroll", "scroll"), scrollbar_width=12,
        grid_cols=["1fr", "1fr"], grid_rows=["1fr"],
        children=[leaf(), leaf()],
    ))
    add("grid_taffy624_nested_flex_in_grid", node(
        display="grid", w=240, h=None,
        grid_cols=["1fr", "1fr"], grid_rows=["auto"],
        children=[
            node(flex_dir="column", children=[leaf(80, 25), leaf(60, 35)]),
            node(flex_dir="row", flex_wrap="wrap", children=[leaf(50, 20), leaf(50, 20), leaf(50, 20)]),
        ],
    ))
    add("grid_scroll_overflow_content_size", node(
        display="grid", w=100, h=80, overflow=("scroll", "scroll"), padding=(5, 10, 10, 5),
        grid_cols=[80, 80], grid_rows=[60, 60],
        children=[leaf(), leaf(), leaf(), leaf()],
    ), check_scroll=True)

    # === C. BLOCK & FLOAT (16 cases) ===
    add("block_stack_basic", node(
        display="block", w=200, h=None, padding=(10, 10, 10, 10),
        children=[
            leaf(None, 30, display="block"),
            leaf(100, 40, display="block"),
        ],
    ))
    add("block_margin_collapse_siblings", node(
        display="block", w=200, h=None,
        children=[
            leaf(None, 20, display="block", margin=(10, 0, 20, 0)),
            leaf(None, 20, display="block", margin=(15, 0, 10, 0)),
        ],
    ))
    add("block_margin_collapse_negative", node(
        display="block", w=200, h=None,
        children=[
            leaf(None, 20, display="block", margin=(0, 0, 25, 0)),
            leaf(None, 20, display="block", margin=(-10, 0, 0, 0)),
        ],
    ))
    add("block_empty_self_collapsing_propagation", node(
        display="block", w=200, h=None,
        children=[
            leaf(None, 20, display="block", margin=(0, 0, 10, 0)),
            node(display="block", w=None, h=None, margin=(30, 0, 15, 0), children=[
                leaf(None, 0, display="block", margin=(20, 0, 25, 0)),
            ]),
            leaf(None, 20, display="block", margin=(5, 0, 0, 0)),
        ],
    ))
    add("block_nested_parent_child_margin_collapse", node(
        display="block", w=200, h=None,
        children=[
            node(display="block", w=None, h=None, margin=(10, 0, 10, 0), children=[
                leaf(None, 30, display="block", margin=(25, 0, 20, 0)),
            ]),
            leaf(None, 20, display="block", margin=(15, 0, 0, 0)),
        ],
    ))
    add("block_bfc_flow_root_blocks_margin_collapse", node(
        display="block", w=200, h=None,
        children=[
            node(display="flow-root", w=None, h=None, margin=(10, 0, 10, 0), children=[
                leaf(None, 30, display="block", margin=(25, 0, 20, 0)),
            ]),
            leaf(None, 20, display="block", margin=(15, 0, 0, 0)),
        ],
    ))
    add("block_bfc_overflow_hidden_encloses_float", node(
        display="block", w=200, h=None,
        children=[
            node(display="block", w=None, h=None, overflow=("hidden", "hidden"), children=[
                leaf(60, 50, display="block", css_float="left"),
                leaf(None, 20, display="block"),
            ]),
            leaf(None, 20, display="block"),
        ],
    ))
    add("block_margin_auto_center", node(
        display="block", w=200, h=100,
        children=[
            leaf(80, 20, display="block", margin=(0, "auto", 0, "auto")),
            leaf(80, 20, display="block", margin=(0, 0, 0, "auto")),
        ],
    ))
    add("block_float_left_and_right", node(
        display="block", w=200, h=None,
        children=[
            leaf(60, 40, display="block", css_float="left"),
            leaf(50, 30, display="block", css_float="right"),
            leaf(None, 20, display="block", clear="both"),
        ],
    ))
    add("block_float_multiple_left_side_by_side", node(
        display="block", w=200, h=None,
        children=[
            leaf(70, 30, display="block", css_float="left"),
            leaf(80, 40, display="block", css_float="left"),
            leaf(70, 25, display="block", css_float="left"),
        ],
    ))
    add("block_float_clear_left_vs_right", node(
        display="block", w=200, h=None,
        children=[
            leaf(60, 50, display="block", css_float="left"),
            leaf(60, 20, display="block", css_float="right"),
            leaf(None, 15, display="block", clear="right"),
            leaf(None, 15, display="block", clear="left"),
        ],
    ))
    add("block_float_margin_wrap", node(
        display="block", w=150, h=None,
        children=[
            leaf(70, 30, display="block", css_float="left", margin=(5, 10, 5, 5)),
            leaf(70, 30, display="block", css_float="left", margin=(5, 5, 5, 5)),
        ],
    ))
    add("block_content_box_border_padding", node(
        display="block", w=200, h=None, box_sizing="content-box",
        padding=(10, 15, 10, 15), border=(5, 5, 5, 5),
        children=[
            leaf(100, 30, display="block", box_sizing="content-box", padding=(4, 6, 4, 6), border=(2, 2, 2, 2)),
        ],
    ))
    add("block_percent_width_and_aspect", node(
        display="block", w=200, h=200, padding=(0, 20, 0, 20),
        children=[
            leaf("50%", None, display="block", aspect_ratio=2.0),
            leaf("25%", "25%", display="block"),
        ],
    ))
    add("block_rtl_child_alignment", node(
        display="block", w=200, h=100, direction="rtl",
        children=[
            leaf(60, 20, display="block", margin=(0, 10, 0, 0)),
        ],
    ), vw=200.0)
    add("block_scroll_overflow", node(
        display="block", w=100, h=60, overflow=("scroll", "scroll"), padding=(5, 5, 5, 5),
        children=[leaf(160, 100, display="block")],
    ), check_scroll=True)

    # === D. OUT-OF-FLOW (OOF) (18 cases) ===
    add("oof_insets_all_four_stretch", node(
        w=200, h=150, position="relative",
        children=[leaf(None, None, position="absolute", inset=(10, 20, 30, 40))],
    ))
    add("oof_insets_top_left_explicit_size", node(
        w=200, h=150, position="relative",
        children=[leaf(60, 40, position="absolute", inset=(15, "auto", "auto", 25))],
    ))
    add("oof_insets_bottom_right_explicit_size", node(
        w=200, h=150, position="relative",
        children=[leaf(60, 40, position="absolute", inset=("auto", 15, 25, "auto"))],
    ))
    add("oof_insets_percent", node(
        w=200, h=100, position="relative",
        children=[leaf("25%", "50%", position="absolute", inset=("10%", "auto", "auto", "20%"))],
    ))
    add("oof_margin_auto_centering_both", node(
        w=200, h=120, position="relative",
        children=[leaf(60, 40, position="absolute", inset=(0, 0, 0, 0), margin=("auto", "auto", "auto", "auto"))],
    ))
    add("oof_margin_auto_centering_with_insets", node(
        w=200, h=120, position="relative",
        children=[leaf(50, 30, position="absolute", inset=(10, 30, 10, 10), margin=("auto", "auto", "auto", "auto"))],
    ))
    add("oof_margin_auto_single_side", node(
        w=200, h=120, position="relative",
        children=[leaf(50, 30, position="absolute", inset=(10, 10, 10, 10), margin=("auto", 0, 0, "auto"))],
    ))
    add("oof_static_pos_flex_center", node(
        w=200, h=120, position="relative", justify_content="center", align_items="center",
        children=[leaf(50, 30, position="absolute")],
    ))
    add("oof_static_pos_flex_end", node(
        w=200, h=120, position="relative", justify_content="flex-end", align_items="flex-end",
        children=[leaf(50, 30, position="absolute")],
    ))
    add("oof_static_pos_flex_col_center", node(
        w=200, h=120, position="relative", flex_dir="column", justify_content="center", align_items="flex-end",
        children=[leaf(50, 30, position="absolute")],
    ))
    add("oof_static_pos_grid_center", node(
        display="grid", w=200, h=120, position="relative", justify_items="center", align_items="center",
        grid_cols=["1fr"], grid_rows=["1fr"],
        children=[leaf(50, 30, position="absolute")],
    ))
    add("oof_static_pos_block_after_inflow", node(
        display="block", w=200, h=120, position="relative", padding=(10, 10, 10, 10),
        children=[
            leaf(None, 30, display="block"),
            leaf(50, 25, position="absolute"),
        ],
    ))
    add("oof_transferred_aspect_ratio_width", node(
        w=200, h=150, position="relative",
        children=[leaf(80, None, position="absolute", inset=(10, "auto", "auto", 10), aspect_ratio=2.0)],
    ))
    add("oof_transferred_aspect_ratio_stretch_w", node(
        w=200, h=150, position="relative",
        children=[leaf(None, None, position="absolute", inset=(10, 40, "auto", 40), aspect_ratio=2.0)],
    ))
    add("oof_content_box_and_cb_border", node(
        w=200, h=120, position="relative", border=(10, 10, 10, 10),
        children=[
            leaf(60, 40, position="absolute", box_sizing="content-box", padding=(5, 5, 5, 5), border=(2, 2, 2, 2), inset=(10, "auto", "auto", 10)),
        ],
    ))
    add("oof_align_self_justify_self_center", node(
        w=200, h=120, position="relative",
        children=[
            leaf(60, 40, position="absolute", inset=(0, 0, 0, 0), justify_self="center", align_self="center"),
        ],
    ))
    add("oof_shrink_to_fit_child", node(
        w=200, h=120, position="relative",
        children=[
            node(position="absolute", inset=(10, "auto", "auto", 15), children=[leaf(45, 25), leaf(35, 30)]),
        ],
    ))
    add("oof_scroll_overflow_contributes", node(
        w=100, h=80, position="relative", overflow=("scroll", "scroll"),
        children=[leaf(60, 50, position="absolute", inset=(60, "auto", "auto", 80))],
    ), check_scroll=True)

    # === E. INTRINSIC SIZING KEYWORDS (12 cases) ===
    add("kw_flex_min_content_width", node(
        w=300, h=100, align_items="flex-start",
        children=[
            node(w="min-content", h=None, flex_wrap="wrap", children=[leaf(40, 20), leaf(60, 20)]),
        ],
    ))
    add("kw_flex_max_content_width", node(
        w=300, h=100, align_items="flex-start",
        children=[
            node(w="max-content", h=None, flex_wrap="wrap", children=[leaf(40, 20), leaf(60, 20)]),
        ],
    ))
    add("kw_flex_fit_content_px", node(
        w=300, h=100, align_items="flex-start",
        children=[
            node(w=("fit-content", 80), h=None, flex_wrap="wrap", children=[leaf(50, 20), leaf(50, 20)]),
        ],
    ))
    add("kw_flex_stretch_width", node(
        w=240, h=100, flex_dir="column", align_items="flex-start",
        children=[
            leaf("stretch", 30, margin=(0, 20, 0, 10)),
        ],
    ))
    add("kw_block_min_content_width", node(
        display="block", w=300, h=100,
        children=[
            node(display="flex", w="min-content", flex_wrap="wrap", children=[leaf(45, 20), leaf(65, 20)]),
        ],
    ))
    add("kw_block_max_content_width", node(
        display="block", w=300, h=100,
        children=[
            node(display="flex", w="max-content", flex_wrap="wrap", children=[leaf(45, 20), leaf(65, 20)]),
        ],
    ))
    add("kw_block_fit_content_px", node(
        display="block", w=300, h=100,
        children=[
            node(display="flex", w=("fit-content", 80), flex_wrap="wrap", children=[leaf(50, 20), leaf(50, 20)]),
        ],
    ))
    add("kw_block_stretch_height", node(
        display="block", w=200, h=120,
        children=[
            leaf(80, "stretch", display="block", margin=(10, 0, 20, 0)),
        ],
    ))
    add("kw_grid_item_min_max_content", node(
        display="grid", w=240, h=100, grid_cols=[120, 120], grid_rows=[100],
        children=[
            node(w="min-content", h=30, flex_wrap="wrap", children=[leaf(40, 20), leaf(50, 20)]),
            node(w="max-content", h=30, flex_wrap="wrap", children=[leaf(40, 20), leaf(50, 20)]),
        ],
    ))
    add("kw_grid_item_stretch", node(
        display="grid", w=200, h=100, justify_items="flex-start", align_items="flex-start",
        grid_cols=[200], grid_rows=[100],
        children=[leaf("stretch", "stretch", margin=(5, 10, 15, 20))],
    ))
    add("kw_oof_min_max_content", node(
        w=240, h=100, position="relative",
        children=[
            node(w="min-content", h=None, position="absolute", inset=(10, "auto", "auto", 10), flex_wrap="wrap",
                 children=[leaf(40, 20), leaf(60, 20)]),
            node(w="max-content", h=None, position="absolute", inset=(50, "auto", "auto", 10), flex_wrap="wrap",
                 children=[leaf(40, 20), leaf(60, 20)]),
        ],
    ))
    add("kw_oof_stretch", node(
        w=200, h=100, position="relative",
        children=[
            leaf("stretch", "stretch", position="absolute", inset=(10, 20, 15, 25)),
        ],
    ))

    # --- 0.3.0 Parity Cases: Position::Static CB, % padding/margin/gap, Safe alignment, BalanceReverse, TextAlign, Grid OOF CB, Hoisted OOF rounding ---
    add("v3_static_cb_passthrough", node(
        w=400, h=300, position="relative",
        children=[
            node(
                w=200, h=150, position="static", margin=(25, 25, 25, 25),
                children=[
                    leaf(50, 40, position="absolute", inset=(10, 20, "auto", "auto")),
                ],
            ),
        ],
    ))
    add("v3_static_vs_relative_cb", node(
        w=400, h=300, position="relative",
        children=[
            node(
                w=160, h=120, position="static",
                children=[leaf(40, 30, position="absolute", inset=("auto", 10, 15, "auto"))],
            ),
            node(
                w=160, h=120, position="relative",
                children=[leaf(40, 30, position="absolute", inset=("auto", 10, 15, "auto"))],
            ),
        ],
    ))
    add("v3_pct_padding_margin_flex", node(
        w=400, h=200, padding=("10%", "10%", "10%", "10%"), col_gap="5%",
        children=[
            leaf(60, 40, margin=(0, 0, 0, "10%")),
            leaf(60, 40, margin=("5%", 0, 0, 0)),
        ],
    ))
    add("v3_pct_gap_grid", node(
        display="grid", w=200, h=100,
        grid_cols=["1fr", "1fr"], grid_rows=["1fr", "1fr"],
        col_gap="10%", row_gap="20%",
        children=[leaf(), leaf(), leaf(), leaf()],
    ))
    add("v3_pct_padding_margin_block", node(
        display="block", w=300, h=200, padding=("5%", "10%", "5%", "10%"),
        children=[
            leaf(100, 40, display="block", margin=("10%", 0, 0, "10%")),
        ],
    ))
    add("v3_safe_align_flex_overflow", node(
        w=200, h=80,
        children=[
            leaf(40, 120, align_self="center"),
            leaf(40, 120, align_self="safe-center"),
            leaf(40, 120, align_self="safe-end"),
        ],
    ))
    add("v3_safe_align_grid_overflow", node(
        display="grid", w=120, h=80,
        grid_cols=[50, 50], grid_rows=[60],
        children=[
            leaf(80, 20, justify_self="end"),
            leaf(80, 20, justify_self="safe-end"),
        ],
    ))
    add("v3_balance_reverse_flex", node(
        w=180, h=100, flex_wrap="balance-reverse", align_content="flex-start",
        children=[leaf(60, 30), leaf(60, 30), leaf(60, 30), leaf(60, 30)],
    ))
    add("v3_text_align_legacy_center", node(
        display="block", w=300, h=120, text_align="legacy-center",
        children=[
            leaf(100, 20, display="block"),
            leaf(140, 25, display="block"),
        ],
    ))
    add("v3_text_align_legacy_right", node(
        display="block", w=300, h=120, text_align="legacy-right",
        children=[
            leaf(100, 20, display="block"),
            leaf(60, 20, display="block", margin=(0, 20, 0, 0)),
        ],
    ))
    add("v3_grid_oof_grid_area_cb", node(
        display="grid", position="relative", w=320, h=110,
        grid_cols=[100, 100, 100], grid_rows=[50, 50],
        col_gap=10, row_gap=10,
        children=[
            leaf(None, None, position="absolute", grid_col=(2, 4), grid_row=(1, 3), inset=(5, 5, 5, 5)),
            leaf(40, 20, position="absolute", grid_col=(1, 2), grid_row=(2, 3), inset=(4, "auto", "auto", 6)),
        ],
    ))
    add("v3_hoisted_oof_rounding", node(
        w=200, h=100, position="relative",
        children=[
            node(
                w=100, h=50, position="static", margin=(0, 0, 0, 0.4),
                children=[
                    leaf(40.4, 20.3, position="absolute", inset=(0.3, "auto", "auto", 10.3)),
                ],
            ),
        ],
    ))

    return cases

# ---------------------------------------------------------------------------
# STAGE 2: >= 60 HTML/CSS W3C scenes for Headless Chromium reftest
# ---------------------------------------------------------------------------
def build_stage2_cases():
    cases = []
    def add(name, root_node, vw=400.0, vh=300.0, check_scroll=False):
        cases.append({
            "name": name,
            "root": root_node,
            "vw": float(vw),
            "vh": float(vh),
            "check_scroll": check_scroll,
        })

    # 1. Flexbox scenes (18)
    for jc in ["flex-start", "flex-end", "center", "space-between", "space-around", "space-evenly"]:
        add(f"w3c_flex_jc_{jc}", node(
            w=300, h=80, justify_content=jc, align_items="flex-start",
            children=[leaf(40, 20), leaf(60, 30), leaf(50, 25)],
        ))
    for d in ["row", "row-reverse", "column", "column-reverse"]:
        add(f"w3c_flex_dir_{d}", node(
            w=240, h=160, flex_dir=d, col_gap=8, row_gap=6, align_items="flex-start",
            children=[leaf(40, 20), leaf(50, 30), leaf(60, 25)],
        ))
    add("w3c_flex_grow_shrink", node(
        w=280, h=60, col_gap=10,
        children=[
            leaf(None, 30, flex_grow=1, flex_basis=0),
            leaf(None, 30, flex_grow=2, flex_basis=0),
            leaf(80, 30, flex_shrink=0),
        ],
    ))
    add("w3c_flex_wrap", node(
        w=160, h=140, flex_wrap="wrap", col_gap=10, row_gap=8, align_content="flex-start",
        children=[leaf(70, 25), leaf(70, 30), leaf(70, 20), leaf(70, 35)],
    ))
    add("w3c_flex_wrap_reverse", node(
        w=160, h=140, flex_wrap="wrap-reverse", col_gap=10, row_gap=8, align_content="flex-start",
        children=[leaf(70, 25), leaf(70, 30), leaf(70, 20), leaf(70, 35)],
    ))
    add("w3c_flex_margin_auto_main_cross", node(
        w=260, h=100, align_items="flex-start",
        children=[
            leaf(40, 20, margin=("auto", 0, "auto", 0)),
            leaf(50, 20, margin=(0, 0, 0, "auto")),
        ],
    ))
    add("w3c_flex_content_box", node(
        w=200, h=100, box_sizing="content-box", padding=(10, 12, 10, 12), border=(4, 4, 4, 4),
        children=[
            leaf(60, 30, box_sizing="content-box", padding=(4, 6, 4, 6), border=(2, 2, 2, 2)),
            leaf(None, 30, flex_grow=1),
        ],
    ))
    add("w3c_flex_aspect_ratio", node(
        w=240, h=100, align_items="flex-start",
        children=[leaf(None, 40, aspect_ratio=2.0), leaf(60, None, aspect_ratio=1.5)],
    ))
    add("w3c_flex_rtl", node(
        w=240, h=80, direction="rtl", col_gap=10, align_items="flex-start",
        children=[leaf(40, 20), leaf(60, 30), leaf(50, 25)],
    ))
    add("w3c_flex_scroll_overflow", node(
        w=120, h=80, overflow=("auto", "auto"), padding=(5, 10, 15, 5),
        children=[leaf(200, 140, flex_shrink=0)],
    ), check_scroll=True)

    # 2. CSS Grid scenes (18)
    add("w3c_grid_fr_fixed_gap", node(
        display="grid", w=320, h=140, col_gap=10, row_gap=8, padding=(10, 10, 10, 10),
        grid_cols=["1fr", "2fr", 60], grid_rows=[40, "1fr"],
        children=[leaf() for _ in range(6)],
    ))
    add("w3c_grid_span_col_row", node(
        display="grid", w=300, h=140, col_gap=6, row_gap=6,
        grid_cols=["1fr", "1fr", "1fr"], grid_rows=[40, 40, 40],
        children=[
            leaf(grid_col=("auto", "span 2"), grid_row=("auto", "span 2")),
            leaf(), leaf(), leaf(), leaf(), leaf(),
        ],
    ))
    add("w3c_grid_row_dense", node(
        display="grid", w=300, h=None, grid_auto_flow="row-dense",
        grid_cols=[100, 100, 100], grid_auto_rows=[30],
        children=[
            leaf(grid_col=("auto", "span 2")),
            leaf(grid_col=("auto", "span 2")),
            leaf(), leaf(),
        ],
    ))
    add("w3c_grid_col_dense", node(
        w=300, h=150, align_items="flex-start",
        children=[
            node(
                display="grid", w=None, h=150, grid_auto_flow="column-dense",
                grid_rows=[50, 50, 50], grid_auto_cols=[40],
                children=[
                    leaf(grid_row=("auto", "span 2")),
                    leaf(grid_row=("auto", "span 2")),
                    leaf(), leaf(),
                ],
            ),
        ],
    ))
    add("w3c_grid_repeat_auto_fit_collapse", node(
        display="grid", w=350, h=80, col_gap=10,
        grid_cols=[("repeat", "auto-fit", [("minmax", 80, "1fr")])], grid_rows=[40],
        children=[leaf(), leaf()],
    ))
    add("w3c_grid_repeat_auto_fill", node(
        display="grid", w=350, h=80, col_gap=10,
        grid_cols=[("repeat", "auto-fill", [("minmax", 80, "1fr")])], grid_rows=[40],
        children=[leaf(), leaf()],
    ))
    add("w3c_grid_minmax_floor", node(
        display="grid", w=200, h=80,
        grid_cols=[("minmax", 120, "1fr"), ("minmax", 60, "1fr"), ("minmax", 60, "1fr")],
        grid_rows=[80],
        children=[leaf(), leaf(), leaf()],
    ))
    add("w3c_grid_fit_content", node(
        display="grid", w=300, h=None,
        grid_cols=[("fit-content", 80), ("fit-content", 120)], grid_rows=["auto"],
        children=[leaf(150, 30), leaf(60, 30)],
    ))
    add("w3c_grid_intrinsic_span2", node(
        w=300, h=120, align_items="flex-start",
        children=[
            node(
                display="grid", w=None, h=None,
                grid_cols=["auto", "auto"], grid_rows=["auto", "auto"],
                children=[leaf(40, 20), leaf(40, 20), leaf(140, 30, grid_col=(1, 3))],
            ),
        ],
    ))
    add("w3c_grid_template_areas", node(
        display="grid", w=300, h=180,
        grid_cols=[60, "1fr", 60], grid_rows=[40, "1fr", 30],
        grid_areas=[
            ("header", 0, 1, 0, 3),
            ("nav", 1, 2, 0, 1),
            ("main", 1, 2, 1, 2),
            ("aside", 1, 2, 2, 3),
            ("footer", 2, 3, 0, 3),
        ],
        children=[
            leaf(grid_area="header"), leaf(grid_area="nav"), leaf(grid_area="main"),
            leaf(grid_area="aside"), leaf(grid_area="footer"),
        ],
    ))
    add("w3c_grid_negative_lines", node(
        display="grid", w=300, h=120,
        grid_cols=[100, 100, 100], grid_rows=[40, 40, 40],
        children=[
            leaf(grid_col=(2, -1), grid_row=(1, 2)),
            leaf(grid_col=(-3, -1), grid_row=(-2, -1)),
        ],
    ))
    add("w3c_grid_justify_align_items", node(
        display="grid", w=200, h=120, justify_items="center", align_items="center",
        grid_cols=[100, 100], grid_rows=[60, 60],
        children=[leaf(40, 20), leaf(60, 30), leaf(30, 40), leaf(50, 20)],
    ))
    add("w3c_grid_justify_content_space_between", node(
        display="grid", w=300, h=80, justify_content="space-between", align_content="center",
        grid_cols=[60, 60, 60], grid_rows=[40],
        children=[leaf(), leaf(), leaf()],
    ))
    add("w3c_grid_margin_auto", node(
        display="grid", w=200, h=120,
        grid_cols=[100, 100], grid_rows=[120],
        children=[
            leaf(40, 30, margin=("auto", "auto", "auto", "auto")),
            leaf(40, 30, margin=("auto", 10, 0, "auto")),
        ],
    ))
    add("w3c_grid_content_box", node(
        display="grid", w=200, h=100, box_sizing="content-box",
        padding=(10, 10, 10, 10), border=(4, 4, 4, 4),
        grid_cols=["1fr", "1fr"], grid_rows=["1fr"],
        children=[leaf(60, 30, box_sizing="content-box", padding=(4, 4, 4, 4), border=(2, 2, 2, 2)), leaf()],
    ))
    add("w3c_grid_auto_rows_cycling", node(
        display="grid", w=200, h=None,
        grid_cols=[100, 100], grid_auto_rows=[20, 40],
        children=[leaf() for _ in range(6)],
    ))
    add("w3c_grid_rtl", node(
        display="grid", w=300, h=80, direction="rtl", col_gap=10,
        grid_cols=[60, 100, 80], grid_rows=[40],
        children=[leaf(), leaf(), leaf()],
    ))
    add("w3c_grid_scroll_overflow", node(
        display="grid", w=120, h=80, overflow=("auto", "auto"), padding=(5, 10, 10, 5),
        grid_cols=[90, 90], grid_rows=[60, 60],
        children=[leaf(), leaf(), leaf(), leaf()],
    ), check_scroll=True)

    # 3. Block & Float scenes (10)
    add("w3c_block_stack", node(
        display="block", w=200, h=None, padding=(10, 10, 10, 10),
        children=[leaf(None, 30, display="block"), leaf(100, 40, display="block")],
    ))
    add("w3c_block_margin_collapse", node(
        display="flow-root", w=200, h=None,
        children=[
            leaf(None, 20, display="block", margin=(10, 0, 20, 0)),
            leaf(None, 20, display="block", margin=(15, 0, 10, 0)),
        ],
    ))
    add("w3c_block_empty_self_collapsing", node(
        display="flow-root", w=200, h=None,
        children=[
            leaf(None, 20, display="block", margin=(0, 0, 10, 0)),
            node(display="block", w=None, h=None, margin=(30, 0, 15, 0), children=[
                leaf(None, 0, display="block", margin=(20, 0, 25, 0)),
            ]),
            leaf(None, 20, display="block", margin=(5, 0, 0, 0)),
        ],
    ))
    add("w3c_block_flow_root_bfc", node(
        display="flow-root", w=200, h=None,
        children=[
            node(display="flow-root", w=None, h=None, margin=(10, 0, 10, 0), children=[
                leaf(None, 30, display="block", margin=(25, 0, 20, 0)),
            ]),
            leaf(None, 20, display="block", margin=(15, 0, 0, 0)),
        ],
    ))
    add("w3c_block_margin_auto", node(
        display="flow-root", w=200, h=100,
        children=[
            leaf(80, 20, display="block", margin=(0, "auto", 0, "auto")),
            leaf(80, 20, display="block", margin=(0, 0, 0, "auto")),
        ],
    ))
    add("w3c_block_float_left_right_clear", node(
        display="flow-root", w=200, h=None,
        children=[
            leaf(60, 40, display="block", css_float="left"),
            leaf(50, 30, display="block", css_float="right"),
            leaf(None, 20, display="block", clear="both"),
        ],
    ))
    add("w3c_block_float_multi_wrap", node(
        display="flow-root", w=200, h=None,
        children=[
            leaf(70, 30, display="block", css_float="left"),
            leaf(80, 40, display="block", css_float="left"),
            leaf(70, 25, display="block", css_float="left"),
        ],
    ))
    add("w3c_block_float_clear_left", node(
        display="flow-root", w=200, h=None,
        children=[
            leaf(60, 50, display="block", css_float="left"),
            leaf(60, 20, display="block", css_float="right"),
            leaf(None, 15, display="block", clear="right"),
            leaf(None, 15, display="block", clear="left"),
        ],
    ))
    add("w3c_block_content_box", node(
        display="block", w=200, h=None, box_sizing="content-box",
        padding=(8, 12, 8, 12), border=(4, 4, 4, 4),
        children=[leaf(100, 30, display="block", box_sizing="content-box", padding=(4, 6, 4, 6), border=(2, 2, 2, 2))],
    ))
    add("w3c_block_scroll_overflow", node(
        display="block", w=120, h=70, overflow=("auto", "auto"), padding=(5, 5, 5, 5),
        children=[leaf(180, 120, display="block")],
    ), check_scroll=True)

    # 4. Out-of-Flow scenes (10)
    add("w3c_oof_stretch_all_insets", node(
        w=200, h=150, position="relative",
        children=[leaf(None, None, position="absolute", inset=(10, 20, 30, 40))],
    ))
    add("w3c_oof_top_left", node(
        w=200, h=150, position="relative",
        children=[leaf(60, 40, position="absolute", inset=(15, "auto", "auto", 25))],
    ))
    add("w3c_oof_bottom_right", node(
        w=200, h=150, position="relative",
        children=[leaf(60, 40, position="absolute", inset=("auto", 15, 25, "auto"))],
    ))
    add("w3c_oof_margin_auto_center", node(
        w=200, h=120, position="relative",
        children=[leaf(60, 40, position="absolute", inset=(0, 0, 0, 0), margin=("auto", "auto", "auto", "auto"))],
    ))
    add("w3c_oof_margin_auto_insets", node(
        w=200, h=120, position="relative",
        children=[leaf(50, 30, position="absolute", inset=(10, 30, 10, 10), margin=("auto", "auto", "auto", "auto"))],
    ))
    add("w3c_oof_static_flex_center", node(
        w=200, h=120, position="relative", justify_content="center", align_items="center",
        children=[leaf(50, 30, position="absolute")],
    ))
    add("w3c_oof_static_flex_end", node(
        w=200, h=120, position="relative", justify_content="flex-end", align_items="flex-end",
        children=[leaf(50, 30, position="absolute")],
    ))
    add("w3c_oof_static_block", node(
        display="block", w=200, h=120, position="relative", padding=(10, 10, 10, 10),
        children=[leaf(None, 30, display="block"), leaf(50, 25, position="absolute")],
    ))
    add("w3c_oof_aspect_ratio", node(
        w=200, h=150, position="relative",
        children=[leaf(80, None, position="absolute", inset=(10, "auto", "auto", 10), aspect_ratio=2.0)],
    ))
    add("w3c_oof_scroll_overflow", node(
        w=120, h=80, position="relative", overflow=("auto", "auto"),
        children=[leaf(60, 50, position="absolute", inset=(60, "auto", "auto", 90))],
    ), check_scroll=True)

    # 5. Table (`border-collapse: separate` & `collapse`, `table-layout: fixed`) (4)
    add("w3c_table_fixed_separate", node(
        display="table", w=240, h=None, table_layout="fixed", border_collapse="separate",
        children=[
            node(display="table-row", children=[
                leaf(80, 30, display="table-cell"),
                leaf(160, 30, display="table-cell"),
            ]),
            node(display="table-row", children=[
                leaf(80, 40, display="table-cell"),
                leaf(160, 40, display="table-cell"),
            ]),
        ],
    ))
    add("w3c_table_fixed_collapse", node(
        display="table", w=240, h=None, table_layout="fixed", border_collapse="collapse",
        children=[
            node(display="table-row", children=[
                leaf(120, 30, display="table-cell"),
                leaf(120, 30, display="table-cell"),
            ]),
            node(display="table-row", children=[
                leaf(120, 40, display="table-cell"),
                leaf(120, 40, display="table-cell"),
            ]),
        ],
    ))
    add("w3c_table_fixed_colspan", node(
        display="table", w=240, h=None, table_layout="fixed", border_collapse="separate",
        children=[
            node(display="table-row", children=[
                leaf(None, 30, display="table-cell", colspan=2),
            ]),
            node(display="table-row", children=[
                leaf(120, 40, display="table-cell"),
                leaf(120, 40, display="table-cell"),
            ]),
        ],
    ))
    add("w3c_table_equal_cols", node(
        display="table", w=300, h=None, table_layout="fixed", border_collapse="separate",
        children=[
            node(display="table-row", children=[
                leaf(None, 25, display="table-cell"),
                leaf(None, 25, display="table-cell"),
                leaf(None, 25, display="table-cell"),
            ]),
        ],
    ))

    # 6. `position: sticky` & Intrinsic Keywords (4)
    add("w3c_sticky_in_scroller", node(
        display="block", w=200, h=100, overflow=("auto", "auto"), sticky_scroll_y=40.0,
        children=[
            leaf(None, 20, display="block"),
            leaf(None, 30, display="block", position="sticky", inset=(10, "auto", "auto", "auto")),
            leaf(None, 200, display="block"),
        ],
    ))
    add("w3c_kw_min_max_content", node(
        w=300, h=100, align_items="flex-start",
        children=[
            node(w="min-content", h=None, flex_wrap="wrap", children=[leaf(40, 20), leaf(60, 20)]),
            node(w="max-content", h=None, flex_wrap="wrap", children=[leaf(40, 20), leaf(60, 20)]),
        ],
    ))
    add("w3c_kw_fit_content", node(
        display="flow-root", w=80, h=100,
        children=[
            node(w="fit-content", h=None, flex_wrap="wrap", children=[leaf(50, 20), leaf(50, 20)]),
        ],
    ))
    add("w3c_nested_flex_in_grid", node(
        display="grid", w=240, h=None, grid_cols=["1fr", "1fr"], grid_rows=["auto"],
        children=[
            node(flex_dir="column", children=[leaf(80, 25), leaf(60, 35)]),
            node(flex_dir="row", flex_wrap="wrap", children=[leaf(50, 20), leaf(50, 20), leaf(50, 20)]),
        ],
    ))

    # --- 0.3.0 W3C Chromium Reftest Scenes ---
    add("w3c_v3_pct_padding_margin_gap", node(
        w=400, h=200, padding=("10%", "10%", "10%", "10%"), col_gap="5%",
        children=[
            leaf(60, 40, margin=(0, 0, 0, "10%")),
            leaf(60, 40),
        ],
    ))
    add("w3c_v3_pct_gap_grid", node(
        display="grid", w=200, h=100,
        grid_cols=["1fr", "1fr"], grid_rows=["1fr", "1fr"],
        col_gap="10%", row_gap="20%",
        children=[leaf(), leaf(), leaf(), leaf()],
    ))
    add("w3c_v3_calc_flex_and_oof", node(
        w=400, h=200, position="relative",
        children=[
            leaf(("calc", 1), 30),
            leaf(("calc", 2), 20, position="absolute", inset=(10, "auto", "auto", ("calc", 3))),
        ],
    ))
    add("w3c_v3_static_vs_relative_cb", node(
        w=400, h=240, position="relative",
        children=[
            node(
                w=160, h=120, position="static",
                children=[leaf(40, 30, position="absolute", inset=(10, 20, "auto", "auto"))],
            ),
            node(
                w=160, h=120, position="relative",
                children=[leaf(40, 30, position="absolute", inset=(10, 20, "auto", "auto"))],
            ),
        ],
    ))
    add("w3c_v3_grid_oof_grid_area", node(
        display="grid", position="relative", w=320, h=110,
        grid_cols=[100, 100, 100], grid_rows=[50, 50],
        col_gap=10, row_gap=10,
        children=[
            leaf(None, None, position="absolute", grid_col=(2, 4), grid_row=(1, 3), inset=(5, 5, 5, 5)),
        ],
    ))
    add("w3c_v3_safe_center_overflow", node(
        w=200, h=80,
        children=[
            leaf(40, 120, align_self="center"),
            leaf(40, 120, align_self="safe-center"),
        ],
    ))
    add("w3c_v3_safe_end_grid_overflow", node(
        display="grid", w=120, h=80,
        grid_cols=[50, 50], grid_rows=[60],
        children=[
            leaf(80, 20, justify_self="end"),
            leaf(80, 20, justify_self="safe-end"),
        ],
    ))
    add("w3c_v3_text_align_webkit_center", node(
        display="block", w=300, h=120, text_align="legacy-center",
        children=[
            leaf(100, 20, display="block"),
            leaf(140, 25, display="block"),
        ],
    ))

    return cases

# ---------------------------------------------------------------------------
# Codegen helpers: Rust taffy-0.16.0
# ---------------------------------------------------------------------------
def rs_dim(v):
    if v is None or v == "auto":
        return "Dimension::AUTO"
    if isinstance(v, (int, float)):
        return f"Dimension::from_length({float(v):.4f})"
    if isinstance(v, str):
        if v.endswith("%"):
            return f"Dimension::from_percent({float(v[:-1])/100.0:.6f})"
        if v == "min-content":
            return "Dimension::min_content()"
        if v == "max-content":
            return "Dimension::max_content()"
        if v == "fit-content":
            return "Dimension::fit_content()"
        if v == "stretch":
            return "Dimension::stretch()"
    if isinstance(v, tuple) and v[0] == "fit-content":
        return f"Dimension::fit_content_px({float(v[1]):.4f})"
    if isinstance(v, tuple) and v[0] == "fit-content%":
        return f"Dimension::fit_content_percent({float(v[1]):.6f})"
    raise ValueError(f"bad rs_dim: {v}")

def rs_lpa(v):
    if v is None or v == "auto":
        return "LengthPercentageAuto::AUTO"
    if isinstance(v, (int, float)):
        return f"LengthPercentageAuto::length({float(v):.4f})"
    if isinstance(v, str) and v.endswith("%"):
        return f"LengthPercentageAuto::percent({float(v[:-1])/100.0:.6f})"
    raise ValueError(f"bad rs_lpa: {v}")

def rs_lp(v):
    if isinstance(v, (int, float)):
        return f"LengthPercentage::length({float(v):.4f})"
    if isinstance(v, str) and v.endswith("%"):
        return f"LengthPercentage::percent({float(v[:-1])/100.0:.6f})"
    raise ValueError(f"bad rs_lp: {v}")

def rs_rect_lp(t4):
    t, r, b, l = t4
    return f"Rect {{ top: {rs_lp(t)}, right: {rs_lp(r)}, bottom: {rs_lp(b)}, left: {rs_lp(l)} }}"

def rs_rect_lpa(t4):
    t, r, b, l = t4
    return f"Rect {{ top: {rs_lpa(t)}, right: {rs_lpa(r)}, bottom: {rs_lpa(b)}, left: {rs_lpa(l)} }}"

def rs_min_track(v):
    if v == "auto": return "MinTrackSizingFunction::AUTO"
    if v == "min-content": return "MinTrackSizingFunction::MIN_CONTENT"
    if v == "max-content": return "MinTrackSizingFunction::MAX_CONTENT"
    if isinstance(v, (int, float)): return f"MinTrackSizingFunction::length({float(v):.4f})"
    if isinstance(v, str) and v.endswith("%"): return f"MinTrackSizingFunction::percent({float(v[:-1])/100.0:.6f})"
    raise ValueError(f"bad rs_min_track: {v}")

def rs_max_track(v):
    if v == "auto": return "MaxTrackSizingFunction::AUTO"
    if v == "min-content": return "MaxTrackSizingFunction::MIN_CONTENT"
    if v == "max-content": return "MaxTrackSizingFunction::MAX_CONTENT"
    if isinstance(v, (int, float)): return f"MaxTrackSizingFunction::length({float(v):.4f})"
    if isinstance(v, str):
        if v.endswith("fr"): return f"MaxTrackSizingFunction::fr({float(v[:-2]):.4f})"
        if v.endswith("%"): return f"MaxTrackSizingFunction::percent({float(v[:-1])/100.0:.6f})"
    if isinstance(v, tuple) and v[0] == "fit-content":
        return f"MaxTrackSizingFunction::fit_content_px({float(v[1]):.4f})"
    if isinstance(v, tuple) and v[0] == "fit-content%":
        return f"MaxTrackSizingFunction::fit_content_percent({float(v[1]):.6f})"
    raise ValueError(f"bad rs_max_track: {v}")

def rs_track_fn(t):
    if isinstance(t, (int, float)):
        return f"length({float(t):.4f})"
    if isinstance(t, str):
        if t == "auto": return "auto()"
        if t == "min-content": return "min_content()"
        if t == "max-content": return "max_content()"
        if t.endswith("fr"): return f"fr({float(t[:-2]):.4f})"
        if t.endswith("%"): return f"percent({float(t[:-1])/100.0:.6f})"
    if isinstance(t, tuple):
        if t[0] == "minmax":
            return f"minmax({rs_min_track(t[1])}, {rs_max_track(t[2])})"
        if t[0] == "fit-content":
            return f"fit_content(LengthPercentage::length({float(t[1]):.4f}))"
        if t[0] == "fit-content%":
            return f"fit_content(LengthPercentage::percent({float(t[1]):.6f}))"
    raise ValueError(f"bad rs_track_fn: {t}")

def rs_grid_component(t):
    if isinstance(t, tuple) and t[0] == "repeat":
        cnt = t[1]
        inner = ", ".join(rs_track_fn(x) for x in t[2])
        if cnt == "auto-fill":
            return f"GridTemplateComponent::Repeat(GridTemplateRepetition {{ count: RepetitionCount::AutoFill, tracks: vec![{inner}], line_names: vec![] }})"
        if cnt == "auto-fit":
            return f"GridTemplateComponent::Repeat(GridTemplateRepetition {{ count: RepetitionCount::AutoFit, tracks: vec![{inner}], line_names: vec![] }})"
        return f"GridTemplateComponent::Repeat(GridTemplateRepetition {{ count: RepetitionCount::Count({int(cnt)}), tracks: vec![{inner}], line_names: vec![] }})"
    return f"GridTemplateComponent::Single({rs_track_fn(t)})"

def rs_grid_placement(p):
    if p == "auto":
        return "GridPlacement::Auto"
    if isinstance(p, int):
        return f"line({p}i16)"
    if isinstance(p, str):
        if p.startswith("span "):
            return f"GridPlacement::Span({int(p.split()[1])}u16)"
        if p.startswith("named:"):
            _, name, occ = p.split(":")
            return f"GridPlacement::NamedLine({json.dumps(name)}.into(), {int(occ)}i16)"
    raise ValueError(f"bad rs_grid_placement: {p}")

def rs_align_items(v):
    m = {
        "normal": "AlignItems::NORMAL",
        "flex-start": "AlignItems::FLEX_START",
        "flex-end": "AlignItems::FLEX_END",
        "start": "AlignItems::START",
        "end": "AlignItems::END",
        "self-start": "AlignItems::SELF_START",
        "self-end": "AlignItems::SELF_END",
        "center": "AlignItems::CENTER",
        "stretch": "AlignItems::STRETCH",
        "baseline": "AlignItems::BASELINE",
        "safe-start": "AlignItems::SAFE_START",
        "safe-end": "AlignItems::SAFE_END",
        "safe-flex-start": "AlignItems::SAFE_FLEX_START",
        "safe-flex-end": "AlignItems::SAFE_FLEX_END",
        "safe-center": "AlignItems::SAFE_CENTER",
    }
    return m[v]

def rs_align_content(v):
    m = {
        "normal": "AlignContent::NORMAL",
        "flex-start": "AlignContent::FLEX_START",
        "flex-end": "AlignContent::FLEX_END",
        "start": "AlignContent::START",
        "end": "AlignContent::END",
        "center": "AlignContent::CENTER",
        "stretch": "AlignContent::STRETCH",
        "space-between": "AlignContent::SPACE_BETWEEN",
        "space-around": "AlignContent::SPACE_AROUND",
        "space-evenly": "AlignContent::SPACE_EVENLY",
        "safe-start": "AlignContent::SAFE_START",
        "safe-end": "AlignContent::SAFE_END",
        "safe-flex-start": "AlignContent::SAFE_FLEX_START",
        "safe-flex-end": "AlignContent::SAFE_FLEX_END",
        "safe-center": "AlignContent::SAFE_CENTER",
    }
    return m[v]

def rs_overflow(v):
    return {"visible": "Overflow::Visible", "hidden": "Overflow::Hidden", "clip": "Overflow::Clip", "scroll": "Overflow::Scroll"}[v]

def emit_rs_tree(nd, lines, counter):
    cid = counter[0]
    counter[0] += 1
    child_vars = []
    for ch in nd["children"]:
        cv = emit_rs_tree(ch, lines, counter)
        child_vars.append(cv)
    disp = {
        "flex": "Display::Flex",
        "grid": "Display::Grid",
        "block": "Display::Block",
        "flow-root": "Display::FlowRoot",
        "none": "Display::None",
    }[nd["display"]]
    fdir = {
        "row": "FlexDirection::Row",
        "row-reverse": "FlexDirection::RowReverse",
        "column": "FlexDirection::Column",
        "column-reverse": "FlexDirection::ColumnReverse",
    }[nd["flex_dir"]]
    fwrap = {
        "nowrap": "FlexWrap::NoWrap",
        "wrap": "FlexWrap::Wrap",
        "wrap-reverse": "FlexWrap::WrapReverse",
        "balance": "FlexWrap::Balance",
        "balance-reverse": "FlexWrap::BalanceReverse",
    }[nd["flex_wrap"]]
    pos = {
        "relative": "Position::Relative",
        "absolute": "Position::Absolute",
        "fixed": "Position::Fixed",
        "static": "Position::Static",
    }[nd["position"]]
    bs = "BoxSizing::ContentBox" if nd["box_sizing"] == "content-box" else "BoxSizing::BorderBox"
    dirc = "Direction::Rtl" if nd["direction"] == "rtl" else "Direction::Ltr"
    fl = {"none": "Float::None", "left": "Float::Left", "right": "Float::Right"}[nd["css_float"]]
    cl = {"none": "Clear::None", "left": "Clear::Left", "right": "Clear::Right", "both": "Clear::Both"}[nd["clear"]]
    gflow = {
        "row": "GridAutoFlow::Row",
        "column": "GridAutoFlow::Column",
        "row-dense": "GridAutoFlow::RowDense",
        "column-dense": "GridAutoFlow::ColumnDense",
    }[nd["grid_auto_flow"]]
    fields = [
        f"display: {disp}",
        f"flex_direction: {fdir}",
        f"flex_wrap: {fwrap}",
        f"box_sizing: {bs}",
        f"direction: {dirc}",
        f"float: {fl}",
        f"clear: {cl}",
        f"position: {pos}",
        f"overflow: Point {{ x: {rs_overflow(nd['overflow'][0])}, y: {rs_overflow(nd['overflow'][1])} }}",
        f"scrollbar_width: {nd['scrollbar_width']:.4f}",
        f"size: Size {{ width: {rs_dim(nd['w'])}, height: {rs_dim(nd['h'])} }}",
        f"min_size: Size {{ width: {rs_lpa(nd['min_w'])}, height: {rs_lpa(nd['min_h'])} }}",
        f"max_size: Size {{ width: {rs_lpa(nd['max_w'])}, height: {rs_lpa(nd['max_h'])} }}",
        f"flex_grow: {nd['flex_grow']:.4f}",
        f"flex_shrink: {nd['flex_shrink']:.4f}",
        f"flex_basis: {rs_dim(nd['flex_basis'])}",
        f"padding: {rs_rect_lp(nd['padding'])}",
        f"margin: {rs_rect_lpa(nd['margin'])}",
        f"border: {rs_rect_lp(nd['border'])}",
        f"inset: {rs_rect_lpa(nd['inset'])}",
        f"gap: Size {{ width: {rs_lp(nd['col_gap'])}, height: {rs_lp(nd['row_gap'])} }}",
        f"grid_auto_flow: {gflow}",
    ]
    if nd["text_align"] != "auto":
        ta_m = {
            "legacy-left": "TextAlign::LegacyLeft",
            "legacy-right": "TextAlign::LegacyRight",
            "legacy-center": "TextAlign::LegacyCenter",
        }
        fields.append(f"text_align: {ta_m[nd['text_align']]}")
    if nd["flex_line_count"] is not None:
        fields.append(f"flex_line_count: {int(nd['flex_line_count'])}u16")
    if nd["aspect_ratio"] is not None:
        fields.append(f"aspect_ratio: Some({float(nd['aspect_ratio']):.6f})")
    if nd["justify_content"] is not None:
        fields.append(f"justify_content: {rs_align_content(nd['justify_content'])}")
    if nd["align_content"] is not None:
        fields.append(f"align_content: {rs_align_content(nd['align_content'])}")
    if nd["align_items"] is not None:
        fields.append(f"align_items: {rs_align_items(nd['align_items'])}")
    if nd["justify_items"] is not None:
        fields.append(f"justify_items: {rs_align_items(nd['justify_items'])}")
    if nd["align_self"] is not None:
        fields.append(f"align_self: Some({rs_align_items(nd['align_self'])})")
    if nd["justify_self"] is not None:
        fields.append(f"justify_self: Some({rs_align_items(nd['justify_self'])})")
    if nd["grid_cols"]:
        fields.append("grid_template_columns: vec![" + ", ".join(rs_grid_component(x) for x in nd["grid_cols"]) + "]")
    if nd["grid_rows"]:
        fields.append("grid_template_rows: vec![" + ", ".join(rs_grid_component(x) for x in nd["grid_rows"]) + "]")
    if nd["grid_auto_cols"]:
        fields.append("grid_auto_columns: vec![" + ", ".join(rs_track_fn(x) for x in nd["grid_auto_cols"]) + "]")
    if nd["grid_auto_rows"]:
        fields.append("grid_auto_rows: vec![" + ", ".join(rs_track_fn(x) for x in nd["grid_auto_rows"]) + "]")
    if nd["grid_areas"]:
        ar_s = []
        max_r = 0
        max_c = 0
        for name, rs, re, cs, ce in nd["grid_areas"]:
            max_r = max(max_r, re)
            max_c = max(max_c, ce)
            # Taffy GridTemplateArea uses 1-based line coordinates!
            ar_s.append(f"GridTemplateArea {{ name: {json.dumps(name)}.into(), row_start: {rs+1}u16, row_end: {re+1}u16, column_start: {cs+1}u16, column_end: {ce+1}u16 }}")
        fields.append(f"grid_template_areas: Some(GridTemplateAreas {{ areas: vec![{', '.join(ar_s)}], row_count: {max_r}u16, column_count: {max_c}u16 }})")
    if nd["grid_col_names"]:
        ln = ", ".join("vec![" + ", ".join(f"{json.dumps(s)}.into()" for s in grp) + "]" for grp in nd["grid_col_names"])
        fields.append(f"grid_template_column_names: vec![{ln}]")
    if nd["grid_row_names"]:
        ln = ", ".join("vec![" + ", ".join(f"{json.dumps(s)}.into()" for s in grp) + "]" for grp in nd["grid_row_names"])
        fields.append(f"grid_template_row_names: vec![{ln}]")
    if nd["grid_area"] is not None:
        an = nd["grid_area"]
        fields.append(f"grid_column: Line {{ start: GridPlacement::NamedLine({json.dumps(an + '-start')}.into(), 1), end: GridPlacement::NamedLine({json.dumps(an + '-end')}.into(), 1) }}")
        fields.append(f"grid_row: Line {{ start: GridPlacement::NamedLine({json.dumps(an + '-start')}.into(), 1), end: GridPlacement::NamedLine({json.dumps(an + '-end')}.into(), 1) }}")
    else:
        gc_s, gc_e = nd["grid_col"]
        gr_s, gr_e = nd["grid_row"]
        if gc_s != "auto" or gc_e != "auto":
            fields.append(f"grid_column: Line {{ start: {rs_grid_placement(gc_s)}, end: {rs_grid_placement(gc_e)} }}")
        if gr_s != "auto" or gr_e != "auto":
            fields.append(f"grid_row: Line {{ start: {rs_grid_placement(gr_s)}, end: {rs_grid_placement(gr_e)} }}")

    var = f"n_{cid}"
    st = "Style::<String> { " + ", ".join(fields) + ", ..Style::DEFAULT }"
    if child_vars:
        lines.append(f"    let {var} = taffy.new_with_children({st}, &[{', '.join(child_vars)}]).unwrap();")
    else:
        lines.append(f"    let {var} = taffy.new_leaf({st}).unwrap();")
    return var

# ---------------------------------------------------------------------------
# Codegen helpers: MoonBit opraying/taffy
# ---------------------------------------------------------------------------
def mbt_dim(v):
    if v is None or v == "auto":
        return "@Taffy.Auto"
    if isinstance(v, (int, float)):
        return f"@Taffy.Length({float(v):.4f})"
    if isinstance(v, str):
        if v.endswith("%"):
            return f"@Taffy.Percent({float(v[:-1])/100.0:.6f})"
        if v == "min-content": return "@Taffy.MinContent"
        if v == "max-content": return "@Taffy.MaxContent"
        if v == "fit-content": return "@Taffy.FitContentKeyword"
        if v == "stretch": return "@Taffy.Stretch"
    if isinstance(v, tuple) and v[0] == "fit-content":
        return f"@Taffy.FitContent({float(v[1]):.4f})"
    if isinstance(v, tuple) and v[0] == "fit-content%":
        return f"@Taffy.FitContentPercent({float(v[1]):.6f})"
    if isinstance(v, tuple) and v[0] == "calc":
        return f"@Taffy.Dimension::calc({int(v[1])})"
    raise ValueError(f"bad mbt_dim: {v}")

def _has_non_px(t4):
    return any((isinstance(x, str) and x != "auto") or isinstance(x, tuple) for x in t4)

def mbt_edges(t4):
    t, r, b, l = t4
    def f(x): return 0.0 if (x == "auto" or isinstance(x, (str, tuple))) else float(x)
    return f"@Taffy.Edges::{{ top: {f(t):.4f}, right: {f(r):.4f}, bottom: {f(b):.4f}, left: {f(l):.4f} }}"

def mbt_edges_dim(t4):
    t, r, b, l = t4
    def d(x): return "@Taffy.Auto" if x == "auto" else mbt_dim(x)
    return f"Some(@Taffy.InsetEdges::{{ top: {d(t)}, right: {d(r)}, bottom: {d(b)}, left: {d(l)} }})"

def mbt_margin_autos(t4):
    t, r, b, l = t4
    def bstr(x): return "true" if x == "auto" else "false"
    return f"@Taffy.MarginAutos::{{ top: {bstr(t)}, right: {bstr(r)}, bottom: {bstr(b)}, left: {bstr(l)} }}"

def mbt_inset(t4):
    t, r, b, l = t4
    return f"@Taffy.InsetEdges::{{ top: {mbt_dim(t)}, right: {mbt_dim(r)}, bottom: {mbt_dim(b)}, left: {mbt_dim(l)} }}"

def mbt_track_dim(v):
    if v == "auto": return "@Taffy.Auto"
    if v == "min-content": return "@Taffy.MinContent"
    if v == "max-content": return "@Taffy.MaxContent"
    if isinstance(v, (int, float)): return f"@Taffy.Length({float(v):.4f})"
    if isinstance(v, str):
        if v.endswith("fr"): return f"@Taffy.Fr({float(v[:-2]):.4f})"
        if v.endswith("%"): return f"@Taffy.Percent({float(v[:-1])/100.0:.6f})"
    if isinstance(v, tuple) and v[0] == "fit-content":
        return f"@Taffy.FitContent({float(v[1]):.4f})"
    if isinstance(v, tuple) and v[0] == "fit-content%":
        return f"@Taffy.FitContentPercent({float(v[1]):.6f})"
    raise ValueError(f"bad mbt_track_dim: {v}")

def mbt_track(t):
    if isinstance(t, (int, float)):
        return f"@Taffy.GridTrackSize::length({float(t):.4f})"
    if isinstance(t, str):
        if t == "auto": return "@Taffy.GridTrackSize::auto()"
        if t == "min-content": return "@Taffy.GridTrackSize::min_content()"
        if t == "max-content": return "@Taffy.GridTrackSize::max_content()"
        if t.endswith("fr"): return f"@Taffy.GridTrackSize::fr({float(t[:-2]):.4f})"
        if t.endswith("%"): return f"@Taffy.GridTrackSize::percent({float(t[:-1])/100.0:.6f})"
    if isinstance(t, tuple):
        if t[0] == "minmax":
            return f"@Taffy.GridTrackSize::minmax({mbt_track_dim(t[1])}, {mbt_track_dim(t[2])})"
        if t[0] == "fit-content":
            return f"@Taffy.GridTrackSize::fit_content({float(t[1]):.4f})"
        if t[0] == "fit-content%":
            return f"@Taffy.GridTrackSize::fit_content_percent({float(t[1]):.6f})"
        if t[0] == "repeat":
            cnt = t[1]
            inner = ", ".join(mbt_track(x) for x in t[2])
            if cnt == "auto-fill":
                return f"@Taffy.GridTrackSize::repeat_auto_fill([{inner}])"
            if cnt == "auto-fit":
                return f"@Taffy.GridTrackSize::repeat_auto_fit([{inner}])"
            return f"@Taffy.GridTrackSize::repeat_count({int(cnt)}, [{inner}])"
    raise ValueError(f"bad mbt_track: {t}")

def mbt_grid_line(p):
    if p == "auto": return "@Taffy.GridLine::auto()"
    if isinstance(p, int): return f"@Taffy.GridLine::line({p})"
    if isinstance(p, str):
        if p.startswith("span "): return f"@Taffy.GridLine::span({int(p.split()[1])})"
        if p.startswith("named:"):
            _, name, occ = p.split(":")
            return f"@Taffy.GridLine::named({json.dumps(name)}, occurrence={int(occ)})"
    raise ValueError(f"bad mbt_grid_line: {p}")

def mbt_align_items(v):
    return {
        "normal": "@Taffy.AlignItems::Normal",
        "flex-start": "@Taffy.AlignItems::FlexStart",
        "flex-end": "@Taffy.AlignItems::FlexEnd",
        "start": "@Taffy.AlignItems::Start",
        "end": "@Taffy.AlignItems::End",
        "self-start": "@Taffy.AlignItems::SelfStart",
        "self-end": "@Taffy.AlignItems::SelfEnd",
        "center": "@Taffy.AlignItems::Center",
        "stretch": "@Taffy.AlignItems::Stretch",
        "baseline": "@Taffy.AlignItems::Baseline",
        "safe-start": "@Taffy.AlignItems::SafeStart",
        "safe-end": "@Taffy.AlignItems::SafeEnd",
        "safe-flex-start": "@Taffy.AlignItems::SafeFlexStart",
        "safe-flex-end": "@Taffy.AlignItems::SafeFlexEnd",
        "safe-center": "@Taffy.AlignItems::SafeCenter",
    }[v]

def mbt_align_content(v):
    return {
        "normal": "@Taffy.AlignContent::Normal",
        "flex-start": "@Taffy.AlignContent::FlexStart",
        "flex-end": "@Taffy.AlignContent::FlexEnd",
        "start": "@Taffy.AlignContent::Start",
        "end": "@Taffy.AlignContent::End",
        "center": "@Taffy.AlignContent::Center",
        "stretch": "@Taffy.AlignContent::Stretch",
        "space-between": "@Taffy.AlignContent::SpaceBetween",
        "space-around": "@Taffy.AlignContent::SpaceAround",
        "space-evenly": "@Taffy.AlignContent::SpaceEvenly",
        "safe-start": "@Taffy.AlignContent::SafeStart",
        "safe-end": "@Taffy.AlignContent::SafeEnd",
        "safe-flex-start": "@Taffy.AlignContent::SafeFlexStart",
        "safe-flex-end": "@Taffy.AlignContent::SafeFlexEnd",
        "safe-center": "@Taffy.AlignContent::SafeCenter",
    }[v]

def mbt_overflow(v):
    return {
        "visible": "@Taffy.LayoutOverflow::Visible",
        "hidden": "@Taffy.LayoutOverflow::Hidden",
        "clip": "@Taffy.LayoutOverflow::Clip",
        "scroll": "@Taffy.LayoutOverflow::Scroll",
        "auto": "@Taffy.LayoutOverflow::Scroll",
    }[v]

def emit_mbt_tree(nd, lines, counter, node_list):
    cid = counter[0]
    counter[0] += 1
    child_vars = []
    for ch in nd["children"]:
        cv = emit_mbt_tree(ch, lines, counter, node_list)
        child_vars.append(cv)
    disp = {
        "flex": "@Taffy.Flex",
        "grid": "@Taffy.Grid",
        "block": "@Taffy.Block",
        "flow-root": "@Taffy.FlowRoot",
        "none": "@Taffy.DisplayNone",
        "table": "@Taffy.Table",
        "table-row": "@Taffy.TableRow",
        "table-cell": "@Taffy.TableCell",
    }[nd["display"]]
    fdir = {
        "row": "@Taffy.FlexDirection::Row",
        "row-reverse": "@Taffy.FlexDirection::RowReverse",
        "column": "@Taffy.FlexDirection::Column",
        "column-reverse": "@Taffy.FlexDirection::ColumnReverse",
    }[nd["flex_dir"]]
    fwrap = {
        "nowrap": "@Taffy.FlexWrap::NoWrap",
        "wrap": "@Taffy.FlexWrap::Wrap",
        "wrap-reverse": "@Taffy.FlexWrap::WrapReverse",
        "balance": "@Taffy.FlexWrap::Balanced",
        "balance-reverse": "@Taffy.FlexWrap::BalanceReverse",
    }[nd["flex_wrap"]]
    pos = {
        "relative": "@Taffy.Position::Relative",
        "absolute": "@Taffy.Position::Absolute",
        "fixed": "@Taffy.Position::Fixed",
        "static": "@Taffy.Position::Static",
        "sticky": "@Taffy.Position::Sticky",
    }[nd["position"]]
    bs = "@Taffy.BoxSizing::ContentBox" if nd["box_sizing"] == "content-box" else "@Taffy.BoxSizing::BorderBox"
    dirc = "@Taffy.WritingDirection::Rtl" if nd["direction"] == "rtl" else "@Taffy.WritingDirection::Ltr"
    fl = {"none": "@Taffy.FloatNone", "left": "@Taffy.FloatLeft", "right": "@Taffy.FloatRight"}[nd["css_float"]]
    cl = {"none": "@Taffy.ClearNone", "left": "@Taffy.ClearLeft", "right": "@Taffy.ClearRight", "both": "@Taffy.ClearBoth"}[nd["clear"]]
    gflow = {
        "row": "@Taffy.GridAutoFlow::Row",
        "column": "@Taffy.GridAutoFlow::Column",
        "row-dense": "@Taffy.GridAutoFlow::RowDense",
        "column-dense": "@Taffy.GridAutoFlow::ColumnDense",
    }[nd["grid_auto_flow"]]
    # CSS defaults: flex_shrink = 1.0, min_width = Auto, min_height = Auto, flex_direction = Row
    fields = [
        f"display: {disp}",
        f"flex_direction: {fdir}",
        f"flex_wrap: {fwrap}",
        f"box_sizing: {bs}",
        f"writing_direction: {dirc}",
        f"css_float: {fl}",
        f"clear: {cl}",
        f"position: {pos}",
        f"overflow_x: {mbt_overflow(nd['overflow'][0])}",
        f"overflow_y: {mbt_overflow(nd['overflow'][1])}",
        f"scrollbar_width: {nd['scrollbar_width']:.4f}",
        f"width: {mbt_dim(nd['w'])}",
        f"height: {mbt_dim(nd['h'])}",
        f"min_width: {mbt_dim(nd['min_w'])}",
        f"min_height: {mbt_dim(nd['min_h'])}",
        f"max_width: {mbt_dim(nd['max_w'])}",
        f"max_height: {mbt_dim(nd['max_h'])}",
        f"flex_grow: {nd['flex_grow']:.4f}",
        f"flex_shrink: {nd['flex_shrink']:.4f}",
        f"flex_basis: {mbt_dim(nd['flex_basis'])}",
        f"padding: {mbt_edges(nd['padding'])}",
        f"margin: {mbt_edges(nd['margin'])}",
        f"margin_auto: {mbt_margin_autos(nd['margin'])}",
        f"border: {mbt_edges(nd['border'])}",
        f"inset: {mbt_inset(nd['inset'])}",
        f"column_gap: {0.0 if isinstance(nd['col_gap'], (str, tuple)) else float(nd['col_gap']):.4f}",
        f"row_gap: {0.0 if isinstance(nd['row_gap'], (str, tuple)) else float(nd['row_gap']):.4f}",
        f"grid_auto_flow: {gflow}",
    ]
    if _has_non_px(nd["padding"]):
        fields.append(f"padding_dim: {mbt_edges_dim(nd['padding'])}")
    if _has_non_px(nd["margin"]):
        fields.append(f"margin_dim: {mbt_edges_dim(nd['margin'])}")
    if _has_non_px(nd["border"]):
        fields.append(f"border_dim: {mbt_edges_dim(nd['border'])}")
    if isinstance(nd["col_gap"], (str, tuple)):
        fields.append(f"column_gap_dim: Some({mbt_dim(nd['col_gap'])})")
    if isinstance(nd["row_gap"], (str, tuple)):
        fields.append(f"row_gap_dim: Some({mbt_dim(nd['row_gap'])})")
    if nd["text_align"] != "auto":
        ta_m = {
            "legacy-left": "@Taffy.TextAlign::LegacyLeft",
            "legacy-right": "@Taffy.TextAlign::LegacyRight",
            "legacy-center": "@Taffy.TextAlign::LegacyCenter",
        }
        fields.append(f"text_align: {ta_m[nd['text_align']]}")
    if nd["display"] == "grid":
        # Match CSS Grid default align_items = Normal, justify_items = Normal, justify_content = Normal(Start/Stretch)
        jc = nd["justify_content"] if nd["justify_content"] is not None else "stretch"
        ac = nd["align_content"] if nd["align_content"] is not None else "stretch"
        ai = nd["align_items"] if nd["align_items"] is not None else "normal"
        ji = nd["justify_items"] if nd["justify_items"] is not None else "normal"
        fields.append(f"justify_content: {mbt_align_content(jc)}")
        fields.append(f"align_content: {mbt_align_content(ac)}")
        fields.append(f"align_items: {mbt_align_items(ai)}")
        fields.append(f"justify_items: {mbt_align_items(ji)}")
    else:
        if nd["justify_content"] is not None:
            fields.append(f"justify_content: {mbt_align_content(nd['justify_content'])}")
        if nd["align_content"] is not None:
            fields.append(f"align_content: {mbt_align_content(nd['align_content'])}")
        if nd["align_items"] is not None:
            fields.append(f"align_items: {mbt_align_items(nd['align_items'])}")
        if nd["justify_items"] is not None:
            fields.append(f"justify_items: {mbt_align_items(nd['justify_items'])}")
    if nd["align_self"] is not None:
        fields.append(f"align_self: Some({mbt_align_items(nd['align_self'])})")
    if nd["justify_self"] is not None:
        fields.append(f"justify_self: Some({mbt_align_items(nd['justify_self'])})")
    if nd["flex_line_count"] is not None:
        fields.append(f"flex_line_count: Some({int(nd['flex_line_count'])})")
    if nd["aspect_ratio"] is not None:
        fields.append(f"aspect_ratio: Some({float(nd['aspect_ratio']):.6f})")
    if nd["grid_cols"]:
        fields.append("grid_template_columns: [" + ", ".join(mbt_track(x) for x in nd["grid_cols"]) + "]")
    if nd["grid_rows"]:
        fields.append("grid_template_rows: [" + ", ".join(mbt_track(x) for x in nd["grid_rows"]) + "]")
    if nd["grid_auto_cols"]:
        fields.append("grid_auto_columns: [" + ", ".join(mbt_track(x) for x in nd["grid_auto_cols"]) + "]")
    if nd["grid_auto_rows"]:
        fields.append("grid_auto_rows: [" + ", ".join(mbt_track(x) for x in nd["grid_auto_rows"]) + "]")
    if nd["grid_areas"]:
        ar_s = [
            f"@Taffy.GridTemplateArea::new(name={json.dumps(name)}, row_start={rs}, row_end={re}, column_start={cs}, column_end={ce})"
            for (name, rs, re, cs, ce) in nd["grid_areas"]
        ]
        fields.append("grid_template_areas: [" + ", ".join(ar_s) + "]")
    if nd["grid_col_names"]:
        ln = ", ".join("[" + ", ".join(json.dumps(s) for s in grp) + "]" for grp in nd["grid_col_names"])
        fields.append(f"grid_template_column_names: [{ln}]")
    if nd["grid_row_names"]:
        ln = ", ".join("[" + ", ".join(json.dumps(s) for s in grp) + "]" for grp in nd["grid_row_names"])
        fields.append(f"grid_template_row_names: [{ln}]")
    if nd["grid_area"] is not None:
        fields.append(f"grid_area: Some({json.dumps(nd['grid_area'])})")
    else:
        gc_s, gc_e = nd["grid_col"]
        gr_s, gr_e = nd["grid_row"]
        if gc_s != "auto": fields.append(f"grid_column_start: {mbt_grid_line(gc_s)}")
        if gc_e != "auto": fields.append(f"grid_column_end: {mbt_grid_line(gc_e)}")
        if gr_s != "auto": fields.append(f"grid_row_start: {mbt_grid_line(gr_s)}")
        if gr_e != "auto": fields.append(f"grid_row_end: {mbt_grid_line(gr_e)}")
    if nd["border_collapse"] == "collapse":
        fields.append("border_collapse: @Taffy.BorderCollapse::Collapse")
    if nd["table_layout"] == "fixed":
        fields.append("table_layout: @Taffy.TableLayout::TableFixed")
    if nd["colspan"] != 1:
        fields.append(f"colspan: {int(nd['colspan'])}")

    var = f"n_{cid}"
    st = "{ ..@Taffy.LayoutStyle::default(), " + ", ".join(fields) + ", }"
    if child_vars:
        lines.append(f"  let {var} = tree.new_with_children({st}, [{', '.join(child_vars)}])")
    else:
        lines.append(f"  let {var} = tree.new_leaf({st})")
    if nd["sticky_scroll_y"] is not None:
        lines.append(f"  tree.set_scrollport({var}, false)")
    node_list.append((cid, var, nd))
    return var

def parse_kv_lines(stdout):
    # Format: CASE <name> <idx> <x> <y> <w> <h> <rx> <ry> <rw> <rh> <sw> <sh>
    out = {}
    for line in stdout.splitlines():
        line = line.strip()
        if not line.startswith("CASE "):
            continue
        parts = line.split()
        name = parts[1]
        idx = int(parts[2])
        vals = [float(x) for x in parts[3:]]
        out.setdefault(name, {})[idx] = vals
    return out

def build_mbt_runner(proj_dir, cases, mode):
    os.makedirs(proj_dir, exist_ok=True)
    with open(os.path.join(proj_dir, "moon.mod"), "w") as f:
        f.write(f'name = "tmp/parity_{mode}"\nversion = "0.1.0"\nimport {{\n  "opraying/taffy@{version}",\n}}\npreferred_target = "native"\nsupported_targets = "native+js"\n')
    with open(os.path.join(proj_dir, "moon.pkg"), "w") as f:
        f.write('import {\n  "opraying/taffy/Taffy",\n}\noptions(\n  "is-main": true,\n)\nsupported_targets = "native+js"\n')
    fns = ["""fn css_leaf_measure(
  input : @Taffy.LayoutInput,
  _node : @Taffy.NodeId,
  _context : @Taffy.LeafContext?,
  style : @Taffy.LayoutStyle,
) -> @Taffy.LayoutOutput {
  let parent_w = match input.parent_width {
    Some(_) => input.parent_width
    None =>
      match input.available.width {
        @Taffy.Definite(v) => Some(v)
        _ => None
      }
  }
  let (pb_w, pb_h) = @Taffy.resolve_padding_border_axes(style, parent_w, None)
  if input.sizing_mode == @Taffy.ContentSize {
    let w = match input.known_width {
      Some(v) => if v < pb_w { pb_w } else { v }
      None => pb_w
    }
    let h = match input.known_height {
      Some(v) => if v < pb_h { pb_h } else { v }
      None => pb_h
    }
    return @Taffy.LayoutOutput::new(width=w, height=h)
  }
  let parent_h = match input.parent_height {
    Some(_) => input.parent_height
    None =>
      match input.available.height {
        @Taffy.Definite(v) => Some(v)
        _ => None
      }
  }
  let (sw, sh) = @Taffy.style_sized_axes(style, parent_w, parent_h)
  let w0 = match input.known_width {
    Some(v) => v
    None =>
      match sw {
        Some(v) => v
        None => pb_w
      }
  }
  let h0 = match input.known_height {
    Some(v) => v
    None =>
      match sh {
        Some(v) => v
        None => pb_h
      }
  }
  let w = if w0 < pb_w { pb_w } else { w0 }
  let h = if h0 < pb_h { pb_h } else { h0 }
  @Taffy.LayoutOutput::new(width=w, height=h)
}"""]
    calls = []
    for ci, c in enumerate(cases):
        fn_name = f"run_case_{ci}"
        lines = [
            f"fn {fn_name}() -> Unit {{",
            "  let tree = @Taffy.LayoutTree::new()",
            "  tree.set_calc_resolver(Some(fn(id, basis) { if id == 1 { basis * 0.5 + 20.0 } else if id == 2 { basis * 0.25 - 10.0 } else { basis * 0.1 + 5.0 } }))",
        ]
        node_list = []
        root_var = emit_mbt_tree(c["root"], lines, [0], node_list)
        node_list.sort(key=lambda t: t[0])
        lines.append(f"  let _ = tree.compute_layout_with_measure({root_var}, @Taffy.SizeSpace::definite(width={c['vw']:.4f}, height={c['vh']:.4f}), css_leaf_measure)")
        lines.append(f"  let rounded = tree.round_tree_cumulative({root_var}, 1.0)")
        sticky_scroll = c["root"].get("sticky_scroll_y")
        for cid, var, nd in node_list:
            lines.append(f"  let u_{cid} = tree.unrounded_layout({var})")
            lines.append(f"  let r_{cid} = match rounded.get({var}) {{ Some(b) => b; None => u_{cid} }}")
            if sticky_scroll is not None and nd["position"] == "sticky":
                syv = float(sticky_scroll)
                lines.append(f"  let sy_off_{cid} = match tree.sticky_range({var}) {{ Some(sr) => if {syv:.4f} <= sr.start {{ 0.0 }} else if {syv:.4f} <= sr.end {{ {syv:.4f} - sr.start }} else {{ sr.end - sr.start }}; None => 0.0 }}")
                lines.append(f"  let uy_{cid} = u_{cid}.y + sy_off_{cid}")
                lines.append(f"  let ry_{cid} = r_{cid}.y + sy_off_{cid}")
            else:
                lines.append(f"  let uy_{cid} = u_{cid}.y")
                lines.append(f"  let ry_{cid} = r_{cid}.y")
            if mode == "stage1":
                lines.append(f"  let st_{cid} = tree.style({var})")
                lines.append(f"  let (gx_{cid}, gy_{cid}) = @Taffy.style_scrollbar_gutter(st_{cid})")
                lines.append(f"  let clw_{cid} = if u_{cid}.width - st_{cid}.border.horizontal() - gx_{cid} > 0.0 {{ u_{cid}.width - st_{cid}.border.horizontal() - gx_{cid} }} else {{ 0.0 }}")
                lines.append(f"  let clh_{cid} = if u_{cid}.height - st_{cid}.border.vertical() - gy_{cid} > 0.0 {{ u_{cid}.height - st_{cid}.border.vertical() - gy_{cid} }} else {{ 0.0 }}")
                lines.append(f"  let sw_{cid} = if u_{cid}.content_width > clw_{cid} {{ u_{cid}.content_width - clw_{cid} }} else {{ 0.0 }}")
                lines.append(f"  let sh_{cid} = if u_{cid}.content_height > clh_{cid} {{ u_{cid}.content_height - clh_{cid} }} else {{ 0.0 }}")
            else:
                lines.append(f"  let sw_{cid} = u_{cid}.content_width")
                lines.append(f"  let sh_{cid} = u_{cid}.content_height")
            lines.append(
                f'  println("CASE {c["name"]} {cid} " + u_{cid}.x.to_string() + " " + uy_{cid}.to_string() + " " + u_{cid}.width.to_string() + " " + u_{cid}.height.to_string() + " " + r_{cid}.x.to_string() + " " + ry_{cid}.to_string() + " " + r_{cid}.width.to_string() + " " + r_{cid}.height.to_string() + " " + sw_{cid}.to_string() + " " + sh_{cid}.to_string())'
            )
        lines.append("}")
        fns.append("\n".join(lines))
        calls.append(f"  {fn_name}()")
    with open(os.path.join(proj_dir, "main.mbt"), "w") as f:
        f.write("\n\n".join(fns) + "\n\nfn main {\n" + "\n".join(calls) + "\n}\n")

# ---------------------------------------------------------------------------
# Run Stage 1: Rust taffy-0.16.0 vs opraying/taffy (native + js)
# ---------------------------------------------------------------------------
stage1_cases = build_stage1_cases()
stage2_cases = build_stage2_cases()

# Create single moon.work workspace for both stage1 and stage2 mbt runners
work_members = [root]
if run_s1:
    build_mbt_runner(os.path.join(workdir, "mbt_s1"), stage1_cases, "stage1")
    work_members.append("mbt_s1")
if run_s2:
    build_mbt_runner(os.path.join(workdir, "mbt_s2"), stage2_cases, "stage2")
    work_members.append("mbt_s2")
with open(os.path.join(workdir, "moon.work"), "w") as f:
    f.write("members = [\n" + "".join(f'  "{m}",\n' for m in work_members) + "]\n")

if run_s1:
    print(f"==> Stage 1: Rust taffy-0.16.0 differential oracle ({len(stage1_cases)} layout trees)")
    assert len(stage1_cases) >= 120, f"need >= 120 Stage 1 cases, got {len(stage1_cases)}"
    rs_dir = os.path.join(workdir, "rust_oracle")
    os.makedirs(os.path.join(rs_dir, "src"), exist_ok=True)
    with open(os.path.join(rs_dir, "Cargo.toml"), "w") as f:
        f.write(f"""[package]
name = "taffy_oracle"
version = "0.1.0"
edition = "2024"

[dependencies]
taffy = {{ path = "{taffy_src}" }}
""")
    rs_fns = []
    rs_calls = []
    for ci, c in enumerate(stage1_cases):
        fn_name = f"run_case_{ci}"
        lines = [f"fn {fn_name}() {{", "    let mut taffy: TaffyTree<()> = TaffyTree::new();"]
        counter = [0]
        root_var = emit_rs_tree(c["root"], lines, counter)
        total_nodes = counter[0]
        lines.append("    taffy.disable_rounding();")
        lines.append(f"    taffy.compute_layout({root_var}, Size {{ width: AvailableSpace::Definite({c['vw']:.4f}), height: AvailableSpace::Definite({c['vh']:.4f}) }}).unwrap();")
        lines.append("    let mut unrounded = Vec::new();")
        for idx in range(total_nodes):
            lines.append(f"    let lu = *taffy.layout(n_{idx}).unwrap();")
            lines.append(f"    unrounded.push((lu.location.x, lu.location.y, lu.size.width, lu.size.height, lu.scroll_width(), lu.scroll_height()));")
        lines.append("    taffy.enable_rounding();")
        lines.append(f"    taffy.mark_dirty({root_var}).unwrap();")
        lines.append(f"    taffy.compute_layout({root_var}, Size {{ width: AvailableSpace::Definite({c['vw']:.4f}), height: AvailableSpace::Definite({c['vh']:.4f}) }}).unwrap();")
        for idx in range(total_nodes):
            lines.append(f"    let lr = *taffy.layout(n_{idx}).unwrap();")
            lines.append(f"    let (ux, uy, uw, uh, sw, sh) = unrounded[{idx}];")
            lines.append(f'    println!("CASE {c["name"]} {idx} {{}} {{}} {{}} {{}} {{}} {{}} {{}} {{}} {{}} {{}}", ux, uy, uw, uh, lr.location.x, lr.location.y, lr.size.width, lr.size.height, sw, sh);')
        lines.append("}")
        rs_fns.append("\n".join(lines))
        rs_calls.append(f"    {fn_name}();")
    with open(os.path.join(rs_dir, "src", "main.rs"), "w") as f:
        f.write("use taffy::prelude::*;\nuse taffy::{BoxSizing, Clear, Direction, Float, GridTemplateArea, GridTemplateAreas, GridTemplateRepetition, Overflow, Point, RepetitionCount, TextAlign};\n\n")
        f.write("\n\n".join(rs_fns))
        f.write("\n\nfn main() {\n" + "\n".join(rs_calls) + "\n}\n")

    print("  building & running Rust taffy-0.16.0 oracle (--release --offline)...")
    rs_res = subprocess.run(
        ["cargo", "run", "--release", "--offline", "--quiet"],
        cwd=rs_dir, capture_output=True, text=True,
    )
    if rs_res.returncode != 0:
        sys.stderr.write(rs_res.stderr)
        sys.exit(1)
    rs_data = parse_kv_lines(rs_res.stdout)

    print("  running opraying/taffy Stage 1 on native & js...")
    mbt_nat = subprocess.run(
        ["moon", "run", "mbt_s1", "--target", "native"],
        cwd=workdir, capture_output=True, text=True,
    )
    if mbt_nat.returncode != 0:
        sys.stderr.write(mbt_nat.stderr + mbt_nat.stdout)
        sys.exit(1)
    mbt_js = subprocess.run(
        ["moon", "run", "mbt_s1", "--target", "js"],
        cwd=workdir, capture_output=True, text=True,
    )
    if mbt_js.returncode != 0:
        sys.stderr.write(mbt_js.stderr + mbt_js.stdout)
        sys.exit(1)

    nat_data = parse_kv_lines(mbt_nat.stdout)
    js_data = parse_kv_lines(mbt_js.stdout)

    failures = []
    max_unrounded_diff = 0.0
    max_rounded_diff = 0.0
    total_nodes_checked = 0
    for c in stage1_cases:
        name = c["name"]
        for target_name, mdata in [("native", nat_data), ("js", js_data)]:
            for idx, rvals in sorted(rs_data[name].items()):
                mvals = mdata[name][idx]
                total_nodes_checked += 1
                # unrounded x, y, w, h
                for fi, fname in enumerate(["x", "y", "w", "h"]):
                    d = abs(rvals[fi] - mvals[fi])
                    if d > max_unrounded_diff:
                        max_unrounded_diff = d
                    if d > 0.05:
                        failures.append(f"[{target_name}] {name} node#{idx} unrounded {fname}: taffy={rvals[fi]:.3f} mbt={mvals[fi]:.3f} diff={d:.3f}")
                # rounded rx, ry, rw, rh
                for fi, fname in enumerate(["rx", "ry", "rw", "rh"]):
                    d = abs(rvals[4 + fi] - mvals[4 + fi])
                    if d > max_rounded_diff:
                        max_rounded_diff = d
                    if d > 0.001:
                        failures.append(f"[{target_name}] {name} node#{idx} rounded {fname}: taffy={rvals[4+fi]:.1f} mbt={mvals[4+fi]:.1f} diff={d:.1f}")
                # scroll_width / scroll_height on root if check_scroll
                if c["check_scroll"] and idx == 0:
                    for fi, fname in enumerate(["scroll_w", "scroll_h"]):
                        d = abs(rvals[8 + fi] - mvals[8 + fi])
                        if d > 0.05:
                            failures.append(f"[{target_name}] {name} root {fname}: taffy={rvals[8+fi]:.3f} mbt={mvals[8+fi]:.3f} diff={d:.3f}")

    if failures:
        print(f"Stage 1 FAILED ({len(failures)} mismatches across {len(stage1_cases)} trees):")
        for fmsg in failures[:120]:
            print("  " + fmsg)
        if len(failures) > 120:
            print(f"  ... and {len(failures) - 120} more")
        sys.exit(1)
    print(f"Stage 1 PASS: {len(stage1_cases)}/{len(stage1_cases)} trees ({total_nodes_checked} node checks across native+js), max_unrounded_diff={max_unrounded_diff:.4f}px (<=0.05px), max_rounded_diff={max_rounded_diff:.1f}px (==0px)")

# ---------------------------------------------------------------------------
# Run Stage 2: Headless Chromium W3C CSS Layout Reftest vs opraying/taffy
# ---------------------------------------------------------------------------
def css_dim(v):
    if v is None or v == "auto": return "auto"
    if isinstance(v, (int, float)): return f"{float(v):g}px"
    if isinstance(v, str): return v
    if isinstance(v, tuple) and v[0] == "fit-content": return f"fit-content({float(v[1]):g}px)"
    if isinstance(v, tuple) and v[0] == "fit-content%": return f"fit-content({float(v[1])*100.0:g}%)"
    if isinstance(v, tuple) and v[0] == "calc":
        cid = int(v[1])
        if cid == 1: return "calc(50% + 20px)"
        if cid == 2: return "calc(25% - 10px)"
        return "calc(10% + 5px)"
    raise ValueError(f"bad css_dim: {v}")

def css_align(v):
    return v.replace("safe-", "safe ")

def css_track(t):
    if isinstance(t, (int, float)): return f"{float(t):g}px"
    if isinstance(t, str): return t
    if isinstance(t, tuple):
        if t[0] == "minmax": return f"minmax({css_track(t[1])}, {css_track(t[2])})"
        if t[0] == "fit-content": return f"fit-content({float(t[1]):g}px)"
        if t[0] == "fit-content%": return f"fit-content({float(t[1])*100.0:g}%)"
        if t[0] == "repeat":
            return f"repeat({t[1]}, {' '.join(css_track(x) for x in t[2])})"
    raise ValueError(f"bad css_track: {t}")

def css_grid_line(p):
    if p == "auto": return "auto"
    if isinstance(p, int): return str(p)
    return str(p)

def render_html_node(nd, counter):
    cid = counter[0]
    counter[0] += 1
    st = [
        f"display:{nd['display']}",
        f"box-sizing:{nd['box_sizing']}",
        f"position:{nd['position']}",
        f"direction:{nd['direction']}",
        f"float:{nd['css_float']}",
        f"clear:{nd['clear']}",
        f"overflow-x:{nd['overflow'][0]}",
        f"overflow-y:{nd['overflow'][1]}",
        f"width:{css_dim(nd['w'])}",
        f"height:{css_dim(nd['h'])}",
        f"min-width:{css_dim(nd['min_w'])}",
        f"min-height:{css_dim(nd['min_h'])}",
        f"max-width:{'none' if nd['max_w']=='auto' else css_dim(nd['max_w'])}",
        f"max-height:{'none' if nd['max_h']=='auto' else css_dim(nd['max_h'])}",
        f"flex-direction:{nd['flex_dir']}",
        f"flex-wrap:{nd['flex_wrap']}",
        f"flex-grow:{nd['flex_grow']:g}",
        f"flex-shrink:{nd['flex_shrink']:g}",
        f"flex-basis:{css_dim(nd['flex_basis'])}",
        f"padding:{css_dim(nd['padding'][0])} {css_dim(nd['padding'][1])} {css_dim(nd['padding'][2])} {css_dim(nd['padding'][3])}",
        f"margin:{css_dim(nd['margin'][0])} {css_dim(nd['margin'][1])} {css_dim(nd['margin'][2])} {css_dim(nd['margin'][3])}",
        f"border-style:solid",
        f"border-width:{css_dim(nd['border'][0])} {css_dim(nd['border'][1])} {css_dim(nd['border'][2])} {css_dim(nd['border'][3])}",
        f"column-gap:{css_dim(nd['col_gap'])}",
        f"row-gap:{css_dim(nd['row_gap'])}",
    ]
    if nd["text_align"] != "auto":
        ta_css = {
            "legacy-left": "-webkit-left",
            "legacy-right": "-webkit-right",
            "legacy-center": "-webkit-center",
        }
        st.append(f"text-align:{ta_css[nd['text_align']]}")
    t, r, b, l = nd["inset"]
    if t != "auto": st.append(f"top:{css_dim(t)}")
    if r != "auto": st.append(f"right:{css_dim(r)}")
    if b != "auto": st.append(f"bottom:{css_dim(b)}")
    if l != "auto": st.append(f"left:{css_dim(l)}")
    if nd["aspect_ratio"] is not None: st.append(f"aspect-ratio:{nd['aspect_ratio']:g}")
    if nd["justify_content"] is not None: st.append(f"justify-content:{css_align(nd['justify_content'])}")
    if nd["align_content"] is not None: st.append(f"align-content:{css_align(nd['align_content'])}")
    if nd["align_items"] is not None: st.append(f"align-items:{css_align(nd['align_items'])}")
    if nd["justify_items"] is not None: st.append(f"justify-items:{css_align(nd['justify_items'])}")
    if nd["align_self"] is not None: st.append(f"align-self:{css_align(nd['align_self'])}")
    if nd["justify_self"] is not None: st.append(f"justify-self:{css_align(nd['justify_self'])}")
    if nd["grid_cols"]: st.append("grid-template-columns:" + " ".join(css_track(x) for x in nd["grid_cols"]))
    if nd["grid_rows"]: st.append("grid-template-rows:" + " ".join(css_track(x) for x in nd["grid_rows"]))
    if nd["grid_auto_cols"]: st.append("grid-auto-columns:" + " ".join(css_track(x) for x in nd["grid_auto_cols"]))
    if nd["grid_auto_rows"]: st.append("grid-auto-rows:" + " ".join(css_track(x) for x in nd["grid_auto_rows"]))
    if nd["display"] == "grid":
        st.append(f"grid-auto-flow:{nd['grid_auto_flow'].replace('-', ' ')}")
    if nd["grid_areas"]:
        max_r = max(x[2] for x in nd["grid_areas"])
        max_c = max(x[4] for x in nd["grid_areas"])
        grid_m = [["." for _ in range(max_c)] for _ in range(max_r)]
        for name, rs, re, cs, ce in nd["grid_areas"]:
            for rr in range(rs, re):
                for cc in range(cs, ce):
                    grid_m[rr][cc] = name
        st.append("grid-template-areas:" + " ".join("'" + " ".join(row) + "'" for row in grid_m))
    if nd["grid_area"] is not None:
        st.append(f"grid-area:{nd['grid_area']}")
    else:
        gc_s, gc_e = nd["grid_col"]
        gr_s, gr_e = nd["grid_row"]
        if gc_s != "auto" or gc_e != "auto":
            st.append(f"grid-column:{css_grid_line(gc_s)} / {css_grid_line(gc_e)}")
        if gr_s != "auto" or gr_e != "auto":
            st.append(f"grid-row:{css_grid_line(gr_s)} / {css_grid_line(gr_e)}")
    if nd["display"] == "table":
        st.append(f"border-collapse:{nd['border_collapse']}")
        st.append(f"table-layout:{nd['table_layout']}")
        st.append("border-spacing:0")
    tag = "div"
    extra_attr = ""
    if nd["display"] == "table": tag = "table"
    elif nd["display"] == "table-row": tag = "tr"
    elif nd["display"] == "table-cell":
        tag = "td"
        if nd["colspan"] != 1:
            extra_attr = f' colspan="{nd["colspan"]}"'
    inner = "".join(render_html_node(ch, counter) for ch in nd["children"])
    return f'<{tag} data-id="{cid}"{extra_attr} style="{";".join(st)}">{inner}</{tag}>'

if run_s2:
    print(f"==> Stage 2: Headless Chromium W3C CSS Layout Reftest ({len(stage2_cases)} scenes)")
    assert len(stage2_cases) >= 60, f"need >= 60 Stage 2 scenes, got {len(stage2_cases)}"
    scenes_json = []
    for c in stage2_cases:
        html_body = render_html_node(c["root"], [0])
        scenes_json.append({
            "name": c["name"],
            "vw": c["vw"],
            "vh": c["vh"],
            "dir": c["root"].get("direction", "ltr"),
            "html": html_body,
            "check_scroll": c["check_scroll"],
            "sticky_scroll_y": c["root"].get("sticky_scroll_y"),
        })
    scenes_path = os.path.join(workdir, "scenes.json")
    with open(scenes_path, "w") as f:
        json.dump(scenes_json, f)

    pw_script = os.path.join(workdir, "chromium_oracle.mjs")
    with open(pw_script, "w") as f:
        f.write(f"""import fs from 'node:fs';
import {{ createRequire }} from 'node:module';
const require = createRequire(import.meta.url);
const {{ chromium }} = require({json.dumps(pw_core_dir)});
const scenes = JSON.parse(fs.readFileSync({json.dumps(scenes_path)}, 'utf8'));
const browser = await chromium.launch({{
  executablePath: {json.dumps(chrome_bin)},
  headless: true,
  args: ['--no-sandbox', '--disable-gpu', '--hide-scrollbars'],
}});
const page = await browser.newPage({{ viewport: {{ width: 800, height: 600 }} }});
const results = {{}};
for (const sc of scenes) {{
  await page.setViewportSize({{ width: Math.round(sc.vw), height: Math.round(sc.vh) }});
  await page.setContent(`<!doctype html><html dir="${{sc.dir || 'ltr'}}"><head><style>
    * {{ margin:0; padding:0; border-color:transparent; }}
    html, body {{ width:100%; height:100%; margin:0; padding:0; overflow:visible; }}
    ::-webkit-scrollbar {{ width:0; height:0; display:none; }}
  </style></head><body>${{sc.html}}</body></html>`);
  if (sc.sticky_scroll_y !== null && sc.sticky_scroll_y !== undefined) {{
    await page.evaluate((sy) => {{
      const root = document.querySelector('[data-id="0"]');
      root.scrollTop = sy;
    }}, sc.sticky_scroll_y);
  }}
  const boxes = await page.evaluate((hasSticky) => {{
    const root = document.querySelector('[data-id="0"]');
    const rootRect = root.getBoundingClientRect();
    const out = {{}};
    for (const el of document.querySelectorAll('[data-id]')) {{
      const id = el.getAttribute('data-id');
      const r = el.getBoundingClientRect();
      const rawParent = el.parentElement ? el.parentElement.closest('[data-id]') : null;
      let parent = (el.tagName === 'TD' && rawParent && rawParent.tagName === 'TR')
        ? (rawParent.parentElement ? rawParent.parentElement.closest('[data-id]') : root)
        : rawParent;
      if (parent && getComputedStyle(el).position === 'absolute') {{
        let cb = parent;
        while (cb && cb !== root && getComputedStyle(cb).position === 'static') {{
          cb = cb.parentElement ? cb.parentElement.closest('[data-id]') : root;
        }}
        parent = cb || root;
      }}
      const pr = parent ? parent.getBoundingClientRect() : rootRect;
      // For sticky inside scrolled root, getBoundingClientRect() already includes scrollTop offset;
      // add root.scrollTop back so coordinates match layout-local coordinates (y + sticky_offset)!
      const scrollAdjY = (hasSticky && parent === root) ? root.scrollTop : 0;
      const x = parent ? (r.left - pr.left) : r.left;
      const y = parent ? (r.top - pr.top + scrollAdjY) : r.top;
      out[id] = [x, y, r.width, r.height, el.scrollWidth, el.scrollHeight];
    }}
    return out;
  }}, sc.sticky_scroll_y !== null && sc.sticky_scroll_y !== undefined);
  results[sc.name] = boxes;
}}
await browser.close();
console.log(JSON.stringify(results));
""")

    print("  launching Headless Chromium via playwright-core...")
    cr_res = subprocess.run(["node", pw_script], capture_output=True, text=True)
    if cr_res.returncode != 0:
        sys.stderr.write(cr_res.stderr + cr_res.stdout)
        sys.exit(1)
    cr_data = json.loads(cr_res.stdout)

    print("  running opraying/taffy Stage 2 on native & js...")
    mbt_nat = subprocess.run(["moon", "run", "mbt_s2", "--target", "native"], cwd=workdir, capture_output=True, text=True)
    if mbt_nat.returncode != 0:
        sys.stderr.write(mbt_nat.stderr + mbt_nat.stdout)
        sys.exit(1)
    mbt_js = subprocess.run(["moon", "run", "mbt_s2", "--target", "js"], cwd=workdir, capture_output=True, text=True)
    if mbt_js.returncode != 0:
        sys.stderr.write(mbt_js.stderr + mbt_js.stdout)
        sys.exit(1)
    nat_data = parse_kv_lines(mbt_nat.stdout)
    js_data = parse_kv_lines(mbt_js.stdout)

    failures = []
    max_diff = 0.0
    total_nodes_checked = 0
    for c in stage2_cases:
        name = c["name"]
        for target_name, mdata in [("native", nat_data), ("js", js_data)]:
            for idx_str, cvals in sorted(cr_data[name].items(), key=lambda kv: int(kv[0])):
                idx = int(idx_str)
                mvals = mdata[name][idx]
                total_nodes_checked += 1
                # Compare x, y, width, height
                for fi, fname in enumerate(["x", "y", "w", "h"]):
                    d = abs(cvals[fi] - mvals[fi])
                    if d > max_diff:
                        max_diff = d
                    if d > 0.5:
                        failures.append(f"[{target_name}] {name} node#{idx} {fname}: chromium={cvals[fi]:.2f} mbt={mvals[fi]:.2f} diff={d:.2f}")
                # Compare scrollWidth / scrollHeight on root when check_scroll is enabled
                if c["check_scroll"] and idx == 0:
                    for fi, fname in enumerate(["scrollWidth", "scrollHeight"]):
                        d = abs(cvals[4 + fi] - mvals[8 + fi])
                        if d > max_diff:
                            max_diff = d
                        if d > 0.5:
                            failures.append(f"[{target_name}] {name} root {fname}: chromium={cvals[4+fi]:.2f} mbt={mvals[8+fi]:.2f} diff={d:.2f}")

    if failures:
        print(f"Stage 2 FAILED ({len(failures)} mismatches across {len(stage2_cases)} scenes):")
        for fmsg in failures[:120]:
            print("  " + fmsg)
        if len(failures) > 120:
            print(f"  ... and {len(failures) - 120} more")
        sys.exit(1)
    print(f"Stage 2 PASS: {len(stage2_cases)}/{len(stage2_cases)} Chromium W3C scenes ({total_nodes_checked} node checks across native+js), max_diff={max_diff:.3f}px (<=0.5px)")

print("verify-parity: ok")
PYEOF

if [[ "${RUN_STAGE2}" == "1" ]]; then
  ./scripts/verify-browser-mutations.sh
fi
