///|
/// Face A web pane for Preview: WKWebView + Canvas2D fed by core `Frame`
/// snapshots. This is NOT MotionWaapi / Face B — that path lowers UI
/// transitions onto DOM. Here we prove the same Scene/Player frame can
/// paint under Web with the shared Preview controller.

///|
fn json_num(x : Double) -> String {
  // Keep payload small; Canvas does not need full double precision.
  ((x * 1000.0).round() / 1000.0).to_string()
}

///|
fn json_str(s : String) -> String {
  "\"" +
  s
  .replace(old="\\", new="\\\\")
  .replace(old="\"", new="\\\"")
  .replace(old="\n", new="\\n")
  .replace(old="\r", new="\\r")
  .replace(old="\t", new="\\t") +
  "\""
}

///|
fn json_color(c : @MotionCore.Color) -> String {
  "[\{json_num(c.r)},\{json_num(c.g)},\{json_num(c.b)},\{json_num(c.a)}]"
}

///|
fn json_stops(stops : Array[@MotionCore.Stop]) -> String {
  let parts = []
  for s in stops {
    parts.push("[\{json_num(s.at)},\{json_color(s.color)}]")
  }
  "[" + parts.join(",") + "]"
}

///|
fn json_paint(p : @MotionCore.Paint) -> String {
  match p {
    Solid(c) => "{\"t\":\"s\",\"c\":\{json_color(c)}}"
    Linear(start~, end~, stops~) =>
      "{\"t\":\"l\",\"a\":[\{json_num(start.0)},\{json_num(start.1)}],\"b\":[\{json_num(end.0)},\{json_num(end.1)}],\"s\":\{json_stops(stops)}}"
    Radial(center~, radius~, stops~) =>
      "{\"t\":\"r\",\"c\":[\{json_num(center.0)},\{json_num(center.1)}],\"R\":[\{json_num(radius.0)},\{json_num(radius.1)}],\"s\":\{json_stops(stops)}}"
  }
}

///|
fn json_path(path : @MotionCore.Path) -> String {
  let contours = []
  for contour in path.contours {
    let segs = []
    segs.push("[\{json_num(contour.start.0)},\{json_num(contour.start.1)}]")
    for seg in contour.segments {
      match seg {
        Line(x, y) => segs.push("[\"L\",\{json_num(x)},\{json_num(y)}]")
        Cubic(x1, y1, x2, y2, x, y) =>
          segs.push(
            "[\"C\",\{json_num(x1)},\{json_num(y1)},\{json_num(x2)},\{json_num(y2)},\{json_num(x)},\{json_num(y)}]",
          )
      }
    }
    if contour.closed {
      segs.push("\"Z\"")
    }
    contours.push("[" + segs.join(",") + "]")
  }
  "[" + contours.join(",") + "]"
}

///|
fn json_kind(k : @MotionCore.Kind) -> String {
  json_str(k.name())
}

///|
fn json_align(a : @MotionCore.Align) -> String {
  match a {
    Left => "\"left\""
    Center => "\"center\""
    Right => "\"right\""
  }
}

///|
fn json_cap(c : @MotionCore.Cap) -> String {
  match c {
    Butt => "\"butt\""
    Round => "\"round\""
    Square => "\"square\""
  }
}

///|
fn json_join(j : @MotionCore.Join) -> String {
  match j {
    Miter => "\"miter\""
    Round => "\"round\""
    Bevel => "\"bevel\""
  }
}

///|
fn json_dashes(xs : Array[Double]) -> String {
  let parts = []
  for x in xs {
    parts.push(json_num(x))
  }
  "[" + parts.join(",") + "]"
}

