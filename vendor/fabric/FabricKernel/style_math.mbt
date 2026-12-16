/// Ring-0 formally verified discrete kernels for `FabricStyle/` engines:
/// reset-safe optional-field patch algebra, dual-mode `Styled` vs `System`
/// chrome precedence, dependency-mask intersection, transition progress
/// clamping (permille), and text-ownership bit presence updates.
/// All goals are proved by `moon prove` with zero axioms; `FabricStyle/`
/// calls these functions directly so the proved models are the executed
/// models. Note: `moon prove` logic has no bitwise operators, so callers
/// extract per-bit presence booleans from the `UInt32` dependency masks.

///|
/// Outcome of diffing one optional field: `is_set` distinguishes `Keep`
/// from `Set`; a `Set` always carries the *next* presence (`has_value`)
/// and payload (`value`), including the `Some(x) -> None` reset where
/// `has_value == false`.
#derive(Eq, Debug)
pub(all) struct StylePatchOutcome {
  is_set : Bool
  has_value : Bool
  value : Int32
  changed : Bool
}

///|
/// Next state of one optional field after applying a `StylePatchOutcome`.
#derive(Eq, Debug)
pub(all) struct StyleOptValue {
  has_value : Bool
  value : Int32
}

///|
/// Model the reset-safe per-field diff used by `diff_visuals`: equal
/// presence and payload (or both absent) is `Keep`; any difference is
/// `Set(next)`, so a removed value resets instead of leaking the old one.
#inline
pub fn style_patch_diff(
  prev_has : Bool,
  prev_val : Int32,
  next_has : Bool,
  next_val : Int32,
) -> StylePatchOutcome where {
  proof_ensure: r => r.is_set == false || r.changed,
  proof_ensure: r => r.changed == false || r.is_set,
  proof_ensure: r => r.is_set == false || r.has_value == next_has,
  proof_ensure: r => r.is_set == false || r.value == next_val,
  proof_ensure: r => {
    !((prev_has && !next_has) ||
    (!prev_has && next_has) ||
    (prev_has && prev_val != next_val)) ||
    r.is_set
  },
  proof_ensure: r => {
    r.is_set == false ||
    (prev_has && !next_has) ||
    (!prev_has && next_has) ||
    (prev_has && prev_val != next_val)
  },
} {
  let same_presence = if prev_has { next_has } else { !next_has }
  if same_presence && (!prev_has || prev_val == next_val) {
    { is_set: false, has_value: next_has, value: next_val, changed: false, }
  } else {
    { is_set: true, has_value: next_has, value: next_val, changed: true, }
  }
}

///|
/// Apply one patch outcome onto the current optional-field state: `Set`
/// replaces presence and payload wholesale (reset-safe), `Keep` preserves.
#inline
pub fn style_patch_apply(
  cur_has : Bool,
  cur_val : Int32,
  patch : StylePatchOutcome,
) -> StyleOptValue where {
  proof_ensure: r => patch.is_set == false || r.has_value == patch.has_value,
  proof_ensure: r => patch.is_set == false || r.value == patch.value,
  proof_ensure: r => patch.is_set || r.has_value == cur_has,
  proof_ensure: r => patch.is_set || r.value == cur_val,
} {
  if patch.is_set {
    { has_value: patch.has_value, value: patch.value, }
  } else {
    { has_value: cur_has, value: cur_val, }
  }
}

///|
/// Verify the patch algebra composition: `apply(a, diff(a, b))` agrees
/// with `b` on presence, and on payload whenever `b` is present, for
/// every presence/payload combination including `Some(x) -> None`.
/// (Payloads of absent fields are meaningless and excluded, matching
/// `PatchVal` semantics.) The diff/apply steps are inlined (identical
/// bodies to `style_patch_diff` / `style_patch_apply`) so the solver
/// sees one case split instead of nested contract unfoldings.
pub fn style_patch_roundtrip_check(
  prev_has : Bool,
  prev_val : Int32,
  next_has : Bool,
  next_val : Int32,
) -> Bool where {
  proof_ensure: r => r == true,
} {
  let same_presence = if prev_has { next_has } else { !next_has }
  let equal = same_presence && (!prev_has || prev_val == next_val)
  let applied_has = if equal { prev_has } else { next_has }
  let applied_val = if equal { prev_val } else { next_val }
  let same_applied = if applied_has { next_has } else { !next_has }
  let payload_ok = if next_has { applied_val == next_val } else { true }
  same_applied && payload_ok
}

///|
/// Verify `diff(a, a)` is always the empty (`Keep`) patch.
pub fn style_patch_self_diff_check(
  present : Bool,
  payload : Int32,
) -> Bool where {
  proof_ensure: r => r == true,
} {
  let patch = style_patch_diff(present, payload, present, payload)
  if patch.is_set {
    false
  } else if patch.changed {
    false
  } else {
    true
  }
}

