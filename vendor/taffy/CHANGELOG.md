# Changelog

## [0.3.17] - 2026-12-12

_Changes since `b6f65d331d850d272955a8168530fbd8b2645c8a`_

### Bug Fixes

- fix(package): ship only packages and standard docs (#2) (`e6610c1`)

## [0.3.16] - 2026-12-12

_Milestone m0: unpublished._

## 0.3.16 (2026-12-12)

- Fix (incremental relayout soundness): `flex_calculate_children_base_lines_for_mode` now probes leaf baseline items with `RunMode::ComputeSize` and snapshots/restores subtree `unrounded_layout` + `last` (clearing probe cache slots) when probing container items under a `ComputeSize` parent pass, preventing baseline-aligned row children from being overwritten to `(0, 0)` when an outer resize hits the row's `PerformLayout` cache.

## 0.3.15 (2026-12-11)

- Fix (Milestones 4–6 formal verification via `moon prove`, 55 goals proved, 0 axioms): fix table overlap-skip, 4096 slot-key alias, flex-boundary eligibility, escaping out-of-flow containment, and clipped-baseline relayout-boundary bugs; prove 1/64-px cumulative rounding.

## 0.3.14 (2026-12-11)

- Fix (regression from 0.3.13): the hypothetical cross-size probe skip for stretched flex items broke incremental relayout above dirty boundaries — skipping the probe meant the item subtree was never visited during the parent's layout pass, so boundary relayouts kept reporting the pre-change size as standing and ancestors retained stale heights (visible as blank gaps / overlapping rows after filter-driven row removals in scrolling AppKit content). The probe is restored unconditionally; the optimization will return only with dirty-aware visitation. Layout results otherwise identical to 0.3.13.

## 0.3.13 (2026-12-11)

- Perf: flexbox skips the hypothetical cross-size probe of an auto-cross `stretch` item (no cross auto margins, not `visibility: collapse`) in a single-line container with a definite cross size. CSS Flexbox §9.4 sizes that line to the container's inner cross size and stretches the item to it, so the probe (a full ComputeSize layout of the item's subtree) was never read; the item now records the stretched size directly. On a 1001-node column-of-rows tree (100 padded rows × 9 text leaves) this removes three of the five ComputeSize passes each row got per layout; ComputeSize flex passes drop from 502 to 201 per layout and a width change of the root goes from ≈4.7–5.2 ms to ≈3.6–3.9 ms (M1 Max, release). Layout results are unchanged.

## 0.3.12 (2026-12-11)

- **Fixed-size containers are relayout boundaries for outside changes**: `LayoutTree::compute_child_layout` drops `parent_width` / `parent_height` from the layout-cache key of a Flex or Block container whose style has no parent-relative length (`%` / `calc()` in its sizes, min/max, flex-basis, padding, border, margin, inset or gaps). Such a container lays out the same under any parent size, so a box with a fixed width and height stays a cache hit when only its parent resizes and its subtree is not laid out again (e.g. a window resize). Layout results are unchanged; Grid / Table containers and leaves keep the parent size in their key.
- Perf: grid skips the unused min-content contribution and a redundant out-of-flow scan.
- Tests: deterministic PRNG flex+grid parity fuzz test; 5000-node and 50-level stress test.

## 0.3.11 (2026-12-10)

- **Automatic `dirty_boundaries` draining in `compute_layout_with_measure` (`B-P0-01`)**: `LayoutTree::compute_layout_with_measure` now drains pending `dirty_boundaries` belonging to `root` before resolving root layout (skipping redundant sub-root relayout when all ancestors up to `root` are already dirty, skipping hidden ancestors, and preserving multi-root isolation and idempotent explicit `relayout_boundaries`).
- **Definite-height monotonic text measure caching, `MEASURED = 8` ring eviction, Yoga cross-mode reuse, and exact-input leaf dedup (`B-P1-03`)**:
  - Replaced the `n.measured = None` capacity cliff in `record_measured` with a bounded ring cursor (`LayoutNode.measured_cursor`).
  - Replaced `find_monotonic_text_measure` with two-tier `find_leaf_measured_hit` (Tier 1 exact-input dedup across `RunMode`/`RequestedAxis` and unused `parent_width`/`parent_height`; Tier 2 Yoga cross-mode `sizeIsExactAndMatchesOldMeasuredSize`, `oldSizeIsMaxContentAndStillFits`, `newSizeIsStricterAndStillValid`, and unconstrained definite-height text reuse with `%`/`Calc` parent-size guards), preserving cached `first_baseline`.
  - Stored non-Grid `ComputeSize` outputs under `RequestedAxis::Both` in `LayoutCache`.
