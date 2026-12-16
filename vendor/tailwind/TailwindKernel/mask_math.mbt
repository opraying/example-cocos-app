/// - **Overlay**: builder-values — Formally verified variant-state/position bit assignments, idempotent mask joins, and class-merge last-wins/important laws for `Tailwind` variant masks and `TailwindMerge.cn_merge`.

///|
/// Variant-state bit by code (`0=pressed .. 20=window-inactive`), matching the `TW_STATE_*` power-of-two assignments in `Tailwind/types.mbt`.
#inline
pub fn state_bit(
  code : Int32,
) -> Int32 where {
  proof_require: 0 <= code,
  proof_require: code <= 20,
  proof_ensure: r => r == state_bit_logic(code),
  proof_ensure: r => 1 <= r,
} {
  if code == 0 {
    1
  } else if code == 1 {
    2
  } else if code == 2 {
    4
  } else if code == 3 {
    8
  } else if code == 4 {
    16
  } else if code == 5 {
    32
  } else if code == 6 {
    64
  } else if code == 7 {
    128
  } else if code == 8 {
    256
  } else if code == 9 {
    512
  } else if code == 10 {
    1024
  } else if code == 11 {
    2048
  } else if code == 12 {
    4096
  } else if code == 13 {
    8192
  } else if code == 14 {
    16384
  } else if code == 15 {
    32768
  } else if code == 16 {
    65536
  } else if code == 17 {
    131072
  } else if code == 18 {
    262144
  } else if code == 19 {
    524288
  } else {
    1048576
  }
}

///|
/// Sibling-position bit by code (`0=first, 1=last, 2=odd, 3=even, 4=only`), matching the `TW_POS_*` assignments in `Tailwind/types.mbt`.
#inline
pub fn pos_bit(
  code : Int32,
) -> Int32 where {
  proof_require: 0 <= code,
  proof_require: code <= 4,
  proof_ensure: r => r == pos_bit_logic(code),
  proof_ensure: r => 1 <= r,
} {
  if code == 0 {
    1
  } else if code == 1 {
    2
  } else if code == 2 {
    4
  } else if code == 3 {
    8
  } else {
    16
  }
}

///|
/// Verify state bits are strictly increasing (hence pairwise distinct) in code.
pub fn state_bit_order_check(
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: 0 <= lo,
  proof_require: lo < hi,
  proof_require: hi <= 20,
  proof_ensure: r => r == true,
} {
  state_bit(lo) < state_bit(hi)
}

///|
/// Verify position bits are strictly increasing (hence pairwise distinct) in code.
pub fn pos_bit_order_check(
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: 0 <= lo,
  proof_require: lo < hi,
  proof_require: hi <= 4,
  proof_ensure: r => r == true,
} {
  pos_bit(lo) < pos_bit(hi)
}

///|
/// Join one variant-state bit into a mask idempotently: the arithmetic form of `mask | bit` (adds the bit only when absent), matching `cond.states | bit` accumulation.
#inline
pub fn mask_add_bit(
  mask : Int32,
  code : Int32,
) -> Int32 where {
  proof_require: 0 <= mask,
  proof_require: 0 <= code,
  proof_require: code <= 20,
  proof_ensure: r => r == mask_add_bit_logic(mask, code),
  proof_ensure: r => r == mask || r == mask + state_bit_logic(code),
} {
  let bit = state_bit(code)
  if mask / bit % 2 == 1 {
    mask
  } else {
    mask + bit
  }
}

///|
/// Verify mask joins are idempotent: joining the same bit twice equals joining it once.
pub fn mask_add_bit_idempotent_check(
  mask : Int32,
  code : Int32,
) -> Bool where {
  proof_require: 0 <= mask,
  proof_require: 0 <= code,
  proof_require: code <= 20,
  proof_ensure: r => r == true,
} {
  let once = mask_add_bit(mask, code)
  mask_add_bit(once, code) == once
}

///|
/// Verify mask joins are monotone: joining a bit never clears mask content (`result >= mask`).
pub fn mask_add_bit_monotone_check(
  mask : Int32,
  code : Int32,
) -> Bool where {
  proof_require: 0 <= mask,
  proof_require: 0 <= code,
  proof_require: code <= 20,
  proof_ensure: r => r == true,
} {
  mask_add_bit(mask, code) >= mask
}

///|
/// Verify two distinct state bits are disjoint: their sum strictly exceeds each bit alone and equals neither.
pub fn mask_two_bits_disjoint_check(
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: 0 <= lo,
  proof_require: lo < hi,
  proof_require: hi <= 20,
  proof_ensure: r => r == true,
} {
  let bit_lo = state_bit(lo)
  let bit_hi = state_bit(hi)
  let joined = bit_lo + bit_hi
  joined > bit_lo && joined > bit_hi && joined != bit_lo && joined != bit_hi
}

///|
/// Whether an existing important utility blocks an incoming plain utility in the same conflict group, matching `TailwindMerge` merge precedence.
#inline
pub fn merge_blocked(
  existing_important : Bool,
  incoming_important : Bool,
) -> Bool where {
  proof_ensure: r => r == (existing_important && !incoming_important),
} {
  existing_important && !incoming_important
}

///|
/// Per-family merge value: last wins within the same variant scope, previous value preserved across disjoint scopes.
#inline
pub fn merge_value(
  old_v : Int32,
  new_v : Int32,
  same_scope : Bool,
) -> Int32 where {
  proof_ensure: r => r == merge_value_logic(old_v, new_v, same_scope),
} {
  if same_scope {
    new_v
  } else {
    old_v
  }
}

///|
/// Verify merge laws: same-scope last-wins, cross-scope preservation, idempotence, last-wins associativity, and the important-blocking truth table.
pub fn merge_laws_check(
  old_v : Int32,
  new_v : Int32,
  other_v : Int32,
  same_scope : Bool,
  existing_imp : Bool,
  incoming_imp : Bool,
) -> Bool where {
  proof_ensure: r => r == true,
} {
  let merged = merge_value(old_v, new_v, same_scope)
  let same_scope_wins = !same_scope || merged == new_v
  let disjoint_preserved = same_scope || merged == old_v
  let idempotent = merge_value(new_v, new_v, same_scope) == new_v
  let step1 = merge_value(old_v, new_v, true)
  let last_wins = merge_value(step1, other_v, true) == other_v
  let imp_laws = merge_blocked(true, false) &&
    !merge_blocked(true, true) &&
    !merge_blocked(false, false) &&
    !merge_blocked(false, true) &&
    (!existing_imp || incoming_imp || merge_blocked(existing_imp, incoming_imp)) &&
    (
      !(existing_imp && !incoming_imp) ||
      merge_blocked(existing_imp, incoming_imp)
    )
  same_scope_wins && disjoint_preserved && idempotent && last_wins && imp_laws
}
