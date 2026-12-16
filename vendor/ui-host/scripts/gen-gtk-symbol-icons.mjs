#!/usr/bin/env node
// Generates HostGtk/icons_symbolic.mbt: SF Symbol names -> Lucide (ISC)
// stroke icons flattened to absolute M / L / C / Z commands on a 24x24 grid.
// HostGtk draws them with Cairo, so symbols render on any Linux box, with or
// without an icon theme.
//
// Usage: node scripts/gen-gtk-symbol-icons.mjs <lucide-react>/dist/esm/icons
//        (lucide-react 0.577.0), then moonfmt -w HostGtk/icons_symbolic.mbt
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const ICONS = process.argv[2];
if (!ICONS) {
  console.error("usage: gen-gtk-symbol-icons.mjs <lucide-react/dist/esm/icons>");
  process.exit(2);
}
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");

// SF Symbol name -> Lucide icon. Covers the HostGtk freedesktop table, the
// HostSegoeIcons Segoe table and the symbols Verx Studio uses.
const MAP = {
  "cpu": "cpu", "doc": "file", "eye": "eye", "map": "map", "pin": "pin",
  "tag": "tag", "bell": "bell", "bolt": "zap", "gear": "settings",
  "link": "link", "lock": "lock", "moon": "moon", "play": "play",
  "plus": "plus", "star": "star", "stop": "square", "tram": "tram-front",
  "tray": "inbox", "wifi": "wifi", "clock": "clock", "ferry": "ship",
  "globe": "globe", "heart": "heart", "house": "house", "minus": "minus",
  "pause": "pause", "trash": "trash-2", "xmark": "x", "circle": "circle",
  "folder": "folder", "pencil": "pencil", "person": "user", "safari": "compass",
  "camera": "camera", "message": "message-circle", "network": "network",
  "sun.max": "sun", "arrow.up": "arrow-up", "bookmark": "bookmark",
  "calendar": "calendar", "doc.text": "file-text", "ellipsis": "ellipsis",
  "envelope": "mail", "eye.fill": "eye", "keyboard": "keyboard",
  "map.fill": "map", "person.2": "users", "pin.fill": "pin",
  "sparkles": "sparkles", "tag.fill": "tag", "terminal": "terminal",
  "bell.fill": "bell", "bolt.fill": "zap", "chart.bar": "chart-column",
  "checklist": "list-checks", "checkmark": "check", "eye.slash": "eye-off",
  "gearshape": "settings", "lock.fill": "lock", "lock.open": "lock-open",
  "moon.fill": "moon", "paperclip": "paperclip", "play.fill": "play",
  "rotate.3d": "rotate-3d", "snowflake": "snowflake", "star.fill": "star",
  "stop.fill": "square", "tram.fill": "tram-front", "tray.fill": "inbox",
  "tray.full": "inbox", "archivebox": "archive", "arrow.down": "arrow-down",
  "arrow.left": "arrow-left", "chevron.up": "chevron-up", "clock.fill": "clock",
  "doc.on.doc": "copy", "ferry.fill": "ship", "fork.knife": "utensils",
  "heart.fill": "heart", "house.fill": "house", "memorychip": "memory-stick",
  "mountain.2": "mountain", "pause.fill": "pause", "trash.fill": "trash-2",
  "arrow.right": "arrow-right", "bubble.left": "message-square",
  "circle.fill": "circle", "folder.fill": "folder", "info.circle": "info",
  "list.bullet": "list", "person.fill": "user", "plus.circle": "circle-plus",
  "speedometer": "gauge", "water.waves": "waves", "chevron.down": "chevron-down",
  "chevron.left": "chevron-left", "message.fill": "message-circle",
  "minus.circle": "circle-minus", "sidebar.left": "panel-left",
  "sun.max.fill": "sun", "xmark.circle": "circle-x", "bookmark.fill": "bookmark",
  "chevron.right": "chevron-right", "circle.dotted": "circle-dashed",
  "doc.text.fill": "file-text", "envelope.fill": "mail",
  "person.2.fill": "users", "person.circle": "circle-user",
  "recordingtape": "cassette-tape", "speaker.slash": "volume-x",
  "chart.bar.fill": "chart-column", "eye.slash.fill": "eye-off",
  "gearshape.fill": "settings", "lock.open.fill": "lock-open",
  "speaker.wave.2": "volume-2", "speaker.wave.3": "volume-2",
  "wand.and.stars": "wand-sparkles", "archivebox.fill": "archive",
  "arrow.clockwise": "rotate-cw", "compass.drawing": "drafting-compass",
  "ellipsis.circle": "circle-ellipsis", "magnifyingglass": "search",
  "mountain.2.fill": "mountain", "square.grid.2x2": "layout-grid",
  "textformat.size": "a-large-small", "building.columns": "landmark",
  "checkmark.circle": "circle-check", "checkmark.shield": "shield-check",
  "doc.on.clipboard": "clipboard-copy", "info.circle.fill": "info",
  "plus.circle.fill": "circle-plus", "line.3.horizontal": "menu",
  "minus.circle.fill": "circle-minus", "square.and.pencil": "square-pen",
  "waveform.path.ecg": "activity", "xmark.circle.fill": "circle-x",
  "square.3.layers.3d": "layers", "questionmark.circle": "circle-question-mark",
  "slider.horizontal.3": "sliders-horizontal", "square.and.arrow.up": "share",
  "tray.and.arrow.down": "download", "checkmark.circle.fill": "circle-check",
  "square.and.arrow.down": "download", "circle.lefthalf.filled": "contrast",
  "exclamationmark.circle": "circle-alert",
  "exclamationmark.octagon": "octagon-alert",
  "exclamationmark.triangle": "triangle-alert",
  "arrow.triangle.2.circlepath": "refresh-cw",
  "exclamationmark.triangle.fill": "triangle-alert",
  "chevron.left.forwardslash.chevron.right": "code",
};

