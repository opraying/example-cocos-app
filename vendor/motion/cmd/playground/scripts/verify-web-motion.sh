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
DIST_DIR="${OUT_ROOT}/web-dist"
SC_DIR="${OUT_ROOT}/web-showcase"
NB_DIR="${OUT_ROOT}/web-notebook"
VIDEO_DIR="${OUT_ROOT}/web-videos"

PW_DIR="${PLAYWRIGHT_CORE_DIR:-${REPO_ROOT}/../mbt-playwright/node_modules/playwright-core}"
if [[ ! -d "${PW_DIR}" ]]; then
  echo "[verify-web-motion] FAIL: playwright-core not found at ${PW_DIR}" >&2
  exit 1
fi

rm -rf "${DIST_DIR}" "${SC_DIR}" "${NB_DIR}" "${VIDEO_DIR}"
mkdir -p "${DIST_DIR}" "${SC_DIR}" "${NB_DIR}" "${VIDEO_DIR}"

echo "=== [Web QA 1/4] Building motion_web_demo (js --release) ==="
MBT_TARGET=js moon build --target js --release motion_web_demo

BUNDLE_SRC="${BUILD_ROOT}/js/release/build/opraying/motion-playground/motion_web_demo/motion_web_demo.js"
if [[ ! -f "${BUNDLE_SRC}" ]]; then
  echo "[verify-web-motion] FAIL: JS bundle not found at ${BUNDLE_SRC}" >&2
  exit 1
fi

cp "${BUNDLE_SRC}" "${DIST_DIR}/motion-web-demo.js"
cp "${PLAYGROUND_DIR}/motion_web_demo/index.html" "${DIST_DIR}/index.html"
echo "[verify-web-motion] Bundled web-dist ($(du -h "${DIST_DIR}/motion-web-demo.js" | awk '{print $1}'))"

echo "=== [Web QA 2/4] Running real Headless Chromium Playwright WAAPI E2E ==="
node - "${PW_DIR}" "${DIST_DIR}" "${SC_DIR}" "${NB_DIR}" "${VIDEO_DIR}" <<'NODE'
const fs = require("fs");
const path = require("path");
const http = require("http");
const os = require("os");

const [pwDir, distDir, scDir, nbDir, videoDir] = process.argv.slice(2);
const { chromium } = require(pwDir);

function listChromiumCandidates() {
  const out = [];
  if (process.env.CHROMIUM_EXECUTABLE && fs.existsSync(process.env.CHROMIUM_EXECUTABLE)) {
    out.push(process.env.CHROMIUM_EXECUTABLE);
  }
  const cacheDir = path.join(os.homedir(), "Library", "Caches", "ms-playwright");
  if (fs.existsSync(cacheDir)) {
    const entries = fs
      .readdirSync(cacheDir)
      .filter((d) => d.startsWith("chromium-"))
      .sort()
      .reverse();
    for (const entry of entries) {
      const base = path.join(cacheDir, entry);
      const candidates = [
        path.join(base, "chrome-mac-arm64", "Google Chrome for Testing.app", "Contents", "MacOS", "Google Chrome for Testing"),
        path.join(base, "chrome-mac", "Google Chrome for Testing.app", "Contents", "MacOS", "Google Chrome for Testing"),
        path.join(base, "chrome-mac-arm64", "Chromium.app", "Contents", "MacOS", "Chromium"),
        path.join(base, "chrome-mac", "Chromium.app", "Contents", "MacOS", "Chromium"),
      ];
      for (const c of candidates) {
        if (fs.existsSync(c)) out.push(c);
      }
    }
  }
  const systemCandidates = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    "/Applications/Google Chrome Canary.app/Contents/MacOS/Google Chrome Canary",
  ];
  for (const c of systemCandidates) {
    if (fs.existsSync(c)) out.push(c);
  }
  out.push(undefined);
  return out;
}

