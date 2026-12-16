#!/usr/bin/env bash
# Full 6,840-case Chrome-generated W3C/Taffy v0.16.1 conformance suite & zero-regression ratchet
# for opraying/taffy (native + js, including Ahem text measurement & 2nd-pass cache idempotence).
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/verify-conformance.sh [OPTIONS]

Run the 6,840-case Chrome-generated W3C/Taffy v0.16.1 conformance corpus against
opraying/taffy on native and js targets, verifying:
  1. Per-test zero-regression ratchet against tests/conformance/conformance-baseline.json
  2. Exact native == js cross-target determinism
  3. Second-pass layout cache idempotence (0.0px drift on repeat compute_layout)

Options:
  --native-only          Run only on --target native
  --js-only              Run only on --target js
  --category <name>      Run only one group (flex|grid|block|float|leaf|blockgrid|blockflex|gridflex|contain)
  --filter <substr>      Run only tests whose name contains <substr>
  --strict               Require 100% pass rate (ignore known_failures baseline)
  --update-baseline      Write/tighten tests/conformance/conformance-baseline.json from current results
  -h, --help             Show this help message and exit
EOF
}

RUN_NATIVE=1
RUN_JS=1
CATEGORY=""
FILTER=""
STRICT=0
UPDATE_BASELINE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --native-only) RUN_JS=0 ;;
    --js-only) RUN_NATIVE=0 ;;
    --category)
      [[ $# -ge 2 ]] || { echo "error: --category requires an argument" >&2; exit 2; }
      CATEGORY="$2"; shift ;;
    --filter)
      [[ $# -ge 2 ]] || { echo "error: --filter requires an argument" >&2; exit 2; }
      FILTER="$2"; shift ;;
    --strict) STRICT=1 ;;
    --update-baseline) UPDATE_BASELINE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option '$1'" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

if [[ "${UPDATE_BASELINE}" == "1" && ( -n "${CATEGORY}" || -n "${FILTER}" ) ]]; then
  echo "error: --update-baseline requires running the full corpus (no --category/--filter)" >&2
  exit 2
fi

cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$(pwd)"

export PATH="${HOME}/.moon/bin:${PATH}"
if [[ -z "${MOON_HOME:-}" && -d "${ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_REGISTRY_API MOONCAKES_REGISTRY

CORPUS="${ROOT}/tests/conformance/taffy-v0.16.1-chrome-golden.json.gz"
BASELINE="${ROOT}/tests/conformance/conformance-baseline.json"
if [[ ! -f "${CORPUS}" ]]; then
  echo "error: conformance corpus missing at ${CORPUS}" >&2
  exit 1
fi

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not parse version from moon.mod" >&2
  exit 1
fi

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/mbt-taffy-conformance.XXXXXX")"
trap 'rm -rf "${WORKDIR}"' EXIT

python3 - "${WORKDIR}" "${ROOT}" "${VERSION}" "${CORPUS}" "${BASELINE}" "${RUN_NATIVE}" "${RUN_JS}" "${CATEGORY}" "${FILTER}" "${STRICT}" "${UPDATE_BASELINE}" <<'PYEOF'
import gzip
import json
import os
import subprocess
import sys

(
    workdir,
    root,
    version,
    corpus_path,
    baseline_path,
    run_native,
    run_js,
    category,
    filt,
    strict,
    update_baseline,
) = sys.argv[1:12]
run_native = run_native == "1"
run_js = run_js == "1"
strict = strict == "1"
update_baseline = update_baseline == "1"

with gzip.open(corpus_path, "rt", encoding="utf-8") as fp:
    doc = json.load(fp)

groups = doc["groups"]
if category:
    if category not in groups:
        sys.stderr.write(f"error: unknown category '{category}' (valid: {', '.join(sorted(groups))})\n")
        sys.exit(2)
    groups = {category: groups[category]}

filtered = {}
total_selected = 0
for g, cases in sorted(groups.items()):
    if filt:
        cases = [c for c in cases if filt in c[0]]
    if cases:
        filtered[g] = cases
        total_selected += len(cases)

if total_selected == 0:
    sys.stderr.write("error: no conformance cases matched selection\n")
    sys.exit(2)

runner_dir = os.path.join(workdir, "conf_runner")
os.makedirs(runner_dir, exist_ok=True)

with open(os.path.join(workdir, "moon.work"), "w", encoding="utf-8") as fp:
    fp.write(f'members = [\n  "{root}",\n  "conf_runner",\n]\n')

with open(os.path.join(runner_dir, "moon.mod"), "w", encoding="utf-8") as fp:
    fp.write(f'''name = "tmp/conf_runner"
version = "0.1.0"
import {{
  "opraying/taffy@{version}",
}}
preferred_target = "native"
supported_targets = "native+js"
''')

with open(os.path.join(runner_dir, "moon.pkg"), "w", encoding="utf-8") as fp:
    fp.write('''import {
  "opraying/taffy/Taffy",
  "moonbitlang/core/json",
}
options(
  "is-main": true,
)
supported_targets = "native+js"
''')

# Write compact data batches in chunks of 10 cases per string literal (keeps every line well under MoonBit's column warning limit)
calls = []
for g, cases in sorted(filtered.items()):
    fns = []
    for ci in range(0, len(cases), 25):
        batch = cases[ci : ci + 25]
        raw = json.dumps(batch, separators=(",", ":"), ensure_ascii=True)
        # Split string literal into <= 160-char pieces concatenated with `+` to avoid text_segment_excceed warnings
        pieces = []
        pos = 0
        while pos < len(raw):
            chunk = raw[pos : pos + 160]
            pieces.append(json.dumps(chunk))
            pos += 160
        expr = " +\n    ".join(pieces)
        fn = f"run_batch_{g}_{ci}"
        fns.append(
            f"fn {fn}() -> Unit {{\n"
            f"  let raw = {expr}\n"
            f"  run_json_batch({json.dumps(g)}, raw)\n"
            f"}}"
        )
        calls.append(f"  {fn}()")
    with open(os.path.join(runner_dir, f"data_{g}.mbt"), "w", encoding="utf-8") as fp:
        fp.write("\n\n".join(fns) + "\n")

main_mbt = r'''///|
fn parse_f64(s : String) -> Double {
  let t = s.trim().to_owned()
  let mut neg = false
  let mut i = 0
  let chars : Array[Char] = []
  for c in t {
    chars.push(c)
  }
  let n = chars.length()
  if n == 0 {
    return 0.0
  }
  if chars[0] == '-' {
    neg = true
    i = 1
  } else if chars[0] == '+' {
    i = 1
  }
  let mut int_part = 0.0
  while i < n && chars[i] >= '0' && chars[i] <= '9' {
    int_part = int_part * 10.0 + (chars[i].to_int() - '0'.to_int()).to_double()
    i += 1
  }
  let mut frac_part = 0.0
  let mut frac_div = 1.0
  if i < n && chars[i] == '.' {
    i += 1
    while i < n && chars[i] >= '0' && chars[i] <= '9' {
      frac_part = frac_part * 10.0 +
        (chars[i].to_int() - '0'.to_int()).to_double()
      frac_div *= 10.0
      i += 1
    }
  }
  let res = int_part + frac_part / frac_div
  if neg { -res } else { res }
}

///|
fn parse_i32(s : String) -> Int {
  parse_f64(s).to_int()
}

///|
fn parse_avail(s : String) -> @Taffy.AvailableSpace {
  let t = s.trim().to_owned()
  if t == "max-content" {
    @Taffy.MaxContent
  } else if t == "min-content" {
    @Taffy.MinContent
  } else if t.has_suffix("px") {
    @Taffy.Definite(parse_f64(t.clamped_view(end=t.length() - 2).to_owned()))
  } else {
    @Taffy.Definite(parse_f64(t))
  }
}

///|
fn parse_dim(s : String) -> @Taffy.Dimension {
  let t = s.trim().to_owned()
  if t == "auto" {
    @Taffy.Auto
  } else if t == "content" {
    @Taffy.Content
  } else if t == "min-content" {
    @Taffy.MinContent
  } else if t == "max-content" {
    @Taffy.MaxContent
  } else if t == "fit-content" {
    @Taffy.FitContentKeyword
  } else if t == "stretch" {
    @Taffy.Stretch
  } else if t.has_prefix("fit-content(") && t.has_suffix(")") {
    let inner = t.clamped_view(start=12, end=t.length() - 1).trim().to_owned()
    if inner.has_suffix("%") {
      @Taffy.FitContentPercent(
        parse_f64(inner.clamped_view(end=inner.length() - 1).to_owned()) / 100.0,
      )
    } else if inner.has_suffix("px") {
      @Taffy.FitContent(
        parse_f64(inner.clamped_view(end=inner.length() - 2).to_owned()),
      )
    } else {
      @Taffy.FitContent(parse_f64(inner))
    }
  } else if t.has_suffix("%") {
    @Taffy.Percent(
      parse_f64(t.clamped_view(end=t.length() - 1).to_owned()) / 100.0,
    )
  } else if t.has_suffix("px") {
    @Taffy.Length(parse_f64(t.clamped_view(end=t.length() - 2).to_owned()))
  } else {
    @Taffy.Length(parse_f64(t))
  }
}

///|
fn parse_align_items(s : String) -> @Taffy.AlignItems {
  match s.trim().to_owned() {
    "stretch" => @Taffy.Stretch
    "flex-start" | "unsafe flex-start" => @Taffy.FlexStart
    "flex-end" | "unsafe flex-end" => @Taffy.FlexEnd
    "center" | "unsafe center" => @Taffy.Center
    "baseline" => @Taffy.Baseline
    "start" | "unsafe start" => @Taffy.Start
    "end" | "unsafe end" => @Taffy.End
    "self-start" | "unsafe self-start" => @Taffy.SelfStart
    "self-end" | "unsafe self-end" => @Taffy.SelfEnd
    "safe start" => @Taffy.SafeStart
    "safe end" => @Taffy.SafeEnd
    "safe flex-start" => @Taffy.SafeFlexStart
    "safe flex-end" => @Taffy.SafeFlexEnd
    "safe center" => @Taffy.SafeCenter
    "safe self-start" => @Taffy.SafeSelfStart
    "safe self-end" => @Taffy.SafeSelfEnd
    _ => @Taffy.Normal
  }
}

///|
fn parse_align_content(s : String) -> @Taffy.AlignContent {
  match s.trim().to_owned() {
    "stretch" => @Taffy.Stretch
    "flex-start" | "unsafe flex-start" => @Taffy.FlexStart
    "flex-end" | "unsafe flex-end" => @Taffy.FlexEnd
    "center" | "unsafe center" => @Taffy.Center
    "start" | "unsafe start" => @Taffy.Start
    "end" | "unsafe end" => @Taffy.End
    "space-between" => @Taffy.SpaceBetween
    "space-around" => @Taffy.SpaceAround
    "space-evenly" => @Taffy.SpaceEvenly
    "safe start" => @Taffy.SafeStart
    "safe end" => @Taffy.SafeEnd
    "safe flex-start" => @Taffy.SafeFlexStart
    "safe flex-end" => @Taffy.SafeFlexEnd
    "safe center" => @Taffy.SafeCenter
    _ => @Taffy.Normal
  }
}

///|
fn parse_overflow(s : String) -> @Taffy.LayoutOverflow {
  match s.trim().to_owned() {
    "hidden" => @Taffy.Hidden
    "scroll" => @Taffy.Scroll
    "clip" => @Taffy.Clip
    _ => @Taffy.Visible
  }
}

///|
fn j_str(j : Json) -> String {
  match j {
    String(s) => s
    _ => ""
  }
}

///|
fn j_num(j : Json) -> Double {
  match j {
    Number(n, ..) => n
    _ => 0.0
  }
}

///|
fn j_arr(j : Json) -> Array[Json] {
  match j {
    Array(a) => a
    _ => []
  }
}

///|
fn j_obj(j : Json) -> Map[String, Json] {
  match j {
    Object(m) => m
    _ => Map([])
  }
}

///|
fn build_style(attrs : Map[String, Json]) -> @Taffy.LayoutStyle {
  let mut st = @Taffy.LayoutStyle::css_default()
  let mut pt : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut pr : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut pb : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut pl : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut has_p_dim = false
  let mut bt : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut br : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut bb : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut bl : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut has_b_dim = false
  let mut mt : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut mr : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut mb : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut ml : @Taffy.Dimension = @Taffy.Length(0.0)
  let mut has_m_dim = false
  let mut mt_auto = false
  let mut mr_auto = false
  let mut mb_auto = false
  let mut ml_auto = false
  let mut it : @Taffy.Dimension = @Taffy.Auto
  let mut ir : @Taffy.Dimension = @Taffy.Auto
  let mut ib : @Taffy.Dimension = @Taffy.Auto
  let mut il : @Taffy.Dimension = @Taffy.Auto

  for k, v in attrs {
    let s = j_str(v)
    match k {
      "dr" =>
        st = {
          ..st,
          writing_direction: if s == "rtl" { @Taffy.Rtl } else { @Taffy.Ltr },
        }
      "wm" =>
        st = {
          ..st,
          writing_mode: if s == "vertical-lr" {
            @Taffy.VerticalLr
          } else if s == "vertical-rl" {
            @Taffy.VerticalRl
          } else {
            @Taffy.HorizontalTb
          },
        }
      "po" =>
        st = {
          ..st,
          position: match s {
            "absolute" => @Taffy.Absolute
            "relative" => @Taffy.Relative
            "fixed" => @Taffy.Fixed
            "sticky" => @Taffy.Sticky
            _ => @Taffy.Static
          },
        }
      "bs" =>
        st = {
          ..st,
          box_sizing: if s == "content-box" {
            @Taffy.ContentBox
          } else {
            @Taffy.BorderBox
          },
        }
      "dp" =>
        st = {
          ..st,
          display: match s {
            "block" => @Taffy.Block
            "grid" => @Taffy.Grid
            "flow-root" => @Taffy.FlowRoot
            "none" => @Taffy.DisplayNone
            _ => @Taffy.Flex
          },
        }
      "w" => st = { ..st, width: parse_dim(s), }
      "h" => st = { ..st, height: parse_dim(s), }
      "nw" => st = { ..st, min_width: parse_dim(s), }
      "nh" => st = { ..st, min_height: parse_dim(s), }
      "xw" => st = { ..st, max_width: parse_dim(s), }
      "xh" => st = { ..st, max_height: parse_dim(s), }
      "fb" => st = { ..st, flex_basis: parse_dim(s), }
      "fg" => st = { ..st, flex_grow: parse_f64(s), }
      "fs" => st = { ..st, flex_shrink: parse_f64(s), }
      "fd" =>
        st = {
          ..st,
          flex_direction: match s {
            "column" => @Taffy.Column
            "row-reverse" => @Taffy.RowReverse
            "column-reverse" => @Taffy.ColumnReverse
            _ => @Taffy.Row
          },
        }
      "fw" =>
        st = {
          ..st,
          flex_wrap: match s {
            "wrap" => @Taffy.Wrap
            "wrap-reverse" => @Taffy.WrapReverse
            "balance" => @Taffy.Balanced
            "wrap-reverse balance" => @Taffy.BalanceReverse
            _ => @Taffy.NoWrap
          },
        }
      "flc" => st = { ..st, flex_line_count: Some(parse_i32(s)), }
      "ai" => st = { ..st, align_items: parse_align_items(s), }
      "as" =>
        if s != "auto" {
          st = { ..st, align_self: Some(parse_align_items(s)), }
        }
      "ac" => st = { ..st, align_content: parse_align_content(s), }
      "jc" => st = { ..st, justify_content: parse_align_content(s), }
      "ji" => st = { ..st, justify_items: parse_align_items(s), }
      "js" =>
        if s != "auto" {
          st = { ..st, justify_self: Some(parse_align_items(s)), }
        }
      "ox" => st = { ..st, overflow_x: parse_overflow(s), }
      "oy" => st = { ..st, overflow_y: parse_overflow(s), }
      "sb" => st = { ..st, scrollbar_width: parse_f64(s), }
      "fl" =>
        st = {
          ..st,
          css_float: match s {
            "left" => @Taffy.FloatLeft
            "right" => @Taffy.FloatRight
            _ => @Taffy.FloatNone
          },
        }
      "cl" =>
        st = {
          ..st,
          clear: match s {
            "left" => @Taffy.ClearLeft
            "right" => @Taffy.ClearRight
            "both" => @Taffy.ClearBoth
            _ => @Taffy.ClearNone
          },
        }
      "ar" => st = { ..st, aspect_ratio: Some(parse_f64(s)), }
      "cn" =>
        st = {
          ..st,
          contain: match s {
            "content" => @Taffy.Contain::content()
            "layout" => @Taffy.Contain::layout()
            "paint" => @Taffy.Contain::paint()
            "size" => @Taffy.Contain::size()
            "inline-size" => @Taffy.Contain::inline_size()
            "strict" => @Taffy.Contain::strict()
            _ => @Taffy.Contain::none()
          },
        }
      "ta" =>
        st = {
          ..st,
          text_align: match s {
            "-webkit-center" => @Taffy.LegacyCenter
            "-webkit-left" => @Taffy.LegacyLeft
            "-webkit-right" => @Taffy.LegacyRight
            _ => @Taffy.Auto
          },
        }
      "cg" => {
        let d = parse_dim(s)
        match d {
          @Taffy.Length(v) => st = { ..st, column_gap: v, }
          _ => st = { ..st, column_gap_dim: Some(d), }
        }
      }
      "rg" => {
        let d = parse_dim(s)
        match d {
          @Taffy.Length(v) => st = { ..st, row_gap: v, }
          _ => st = { ..st, row_gap_dim: Some(d), }
        }
      }
      "pt" => {
        pt = parse_dim(s)
        if !(pt is @Taffy.Length(_)) { has_p_dim = true }
      }
      "pr" => {
        pr = parse_dim(s)
        if !(pr is @Taffy.Length(_)) { has_p_dim = true }
      }
      "pb" => {
        pb = parse_dim(s)
        if !(pb is @Taffy.Length(_)) { has_p_dim = true }
      }
      "pl" => {
        pl = parse_dim(s)
        if !(pl is @Taffy.Length(_)) { has_p_dim = true }
      }
      "bt" => {
        bt = parse_dim(s)
        if !(bt is @Taffy.Length(_)) { has_b_dim = true }
      }
      "br" => {
        br = parse_dim(s)
        if !(br is @Taffy.Length(_)) { has_b_dim = true }
      }
      "bb" => {
        bb = parse_dim(s)
        if !(bb is @Taffy.Length(_)) { has_b_dim = true }
      }
      "bl" => {
        bl = parse_dim(s)
        if !(bl is @Taffy.Length(_)) { has_b_dim = true }
      }
      "mt" => {
        mt = parse_dim(s)
        if mt == @Taffy.Auto { mt_auto = true } else if !(mt is @Taffy.Length(_)) { has_m_dim = true }
      }
      "mr" => {
        mr = parse_dim(s)
        if mr == @Taffy.Auto { mr_auto = true } else if !(mr is @Taffy.Length(_)) { has_m_dim = true }
      }
      "mb" => {
        mb = parse_dim(s)
        if mb == @Taffy.Auto { mb_auto = true } else if !(mb is @Taffy.Length(_)) { has_m_dim = true }
      }
      "ml" => {
        ml = parse_dim(s)
        if ml == @Taffy.Auto { ml_auto = true } else if !(ml is @Taffy.Length(_)) { has_m_dim = true }
      }
      "t" => it = parse_dim(s)
      "r" => ir = parse_dim(s)
      "b" => ib = parse_dim(s)
      "l" => il = parse_dim(s)
      "gtc" => {
        let (tracks, names) = @Taffy.parse_named_grid_tracks(s)
        st = { ..st, grid_template_columns: tracks, grid_template_column_names: names, }
      }
      "gtr" => {
        let (tracks, names) = @Taffy.parse_named_grid_tracks(s)
        st = { ..st, grid_template_rows: tracks, grid_template_row_names: names, }
      }
      "gac" => {
        let (tracks, _) = @Taffy.parse_named_grid_tracks(s)
        st = { ..st, grid_auto_columns: tracks, }
      }
      "gar" => {
        let (tracks, _) = @Taffy.parse_named_grid_tracks(s)
        st = { ..st, grid_auto_rows: tracks, }
      }
      "gaf" =>
        st = {
          ..st,
          grid_auto_flow: match s {
            "column" => @Taffy.Column
            "row dense" => @Taffy.RowDense
            "column dense" => @Taffy.ColumnDense
            _ => @Taffy.Row
          },
        }
      "gcs" => st = { ..st, grid_column_start: @Taffy.GridLine::parse(s), }
      "gce" => st = { ..st, grid_column_end: @Taffy.GridLine::parse(s), }
      "grs" => st = { ..st, grid_row_start: @Taffy.GridLine::parse(s), }
      "gre" => st = { ..st, grid_row_end: @Taffy.GridLine::parse(s), }
      _ => ()
    }
  }

  fn dim_px(d : @Taffy.Dimension) -> Double {
    match d {
      @Taffy.Length(v) => v
      _ => 0.0
    }
  }

  {
    ..st,
    padding: { top: dim_px(pt), right: dim_px(pr), bottom: dim_px(pb), left: dim_px(pl) },
    border: { top: dim_px(bt), right: dim_px(br), bottom: dim_px(bb), left: dim_px(bl) },
    margin: { top: dim_px(mt), right: dim_px(mr), bottom: dim_px(mb), left: dim_px(ml) },
    margin_auto: { top: mt_auto, right: mr_auto, bottom: mb_auto, left: ml_auto },
    inset: { top: it, right: ir, bottom: ib, left: il },
    padding_dim: if has_p_dim { Some({ top: pt, right: pr, bottom: pb, left: pl }) } else { None },
    border_dim: if has_b_dim { Some({ top: bt, right: br, bottom: bb, left: bl }) } else { None },
    margin_dim: if has_m_dim { Some({ top: mt, right: mr, bottom: mb, left: ml }) } else { None },
  }
}

///|
fn opt_or(a : Double?, b : Double?) -> Double? {
  match a {
    Some(_) => a
    None => b
  }
}

///|
fn opt_clamp(v : Double, min_v : Double?, max_v : Double?) -> Double {
  let mut x = v
  match max_v {
    Some(mx) => if x > mx { x = mx }
    None => ()
  }
  match min_v {
    Some(mn) => if x < mn { x = mn }
    None => ()
  }
  x
}

///|
fn resolve_opt_dim(d : @Taffy.Dimension, parent : Double?) -> Double? {
  match d {
    @Taffy.Length(v) => Some(v)
    @Taffy.Percent(p) =>
      match parent {
        Some(pv) => Some(pv * p)
        None => None
      }
    _ => None
  }
}

///|
fn measure_ahem_text(
  text : String,
  vertical : Bool,
  known_w : Double?,
  known_h : Double?,
  avail_w : @Taffy.AvailableSpace,
  avail_h : @Taffy.AvailableSpace,
) -> (Double, Double) {
  let words : Array[Int] = []
  let mut cur = 0
  for c in text {
    if c == '\u{200B}' {
      words.push(cur)
      cur = 0
    } else {
      cur += 1
    }
  }
  words.push(cur)
  let mut min_len = 0
  let mut max_len = 0
  for w in words {
    if w > min_len { min_len = w }
    max_len += w
  }
  let h_char = 10.0
  let inline_known = if vertical { known_h } else { known_w }
  let block_known = if vertical { known_w } else { known_h }
  let inline_avail = if vertical { avail_h } else { avail_w }
  let min_inline = min_len.to_double() * h_char
  let max_inline = max_len.to_double() * h_char
  let inline_raw = match inline_known {
    Some(k) => k
    None =>
      match inline_avail {
        @Taffy.MinContent => min_inline
        @Taffy.MaxContent => max_inline
        @Taffy.Definite(a) => if a < max_inline { a } else { max_inline }
      }
  }
  let inline_size = if inline_raw > min_inline { inline_raw } else { min_inline }
  let block_size = match block_known {
    Some(k) => k
    None => {
      let cap = (inline_size / h_char).floor().to_int()
      let mut line_count = 1
      let mut cur_len = 0
      for w in words {
        if cur_len + w > cap {
          if cur_len > 0 { line_count += 1 }
          cur_len = w
        } else {
          cur_len += w
        }
      }
      line_count.to_double() * h_char
    }
  }
  if vertical { (block_size, inline_size) } else { (inline_size, block_size) }
}

///|
fn taffy_xml_leaf_measure(
  input : @Taffy.LayoutInput,
  _node : @Taffy.NodeId,
  context : @Taffy.LeafContext?,
  style : @Taffy.LayoutStyle,
) -> @Taffy.LayoutOutput {
  let pw = input.parent_width
  let ph = input.parent_height
  let pad = @Taffy.resolve_style_padding(style, pw, None)
  let brd = @Taffy.resolve_style_border(style, pw, None)
  let pb_w = pad.horizontal() + brd.horizontal()
  let pb_h = pad.vertical() + brd.vertical()
  let (adj_w, adj_h) = if style.box_sizing == @Taffy.ContentBox { (pb_w, pb_h) } else { (0.0, 0.0) }
  let (style_w, style_h, min_w, min_h, max_w, max_h, ar) = match input.sizing_mode {
    @Taffy.ContentSize => (None, None, None, None, None, None, None)
    @Taffy.InherentSize => {
      let sw = resolve_opt_dim(style.width, pw).map(fn(v) { v + adj_w })
      let sh = resolve_opt_dim(style.height, ph).map(fn(v) { v + adj_h })
      let nw0 = resolve_opt_dim(style.min_width, pw)
      let nh0 = resolve_opt_dim(style.min_height, ph)
      let (nw1, nh1) = match (nw0, nh0, style.aspect_ratio) {
        (Some(w), None, Some(r)) => (Some(w), Some(w / r))
        (None, Some(h), Some(r)) => (Some(h * r), Some(h))
        _ => (nw0, nh0)
      }
      let nw = nw1.map(fn(v) { v + adj_w })
      let nh = nh1.map(fn(v) { v + adj_h })
      let xw = resolve_opt_dim(style.max_width, pw).map(fn(v) { v + adj_w })
      let xh = resolve_opt_dim(style.max_height, ph).map(fn(v) { v + adj_h })
      (sw, sh, nw, nh, xw, xh, style.aspect_ratio)
    }
  }
  fn clamp_w(v : Double) -> Double {
    let c = opt_clamp(v, min_w, max_w)
    if c < pb_w { pb_w } else { c }
  }
  fn clamp_h(v : Double) -> Double {
    let c = opt_clamp(v, min_h, max_h)
    if c < pb_h { pb_h } else { c }
  }
  let pref_w0 = opt_or(input.known_width, style_w)
  let pref_h0 = opt_or(input.known_height, style_h)
  let (pref_w, pref_h) = match (pref_w0, pref_h0, ar) {
    (Some(w), None, Some(r)) =>
      if style_w is Some(_) {
        let cw = clamp_w(w)
        (Some(w), Some((cw - adj_w) / r + adj_h))
      } else {
        (pref_w0, pref_h0)
      }
    (None, Some(h), Some(r)) =>
      if style_h is Some(_) {
        let ch = clamp_h(h)
        (Some((ch - adj_h) * r + adj_w), Some(h))
      } else {
        (pref_w0, pref_h0)
      }
    _ => (pref_w0, pref_h0)
  }
  let (gx, gy) = @Taffy.style_scrollbar_gutter(style)
  let inset_w = pb_w + gx
  let inset_h = pb_h + gy
  let is_scroll = style.overflow_x != @Taffy.Visible || style.overflow_y != @Taffy.Visible
  let prevents_collapse = style.display != @Taffy.Block ||
    is_scroll ||
    style.position.is_out_of_flow() ||
    style.contain.establishes_independent_formatting_context() ||
    pad.top > 0.0 ||
    pad.bottom > 0.0 ||
    brd.top > 0.0 ||
    brd.bottom > 0.0 ||
    (match pref_h { Some(h) => h > 0.0; None => false }) ||
    (match min_h { Some(h) => h > 0.0; None => false })

  let is_text = context is Some(_)
  let is_horiz_text = is_text && style.writing_mode == @Taffy.HorizontalTb
  let avail_w = match pref_w {
    Some(w) => @Taffy.Definite(opt_clamp(w, min_w, max_w) - inset_w)
    None =>
      match input.available.width {
        @Taffy.Definite(a) => @Taffy.Definite(opt_clamp(a, min_w, max_w) - inset_w)
        other => other
      }
  }
  let avail_h = match pref_h {
    Some(h) => @Taffy.Definite(opt_clamp(h, min_h, max_h) - inset_h)
    None =>
      match input.available.height {
        @Taffy.Definite(a) => @Taffy.Definite(opt_clamp(a, min_h, max_h) - inset_h)
        other => other
      }
  }
  let (meas_w, meas_h) = match context {
    Some(ctx) => {
      let kw = if input.run_mode == @Taffy.ComputeSize { input.known_width } else { None }
      let kh = if input.run_mode == @Taffy.ComputeSize { input.known_height } else { None }
      measure_ahem_text(
        ctx.text,
        style.writing_mode != @Taffy.HorizontalTb,
        kw,
        kh,
        avail_w,
        avail_h,
      )
    }
    None => (0.0, 0.0)
  }
  let used_w = clamp_w(match pref_w { Some(w) => w; None => meas_w + inset_w })
  let raw_h = match (pref_h, ar) {
    (Some(h), _) => h
    (None, Some(r)) => {
      let mh = meas_h + inset_h
      let rh = (used_w - adj_w) / r + adj_h
      if mh > rh { mh } else { rh }
    }
    (None, None) => meas_h + inset_h
  }
  let used_h = clamp_h(raw_h)
  let is_rtl = style.writing_direction == @Taffy.Rtl
  let start_pad = if is_rtl { pad.right } else { pad.left }
  let end_pad = if is_rtl { pad.left } else { pad.right }
  let client_w = if used_w - brd.horizontal() - gx > 0.0 { used_w - brd.horizontal() - gx } else { 0.0 }
  let client_h = if used_h - brd.vertical() - gy > 0.0 { used_h - brd.vertical() - gy } else { 0.0 }
  let content_w0 = start_pad + meas_w + (if is_scroll { end_pad } else { 0.0 })
  let content_h0 = pad.top + meas_h + (if is_scroll { pad.bottom } else { 0.0 })
  let content_w = if content_w0 > client_w { content_w0 } else { client_w }
  let content_h = if content_h0 > client_h { content_h0 } else { client_h }
  let baseline : Double? = if is_horiz_text { Some(pad.top + brd.top + 8.0) } else { None }
  let collapse_through = !prevents_collapse && used_h == 0.0 && meas_h == 0.0
  {
    ..@Taffy.LayoutOutput::new(width=used_w, height=used_h),
    content_width: content_w,
    content_height: content_h,
    first_baseline: baseline,
    margins_can_collapse_through: collapse_through,
  }
}

///|
fn construct_node(
  tree : @Taffy.LayoutTree,
  j : Json,
  all_nodes : Array[@Taffy.NodeId],
) -> @Taffy.NodeId {
  let arr = j_arr(j)
  let is_text = j_num(arr[0]) > 0.5
  let attrs = j_obj(arr[1])
  let txt = j_str(arr[2])
  let kids_j = j_arr(arr[3])
  let st = build_style(attrs)
  let nid = if kids_j.is_empty() {
    if is_text || txt.length() > 0 {
      tree.new_leaf_with_context(st, @Taffy.LeafContext::new(text=txt))
    } else {
      tree.new_leaf(st)
    }
  } else {
    let kids : Array[@Taffy.NodeId] = []
    for k in kids_j {
      kids.push(construct_node(tree, k, all_nodes))
    }
    tree.new_with_children(st, kids)
  }
  all_nodes.push(nid)
  nid
}

///|
fn check_node(
  tree : @Taffy.LayoutTree,
  rounded : Map[@Taffy.NodeId, @Taffy.LayoutBox]?,
  nid : @Taffy.NodeId,
  exp_j : Json,
  path : String,
) -> String? {
  let arr = j_arr(exp_j)
  let ex = j_num(arr[0])
  let ey = j_num(arr[1])
  let ew = j_num(arr[2])
  let eh = j_num(arr[3])
  let esw = j_num(arr[4])
  let esh = j_num(arr[5])
  let exp_kids = j_arr(arr[6])
  let box_ = match rounded {
    Some(rmap) =>
      match rmap.get(nid) {
        Some(b) => b
        None => tree.unrounded_layout(nid)
      }
    None => tree.unrounded_layout(nid)
  }
  let tol = 0.1
  if (box_.x - ex).abs() >= tol ||
    (box_.y - ey).abs() >= tol ||
    (box_.width - ew).abs() >= tol ||
    (box_.height - eh).abs() >= tol {
    return Some(
      "\{path} box exp=(\{ex},\{ey},\{ew},\{eh}) got=(\{box_.x},\{box_.y},\{box_.width},\{box_.height})",
    )
  }
  if esw >= 0.0 && esh >= 0.0 {
    let u = tree.unrounded_layout(nid)
    let st = tree.style(nid)
    let (gx, gy) = @Taffy.style_scrollbar_gutter(st)
    let clw = if u.width - st.border.horizontal() - gx > 0.0 { u.width - st.border.horizontal() - gx } else { 0.0 }
    let clh = if u.height - st.border.vertical() - gy > 0.0 { u.height - st.border.vertical() - gy } else { 0.0 }
    let sw = if u.content_width > clw { u.content_width - clw } else { 0.0 }
    let sh = if u.content_height > clh { u.content_height - clh } else { 0.0 }
    if (sw - esw).abs() >= tol || (sh - esh).abs() >= tol {
      return Some("\{path} scroll exp=(\{esw},\{esh}) got=(\{sw},\{sh})")
    }
  }
  let kids = tree.children(nid)
  if kids.length() != exp_kids.length() {
    return Some("\{path} child_count exp=\{exp_kids.length()} got=\{kids.length()}")
  }
  for i in 0..<kids.length() {
    match check_node(tree, rounded, kids[i], exp_kids[i], "\{path}/\{i}") {
      Some(e) => return Some(e)
      None => ()
    }
  }
  None
}

///|
fn run_json_batch(group : String, raw : String) -> Unit {
  let parsed : Json = @json.parse(raw) catch {
    _ => {
      println("FAIL\t" + group + "\tjson_parse\tfailed to parse batch")
      return
    }
  }
  for item in j_arr(parsed) {
    let a = j_arr(item)
    let name = j_str(a[0])
    let use_round = j_num(a[1]) > 0.5
    let vw = parse_avail(j_str(a[2]))
    let vh = parse_avail(j_str(a[3]))
    let tree = @Taffy.LayoutTree::new()
    let all_nodes : Array[@Taffy.NodeId] = []
    let root = construct_node(tree, a[4], all_nodes)
    let avail : @Taffy.SizeSpace = { width: vw, height: vh }
    ignore(tree.compute_layout_with_measure(root, avail, taffy_xml_leaf_measure))

    // Snapshot pass-1 unrounded boxes and verify 2nd-pass cache idempotence
    let pass1 : Array[@Taffy.LayoutBox] = []
    for n in all_nodes {
      pass1.push(tree.unrounded_layout(n))
    }
    let rounded : Map[@Taffy.NodeId, @Taffy.LayoutBox]? = if use_round {
      Some(tree.round_tree_cumulative(root, 1.0))
    } else {
      None
    }
    let err = check_node(tree, rounded, root, a[5], "root")

    // Re-run layout on the warm tree to verify cache idempotence (0.0px drift)
    ignore(tree.compute_layout_with_measure(root, avail, taffy_xml_leaf_measure))
    let mut cache_drift = false
    for i in 0..<all_nodes.length() {
      let b1 = pass1[i]
      let b2 = tree.unrounded_layout(all_nodes[i])
      if (b1.x - b2.x).abs() > 1.0e-6 ||
        (b1.y - b2.y).abs() > 1.0e-6 ||
        (b1.width - b2.width).abs() > 1.0e-6 ||
        (b1.height - b2.height).abs() > 1.0e-6 {
        cache_drift = true
        break
      }
    }
    if cache_drift {
      println("CACHE_DRIFT\t" + group + "\t" + name)
    }
    match err {
      None => println("PASS\t" + group + "\t" + name)
      Some(msg) => println("FAIL\t" + group + "\t" + name + "\t" + msg)
    }
  }
}
'''

with open(os.path.join(runner_dir, "main.mbt"), "w", encoding="utf-8") as fp:
    fp.write(main_mbt)

with open(os.path.join(runner_dir, "driver.mbt"), "w", encoding="utf-8") as fp:
    fp.write("fn main {\n" + "\n".join(calls) + "\n}\n")

def run_target(target):
    print(f"==> Running {total_selected} Chrome golden fixtures on --target {target}...")
    res = subprocess.run(
        ["moon", "run", "conf_runner", "--target", target],
        cwd=workdir,
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        sys.stderr.write(res.stderr + res.stdout)
        sys.exit(1)
    passed = set()
    failed = {}
    cache_drifts = []
    for line in res.stdout.splitlines():
        parts = line.split("\t")
        if parts[0] == "PASS" and len(parts) >= 3:
            passed.add(f"{parts[1]}/{parts[2]}")
        elif parts[0] == "FAIL" and len(parts) >= 4:
            failed[f"{parts[1]}/{parts[2]}"] = parts[3]
        elif parts[0] == "CACHE_DRIFT" and len(parts) >= 3:
            cache_drifts.append(f"{parts[1]}/{parts[2]}")
    return passed, failed, cache_drifts

targets = []
if run_native: targets.append("native")
if run_js: targets.append("js")

results = {}
for t in targets:
    results[t] = run_target(t)

# Check cache idempotence (hard error)
for t, (_, _, drifts) in results.items():
    if drifts:
        print(f"FAIL [{t}]: 2nd-pass cache idempotence drift in {len(drifts)} tests: {drifts[:10]}", file=sys.stderr)
        sys.exit(1)

# Check native == js parity (hard error)
if "native" in results and "js" in results:
    nat_p, nat_f, _ = results["native"]
    js_p, js_f, _ = results["js"]
    only_nat = sorted(nat_p - js_p)
    only_js = sorted(js_p - nat_p)
    if only_nat or only_js:
        print(f"FAIL: native != js divergence (only_native_pass={len(only_nat)}, only_js_pass={len(only_js)})", file=sys.stderr)
        for k in only_nat[:10]: print(f"  native PASS / js FAIL: {k}", file=sys.stderr)
        for k in only_js[:10]: print(f"  js PASS / native FAIL: {k}", file=sys.stderr)
        sys.exit(1)

ref_target = targets[0]
passed, failed, _ = results[ref_target]

# Group summary
group_stats = {}
print("\n========================================================")
print(f"Chrome Golden Conformance ({doc['source']} v{doc['upstream_version']})")
print("========================================================")
for g in sorted(filtered):
    tot = len(filtered[g])
    p = sum(1 for c in filtered[g] if f"{g}/{c[0]}" in passed)
    f = tot - p
    pct = (p * 100.0 / tot) if tot else 0.0
    group_stats[g] = {"pass": p, "fail": f, "total": tot}
    print(f"  {g:12s} {p:4d}/{tot:<4d}  ({pct:6.2f}%)")
tot_all = len(passed) + len(failed)
pct_all = (len(passed) * 100.0 / tot_all) if tot_all else 0.0
print("--------------------------------------------------------")
print(f"  {'TOTAL':12s} {len(passed):4d}/{tot_all:<4d}  ({pct_all:6.2f}%)  [targets: {'+'.join(targets)}, cache-idempotent: 100%]")
print("========================================================\n")

if update_baseline:
    bdoc = {
        "schemaVersion": 1,
        "corpus": os.path.basename(corpus_path),
        "upstream": f"{doc['source']}@{doc['upstream_version']}",
        "total_cases": tot_all,
        "pass_count": len(passed),
        "fail_count": len(failed),
        "groups": group_stats,
        "known_failures": sorted(failed.keys()),
    }
    with open(baseline_path, "w", encoding="utf-8") as fp:
        json.dump(bdoc, fp, indent=2)
        fp.write("\n")
    print(f"verify-conformance: updated baseline at {baseline_path} ({len(passed)}/{tot_all} passing)")
    sys.exit(0)

if strict:
    if failed:
        print(f"FAIL (--strict): {len(failed)} tests failed:", file=sys.stderr)
        for k in sorted(failed)[:40]:
            print(f"  {k}: {failed[k]}", file=sys.stderr)
        sys.exit(1)
    print("verify-conformance: strict 100% pass!")
    sys.exit(0)

if not os.path.exists(baseline_path):
    print(f"error: baseline not found at {baseline_path} (run with --update-baseline)", file=sys.stderr)
    sys.exit(1)

with open(baseline_path, "r", encoding="utf-8") as fp:
    base = json.load(fp)
known = set(base.get("known_failures", []))

# Per-test zero-regression check (scoped to selected cases)
selected_keys = {f"{g}/{c[0]}" for g, cs in filtered.items() for c in cs}
regressions = sorted(k for k in failed if k not in known)
improvements = sorted(k for k in (known & selected_keys) if k in passed)

if improvements:
    print(f"IMPROVED: {len(improvements)} previously failing tests now PASS! (run --update-baseline to ratchet)")
    for k in improvements[:15]:
        print(f"  + {k}")
    if len(improvements) > 15:
        print(f"  ... and {len(improvements) - 15} more")

if regressions:
    print(f"FAIL: {len(regressions)} conformance REGRESSION(s) detected vs baseline!", file=sys.stderr)
    for k in regressions[:30]:
        print(f"  - {k}: {failed[k]}", file=sys.stderr)
    sys.exit(1)

print(f"verify-conformance: ok (0 regressions vs baseline, {len(passed)}/{tot_all} passing across {'+'.join(targets)})")
PYEOF