- **Flexbox baseline fixes (`B-P1-01a/b/c`)**:
  - Computed baseline for single baseline-aligned row children (`n_base == 0` skip instead of `n_base <= 1`).
  - Passed `known_width=Some(item.target_main)` in `flex_calculate_children_base_lines` and propagated refreshed `first_baseline` from `flex_determine_hypothetical_cross` and `flex_place_items_full`.
  - Computed column flex container `first_baseline` from the actual placed `y` (honouring `justify-content`, `column-reverse`, main auto-margins, and `position: relative` offsets across both `PerformLayout` and `ComputeSize`) with child bottom-edge fallback when `first_baseline` is `None`.
- **Text-node pixel-grid ceiling (`B-P1-02`)**: Added `round_text_box_cumulative` and `round_box_cumulative_with(..., is_text~ : Bool = false)` (floor left/top, ceil fractional right/bottom without inflating already pixel-aligned text), automatically applied by `LayoutTree::round_tree_cumulative` to text leaf nodes (`context is Some(_)`).
- **`TaffyVirtual` `load_more_at` reset & last-item guard (`B-P0-02`)**: `ListState::update_window` now resets `load_more_at = None` when `!near_end` (symmetric with `load_more_at_start`) and requires the last item (`count - 1`) to be reached in the render window before firing `edges.end`.

## 0.3.10 (2026-12-10)

- **Flex-wrap IEEE-754 ULP tolerance (`1.0e-6`)**: `flex_collect_lines` (`Taffy/flexbox_flexible.mbt`) and `flex_balanced_line_item_counts` (`Taffy/flexbox_balance.mbt`) now tolerate `1.0e-6` rounding drift when comparing accumulated line main size against `limit`, preventing spurious second-line wrapping when a parent's `(content + padding) - padding` roundtrip drops 1–2 ULPs across a power-of-2 boundary.

## 0.3.9 (2026-12-09)

- **Negative `row_gap` / `column_gap` are honoured** by `resolve_style_row_gap` / `resolve_style_column_gap`. They are not CSS `gap` values: style lowering uses them for Tailwind `-space-x-*` / `-space-y-*` (negative sibling margins), so overlapping dot clusters and avatar stacks lay out like the browser.

## 0.3.2 (2026-12-03)

- **CSS Grid `%` & `calc()` Edge Resolution**: Resolved `padding_dim`, `border_dim`, and `margin_dim` via `resolve_padding_border_axes`, `resolve_box_sizing_adjustment`, `resolve_style_padding`, `resolve_style_border`, and `resolve_style_margin` with `tree.calc_resolver` across Grid track sizing (`grid_item.mbt`), baseline shimming (`grid_distribute.mbt`), overflow/client box & OOF static positioning (`grid_compute.mbt`), and item border/overflow calculation (`grid_align.mbt`).
- **Grid `minmax(auto, calc(...))` & `active_calc_resolver` Unwind Safety**: Added the missing `Calc(id)` arm to `grid_dim_definite_limit` (`grid_tracks.mbt`) and scoped `active_calc_resolver` restoration with `defer` in `LayoutTree::compute_child_layout` (`layout_tree_compute.mbt`) and `compute_grid_layout_with_measure` (`grid_compute.mbt`).
- **Zero-Alloc `layout_style_is_unstyled`**: Replaced the 60-field `LayoutStyle::clone_with` allocation on every `set_style`/`set_holder` call in `layout_style_is_unstyled` (`layout_style_box.mbt`) with pre-allocated `(WritingDirection, WritingMode)` singletons and a `physical_equal` fast path.

## 0.3.1 (2026-12-03)

