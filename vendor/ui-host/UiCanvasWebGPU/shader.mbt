///|
/// WGSL of the HDB1 canvas renderer: vertex `vs_main` expands one quad per
/// instance (local rect + affine, padded by the stroke half width and one
/// pixel for AA); fragment `fs_main` evaluates box-filter / SDF coverage per
/// primitive kind, the analytic clip chain, glyph atlas and bitmap samples,
/// and writes premultiplied colour (or destination-out coverage for
/// `ClearRect`). No derivatives: `textureSampleLevel` keeps every branch
/// uniformity-safe.
pub fn canvas_wgsl() -> String {
  let src =
    #|// HDB1 canvas renderer: one instanced quad per primitive, analytic AA.
    #|struct Globals {
    #|  viewport : vec4f,
    #|};
    #|
    #|@group(0) @binding(0) var<uniform> g : Globals;
    #|@group(0) @binding(1) var<storage, read> clips : array<vec4f>;
    #|@group(0) @binding(2) var atlas : texture_2d<f32>;
    #|@group(0) @binding(3) var samp : sampler;
    #|@group(1) @binding(0) var image : texture_2d<f32>;
    #|
    #|struct Inst {
    #|  @location(0) xf0 : vec4f,
    #|  @location(1) xf1 : vec4f,
    #|  @location(2) rect : vec4f,
    #|  @location(3) prm : vec4f,
    #|  @location(4) uv : vec4f,
    #|  @location(5) color : vec4f,
    #|};
    #|
    #|struct VOut {
    #|  @builtin(position) pos : vec4f,
    #|  @location(0) local : vec2f,
    #|  @location(1) @interpolate(flat) rect : vec4f,
    #|  @location(2) @interpolate(flat) prm : vec4f,
    #|  @location(3) @interpolate(flat) uv : vec4f,
    #|  @location(4) @interpolate(flat) color : vec4f,
    #|  @location(5) @interpolate(flat) misc : vec4f,
    #|};
    #|
    #|@vertex
    #|fn vs_main(@builtin(vertex_index) vi : u32, inst : Inst) -> VOut {
    #|  var corners = array<vec2f, 6>(
    #|    vec2f(0.0, 0.0), vec2f(1.0, 0.0), vec2f(0.0, 1.0),
    #|    vec2f(1.0, 0.0), vec2f(1.0, 1.0), vec2f(0.0, 1.0));
    #|  let t = corners[vi];
    #|  let kind = u32(inst.xf1.z + 0.5);
    #|  let det = abs(inst.xf0.x * inst.xf0.w - inst.xf0.y * inst.xf0.z);
    #|  let lpp = 1.0 / sqrt(max(det, 1e-12));
    #|  var pad = inst.prm.y + lpp;
    #|  if (kind == 6u) {
    #|    pad = 0.0;
    #|  }
    #|  let lo = inst.rect.xy - vec2f(pad);
    #|  let hi = inst.rect.zw + vec2f(pad);
    #|  let local = mix(lo, hi, t);
    #|  let dev = vec2f(
    #|    inst.xf0.x * local.x + inst.xf0.z * local.y + inst.xf1.x,
    #|    inst.xf0.y * local.x + inst.xf0.w * local.y + inst.xf1.y);
    #|  var o : VOut;
    #|  o.pos = vec4f(dev.x / g.viewport.x * 2.0 - 1.0, 1.0 - dev.y / g.viewport.y * 2.0, 0.0, 1.0);
    #|  o.local = local;
    #|  o.rect = inst.rect;
    #|  o.prm = inst.prm;
    #|  o.uv = inst.uv;
    #|  o.color = inst.color;
    #|  o.misc = vec4f(f32(kind), inst.xf1.w, lpp, 0.0);
    #|  return o;
    #|}
    #|
    #|fn box1(x : f32, a : f32, b : f32, l : f32) -> f32 {
    #|  return clamp((min(x + 0.5 * l, b) - max(x - 0.5 * l, a)) / l, 0.0, 1.0);
    #|}
    #|
    #|fn box2(p : vec2f, r : vec4f, l : f32) -> f32 {
    #|  return box1(p.x, r.x, r.z, l) * box1(p.y, r.y, r.w, l);
    #|}
    #|
    #|fn sd_rrect(p : vec2f, r : vec4f, rad : f32) -> f32 {
    #|  let c = 0.5 * (r.xy + r.zw);
    #|  let h = 0.5 * (r.zw - r.xy);
    #|  let q = abs(p - c) - h + vec2f(rad);
    #|  return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - rad;
    #|}
    #|
    #|fn fill_cov(sd : f32, l : f32) -> f32 {
    #|  return clamp(0.5 - sd / l, 0.0, 1.0);
    #|}
    #|
    #|fn band_cov(s : f32, hw : f32, l : f32) -> f32 {
    #|  return clamp((min(s + 0.5 * l, hw) - max(s - 0.5 * l, -hw)) / l, 0.0, 1.0);
    #|}
    #|
    #|fn clip_cov(dev : vec2f, first : u32) -> f32 {
    #|  var cov = 1.0;
    #|  var id = first;
    #|  var n = 0u;
    #|  loop {
    #|    if (id == 0u || n >= 16u) {
    #|      break;
    #|    }
    #|    let base = id * 4u;
    #|    let m = clips[base];
    #|    let t = clips[base + 1u];
    #|    let r = clips[base + 2u];
    #|    let k = clips[base + 3u];
    #|    let p = vec2f(m.x * dev.x + m.z * dev.y + t.x, m.y * dev.x + m.w * dev.y + t.y);
    #|    if (k.x > 0.0) {
    #|      cov = cov * fill_cov(sd_rrect(p, r, k.x), t.z);
    #|    } else {
    #|      cov = cov * box2(p, r, t.z);
    #|    }
    #|    id = u32(t.w + 0.5);
    #|    n = n + 1u;
    #|  }
    #|  return cov;
    #|}
    #|
    #|fn cross2(a : vec2f, b : vec2f) -> f32 {
    #|  return a.x * b.y - a.y * b.x;
    #|}
    #|
    #|fn arc_wedge_sd(d : vec2f, a0 : f32, sw : f32) -> f32 {
    #|  let u0 = vec2f(cos(a0), sin(a0));
    #|  let u1 = vec2f(cos(a0 + sw), sin(a0 + sw));
    #|  let s1 = -cross2(u0, d);
    #|  let s2 = -cross2(d, u1);
    #|  if (sw <= 3.14159265) {
    #|    return max(s1, s2);
    #|  }
    #|  return min(s1, s2);
    #|}
    #|
    #|fn shape_cov(kind : u32, p : vec2f, r : vec4f, prm : vec4f, l : f32) -> f32 {
    #|  switch kind {
    #|    case 0u, 8u, 7u: {
    #|      return box2(p, r, l);
    #|    }
    #|    case 1u: {
    #|      let hw = prm.y;
    #|      let outer = box2(p, r + vec4f(-hw, -hw, hw, hw), l);
    #|      let ir = r + vec4f(hw, hw, -hw, -hw);
    #|      var inner = 0.0;
    #|      if (ir.z > ir.x && ir.w > ir.y) {
    #|        inner = box2(p, ir, l);
    #|      }
    #|      return max(outer - inner, 0.0);
    #|    }
    #|    case 2u: {
    #|      return fill_cov(sd_rrect(p, r, prm.x), l);
    #|    }
    #|    case 3u: {
    #|      return band_cov(sd_rrect(p, r, prm.x), prm.y, l);
    #|    }
    #|    case 4u: {
    #|      let c = 0.5 * (r.xy + r.zw);
    #|      let d = p - c;
    #|      let ring = band_cov(length(d) - prm.x, prm.y, l);
    #|      let wedge = fill_cov(arc_wedge_sd(d, prm.z, prm.w), l);
    #|      return ring * wedge;
    #|    }
    #|    case 5u: {
    #|      let c = 0.5 * (r.xy + r.zw);
    #|      let d = p - c;
    #|      let rad = prm.x;
    #|      let p0 = rad * vec2f(cos(prm.z), sin(prm.z));
    #|      let p1 = rad * vec2f(cos(prm.z + prm.w), sin(prm.z + prm.w));
    #|      let mid = rad * vec2f(cos(prm.z + 0.5 * prm.w), sin(prm.z + 0.5 * prm.w));
    #|      let chord = p1 - p0;
    #|      let clen = length(chord);
    #|      if (clen < 1e-6) {
    #|        return 0.0;
    #|      }
    #|      var n = vec2f(-chord.y, chord.x) / clen;
    #|      if (dot(n, mid - p0) < 0.0) {
    #|        n = -n;
    #|      }
    #|      let sd = max(length(d) - rad, -dot(n, d - p0));
    #|      return fill_cov(sd, l);
    #|    }
    #|    default: {
    #|      return 1.0;
    #|    }
    #|  }
    #|}
    #|
    #|fn rect_uv(p : vec2f, r : vec4f, uv : vec4f) -> vec2f {
    #|  let t = clamp((p - r.xy) / max(r.zw - r.xy, vec2f(1e-6)), vec2f(0.0), vec2f(1.0));
    #|  return mix(uv.xy, uv.zw, t);
    #|}
    #|
    #|@fragment
    #|fn fs_main(v : VOut) -> @location(0) vec4f {
    #|  let kind = u32(v.misc.x + 0.5);
    #|  let clip = clip_cov(v.pos.xy, u32(v.misc.y + 0.5));
    #|  if (kind == 6u) {
    #|    let a = textureSampleLevel(atlas, samp, rect_uv(v.local, v.rect, v.uv), 0.0).r;
    #|    return v.color * (a * clip);
    #|  }
    #|  let cov = shape_cov(kind, v.local, v.rect, v.prm, v.misc.z) * clip;
    #|  if (kind == 7u) {
    #|    var px = textureSampleLevel(image, samp, rect_uv(v.local, v.rect, v.uv), 0.0);
    #|    if (v.prm.x < 0.5) {
    #|      px = vec4f(px.rgb * px.a, px.a);
    #|    }
    #|    return px * v.color.a * cov;
    #|  }
    #|  if (kind == 8u) {
    #|    return vec4f(0.0, 0.0, 0.0, cov);
    #|  }
    #|  return v.color * cov;
    #|}
    #|
  src
}
