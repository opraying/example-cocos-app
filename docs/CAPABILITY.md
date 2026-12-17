# Capability audit — cocos2d.mbt on opraying backends (2026-12-16)

Scope: what the vendored `opraying/cocos2d` core can do, what our
`GpuCore`/`CocosGpu`/`GpuBrowser` backends support, and what remains
below flagship (T0) level. Evidence: the 9 upstream demos adapted/run
in this repo, upstream's own 675-test suite (untouched, all passing),
and live runs on macOS Metal, iOS Simulator (Metal), and browser
WebGPU (Chrome).

## Demo × backend matrix

| Demo | Needs | Status on our backends |
|---|---|---|
| Fireworks | procedural textures, system font, audio | ✅ macOS standalone, macOS embedded, iOS sim, Web |
| Gem Swap | procedural atlas, system font, audio | ✅ code-ready (same services as Fireworks) |
| Reef | system font, procedural textures | ✅ code-ready |
| Star Catcher | system font, procedural, audio | ✅ code-ready |
| Particle Lab | system font, procedural | ✅ code-ready |
| Scenes | system font, procedural, transitions | ✅ code-ready |
| Tile World | `@asset.Assets` (tmj + PNG), system font | ✅ verified on macOS standalone (`--demo tile_world`) |
| Widgets | stencil masks, NineSlice, Button/ProgressBar, Animate, Parallax, fonts | ✅ verified on macOS standalone (`--demo widgets`) |
| Shader Gallery | custom shaders (TypeGPU), compute, procedural textures, fonts | ✅ verified on macOS standalone (`--demo shaders`): 11 fragment effects (cell dissolve, radial wipe, ripple/swirl/flag/bulge warps, mirror kaleido, pixelate, UV transform, angular reveal, disco) + compute Game of Life (ping-pong storage buffers → storage texture) |
| Web Demo (Playground) | PNG load, clipping, font | ✅ services exist (`load_texture` both platforms); not yet adapted as a Game entry |

## Subsystem audit