async function launchWorkingChromium() {
  const candidates = listChromiumCandidates();
  let lastErr = null;
  for (const executablePath of candidates) {
    try {
      const browser = await chromium.launch({ headless: true, executablePath });
      console.log(`[web-qa] chromium executable: ${executablePath || "(playwright default)"}`);
      return browser;
    } catch (err) {
      lastErr = err;
      console.warn(`[web-qa] skipping unavailable chromium (${executablePath || "default"}): ${err.message.split("\n")[0]}`);
    }
  }
  throw lastErr || new Error("No working Chromium executable found");
}

function startStaticServer(rootDir) {
  const mime = {
    ".html": "text/html; charset=utf-8",
    ".js": "application/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".png": "image/png",
    ".svg": "image/svg+xml",
  };
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const urlPath = (req.url || "/").split("?")[0];
      if (urlPath === "/favicon.ico") {
        res.writeHead(204);
        res.end();
        return;
      }
      const rel = urlPath === "/" ? "index.html" : urlPath.replace(/^\/+/, "");
      const filePath = path.join(rootDir, rel);
      if (!filePath.startsWith(rootDir) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
        res.writeHead(404);
        res.end("Not Found");
        return;
      }
      const ext = path.extname(filePath);
      res.writeHead(200, { "Content-Type": mime[ext] || "application/octet-stream" });
      fs.createReadStream(filePath).pipe(res);
    });
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({ server, baseUrl: `http://127.0.0.1:${addr.port}` });
    });
  });
}

async function sampleTelemetry(page, state) {
  const info = await page.evaluate(() => {
    const anims = document.getAnimations ? document.getAnimations() : [];
    const qa = window.__motionWebQa;
    return {
      waapiCount: anims.length,
      hasMainThread: qa ? qa.hasActiveMainThreadAnimations() : null,
      stats: qa ? qa.stats() : null,
    };
  });
  if (info.waapiCount > state.peakWaapiAnims) {
    state.peakWaapiAnims = info.waapiCount;
  }
  if (info.hasMainThread !== false) {
    state.mainThreadViolations.push(info.hasMainThread);
  }
  state.lastStats = info.stats;
  return info;
}

async function startFrameRecorder(page, framesDir) {
  fs.mkdirSync(framesDir, { recursive: true });
  const cdp = await page.context().newCDPSession(page);
  let active = true;
  let idx = 0;
  const captureOne = async () => {
    try {
      const { data } = await cdp.send("Page.captureScreenshot", { format: "png" });
      idx += 1;
      const fname = `frame_${String(idx).padStart(4, "0")}.png`;
      fs.writeFileSync(path.join(framesDir, fname), Buffer.from(data, "base64"));
    } catch (_e) {
      // Ignore transient capture errors during page close
    }
  };
  const loopPromise = (async () => {
    while (active) {
      const t0 = Date.now();
      await captureOne();
      const elapsed = Date.now() - t0;
      if (active && elapsed < 33) {
        await new Promise((r) => setTimeout(r, 33 - elapsed));
      }
    }
  })();
  return {
    stop: async () => {
      active = false;
      await loopPromise;
      try {
        await cdp.detach();
      } catch (_e) {}
      return idx;
    },
  };
}

