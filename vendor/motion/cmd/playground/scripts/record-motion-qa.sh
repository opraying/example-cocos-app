#!/usr/bin/env bash
set -euo pipefail

# Runs from cmd/playground inside the shared workspace (the module is a
# workspace member; see cmd/playground/README.md).
PLAYGROUND_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "${PLAYGROUND_DIR}/../.." && pwd)"
# shellcheck source=/dev/null
source "${MBT_WORKSPACE_ENV:-${HOME}/.cache/mbt/workspaces/core/env.sh}"
cd "${PLAYGROUND_DIR}"
BUILD_ROOT="${HOLT_MOON_TARGET:?HOLT_MOON_TARGET unset: source the workspace env.sh}"

OUT_ROOT="${1:-${REPO_ROOT}/scratchpad/motion-qa}"
DEMO_DIR="${OUT_ROOT}/demo"
SC_DIR="${OUT_ROOT}/showcase"
NB_DIR="${OUT_ROOT}/notebook"

rm -rf "${DEMO_DIR}/frames" "${SC_DIR}/frames" "${NB_DIR}/frames"
mkdir -p "${DEMO_DIR}/frames" "${SC_DIR}/frames" "${NB_DIR}/frames"

echo "=== [QA 1/5] Recording Motion Showcase Studio (920x640 @ 60fps, presentation_layer) ==="
MBT_TARGET=macos moon run --release --target native motion_demo -- --record-showcase "${SC_DIR}"

echo "=== [QA 2/5] Recording Kestrel Travel Notebook (1180x760 @ 60fps, presentation_layer) ==="
MBT_TARGET=macos moon run --release --target native motion_demo -- --record-notebook "${NB_DIR}"

echo "=== [QA 3/5] Recording Motion Demo (460x540 @ 60fps, presentation_layer) ==="
MBT_TARGET=macos moon run --release --target native motion_demo -- --record-motion "${DEMO_DIR}"

echo "=== [QA 4/5] Encoding 60fps MP4 & WebP via ffmpeg ==="
ffmpeg -y -loglevel error -framerate 60 -i "${SC_DIR}/frames/frame_%04d.png" \
  -c:v libx264 -pix_fmt yuv420p -movflags +faststart "${OUT_ROOT}/showcase-60fps.mp4"
ffmpeg -y -loglevel error -framerate 60 -i "${SC_DIR}/frames/frame_%04d.png" \
  -vcodec libwebp -loop 0 -lossless 0 -q:v 80 "${OUT_ROOT}/showcase-60fps.webp"

ffmpeg -y -loglevel error -framerate 60 -i "${NB_DIR}/frames/frame_%04d.png" \
  -c:v libx264 -pix_fmt yuv420p -movflags +faststart "${OUT_ROOT}/notebook-60fps.mp4"
ffmpeg -y -loglevel error -framerate 60 -i "${NB_DIR}/frames/frame_%04d.png" \
  -vcodec libwebp -loop 0 -lossless 0 -q:v 80 "${OUT_ROOT}/notebook-60fps.webp"

ffmpeg -y -loglevel error -framerate 60 -i "${DEMO_DIR}/frames/frame_%04d.png" \
  -c:v libx264 -pix_fmt yuv420p -movflags +faststart "${OUT_ROOT}/motion-demo-60fps.mp4"
ffmpeg -y -loglevel error -framerate 60 -i "${DEMO_DIR}/frames/frame_%04d.png" \
  -vcodec libwebp -loop 0 -lossless 0 -q:v 80 "${OUT_ROOT}/motion-demo-60fps.webp"

echo "=== [QA 5/5] Building labeled 3x2 keyframe strips & running pixel-diff QA ==="
python3 - "${OUT_ROOT}" "${SC_DIR}" "${NB_DIR}" "${DEMO_DIR}" <<'PY'
import os
import sys
from PIL import Image, ImageChops, ImageDraw, ImageStat

out_root, sc_dir, nb_dir, demo_dir = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