function iconNode(name) {
  const src = readFileSync(join(ICONS, name + ".js"), "utf8");
  const m = src.match(/const __iconNode = (\[[\s\S]*?\]);\n/);
  if (!m) throw new Error("no __iconNode in " + name);
  // Data only: quote the object keys and parse as JSON (no eval).
  return JSON.parse(m[1].replace(/([{,]\s*)([A-Za-z_][\w-]*)\s*:/g, '$1"$2":'));
}

const fmt = (v) => {
  const r = Math.round(v * 1000) / 1000;
  return (Object.is(r, -0) ? 0 : r).toString();
};

// SVG path data -> absolute [cmd, ...nums] with cmd in M L C Z.
function flattenPath(d) {
  const toks = d.match(/[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/g) || [];
  const out = [];
  let i = 0, cmd = "", cx = 0, cy = 0, sx = 0, sy = 0, lcx = null, lcy = null, lqx = null, lqy = null;
  const num = () => parseFloat(toks[i++]);
  const isCmd = (t) => /^[A-Za-z]$/.test(t);
  const flag = () => {
    // Arc flags may be packed ("a1 1 0 01.5.5"): take one digit.
    const t = toks[i];
    if (t.length > 1 && (t[0] === "0" || t[0] === "1") && !t.startsWith("0.") && !t.startsWith("1.")) {
      toks[i] = t.slice(1);
      return parseFloat(t[0]);
    }
    return num();
  };
  while (i < toks.length) {
    if (isCmd(toks[i])) cmd = toks[i++];
    const rel = cmd === cmd.toLowerCase();
    const C = cmd.toUpperCase();
    let nextLc = null, nextLq = null;
    if (C === "Z") {
      out.push(["Z"]); cx = sx; cy = sy;
    } else if (C === "M") {
      let x = num(), y = num(); if (rel) { x += cx; y += cy; }
      out.push(["M", x, y]); cx = sx = x; cy = sy = y;
      cmd = rel ? "l" : "L";
    } else if (C === "L") {
      let x = num(), y = num(); if (rel) { x += cx; y += cy; }
      out.push(["L", x, y]); cx = x; cy = y;
    } else if (C === "H") {
      let x = num(); if (rel) x += cx; out.push(["L", x, cy]); cx = x;
    } else if (C === "V") {
      let y = num(); if (rel) y += cy; out.push(["L", cx, y]); cy = y;
    } else if (C === "C" || C === "S") {
      let x1, y1;
      if (C === "C") { x1 = num(); y1 = num(); if (rel) { x1 += cx; y1 += cy; } }
      else if (lcx !== null) { x1 = 2 * cx - lcx; y1 = 2 * cy - lcy; } else { x1 = cx; y1 = cy; }
      let x2 = num(), y2 = num(), x = num(), y = num();
      if (rel) { x2 += cx; y2 += cy; x += cx; y += cy; }
      out.push(["C", x1, y1, x2, y2, x, y]); nextLc = [x2, y2]; cx = x; cy = y;
    } else if (C === "Q" || C === "T") {
      let qx, qy;
      if (C === "Q") { qx = num(); qy = num(); if (rel) { qx += cx; qy += cy; } }
      else if (lqx !== null) { qx = 2 * cx - lqx; qy = 2 * cy - lqy; } else { qx = cx; qy = cy; }
      let x = num(), y = num(); if (rel) { x += cx; y += cy; }
      out.push(["C", cx + 2 / 3 * (qx - cx), cy + 2 / 3 * (qy - cy), x + 2 / 3 * (qx - x), y + 2 / 3 * (qy - y), x, y]);
      nextLq = [qx, qy]; cx = x; cy = y;
    } else if (C === "A") {
      const rx = num(), ry = num(), rot = num(), large = flag(), sweep = flag();
      let x = num(), y = num(); if (rel) { x += cx; y += cy; }
      for (const c of arcToCubics(cx, cy, rx, ry, rot, large, sweep, x, y)) out.push(["C", ...c]);
      cx = x; cy = y;
    } else throw new Error("bad path command " + cmd + " in " + d);
    [lcx, lcy] = nextLc || [null, null];
    [lqx, lqy] = nextLq || [null, null];
  }
  return out;
}

// SVG endpoint arc -> cubic Beziers (SVG 1.1 implementation notes F.6).
function arcToCubics(x1, y1, rx, ry, phiDeg, fa, fs, x2, y2) {
  if (x1 === x2 && y1 === y2) return [];
  if (rx === 0 || ry === 0) return [[x1, y1, x2, y2, x2, y2]];
  rx = Math.abs(rx); ry = Math.abs(ry);
  const phi = phiDeg * Math.PI / 180, cp = Math.cos(phi), sp = Math.sin(phi);
  const dx = (x1 - x2) / 2, dy = (y1 - y2) / 2;
  const x1p = cp * dx + sp * dy, y1p = -sp * dx + cp * dy;
  const lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
  if (lam > 1) { const s = Math.sqrt(lam); rx *= s; ry *= s; }
  const nu = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
  const de = rx * rx * y1p * y1p + ry * ry * x1p * x1p;
  let co = Math.sqrt(Math.max(0, nu / de));
  if (fa === fs) co = -co;
  const cxp = co * rx * y1p / ry, cyp = -co * ry * x1p / rx;
  const cx = cp * cxp - sp * cyp + (x1 + x2) / 2, cy = sp * cxp + cp * cyp + (y1 + y2) / 2;
  const ang = (ux, uy, vx, vy) => Math.atan2(ux * vy - uy * vx, ux * vx + uy * vy);
  const t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry);
  let dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry);
  if (!fs && dt > 0) dt -= 2 * Math.PI; else if (fs && dt < 0) dt += 2 * Math.PI;
  const n = Math.max(1, Math.ceil(Math.abs(dt) / (Math.PI / 2) - 1e-9));
  const seg = dt / n, k = 4 / 3 * Math.tan(seg / 4);
  const pt = (t) => [cx + rx * Math.cos(t) * cp - ry * Math.sin(t) * sp, cy + rx * Math.cos(t) * sp + ry * Math.sin(t) * cp];
  const dv = (t) => [-rx * Math.sin(t) * cp - ry * Math.cos(t) * sp, -rx * Math.sin(t) * sp + ry * Math.cos(t) * cp];
  const res = [];
  let t = t1;
  for (let j = 0; j < n; j++) {
    const ta = t, tb = j === n - 1 ? t1 + dt : t + seg;
    const [ax, ay] = pt(ta), [dax, day] = dv(ta), [dbx, dby] = dv(tb);
    const [bx, by] = j === n - 1 ? [x2, y2] : pt(tb);
    res.push([ax + k * dax, ay + k * day, bx - k * dbx, by - k * dby, bx, by]);
    t = tb;
  }
  return res;
}