///|
/// Compact Frame JSON for the Canvas drawer. Mask nodes are included so
/// JS can clip targets; invisible nodes are skipped. `fit` is the same
/// letterbox `(ox, oy, scale)` the CA stage Placement uses.
/// Frame index `i` is preserved so `maskOf` (also a Frame index) resolves.
fn frame_json(
  frame : @MotionCore.Frame,
  scene_w : Double,
  scene_h : Double,
  bg : @MotionCore.Color,
  ox : Double,
  oy : Double,
  scale : Double,
) -> String {
  let nodes = []
  for i, n in frame.nodes {
    if !n.visible && n.mask_of is None {
      continue
    }
    let m = n.world
    let parts = [
      "\"i\":\{i.to_string()}",
      "\"k\":\{json_str(n.key)}",
      "\"kind\":\{json_kind(n.kind)}",
      "\"m\":[\{json_num(m.a)},\{json_num(m.b)},\{json_num(m.c)},\{json_num(m.d)},\{json_num(m.e)},\{json_num(m.f)}]",
      "\"o\":\{json_num(n.world_opacity)}",
      "\"v\":\{if n.visible { "true" } else { "false" }}",
      "\"sz\":[\{json_num(n.size.0)},\{json_num(n.size.1)}]",
      "\"fill\":\{json_paint(n.fill)}",
      "\"stroke\":\{json_color(n.stroke)}",
      "\"sw\":\{json_num(n.stroke_width)}",
      "\"path\":\{json_path(n.path)}",
      "\"clip\":\{if n.clip { "true" } else { "false" }}",
      "\"radius\":\{json_num(n.radius)}",
      "\"trim\":[\{json_num(n.trim.0)},\{json_num(n.trim.1)}]",
      "\"tint\":\{json_color(n.tint)}",
      "\"cap\":\{json_cap(n.cap)}",
      "\"join\":\{json_join(n.join)}",
      "\"dashes\":\{json_dashes(n.dashes)}",
      "\"dashPhase\":\{json_num(n.dash_phase)}",
    ]
    if n.content != "" {
      parts.push("\"text\":\{json_str(n.content)}")
    }
    match n.kind {
      Text(style) => {
        parts.push("\"align\":\{json_align(style.align)}")
        parts.push("\"fontSize\":\{json_num(style.size)}")
        parts.push("\"fontWeight\":\{json_num(style.weight)}")
        if style.font != "" {
          parts.push("\"font\":\{json_str(style.font)}")
        }
      }
      _ => ()
    }
    if n.mask_of is Some(target) {
      parts.push("\"maskOf\":\{target.to_string()}")
    }
    // Shadow when meaningful.
    if n.shadow.opacity > 0.001 &&
      n.shadow.radius + n.shadow.offset.0.abs() + n.shadow.offset.1.abs() >
      0.001 {
      parts.push(
        "\"shadow\":{\"c\":\{json_color(n.shadow.color)},\"o\":\{json_num(n.shadow.opacity)},\"r\":\{json_num(n.shadow.radius)},\"xy\":[\{json_num(n.shadow.offset.0)},\{json_num(n.shadow.offset.1)}]}",
      )
    }
    nodes.push("{" + parts.join(",") + "}")
  }
  "{\"w\":\{json_num(scene_w)},\"h\":\{json_num(scene_h)},\"bg\":\{json_color(bg)},\"fit\":[\{json_num(ox)},\{json_num(oy)},\{json_num(scale)}],\"t\":\{json_num(frame.time)},\"nodes\":[" +
  nodes.join(",") +
  "]}"
}

