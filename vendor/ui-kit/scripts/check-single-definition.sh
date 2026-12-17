#!/usr/bin/env bash
# Kernel single-definition gate (Component Authoring Spec §8 P3).
#
# 1. Every catalog component has exactly one public entry point in the
#    kernel: its prefix-free thin function in the `UiKitComponents` facade
#    (the typed pilots button/switch/dialog are re-exported there from
#    UiKitAuthoring). A same-named public function in another kernel
#    package is a duplicate definition.
# 2. Duplicates that predate the gate are listed in
#    scripts/single-definition/legacy-duplicates.txt. The list is a ratchet:
#    a duplicate not on it fails (new duplicate), and an entry that no
#    longer exists fails too (shrink the list when you remove one).
# 3. Frozen packages (UiKitBase, stateless UiKit): their public function set
#    may only shrink (scripts/single-definition/frozen-<Pkg>.txt).
# 4. No `kit_`-prefixed public component functions in kernel packages
#    (spec §3.5 rule 2), except the frozen helper allowlist.
#
#   scripts/check-single-definition.sh          # check
#   scripts/check-single-definition.sh update   # rewrite the ratchet lists (review the diff!)
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${DIR}"
LISTS=scripts/single-definition
mode="${1:-check}"

pub_fns() { # <pkg> -> sorted public fn names from the generated interface
  grep -E '^pub fn' "$1/pkg.generated.mbti" | sed -E 's/^pub fn(\[[^]]*\])? ([A-Za-z_0-9:]+)\(.*/\2/' | grep -v '::' | sort -u
}

FACADE=UiKitComponents
OTHERS=(UiKitAuthoring UiKit UiKitBase UiKitReactive UiKitBehaviors UiKitSpec UiKitSkinCore)
FROZEN=(UiKit UiKitBase)

facade="$(mktemp)"; dups="$(mktemp)"; trap 'rm -f "$facade" "$dups"' EXIT
{ grep -E '^pub fn(\[[^]]*\])? [a-z_0-9]+\(@Ui\.ViewCtx' "${FACADE}/pkg.generated.mbti" \
    | sed -E 's/^pub fn(\[[^]]*\])? ([a-z_0-9]+)\(.*/\2/'
  printf '%s\n' button switch dialog; } | sort -u >"$facade"

for pkg in "${OTHERS[@]}"; do
  # The authoring pilots are the canonical definitions re-exported by the facade.
  pub_fns "$pkg" | comm -12 - "$facade" | while read -r f; do
    if [[ "$pkg" == UiKitAuthoring && ( "$f" == button || "$f" == switch || "$f" == dialog || "$f" == segmented_control || "$f" == stepper_control || "$f" == number_input || "$f" == secure_field || "$f" == otp_input || "$f" == calendar_grid || "$f" == date_picker || "$f" == time_field || "$f" == color_picker || "$f" == emoji_picker || "$f" == alert_dialog || "$f" == terminal_view || "$f" == carousel || "$f" == collapsing_header || "$f" == hover_card || "$f" == menu_bar || "$f" == object_inspector || "$f" == collapsible || "$f" == number_roller || "$f" == card || "$f" == aspect_ratio_box || "$f" == popover || "$f" == tooltip || "$f" == checkbox || "$f" == radio_group || "$f" == text_area || "$f" == toggle_group || "$f" == pagination || "$f" == combobox || "$f" == command_palette || "$f" == data_table || "$f" == tree_view ) ]]; then continue; fi
    echo "$pkg.$f"
  done
  pub_fns "$pkg" | grep -E '^kit_' | grep -vE '^kit_env' | sed "s/^/$pkg./" || true
done | sort -u >"$dups"

if [[ "$mode" == update ]]; then
  mkdir -p "$LISTS"
  cp "$dups" "$LISTS/legacy-duplicates.txt"
  for pkg in "${FROZEN[@]}"; do pub_fns "$pkg" >"$LISTS/frozen-$pkg.txt"; done
  echo "single-definition: lists rewritten ($(wc -l <"$dups" | tr -d ' ') legacy duplicates)"
  exit 0
fi

fail=0
new="$(comm -23 "$dups" "$LISTS/legacy-duplicates.txt")"
stale="$(comm -13 "$dups" "$LISTS/legacy-duplicates.txt")"
if [[ -n "$new" ]]; then
  echo "single-definition: new duplicate component definitions (define them once via define_component / the UiKitComponents facade):" >&2
  echo "$new" | sed 's/^/  /' >&2; fail=1
fi
if [[ -n "$stale" ]]; then
  echo "single-definition: removed duplicates still listed; shrink $LISTS/legacy-duplicates.txt:" >&2
  echo "$stale" | sed 's/^/  /' >&2; fail=1
fi
for pkg in "${FROZEN[@]}"; do
  added="$(pub_fns "$pkg" | comm -23 - "$LISTS/frozen-$pkg.txt")"
  if [[ -n "$added" ]]; then
    echo "single-definition: $pkg is frozen (maintenance only); new public functions:" >&2
    echo "$added" | sed 's/^/  /' >&2; fail=1
  fi
done
# 5. P4b: no kit_/macos_-prefixed public functions anywhere in the module
#    (kit_env* are KitEnv accessors, not components).
prefixed="$(grep -HE '^pub fn(\[[^]]*\])? (kit_|macos_)' */pkg.generated.mbti | grep -vE ' kit_env' || true)"
if [[ -n "$prefixed" ]]; then
  echo "single-definition: kit_/macos_ prefixes are retired (spec §3.5 rule 2):" >&2
  echo "$prefixed" | sed 's/^/  /' >&2; fail=1
fi
[[ "$fail" -eq 0 ]] || exit 1
echo "single-definition: ok ($(wc -l <"$facade" | tr -d ' ') facade entries, $(wc -l <"$dups" | tr -d ' ') legacy duplicates on the ratchet)"