- **Virtualized List `ListState::set_count` Fix**: Unbind out-of-range active slots, clear stale `requested`/`rendered` state (for indices `>= count` and all slots when `count == 0`), and prune `kept`/`moved` entries when shrinking `count`, fixing bind suppression across `set_count(0) -> update_window() -> set_count(N)` cycles.
- **Dangling / Aliased `NodeId` Safety in `hoisted` & `paint_order`**: Purge detached nodes (and detached subtrees) from `parent.paint_order` and ancestor `hoisted` lists on `remove`, `remove_child`, and `set_children`—walking across `is_boundary` relayout boundaries to dirty claiming ancestors; clear `hoisted`/`paint_order` in `compute_hidden_layout`; detach existing parent before reparenting in `insert_child_at_index`.
- **`LayoutCache` & `record_measured` Edge-Case Fixes**: Clamp `+Infinity` / `> f32::MAX` keys to `f32::MAX` (`0x7F7FFFFFU`) and map `NaN` to `0U` in `f64_to_nonneg_f32_bits` so `Definite(+Infinity)` never collides with `MinContent` and `Some(+Infinity)` never collides with `None`/`MaxContent`; use `NaN`-safe `LayoutInput` equality in `record_measured` to avoid measure history thrashing.
- **Hot-Path Layout & Virtualizer Optimizations**:
  - Removed dead `flex_styled_known_size` call in `flexbox_place.mbt` and avoided empty `Array` allocations in `flexbox_compute.mbt` (`collapsed_items`, `bubbled_oof`) and `grid_compute.mbt` (`oof_list`).
  - Guarded Pass 1 & Pass 2 of `compute_table_layout` so `1x1` cells do not recompute and discard `table_cell_preferred`.
  - Replaced `O(N^2)` deduplication/insertion in `LayoutScopeBook` with `push` + `sort()`/`dedup()` in `take_scopes`.
  - Upgraded `Fenwick::from_sizes` to `O(N)` linear construction and populated `ListState::rebuild_offsets` directly without allocating an intermediate `sizes` array.
  - Honored `capacity` in `LayoutTree::with_capacity`.
- **CI Script Hygiene**: Added `--git-common-dir` worktree fallback and prior-semver API diff fallback to `scripts/ci.sh`.

## 0.3.0 (2026-12-01)

- **Module Rename to `opraying/taffy` (`mbt-taffy`)**: Renamed module from `opraying/layout` to `opraying/taffy` with packages `Taffy` and `TaffyVirtual` and unified CLI `./scripts/taffy-build.sh`.
- **`Position::Static` & `LayoutStyle::css_default()`**: Added `Position::Static` (does not trap `position: absolute` descendants unless root, `transform`/`filter`, or `contain: layout | paint`) while preserving backwards-compatible `LayoutStyle::default()`, plus `LayoutStyle::css_default()` matching upstream `taffy-0.16.0` `Style::DEFAULT`.
- **Percentage & `calc()` Edges/Gaps + `Dimension::Calc(Int)`**: Added `Dimension::Calc(Int)` + `LayoutTree::set_calc_resolver`, and dimension-typed `padding_dim` / `margin_dim` / `border_dim` / `row_gap_dim` / `column_gap_dim` with ergonomic `%` & `Dimension` builders and a zero-overhead pixel-only fast path across Flexbox, Grid, Block, and Out-of-Flow.
- **Alignment, `BalanceReverse`, `TextAlign`, `Contain`, and Item Flags**:
  - `AlignItems`: added `Start`, `End`, `SelfStart`, `SelfEnd`, and `Safe*` overflow-protection variants (`SafeStart`, `SafeEnd`, `SafeFlexStart`, `SafeFlexEnd`, `SafeCenter`, `SafeSelfStart`, `SafeSelfEnd`) respected in Flexbox (with single-line definite cross-size fix), Grid, and OOF.
  - `AlignContent`: added `Normal` and `Safe*` overflow-protection variants.
  - `FlexWrap::BalanceReverse`: balanced line breaking with reversed cross-axis stacking.
  - `TextAlign` (`Auto | LegacyLeft | LegacyRight | LegacyCenter`) applied in Block layout.
  - `Contain` bitflags (`size`, `inline_size`, `layout`, `style`, `paint`) + `item_is_table` / `item_is_replaced` flags.
- **Grid OOF Grid-Area Containing Block (`DetailedGridInfo`), Hoisted OOF Rounding & `print_tree`**:
  - Stored computed track positions (`DetailedLayoutInfo::DetailedGrid(DetailedGridInfo)`) on Grid containers and resolved `position: absolute` children's `grid-column` / `grid-row` / `grid-area` containing blocks per W3C CSS Grid §9.1.
  - Updated `LayoutTree::round_tree_cumulative` to visit hoisted OOF boxes via their containing block's `hoisted` list so rounding is relative to the actual containing block.
  - Added `LayoutTree::print_tree(self, root)` debug tree formatter.
- **Expanded Live Dual Differential Parity Oracle**: Stage 1 Rust `taffy-0.16.0` (`153/153` trees, `1154` node checks across `native + js`, `0.0000px` max unrounded diff, `0.0px` rounded diff) and Stage 2 Headless Chromium W3C (`72/72` scenes, `566` node checks across `native + js`, `0.005px` max diff).

## 0.2.0 (2026-12-01)

