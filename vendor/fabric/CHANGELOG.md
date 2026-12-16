# Changelog

## [0.5.26] - 2026-12-12

_Changes since `435fdaf6febdd63a3a43249028f87d70f1ebba94`_

### Bug Fixes

- fix(package): ship only packages and standard docs (#2) (`8fcfd06`)

## [0.5.25] - 2026-12-12

_Milestone m0: pin-update, unpublished._

All notable changes to this project are documented here. The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## 0.5.25

- Add Ring-0 `FabricKernel` formal proofs (29 goals, 0 axioms) and fix 5 runtime/style bugs.
- Align `opraying/taffy@0.3.15` and `opraying/tailwind@0.5.12`.

## 0.5.24

- Wire Tailwind v4 `animate-spin` / `animate-pulse` / `animate-bounce` / `animate-ping` / `animate-none` into `NodeVisuals.animation` and visual-only `VisualPatch.animation`.
- Document `TransitionTracker` and `curve_math.mbt` explicitly as the non-compositor fallback boundary.

## 0.5.22

- Add `WorkMeter`, `WorkCursor`, `WorkCounter`, and `WorkSnapshot` (`Fabric/work_meter.mbt`) with zero-allocation monotone counters, re-entry-safe segment nesting, injectable test clock, and zero-overhead disabled mode.
- Add `FlipQuietKind::{QuietReset, QuietDelta}`, `VisibleSpan`, `VirtualListState::classify_flip_quiet`, `ListFlipTracker`, `is_quiet_frame`, and `FabricCoordinator::{set_work_meter, is_quiet_frame, should_present_frame}` (`Fabric/list_flip.mbt`, `Fabric/coordinator.mbt`).
- Add 60-frame virtualized feed/table dogfooding simulation (`Fabric/feed_dogfood_test.mbt`) and unit/load tests (`Fabric/work_meter_flip_test.mbt`).

## 0.5.19

- Version currently recorded in `moon.mod`. Earlier changes are in the git history.


