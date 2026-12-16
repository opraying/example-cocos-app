# Changelog

## [0.1.69] - 2026-12-12

_Changes since `59ed09d75bc2f2ebbb21159237894ee2af56800d`_

### Bug Fixes

- fix(package): ship only packages and standard docs (#2) (`a05858d`)

## [0.1.68] - 2026-12-12

_Milestone m0: pin-update._

## [0.1.67] - 2026-12-12

_Milestone m0: pin-update, unpublished._

All notable changes to this project are documented here. The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

- Breaking: `HostWin32` and `HostMotionWin32` are removed. `HostWinUI3` is the only Windows host; with the Windows App Runtime shipped next to the app (`opraying/win32` `WinAppRuntime::ensure`) it runs on Windows 10 1809+, which was the reason for the Win32 fallback.
- `HostWinUI3` no longer depends on `HostWin32`: the SF Symbol → Segoe glyph table moved to the new `HostSegoeIcons` package (`HostWin32` re-exports its functions). `HostWinUI3` is the Windows host; `HostWin32` is the fallback for machines where WinUI 3 cannot start and keeps its current feature set.
- Breaking (`HostMotionGtk`, `HostMotionWinUI3`, `HostMotionAndroid`, `HostMotionWin32`): the four copies of the sampled presentation driver are one `HostMotionSampler.PresentationMotion` (with `PresentationTarget` / `PresentationMotionStats`, tested once on `native+js`). Each platform package keeps its type names as aliases; the GTK, WinUI 3, Android and Win32 surfaces implement the new `UiHostCore.PresentationHost` trait, so `<X>Motion::attach(surface)` and `surface_target(surface)` keep working.
- Breaking (`HostAppKit`): `AppKitFilmRecorder` moved to the new `HostAppKitTesting` package, so `HostAppKit` no longer links `HostTesting` (mock hosts, audits) into apps. It captures through `AppKitSurface::capture_frame_rgba`. `scripts/ci.sh` now tests every package that runs on the machine (UiCanvas, UiCanvasWebGPU, UiGpu, UiVideo, UiWebView, HostClock, HostAppleCg, HostWinUI3 and the WinUI3 / Android / Win32 / GTK motion drivers were never run).
- Fix (`HostMotionAppKit`, `HostMotionUIKit`): presence exits always finalize. The CA backends get a one-shot `NSTimer` scheduler (`CABackend::set_scheduler`), so a retiring view is detached by its deadline even when the transaction's completion block does not fire and no later animation runs the scavenger. Requires `opraying/motion` with `CABackend::set_scheduler`.
- Feat (`HostMotionAndroid`, `HostAndroid`): `AndroidMotion` implements `HostMotionOps` like `GtkMotion` / `WinUI3Motion`: the shared `SamplerBackend` curves run on `AChoreographer` vsync (`AndroidSurface::request_frame`) and write a presentation layer (`set_presentation_opacity` / `_transform` / `_size` / `_paint`, `reset_presentation_paint`, `set_presentation_interactive`, `model_frame_of`, `reduce_motion`): alpha, render-node translation / scale / rotation, layout size and a `GradientDrawable` fill / radius / stroke. Visual transitions, layout (FLIP), shared-element and presence animations on Android now run through `opraying/motion` instead of per-frame session stepping.
- Feat (`HostMotionWin32`, `HostWin32`): `Win32Motion`, the same driver on the surface's frame timer. Child windows have no compositor, so the presentation moves and resizes the window (translation, axis scale, size) and overrides the background fill; opacity, rotation, corner radius and border land at their model values.
- Feat (`UiHostCore`): `InputStream`, the host-neutral half of the `input_enabled` stream. Hosts translate native events into `pointer` / `wheel` / `magnify` / `key` / `focus` calls; it emits the canonical `HostEvent::input(InputEvent)` sequence: `Enter` before the first move or press, hover moves past the node's bounds become `Leave`, a leave during a press waits for the release, `Up` always arrives, click counts when the host has none (`input_multi_click_ms`, `input_multi_click_slop`), wheel capture per `WheelCapture`, `Tab` and empty keys refused, focus de-duplicated (losing it ends a press). `input_key_moves_view` names the keys a host must not also scroll with.
- Refactor (`HostAppKit`, `HostDom`): the `input_enabled` stream runs on `InputStream`; the DOM stream now also starts with `Enter`.
- Feat (`HostGtk`): `input_enabled` nodes emit the same stream (drag gesture with focus on press, motion enter / leave, both scroll axes — pixel deltas when the device has them, 48 pt notches otherwise —, zoom gesture as `Magnify`, keys with DOM key names, focus), honoring `input_wheel`; `cursor` sets the pointer cursor.
- Fix (`HostGtk`): `FontSize` on a text widget applies through a per-node CSS provider instead of being lost under the theme's label rules.
- Feat (`HostUIKit`): `input_enabled` nodes emit the same stream from gesture recognizers: one-finger drags (they start over the node in the directions `input_wheel` takes — vertical swipes keep scrolling the page by default), taps (double taps counted), pinches as `Magnify`, and pointer hovers.
- Feat (`HostDom`, `HostGtk`): `set_appearance(Bool?)`, the call `HostAppKit` and `HostUIKit` already have, so an app forces its scheme the same way on every host.
- Feat (`HostWinUI3`): `input_enabled` nodes emit the same stream from XAML routed events (`winui3_input.c` delegates on the element's `IUIElement` pointer, wheel, key and focus events): a press captures the pointer and focuses the element, wheels honor `input_wheel` (refused ones stay unhandled and scroll the enclosing `ScrollViewer`; 48 pt per 120-unit notch, precise when the delta is not a notch multiple), keys get DOM key names. `WinUI3Surface::set_appearance(Bool?)` forces the scheme (`None` follows the system).
- Fix (`UiHostCore`): `FrameLateGate::on_frame` no longer strands a frame requested from inside the step. When a flush inside an animation frame armed a new transition (re-entrant `request_next`) and the step then reported no more work, the gate broke the chain while that token stayed pending, so every later `request_next` coalesced into a frame that was rejected as late, and software (non-motion) transitions froze at their first sample: on hosts without `HostMotionOps` (HostAndroid) a selected tab kept its old pill and theme switches stuck half-way. The re-entrant request now carries the chain on.
- Fix (`HostWinUI3`): Direct2D canvases no longer show black where they are transparent. WinUI 3 does not blend a `SwapChainPanel` over XAML content, so each frame now clears to the colour the canvas sits on (the nearest opaque ancestor fill with translucent ones blended over it, else the window colour) and redraws on theme switches; a canvas stacked on an earlier overlapping canvas or GPU view (a hover layer) still clears to transparent, since swap chains do blend over each other.
- Feat (`HostAndroid`): `ui:custom:canvas` is a system view, a drawing `View` (`View::new_draw_host`) that replays the HDB1 batch with `android.graphics.Canvas` in points (paths with fill rules, linear gradients, dashes, caps and joins, aligned text, arcs, bitmaps; `ClearRect` is skipped since a view redraws from transparent) or shows `rgba` pixels, and answers `set_batch` / `flush` / `clear` / `stats`. With `input_enabled` it emits the input stream: touches (a drag is claimed from the enclosing scroll views once it passes the slop in a direction `input_wheel` takes, so vertical swipes still scroll the page; touches leave with the finger), two-finger pinches as `Magnify`, mouse hover, scroll axes as wheels, keys with DOM key names and focus.
- Feat (`HostAndroid`): `AndroidSurface::set_appearance(Bool?)` forces the scheme (window background, system-bar icons, the hub's scheme, the session's tokens); every node re-resolves its themed background and text colour (Fabric-styled nodes re-apply their last visuals), and `on_resume` keeps a forced scheme.
- Feat (`HostDom`): `input_enabled` nodes emit the unified `HostEvent::input(InputEvent)` stream like `HostAppKit`: pointer enter / move / down / up / leave / cancel in node-local points (a press captures the pointer and focuses the node), wheel (honoring `input_wheel`; captured wheels `preventDefault`, the rest keep scrolling the page), trackpad pinch (ctrl-wheel) as `Magnify`, keys and focus. The node gets `tabindex="0"` and `touch-action: none`.
- Fix (`HostDom`): a `ZStack` with an engine layout stays a one-cell grid instead of becoming a flex column that lined its layers up; row buttons inside an `HStack` size to their content instead of `width: 100%`; the generic font families (`sans`, `system`, `mono`, `serif`, `rounded`) map to the theme's CSS font stacks instead of being emitted as font names.
- Perf (`UiCanvas`): `FillBand` (0x1C, `DrawBatchBuilder::fill_band(x0, dx, tops, bots, paint)`) fills the region between two piecewise-linear curves sampled on a regular x grid (NaN breaks the band); the same region as `fill_path(band_path(...))`, so every host has a path fallback and `lower_draw_batch` lowers it, but hosts can rasterize it per pixel column. Dense chart lines, areas and ranges use it.
- Perf (`HostAppleCg`): `FillBand` and round-joined solid strokes rasterize in the CoreGraphics batch (per device column, and as capsule unions) and blend straight into the canvas bitmap instead of going through CG's general anti-aliased path fill: a 1214 x 514 px chart plot went from 3–5.7 ms to 0.6–1.3 ms, and from 1.8–2.5 ms to 1–1.4 ms when deeply zoomed (sparse strokes). Text runs (CTLine with its font and color) are cached across frames, and canvas frames hand their bitmap to the layer image without copying it (`cg_render_rgba8_image`). Requires `opraying/objc2` with `CGDrawBatch::fill_band`.
- Perf (`HostAppleCg`): canvases with text replay as one `replay_continue` session (saves and clips stay in the batch instead of `CGContextSaveGState` around each text run), so the bands and strokes after the first label keep blending straight into the bitmap.
- Feat (`UiCanvas`): `CANVAS_DAMAGE_PROP` (`"damage"`) / `CanvasDamage`: a canvas batch can name its frame and, when it differs from an earlier frame only inside a rect, that frame and the rect (`CanvasDamage::partial`, `encode`, `canvas_damage_decode`, `repaint_rect`). The batch still draws the whole frame, so hosts that ignore the prop stay correct.
- Perf (`HostAppKit`, `HostAppleCg`): an AppKit canvas showing the damage's base frame at the same size keeps its pixels and replays the batch clipped to the damage rect (`render_hdb1_to_cg_image(..., base~, repaint~)`, `replay_hdb1_on_cg_context(..., repaint~)`; text that cannot reach the rect is skipped). Requires `opraying/objc2` with `cg_render_rgba8_image(..., base~)`.
- Feat (`UiCanvas`, breaking): HDB1 vector paths. `FillPath` (0x1A) and `StrokePath` (0x1B) carry `PathVerb`s (move / line / quad / cubic / close) and a `CanvasPaint` (solid or linear gradient with N stops); fills take a `FillRule`, strokes a `StrokeStyle` (width, `LineCap`, `LineJoin`, miter limit, dash pattern and offset). Helpers: `path_polyline` (NaN breaks the line), `path_monotone` (monotone cubic, no overshoot), `CanvasPaint::rgb`. `lower_draw_batch` / `flatten_path` lower paths to rects and lines (scanline fill, dash walk, round joins and caps) for renderers without paths.
- Feat (`UiCanvas`, breaking): `DrawText` gains a `TextAlign` (`Left` / `Center` / `Right`; `draw_text(..., align~)`); `x` is the anchor and the host measures the run. The text payload grows by one byte. `estimate_text_advance` / `text_align_left` give the estimate for hosts without metrics.
- Feat (`HostAppleCg`, `HostDom`, `HostGtk`): native paths, gradients, dashes, caps and joins (CoreGraphics via `CGDrawBatch`, Canvas 2D, Cairo) and exact text alignment (CTLine width, `ctx.textAlign`, Pango metrics). Cairo has no miter-limit binding yet.
- Feat (`UiCanvasWebGPU`, `HostWinUI3`, `HostTesting`): replay paths through `lower_draw_batch`; WebGPU and Direct2D align text by the estimate.
- Feat (`UiHostCore`): raw input stream. `InputEvent` (`Pointer` down / move / up / enter / leave / cancel with button, clicks, modifiers and time; `Wheel` with pixel deltas, precision, momentum and phase; `Magnify`; `Key` with DOM key names; `Focus`) travels as the `input_event` custom event (`HostEvent::input` / `as_input`, `encode` / `decode`). Nodes opt in with the `input_enabled` prop; `input_wheel` (`WheelCapture`: `off` / `modified` / `horizontal` / `all`, default `horizontal`) says which wheel events the view takes from the enclosing scroll view.
- Feat (`HostAppKit`): `input_enabled` views stream every pointer, wheel, pinch and key event in view coordinates (y down), track enter / leave, become first responder on click (Tab still moves focus) and report focus; moves outside the view (the window hands them to the first responder) are dropped. Window-level synthetic input for end-to-end tests: `send_mouse_testid` (`WindowMouse`), `drag_testid`, `send_wheel_testid`, `send_key`, `window_point_in_testid`; window-less events are mapped through the view's window.

## 0.1.67

- Feat (`UiGpu`): `set_default_gpu_backend` / `default_gpu_backend`. The `backend` a gpu / canvas view starts with (and returns to when the prop is unset) is the process default, `"native"` unless an app chose another, so an app (or a guest runtime such as holt's `--gpu-backend webgpu`) selects the WebGPU renderer once for every view without each view setting the prop; a view's own `backend` prop still wins. Used by HostAppKit canvas / gpu, HostDom canvas / gpu, HostGtk gpu and HostWinUI3 canvas / gpu.
- Test: `UiGpu/gpu_backend_test.mbt` (default backend normalization).

## 0.1.66

- Fix (`HostGtk`): SF Symbol icons render on any Linux box. `Image` nodes with `ImageSource::Symbol` showed nothing (the source was dropped: `set_paintable(None)`), and `Icon` / button symbols went to the icon theme, where names without a freedesktop mapping (`speedometer`, `recordingtape`, `square.3.layers.3d`, ...) drew GTK's "image-missing" box. Symbols now come from bundled Lucide (ISC) outlines (`icons_symbolic.mbt`, 150 names: the freedesktop table, the HostWin32 Segoe table and the Verx Studio symbols; `scripts/gen-gtk-symbol-icons.mjs` regenerates it), drawn by Cairo in a `GtkDrawingArea` in the widget's CSS `color` at draw time, so tints follow own / inherited classes, selection and dark mode, at the device scale. `Icon` / `Image` nodes are a holder box (theme image or bitmap picture + symbol area). Freedesktop names (`*-symbolic`) still use the icon theme when it has them; anything else draws nothing. `gtk_has_symbol_icon(name)` reports coverage.
- Feat (`HostGtk`): a colour scheme the app sets on the attached device hub (`set_color_scheme`) sets `gtk-application-prefer-dark-theme`, so theme colours behind `ColorToken` classes (`Primary` = `@theme_fg_color`) and GTK's own widgets follow an app in dark mode (a `Primary`-tinted symbol on a dark Verx tab was dark grey on dark).
- Test: `HostGtk/icons_wbtest.mbt` (outline table order and coverage, parser, every outline parses inside the grid, Cairo ink / colour, Icon / Image / Button holders under Xvfb), `gtk_device_sync_wbtest.mbt` (hub scheme -> prefer-dark).
- Feat (`UiCanvas`): `CanvasTextRasterizer` gains defaulted `glyph_grid(size, weight, px_per_dip)` (`CanvasGlyphGrid`: subpixel step and round / floor; default quarter pixels, nearest) and `begin_text_frame()` (id generation; a backend may drop interned state only there). `CanvasRunTable` interns whole runs as one glyph id for backends that rasterize runs.
- Feat (`UiCanvasWebGPU`): glyphs snap to the backend's grid (phases keyed in 1/240 px, `GLYPH_PHASES`); the glyph atlas grows in place (`GlyphAtlas::grow`: 1024 -> `atlas_max_size`, 4096 by default; texture recreated and re-uploaded, slots kept) and evicts everything only at the maximum (`atlas_evictions`); a changed text generation drops shaped runs and the atlas.
- Fix (`HostAppleCg`): `CoreTextCanvasText` matches CoreGraphics text. Glyphs are rasterized white on black in an sRGB RGB context (CoreGraphics applies font smoothing only there, not in alpha-only contexts: the reference had 12-17% more ink) and placed on CoreGraphics' measured glyph grid (origins floored to 1/n px, n = ceil((100/3) / pixel size) in 1 ... 5). Text parity vs CoreGraphics at 2x: 32.05 -> 50.53 dB; the parity test now requires >= 44 dB.
- Fix (`HostWebGPUDom`): `DomCanvasText` rasterizes whole runs with `fillText` under the replay's font and device transform (the browser's shaping, kerning, ligatures and fallback; prefix-`measureText` pens dropped the pair kerning before each glyph). Headless Chrome (Metal) text parity vs Canvas 2D: 30.07 -> 72.39 dB at 2x, 33.45 -> 71.49 at 1x, 30.91 -> 71.97 at 1.5x.
- Fix (`HostGtk`): `PangoCanvasText` rasterizes whole runs with PangoCairo (HarfBuzz shaping and kerning instead of one layout per character) and the Cairo HDB1 replay draws axis-aligned text from the same grayscale run masks (cached per run and quarter-pixel phase), as GTK 4 draws its own text; before, Cairo drew subpixel (LCD) text on ARGB32 surfaces wherever fontconfig enables it, which no R8 atlas can match. Lavapipe text parity vs Cairo at 2x: 22.55 -> 53.76 dB (33.92 against the previous LCD Cairo text).
- Feat (`HostGtk`): `gtk_render_hdb1_to_rgba(w, h, hdb1, scale~)`, the `native` gpu backend's Cairo replay to RGBA (like `HostAppleCg.render_hdb1_to_rgba`).
- Test: `UiCanvas/canvas_text_test.mbt` (grid snapping, run table), `UiCanvasWebGPU` atlas growth / phases / renderer grow-then-evict on `FakeExecutor`, `HostAppleCg` CoreText grid, `HostWebGPUDom/dom_canvas_text_test.mbt`, `HostGtk/gtk_webgpu_parity_test.mbt` (Cairo vs WebGPU on Vulkan, skips without an adapter) and run masks / generation drop in `gtk_gpu_wbtest.mbt`.

## 0.1.65

- Fix (`HostGtk`): the root `GtkFixed` sits in an `EXTERNAL`-policy scrolled window, so content larger than the window is clipped instead of raising the window's minimum size. Before, the window grew, the layout viewport (the root allocation) grew with it and the next layout overflowed again: on X11 / Xvfb, where nothing caps the window, a Verx Studio window crept from 1440x900 to 1823x1368 in 6 s.
- Fix (`HostGtk`): `click_testid` delivers `Press` to buttons synchronously; `gtk_widget_activate` only emits "clicked" after GTK's 250 ms activate timeout, so the caller could not observe the effect.

## 0.1.64

- Feat (`HostGtk`): GTK 4 `ui:custom:gpu` view (`register_gpu_view` -> `GtkGpuRegistry`), the AppKit / WinUI 3 / DOM gpu protocol: `surface_info`, `configure`, `present_rgba`, `present_batch`, `readback_rgba`, `stats`, `set_backend`, `clear`, `ready` / `resize` events and surface callbacks. A `GtkDrawingArea` shows the last frame, a Cairo image surface at the device-pixel size. `backend: "native"` rasterizes HDB1 with Cairo + PangoCairo; `"webgpu"` hands the batch to the installed `GpuBatchRenderer` on a `Readback` surface and paints the frame it delivers (GTK 4 widgets have no native child windows, so a wgpu surface would cover the whole toplevel). Falls back to Cairo with the error in `stats` / `renderer_error_of`.
- Feat (`HostGtk`): `PangoCanvasText`, the Pango `CanvasTextRasterizer` for the WebGPU renderer (per-character pens from `pango_layout_index_to_pos`, A8 PangoCairo coverage masks).
- Feat (`HostGtk`): presentation layer for motion (`model_frame_of`, `set_presentation_opacity` / `_transform` (GtkFixed child transform) / `_size` / `_paint` (per-node CSS) / `_interactive`, `request_frame` on the GTK frame clock, `reduce_motion` = `GTK_REDUCE_MOTION=1`) and `click_testid` (activates buttons through GTK) for automation.
- Feat (`HostMotionGtk`, new): `GtkMotion`, the sampler-driven `HostMotionOps` bridge for GTK 4 (frame / visual / presence / retire animations on the GTK frame clock), like `HostMotionWinUI3`. Attach in `UiGtk.mount_window(setup=...)`.
- Feat (`UiGpu`): `set_gpu_readback_sink` / `deliver_gpu_readback`, how `Readback` frames reach the view that asked for them.
- Fix (`HostWebGPU`): `Readback` surfaces are created with `COPY_SRC` usage (wgpu rejected the readback copy and aborted) and `present_readback` forwards frames to `deliver_gpu_readback` (it dropped them).
- Test: `HostGtk/gtk_gpu_wbtest.mbt` (Cairo, readback renderer, fallback, `present_rgba`, Pango masks; runs under Xvfb), `HostMotionGtk` tests, `HostWebGPU` readback-sink GPU test, `UiGpu` sink test. `scripts/ci.sh` runs `HostMotionGtk` on Linux.

## 0.1.63

- Fix (`HostDom`): `ui:custom:canvas` sizes from the CSS box when the session has no layout frame (the browser lays the page out), like the gpu view since 0.1.62. A flex-grown canvas had no size, so it never painted and its `stats` reported `0x0`. A `ResizeObserver` repaints the retained batch at the new size and emits `resize` (logical width, height).
- Feat (`UiCanvas`): `canvas_stats_size(json)` reads the drawn `(width, height)` back from a canvas `stats` reply, for callers that build a batch for the view's size when it has no `last_frame`.
- Test: `canvas_stats_size` round trip / zero size / malformed JSON.

## 0.1.62

- Feat (`HostWebGPUDom`, new, js): the portable `UiCanvasWebGPU` renderer in the browser. `WebGpuDomHub::request(on_ready, on_error)` acquires `navigator.gpu` (one `GPUDevice` for every view), `install()` registers it as the `"webgpu"` `@UiGpu.GpuBatchRenderer`; each DOM gpu / canvas view's `<canvas>` becomes a `getContext("webgpu")` surface (UNORM twin of an `*-srgb` preferred format, premultiplied alpha), reconfigured on resize. `DomCanvasText` shapes with `measureText` and rasterizes glyph coverage with `fillText` on an `OffscreenCanvas`. `webgpu_dom_available()` probes the page.
- Feat (`UiGpu`): `GpuNativeSurface::DomCanvas(key)`, a HostDom canvas by its registry key.
- Feat (`HostDom`): gpu and canvas views honour the `backend` prop like AppKit / WinUI 3. `ui:custom:gpu` gains `present_batch` (replies the op count), a retained `batch` prop re-presented on resize, `set_backend`, `stats` (`renderer`, `frames`, `last_ms`, `error`) and `readback_rgba`; `ui:custom:canvas` `stats` adds `gpu_backend` / `renderer`. Native draws with Canvas 2D, which is also the fallback while the WebGPU renderer has not taken the canvas (a `<canvas>` keeps its first context, so a canvas bound to WebGPU never mixes in Canvas 2D). `dom_canvas_register_element` / `dom_canvas_present_hdb1` / `dom_canvas_snapshot_rgba` present HDB1 into any canvas (offscreen parity / benchmarks).
- Fix (`HostDom`): gpu views size from the CSS box (`ResizeObserver`) when the session has no layout frame. With DOM layout every gpu view reported `0x0` and `surface_info` / presents fell back to the props or nothing.
- Test: `HostDom/dom_gpu_backend_wbtest.mbt` (backend routing, fallback, context lock, key registry), `HostWebGPUDom/webgpu_dom_hub_wbtest.mbt`; `scripts/ci.sh` runs the `HostWebGPUDom` js tests.

## 0.1.61

- Fix (`HostAppKit`, `HostWinUI3`): canvas `stats` JSON reports the selected renderer backend as `gpu_backend`. 0.1.59 appended a second `backend` key, so the object held `"backend":"winui3-d2d"` and `"backend":"webgpu"` at once; `backend` is again only the host canvas implementation.

## 0.1.60

- Fix (`HostAppKit`): the WebGPU renderer of `ui:custom:gpu` presents into its own full-size `CAMetalLayer` sublayer instead of the view's layer. Once CoreGraphics frames had been assigned to a layer's `contents`, Core Animation never showed the drawables wgpu presented to it, so `backend: "webgpu"` frames rendered and presented without error but the view stayed empty. Switching back to `native` removes the sublayer.
- Fix (`HostWebGPU`): surfaces are configured with the UNORM twin of an `*-srgb` preferred format (Metal prefers `bgra8unorm-srgb`). HDB1 colours are already sRGB-encoded and blended in that space, as by CoreGraphics / Direct2D; an sRGB target encoded them a second time and washed every frame out (e.g. 240,245,252 became 248,250,254).
- Feat (`HostWebGPU`): `WebGpuCanvasHub::region_paths` (how each view region reaches its surface: `direct`, `copy`, `readback`, `-occluded`) and `set_clear_color` (frame clear colour, transparent by default).

## 0.1.59

- Feat (`UiCanvasWebGPU`, new): one portable GPU renderer for `"HDB1"` draw batches on WebGPU (`opraying/webgpu`, native + js). Every `DrawBatchCmd` becomes one 96-byte instance of a single instanced-quad pipeline: rects / strokes / lines (box-filter coverage, lines baked into a rotated affine), round rects / circles / arcs (analytic SDF fill and band coverage), glyphs (R8 atlas) and bitmaps (premultiplied, LRU of 16 textures); `ClearRect` uses a second blend state. Transforms are per-instance affines with analytic AA (`1/sqrt|det|`); clips are an analytic chain (inverse affine + rect + radius + parent) in a storage buffer, pixel-aligned rect clips become scissor only. Draw calls split only on pipeline / texture / scissor changes; instance, clip and uniform buffers and the atlas persist across frames. Text is shaped and rasterized by a host `CanvasTextRasterizer` into a shelf-packed atlas (quarter-pixel phases, dirty rows uploaded once per frame). `rgba_diff` and `canvas_parity_scenes` support pixel parity tests.
- Feat (`HostWebGPU`, new, native): `WebGpuCanvasHub` (one wgpu-native device for all views; regions on `CAMetalLayer`, WinUI 3 `SwapChainPanel` or `HWND`) exposed as a `@UiGpu.GpuBatchRenderer`, and `WebGpuOffscreen` (headless render + readback).
- Feat (`UiGpu`): backend selection protocol. Gpu / canvas views take a `backend` prop (`"native"` | `"webgpu"`); apps `install_gpu_batch_renderer` once and select per view, native stays the default and the fallback when nothing is installed or the renderer fails. `surface_info` reports the active `renderer`.
- Feat (`UiCanvas`): `CanvasTextRasterizer` (shape + per-glyph coverage) with `NoCanvasText` / `BoxCanvasText`.
- Feat (`HostAppleCg`): `CoreTextCanvasText` (CoreText shaping with fallback runs, Helvetica Neue like the CG replay, smoothed 8-bit glyph coverage).
- Feat (`HostAppKit`): `ui:custom:gpu` `present_batch` (CoreGraphics, or the installed WebGPU renderer on the view's `CAMetalLayer`), `stats`, `set_backend`; `AppKitGpuRegistry::present_batch` / `renderer_of` / `last_present_ms_of` / `set_backend`. `ui:custom:canvas` honours `backend` with a `CAMetalLayer` sublayer.
- Feat (`HostWinUI3`): gpu and canvas views honour `backend`: WebGPU (D3D12) presents into the same `SwapChainPanel` through an `ISwapChainPanelNative` proxy that applies the `1/scale` swap chain matrix; Direct2D takes the panel back on `native`. `DirectWriteCanvasText` (Segoe UI + fallback faces, grayscale glyph-run analysis). `WinUI3GpuRegistry::renderer_of` / `renderer_error_of` / `set_backend`; `stats` reports `renderer`.

## 0.1.58

- Feat (`HostWinUI3`): `ui:custom:canvas` is a real Direct2D canvas. Each canvas node is a `SwapChainPanel` with a DXGI composition swap chain (FLIP_SEQUENTIAL, premultiplied alpha, sized in physical pixels with a `1/scale` matrix transform) and one shared D3D11 (WARP fallback) + D2D 1.1 device context; HDB1 is planned in MoonBit (`plan_d2d_ops`: Save / Restore, transforms, alpha, rect / round-rect clips) and drawn in `winui3_d2d.cpp` (rects, round rects, lines, circles, arcs, DirectWrite text on the baseline, RGBA bitmaps, `ClearRect`). Resize and DPI changes re-render; `stats` reports `backend: "winui3-d2d"`, `render_ms` the last frame's CPU time. It replaces the 0.1.54 "Canvas unavailable" placeholder, which stays as the per-node fallback without a D3D device.
- Feat (`HostWinUI3`): `register_gpu_view` backs the `UiGpu` `ui:custom:gpu` view with the same swap chain: `surface_info` / `configure` / `present_rgba` / `clear` / `stats`, `ready` / `resize` events and `gpu:info`, as on AppKit and Dom, plus `present_batch` (HDB1 drawn by Direct2D). `WinUI3GpuRegistry` exposes device / adapter / WARP and per-node present counts and times.
- Fix (`HostWinUI3`): labels take an inherited text colour (`text-*` on an ancestor), like AppKit. A label in a `bg-primary text-primary-foreground` chip or button fell back to the theme foreground and drew dark text on the accent fill.
- Feat (`HostWinUI3`): `WinUI3Surface` notifies scale listeners when the window DPI changes.

## 0.1.57

- Feat (`HostMotionWinUI3`, new): WinUI 3 motion bridge. `WinUI3Motion::attach(surface)` registers `HostMotionOps[Int32]` on a `WinUI3Surface` (call it from the `setup` hook, before `host_ops()` is captured). Frame (FLIP), visual, presence enter / exit (retire) and matched-geometry transitions are sampled by `@MotionUi.SamplerBackend` (the same `MotionCurve` springs and timing curves as the Core Animation hosts) on the WinUI frame clock (`CompositionTarget.Rendering`, only while something animates) and written to XAML each frame: `Opacity`, `Position` + `AffineTransform` through the composition-backed `UIElement.TransformMatrix` facade (no layout pass), `Bounds` as `Width`/`Height`, and background / corner radius / border paint. Settled channels restore the model value, retiring nodes stop hit testing, and reduce motion (Windows "Animation effects" off) snaps. `stats()` reports animation counts plus `frames`, `samples`, `active` and `peak_active`; `set_speed` slows playback for inspection. Without it every `with_motion` / `with_presence` / `with_matched_geometry` transition snapped on Windows.
- Feat (`HostWinUI3`): presentation API for motion backends: `model_frame_of`, `reduce_motion`, `set_presentation_opacity` / `_transform` / `_size` / `_paint` / `_interactive` and `reset_presentation_paint`. `apply_visuals` keeps the model opacity so a presence fade restores it instead of forcing `1.0`.

## 0.1.56

- Feat (`HostWinUI3`): `NativeKind::Image` is a real WinUI 3 `Image`. `ImageSource::RawBytes` (PNG / JPEG) and `FilePath` decode into a `Microsoft.UI.Xaml.Media.Imaging.BitmapImage` (`IBitmapSource::SetSource` over `CreateRandomAccessStreamOverStream`), `ImageSource::Symbol` renders the Segoe Fluent Icons glyph (tinted like `Icon`, sized to the frame), and `ImageFit` maps to `Image.Stretch`. Images fell into the generic empty `Border`, so `@UiNative.image` (e.g. Verx Studio's Live PNG preview and toolbar icons) rendered nothing on Windows.
- Fix (`HostWin32`): the SF Symbol -> Segoe table maps `keyboard`, `network`, `rotate.3d`, `speedometer`, `recordingtape`, `checkmark.shield`, `waveform.path.ecg`, and `square.3.layers.3d`; an unmapped name on a WinUI 3 `Image` now draws nothing instead of the raw name as tofu in the icon font.

## 0.1.55

- Fix (`HostUIKit`): scroll inertia, touch responsiveness, and deferred scroll parity with `HostAppKit`. `UIScrollView` is configured with `delaysContentTouches=false`, `canCancelContentTouches=true`, `directionalLockEnabled=true`, and `keyboardDismissMode=.interactive`; `didScroll` emissions are deduplicated; programmatic offsets queue in `pending_scrolls` and are re-applied in `commit()`; and layout flushes never overwrite `contentOffset` while the user is `tracking || dragging || decelerating`, so 2 Hz live snapshots and virtual lists no longer kill inertia and rubber-band bounce.
- Feat (`HostUIKit`): `host_ops()` wires `apply_layout` (padding + border insets on `Label`/`Paragraph`/`TextField`) and `leaf_baseline` (`UIFont.ascender + insets.top`). Visuals support `text.max_lines`, the outer `BoxShadowSpec`, `OutlineSpec` (`CAShapeLayer`), linear `GradientSpec` (`CAGradientLayer`), and `backdrop_filter` blur (`UIVisualEffectView`).
- Fix (`HostUIKit`): `bounds_mirror_layers_of` also returns the `RowButton` hit `UIButton` layer, the gradient layer, and the backdrop-blur view layer, so `Bounds` motion resizes them in lockstep with the node.
- Fix (`HostUIKit`): `PressedSurface` / `PressedOpacity` updates while a `RowButton`/`Button` is held repaint the pressed chrome and alpha immediately (and `PressedOpacity` is clamped to `[0, 1]`), matching `HostAppKit`.

## 0.1.54

- Fix (`HostWinUI3`): `measure_text` rounds its line-height floor up to whole pixels (`(size * 1.35).ceil()`, `(size * 1.42).max(16).ceil()`). The 16.2 px height of 12 px text rounded to 17 px in the leaf but 16 px in its container, so `--audit-layout` reported text rows overflowing their parents (`ui-playground`: `issues=9 out_of_bounds=9`, now `issues=0`).
- Feat (`HostGtk`): `ui:custom:canvas` is a host system view. A `GtkDrawingArea` replays the `"HDB1"` batch with Cairo (rects, rounded rects, lines, circles, arcs, clips, transforms, alpha) and PangoCairo (text), and paints `DrawBitmapRgba` / `rgba` pixels. It supports `set_batch` / `flush` / `clear` / `stats` and emits `rendered`. Linux logged `unknown custom view "ui:custom:canvas"` and rendered an empty view.
- Feat (`UiCanvas`, `HostWinUI3`, `HostWin32`): `canvas_placeholder_spec` registers `ui:custom:canvas` on the Windows backends as a "Canvas unavailable on …" label sized by the canvas's `width`/`height`, instead of an empty unknown view. `docs/system-views.md` has the per-backend canvas matrix and the Direct2D plan.

## 0.1.53

- Fix (`HostUIKit`): `RowButton` brings its hit `UIButton` above non-interactive children (while keeping interactive descendants on top) and `Label`/`Paragraph`/`Divider`/`Icon`/`Image` default to `userInteractionEnabled = false`, so tapping anywhere on `RowButton` text/interior registers reliably instead of being swallowed.
- Fix (`HostUIKit`): `UIPanGestureRecognizer` reports view-local `location_in_view(Some(node.view))` matching `HostAppKit`, and `PanThreshold(<= 0.0)` attaches a non-cancelling `UITapGestureRecognizer` so zero-threshold pan targets respond to single taps with accurate local coordinates.

## 0.1.52

- Fix (`HostUIKit`): the surface scale (`viewport_size` and so the device hub's `dimensions.scale`, canvas and GPU backing stores, scroll landing) is the window's display scale (`traitCollection.displayScale`, else `screen.scale`) via the new `UIKitSurface::display_scale`. It read `UIWindow.contentScaleFactor`, which stays 1 for a window that does not draw itself, so guests saw `scale=1` on 3x iPhones and canvases rendered at 1x.

## 0.1.51

- Fix (`HostMotionDom`): draw `Rect`, `Ellipse`, `Text`, and `clip` regions in `[0, w] x [0, h]` relative to `n.world` (which already applies `Matrix::translate(-anchor.0 * size.0, -anchor.1 * size.1)` in `MotionCore/frame.mbt`), removing the double-anchor shift so pills, switches, timers, and text align 1-to-1 with `HostMotionAppKit`.

## 0.1.50

- Fix (`HostMotionDom`): composite `mask_of` nodes via scratch offscreen `<canvas>` (`source-over` mask alpha followed by `source-in` target draw), so masked vector scenes such as gradient progress rings render identically to CoreAnimation.

## 0.1.49

- Fix (`UiHost`): the root of the style cascade no longer inherits black text. Text without an own or inherited colour keeps `color_explicit = false` and a transparent colour, so backends fall back to the platform's scheme-aware default (`labelColor` on UIKit / AppKit, the GTK theme, …). Plain labels on iOS stayed black after switching to dark mode. Inherited colours (`text-*` on an ancestor) are unchanged. `resolved_visual_colors` uses the scheme's default text colour for such nodes.
- Fix (`HostUIKit`): a trait change (dark / light) no longer clears the background and corner radius of custom views (system views such as `text_area`'s `UITextView`, view plugins) that have no surface; the text area lost its background after a dark → light round trip.
- Fix (`HostGtk`): the colour scheme and high-contrast flag read `GTK_THEME` (`Adwaita:dark`, `Adwaita-dark`, `HighContrast`) when it is set, as GTK does, before `gtk-theme-name`.
- Fix (`UiHostCore`): `decode_host_prop("padding", Num(n))` is `Padding(Insets::all(n))`. A numeric `padding` (`padding: 12` from a guest) was dropped, so containers and `glass_view` ignored it on every backend.

## 0.1.48

- Fix (`HostMotionAppKit`): avoid resetting interactive scene `bool:*` / `number:*` / `choice:*` inputs back to stale unchanged props after a pointer click inside `MotionView` (`Live::bound_*` diff-guard + stop marking `live.dirty = true` on pointer events).
- Feat (`HostMotionDom`, `HostDom`): add `DomNativeSurface::document()` and `HostMotionDom::MotionHost` (Face-A vector scene host rendering `@MotionWidget.Controller` / `@MotionCore.Frame` scenes onto HiDPI HTML5 Canvas2D with pointer hit-testing, clips, gradients, path morphing, trim arcs, replicators, and rAF loop).

## 0.1.46

- Fix (`HostMotionAppKit`): check `live.view.is_flipped() || layer.is_geometry_flipped()` before clearing `stage.container`'s `isGeometryFlipped`, preventing AppKit child views inside flipped `NSView` trees from double-flipping vector scenes (`Save` checkmark badge) upside down.
- Align upgraded Ring-0/Kernel dependencies: `opraying/taffy@0.3.15`, `opraying/reactive@0.1.7`, `opraying/tailwind@0.5.12`, and `opraying/fabric@0.5.25`.

## 0.1.45

- Fix (`HostMotionAppKit`, `HostMotionUIKit`, `HostAppKit`, `HostUIKit`):
  - Upgrade `Residual` `animate_frame` changes to `FromPresentation` whenever a folded non-additive `ui.<keyPath>` animation is already active, and persist `mirror_backend` for `bounds_mirror_layers_of` so rapid-click toggling (4+ clicks in flight) never teleports layout siblings or desynchronizes mirror borders/clips.
  - Replace `layer.set_z_position(-100.0)` on retiring views with `AppKitSurface::send_to_back` / `UIKitSurface::send_to_back` so exiting children stay behind active siblings while remaining visible above opaque parent `backgroundColor`.

## 0.1.44

- Feat (`HostWinUI3`): WinUI 3 parity for holt's Windows renderer.
  - `secure_field`: `__secure` (and legacy `secure`) text fields swap in a `PasswordBox` with the same value, placeholder and `Edit` events.
  - `apply_visuals`: label and control text colour (when explicit), font size and weight, backgrounds (labels too), per-side border widths and colour, corner radii and opacity. Styled control backgrounds without a text colour get a contrasting foreground and placeholder colour, so light `bg-*` controls stay readable in dark mode.
  - `set_dark_theme` keeps styled backgrounds (`winui3_node_fill`: the visuals background wins over semantic tokens and the transparent default) and sets the immersive dark caption.
  - DPI: `viewport_size`, `set_viewport_size` and the device hub use the real window scale (`GetDpiForWindow`), refreshed on `WM_DPICHANGED` and `SizeChanged`; `dpi_scale()`.
  - Environment: a `SetWindowSubclass` hook on `WM_SETTINGCHANGE` / `WM_THEMECHANGED` / `WM_SYSCOLORCHANGE` / `WM_DPICHANGED` follows the OS theme, reduce motion and high contrast and pushes them into the attached `HostDeviceHub`. New `is_dark_mode()` and `bind_window_lifecycle(surface, on_relayout~, on_dark_mode~, on_reduce_motion~)` (same shape as HostWin32), used by `mount_session`, which now also sets the session's dark / reduce-motion state.
  - `set_on_closed` (`Window.Closed`). The event QueryInterfaces its handler for the delegate IID (`TypedEventHandler<IInspectable, WindowEventArgs>`) before invoking it, so it is subscribed with `uin_winui3_subscribe_event_iid`; a handler that only answers `IUnknown` / `IAgileObject` makes the window ignore `WM_CLOSE`.
  - `run_host_effect`: `window_title`, `copy_clipboard`, `open_url`, `native_alert` (plus `status_bar_style` / `accessibility_announce` / `back_exit`), with HostWin32's names and return strings.
  - Frame clock: `request_frame` runs on `CompositionTarget.Rendering` (unsubscribed when idle), falling back to the 16 ms timer; `frame_clock()`.
  - System views: `stepper` → `NumberBox` (inline spin buttons), `date_picker` → `CalendarDatePicker` + 24-hour `TimePicker`, `color_well` → swatch `Button` + `ColorPicker` flyout, each registered only when its class activates (fallback otherwise). See `docs/system-views.md`.
  - Testing: `node_by_testid`, `text_by_testid`, `click_testid`, `snapshot_json`; `set_scroll_offset` host op.

## 0.1.43

- Feat (`UiHostCore`, `HostAppKit`, `HostDom`): add native `NSCursor` prop + `resetCursorRects` + `openHand`/`closedHand` drag cursor support (`cursor` / `drag_cursor` supporting both CSS tokens and AppKit names like `colResize` / `openHand` / `closedHand`), trackpad pinch (`magnifyWithEvent:`) & `Cmd+wheel` typed `ZoomGesture` forwarding (`zoom_enabled` + `HostEvent::zoom`, plus Web `wheel` parity in `HostDom`), and cross-process `IOSurface` ID publishing & zero-copy `CALayer` / `CAMetalLayer` / `MTLTexture` import helpers (`AppKitIOSurfacePublisher`, `AppKitSurface::publish_window_iosurface`, `present_iosurface_id_on_layer`, `import_iosurface_as_mtl_texture`, and `ui:custom:gpu` `iosurface_id` / `present_iosurface`).

## 0.1.42

- Consolidate animation stepping onto `opraying/motion`: replace the 8ms Euler loop in `UiHostCore/animation.mbt` (`AnimValue::step`) with exact closed-form `@MotionCore.Spring::motion`, add `spring_velocity_for_delta` / `anim_spring_with_velocity`, and enforce 0 main-thread frame/style stepping when `HostMotionOps` is attached.
- Fix scroll-aware screen coordinate conversion (`parent_screen_origin`) for `presentation_frame_of` and cross-container `matched_geometry` inside `Scroll` containers (`UiHost/layout_engine.mbt`, `UiHost/session.mbt`), and expose `UiHostSession::cancel_motion_of`.
- Extend `HostMotionOps` with `sync_keyframe_animation` (`animate-spin`, `animate-pulse`, `animate-bounce`, `animate-ping`, `animate-none`) across `HostMotionAppKit`, `HostMotionUIKit`, `HostMotionDom` (+ `@keyframes` in `HostDom/styles.mbt`), and `HostMotionSampler`.
- Align `HostUIKit` / `HostMotionUIKit` (`bounds_mirror_layers_of`, `set_clock_origin`, retiring `set_user_interaction_enabled(false)` + `z_position(-100.0)`), `HostMotionDom` (`data-open`/`data-closed`/`data-starting-style`/`data-ending-style`/`inert`), and `HostMotionSampler` (`playback_rate`, `clock`/`advance_to`, `on_retire_start`).

## 0.1.41

- Fix (`HostAppKit/controls.mbt`): capture `origin_win_x/y` + `origin_local_x/y` + `y_sign` on `mouseDown` (`phase == 0`) inside `dispatch_container_pan_mouse` and `dispatch_interactive_mouse` so moving/resizing dragged split dividers emits monotonic `PointerMove` deltas instead of feedback-cancelling against shifting `view` bounds.
- Fix (`HostAppKit/controls.mbt`, `appkit_props.mbt`, `appkit_tree.mbt`): make `container_overflow_hit_test` enforce all 4 `@AppKit.PointerEvents` modes (`None_`, `BoxNone`, `BoxOnly`, `Auto`), set internal `NSImageView` to `PointerEvents::None_`, extend `PanEnabled(en)` to `Image | Custom(_)`, and guard disabled `Custom(_)` pointer events.

## 0.1.40

- Fix (`UiHost/session.mbt`): clear host `TestId` immediately when retiring a subtree in `will_retire_host_node` so retiring views disappear from `by_testid` lookups immediately, and track active retirements per parent (`retiring_by_parent`) to idempotently finalize them when an ancestor container is destroyed before retirement finishes (preventing retired subviews from leaking into recycled containers).
- Fix (`HostAppKit/appkit_tree.mbt`): guard `AppKitSurface::should_recycle` on `node.children.is_empty()` so views still holding retiring child subviews are never pushed into the recycle pool.
- Fix (`HostMotionAppKit/appkit_motion.mbt`): set `PointerEvents::None_` on retiring views so they cannot intercept clicks during exit animations.

## 0.1.39

- Fix (`UiHost/session.mbt`): convert exited `matched_geometry` presentation frames into root-space coordinates recursively (`record_engine_matched_exits` + `parent_abs_origin`) before detaching so cross-container FLIP transitions start from the true ancestor-offset frame instead of `(0, 0)`.
- Feat (`UiHost/session.mbt`): add `UiHostSession::presentation_frame_of` and `UiHostSession::animate_frame_imperative` to expose unified root-space frame reads and imperative compositor forwarding.
- Fix (`HostAppKit`, `HostMotionAppKit`): add `AppKitSurface::bounds_mirror_layers_of`, `AppKitMotion::set_clock_origin`, synchronized `Bounds` residual animations across `clip_container`/`backdrop_view`/`border_box`/`cover_layer`, and `zPosition = -100.0` recession for retiring views.

## 0.1.38

- Fix (`UiHost/layout_engine.mbt`): call `engine.tree.mark_dirty(lid)` instead of `set_node_context` for `Custom(_)` views on `content_dirty` so Taffy keeps `LeafContext = None` identical to fresh layout computation (`assert_layout_cache_parity` 0 diffs).

## 0.1.37

- Perf (`UiHost/layout_engine.mbt`): cache leaf measurements for `Custom(name)` views in `leaf_measure_cache` (with invalidation on `Custom` prop changes) and deduplicate redundant `(host.bring_to_front)` calls for already-pinned scroll sticky headers.
- Perf (`UiHost/system_view_fallback.mbt`): add 1-entry MRU lookup cache for `SystemFallbackState` callbacks and reuse cached part measurements in `set_frame` until props change.
- Perf (`UiHost/session.mbt`): add equality guard in `set_prop_on_node` for unchanged immutable props (preserving controlled props, custom views, and scroll offsets).
- Deps: align `reactive@0.1.6`, `taffy@0.3.14`, `fabric@0.5.23`, `objc2@0.9.7`, `linux@0.1.12`, `jni@0.1.13`, `win32@0.1.19`, `host-value@0.2.0`.

## 0.1.35

- Feat: add frame-to-frame layout stability audit gate in `HostTesting/sizes_steady.mbt`:
  - `SizesSteadyAudit` (`new`, `exempt`, `step`, `faults`, `reset`), `SizesAxis` (`Width`, `Height`, `Left`, `Top`), `SizesFaultKind` (`Jump`, `VelocitySpike`, `Reversal`), and `SizesFault` detecting unexpected jumps, velocity spikes, and sawtooth reversals across settled frames while honoring `exempt` node IDs and `input_active` / `input_grace_ms` grace windows.
- Feat: add `HeldKeySet` and Win32 IME key pairing helpers in `UiHostCore/non_mod_keys.mbt`:
  - Fixed 32-slot sentinel-free physical key set (`down`, `up`, `clear`, `contains`, `count`, `seq`, `keys_snapshot`) supporting `0` (`kVK_ANSI_A`), OS auto-repeat dedup, monotonic `seq`, and blur/hide `clear`.
  - `win32_is_modifier_vk` and `win32_phys_key` (9-bit hardware scancode pairing for `VK_PROCESSKEY = 0xE5` IME keydown/keyup events).

## 0.1.34

- Feat: add next-gen UX craft audit gates in `HostTesting/craft_audit.mbt`:
  - `unasked_frame_faults` / `assert_quiet_at_rest` (`UnaskedLayoutPass`, `UnaskedRectDrift`) detecting idle layout passes or rect drift with zero input.
  - `contrast_faults(min_ratio~ = 3.0)` (`ContrastFault`, `wcag_contrast_ratio`, `wcag_relative_luminance`, `UiHostSession::resolved_visual_colors`) checking WCAG 2.1 contrast of visible styled text against composited ancestor backgrounds (excluding `ChromeMode::System`).
  - `focus_visible_faults` (`FocusNotVisible`, `UiHostSession::focused_node_id`, `UiHostSession::is_dark_mode`) verifying focused nodes remain live, visible, non-zero-size, and unclipped.
  - Refined `scroll_faults`: `Scroll` containers (or enclosing ancestors) with an explicit fixed height/width along the scroll axis (e.g. `h-[340px]`) are recognized as bounded rather than false-positiving.

## 0.1.33

- Feat: `HostAndroid` registers native system views: multi-line `EditText` (`text_area`), `RadioButton` kept controlled (`radio`), `NumberPicker` mapping `min` / `max` / `step` onto integer positions (`stepper`), a compact button opening `DatePickerDialog` / `TimePickerDialog` (`date_picker`), and a translucent rounded `FrameLayout` (`glass_view`; no `RenderEffect`, which would blur the children). `color_well` keeps the fallback. `__secure` sets the password input type.
- Feat: `HostGtk` registers native system views: `TextView` in a `ScrolledWindow`, a grouped `CheckButton` radio, `SpinButton`, a `MenuButton` popover with `Calendar` and hour/minute `SpinButton`s, `ColorDialogButton`, and a `Fixed` glass container with CSS alpha materials. `__secure` sets `Entry` visibility.
- Feat: `HostWin32` registers native system views: `ES_MULTILINE` edit, `BS_RADIOBUTTON`, up-down control with a buddy edit, date-time picker (`DTM_SETFORMATW` per mode), and a button opening `ChooseColorW`. `glass_view` keeps the fallback. `__secure` toggles `EM_SETPASSWORDCHAR`. Missing commctrl / winuser constants are defined locally.
- Feat: `HostWinUI3` registers `text_area` (`TextBox` with `AcceptsReturn`) and `radio` (`RadioButton`). The other views keep the fallback until `NumberBox`, `CalendarDatePicker`, `TimePicker`, `ColorPicker`, `PasswordBox` and `AcrylicBrush` are bound.
- Feat: `UiHostCore` wire helpers for native pickers: `date_wire_fields` / `date_from_wire_fields` (UTC calendar fields), `stepper_max_index` / `stepper_value_at` / `stepper_index_of` (integer stepper positions), `format_stepper_wire`, `hex_color_channels` / `hex_color_from_channels`.
- Docs: `docs/system-views.md` matrix covers Android, GTK4, Win32 and WinUI3, with per-backend notes.

## 0.1.32

- Feat: system extended views (`ui:custom:text_area`, `radio`, `stepper`, `date_picker`, `color_well`, `glass_view`) no longer render as an empty view on backends that do not register them. `UiHostSession` installs the portable `UiHost.system_view_fallback_spec` on first use. The fallback is a plain container whose spec-owned parts use only standard host kinds (`Checkbox` with radio semantics, `Button`/`Label`/`Button` stepper, ISO-validated `TextField` date, swatch + hex `TextField` color well, `SubtleCard` `VStack` glass), and it emits AppKit's event shape (`Edit`, `Press`, `ChangeNum`, `ChangeNum(epoch_ms)`, `ChangeStr("#rrggbb")`). New `UiHostSession::has_native_view` / `is_fallback_view`. Unknown names keep the one-time dev diagnostic.
- Feat: `UiHostCore` system view vocabulary and wire helpers: `system_view_names`, `is_system_view`, `format_date_wire`, `parse_date_wire` (UTC, rejects impossible dates), `normalize_hex_color`, `date_mode_from_code`.
- Feat: `HostDom` registers native mappings for all six (`<textarea>`, `<input type=radio>` kept controlled, `<input type=number>`, `<input type=date|time|datetime-local>`, `<input type=color>`, `div.uin-glass` with `backdrop-filter`) and maps `secure_field`'s `__secure` to `type=password`.
- Feat: `HostUIKit` registers `UITextView`, `UIStepper`, compact `UIDatePicker`, `UIColorWell` and `UIVisualEffectView` (`UIGlassEffect` on iOS 26, else `UIBlurEffect`) mappings. `radio` uses the fallback. `__secure` now sets `secureTextEntry`.
- Docs: `docs/system-views.md` per-backend support matrix and fallback contract.

## 0.1.31

- Feat: add `HostTesting` multi-frame recorder & RGBA diff telemetry (`RgbaDiffSummary`, `diff_rgba_frames`, `diff_rgba_frames_resized`, `count_non_uniform_rgba`, `FilmFrameReport`, `FilmReport`, `FilmRecorder`) running deterministic `advance_frame_ms`, `light_audit`, and `layout_cache_parity_diffs` across `native+js`.
- Feat: add `HostAppKit::AppKitFilmRecorder` (`appkit_film.mbt`) and `AppKitSurface::set_viewport_size`, capturing real offscreen Retina PNG frames (`frame_000.png..frame_00N.png`), consecutive `NSBitmapImageRep::to_rgba_bytes()` pixel diffs, high-res `relayout_us`, and `<out_dir>/film_report.json`.
- Feat: every platform backend keeps `HostDeviceHub` in sync with its OS (each mapping is a small pure function with a unit test; observers are torn down by `close`):
  - `HostUIKit`: `AppState` from `UIApplicationDidBecomeActive` / `WillResignActive` / `DidEnterBackground` / `WillEnterForeground` (seeded from `applicationState`), `WindowActive` from `UIWindowDidBecomeKey` / `DidResignKey` (seeded from `isKeyWindow`).
  - `HostAndroid`: `WindowActive` from `ViewTreeObserver.OnWindowFocusChangeListener` (seeded from `Activity.hasWindowFocus`).
  - `HostWin32`: `WindowActive` from `WM_ACTIVATE` (seeded from `GetForegroundWindow`), `LayoutDirection` from the UI language (`GetUserDefaultUILanguage`; Arabic- / Hebrew-script languages are `Rtl`).
  - `HostGtk`: `ColorScheme` (`gtk-application-prefer-dark-theme` or a `*-dark` theme), `Accessibility` (`gtk-enable-animations`, `HighContrast` themes), `LayoutDirection` (`direction-changed`), and for window-backed surfaces `WindowActive` / `AppState` (`is-active` / `suspended` / `visible`).
  - `HostWinUI3`: new `WinUI3Surface::attach_device_hub` (called by `mount_session`) syncs `Dimensions` (`Window.SizeChanged`, which also resizes the viewport and relayouts), `SafeArea`, `ColorScheme` (surface theme / `set_dark_theme`), `Accessibility` (reduce motion, re-polled on activation), `LayoutDirection` (root `FlowDirection`), `WindowActive` (`Window.Activated`) and `AppState` (`Window.VisibilityChanged`). The universal WinRT delegate in `winui3_brush.c` can now latch an Int32 / `Size` event-args getter before dispatch (`uin_winui3_subscribe_event_args`).
  - `HostDom`: `ColorScheme` (`prefers-color-scheme`, honoring a `data-uin-theme` override), `Accessibility` (`prefers-reduced-motion`, `prefers-contrast` / `forced-colors`), `LayoutDirection` (computed `direction`, `<html dir/lang>` mutations), `AppState` (`visibilitychange` / `pagehide` / `pageshow`), `WindowActive` (`focus` / `blur`).

## 0.1.30

- Fix: `UiHostSession::compute_fresh_layout_rects` now reads `live.resolved_layout` / `fabric_base_layout(live)` and `my_align` in its `Scroll` subpass (matching `layout_scroll_subpass`), instead of calling `readonly_layout_style_for` (which intentionally zeroes outer `Scroll` viewport padding). Eliminates spurious layout-cache parity diffs on padded `Scroll` trees (such as `mbt-design-studio` `StudioApp`).

## 0.1.29

- Deps: `opraying/taffy` 0.3.13 (flexbox skips the hypothetical cross-size probe of stretched items in a single-line container with a definite cross size: a padded row in a fixed-width column is laid out 3 times per pass instead of 6).
- Docs: corrected the 0.1.27 numbers below. The ≈1 ms / ≈0.1 ms figures came from a probe that alternated between two sizes and so hit Taffy's cache; a resize to a new width still re-lays out every box whose width changed. Measured on the holt layout bench (1001 nodes, mock host): a 1-px width resize went from 5.16 ms (forced pass) to 4.35 ms (incremental).

## 0.1.28

- Feat: land `HostTesting` craft audits (`assert_ui_craft`, `light_audit`, `scroll_faults`, `unseen_press_faults`, `unnamed_press_faults`, `assert_layout_cache_parity`, `layout_cache_parity_diffs`) & deterministic `InputTape` (`InputStep`), `HostMotionCommon` (`Handoff`, `HandPart`, `HeroThumb`, `HeroFlightBox`, `CornerRadii4`, `fit_media_rect`, `hero_flight`), and `UiHostCore` (`WindowKey`, `WindowSlotTable`, `FramePace`, `FrameLateGate`, `frame_pace_*`) along with `UiHost` layout-parity & window-key session plumbing (`5f3cffd`).

## 0.1.27

- Perf: `UiHostSession::relayout()` is incremental. Hosts call it on every window resize; it used to force a from-scratch pass (rebuild every layout style, drop every container's Taffy cache), so a 1-px resize of a 1001-node tree re-laid out every box (≈5 ms on the mock host). It now runs the normal layout pass, which picks up the viewport / scale / safe-area change itself and lets Taffy reuse every subtree whose constraints stand (see 0.1.29 for measured numbers). `relayout(force=true)` keeps the old from-scratch behaviour.
- Deps: `opraying/taffy` 0.3.12 (a fixed-size Flex / Block container without parent-relative lengths is a cache hit when only its parent resizes, so its subtree is not laid out again).

## 0.1.26

- Fix: `HostAppKit::AppKitSurface` clears any pending deferred scroll/reveal (`pending_scrolls` / `pending_reveals`) targeting the same `Scroll` view when the user scrolls (`on_did_scroll`), `scroll_testid`, or `click_through_window_testid` (`scroll_rect_to_visible`) moves it first, preventing a subsequent hover/press `commit()` from teleporting the viewport back to an older `scroll_into_view` target.

## 0.1.25

- Fix: `HostAppKit::AppKitSurface::click_through_window_testid` flushes `layout_subtree_if_needed()` + `win.display_if_needed()` after `target.scroll_rect_to_visible(b)` so `NSClipView.layer.bounds` matches `NSClipView.bounds` before `mouse_down`/`mouse_up` call `convert_layer_point_from_view`.

## 0.1.24

- `HostMotionAppKit`: move `MotionHost` (`ui:custom:motion` scene player + `view_name` + `register_motion_controller`) here from `opraying/ui-native/UiMotionAppKit`, so any `HostAppKit` consumer (including `opraying/ui-native` and Hermes guests) shares the native motion view host directly.

## 0.1.23

- Perf: `UiHost` measures each `Label` / `Paragraph` once per content epoch instead of once per Taffy probe. Taffy probes a leaf with a different available box at each step of a pass (e.g. 1264×4000, then 1272×17, then 1280×50 for a label in a padded row), so the exact-key `leaf_measure_cache` missed every time and a single-line label hit `host.measure_leaf` 3× per pass. The leaf now measures max-content once (`measure_leaf(None, None)`, cached with the other entries and invalidated with them) and answers every probe whose available box holds that size; narrower probes (wrapping text) still measure with their constraint. On the 900-label AppKit bench, `measure_leaf` calls drop from 2700 to 900 per first frame.

## 0.1.22

- Fix: `HostAppKit` ARIA sync no longer resets the accessibility label / role / element flag of `Custom(_)` views; `define_view` controls own their accessibility (e.g. a custom `NSSwitch` exposes its title as the accessibility label).

## 0.1.21

- `UiGuest`: `HostGuestUi::create` routes every non-`ui:` tag to the `ComponentHost` (bare component names such as `Dialog`, namespaced `acme:Counter`); the `kit:` prefix is no longer special. The component host owns naming validation (ui-native rejects `kit:`). Part of the Component Authoring wire switch (spec §5.3).

## 0.1.20

- Fix (regression in 0.1.19): `HostAppKit` labels with a transparent background lost the second `text-shadow` layer (the label CALayer shadow), because the background pass no longer creates their layer. `sync_label_shadow_layer` now creates the layer when it needs one.

## 0.1.19

- `HostAppKit`: the 6 macOS system extended views (`ui:custom:text_area`, `radio`, `stepper`, `date_picker`, `color_well`, `glass_view`) moved here from `opraying/ui-native`'s `UiAppKit` as `appkit_system_views.mbt` with `pub fn register_system_views(AppKitSurface)`. `AppKitSurface::new` / `new_headless` (and so `mount_session`) register them, so engine guests driving `HostAppKit` directly (Hermes) no longer render them as empty `NSView`s. Already-defined names are kept, so a host `define_view` still overrides them.
- `HostAppKit`: the device hub now also syncs layout direction (`userInterfaceLayoutDirection`) and, for window-backed surfaces, the app lifecycle state (`NSApplication` hidden → `Background`, active → `Active`, else `Inactive`); `bind_window_lifecycle` observes `NSApplicationDid{BecomeActive,ResignActive,Hide,Unhide}Notification`.
- `UiHost`: `UiHostSession::device_hub()` returns the `HostDeviceHub` the session was created with.
- `UiHost`: creating a `Custom(name)` node with no registered `define_view` emits one dev diagnostic per unknown name (`[ui-host] unknown custom view "ui:custom:<name>": ...`), to `eprintln` by default or to `UiHostSession::set_diagnostic_handler`. Behavior is otherwise unchanged.
- Perf: cache text measurement (bounded cross-node cache, `AppKitSurface::text_measure_cache_stats`), label attributed strings, and visuals state in `HostAppKit`, and memoize `UiHost` leaf layout measurement.
- Perf: cut cross-layer prop/diff/layout/commit overhead on mount and idle flushes in `UiHost` (skip `host.commit` when nothing changed).
- Fix: `HostAppKit` `destroy_node_inner` clears `label_dirty`, `label_attr`, and `label_measures` so recycled nodes never reuse stale text state.
- Tests: deterministic PRNG fuzz tests for `HostAppKit` and `UiHost`.

## 0.1.18

- `UiHostCore`: add `DeviceChange` (one variant per `HostDeviceHub::set_*` setter) with `HostDeviceHub::apply` / `apply_all`, so engines push environment changes through the device hub alone.
- New `UiGuest` package (`native+js`): the engine-neutral guest UI contract (`GuestUi`, `GuestEvent`, `HostGuestUi`, `ComponentHost`), moved from `opraying/ui-hermes/GuestUi`.
- `ComponentHost::command` now takes a `@HostValue.HostArg` and returns `@HostValue.HostRet`. `HostGuestUi::run_op` forwards the argument unchanged, so `Bytes` reach kit components intact instead of becoming `""`. On the string `GuestUi::command` surface, non-scalar results are a `BadArgs` error.
- Depend on `opraying/host-value@0.1.0`.

## 0.1.2

- Version currently recorded in `moon.mod`. Earlier changes are in the git history.