///|
fn web_shell_html() -> String {
  let html =
    #|<!doctype html>
    #|<html><head><meta charset="utf-8"/>
    #|<style>
    #|  html,body{margin:0;height:100%;background:#1c1c1e;overflow:hidden}
    #|  #wrap{position:absolute;inset:0}
    #|  canvas{display:block;width:100%;height:100%;background:#1c1c1e}
    #|</style></head><body>
    #|<div id="wrap"><canvas id="c"></canvas></div>
    #|<script>
    #|(function(){
    #|  const canvas = document.getElementById('c');
    #|  const ctx = canvas.getContext('2d');
    #|  const wrap = document.getElementById('wrap');
    #|  let scratch = null;
    #|  function ensureScratch(w,h){
    #|    if(!scratch) scratch = document.createElement('canvas');
    #|    if(scratch.width !== w || scratch.height !== h){
    #|      scratch.width = w; scratch.height = h;
    #|    }
    #|    return scratch;
    #|  }
    #|  function rgba(c){return 'rgba('+Math.round(c[0]*255)+','+Math.round(c[1]*255)+','+Math.round(c[2]*255)+','+c[3]+')';}
    #|  function tintColor(c, tint){
    #|    if(!c) return [0,0,0,0];
    #|    const t = tint || [1,1,1,1];
    #|    return [c[0]*t[0], c[1]*t[1], c[2]*t[2], c[3]*t[3]];
    #|  }
    #|  function paint(gctx, p, w, h, tint){
    #|    if(!p) return 'transparent';
    #|    if(p.t==='s'){
    #|      const c = tintColor(p.c, tint);
    #|      if(c[3] < 0.001) return 'transparent';
    #|      return rgba(c);
    #|    }
    #|    if(p.t==='l'){
    #|      const g = gctx.createLinearGradient(p.a[0]*w,p.a[1]*h,p.b[0]*w,p.b[1]*h);
    #|      (p.s||[]).forEach(function(s){ g.addColorStop(Math.max(0,Math.min(1,s[0])), rgba(tintColor(s[1], tint))); });
    #|      return g;
    #|    }
    #|    if(p.t==='r'){
    #|      const rx = Math.max(p.R[0]*w, 1e-3), ry = Math.max(p.R[1]*h, 1e-3);
    #|      const g = gctx.createRadialGradient(p.c[0]*w,p.c[1]*h,0,p.c[0]*w,p.c[1]*h,Math.max(rx,ry));
    #|      (p.s||[]).forEach(function(s){ g.addColorStop(Math.max(0,Math.min(1,s[0])), rgba(tintColor(s[1], tint))); });
    #|      return g;
    #|    }
    #|    return 'transparent';
    #|  }
    #|  function isClearFill(p){
    #|    return !p || (p.t==='s' && (!p.c || p.c[3] < 0.001));
    #|  }
    #|  function buildPath(contours){
    #|    const path = new Path2D();
    #|    (contours||[]).forEach(function(c){
    #|      if(!c || !c.length) return;
    #|      const start = c[0];
    #|      path.moveTo(start[0], start[1]);
    #|      for(let i=1;i<c.length;i++){
    #|        const s = c[i];
    #|        if(s==='Z'){ path.closePath(); continue; }
    #|        if(s[0]==='L') path.lineTo(s[1], s[2]);
    #|        else if(s[0]==='C') path.bezierCurveTo(s[1],s[2],s[3],s[4],s[5],s[6]);
    #|      }
    #|    });
    #|    return path;
    #|  }
    #|  function pathToD(contours){
    #|    let d = '';
    #|    (contours||[]).forEach(function(c){
    #|      if(!c || !c.length) return;
    #|      const start = c[0];
    #|      d += 'M'+start[0]+' '+start[1];
    #|      for(let i=1;i<c.length;i++){
    #|        const s = c[i];
    #|        if(s==='Z'){ d += 'Z'; continue; }
    #|        if(s[0]==='L') d += 'L'+s[1]+' '+s[2];
    #|        else if(s[0]==='C') d += 'C'+s[1]+' '+s[2]+' '+s[3]+' '+s[4]+' '+s[5]+' '+s[6];
    #|      }
    #|    });
    #|    return d;
    #|  }
    #|  function pathLength(contours){
    #|    const d = pathToD(contours);
    #|    if(!d) return 0;
    #|    try {
    #|      const el = document.createElementNS('http://www.w3.org/2000/svg','path');
    #|      el.setAttribute('d', d);
    #|      return el.getTotalLength() || 0;
    #|    } catch(e){ return 0; }
    #|  }
    #|  function applyStrokeStyle(g, n, tint){
    #|    const sc = tintColor(n.stroke, tint);
    #|    if(!n.stroke || sc[3] < 0.001 || !(n.sw > 0.001)) return false;
    #|    g.strokeStyle = rgba(sc);
    #|    g.lineWidth = n.sw;
    #|    g.lineCap = n.cap || 'butt';
    #|    g.lineJoin = n.join || 'miter';
    #|    const trim = n.trim || [0,1];
    #|    const t0 = Math.max(0, Math.min(1, trim[0]));
    #|    const t1 = Math.max(0, Math.min(1, trim[1]));
    #|    const dashes = n.dashes || [];
    #|    if(t0 > 0.0005 || t1 < 0.9995){
    #|      const len = Math.max(pathLength(n.path), 1e-3);
    #|      const spanFrac = Math.max(0, t1 - t0);
    #|      if(spanFrac < 0.0005) return false; // match CA strokeEnd=0 (no round-cap dot)
    #|      const span = spanFrac * len;
    #|      g.setLineDash([span, len]);
    #|      g.lineDashOffset = -t0 * len;
    #|    } else if(dashes.length){
    #|      g.setLineDash(dashes);
    #|      g.lineDashOffset = n.dashPhase || 0;
    #|    } else {
    #|      g.setLineDash([]);
    #|      g.lineDashOffset = 0;
    #|    }
    #|    return true;
    #|  }
    #|  function paintNodeBody(g, n, base){
    #|    if(!n.v) return;
    #|    g.save();
    #|    g.setTransform(base[0], base[1], base[2], base[3], base[4], base[5]);
    #|    g.transform(n.m[0], n.m[1], n.m[2], n.m[3], n.m[4], n.m[5]);
    #|    g.globalAlpha = Math.max(0, Math.min(1, n.o));
    #|    if(n.clip){
    #|      g.beginPath();
    #|      const rr = n.radius||0;
    #|      const w = n.sz[0]||0, h = n.sz[1]||0;
    #|      if(rr > 0.01){
    #|        const r = Math.min(rr, w/2, h/2);
    #|        g.moveTo(r,0); g.arcTo(w,0,w,h,r); g.arcTo(w,h,0,h,r); g.arcTo(0,h,0,0,r); g.arcTo(0,0,w,0,r); g.closePath();
    #|      } else {
    #|        g.rect(0,0,w,h);
    #|      }
    #|      g.clip();
    #|    }
    #|    if(n.shadow){
    #|      g.shadowColor = rgba([n.shadow.c[0],n.shadow.c[1],n.shadow.c[2],n.shadow.o]);
    #|      g.shadowBlur = n.shadow.r;
    #|      g.shadowOffsetX = n.shadow.xy[0];
    #|      g.shadowOffsetY = n.shadow.xy[1];
    #|    }
    #|    const tint = n.tint || [1,1,1,1];
    #|    const path = buildPath(n.path);
    #|    if(n.kind !== 'group' && n.kind !== 'replicator' && n.kind !== 'text'){
    #|      if(!isClearFill(n.fill)){
    #|        g.fillStyle = paint(g, n.fill, n.sz[0]||1, n.sz[1]||1, tint);
    #|        g.fill(path);
    #|      }
    #|      if(applyStrokeStyle(g, n, tint)){
    #|        g.stroke(path);
    #|      }
    #|    }
    #|    if(n.text && n.kind === 'text'){
    #|      g.shadowColor = 'transparent';
    #|      g.fillStyle = paint(g, n.fill, n.sz[0]||1, n.sz[1]||1, tint);
    #|      const fs = Math.max(8, n.fontSize || ((n.sz[1]||16)*0.72));
    #|      const weight = Math.round(n.fontWeight || 400);
    #|      const family = (n.font && n.font.length) ? n.font : '-apple-system, BlinkMacSystemFont, sans-serif';
    #|      g.font = weight + ' ' + fs + 'px ' + family;
    #|      const align = n.align || 'center';
    #|      // Match core text_origin: left baseline + explicit x/y in the box
    #|      // (same approach CA sampler uses with Left + bounds shift).
    #|      g.textAlign = 'left';
    #|      g.textBaseline = 'alphabetic';
    #|      const metrics = g.measureText(n.text);
    #|      const tw = metrics.width || (n.text.length * fs * 0.6);
    #|      const ascent = metrics.actualBoundingBoxAscent || fs * 0.8;
    #|      const descent = metrics.actualBoundingBoxDescent || fs * 0.2;
    #|      const th = ascent + descent;
    #|      const boxW = n.sz[0]||0, boxH = n.sz[1]||fs;
    #|      let tx = 0;
    #|      if(align === 'center') tx = (boxW - tw) / 2;
    #|      else if(align === 'right') tx = boxW - tw;
    #|      const ty = (boxH - th) / 2 + ascent;
    #|      g.fillText(n.text, tx, ty);
    #|    }
    #|    if(n.kind === 'shader' || n.kind === 'image'){
    #|      g.fillStyle = 'rgba(255,255,255,0.08)';
    #|      g.fillRect(0,0,n.sz[0]||40,n.sz[1]||40);
    #|      g.fillStyle = 'rgba(255,255,255,0.45)';
    #|      g.font = '11px -apple-system,sans-serif';
    #|      g.textAlign = 'left';
    #|      g.textBaseline = 'alphabetic';
    #|      g.fillText(n.kind, 6, 14);
    #|    }
    #|    g.restore();
    #|  }
    #|  function paintMaskStroke(g, mask, base){
    #|    // Do NOT reset composite op — caller uses destination-in.
    #|    // Returns false when the mask would draw nothing (trim empty).
    #|    g.save();
    #|    const comp = g.globalCompositeOperation;
    #|    g.setTransform(base[0], base[1], base[2], base[3], base[4], base[5]);
    #|    g.transform(mask.m[0], mask.m[1], mask.m[2], mask.m[3], mask.m[4], mask.m[5]);
    #|    g.globalAlpha = 1;
    #|    g.globalCompositeOperation = comp;
    #|    g.strokeStyle = '#000';
    #|    g.fillStyle = '#000';
    #|    g.shadowColor = 'transparent';
    #|    const path = buildPath(mask.path);
    #|    const sw = mask.sw || 0;
    #|    if(sw > 0.001){
    #|      g.lineWidth = sw;
    #|      g.lineCap = mask.cap || 'butt';
    #|      g.lineJoin = mask.join || 'miter';
    #|      const trim = mask.trim || [0,1];
    #|      const t0 = Math.max(0, Math.min(1, trim[0]));
    #|      const t1 = Math.max(0, Math.min(1, trim[1]));
    #|      const spanFrac = Math.max(0, t1 - t0);
    #|      if(spanFrac < 0.0005){ g.restore(); return false; }
    #|      const len = Math.max(pathLength(mask.path), 1e-3);
    #|      const span = spanFrac * len;
    #|      g.setLineDash([span, len]);
    #|      g.lineDashOffset = -t0 * len;
    #|      g.stroke(path);
    #|    } else if(!isClearFill(mask.fill)){
    #|      g.fill(path);
    #|    } else {
    #|      g.stroke(path);
    #|    }
    #|    g.restore();
    #|    return true;
    #|  }
    #|  function drawNode(n, masks, base, bw, bh){
    #|    if(!n.v) return;
    #|    const mask = masks[n.i];
    #|    if(!mask){
    #|      paintNodeBody(ctx, n, base);
    #|      return;
    #|    }
    #|    // Stroke/path masks (progress-ring arc): composite destination-in.
    #|    // Empty trim mask → draw nothing (CA strokeEnd=0).
    #|    const trim = mask.trim || [0,1];
    #|    const spanFrac = Math.max(0, Math.min(1,trim[1]) - Math.max(0, Math.min(1,trim[0])));
    #|    if((mask.sw||0) > 0.001 && spanFrac < 0.0005) return;
    #|    const sc = ensureScratch(bw, bh);
    #|    const g = sc.getContext('2d');
    #|    g.setTransform(1,0,0,1,0,0);
    #|    g.clearRect(0,0,bw,bh);
    #|    paintNodeBody(g, n, base);
    #|    g.globalCompositeOperation = 'destination-in';
    #|    if(!paintMaskStroke(g, mask, base)){
    #|      return; // leave main canvas unchanged
    #|    }
    #|    g.globalCompositeOperation = 'source-over';
    #|    ctx.save();
    #|    ctx.setTransform(1,0,0,1,0,0);
    #|    ctx.drawImage(sc, 0, 0);
    #|    ctx.restore();
    #|  }
    #|  window.__motionDraw = function(frame){
    #|    if(!frame) return;
    #|    const dpr = window.devicePixelRatio || 1;
    #|    const aw = Math.max(wrap.clientWidth||1, 1);
    #|    const ah = Math.max(wrap.clientHeight||1, 1);
    #|    const bw = Math.max(1, Math.round(aw * dpr));
    #|    const bh = Math.max(1, Math.round(ah * dpr));
    #|    if(canvas.width !== bw || canvas.height !== bh){
    #|      canvas.width = bw;
    #|      canvas.height = bh;
    #|    }
    #|    ctx.setTransform(1,0,0,1,0,0);
    #|    ctx.clearRect(0,0,bw,bh);
    #|    ctx.fillStyle = '#1c1c1e';
    #|    ctx.fillRect(0,0,bw,bh);
    #|    const w = frame.w||320, h = frame.h||240;
    #|    let ox, oy, s;
    #|    if(frame.fit && frame.fit.length === 3){
    #|      ox = frame.fit[0]; oy = frame.fit[1]; s = frame.fit[2];
    #|    } else {
    #|      s = Math.min(aw/w, ah/h);
    #|      ox = (aw - w*s)/2; oy = (ah - h*s)/2;
    #|    }
    #|    ctx.setTransform(dpr,0,0,dpr,0,0);
    #|    ctx.fillStyle = frame.bg ? rgba(frame.bg) : '#0b0b0f';
    #|    ctx.fillRect(ox, oy, w*s, h*s);
    #|    const base = [dpr*s, 0, 0, dpr*s, dpr*ox, dpr*oy];
    #|    const masks = {};
    #|    (frame.nodes||[]).forEach(function(n){ if(n.maskOf != null) masks[n.maskOf] = n; });
    #|    // Non-text first, then text — keeps labels readable over pills/fills
    #|    // (CA text layers typically composite above sibling shapes).
    #|    (frame.nodes||[]).forEach(function(n){
    #|      if(n.maskOf != null || n.kind === 'text') return;
    #|      drawNode(n, masks, base, bw, bh);
    #|    });
    #|    (frame.nodes||[]).forEach(function(n){
    #|      if(n.maskOf != null || n.kind !== 'text') return;
    #|      drawNode(n, masks, base, bw, bh);
    #|    });
    #|  };
    #|})();
    #|</script></body></html>
  html
}