const n = (a, k, d = 0) => (a[k] === undefined ? d : parseFloat(a[k]));
const ellipse = (cx, cy, rx, ry) =>
  "M" + (cx + rx) + " " + cy + " A" + rx + " " + ry + " 0 1 1 " + (cx - rx) + " " + cy +
  " A" + rx + " " + ry + " 0 1 1 " + (cx + rx) + " " + cy + " Z";

function elementPath(tag, a) {
  switch (tag) {
    case "path": return a.d;
    case "circle": return ellipse(n(a, "cx"), n(a, "cy"), n(a, "r"), n(a, "r"));
    case "ellipse": return ellipse(n(a, "cx"), n(a, "cy"), n(a, "rx"), n(a, "ry"));
    case "line": return "M" + n(a, "x1") + " " + n(a, "y1") + " L" + n(a, "x2") + " " + n(a, "y2");
    case "polyline":
    case "polygon": {
      const p = a.points.trim().split(/[\s,]+/).map(parseFloat);
      let s = "M" + p[0] + " " + p[1];
      for (let j = 2; j < p.length; j += 2) s += " L" + p[j] + " " + p[j + 1];
      return tag === "polygon" ? s + " Z" : s;
    }
    case "rect": {
      const x = n(a, "x"), y = n(a, "y"), w = n(a, "width"), h = n(a, "height");
      let rx = a.rx === undefined ? n(a, "ry") : n(a, "rx");
      let ry = a.ry === undefined ? rx : n(a, "ry");
      rx = Math.min(rx, w / 2); ry = Math.min(ry, h / 2);
      if (rx <= 0 || ry <= 0) return "M" + x + " " + y + " H" + (x + w) + " V" + (y + h) + " H" + x + " Z";
      const A = (ex, ey) => " A" + rx + " " + ry + " 0 0 1 " + ex + " " + ey;
      return "M" + (x + rx) + " " + y + " H" + (x + w - rx) + A(x + w, y + ry) + " V" + (y + h - ry) +
        A(x + w - rx, y + h) + " H" + (x + rx) + A(x, y + h - ry) + " V" + (y + ry) + A(x + rx, y) + " Z";
    }
    default: throw new Error("unsupported element " + tag);
  }
}