async function runShowcase(browser, baseUrl) {
  const context = await browser.newContext({
    viewport: { width: 980, height: 680 },
    deviceScaleFactor: 2,
  });
  const page = await context.newPage();
  const pageErrors = [];
  const consoleErrors = [];
  page.on("pageerror", (e) => pageErrors.push(String(e)));
  page.on("console", (m) => {
    if (m.type() === "error") consoleErrors.push(m.text());
  });

  const state = { peakWaapiAnims: 0, mainThreadViolations: [], lastStats: null };
  await page.goto(`${baseUrl}/?app=showcase`, { waitUntil: "networkidle" });
  await page.waitForFunction(() => window.__motionWebQa && window.__motionWebQa.ready === true);
  await page.waitForTimeout(180);
  const framesDir = path.join(videoDir, "showcase-frames");
  const recorder = await startFrameRecorder(page, framesDir);
  await sampleTelemetry(page, state);

  // KF 1: Initial Controls & Inspector
  await page.screenshot({ path: path.join(scDir, "sc_01_initial.png") });

  // 1. Expand Inspector Card A
  await page.locator('[data-testid="insp-card-a"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(scDir, "sc_02_inspector_mid.png") });
  await page.waitForTimeout(320);

  // 2. Switch accent color -> Emerald
  await page.locator('[data-testid="accent-swatch-2"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  await page.waitForTimeout(260);

  // 3. Switch Tab -> Dynamic List & FLIP
  await page.locator('[data-testid="studio-tab-1"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  await page.waitForTimeout(300);

  // 4. Add Task
  await page.locator('[data-testid="studio-add-task"]').click();
  await page.waitForTimeout(60);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(scDir, "sc_03_list_add_mid.png") });
  await page.waitForTimeout(320);

  // 5. Remove Task #4 (Done -> retire)
  await page.locator('[data-testid="studio-remove-4"]').click();
  await page.waitForTimeout(60);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(scDir, "sc_04_list_retire_mid.png") });
  await page.locator('[data-testid="studio-task-4"]').waitFor({ state: "detached", timeout: 2500 });

  // 6. Switch Tab -> Sheets & Toasts
  await page.locator('[data-testid="studio-tab-2"]').click();
  await page.waitForTimeout(260);

  // 7. Open Sheet + Push Toast
  await page.locator('[data-testid="studio-sheet-btn"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  await page.locator('[data-testid="studio-push-toast"]').click();
  await page.waitForTimeout(60);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(scDir, "sc_05_sheet_toast_mid.png") });
  await page.waitForTimeout(320);

  // 8. Close Sheet & Dismiss Toast -> settled
  await page.locator('[data-testid="studio-sheet-close"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  await page.locator('[data-testid="studio-dismiss-toast"]').click();
  await page.waitForTimeout(420);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(scDir, "sc_06_settled.png") });

  // 9. Vector Face-A interactions: Switch + Heart Like + Save Badge on Scene 0, then Vector Gallery (Tab 3)
  await page.locator('[data-testid="studio-tab-0"]').click();
  await page.waitForTimeout(260);
  await page.locator('[data-testid="studio-switch"]').click();
  await page.locator('[data-testid="studio-heart"]').click();
  await page.locator('[data-testid="studio-save-btn"]').click();
  await page.waitForTimeout(550);
  await page.screenshot({ path: path.join(path.dirname(scDir), "web-heart-switch.png") });

  await page.locator('[data-testid="studio-tab-3"]').click();
  await page.waitForTimeout(260);
  await page.locator('[data-testid="gal-weather"]').click();
  await page.locator('[data-testid="gal-ring-100"]').click();
  await page.waitForTimeout(600);
  await page.screenshot({ path: path.join(path.dirname(scDir), "web-gallery.png") });

  const frameCount = await recorder.stop();
  await context.close();

  console.log(
    `[web-qa] showcase telemetry: peakWaapiAnims=${state.peakWaapiAnims}, hasActiveMainThreadAnimations=${state.mainThreadViolations.length > 0}, stats=${JSON.stringify(state.lastStats)}, frames=${frameCount}, pageErrors=${pageErrors.length}, consoleErrors=${consoleErrors.length}`
  );

  if (pageErrors.length > 0 || consoleErrors.length > 0) {
    throw new Error(`Showcase browser errors: page=${JSON.stringify(pageErrors)}, console=${JSON.stringify(consoleErrors)}`);
  }
  if (state.mainThreadViolations.length > 0) {
    throw new Error(`Showcase main-thread animation violation: ${JSON.stringify(state.mainThreadViolations)}`);
  }
  if (state.peakWaapiAnims <= 0) {
    throw new Error(`Showcase expected document.getAnimations().length > 0, got peak=${state.peakWaapiAnims}`);
  }
  const st = state.lastStats;
  if (!st || st.frame <= 0 || st.visual <= 0 || st.enter <= 0 || st.retire <= 0) {
    throw new Error(`Showcase stats insufficient (expected frame/visual/enter/retire all > 0): ${JSON.stringify(st)}`);
  }
  return { framesDir, frameCount, state };
}