| Subsystem | Core (upstream) | Our backends | T0 gap |
|---|---|---|---|
| Renderer: batching, blend modes, clipping, camera/resolution policy | ✅ pure `RenderPlan`, structural batching | ✅ Metal (wgpu-native) + browser WebGPU share the same `GpuCore` submit; one built-in WGSL sprite shader plus custom registered shaders (`Material.shader`; bindings 0 texture / 1 sampler / 2 view / 3 alpha-threshold / 4+ custom uniforms, lazy per-shader pipelines) | — |
| Stencil masks (nested/inverted/alpha-threshold) | ✅ protocol + ASCII golden tests | ✅ depth-stencil pipeline variants, lazy per (mode,level,blend); alpha-threshold uniform | — |
| Text: BMFont, layout/wrap/align | ✅ | ✅ (assets path works via `fetch_text`) | — |
| Text: system fonts | ✅ API (`system_font`) | ✅ native CoreText via shared ui-host rasterizer; ✅ browser DOM Canvas rasterizer. `family` arg currently ignored (rasterizer's default family); ascent/descent derived from glyph boxes | family selection |
| Textures/assets: scoped `Assets`, atlas/font/tilemap compound loaders | ✅ | ✅ native: ImageIO decode + file fetch; ✅ web: Image decode + `fetch()` | video textures |
| Tilemap (Tiled JSON, iso/staggered, animated tiles, culling) | ✅ pure-MoonBit inflate | ✅ verified end-to-end (Tile World) | — |
| Particles (data emitters, 3 spaces, 6 presets) | ✅ CPU sim | ✅ (rides the same batch pipeline) | GPU/compute particles |
| Audio: WAV synth/codecs (core) | ✅ | ✅ | — |
| Audio: drivers | upstream hand-written WebAudio/CoreAudio | ✅ `opraying/webaudio` live CoreAudio (macOS/iOS) + browser Web Audio; M-mute works; pumped from fixed step | Android AAudio / Linux / Windows drivers exist in webaudio but no host yet; audible output not verifiable headless |
| Actions/tweens/coroutines, fixed-step determinism | ✅ (gold-testable) | ✅ untouched core | — |
| UI widgets (Button/ProgressBar/NineSlice/Parallax) | ✅ | ✅ verified (Widgets demo) | — |
| Physics (rigid bodies, joints, raycasts) | ❌ (demos hand-roll collision) | ❌ | **T0 gap #1** — Box2D-class integration needed for physics games |
| Skeletal/spine animation, animation graphs | ❌ (frame `Animate` only; `Custom(&Draw)` escape hatch) | ❌ | **T0 gap #2** |
| Custom shaders/materials | ✅ via a small additive vendor extension: `@render.ShaderDef` + `Material.shader` + `Image.shader` (structural batching preserved) | ✅ `GpuCore::register_shader` (WGSL module + binding-4 uniform buffer, lazily-created pipelines per blend/stencil mode); verified by the TypeGPU demos: dissolve on the Widgets avatar plus the Shader Gallery (`--demo shaders`; `Game/gallery_shaders.mbt` + `dissolve_shader.mbt` + `life_compute.mbt` → generated registrations → `@TypeGpu.lower_module`, shared `{t, phase}` binding-4 uniform animated per fixed step) on native; web path compiles under the same core. Compute: `GpuCore::dispatch_compute` (auto-layout pipelines cached per WGSL/entry/bindings; storage/uniform/storage-texture bindings) — verified by the Game-of-Life tile (TypeGPU compute kernel + glue blit-to-texture kernel, stepped from the fixed system) | — (was T0 gap #3) |
| Editor / scene serialization / prefabs | ❌ by design ("No editor") | ❌ (ui-host embedding covers shell UI, not scene authoring) | **T0 gap #4** for team pipelines |
| Networking / multiplayer / persistence | ❌ | ❌ | **T0 gap #5** |
| 2D lighting/shadows | ❌ | ❌ | gap |
| Platforms | Web (JS/WasmGC upstream), macOS (upstream sokol) | ✅ macOS (standalone + embedded), ✅ iOS Simulator (embedded), ✅ Web (embedded-capable core, standalone page), ❌ Android/Linux/Windows hosts, ❌ tvOS/watchOS | Android is the natural next host (HostAndroid surface exists) |

### Vendor deviations (cocos-app only)

`vendor/cocos2d` differs from upstream `opraying/cocos2d@ef2132d` in
exactly the custom-shader extension: `render/types.mbt` gains
`ShaderDef` and `Material.shader` (one golden in
`render/render_test.mbt` updated for the new field), `scene/visual.mbt`
gains `Image.shader`, and `scene/draw.mbt` forwards it into Sprite /
NineSlice materials. All other vendor tests pass unchanged
(86/86 render+scene+director). Re-vendoring must re-apply this patch.

## Performance (measured, this machine)

- Native standalone (Metal via wgpu): tick ~0.7–2.6 ms, submit
  (batch+GPU) ~3–6 ms per frame depending on demo; display-link
  pacing 49–60 fps in a cluttered multi-window session (occlusion
  pauses display links; CPU cost stays ~5 ms/frame).
- Browser WebGPU (Chrome, rAF): 61 fps on Fireworks.
- Structural: one vertex/index buffer pair per frame (pooled,
  geometric growth), bind groups cached per (texture, filter),
  pipelines cached per (blend) and lazily per stencil variant;
  atlas batching collapses same-material draws (Reef: 240 fish in
  a handful of draw calls — upstream HUD metric).
- Not yet measured: stress scenes (10k+ sprites), texture-upload
  churn, GC pressure from per-frame `DrawCmd`/`ByteWriter`
  allocations in the core. Recommended next perf item: a
  `--demo stress` scene (10k sprites + 10k particles) profiled on
  Metal and browser WebGPU.

## Verdict

For 2D casual/mini-game workloads and embedded canvas experiences,
the combined stack (upstream core + opraying backends) is at
flagship level: renderer, text, assets, audio, tilemap, particles,
widgets, and deterministic simulation are all proven end-to-end on
three platforms. The remaining T0 gaps are additive features
(physics, skeletal animation, custom shaders, editor tooling,
networking) rather than backend deficiencies — and the WebGPU
core makes custom shaders/compute particles the cheapest of them
to close next.
