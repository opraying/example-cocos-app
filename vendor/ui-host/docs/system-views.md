# System extended views — backend contract

`opraying/ui-kit` `UiKitSystem/extended.mbt` emits six OS-native controls as
`ui:custom:<name>` nodes (plus `secure_field`, a `TextField` carrying the
`__secure` prop). This file is the per-backend contract for them. The names are
listed in `@UiHostCore.system_view_names()`.

## Wire shape (same on every backend)

`HostAppKit/appkit_system_views.mbt` is the reference. Every other mapping,
native or fallback, accepts the same props and emits the same events, so app
code is portable.

| View | Props read | Event emitted |
| --- | --- | --- |
| `text_area` | `value`, `placeholder`, `disabled`, `nativeControlSize` | `Edit(text)` on committed text change |
| `radio` | `title`, `checked` (controlled), `disabled`, `color` | `Press` on click (never toggles locally) |
| `stepper` | `num_value`, `min`, `max`, `step`, `disabled` | `ChangeNum(value)`, clamped to `[min, max]` |
| `date_picker` | `num_value` (epoch ms), `dateMode` / `dateModeCode` (`date` 0, `time` 1, `datetime` 2), `disabled` | `ChangeNum(epoch_ms)` |
| `color_well` | `value` (hex), `disabled` | `ChangeStr("#rrggbb")` (lowercase, no alpha) |
| `glass_view` | `material` (`regular` / `clear` / …), `corner_radius`, `padding`; children | none |
| `secure_field` | `TextField` + `__secure: true` | the `TextField` events (`Edit`, `KeyDown`, …) |

The wire helpers `format_date_wire`, `parse_date_wire`, `normalize_hex_color`
and `date_mode_from_code` live in `UiHostCore/system_views.mbt`.

## Support matrix

Each cell is one of:

- **native**: the backend registers a `define_view` backed by the named OS widget.
- **fallback**: no backend registration. `UiHostSession` installs the portable
  `system_view_fallback_spec` (see below) on first use.
- **gap**: the prop is ignored, so the view renders as a plain widget.

| View | AppKit | UIKit | Dom | Android | GTK4 | Win32 | WinUI3 | holt TUI / HostTesting |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `text_area` | native `NSTextView` in `NSScrollView` | native `UITextView` | native `<textarea>` | native multi-line `EditText` | native `TextView` in `ScrolledWindow` | native `ES_MULTILINE` `EDIT` | native `TextBox` (`AcceptsReturn`, wrap) | fallback |
| `radio` | native `NSButton` radio | fallback (UIKit has no radio control) | native `<input type=radio>` | native `RadioButton` | native grouped `CheckButton` | native `BS_RADIOBUTTON` | native `RadioButton` | fallback |
| `stepper` | native `NSStepper` | native `UIStepper` | native `<input type=number>` | native `NumberPicker` | native `SpinButton` | native up-down (`msctls_updown32`) + buddy `EDIT` | native `NumberBox` (inline spin buttons; typed values snap to the `step` grid) | fallback |
| `date_picker` | native `NSDatePicker` | native `UIDatePicker` (compact) | native `<input type=date/time/datetime-local>` | native `Button` + `DatePickerDialog` / `TimePickerDialog` | native `MenuButton` + popover `Calendar` / hour-minute `SpinButton`s | native `SysDateTimePick32` | native `CalendarDatePicker` + 24-hour `TimePicker` (per `dateMode`) | fallback |
| `color_well` | native `NSColorWell` | native `UIColorWell` (iOS 14+) | native `<input type=color>` | fallback (no platform color picker) | native `ColorDialogButton` | native button + `ChooseColorW` | native `Button` (swatch + hex) + `Flyout` `ColorPicker` | fallback |
| `glass_view` | native `NSGlassEffectView` (macOS 26) / `NSVisualEffectView` | native `UIVisualEffectView` (`UIGlassEffect` on iOS 26, else `UIBlurEffect`) | native `div.uin-glass` (`backdrop-filter`) | native translucent rounded `FrameLayout` (no backdrop blur) | native `Fixed` + CSS alpha material (no blur) | fallback | fallback (no `AcrylicBrush` binding) | fallback |
| `secure_field` | native `NSSecureTextField` | native `secureTextEntry` | native `type=password` | native `TYPE_TEXT_VARIATION_PASSWORD` | native `Entry` `visibility=false` | native `EM_SETPASSWORDCHAR` | native `PasswordBox` swapped into the `TextBox` slot | gap (holt TUI masks `custom:secure`, not `__secure`) |

