#!/usr/bin/env bash
# Every native canvas renderer handles every `UiCanvas.DrawBatchCmd` from `opraying/ui-core`: a command
# added to the protocol fails here until each host draws it (or names it in an
# explicit no-op arm), instead of being dropped silently on one platform.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

renderers=(
  HostAppleCg/cg_canvas.mbt
  HostGtk/gtk_canvas.mbt
  HostWinUI3/winui3_d2d_plan.mbt
  HostAndroid/android_canvas.mbt
  HostDom/dom_canvas.mbt
  UiCanvasWebGPU/plan.mbt
)

# Variant names of `pub(all) enum DrawBatchCmd { ... }`.
canvas_src="UiCanvas/draw_batch.mbt"
if [[ ! -f "${canvas_src}" && -f "${REPO_ROOT}/../mbt-ui-core/UiCanvas/draw_batch.mbt" ]]; then
  canvas_src="${REPO_ROOT}/../mbt-ui-core/UiCanvas/draw_batch.mbt"
fi
cmds="$(awk '/^pub\(all\) enum DrawBatchCmd \{/{on=1; next} on && /^\}/{exit} on && /^  [A-Z][A-Za-z0-9]*/{sub(/^  /, ""); sub(/[^A-Za-z0-9].*$/, ""); print}' "${canvas_src}")"
if [[ -z "${cmds}" ]]; then
  echo "check-canvas-coverage: no DrawBatchCmd variants found in ${canvas_src}" >&2
  exit 1
fi

missing=0
for f in "${renderers[@]}"; do
  for c in ${cmds}; do
    if ! grep -qE "\b${c}\b" "${f}"; then
      echo "check-canvas-coverage: ${f} does not handle DrawBatchCmd::${c}" >&2
      missing=1
    fi
  done
done
if [[ "${missing}" -ne 0 ]]; then
  exit 1
fi
echo "==> [canvas] $(echo "${cmds}" | wc -w | tr -d ' ') commands covered by ${#renderers[@]} renderers"