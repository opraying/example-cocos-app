# motion playground

Motion Showcase Studio for `opraying/motion` on real hosts: Core Animation via
`ui-native`'s `UiMotionAppKit`, and WAAPI in the browser via `UiMotionDom`.
Development-only: its own module (`opraying/motion-playground`), excluded from
the published archive (`.moonignore` → `/cmd/`), so `opraying/motion` never
depends on `ui-native`.

| Package | Target | Role |
| --- | --- | --- |
| `motion_demo` | `native` | AppKit showcase: `--live`, `--live-notebook`, `--verify-{motion,showcase,notebook,guardrails}`, `--record-{motion,showcase,notebook} DIR`, `--snapshot out.png` |
| `motion_web_demo` | `js` | WAAPI showcase (`?app=showcase` / `?app=notebook`) with a `window.__motionWebQa` probe |

The notebook modes mount `ui-native`'s cross-host notebook app as a realistic
motion workload.

## Run

Attach once as a workspace member (`mbt-workspace ws init … --extra-member <path-to>/mbt-motion/cmd/playground`), then:

```bash
scripts/demo.sh                 # AppKit, --live
scripts/demo.sh --verify-showcase
scripts/demo.sh web --port 18766
scripts/record-motion-qa.sh     # 60 fps frame capture + MP4/WebP + pixel QA → ../../scratchpad/motion-qa
scripts/verify-web-motion.sh    # headless Chromium WAAPI E2E (needs playwright-core)
```