`UiHostSession::has_native_view(name)` and `UiHostSession::is_fallback_view(name)`
report which column applies at runtime. A host `define_view`, made before or
after the backend registers its views, always wins.

Dates: AppKit and UIKit show local wall-clock time. Dom, Android, GTK4, Win32
and the fallback format and parse the wire value in UTC. The emitted value is
always epoch milliseconds.

## Backend notes

Each native mapping lives in one file, registered by the surface constructor
(`register_system_views`), with its pure prop mapping helpers unit-tested in
the matching `*_wbtest.mbt`:

| Backend | File | Notes |
| --- | --- | --- |
| Android | `HostAndroid/android_system_views.mbt` | `NumberPicker` positions are integers: position `i` is `min + i * step` (`@UiHostCore.stepper_value_at`), shown through a `Formatter`. `date_picker` is a compact button. `datetime` chains the date dialog into the time dialog and emits once. `glass_view` does not use `RenderEffect` blur: `View.setRenderEffect` (API 31+) blurs the view's own children, not the backdrop, so every API level gets the translucent material tint |
| GTK4 | `HostGtk/gtk_system_views.mbt` | `radio` is a `CheckButton` grouped with a hidden anchor button that holds the unchecked state. Clicking an already-checked radio emits nothing (GTK sends no `toggled`). `date_picker` sets the `Calendar` with `set_year` / `set_month` / `set_day` (GTK 4.14+). `glass_view` materials are the `.uin-glass-*` classes in `GTK_THEME_CSS` |
| WinUI3 | `HostWinUI3/winui3_system_views.mbt` | `opraying/win32` 0.1.19 has no `NumberBox`, `CalendarDatePicker`, `TimePicker`, `ColorPicker`, `Flyout` or `PasswordBox` bindings, so those are driven through raw vtable slots (`winui3_winrt.mbt`, IIDs and slots from `Microsoft.UI.Xaml.winmd`). `NumberBox` and `ColorPicker` are composable and are created through their `I…Factory::CreateInstance`. `stepper`, `date_picker` and `color_well` are registered only when their classes activate at runtime, otherwise they use the fallback. Dates show the UTC wall clock (like Win32): the `CalendarDatePicker` date is set at local noon so it never shifts a day. `secure_field` (`__secure`, or legacy `secure`) swaps a `PasswordBox` into the text field's `Border`, carrying the value, placeholder and `Edit` events. `glass_view` stays a fallback (no `AcrylicBrush` / `DesktopAcrylicBackdrop` binding). `IRadioButton` has no `GroupName` binding, so XAML auto-groups sibling radios |

The Android, GTK4 and WinUI3 mappings are type-checked by
`./scripts/ci.sh` on every host. Their pure helpers run as unit tests
(`HostAndroid`, `HostWinUI3` in CI, `HostGtk` on Linux CI). The widget code
itself has not been exercised on a device in this repository's CI.

## Portable fallback (`UiHost/system_view_fallback.mbt`)

When `UiHostSession::create_host_node` sees an unregistered `ui:custom:<name>`
whose name is a system view, it registers `system_view_fallback_spec(host, name)`
on the session's `HostOps` instead of rendering an empty view. Truly unknown
names still log the one-time dev diagnostic.

The spec's `create` builds a plain container with `host.create_node`. It then
adds spec-owned child parts that the session never sees, using only standard
`NativeKind`s. The spec listens to the parts with `host.set_listener` and
translates their events into the wire shape above. On engine-layout hosts,
`measure_leaf` and `set_frame` measure and position the parts. CSS hosts lay
them out through the container's flex class.

| View | Container | Parts | Translation |
| --- | --- | --- | --- |
| `text_area` | `VStack` | `TextField` | `Edit` passes through. AppKit's 240×96 box. Single-line on backends without multiline fields |
| `radio` | `HStack` | `Checkbox` (`role=radio`) | `ChangeBool` → re-assert controlled `checked`, emit `Press` |
| `stepper` | `HStack` | `Button("−")`, `Label(value)`, `Button("+")` | `Press` → value ± `step`, clamped → `ChangeNum` (only on change) |
| `date_picker` | `HStack` | `TextField` (ISO text, placeholder per mode) | valid `parse_date_wire` text → `ChangeNum(epoch_ms)`. Invalid or impossible dates are ignored |
| `color_well` | `HStack` | 20×20 `ZStack` swatch (painted with `apply_visuals`), hex `TextField` | valid hex → `ChangeStr("#rrggbb")` and a swatch repaint |
| `glass_view` | `VStack` with `Surface(SubtleCard)` | none: session children render inside | none |