- **Full CSS Grid Engine (`taffy-0.16.0` port)**: Upgraded from the `0.1.0` 1x1 lite subset to the complete OriginZero `CellOccupancyMatrix` (`Row`, `Column`, `RowDense`, `ColumnDense` auto-placement, negative grid lines `-1`/`-2`, negative & positive implicit track expansion, `grid-auto-rows`/`grid-auto-columns` cycling, multi-track `span N`, named lines & areas), full §11.4–11.8 Track Sizing Algorithm (intrinsic sizing across both `span = 1` and `span > 1` items via water-filling extra-space distribution, `minmax`, `fit-content`, iterative `fr` solver, `repeat(auto-fill)` & `repeat(auto-fit)` empty-track collapse, §11.8 `auto`-only stretch, `%` track indefinite re-run), grid item baseline shimming, container `BoxSizing::ContentBox`, `aspect_ratio`, and RTL track/item alignment.
- **Intrinsic Sizing Keywords, `BoxSizing`, Scrollbar Gutters & Scrollable Overflow**: Added `Dimension::{MinContent, MaxContent, FitContent, FitContentPercent, FitContentKeyword, Stretch}`, `BoxSizing::{BorderBox, ContentBox}`, `scrollbar_width` gutter reservation (`overflow: scroll`), and W3C `scrollWidth`/`scrollHeight` + Taffy `content_size` scrollable overflow tracking (`LayoutBox.content_width` / `content_height`) across Flexbox, Grid, Block, and Out-of-Flow.
- **Flexbox, Block/Float & Out-of-Flow Spec Accuracy**:
  - Flexbox: `RowReverse`/`ColumnReverse`, `FlexWrap::Balanced` DP (`flex_line_count`), `visibility: collapse` cross-axis struts, automatic minimum size (`min-width: auto`/`min-height: auto` clamped by specified/max/transferred `aspect_ratio`, suppressed on scroll containers), Taffy #696/#937/#1151 `margin: auto` + `gap` & overflow alignment preservation, `wrap-reverse` cross-axis inversion, and container baseline.
  - Block & Float: CSS2 §9.4.1 `block_establishes_new_bfc` rules (`FlowRoot`, scroll containers, floats, OOF), empty self-collapsing block margin propagation across nested blocks, multi-float `FloatBands` horizontal-fit wrapping + `clear: left | right | both` + BFC float avoidance.
  - Out-of-Flow: Full CSS Position 3 IMCB resolution, static-position rectangle & alignment in Flex/Grid/Block when both insets are `Auto`, `inset` + `margin: auto` centering, transferred `aspect_ratio`, sizing keywords, CB border/gutter offset, and scrollable overflow merge.
- **Performance & 9-Slot Bit-Packed `LayoutCache`**: Replaced the unbounded linear-scan cache with Taffy 0.16.0's O(1) bounded 9-slot cache (1 `PerformLayout` + 8 `ComputeSize` measure slots with inline slot-0 scalars, packed overflow arrays, bit-packed `UInt64` keys, per-slot 3-bit `CacheMode`, `RequestedAxis` single-axis/dual-axis reuse, and second-chance clock eviction), plus zero-allocation hot-loop singletons (`OverflowAcc`, immutable default style/empty arrays, 1x1 auto-grid fast path) and expanded `bench/` with `grid_multispan_dense_autofit` and `flex_in_grid_deep`.
- **Live Dual Differential Parity Oracle (`./scripts/verify-parity.sh`)**: Added automated verification against both upstream Rust `taffy-0.16.0` (`141/141` trees, `0.0000px` max unrounded diff, `0.0px` rounded diff on `native + js`) and real Headless Chromium via `playwright-core` (`64/64` W3C CSS scenes including `scrollWidth`/`scrollHeight`, `<= 0.005px` max diff), plus distilled parity & cache tests baked into `moon test`.

## 0.1.0 (2026-11-30)

- Initial release of standalone pure-MoonBit (`native + js`, zero-FFI) CSS layout engine and virtual geometry module `opraying/layout`.
- `Layout`: Consumer-neutral geometry (`Point`, `Size`, `Rect`, `ClipRect`, `Edges`, `NodeFlags`), `LayoutStyle` (Flexbox, CSS Grid, Block, Table, Out-of-Flow, Sticky, writing modes, aspect ratio, CSS shorthand parsers), slab-allocated `LayoutTree` with dirty relayout boundaries and 8-slot leaf measure caching, Flexbox/Grid/Block/Table/OOF/Sticky compute engines, cumulative 1/64-pixel zero-seam rounding (`round_tree_cumulative`), layout scope transition tracking, and measurement/caret page walks.
- `LayoutVirtual`: Headless O(log N) Fenwick tree variable-height prefix sums (`Fenwick`), virtualized list windowing + overscan + cell recycling + sticky headers + anchor preservation (`ListState`), and viewport-clamped flip/shift/cover overlay placement (`overlay_place`, `overlay_place_fitted`, `overlay_cover_origin`, `OverlayBook`).