function iconPath(lucide) {
  const parts = [];
  for (const [tag, attrs] of iconNode(lucide)) {
    const filled = attrs.fill !== undefined && attrs.fill !== "none";
    const cmds = flattenPath(elementPath(tag, attrs));
    parts.push((filled ? "F" : "") + cmds.map(([c, ...v]) => c + v.map(fmt).join(" ")).join(""));
  }
  return parts.join("|");
}

// MoonBit String::compare order: shorter first, then by code unit.
const shortlex = (a, b) => a.length - b.length || (a < b ? -1 : a > b ? 1 : 0);
const names = Object.keys(MAP).sort(shortlex);
const cache = {};
let body = "";
for (const name of names) {
  const lucide = MAP[name];
  cache[lucide] ??= iconPath(lucide);
  body += "  (" + JSON.stringify(name) + ", " + JSON.stringify(cache[lucide]) + "),\n";
}
// The Lucide license travels with the outlines (ISC / MIT notice).
const license = readFileSync(join(ICONS, "..", "..", "..", "LICENSE"), "utf8")
  .trimEnd()
  .split("\n")
  .map((l) => ("// " + l).trimEnd())
  .join("\n");
const out =
  "// Code generated by scripts/gen-gtk-symbol-icons.mjs; DO NOT EDIT.\n" +
  "// Icon outlines from Lucide 0.577.0 (https://lucide.dev):\n//\n" +
  license + "\n\n" +
  "///|\n" +
  "/// Shortlex-sorted `(sf_symbol_name, outline)`: Lucide 24x24 stroke icons as\n" +
  "/// absolute `M` / `L` / `C` / `Z` commands, one element per `|` (a leading\n" +
  "/// `F` marks a filled element). Verified by `icons_wbtest.mbt`.\n" +
  "let gtk_symbol_outlines : ReadOnlyArray[(String, String)] = [\n" + body + "]\n";
writeFileSync(join(ROOT, "HostGtk", "icons_symbolic.mbt"), out);
console.log("wrote " + names.length + " symbols (" + Object.keys(cache).length + " outlines)");