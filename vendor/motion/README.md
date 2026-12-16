# opraying/motion

Declarative vector scene/state-machine animation engine, closed-form spring and adaptive Hermite curve fitter, and compositor-first UI transition lowering for MoonBit (`native` and `js`).

## Packages

| Package | Target | Role |
| --- | --- | --- |
| `opraying/motion/MotionCore` | `native+js` | Zero-FFI scene model, timelines, spring/cubic easing, paths, text, shaders, `Player`, `Frame`, and hit testing |
| `opraying/motion/MotionCurve` | `native+js` | Unified `Curve` (`Instant`, `Timing`, `Spring`) and presets (`standard`, `smooth`, `snappy`, `bouncy`, `gentle`, `soft`, `pop`, `settle`) |
| `opraying/motion/Motion` | `native+js` | Declarative authoring API (`scene`, shapes, `Layer` state machines, typed inputs, `listen`, built-in shader effects) |
| `opraying/motion/MotionSvg` | `native+js` | SVG XML parser and `Svg` node handle importer (`import_svg`) |
| `opraying/motion/MotionLower` | `native+js` | Adaptive Hermite curve fitting (`fit`, `subdivide`), Core Animation lowering `Plan`, and handling reports |
| `opraying/motion/MotionUi` | `native+js` | Compositor UI transition lowering (`Change`, `Mode::{FromPresentation, Residual}`, `lower_change`, `Backend`, `SamplerBackend`, `centered_affine`) |
| `opraying/motion/MotionWidget` | `native+js` | Stateful playback `Controller` for embedded scenes (`Fit`, `Alignment`, `MotionPreference` Reduce Motion policy) |
| `opraying/motion/MotionQuery` | `native+js` | Temporal and spatial trace verification (`Trace`, `prove`, `check`, `bounds`, `legible`, `speed_limit`) |
| `opraying/motion/MotionCa` | `native` | Apple Core Animation and Metal backend (`Stage`, `CABackend`, `CoreTextMeasure`) |
| `opraying/motion/MotionWaapi` | `js` | Web Animations API backend (`WaapiBackend`, `lower_to_waapi_plans`) |

## Usage

Add `"opraying/motion"` to your `moon.mod` and import the packages your target needs in `moon.pkg`:

```moonbit
fn main {
  let grey = @Motion.hex(0xE5E5EA)
  let green = @Motion.hex(0x34C759)
  let s = @Motion.scene(width=200.0, height=150.0)
  let track = s.rect(size=(104.0, 60.0), radius=30.0, at=(100.0, 62.0), fill=Solid(grey))
  let knob = s.rect(size=(52.0, 52.0), radius=26.0, at=(72.0, 62.0), fill=Solid(@Motion.hex(0xFFFFFF)))

  let on = s.bool("on")
  let flip = s.layer("flip")
  let off_ = flip.state("off", set=[knob.position.set((72.0, 62.0)), track.color.set(grey)])
  let on_ = flip.state("on", set=[knob.position.set((128.0, 62.0)), track.color.set(green)])
  flip.transition(off_, on_, when=[on.is_true()], ease=@Motion.spring(duration=0.45, bounce=0.32))
  flip.transition(on_, off_, when=[on.is_false()], ease=@Motion.spring(duration=0.45, bounce=0.32))
  s.listen(track, Click, [on.toggle()])

  let scene = s.build()
  let player = @MotionCore.Player::new(scene)
  println(player.states(0.0).length().to_string())
}
```

## Runtime Notes

- **Two faces, one lowering core**: Use **Face A** (`Motion` + `MotionCore` + `MotionWidget` + `MotionCa.Stage`) when the motion engine owns the scene tree; use **Face B** (`MotionCurve` + `MotionUi` + `CABackend` / `WaapiBackend` / `SamplerBackend`) when your UI framework owns the view/DOM nodes and delegates transition curves.
- **Off-main-thread compositor playback**: `MotionLower` converts timelines and non-native springs into keyframe tracks so `MotionCa` and `MotionWaapi` hand animations off to Core Animation or WAAPI once per state transition. Shader nodes draw per frame and pause if the main thread stalls while layer motion continues.
- **Core Animation spring & anchor rules**: Overdamped springs (`zeta > 1.0`), time-compressed springs (`play_in`), and non-zero initial velocity lower to fitted `Keyframes` rather than `CASpringAnimation`. `CABackend` keeps `anchorPoint` untouched and expresses centered scale/rotation via `centered_affine`.
- **Headless testing clocks**: Pass `clock_origin=Some(1000.0)` to `CABackend::new` (or step `SamplerBackend::step`) for deterministic frozen-clock assertions without waiting on real frame timers.

## Changelog & License

See [`CHANGELOG.md`](CHANGELOG.md) for release notes. Licensed under Apache-2.0 (see [`LICENSE`](LICENSE)).