def make_strip_and_check(name, items, out_path):
    imgs = []
    for path, label in items:
        if not os.path.isfile(path) or os.path.getsize(path) == 0:
            sys.exit(f"PIXEL QA FAIL [{name}]: missing or empty keyframe {path}")
        im = Image.open(path).convert("RGB")
        stat = ImageStat.Stat(im)
        max_std = max(stat.stddev)
        if max_std < 2.0:
            sys.exit(f"PIXEL QA FAIL [{name}]: {path} appears blank (max_std={max_std:.2f})")
        imgs.append((im, label, path))

    diffs = []
    for i in range(1, len(imgs)):
        diff = ImageChops.difference(imgs[i - 1][0], imgs[i][0])
        rms = sum(ImageStat.Stat(diff).rms) / 3.0
        diffs.append((f"{imgs[i-1][1]} -> {imgs[i][1]}", rms))
        if rms < 0.25:
            sys.exit(f"PIXEL QA FAIL [{name}]: adjacent keyframes nearly identical ({imgs[i-1][1]} -> {imgs[i][1]}, rms={rms:.4f})")

    thumb_w = min(imgs[0][0].width, 720)
    scale = thumb_w / imgs[0][0].width
    thumb_h = int(round(imgs[0][0].height * scale))
    header_h = 34
    pad = 16
    cols, rows = 3, 2
    canvas_w = cols * thumb_w + (cols + 1) * pad
    canvas_h = rows * (thumb_h + header_h) + (rows + 1) * pad
    canvas = Image.new("RGB", (canvas_w, canvas_h), (235, 237, 240))
    draw = ImageDraw.Draw(canvas)

    for idx, (im, label, _) in enumerate(imgs):
        r, c = divmod(idx, cols)
        x = pad + c * (thumb_w + pad)
        y = pad + r * (thumb_h + header_h + pad)
        draw.rectangle([x, y, x + thumb_w, y + header_h], fill=(30, 41, 59))
        draw.text((x + 10, y + 10), label, fill=(248, 250, 252))
        resized = im.resize((thumb_w, thumb_h), Image.Resampling.LANCZOS)
        canvas.paste(resized, (x, y + header_h))

    canvas.save(out_path)
    print(f"[pixel-qa] {name} PASS -> {out_path} ({canvas_w}x{canvas_h})")
    for desc, rms in diffs:
        print(f"  diff {desc}: rms={rms:.2f}")

sc_kfs = [
    (os.path.join(sc_dir, "sc_01_initial.png"), "1. Controls & Inspector (t=0.00s)"),
    (os.path.join(sc_dir, "sc_02_inspector_mid.png"), "2. Inspector Spring Mid (t=0.40s)"),
    (os.path.join(sc_dir, "sc_03_list_add_mid.png"), "3. List Pop Insert Mid (t=1.98s)"),
    (os.path.join(sc_dir, "sc_04_list_flip_mid.png"), "4. Retire + Sibling FLIP (t=2.48s)"),
    (os.path.join(sc_dir, "sc_05_sheet_toast_mid.png"), "5. Sheet + Toast Slide (t=3.85s)"),
    (os.path.join(sc_dir, "sc_06_settled.png"), "6. Dismissed & Settled (t=4.80s)"),
]
nb_kfs = [
    (os.path.join(nb_dir, "nb_01_initial.png"), "1. Initial 3-Pane (t=0.00s)"),
    (os.path.join(nb_dir, "nb_02_select_doc_mid.png"), "2. SelectDoc Visual Mid (t=0.30s)"),
    (os.path.join(nb_dir, "nb_03_section_pill_mid.png"), "3. Section Pill Slide Mid (t=0.77s)"),
    (os.path.join(nb_dir, "nb_04_toast_enter_mid.png"), "4. Reader Toast Enter Mid (t=1.27s)"),
    (os.path.join(nb_dir, "nb_05_sidebar_flip_mid.png"), "5. Sidebar FLIP Mid (t=1.70s)"),
    (os.path.join(nb_dir, "nb_06_settled.png"), "6. Toast Retired & Tasks (t=2.60s)"),
]
demo_kfs = [
    (os.path.join(demo_dir, "kf_01_initial.png"), "1. Initial (t=0.00s)"),
    (os.path.join(demo_dir, "kf_02_expand_mid.png"), "2. Card FLIP Expand Mid (t=0.30s)"),
    (os.path.join(demo_dir, "kf_03_tab1_mid.png"), "3. Tab1 MatchedGeo Mid (t=0.87s)"),
    (os.path.join(demo_dir, "kf_04_tab2_mid.png"), "4. Tab2 MatchedGeo Mid (t=1.27s)"),
    (os.path.join(demo_dir, "kf_05_banner_enter_mid.png"), "5. Banner Presence Enter (t=1.60s)"),
    (os.path.join(demo_dir, "kf_06_settled.png"), "6. Retired & Settled (t=2.40s)"),
]

make_strip_and_check("showcase-60fps", sc_kfs, os.path.join(out_root, "showcase-strip.png"))
make_strip_and_check("notebook-60fps", nb_kfs, os.path.join(out_root, "notebook-motion-strip.png"))
make_strip_and_check("motion-demo-60fps", demo_kfs, os.path.join(out_root, "motion-demo-strip.png"))
PY

echo "=== [QA] ALL 60FPS RECORDINGS & PIXEL CHECKS PASSED ==="