///|
priv struct WebPane {
  view : @WebKit.WKWebView
}

///|
fn WebPane::new(frame : @CoreFoundation.CGRect) -> WebPane {
  let cfg = @WebKit.WKWebViewConfiguration::non_persistent(
    application_name="mbt-motion-preview",
  )
  cfg.set_content_js_enabled(true)
  let view = match @WebKit.WKWebView::with_frame(frame, configuration=cfg) {
    Some(v) => v
    None => abort("WKWebView")
  }
  view.as_nsview().set_wants_layer(true)
  // Match CA host plate so letterboxing looks identical.
  match view.as_nsview().layer() {
    Some(layer) =>
      layer.set_background_color(
        Some(
          @AppKit.NSColor::color_with_srgb_red(
            28.0 / 255.0,
            green=28.0 / 255.0,
            blue=30.0 / 255.0,
            alpha=1.0,
          ).cg_color(),
        ),
      )
    None => ()
  }
  { view, }
}

///|
fn WebPane::as_nsview(self : WebPane) -> @AppKit.NSView {
  self.view.as_nsview()
}

///|
fn WebPane::load_shell(self : WebPane) -> Unit {
  ignore(self.view.load_html(web_shell_html(), base_url="about:blank"))
}

///|
fn WebPane::push_frame(
  self : WebPane,
  frame : @MotionCore.Frame,
  scene_w : Double,
  scene_h : Double,
  bg : @MotionCore.Color,
  ox : Double,
  oy : Double,
  scale : Double,
) -> Unit {
  let json = frame_json(frame, scene_w, scene_h, bg, ox, oy, scale)
  let script = "window.__motionDraw && window.__motionDraw(" + json + ")"
  // Fire-and-forget: Preview's display-link tick is synchronous.
  self.view.evaluate_java_script(script, fn(_result, _err) { () })
}
