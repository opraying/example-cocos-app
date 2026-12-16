# opraying/motion — Consumer Guide

Declarative vector scene/state-machine engine, closed-form spring & Hermite curve fitter, and compositor-first UI transition lowering (`native+js` core, `native` Core Animation backend, `js` WAAPI backend).

## Architecture

Eight zero-FFI `native+js` packages implement the model, evaluator, and lowering pipeline (`MotionCore`, `MotionCurve`, `Motion`, `MotionSvg`, `MotionLower`, `MotionUi`, `MotionWidget`, `MotionQuery`). Two platform backends consume lowered plans: `MotionCa` (`native`) drives macOS/Apple `CALayer` and Metal via `Stage` and `CABackend`; `MotionWaapi` (`js`) drives DOM `Element` animations via `WaapiBackend`. Both Face A (authored scenes) and Face B (host UI transitions via `@MotionUi.Backend`) share `MotionCurve` and `MotionLower`.

## Packages

- **Authoring & Evaluation (`native+js`)**: `Motion` (`scene`, `Builder`, `Layer`, `State`, `Node`, `Prop`, `spring`, shader effects), `MotionSvg` (`import_svg`, `Svg`), `MotionCore` (`Scene`, `Player`, `Frame`, `Event`, `Measure`), `MotionQuery` (`Trace`, `prove`, `check`).
- **Curves, Lowering & Widgets (`native+js`)**: `MotionCurve` (`Curve`, `settle`), `MotionLower` (`fit`, `subdivide`, `plan`, `Channel`, `Track`), `MotionUi` (`Change`, `Mode::{FromPresentation, Residual}`, `lower_change`, `Backend`, `SamplerBackend`, `centered_affine`), `MotionWidget` (`Controller`, `Fit`, `Alignment`, `MotionPreference`).
- **Compositor Backends**: `MotionCa` (`native`: `Stage`, `CABackend`, `CoreTextMeasure`), `MotionWaapi` (`js`: `WaapiBackend`, `lower_to_waapi_plans`).

## Common Usage Patterns

```moonbit
// Face A: step an authored scene with MotionWidget.Controller
let s = @Motion.scene(width=120.0, height=48.0)
let box_ = s.rect(size=(40.0, 40.0), at=(24.0, 24.0), fill=Solid(@Motion.hex(0x3B82F6)))
s.play(box_.position.to((96.0, 24.0), dur=0.4, ease=@Motion.spring(bounce=0.25)))
let ctrl = @MotionWidget.Controller::new(s.build())
ctrl.play()
ctrl.advance(0.2)
let frame = ctrl.frame()
```

```moonbit
// Face B: lower a UI property change for a compositor Backend
let change = @MotionUi.Change::new(
  @MotionLower.Position,
  from=Point(0.0, 0.0),
  to=Point(120.0, 0.0),
  curve=@MotionCurve.Curve::bouncy(),
  mode=@MotionUi.Mode::FromPresentation,
)
let lowered = @MotionUi.lower_change(change)
```

## Consumer Invariants & Pitfalls

- **Target scoping**: Keep pure scene/UI logic in `native+js` packages (`Motion*` excluding `MotionCa`/`MotionWaapi`). Import `MotionCa` only in `native` Apple packages and `MotionWaapi` only in `js` packages.
- **Core Animation spring limits**: `MotionUi::can_use_native_ca_spring` emits a native `CASpringAnimation` only when damping ratio `zeta <= 1.0` and `play_in` is `None`; overdamped or time-compressed springs automatically lower to `Keyframes` via `MotionLower::fit` so curves stay accurate.
- **Additive residual folding & anchors**: Use `Mode::Residual` (`from - to -> 0`) when the host updates final layout geometry immediately; `CABackend` folds >2 concurrent additive animations on one channel into `FromPresentation` and uses `centered_affine` instead of mutating `anchorPoint`.
- **Frozen clock for deterministic tests**: Pass `clock_origin=Some(1000.0)` to `CABackend::new` (or use `SamplerBackend`) in unit tests rather than relying on live wall-clock media time.