Fallback nodes are never recycled (`should_recycle` is `false`). `destroy`
releases the parts. While the spec itself writes a prop to a part, echo events
from that part are suppressed.

## 2D canvas (`ui:custom:canvas`)

The canvas view replays the canonical `"HDB1"` draw batch (`UiCanvas`). It
uses the props `batch`, `rgba`, `rgba_width`, `rgba_height`, `width` and
`height`, and the commands `set_batch`, `flush`, `clear` and `stats`. It
emits `rendered(ops, w, h)` after a dirty repaint.

Vector paths (`FillPath` / `StrokePath`: path verbs, solid or linear-gradient
paint, fill rule, width / cap / join / miter / dash) are drawn natively by
CoreGraphics, Canvas 2D and Cairo; WebGPU, Direct2D and the headless recorder
replay `UiCanvas.lower_draw_batch` (scanline fills, dashed line segments,
round joins). `DrawText` carries a `TextAlign`: `x` is the anchor, and hosts
with font metrics (CoreText, Canvas 2D, Pango) align exactly; WebGPU and
Direct2D use `estimate_text_advance`.

| Backend | Provided by | Renderer |
| --- | --- | --- |
| AppKit, UIKit | `register_canvas_view` (session `define_view`) | CoreGraphics (`HostAppleCg`) |
| Dom | `register_canvas_view` | Canvas 2D |
| HostTesting | `register_canvas_view` | headless recorder |
| Gtk | host system view (`HostGtk/gtk_canvas.mbt`) | `GtkDrawingArea` + Cairo; text with PangoCairo (`y` is the baseline); `DrawBitmapRgba` and `rgba` with `cairo_image_surface`. `readback_rgba` is not supported |
| WinUI 3 | host system view (`HostWinUI3/winui3_canvas.mbt`) | Direct2D 1.1 + DirectWrite into a `SwapChainPanel` (D3D11 device, DXGI composition swap chain sized in physical pixels with a `1/scale` matrix transform, so HiDPI is sharp and resize / DPI changes re-render). Text `y` is the alphabetic baseline. `stats` reports `backend: "winui3-d2d"`; `render_ms` returns the last frame's CPU time. Falls back per node to the placeholder when there is no D3D device. `readback_rgba` is not supported |
| Win32 | `UiCanvas.canvas_placeholder_spec` | none yet: a label reading "Canvas unavailable on …" with the canvas's `width`/`height` as its size. Commands are accepted and report 0 ops; `stats` reports `backend: "<name>-unavailable"` |

A session `define_view("canvas", …)` overrides the host view on every
backend.

WinUI 3 replays HDB1 in two steps: `plan_d2d_ops` (pure MoonBit, unit
tested off Windows) flattens Save / Restore, transforms, alpha and clips into
absolute-transform D2D ops; `winui3_d2d.cpp` draws them on one shared D2D
device context into each panel's swap-chain back buffer (`PushLayer` clips,
`PRIMITIVE_BLEND_COPY` for `ClearRect`, arcs as path geometry, bitmaps
swizzled to premultiplied BGRA) and presents. Win32 (child HWND render target)
is still the placeholder.

## GPU surface (`ui:custom:gpu`)

`UiGpu` defines the protocol (`surface_info`, `configure`, `present_rgba`,
`clear`, `ready` / `resize` events, op `gpu:info`). AppKit / UIKit back it
with a `CAMetalLayer`, Dom with a canvas. On WinUI 3
`HostWinUI3.register_gpu_view(surface, session, on_surface_ready?,
on_surface_resize?, on_surface_destroy?)` backs it with a `SwapChainPanel` +
D3D11 swap chain: `present_rgba` uploads pixels straight into the back buffer,
`present_batch` draws an HDB1 batch with Direct2D on the GPU, and `stats`
reports `backend: "winui3-d3d11"`, the adapter, WARP, presents and present
times. Surface callbacks fire when the physical pixel size changes (layout,
window resize or DPI change).