///|
/// Model the dual-mode chrome precedence of `cascade_finalize`: an explicit
/// override wins; else `appearance-none` (`hint == 1`) forces `Styled`;
/// else `appearance-auto` (`hint == 2`) forces `System`; else the host
/// `default_chrome` decides. Returns `1` for `System`, `0` for `Styled`.
pub fn style_chrome_decision(
  hint : Int32,
  default_system : Bool,
  has_override : Bool,
  override_system : Bool,
) -> Int32 where {
  proof_ensure: r => r == 0 || r == 1,
  proof_ensure: r => !(has_override && override_system) || r == 1,
  proof_ensure: r => !has_override || override_system || r == 0,
  proof_ensure: r => has_override || hint != 1 || r == 0,
  proof_ensure: r => has_override || hint != 2 || r == 1,
  proof_ensure: r => {
    has_override || hint == 1 || hint == 2 || default_system == false || r == 1
  },
  proof_ensure: r => {
    has_override || hint == 1 || hint == 2 || default_system || r == 0
  },
} {
  if has_override {
    if override_system {
      1
    } else {
      0
    }
  } else if hint == 1 {
    0
  } else if hint == 2 {
    1
  } else if default_system {
    1
  } else {
    0
  }
}

///|
/// Dependency-mask intersection over the 15 `TW_DEP_*` bit-presence flags:
/// the masks intersect iff some dependency bit is present in both. This is
/// the cache-hit / restyle predicate behind `should_restyle`: no common
/// bit means the cached resolution cannot be affected by the changed
/// context bits. (`moon prove` logic has no bitwise operators, so callers
/// extract per-bit presence booleans from the `UInt32` masks.)
pub fn style_mask_intersects(
  a0 : Bool,
  b0 : Bool,
  a1 : Bool,
  b1 : Bool,
  a2 : Bool,
  b2 : Bool,
  a3 : Bool,
  b3 : Bool,
  a4 : Bool,
  b4 : Bool,
  a5 : Bool,
  b5 : Bool,
  a6 : Bool,
  b6 : Bool,
  a7 : Bool,
  b7 : Bool,
  a8 : Bool,
  b8 : Bool,
  a9 : Bool,
  b9 : Bool,
  a10 : Bool,
  b10 : Bool,
  a11 : Bool,
  b11 : Bool,
  a12 : Bool,
  b12 : Bool,
  a13 : Bool,
  b13 : Bool,
  a14 : Bool,
  b14 : Bool,
) -> Bool where {
  proof_ensure: r => {
    r ==
    (
      (a0 && b0) ||
      (a1 && b1) ||
      (a2 && b2) ||
      (a3 && b3) ||
      (a4 && b4) ||
      (a5 && b5) ||
      (a6 && b6) ||
      (a7 && b7) ||
      (a8 && b8) ||
      (a9 && b9) ||
      (a10 && b10) ||
      (a11 && b11) ||
      (a12 && b12) ||
      (a13 && b13) ||
      (a14 && b14)
    )
  },
} {
  (a0 && b0) ||
  (a1 && b1) ||
  (a2 && b2) ||
  (a3 && b3) ||
  (a4 && b4) ||
  (a5 && b5) ||
  (a6 && b6) ||
  (a7 && b7) ||
  (a8 && b8) ||
  (a9 && b9) ||
  (a10 && b10) ||
  (a11 && b11) ||
  (a12 && b12) ||
  (a13 && b13) ||
  (a14 && b14)
}

///|
/// Discrete transition progress in permille (`0..1000`): a non-positive
/// duration falls back to the engine default `150` ms, elapsed time at or
/// before the delay is `0`, elapsed time at or past the duration is
/// `1000`, and in between it scales linearly with truncation.
pub fn style_transition_permille(
  elapsed_ms : Int32,
  delay_ms : Int32,
  duration_ms : Int32,
) -> Int32 where {
  proof_require: elapsed_ms >= -1000000000,
  proof_require: elapsed_ms <= 2000000000,
  proof_require: delay_ms >= 0,
  proof_require: delay_ms <= 1000000000,
  proof_require: duration_ms >= 0,
  proof_require: duration_ms <= 1000000000,
  proof_ensure: r => r >= 0 && r <= 1000,
  proof_ensure: r => duration_ms <= 0 || elapsed_ms > delay_ms || r == 0,
  proof_ensure: r => {
    duration_ms <= 0 || elapsed_ms - delay_ms < duration_ms || r == 1000
  },
} {
  let dur = if duration_ms > 0 { duration_ms } else { 150 }
  let active = elapsed_ms - delay_ms
  if active <= 0 {
    0
  } else if active >= dur {
    1000
  } else {
    active * 1000 / dur
  }
}

///|
/// Next presence of one ownership bit (`OWN_TEXT_*`): action `1`
/// (explicit override) sets it, action `2` (inline `Unset`) restores it
/// from the fallback (pre-state) mask, anything else leaves it unchanged.
pub fn style_own_bit_present(
  present : Bool,
  action : Int32,
  fallback_present : Bool,
) -> Bool where {
  proof_ensure: r => action != 1 || r == true,
  proof_ensure: r => action != 2 || r == fallback_present,
  proof_ensure: r => action == 1 || action == 2 || r == present,
} {
  if action == 1 {
    true
  } else if action == 2 {
    fallback_present
  } else {
    present
  }
}