async function runNotebook(browser, baseUrl) {
  const context = await browser.newContext({
    viewport: { width: 1180, height: 760 },
    deviceScaleFactor: 2,
  });
  const page = await context.newPage();
  const pageErrors = [];
  const consoleErrors = [];
  page.on("pageerror", (e) => pageErrors.push(String(e)));
  page.on("console", (m) => {
    if (m.type() === "error") consoleErrors.push(m.text());
  });

  const state = { peakWaapiAnims: 0, mainThreadViolations: [], lastStats: null };
  await page.goto(`${baseUrl}/?app=notebook`, { waitUntil: "networkidle" });
  await page.waitForFunction(() => window.__motionWebQa && window.__motionWebQa.ready === true);
  await page.waitForTimeout(200);
  const framesDir = path.join(videoDir, "notebook-frames");
  const recorder = await startFrameRecorder(page, framesDir);
  await sampleTelemetry(page, state);

  // KF 1: Initial 3-pane Notebook
  await page.screenshot({ path: path.join(nbDir, "nb_01_initial.png") });

  // 1. Click doc-row-naples
  await page.locator('[data-testid="doc-row-naples"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(nbDir, "nb_02_select_doc.png") });
  await page.waitForTimeout(260);

  // 2. Click sec-All Notes
  await page.locator('[data-testid="sec-All Notes"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(nbDir, "nb_03_all_notes.png") });
  await page.waitForTimeout(260);

  // 3. Click copy-note-btn -> Toast enters
  await page.locator('[data-testid="copy-note-btn"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  const toastVisible = await page.locator('[data-testid="reader-toast"]').count();
  if (toastVisible === 0) {
    throw new Error("Notebook: expected reader-toast to appear after copy-note-btn");
  }
  await page.screenshot({ path: path.join(nbDir, "nb_04_toast_enter.png") });
  await page.waitForTimeout(280);

  // 4. Toggle sidebar -> capture -> reopen sidebar
  await page.locator('[data-testid="sidebar-toggle"]').click();
  await page.waitForTimeout(140);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(nbDir, "nb_05_sidebar_toggle.png") });
  await page.waitForTimeout(240);
  await page.locator('[data-testid="sidebar-toggle"]').click();
  await page.waitForTimeout(260);

  // 5. Click sec-Tasks -> Toast retires and is physically removed from DOM
  await page.locator('[data-testid="sec-Tasks"]').click();
  await page.waitForTimeout(70);
  await sampleTelemetry(page, state);
  await page.locator('[data-testid="reader-toast"]').waitFor({ state: "detached", timeout: 2500 });
  await page.waitForTimeout(120);
  await sampleTelemetry(page, state);
  await page.screenshot({ path: path.join(nbDir, "nb_06_settled.png") });

  const frameCount = await recorder.stop();
  await context.close();

  console.log(
    `[web-qa] notebook telemetry: peakWaapiAnims=${state.peakWaapiAnims}, hasActiveMainThreadAnimations=${state.mainThreadViolations.length > 0}, stats=${JSON.stringify(state.lastStats)}, frames=${frameCount}, pageErrors=${pageErrors.length}, consoleErrors=${consoleErrors.length}`
  );

  if (pageErrors.length > 0 || consoleErrors.length > 0) {
    throw new Error(`Notebook browser errors: page=${JSON.stringify(pageErrors)}, console=${JSON.stringify(consoleErrors)}`);
  }
  if (state.mainThreadViolations.length > 0) {
    throw new Error(`Notebook main-thread animation violation: ${JSON.stringify(state.mainThreadViolations)}`);
  }
  if (state.peakWaapiAnims <= 0) {
    throw new Error(`Notebook expected document.getAnimations().length > 0, got peak=${state.peakWaapiAnims}`);
  }
  const st = state.lastStats;
  if (!st || st.frame <= 0 || st.visual <= 0 || st.enter <= 0 || st.retire <= 0) {
    throw new Error(`Notebook stats insufficient (expected frame/visual/enter/retire all > 0): ${JSON.stringify(st)}`);
  }
  return { framesDir, frameCount, state };
}

(async () => {
  const { server, baseUrl } = await startStaticServer(distDir);
  console.log(`[web-qa] serving ${distDir} at ${baseUrl}`);
  const browser = await launchWorkingChromium();
  try {
    const sc = await runShowcase(browser, baseUrl);
    const nb = await runNotebook(browser, baseUrl);
    fs.writeFileSync(
      path.join(videoDir, "manifest.json"),
      JSON.stringify({ showcaseFrames: sc.framesDir, notebookFrames: nb.framesDir }, null, 2)
    );
  } finally {
    await browser.close();
    server.close();
  }
})().catch((err) => {
  console.error("[web-qa] FAIL:", err);
  process.exit(1);
});
NODE

echo "=== [Web QA 3/4] Encoding Chromium screencast frames to H.264 MP4 via ffmpeg ==="
SC_FRAMES="$(node -e "console.log(require('${VIDEO_DIR}/manifest.json').showcaseFrames)")"
NB_FRAMES="$(node -e "console.log(require('${VIDEO_DIR}/manifest.json').notebookFrames)")"

ffmpeg -y -loglevel error -framerate 24 -i "${SC_FRAMES}/frame_%04d.png" \
  -vf "scale=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -pix_fmt yuv420p -movflags +faststart "${OUT_ROOT}/web-showcase.mp4"
ffmpeg -y -loglevel error -framerate 24 -i "${NB_FRAMES}/frame_%04d.png" \
  -vf "scale=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -pix_fmt yuv420p -movflags +faststart "${OUT_ROOT}/web-notebook.mp4"

echo "=== [Web QA 4/4] Building labeled 3x2 keyframe strips & running pixel-diff QA ==="
python3 - "${OUT_ROOT}" "${SC_DIR}" "${NB_DIR}" <<'PY'
import os
import sys
from PIL import Image, ImageChops, ImageDraw, ImageStat

out_root, sc_dir, nb_dir = sys.argv[1], sys.argv[2], sys.argv[3]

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
            sys.exit(
                f"PIXEL QA FAIL [{name}]: adjacent keyframes nearly identical "
                f"({imgs[i-1][1]} -> {imgs[i][1]}, rms={rms:.4f})"
            )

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
    (os.path.join(sc_dir, "sc_01_initial.png"), "1. Controls & Inspector"),
    (os.path.join(sc_dir, "sc_02_inspector_mid.png"), "2. Inspector Spring Mid"),
    (os.path.join(sc_dir, "sc_03_list_add_mid.png"), "3. List Pop Insert Mid"),
    (os.path.join(sc_dir, "sc_04_list_retire_mid.png"), "4. Retire + Sibling FLIP"),
    (os.path.join(sc_dir, "sc_05_sheet_toast_mid.png"), "5. Sheet + Toast Slide"),
    (os.path.join(sc_dir, "sc_06_settled.png"), "6. Dismissed & Settled"),
]
nb_kfs = [
    (os.path.join(nb_dir, "nb_01_initial.png"), "1. Initial 3-Pane Notebook"),
    (os.path.join(nb_dir, "nb_02_select_doc.png"), "2. SelectDoc (Naples)"),
    (os.path.join(nb_dir, "nb_03_all_notes.png"), "3. Section All Notes"),
    (os.path.join(nb_dir, "nb_04_toast_enter.png"), "4. Copy Toast Enter"),
    (os.path.join(nb_dir, "nb_05_sidebar_toggle.png"), "5. Sidebar Toggle"),
    (os.path.join(nb_dir, "nb_06_settled.png"), "6. Tasks + Toast Retired"),
]

make_strip_and_check("web-showcase", sc_kfs, os.path.join(out_root, "web-showcase-strip.png"))
make_strip_and_check("web-notebook", nb_kfs, os.path.join(out_root, "web-notebook-strip.png"))
PY

ls -lh "${OUT_ROOT}/web-showcase.mp4" "${OUT_ROOT}/web-showcase-strip.png" \
       "${OUT_ROOT}/web-notebook.mp4" "${OUT_ROOT}/web-notebook-strip.png"
echo "=== [Web QA] ALL REAL CHROMIUM WAAPI CHECKS & RECORDINGS PASSED ==="