#!/usr/bin/env bash
# Stage 2b: Live Headless Chromium Dynamic DOM Mutation & Incremental Relayout Oracle.
#
# Executes 10 multi-step DOM mutation scripts (remove, insert, reorder, display:none,
# viewport resize, Grid track redistribution, OOF updates, relayout boundaries,
# block margin collapse, flex-grow/percent changes) in real Headless Chromium via
# playwright-core and compares EVERY frame's getBoundingClientRect() against
# opraying/taffy's incremental relayout (relayout_boundaries + compute_layout_with_measure)
# on both native and js targets (<= 0.5px).
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/verify-browser-mutations.sh [OPTIONS]

Compare multi-step DOM mutations and browser relayout in Headless Chromium against
opraying/taffy incremental relayout on native and js targets.

Options:
  -h, --help      Show this help message and exit
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option '$1'" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$(pwd)"

export PATH="${HOME}/.moon/bin:${PATH}"
if [[ -z "${MOON_HOME:-}" && -d "${ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_REGISTRY_API MOONCAKES_REGISTRY

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not parse version from moon.mod" >&2
  exit 1
fi

PW_CORE_DIR=""
if [[ -d "${ROOT}/../mbt-playwright/node_modules/playwright-core" ]]; then
  PW_CORE_DIR="$(cd "${ROOT}/../mbt-playwright/node_modules/playwright-core" && pwd)"
elif [[ -d "${ROOT}/../mbt-effect-ui/node_modules/playwright-core" ]]; then
  PW_CORE_DIR="$(cd "${ROOT}/../mbt-effect-ui/node_modules/playwright-core" && pwd)"
else
  echo "error: playwright-core not found next to mbt-taffy" >&2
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
  echo "error: Chromium/Chrome binary not found" >&2
  exit 1
fi

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/mbt-taffy-mut.XXXXXX")"
trap 'rm -rf "${WORKDIR}"' EXIT

python3 - "${WORKDIR}" "${ROOT}" "${VERSION}" "${PW_CORE_DIR}" "${CHROME_BIN}" <<'PYEOF'
import json
import os
import subprocess
import sys

workdir, root, version, pw_core_dir, chrome_bin = sys.argv[1:6]

# Each dynamic scenario defines:
#   - name, vw, vh
#   - nodes: dict of id -> {style, children: [...]} with "root" as entry
#   - steps: list of mutation ops applied between frames:
#       {"op": "remove", "parent": pid, "child": cid}
#       {"op": "insert", "parent": pid, "index": idx, "node": {id, style, children}}
#       {"op": "reorder", "parent": pid, "children": [cid, ...]}
#       {"op": "set_style", "id": nid, "patch": {k: v, ...}}
#       {"op": "resize_root", "w": float, "h": float}
def mk_style(**kw):
    base = {
        "display": "flex",
        "flex_dir": "row",
        "flex_wrap": "nowrap",
        "position": "static",
        "w": None,
        "h": None,
        "flex_grow": 0.0,
        "flex_shrink": 1.0,
        "pad": [0, 0, 0, 0],
        "margin": [0, 0, 0, 0],
        "col_gap": 0.0,
        "row_gap": 0.0,
        "align_items": "normal",
        "justify_content": "normal",
        "inset": [None, None, None, None],
        "grid_cols": [],
        "grid_rows": [],
    }
    base.update(kw)
    return base

def nd(nid, style, children=None):
    return {"id": nid, "style": style, "children": children or []}

def make_wrapped_row(rid, h=20):
    return nd(rid, mk_style(flex_dir="column"), [
        nd(rid + "_m", mk_style(flex_dir="column"), [
            nd(rid + "_i", mk_style(flex_dir="row", pad=[3, 3, 3, 3]), [
                nd(rid + "_l", mk_style(w=80, h=h)),
            ]),
        ]),
    ])

SCENARIOS = [
    # 1. Exact 0.3.14 scenario: remove & re-insert double-wrapped stretched column rows
    {
        "name": "mut_01_stretched_column_row_remove_insert",
        "vw": 300, "vh": 600,
        "tree": nd("root", mk_style(flex_dir="column", w=300), [
            nd("g1", mk_style(flex_dir="column", pad=[0, 0, 14, 0]), [
                nd("hdr1", mk_style(w=100, h=30)),
                make_wrapped_row("r1", 20),
                make_wrapped_row("r2", 20),
                make_wrapped_row("r3", 20),
            ]),
            nd("g2", mk_style(flex_dir="column", pad=[0, 0, 14, 0]), [
                nd("hdr2", mk_style(w=100, h=30)),
                make_wrapped_row("r4", 20),
            ]),
        ]),
        "steps": [
            {"op": "remove", "parent": "g1", "child": "r2"},
            {"op": "remove", "parent": "g1", "child": "r3"},
            {"op": "insert", "parent": "g1", "index": 1, "node": make_wrapped_row("r5", 40)},
        ],
    },
    # 2. Dynamic display:none toggle inside Flex row & Grid
    {
        "name": "mut_02_display_none_toggle_flex",
        "vw": 300, "vh": 200,
        "tree": nd("root", mk_style(flex_dir="row", w=300, h=100, col_gap=10), [
            nd("a", mk_style(w=60, h=40)),
            nd("b", mk_style(w=80, h=40)),
            nd("c", mk_style(flex_grow=1.0, h=40)),
        ]),
        "steps": [
            {"op": "set_style", "id": "b", "patch": {"display": "none"}},
            {"op": "set_style", "id": "b", "patch": {"display": "flex", "w": 40}},
        ],
    },
    # 3. Dynamic insert_child_at_index inside wrapping Flex container
    {
        "name": "mut_03_flex_wrap_insert_shift",
        "vw": 200, "vh": 300,
        "tree": nd("root", mk_style(flex_dir="row", flex_wrap="wrap", w=200, col_gap=10, row_gap=8, align_items="flex-start"), [
            nd("a", mk_style(w=90, h=30)),
            nd("b", mk_style(w=90, h=40)),
        ]),
        "steps": [
            {"op": "insert", "parent": "root", "index": 1, "node": nd("m", mk_style(w=90, h=25))},
            {"op": "remove", "parent": "root", "child": "a"},
        ],
    },
    # 4. Dynamic set_children reorder in Flex row
    {
        "name": "mut_04_set_children_reorder",
        "vw": 300, "vh": 120,
        "tree": nd("root", mk_style(flex_dir="row", w=300, h=80, col_gap=6), [
            nd("c0", mk_style(w=30, h=20)),
            nd("c1", mk_style(w=70, h=40)),
            nd("c2", mk_style(w=50, h=30)),
            nd("c3", mk_style(w=40, h=50)),
        ]),
        "steps": [
            {"op": "reorder", "parent": "root", "children": ["c3", "c1", "c0", "c2"]},
            {"op": "reorder", "parent": "root", "children": ["c2", "c3"]},
        ],
    },
    # 5. Root container width resize triggering Flex wrap reflow
    {
        "name": "mut_05_viewport_resize_wrap_reflow",
        "vw": 360, "vh": 300,
        "tree": nd("root", mk_style(flex_dir="row", flex_wrap="wrap", w=360, col_gap=10, row_gap=10, align_items="flex-start"), [
            nd("a", mk_style(w=100, h=30)),
            nd("b", mk_style(w=100, h=40)),
            nd("c", mk_style(w=100, h=50)),
        ]),
        "steps": [
            {"op": "resize_root", "w": 210, "h": 300},
            {"op": "resize_root", "w": 110, "h": 300},
            {"op": "resize_root", "w": 360, "h": 300},
        ],
    },
    # 6. CSS Grid dynamic item insertion & removal with fr tracks
    {
        "name": "mut_06_grid_dynamic_items_fr",
        "vw": 320, "vh": 300,
        "tree": nd("root", mk_style(display="grid", w=320, grid_cols=["1fr", "2fr"], col_gap=20, row_gap=10), [
            nd("g0", mk_style(h=30)),
            nd("g1", mk_style(h=50)),
        ]),
        "steps": [
            {"op": "insert", "parent": "root", "index": 2, "node": nd("g2", mk_style(h=40))},
            {"op": "insert", "parent": "root", "index": 3, "node": nd("g3", mk_style(h=25))},
            {"op": "remove", "parent": "root", "child": "g1"},
        ],
    },
    # 7. Position:absolute child inset + size mutation inside position:relative ancestor
    {
        "name": "mut_07_oof_absolute_mutation",
        "vw": 300, "vh": 200,
        "tree": nd("root", mk_style(position="relative", w=300, h=200), [
            nd("flow", mk_style(w=120, h=60)),
            nd("abs", mk_style(position="absolute", w=50, h=30, inset=[10, None, None, 20])),
        ]),
        "steps": [
            {"op": "set_style", "id": "abs", "patch": {"inset": [None, 15, 25, None], "w": 80, "h": 40}},
            {"op": "set_style", "id": "abs", "patch": {"display": "none"}},
            {"op": "set_style", "id": "abs", "patch": {"display": "flex", "inset": [30, None, None, 40], "w": 60, "h": 20}},
        ],
    },
    # 8. Fixed-size relayout boundary: internal child mutation + external parent resize
    {
        "name": "mut_08_fixed_boundary_internal_and_external",
        "vw": 400, "vh": 300,
        "tree": nd("root", mk_style(flex_dir="row", w=400, h=200, col_gap=10), [
            nd("boundary", mk_style(flex_dir="column", w=200, h=120, flex_shrink=0.0, pad=[10, 10, 10, 10], row_gap=6), [
                nd("b0", mk_style(h=30)),
                nd("b1", mk_style(flex_grow=1.0)),
            ]),
            nd("side", mk_style(flex_grow=1.0, h=100)),
        ]),
        "steps": [
            {"op": "set_style", "id": "b0", "patch": {"h": 60}},
            {"op": "resize_root", "w": 300, "h": 200},
            {"op": "remove", "parent": "b0_none_noop", "child": "none"} if False else {"op": "set_style", "id": "b0", "patch": {"h": 20}},
        ],
    },
    # 9. Block margin collapse dynamic mutation (0px empty block -> 30px height -> 0px)
    {
        "name": "mut_09_block_margin_collapse_mutation",
        "vw": 240, "vh": 300,
        "tree": nd("root", mk_style(display="block", w=240), [
            nd("top", mk_style(display="block", w=100, h=30, margin=[0, 0, 20, 0])),
            nd("mid", mk_style(display="block", w=100, h=0, margin=[15, 0, 25, 0])),
            nd("bot", mk_style(display="block", w=100, h=30, margin=[10, 0, 0, 0])),
        ]),
        "steps": [
            {"op": "set_style", "id": "mid", "patch": {"h": 30}},
            {"op": "set_style", "id": "mid", "patch": {"h": 0}},
        ],
    },
    # 10. Dynamic flex-grow and percentage width transitions
    {
        "name": "mut_10_flex_grow_and_percent_transitions",
        "vw": 400, "vh": 120,
        "tree": nd("root", mk_style(flex_dir="row", w=400, h=80), [
            nd("x", mk_style(w=100, h=40, flex_grow=0.0)),
            nd("y", mk_style(h=40, flex_grow=1.0)),
            nd("z", mk_style(h=40, flex_grow=1.0)),
        ]),
        "steps": [
            {"op": "set_style", "id": "y", "patch": {"flex_grow": 3.0}},
            {"op": "set_style", "id": "x", "patch": {"w": "50%"}},
            {"op": "set_style", "id": "z", "patch": {"display": "none"}},
        ],
    },
]

def dim_css(v):
    if v is None: return "auto"
    if isinstance(v, str): return v
    return f"{v}px"

def style_to_css_dict(st):
    d = {
        "boxSizing": "border-box",
        "display": st["display"],
        "position": st["position"],
        "flexDirection": st["flex_dir"],
        "flexWrap": st["flex_wrap"],
        "flexGrow": str(st["flex_grow"]),
        "flexShrink": str(st["flex_shrink"]),
        "width": dim_css(st["w"]),
        "height": dim_css(st["h"]),
        "padding": " ".join(f"{x}px" for x in st["pad"]),
        "margin": " ".join(f"{x}px" for x in st["margin"]),
        "columnGap": f"{st['col_gap']}px",
        "rowGap": f"{st['row_gap']}px",
        "alignItems": st["align_items"],
        "justifyContent": st["justify_content"],
        "top": dim_css(st["inset"][0]),
        "right": dim_css(st["inset"][1]),
        "bottom": dim_css(st["inset"][2]),
        "left": dim_css(st["inset"][3]),
    }
    if st["grid_cols"]:
        d["gridTemplateColumns"] = " ".join(st["grid_cols"])
    if st["grid_rows"]:
        d["gridTemplateRows"] = " ".join(st["grid_rows"])
    return d

def mbt_dim(v):
    if v is None: return "@Taffy.Auto"
    if isinstance(v, str):
        if v.endswith("%"): return f"@Taffy.Percent({float(v[:-1])/100.0:.6f})"
        if v.endswith("px"): return f"@Taffy.Length({float(v[:-2]):.6f})"
        return "@Taffy.Auto"
    return f"@Taffy.Length({float(v):.6f})"

def mbt_track(s):
    if s.endswith("fr"): return f"@Taffy.GridTrackSize::fr({float(s[:-2]):.6f})"
    if s.endswith("px"): return f"@Taffy.GridTrackSize::length({float(s[:-2]):.6f})"
    if s.endswith("%"): return f"@Taffy.GridTrackSize::percent({float(s[:-1])/100.0:.6f})"
    return "@Taffy.GridTrackSize::auto()"

def mbt_style(st):
    disp_m = {"flex": "@Taffy.Flex", "grid": "@Taffy.Grid", "block": "@Taffy.Block", "none": "@Taffy.DisplayNone"}
    dir_m = {"row": "@Taffy.Row", "column": "@Taffy.Column", "row-reverse": "@Taffy.RowReverse", "column-reverse": "@Taffy.ColumnReverse"}
    wrap_m = {"nowrap": "@Taffy.NoWrap", "wrap": "@Taffy.Wrap", "wrap-reverse": "@Taffy.WrapReverse"}
    pos_m = {"static": "@Taffy.Static", "relative": "@Taffy.Relative", "absolute": "@Taffy.Absolute", "fixed": "@Taffy.Fixed"}
    ai_m = {"normal": "@Taffy.Normal", "stretch": "@Taffy.Stretch", "flex-start": "@Taffy.FlexStart", "flex-end": "@Taffy.FlexEnd", "center": "@Taffy.Center"}
    jc_m = {"normal": "@Taffy.Normal", "stretch": "@Taffy.Stretch", "flex-start": "@Taffy.FlexStart", "flex-end": "@Taffy.FlexEnd", "center": "@Taffy.Center", "space-between": "@Taffy.SpaceBetween"}
    pt, pr, pb, pl = st["pad"]
    mt, mr, mb, ml = st["margin"]
    it, ir, ib, il = st["inset"]
    fields = [
        f"display: {disp_m[st['display']]}",
        f"flex_direction: {dir_m[st['flex_dir']]}",
        f"flex_wrap: {wrap_m[st['flex_wrap']]}",
        f"position: {pos_m[st['position']]}",
        f"width: {mbt_dim(st['w'])}",
        f"height: {mbt_dim(st['h'])}",
        f"flex_grow: {float(st['flex_grow']):.6f}",
        f"flex_shrink: {float(st['flex_shrink']):.6f}",
        f"padding: {{ top: {float(pt):.4f}, right: {float(pr):.4f}, bottom: {float(pb):.4f}, left: {float(pl):.4f} }}",
        f"margin: {{ top: {float(mt):.4f}, right: {float(mr):.4f}, bottom: {float(mb):.4f}, left: {float(ml):.4f} }}",
        f"column_gap: {float(st['col_gap']):.4f}",
        f"row_gap: {float(st['row_gap']):.4f}",
        f"align_items: {ai_m[st['align_items']]}",
        f"justify_content: {jc_m[st['justify_content']]}",
        f"inset: {{ top: {mbt_dim(it)}, right: {mbt_dim(ir)}, bottom: {mbt_dim(ib)}, left: {mbt_dim(il)} }}",
    ]
    if st["grid_cols"]:
        fields.append("grid_template_columns: [" + ", ".join(mbt_track(t) for t in st["grid_cols"]) + "]")
    if st["grid_rows"]:
        fields.append("grid_template_rows: [" + ", ".join(mbt_track(t) for t in st["grid_rows"]) + "]")
    return "{ ..@Taffy.LayoutStyle::css_default(), " + ", ".join(fields) + " }"

# 1. Run Chromium oracle for all scenarios & frames
scenes_path = os.path.join(workdir, "mut_scenes.json")
with open(scenes_path, "w") as fp:
    json.dump({"scenarios": SCENARIOS}, fp)

pw_script = os.path.join(workdir, "chromium_mut.mjs")
with open(pw_script, "w") as fp:
    fp.write(f"""import fs from 'node:fs';
import {{ createRequire }} from 'node:module';
const require = createRequire(import.meta.url);
const {{ chromium }} = require({json.dumps(pw_core_dir)});
const data = JSON.parse(fs.readFileSync({json.dumps(scenes_path)}, 'utf8'));

function dimCss(v) {{
  if (v === null || v === undefined) return 'auto';
  if (typeof v === 'string') return v;
  return v + 'px';
}}

function applyStyle(el, st) {{
  el.style.boxSizing = 'border-box';
  el.style.display = st.display;
  el.style.position = st.position;
  el.style.flexDirection = st.flex_dir;
  el.style.flexWrap = st.flex_wrap;
  el.style.flexGrow = String(st.flex_grow);
  el.style.flexShrink = String(st.flex_shrink);
  el.style.width = dimCss(st.w);
  el.style.height = dimCss(st.h);
  el.style.padding = st.pad.map(x => x + 'px').join(' ');
  el.style.margin = st.margin.map(x => x + 'px').join(' ');
  el.style.columnGap = st.col_gap + 'px';
  el.style.rowGap = st.row_gap + 'px';
  el.style.alignItems = st.align_items;
  el.style.justifyContent = st.justify_content;
  el.style.top = dimCss(st.inset[0]);
  el.style.right = dimCss(st.inset[1]);
  el.style.bottom = dimCss(st.inset[2]);
  el.style.left = dimCss(st.inset[3]);
  if (st.grid_cols && st.grid_cols.length) el.style.gridTemplateColumns = st.grid_cols.join(' ');
  if (st.grid_rows && st.grid_rows.length) el.style.gridTemplateRows = st.grid_rows.join(' ');
}}

const browser = await chromium.launch({{
  executablePath: {json.dumps(chrome_bin)},
  headless: true,
  args: ['--no-sandbox', '--disable-gpu', '--hide-scrollbars'],
}});
const page = await browser.newPage({{ viewport: {{ width: 800, height: 600 }} }});
const out = {{}};

for (const sc of data.scenarios) {{
  await page.setViewportSize({{ width: Math.round(sc.vw), height: Math.round(sc.vh) }});
  await page.setContent(`<!doctype html><html><head><style>
    * {{ margin:0; padding:0; box-sizing:border-box; }}
    html, body {{ width:100%; height:100%; margin:0; padding:0; }}
  </style></head><body></body></html>`);
  const frames = await page.evaluate((sc) => {{
    const stylesById = new Map();
    const elsById = new Map();
    function dimCss(v) {{
      if (v === null || v === undefined) return 'auto';
      if (typeof v === 'string') return v;
      return v + 'px';
    }}
    function applyStyle(el, st) {{
      el.style.boxSizing = 'border-box';
      el.style.display = st.display;
      el.style.position = st.position;
      el.style.flexDirection = st.flex_dir;
      el.style.flexWrap = st.flex_wrap;
      el.style.flexGrow = String(st.flex_grow);
      el.style.flexShrink = String(st.flex_shrink);
      el.style.width = dimCss(st.w);
      el.style.height = dimCss(st.h);
      el.style.padding = st.pad.map(x => x + 'px').join(' ');
      el.style.margin = st.margin.map(x => x + 'px').join(' ');
      el.style.columnGap = st.col_gap + 'px';
      el.style.rowGap = st.row_gap + 'px';
      el.style.alignItems = st.align_items;
      el.style.justifyContent = st.justify_content;
      el.style.top = dimCss(st.inset[0]);
      el.style.right = dimCss(st.inset[1]);
      el.style.bottom = dimCss(st.inset[2]);
      el.style.left = dimCss(st.inset[3]);
      if (st.grid_cols && st.grid_cols.length) el.style.gridTemplateColumns = st.grid_cols.join(' ');
      if (st.grid_rows && st.grid_rows.length) el.style.gridTemplateRows = st.grid_rows.join(' ');
    }}
    function buildEl(nd) {{
      const el = document.createElement('div');
      el.setAttribute('data-id', nd.id);
      const st = Object.assign({{}}, nd.style);
      stylesById.set(nd.id, st);
      elsById.set(nd.id, el);
      applyStyle(el, st);
      for (const ch of nd.children) el.appendChild(buildEl(ch));
      return el;
    }}
    const rootEl = buildEl(sc.tree);
    document.body.appendChild(rootEl);

    function snapshot() {{
      const boxes = {{}};
      const rootRect = rootEl.getBoundingClientRect();
      for (const el of document.querySelectorAll('[data-id]')) {{
        const id = el.getAttribute('data-id');
        if (getComputedStyle(el).display === 'none') {{
          boxes[id] = [0, 0, 0, 0];
          continue;
        }}
        const r = el.getBoundingClientRect();
        let parent = el.parentElement ? el.parentElement.closest('[data-id]') : null;
        if (parent && getComputedStyle(el).position === 'absolute') {{
          let cb = parent;
          while (cb && cb !== rootEl && getComputedStyle(cb).position === 'static') {{
            cb = cb.parentElement ? cb.parentElement.closest('[data-id]') : rootEl;
          }}
          parent = cb || rootEl;
        }}
        const pr = parent ? parent.getBoundingClientRect() : rootRect;
        const x = parent ? (r.left - pr.left) : 0;
        const y = parent ? (r.top - pr.top) : 0;
        boxes[id] = [x, y, r.width, r.height];
      }}
      return boxes;
    }}

    const result = [snapshot()];
    for (const step of sc.steps) {{
      if (step.op === 'remove') {{
        const p = elsById.get(step.parent);
        const c = elsById.get(step.child);
        if (p && c && c.parentElement === p) p.removeChild(c);
      }} else if (step.op === 'insert') {{
        const p = elsById.get(step.parent);
        const c = buildEl(step.node);
        const ref = p.children[step.index] || null;
        p.insertBefore(c, ref);
      }} else if (step.op === 'reorder') {{
        const p = elsById.get(step.parent);
        const kept = step.children.map(id => elsById.get(id));
        while (p.firstChild) p.removeChild(p.firstChild);
        for (const ch of kept) p.appendChild(ch);
      }} else if (step.op === 'set_style') {{
        const el = elsById.get(step.id);
        const st = Object.assign({{}}, stylesById.get(step.id), step.patch);
        stylesById.set(step.id, st);
        applyStyle(el, st);
      }} else if (step.op === 'resize_root') {{
        const st = Object.assign({{}}, stylesById.get('root'), {{ w: step.w }});
        stylesById.set('root', st);
        applyStyle(rootEl, st);
      }}
      result.push(snapshot());
    }}
    return result;
  }}, sc);
  out[sc.name] = frames;
}}

await browser.close();
console.log(JSON.stringify(out));
""")

print(f"==> Stage 2b: Headless Chromium Dynamic DOM Mutation Parity ({len(SCENARIOS)} multi-step scenarios)")
cr_res = subprocess.run(["node", pw_script], capture_output=True, text=True)
if cr_res.returncode != 0:
    sys.stderr.write(cr_res.stderr + cr_res.stdout)
    sys.exit(1)
cr_data = json.loads(cr_res.stdout)

# 2. Build opraying/taffy runner executing the exact same mutation sequences via incremental relayout
mbt_dir = os.path.join(workdir, "mbt_mut")
os.makedirs(mbt_dir, exist_ok=True)
with open(os.path.join(workdir, "moon.work"), "w") as fp:
    fp.write(f'members = [\n  "{root}",\n  "mbt_mut",\n]\n')
with open(os.path.join(mbt_dir, "moon.mod"), "w") as fp:
    fp.write(f'name = "tmp/mbt_mut"\nversion = "0.1.0"\nimport {{\n  "opraying/taffy@{version}",\n}}\npreferred_target = "native"\nsupported_targets = "native+js"\n')
with open(os.path.join(mbt_dir, "moon.pkg"), "w") as fp:
    fp.write('import {\n  "opraying/taffy/Taffy",\n}\noptions(\n  "is-main": true,\n)\nsupported_targets = "native+js"\n')

def emit_tree_build(nd_obj, lines, style_map):
    style_map[nd_obj["id"]] = dict(nd_obj["style"])
    var = f"n_{nd_obj['id']}"
    if not nd_obj["children"]:
        lines.append(f"  let {var} = tree.new_leaf({mbt_style(nd_obj['style'])})")
    else:
        c_vars = [emit_tree_build(ch, lines, style_map) for ch in nd_obj["children"]]
        lines.append(f"  let {var} = tree.new_with_children({mbt_style(nd_obj['style'])}, [{', '.join(c_vars)}])")
    lines.append(f'  id_map["{nd_obj["id"]}"] = {var}')
    return var

fns = ["""fn css_leaf_measure(
  input : @Taffy.LayoutInput,
  _node : @Taffy.NodeId,
  _context : @Taffy.LeafContext?,
  style : @Taffy.LayoutStyle,
) -> @Taffy.LayoutOutput {
  let parent_w = match input.parent_width {
    Some(_) => input.parent_width
    None => match input.available.width { @Taffy.Definite(v) => Some(v); _ => None }
  }
  let (pb_w, pb_h) = @Taffy.resolve_padding_border_axes(style, parent_w, None)
  if input.sizing_mode == @Taffy.ContentSize {
    let w = match input.known_width { Some(v) => if v < pb_w { pb_w } else { v }; None => pb_w }
    let h = match input.known_height { Some(v) => if v < pb_h { pb_h } else { v }; None => pb_h }
    return @Taffy.LayoutOutput::new(width=w, height=h)
  }
  let parent_h = match input.parent_height {
    Some(_) => input.parent_height
    None => match input.available.height { @Taffy.Definite(v) => Some(v); _ => None }
  }
  let (sw, sh) = @Taffy.style_sized_axes(style, parent_w, parent_h)
  let w0 = match input.known_width { Some(v) => v; None => match sw { Some(v) => v; None => pb_w } }
  let h0 = match input.known_height { Some(v) => v; None => match sh { Some(v) => v; None => pb_h } }
  @Taffy.LayoutOutput::new(width=if w0 < pb_w { pb_w } else { w0 }, height=if h0 < pb_h { pb_h } else { h0 })
}

fn dump_frame(sc : String, frame : Int, tree : @Taffy.LayoutTree, id_map : Map[String, @Taffy.NodeId], live : Array[String]) -> Unit {
  for id in live {
    let nid = id_map[id]
    let b = tree.unrounded_layout(nid)
    println("FRAME " + sc + " " + frame.to_string() + " " + id + " " + b.x.to_string() + " " + b.y.to_string() + " " + b.width.to_string() + " " + b.height.to_string())
  }
}"""]

calls = []
for si, sc in enumerate(SCENARIOS):
    fn_name = f"run_mut_{si}"
    lines = [
        f"fn {fn_name}() -> Unit {{",
        "  let tree = @Taffy.LayoutTree::new()",
        "  let id_map : Map[String, @Taffy.NodeId] = Map([])",
    ]
    style_map = {}
    root_var = emit_tree_build(sc["tree"], lines, style_map)
    # Track live ids per frame matching Chromium's document.querySelectorAll('[data-id]')
    def collect_ids(n):
        out = [n["id"]]
        for c in n["children"]: out.extend(collect_ids(c))
        return out
    live_children = {}
    def index_tree(n):
        live_children[n["id"]] = [c["id"] for c in n["children"]]
        for c in n["children"]: index_tree(c)
    index_tree(sc["tree"])
    def live_walk(nid):
        out = [nid]
        for c in live_children.get(nid, []): out.extend(live_walk(c))
        return out

    vw, vh = float(sc["vw"]), float(sc["vh"])
    has_resize = any(st["op"] == "resize_root" for st in sc["steps"])
    mut_kw = "mut " if has_resize else ""
    lines.append(f"  let {mut_kw}avail = @Taffy.SizeSpace::definite(width={vw:.4f}, height={vh:.4f})")
    lines.append(f"  ignore(tree.compute_layout_with_measure({root_var}, avail, css_leaf_measure))")
    live_0 = ", ".join(json.dumps(x) for x in live_walk("root"))
    lines.append(f'  dump_frame({json.dumps(sc["name"])}, 0, tree, id_map, [{live_0}])')

    for fi, step in enumerate(sc["steps"], start=1):
        op = step["op"]
        if op == "remove":
            p, c = step["parent"], step["child"]
            live_children[p] = [x for x in live_children[p] if x != c]
            lines.append(f'  ignore(tree.remove_child(id_map["{p}"], id_map["{c}"]))')
        elif op == "insert":
            p, idx, new_nd = step["parent"], step["index"], step["node"]
            c_var = emit_tree_build(new_nd, lines, style_map)
            index_tree(new_nd)
            live_children[p].insert(idx, new_nd["id"])
            lines.append(f'  tree.insert_child_at_index(id_map["{p}"], {idx}, {c_var})')
        elif op == "reorder":
            p, chs = step["parent"], step["children"]
            live_children[p] = list(chs)
            arr_s = ", ".join(f'id_map["{c}"]' for c in chs)
            lines.append(f'  tree.set_children(id_map["{p}"], [{arr_s}])')
        elif op == "set_style":
            nid = step["id"]
            style_map[nid] = dict(style_map[nid], **step["patch"])
            lines.append(f'  tree.set_style(id_map["{nid}"], {mbt_style(style_map[nid])})')
        elif op == "resize_root":
            vw = float(step["w"])
            vh = float(step["h"])
            style_map["root"] = dict(style_map["root"], w=step["w"])
            lines.append(f'  tree.set_style({root_var}, {mbt_style(style_map["root"])})')
            lines.append(f"  avail = @Taffy.SizeSpace::definite(width={vw:.4f}, height={vh:.4f})")

        # Incremental boundary relayout + root relayout (matching host runtime!)
        lines.append("  ignore(tree.relayout_boundaries(css_leaf_measure))")
        lines.append(f"  ignore(tree.compute_layout_with_measure({root_var}, avail, css_leaf_measure))")
        live_f = ", ".join(json.dumps(x) for x in live_walk("root"))
        lines.append(f'  dump_frame({json.dumps(sc["name"])}, {fi}, tree, id_map, [{live_f}])')

    lines.append("}")
    fns.append("\n".join(lines))
    calls.append(f"  {fn_name}()")

with open(os.path.join(mbt_dir, "main.mbt"), "w") as fp:
    fp.write("\n\n".join(fns) + "\n\nfn main {\n" + "\n".join(calls) + "\n}\n")

def parse_frames(stdout):
    out = {}
    for line in stdout.splitlines():
        if not line.startswith("FRAME "): continue
        parts = line.split()
        sc, fr, nid = parts[1], int(parts[2]), parts[3]
        vals = [float(x) for x in parts[4:8]]
        out.setdefault(sc, {}).setdefault(fr, {})[nid] = vals
    return out

print("  running opraying/taffy incremental relayout on native & js...")
mbt_nat = subprocess.run(["moon", "run", "mbt_mut", "--target", "native"], cwd=workdir, capture_output=True, text=True)
if mbt_nat.returncode != 0:
    sys.stderr.write(mbt_nat.stderr + mbt_nat.stdout)
    sys.exit(1)
mbt_js = subprocess.run(["moon", "run", "mbt_mut", "--target", "js"], cwd=workdir, capture_output=True, text=True)
if mbt_js.returncode != 0:
    sys.stderr.write(mbt_js.stderr + mbt_js.stdout)
    sys.exit(1)

nat_data = parse_frames(mbt_nat.stdout)
js_data = parse_frames(mbt_js.stdout)

failures = []
max_diff = 0.0
total_frames = 0
total_checks = 0
for sc in SCENARIOS:
    name = sc["name"]
    cr_frames = cr_data[name]
    total_frames += len(cr_frames)
    for fi, cr_boxes in enumerate(cr_frames):
        for target_name, mdata in [("native", nat_data), ("js", js_data)]:
            m_boxes = mdata[name][fi]
            for nid, cvals in sorted(cr_boxes.items()):
                if nid not in m_boxes:
                    failures.append(f"[{target_name}] {name} frame#{fi} missing node '{nid}'")
                    continue
                mvals = m_boxes[nid]
                total_checks += 1
                for idx, fname in enumerate(["x", "y", "w", "h"]):
                    d = abs(cvals[idx] - mvals[idx])
                    if d > max_diff: max_diff = d
                    if d > 0.5:
                        failures.append(f"[{target_name}] {name} frame#{fi} node='{nid}' {fname}: chromium={cvals[idx]:.2f} mbt={mvals[idx]:.2f} diff={d:.2f}")

if failures:
    print(f"Stage 2b FAILED ({len(failures)} mismatches across {len(SCENARIOS)} scenarios / {total_frames} frames):", file=sys.stderr)
    for msg in failures[:80]:
        print("  " + msg, file=sys.stderr)
    sys.exit(1)

print(f"Stage 2b PASS: {len(SCENARIOS)}/{len(SCENARIOS)} Chromium dynamic DOM mutation scenarios ({total_frames} frames, {total_checks} node checks across native+js), max_diff={max_diff:.3f}px (<=0.5px)")
PYEOF
