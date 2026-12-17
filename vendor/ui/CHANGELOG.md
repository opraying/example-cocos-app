# Changelog

## [0.6.1] - 2026-12-12

_Changes since `6b501824f7611a2f53be43de893d7ace9bfde2d6`_

### Bug Fixes

- fix(package): ship only packages and standard docs (#2) (`259ef84`)

## [0.6.0] - 2026-12-12

_Changes since `0945d9a1db6665e42e66af372134cb9401ddd948`_

### Features

- feat(ui): P1 component authoring fixes — duplicate-key suffix with instance_path propagation, on_emit reconciliation updates, ViewNode::forget_env (`a84b80e`)
- feat(ui): add PropValue::Bytes and ViewBuilder::prop_bytes (0.5.4) (`487680f`)
- feat: bound children, query persistence, router, markdown, and UiKit updates (v0.5.0) (`dc7d6b6`)

### Bug Fixes

- fix(ui): guard UiEmitComp dispatch with child_disposed FIFO queue and align reactive 0.1.6 (0.5.9) (`06a072e`)
- fix(ui): bound RuntimeContext.log to 512-entry ring buffer and skip idle @async.now() (`1ddb734`)
- fix(ui): probe accepts_props before refreshing child emit (B4) (`730ff8a`)
- fix(ui): gate props-mismatch remount behind per-comp opt-in (B2) (`adabba7`)
- fix(ui): build child instance_paths from reconciling parent; remount on props unpack failure (`18201ae`)
- fix(Ui): serialize re-entrant dispatch via shared FIFO queue with disposed guards (`a55f52e`)

### Performance & Refactors

- perf(ui): cut per-frame allocations in virtualizer layout, SSR escaping, text_of, markdown and forms (`9a7c0cd`)
- perf(Ui): decouple QueryPersistenceState and core/json via QueryStore hook (v0.5.2) (`3132fce`)

### Other Changes

- release(ui): 0.6.0 — O(N) render query sync, UiDom listener diffing, tasks off frozen UiKit (`c6e2bc8`)
- docs: freeze opraying/ui/UiKit (Component Authoring Spec §8 P3) (`2c7d631`)
- docs(ui): note ChildMount.remount_on_props_mismatch in Unreleased Breaking (`ec7225f`)
- chore(ui): bump 0.5.8 for local-registry P1 integration (accumulate to 0.6.0) (`2f7b5a5`)
- chore(ui): bump 0.5.7 for local-registry P1 integration (accumulate to 0.6.0) (`7186867`)
- chore(ui): bump 0.5.6 for local-registry P1 integration (accumulate to 0.6.0) (`27f03c1`)
- test(ui): cover bound/feature on_emit refresh, deferred mount emits, forget_env capability resolution; document '#' reserved keys (`88324e4`)
- chore(ui): bump 0.5.5 for local-registry P1 integration (accumulate to 0.6.0) (`ac94462`)
- ci: check version() against moon.mod (`e84d5b3`)
- build: check-fmt.sh covers moon.pkg/moon.mod (objc2 version) (`c166219`)
- chore(deps): reactive 0.1.3; Ui::version() back in sync (v0.5.3) (`6aec33a`)
- chore: bump opraying/js and opraying/reactive to latest local versions (`4cb9098`)
- docs: replace README example with a short UI component (`70541eb`)
- docs: unify AGENTS.md to standard mbt-* template (`3cf6346`)
- docs: rewrite the README around scripts, design, and an example (`90be178`)

## 0.6.0 — 2026-12-11

- **Performance**:
  - Switched render-phase query sync (`mount_comp_instance_with_shared` and `mount_emit_instance`) from recursive `sync_queries()` to local `sync_self_queries()`, eliminating O(N²) render-depth traversals.
  - Replaced full listener teardown/rebind on every patched element in `UiDom` (`UiDom/dom_host.mbt`) with in-place `LiveEventSlot` diffing (`pd_ref`/`cb_ref`), avoiding DOM `addEventListener`/`removeEventListener` churn for unchanged event names.
- **Frozen Layer Cleanup**:
  - Migrated `examples/tasks/app` off frozen `opraying/ui/UiKit` onto `@UiHtml` semantic ARIA elements.
- **Included from 0.5.x integration builds**:
  - Guarded `mount_emit_instance` (`UiEmitComp`) dispatch with `child_disposed` and `make_queued_dispatcher`, and aligned `opraying/reactive@0.1.6`.
  - Formalized the 0.6.0 breaking changes below (`ChildMount::mount_fn`, `ChildMount::remount_on_props_mismatch`, `FeatureMounter::make`).

## Breaking (0.6.0)
  - `ChildMount::mount_fn` (and the feature mount callback behind `FeatureMounter`) gained a final `effective_key : String` parameter. Mount closures must build the child's `instance_path` from this effective key — not from the declared `key` — so duplicate siblings that reconciliation auto-suffixes (`#2`, `#3`, …) receive distinct instance paths and `ViewCtx::id()`s.
  - `ChildMount::mount_fn` (and the feature/bound-child mount callbacks) now also receive the reconciling parent's `instance_path` at reconcile time, before the effective key. Mount closures must build the child's `instance_path` from that parent path — not from the `ViewCtx` captured when the node was constructed — so content-slot subtrees built by an outer component nest under the host component that actually reconciles them (e.g. `root/Dialog[]/Switch[]`) instead of colliding with same-named siblings at the outer scope.
  - Child reconciliation can now remount on props unpack failure, but only as a per-component opt-in: `UiComp::make` / `UiEmitComp::make` gained `remount_on_props_mismatch~ : Bool = false`. When a different component definition (different props `SlotKey`) reconciles under the same comp_name+key (Child and bound-child paths) and the existing instance's comp opted in, the stale instance is disposed and a fresh instance is mounted with the new props; otherwise the existing instance is retained with its old props unchanged (the pre-0.5.6 silent-ignore behavior). `ChildInstance::update_props` returns `false` on unpack failure to signal the mismatch, and the opt-in flag is carried on the instance from its comp definition (feature wrappers propagate their inner instance's flag; feature fallback instances never remount). Reconciliation now probes first (`ChildInstance::accepts_props`, a probe-only unpack test with no state change; feature wrappers propagate the inner result and fallback instances accept everything) BEFORE refreshing the emit handler, and the remount decision is taken only on probe rejection as old-instance flag OR new-spec flag (the spec carries the new comp's opt-in from `child_on`/`bind_child` construction): on acceptance the new emit wrapper is installed and then props update (latest closure wins); on rejection with opt-in on either side the instance is disposed and remounted; on rejection with no opt-in, NEITHER props nor emit are touched — non-opted instances keep BOTH props and emit at mount-time state when unpack fails. Installing a refreshed emit wrapper on a retained instance would unpack events with the new comp's fresh `ev_slot` while the instance packs with the old comp's, silently dropping every event (B4; this broke fresh-comp-per-render emitters such as `reactive_dyn`/`reactive_scoped` subtrees, whose events never reached the parent after the first settle re-render). Consequence pattern: components created fresh per render — each `UiEmitComp::make` call mints a new `props_slot`, as `reactive_dyn`/`reactive_scoped` do on every call — have a unique props slot per render, so with the opt-in enabled they would remount (re-running `init`/`build`) on every parent re-render and lose internal state such as `owned_signals`; the default keeps them stable across re-renders. Only opt in for statically-defined comps whose identity can genuinely change under a fixed name+key.
  - `ChildMount` gained a public read-only field `remount_on_props_mismatch : Bool` (the new component's opt-in, set by `child`/`child_on`; `false` for feature nodes), and `ChildInstance` gained the private probe `accepts_props`. `ChildMount` cannot be constructed outside the package, so only code that pattern-matches or reads `ChildMount` fields sees the new field.
  - `FeatureMounter::make` signature changed: its mount callback is now `(Dyn, (Dyn) -> Unit, RuntimeContext, String, String) -> ChildInstance`, gaining the reconciling parent's `instance_path` and the effective key as trailing parameters (the same two parameters as `ChildMount::mount_fn` above). Custom `FeatureMounter::make(...)` callers must accept the two trailing `String`s and build the feature instance path from them.

## 0.5.0 — 2026-12-03

- **Breaking**:
  - Removed `#11188` `KeepAliveScope` and `ViewCtx::{keep_alive, keep_alive_where, keep_alive_scoped}`, replaced by `#11276` **Bound Children** (`CompChild`, `BoundChildSlot`, `BoundChildManySlot`, `UiComp::{bind_child, bind_child_opt, bind_child_many}`, `UiEmitComp::{bind_child, bind_child_opt, bind_child_many}`, and `children?` on `UiComp::make`, `UiEmitComp::make`, `CompLogic::make`, `UiHtml::{component, emit_component}`) with 1:1 API symmetry to `opraying/effect-ui@0.9.0`.
  - Extended `VNode[Msg]` with `BoundPlace(slot_name~, item_key~, fallback~)`, `LayerEntry` with `ScopedQueryCache`, `SubKind[Msg]` with `RouterUnsettledSub`, `CompQuery.args_fn` with `SharedReads`, and `QueryPersistenceConfig` with `batch_writes : Bool`.
- **Added**:
  - **`#11276` Bound Children (`Ui/bound_children.mbt`)**: declarative child lifecycle tied to parent `children=[...]` evaluation; unplaced bound children keep their `Model`, queries, subscriptions, and `on_emit` forwarding alive while parking their reactive `Owner` (`Owner::park`/`Owner::unpark`), and dispose cleanly on unbind, dynamic `key` change, or parent disposal.
  - **Queries & Persistence (`#11229`, `#11259`, `#11212`, `#11288`)**:
    - `query_cache_layer()` (`#11229`) to scope isolated query caches (including invalidations and stream teardown) to component subtrees.
    - Verified & tested stream query persistence (`#11259`) restoring latest persisted stream emissions across sessions.
    - Batched persistence flush (`QueryPersistenceConfig::make(..., batch_writes?)`, `RuntimeContext::{set_visible, is_visible, flush_persisted_queries}`, `UiDom` `visibilitychange` listener, and dispose flush, `#11212`).
    - `SharedReads` + `QueryKey::slot_with_reads` / `BoundQuery::slot_with_reads` (`#11288`) passing ancestor `SharedSlot` values into query argument selectors.
  - **Router & Shared State (`#11261`, `#11209`, `#11228`, `#11215`, `#11422`, `#11390`)**:
    - `router_unsettled_sub` (`#11261`) deferring `router_settled_sub` until the last hold is released (dropping superseded navigations).
    - `restore? : Bool` (`#11209`) on `RuntimeContext::new` (`restore_enabled`, `save_history_snapshot`, `history_snapshot`) and `UiDom::{mount_in_element, mount_by_id, hydrate_by_id, hydrate_or_mount_by_id}`.
    - Same-pathname `router_replace_cmd` / `RuntimeContext::notify_replace` (`#11228`) rewriting the current entry URL in place without bumping `nav_index` and settling quietly (`quiet: true, scroll: false`).
    - Linear-time URL preprocessing (`split_path_segments`, `parse_search_params`, `#11422`) and `"/*"` catch-all routing for malformed percent-escapes (`#11215`).
    - `UiComp::with_providers` & `ProviderEntry::{make, unit, relax}` (`#11390`) for app-wide chained headless shared-state providers with snapshot dehydrate/restore.
  - **Markdown (`#11284`, `#11428`, `#11430`)**: `parse_markdown_lenient`, `markdown_document_to_view`, `MarkdownDocument`/`MarkdownBlock`/`MarkdownInline`/`MarkdownListItem`/`MarkdownProblem`/`LenientParsed`, GFM task list checkboxes (`- [ ]` / `- [x]`), 100-level shared nesting limit (`MARKDOWN_MAX_NESTING`), 32-level link parenthesis cap (`MARKDOWN_MAX_LINK_PARENS`), and linear O(n) inline parsing on pathological inputs.
  - **`UiKit` & `Virtualizer` (`#11213`, `#11210`, `#11258`, `#11380`, `#11393`)**:
    - `Virtualizer::is_at_end` and viewport scroll-limit targeting for `ScrollTarget::End` / `follow_end` (`#11213`), plus `overflow-anchor:none` on `VirtualListParts::{viewport, content}` (`#11210`).
    - `swipe_distance?` and `swipe_velocity?` on `toast_provider` (`ToastProviderParts::{swipe_distance, swipe_velocity}`) and `ToastQueueState::dismiss_by_swipe` (`#11258`).
    - `dialog` and `drawer` `parent_open?`, `nested?`, `nested_open_count?` (`is_nested`, `is_stacked`, `nested_overlay_stacked`) nesting only under open parents (`#11380`).
    - `SortableListState::{pointer_down, pointer_move, pointer_up, pointer_cancel}` and multi-list `SortableGroupState` / `SortableGroupParts` / `sortable_group` (`UiKit/kit_sortable_group.mbt`) for cross-list and empty-list moves (`#11393`).

## 0.4.0 — 2026-12-01

- **Added**:
  - **Shared `Virtualizer` Core (`Ui/virtualizer.mbt`)** faithful to `effect/ui/Virtualizer` (`4641c9c7`, incl. `#11189`, `#11191`, `#11192`): `ScrollTarget` (`Index`/`Key`/`Offset`/`End`), `VirtualAlign`, `ScrollBehavior`, `VirtualLayout`, `FollowEnd`, `ScrollTo`, `VirtualItemRef`, `VirtualPosition`, `MeasuredItem`, `VirtualBounds`, `VirtualScrollRequest`, `VirtualizerProps`, `ScrolledEvent`, `VirtualRange`, `VirtualPlan` (pinned previous & approaching sticky headers, leading/between/trailing spacers, target jump offset reconciliation, `offset_of`, `gap_before`, `leading_spacer`), `VirtualizerModel`, `VirtualizerMsg`, and deterministic `Virtualizer::{init, restore, update, plan, target_of, aligned_start, fresh_of, waiting_of, key_of, size_key, end_threshold, same, within}` shared by both `UiKit` and `opraying/ui-native`.
  - **`Feature` (`Ui/feature.mbt`)**: swappable `Feature[Props, Ev]` service keys (`Feature::make`, `Feature::to_layer`, `Feature::to_emit_layer`, `ViewCtx::feature`, `ViewCtx::feature_on`) backed by `SlotKey`/`Dyn` and `Layer` with optional `fallback`.
  - **`QueryPersistence` & Stream/Reactivity Queries (`Ui/persistence.mbt`, `Ui/command_query_sub.mbt`)**: `QueryStore` (`make`, `memory`), `QueryPersistenceConfig`, `QueryPersistence::to_layer`, `RuntimeContext::set_persistence` (restoring persisted `Success` entries as stale on mount and preserving `previous` on offline refetch failure); `BoundQuery::make_stream`, `BoundQuery::from_pubsub`, `QueryKey::to_stream_layer`; and `reactivity_keys` tag invalidation (`QueryTarget::ReactivityKey`, `CmdService::make(..., reactivity_keys?)`, `RuntimeContext::invalidate_reactivity_key`).
  - **Runtime & Lifecycle Hooks (`Ui/component.mbt`, `Ui/view.mbt`)**: `MountedTree::set_props` (in-place root prop updates without remounting), `MountedTree::restore_state_json`, `RuntimeContext::set_on_slow_phase` (`PhaseTiming`), `RuntimeContext::add_lifecycle_listener`, and isolated `KeepAliveScope` (`ViewCtx::keep_alive_scoped`).
  - **`UiKit` Headless Expansion (`UiKit/kit_date_input.mbt`, `UiKit/kit_overlays_lists.mbt`)**: `calendar` (`CalendarDate`, `calendar_month_grid`, `calendar_next_day`), `range_calendar` (`DateRange`, `range_calendar_select`), `date_field`, `number_field` (`NumberFieldState` step/clamp/hold), `otp_field` (`otp_apply_input`/`otp_backspace`), `drawer` (`DrawerSide`, `drawer_should_dismiss`), `DismissalStack`, `toggle`, `toggle_group`, `toolbar` (roving focus), `checkbox_group`, `sortable_list` (`SortableListState` drag + keyboard reorder), `toast_provider` (`ToastQueueState` queue + auto-dismiss + pause/resume + swipe), `avatar`, `meter`, `separator`, and `@Ui.Virtualizer`-backed `virtual_list`.
  - **`UiTesting` (`UiTesting/explore_play.mbt`, `UiTesting/story_play.mbt`)**: `StoryCursor::explore` (bounded BFS message/command interleaving model checker with `ExploreServiceOutcome`, `ExploreReport`, `ExploreViolation`), `StoryCursor::check` & `send_checked`, `PlaySteps` fluent settle-before/after runner over `TestRoot`, `Locator::inside`, and `TestRoot::{count, exists, set_props}`.
  - **`UiDevTools` (`UiDevTools/devtools.mbt`)**: time-travel history ring buffer over `Codec[Model]` JSON snapshots (`Inspector::{history_len, history_index, history_entry, history, record_snapshot, scrub_to, pause, resume_, is_paused, add_exclusion, filtered_log_entries, detach}`) and `Exclusion` (`ComponentName`/`PathExact`/`SubtreePrefix`).

## 0.3.0 — 2026-11-30

- **Breaking**:
  - Replaced internal duplicate signal graph in `Ui/signal.mbt` with `opraying/reactive@0.1.0` (`pub using @Reactive`), exposing `ReadSignal`, `LazyMemo`, `PathStore`/`PathNode`/`PathStep`/`PathVal`, `ContextKey`, `Owner::{park, unpark, is_parked}`, `NodeInfo`, `Stats`, `Kind`, `reconcile_keyed`, and `longest_increasing_subsequence`.
  - Extended `VNode::Element` and `RenderedNode::RElement` with `dyn_attrs~ : Array[(String, () -> String)]` and added `RenderedNode::RDynText(() -> String)`.
- **Added**:
  - `ViewBuilder::dyn_attr` and `ViewCtx::read(ReadSignal[T])` for fine-grained reactive attributes and read-only signal views.
  - Per-node `dyn_owner : @Reactive.Owner?` on `UiDom` `LiveElemState` and `LiveTextState`, binding `FDynText` and `dyn_attrs` directly to `@Reactive.Graph::render_effect` for O(1) DOM updates (including zero-write SSR hydration) without full VDOM re-renders, with deterministic disposal on node replacement/unmount.
  - Per-component `@Reactive.Owner` roots in `MountedTree::mount`, `mount_comp_instance`, and `mount_emit_instance`: `keep_alive` parks offscreen child owners (`Owner::park()`), revives them on re-entry (`Owner::unpark()`), and `keep_alive_where` / unmount cleanly disposes owners and reclaims graph slots.

## 0.2.0 — 2026-11-30

- **Added**:
  - `Ui`: `SharedSlot[S, InMsg]` (`SharedSlot::make`, `SharedSlot::bind`, `ViewCtx::read_shared`, `ViewCtx::read_shared_select`, `send_shared`, `RuntimeContext::provide_shared`), `ViewCtx::keep_alive_where` conditional eviction, `props_eq?` child render memoization, full-tree nested `models[path]` SSR dehydration/hydration (including `UiEmitComp`), and `RuntimeContext::log_entries`.
  - `UiHtml`: Pure-MoonBit zero-XSS CommonMark renderer (`markdown_to_view`, `markdown_is_allowed_url`), `parse_rect_wire` for real `html_measure` `DOMRect` decoding, and table/code/blockquote/details/fieldset/SVG builders.
  - `UiKit`: `roving_next_index` keyboard navigation across `kit_tabs`, `kit_radio_group`, and `kit_select`; `top_layer~` option on `kit_dialog`; plus headless ARIA `kit_alert_dialog`, `kit_menu`, and `kit_combobox`.
  - `UiTesting`: `TestRoot::press_key`, `mount_scene`, and `TestRoot::provide_shared` with automatic dirty refresh.
  - `UiDevTools` (new `native+js` zero-FFI package): deterministic structural JSON `diff_json` (`DiffKind`, `DiffEntry`) and `Inspector` over `MountedTree`.
  - `examples/tasks/ssr` (`native+js` native binary SSR) + `examples/tasks/client` (`js` zero-bundler ES module client) and Real Headless Chromium E2E (`scripts/test-browser-e2e.sh`, wired into `ui-build.sh browser-e2e` and `ci.sh`).
- **Fixed / Improved**:
  - `UiDom`: Replaced destructive re-renders with an in-place keyed DOM reconciler + zero-destroy SSR hydration walker (preserving DOM node identity & `<input>` focus/selection across typing), SVG `create_element_ns`, top-layer `<dialog popover="manual">` `showPopover()`/`hidePopover()` + document-level `Escape` routing, real `get_bounding_client_rect()` `html_measure`, and same-origin `<a href>` click interception for `BrowserRouter`.
  - `Ui`: Ordered `HostEffect` `router_push`/`router_replace` before `notify_url`, and flushed DOM commits before running post-commit `html_focus`/`html_blur`/`html_measure` host effects.

## 0.1.0 — 2026-11-30

- **Added**:
  - Pure-MoonBit `opraying/ui` (`0.1.0`) 5-package SDK aligned 1:1 with `opraying/effect-ui`:
    - `Ui` (`native+js`, zero FFI): push-pull `Signal`/`Graph`, zero-FFI `SlotKey`/`Dyn`, phantom `NoEnv`/`Provided[S]`/`Layer`, `Codec::json()`, `AsyncResult`, `PubSub`, fluent `ViewBuilder`/`ViewNode`/`ViewCtx`/`ElemRef`, `CmdDef`/`CmdService` (`Concurrent|Switch|Queue`), `QueryKey`/`BoundQuery`/`QuerySlot`, `SubItem`, `UiComp`/`UiEmitComp`/`MountedTree`, `TypedRoutes`, `FormValidator`/`FormState`/`FieldView`, `Head`.
    - `UiHtml` (`native+js`, zero FFI): `html_component`, `html_emit_component`, HTML5 builders, `html_focus`/`blur`/`measure`, and streaming SSR `render_to_html` + safe JSON/`"~query"` dehydration.
    - `UiKit` (`native+js`, zero FFI): `kit_button`, `kit_input`, 13 headless ARIA parts widgets, `TypeaheadState`, `virtual_list_window`.
    - `UiTesting` (`native+js`, zero FFI): synchronous `StoryCursor` and in-memory `TestRoot` + semantic `Locator`s.
    - `UiDom` (`js`, over `opraying/js@0.2.0`): `mount_in_element`, `mount_by_id`, `hydrate_by_id`, `hydrate_or_mount_by_id` (zero-refetch SSR hydration), DOM events, `ElemRef` focus/blur, and History `popstate` router.
  - Ported flagship `examples/tasks` reference app (`native+js`, SSR + hydration + full `TestHost` flow).
  - Unified `scripts/ui-build.sh`, `scripts/ci.sh`, `scripts/pack-sdk.sh`, `scripts/test-sdk-consumer.sh`, `scripts/check-tree.sh`, `scripts/check-fmt.sh`, `scripts/new-app.sh`, and `scripts/api-snapshot.sh`.


