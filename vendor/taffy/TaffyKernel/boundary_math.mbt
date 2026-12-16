/// - **Overlay**: c-procedural — Formally verified relayout-boundary standing decision, escaping-OOF soundness, and text-boundary backoff state machine wired into `Taffy/layout_tree*.mbt`.

///|
/// Default text relayout-boundary backoff tick count (`3`).
pub const BOUNDARY_BACKOFF_TICKS : Int32 = 3

///|
/// Formally verified relayout-boundary standing predicate for `LayoutTree::relayout_boundaries_inner`.
///
/// A boundary output stands (allowing ancestors to retain cached layout) if and only if:
/// 1. Neither `before` nor `after` has escaping `oof_candidates` (`!has_escaping_oof`), AND
/// 2. Either the full output is identical (`exact_equal` with consistent invariants), OR
///    both axes clip overflow (`clips_both`) while outer size, exported `first_baseline`,
///    and collapsible margin outputs are all unchanged.
#inline
pub fn boundary_output_stands(
  exact_equal : Bool,
  clips_both : Bool,
  same_size : Bool,
  baseline_relevant : Bool,
  same_baseline : Bool,
  same_margins : Bool,
  has_escaping_oof : Bool,
) -> Bool where {
  proof_require: !exact_equal || (same_size && same_baseline && same_margins),
  proof_ensure: stands => !has_escaping_oof || stands == false,
  proof_ensure: stands => same_size || stands == false,
  proof_ensure: stands => {
    !(baseline_relevant && !same_baseline) || stands == false
  },
  proof_ensure: stands => same_margins || stands == false,
  proof_ensure: stands => clips_both || exact_equal || stands == false,
  proof_ensure: stands => {
    has_escaping_oof ||
    (
      !exact_equal &&
      !(clips_both &&
      same_size &&
      (!baseline_relevant || same_baseline) &&
      same_margins)
    ) ||
    stands == true
  },
} {
  if has_escaping_oof {
    false
  } else if exact_equal {
    true
  } else {
    clips_both &&
    same_size &&
    (!baseline_relevant || same_baseline) &&
    same_margins
  }
}

///|
/// Consume one text relayout-boundary backoff tick (`remaining` in `[0, BOUNDARY_BACKOFF_TICKS]`).
/// Returns `{ first: next_remaining, last: consumed_flag }` where `consumed_flag == 1` iff a tick was consumed.
#inline
pub fn boundary_backoff_consume(
  remaining : Int32,
) -> IntRange where {
  proof_require: 0 <= remaining,
  proof_require: remaining <= BOUNDARY_BACKOFF_TICKS,
  proof_ensure: r => 0 <= r.first,
  proof_ensure: r => r.first <= BOUNDARY_BACKOFF_TICKS,
  proof_ensure: r => r.last == 0 || r.last == 1,
  proof_ensure: r => remaining != 0 || (r.first == 0 && r.last == 0),
  proof_ensure: r => remaining <= 0 || (r.first == remaining - 1 && r.last == 1),
} {
  if remaining > 0 {
    { first: remaining - 1, last: 1, }
  } else {
    { first: 0, last: 0, }
  }
}

///|
/// Decide whether upward dirty propagation in `LayoutTree::mark_dirty_inner` may stop
/// and queue `node` as a relayout boundary.
#inline
pub fn dirty_walk_should_stop(
  is_first : Bool,
  bypass_self : Bool,
  is_boundary : Bool,
  backoff_consumed : Bool,
) -> Bool where {
  proof_ensure: stop => !(is_first && bypass_self) || stop == false,
  proof_ensure: stop => is_boundary || stop == false,
  proof_ensure: stop => !backoff_consumed || stop == false,
  proof_ensure: stop => {
    (is_first && bypass_self) ||
    !is_boundary ||
    backoff_consumed ||
    stop == true
  },
} {
  !(is_first && bypass_self) && is_boundary && !backoff_consumed
}
