#!/usr/bin/env bash
# End-to-end Headless Chromium Playwright test for pure-MoonBit opraying/ui:
# - Native-compiled SSR binary (--target native --release)
# - Zero-bundler MoonBit JS client (--target js --release, no npm/rolldown)
# - True in-place SSR DOM node identity preservation across hydration & updates
# - Zero client query refetches after SSR hydration
# - Controlled <input> focus & activeElement preservation across character-by-character typing
# - ElemRef focus + measure non-zero DOMRect in Chromium
# - UiKit Checkbox + Top-Layer <dialog popover="manual"> (:popover-open) + Escape close
# - SharedSlot ancestor-to-descendant reactive propagation
# - Full examples/tasks user journey
# - BrowserRouter same-origin <a href> interception, router_push, and popstate go_back()
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/test-browser-e2e.sh

Packs the current opraying/ui SDK tarball, builds native SSR + zero-bundler JS
browser clients, and drives Real Headless Chromium via opraying/playwright.

Options:
  -h, --help    Show this help message and exit.

Environment:
  PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH  Override Chromium/Chrome binary path.
  UI_SDK_REUSE=1                       Reuse _release/ui-<version>.tar.gz if present.
  UI_REQUIRE_BROWSER=1                 Fail instead of skipping if playwright-core or Chromium is missing.
EOF
}

case "${1:-}" in
  -h|--help)
    usage
    exit 0
    ;;
esac

cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$(pwd)"
export PATH="${HOME}/.moon/bin:${PATH}"

if [[ -z "${MOON_HOME:-}" && -d "${ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_WORK MOON_REGISTRY_API MOONCAKES_REGISTRY

PW_CORE_DIR=""
if [[ -d "${ROOT}/../mbt-playwright/node_modules/playwright-core" ]]; then
  PW_CORE_DIR="$(cd "${ROOT}/../mbt-playwright/node_modules/playwright-core" && pwd)"
elif [[ -d "${ROOT}/../mbt-effect-ui/node_modules/playwright-core" ]]; then
  PW_CORE_DIR="$(cd "${ROOT}/../mbt-effect-ui/node_modules/playwright-core" && pwd)"
fi

if [[ -z "${PW_CORE_DIR}" ]]; then
  if [[ "${UI_REQUIRE_BROWSER:-0}" == "1" ]]; then
    echo "error: playwright-core not found" >&2
    exit 1
  fi
  echo "browser e2e: SKIPPED (playwright-core not found)"
  exit 0
fi

find_chromium() {
  if [[ -n "${PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH:-}" && -x "${PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH}" ]]; then
    printf '%s\n' "${PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH}"
    return 0
  fi
  local p
  for p in \
    "${HOME}/Library/Caches/ms-playwright"/chromium*/chrome-mac*/Google\ Chrome\ for\ Testing.app/Contents/MacOS/Google\ Chrome\ for\ Testing \
    "${HOME}/Library/Caches/ms-playwright"/chromium*/chrome-mac*/Chromium.app/Contents/MacOS/Chromium \
    "${HOME}/.cache/ms-playwright"/chromium*/chrome-linux/chrome \
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
    "/Applications/Chromium.app/Contents/MacOS/Chromium"; do
    [[ -x "${p}" ]] || continue
    case "${p}" in
      *".app/Contents/MacOS/"*)
        local fw_dir
        fw_dir="$(dirname "${p}")/../Frameworks"
        [[ -d "${fw_dir}" ]] || continue
        ;;
    esac
    printf '%s\n' "${p}"
    return 0
  done
  return 1
}

CHROME_BIN="$(find_chromium || true)"
if [[ -z "${CHROME_BIN}" ]]; then
  if [[ "${UI_REQUIRE_BROWSER:-0}" == "1" ]]; then
    echo "error: Chromium executable not found" >&2
    exit 1
  fi
  echo "browser e2e: SKIPPED (no Chromium/Chrome binary installed)"
  exit 0
fi

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not parse version from moon.mod" >&2
  exit 1
fi

JS_SPEC="opraying/js@0.2.3"
cand_js="$(sed -n 's/.*"\(opraying\/js@[^"]*\)".*/\1/p' moon.mod | head -1)"
[[ -n "${cand_js}" ]] && JS_SPEC="${cand_js}"

EFFECT_SPEC="opraying/effect@0.7.2"
PW_SPEC="opraying/playwright@0.4.1"
if [[ -f "${ROOT}/../mbt-playwright/moon.mod" ]]; then
  cand="$(sed -n 's/.*"\(opraying\/effect@[^"]*\)".*/\1/p' "${ROOT}/../mbt-playwright/moon.mod" | head -1)"
  [[ -n "${cand}" ]] && EFFECT_SPEC="${cand}"
  cand_pw="$(sed -n 's/^version *= *"\([^"]*\)".*/opraying\/playwright@\1/p' "${ROOT}/../mbt-playwright/moon.mod" | head -1)"
  [[ -n "${cand_pw}" ]] && PW_SPEC="${cand_pw}"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/mbt-ui-browser-e2e.XXXXXX")"
SRV_PID=""
cleanup() {
  if [[ -n "${SRV_PID}" ]]; then
    kill "${SRV_PID}" 2>/dev/null || true
  fi
  rm -rf "${WORK}"
}
trap cleanup EXIT

mkdir -p _release
TARBALL="${ROOT}/_release/ui-${VERSION}.tar.gz"
if [[ "${UI_SDK_REUSE:-0}" != 1 || ! -f "${TARBALL}" ]]; then
  echo "==> packing SDK (${VERSION})"
  ./scripts/pack-sdk.sh >/dev/null
fi

SDK="ui-${VERSION}"
tar -xzf "${TARBALL}" -C "${WORK}"

APP_WS="${WORK}/app-ws"
mkdir -p "${APP_WS}/e2e-app/shared" "${APP_WS}/e2e-app/ssr" "${APP_WS}/e2e-app/client" "${APP_WS}/e2e-app/router_client" "${APP_WS}/e2e-app/wave1_shared" "${APP_WS}/e2e-app/wave1_ssr" "${APP_WS}/e2e-app/wave1_client" "${WORK}/www"

cat > "${APP_WS}/moon.work" <<EOF
members = [
  "../${SDK}",
  "e2e-app",
]
EOF

cat > "${APP_WS}/e2e-app/moon.mod" <<EOF
name = "demo/e2e_app"
version = "0.1.0"
import {
  "opraying/ui@${VERSION}",
  "${JS_SPEC}",
}
preferred_target = "js"
supported_targets = "native+js"
EOF

cat > "${APP_WS}/e2e-app/shared/moon.pkg" <<'EOF'
import {
  "moonbitlang/core/json",
  "opraying/ui/Ui",
  "opraying/ui/UiHtml",
  "opraying/ui/UiKit",
}

supported_targets = "native+js"
EOF

cat > "${APP_WS}/e2e-app/shared/app.mbt" <<'EOF'
///|
#derive(Eq, Debug, ToJson, @json.FromJson)
pub struct E2EModel {
  checked : Bool
  typed : String
  unit_clicks : Int32
  focused : Bool
  measured : String
  dialog_open : Bool
  shared_count : Int32
}

///|
pub(all) enum E2EMsg {
  ToggleCb(Bool)
  Typed(String)
  BumpUnit
  FocusInput
  FocusDone(Bool)
  MeasureBox
  Measured(@UiHtml.Rect?)
  SetDialog(Bool)
  BumpShared
}

///|
pub(all) suberror E2EErr {
  Failed(String)
}

///|
pub struct E2EBundle {
  fetches : Ref[Int32]
  comp : @Ui.UiComp[Unit, E2EModel, E2EMsg, @Ui.NoEnv]
}

///|
pub fn make_e2e_app() -> E2EBundle {
  let fetches = Ref(0)
  let shared_counter : @Ui.SharedSlot[Int32, Unit] = @Ui.SharedSlot::make(
    "e2e/sharedCounter",
    default=0,
  )
  let banner_q : @Ui.BoundQuery[String, String, E2EErr] = @Ui.BoundQuery::make_sync(
    "e2e/bannerQuery",
    fn(key : String) raise E2EErr {
      if key == "" {
        raise Failed("empty")
      }
      fetches.val += 1
      "Banner:" + key
    },
    value_codec=@Ui.Codec::json(),
  )
  let banner_slot = banner_q.slot("banner", fn(_p : Unit, _m : E2EModel) {
    Some("Ready")
  })
  let unit_child : @Ui.UiEmitComp[Unit, Int32, Unit, Unit, @Ui.NoEnv] = @UiHtml.emit_component(
    "E2EUnitChild",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _msg : Unit) { ctx.set(ctx.model() + 1).emit(()) },
    view=fn(h, c) {
      @UiHtml.button(h)
      .id("unit-btn")
      .on_click(())
      .text_child("UnitBtn:" + c.to_string())
    },
  )
  let shared_reader : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "SharedReader",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()).run_one(@Ui.send_shared(shared_counter, ())) },
    view=fn(h, _) {
      let cur = h.read_shared(shared_counter)
      @UiHtml.div(h).children([
        @UiHtml.span(h).id("shared-readout").text_child("Shared:" + cur.to_string()),
        @UiHtml.button(h).id("bump-shared").on_click(()).text_child("BumpShared"),
      ])
    },
  )
  let input_ref : @Ui.ElemRef[String] = @Ui.elem_ref("target-input")
  let box_ref : @Ui.ElemRef[String] = @Ui.elem_ref("measure-box")
  let base : @Ui.UiComp[Unit, E2EModel, E2EMsg, @Ui.NoEnv] = @UiHtml.component(
    "BrowserE2EApp",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) {
      ctx.set({
        checked: false,
        typed: "",
        unit_clicks: 0,
        focused: false,
        measured: "none",
        dialog_open: false,
        shared_count: 1,
      })
    },
    update=fn(ctx, msg) {
      let st = ctx.model()
      match msg {
        ToggleCb(c) => ctx.set({ ..st, checked: c, })
        Typed(s) => ctx.set({ ..st, typed: s, })
        BumpUnit => ctx.set({ ..st, unit_clicks: st.unit_clicks + 1, })
        FocusInput =>
          ctx
          .set(st)
          .run_one(@UiHtml.focus(input_ref, fn(ok) { FocusDone(ok) }))
        FocusDone(ok) => ctx.set({ ..st, focused: ok, })
        MeasureBox =>
          ctx
          .set(st)
          .run_one(@UiHtml.measure(box_ref, fn(r) { Measured(r) }))
        Measured(Some(r)) =>
          ctx.set({ ..st, measured: "\{r.width.to_int()}x\{r.height.to_int()}", })
        Measured(None) => ctx.set({ ..st, measured: "none", })
        SetDialog(o) => ctx.set({ ..st, dialog_open: o, })
        BumpShared => ctx.set({ ..st, shared_count: st.shared_count + 1, })
      }
    },
    queries=[banner_slot.decl()],
    shares=[
      shared_counter.bind(project=fn(m) { m.shared_count }, on_message=fn(_) {
        Some(BumpShared)
      }),
    ],
    view=fn(h, st) {
      let banner_txt = match banner_slot.read(h).view() {
        @Ui.Success(v) => v
        @Ui.Failure(_, ..) => "Err"
        _ => "Loading"
      }
      @UiHtml.div(h)
      .id("e2e-root")
      .children([
        @UiHtml.p(h).id("banner-text").text_child(banner_txt),
        @UiKit.checkbox(
          h,
          checked=st.checked,
          on_toggle=fn(c) { ToggleCb(c) },
          view=fn(parts) {
            parts
            .root(@UiHtml.button(h).id("cb-btn"))
            .children([
              parts.indicator(@UiHtml.span(h)).text_child("*"),
              h.text("ToggleCB"),
            ])
          },
        ),
        @UiHtml.span(h)
        .id("unit-count")
        .text_child(st.unit_clicks.to_string()),
        h.child_on(unit_child, (), on_emit=fn(_u : Unit) { Some(BumpUnit) }),
        @UiHtml.input(h)
        .id("target-input")
        .ref_(input_ref)
        .prop_str("value", st.typed)
        .on_input(fn(v) { Typed(v) })
        .to_node(),
        @UiHtml.span(h).id("typed-echo").text_child(st.typed),
        @UiHtml.button(h)
        .id("focus-btn")
        .on_click(FocusInput)
        .text_child("FocusInput"),
        @UiHtml.span(h)
        .id("focus-ok")
        .text_child(if st.focused { "true" } else { "false" }),
        @UiHtml.div(h)
        .id("measure-box")
        .ref_(box_ref)
        .attr("style", "width:160px;height:44px;background:#eee;")
        .text_child("MeasureMe"),
        @UiHtml.button(h)
        .id("measure-btn")
        .on_click(MeasureBox)
        .text_child("MeasureBtn"),
        @UiHtml.span(h).id("measured-out").text_child(st.measured),
        h.child(shared_reader, (), key="sr"),
        @UiKit.dialog(
          h,
          open=st.dialog_open,
          modal=true,
          top_layer=true,
          on_open_change=fn(o) { SetDialog(o) },
          view=fn(parts) {
            let portal = match parts.portal(@UiHtml.div(h)) {
              Some(p) =>
                p
                .attr("data-testid", "demo-dialog")
                .children([
                  parts
                  .popup(
                    @UiHtml.div(h).attr(
                      "style",
                      "position: fixed; inset: 24px; background: white; padding: 16px;",
                    ),
                  )
                  .attr("data-testid", "demo-popup")
                  .children([
                    parts.title(@UiHtml.h2(h)).text_child("DialogReady"),
                    parts
                    .close(@UiHtml.button(h).id("close-dialog"))
                    .text_child("CloseDlg"),
                  ]),
                ])
              None => @Ui.ViewNode::empty()
            }
            @UiHtml.div(h).children([
              parts
              .trigger(@UiHtml.button(h).id("open-dialog"))
              .text_child("OpenDlg"),
              portal,
            ])
          },
        ),
      ])
    },
  )
  { fetches, comp: base.provide_query(banner_q), }
}
EOF

cat > "${APP_WS}/e2e-app/ssr/moon.pkg" <<'EOF'
import {
  "demo/e2e_app/shared",
  "opraying/ui/Ui",
  "opraying/ui/UiHtml",
}

pkgtype(kind: "executable")

supported_targets = "native+js"
EOF

cat > "${APP_WS}/e2e-app/ssr/main.mbt" <<'EOF'
///|
fn main {
  let bundle = @shared.make_e2e_app()
  let ssr = @UiHtml.render_to_html_sync(bundle.comp, (), head=[
    @Ui.head_title("E2E Native SSR"),
  ])
  let doc = "<!doctype html><html><head><meta charset=\"utf-8\">" +
    ssr.head_html() +
    "</head><body><div id=\"app\">" +
    ssr.html() +
    "</div>" +
    ssr.hydration_script_tag() +
    "<script>window.__preHydrateRoot=document.getElementById('e2e-root');</script>" +
    "<script type=\"module\" src=\"/e2e-client.js\"></script></body></html>"
  println(doc)
}
EOF

cat > "${APP_WS}/e2e-app/client/moon.pkg" <<'EOF'
import {
  "demo/e2e_app/shared",
  "opraying/js/Window",
  "opraying/ui/UiDom",
}

pkgtype(kind: "executable")

supported_targets = "js"
EOF

cat > "${APP_WS}/e2e-app/client/main.mbt" <<'EOF'
///|
extern "js" fn mark_e2e_booted(get_fetches : () -> Int32) -> Unit =
  #| (getFetches) => { globalThis.__mbtQueryFetches = getFetches; globalThis.__mbtClientBooted = true; }

///|
fn main {
  let bundle = @shared.make_e2e_app()
  let doc = @Window.document() catch { _ => abort("no document") }
  ignore(@UiDom.hydrate_by_id(doc, "app", bundle.comp, ()) catch {
    err => abort("hydrate failed: \{err}")
  })
  mark_e2e_booted(() => bundle.fetches.val)
}
EOF

cat > "${APP_WS}/e2e-app/router_client/moon.pkg" <<'EOF'
import {
  "opraying/js/Window",
  "opraying/ui/Ui",
  "opraying/ui/UiDom",
  "opraying/ui/UiHtml",
}

pkgtype(kind: "executable")

supported_targets = "js"
EOF

cat > "${APP_WS}/e2e-app/router_client/main.mbt" <<'EOF'
///|
extern "js" fn mark_router_booted() -> Unit =
  #| () => { globalThis.__mbtRouterBootCount = (globalThis.__mbtRouterBootCount || 0) + 1; globalThis.__mbtRouterBooted = true; }

///|
enum DemoRoute {
  Home(String, String)
  Item(String, String, String)
}

///|
enum RouterMsg {
  RouteChanged(DemoRoute)
  GoTo99
  PatchSearch
  PatchDone
}

///|
fn main {
  let routes = @Ui.TypedRoutes::make(
    [
      ("home", @Ui.UiRoute::make("/router")),
      ("item", @Ui.UiRoute::make("/items/:id")),
    ],
    decode=fn(m) {
      let q = m.search_param("q").unwrap_or("")
      let tags = m.search_params_all("tag").join(",")
      match m.tag() {
        "home" => Some(Home(q, tags))
        "item" =>
          match m.param("id") {
            Some(id) => Some(Item(id, q, tags))
            None => None
          }
        _ => None
      }
    },
    encode=fn(r) {
      match r {
        Home(_, _) => @Ui.MatchedRoute::make("home")
        Item(id, _, _) => @Ui.MatchedRoute::make("item", params=[("id", id)])
      }
    },
  )
  let comp : @Ui.UiComp[DemoRoute, DemoRoute, RouterMsg, @Ui.NoEnv] = @UiHtml.component(
    "RouterDemo",
    init=fn(ctx) { ctx.set(ctx.props()) },
    update=fn(ctx, msg) {
      match msg {
        RouteChanged(r) => ctx.set(r)
        GoTo99 =>
          ctx
          .set(ctx.model())
          .run_one(@Ui.router_push_cmd(routes.print(Item("99", "", ""))))
        PatchSearch =>
          ctx
          .set(ctx.model())
          .run_one(
            routes
            .patch_search([("q", Some("wave1")), ("tag", None)])
            .map(fn(_) { PatchDone }),
          )
        PatchDone => ctx.set(ctx.model())
      }
    },
    subscriptions=fn(_, _) {
      [routes.subscription(fn(r) { RouteChanged(r) }, key="demo/router")]
    },
    view=fn(h, r) {
      let (label, q, tags) = match r {
        Home(q, tags) => ("Home", q, tags)
        Item(id, q, tags) => ("Item:" + id, q, tags)
      }
      @UiHtml.div(h).children([
        @UiHtml.p(h).id("route-label").text_child(label),
        @UiHtml.span(h).id("search-readout").text_child("q=" + q + ";tags=" + tags),
        @UiHtml.button(h)
        .id("patch-search-btn")
        .on_click(PatchSearch)
        .text_child("PatchSearch"),
        @UiHtml.a(h)
        .id("link-item-7")
        .attr("href", routes.print(Item("7", "", "")))
        .text_child("Item 7"),
        @UiHtml.button(h)
        .id("push-item-99")
        .on_click(GoTo99)
        .text_child("Push 99"),
      ])
    },
  )
  let doc = @Window.document() catch { _ => abort("no document") }
  let init_route = routes.parse(@UiDom.current_browser_url()).unwrap_or(Home("", ""))
  ignore(@UiDom.mount_by_id(doc, "app", comp, init_route) catch {
    err => abort("router mount failed: \{err}")
  })
  mark_router_booted()
}
EOF

cat > "${APP_WS}/e2e-app/wave1_shared/moon.pkg" <<'EOF'
import {
  "moonbitlang/core/json",
  "opraying/ui/Ui",
  "opraying/ui/UiHtml",
}

supported_targets = "native+js"
EOF

cat > "${APP_WS}/e2e-app/wave1_shared/app.mbt" <<'EOF'
///|
#derive(Eq, Debug, ToJson, @json.FromJson)
pub struct Wave1E2EModel {
  title_ver : Int32
  pre_val : String
  ime_val : String
}

///|
pub(all) enum Wave1E2EMsg {
  BumpTitle
  SetPre(String)
  SetIme(String)
}

///|
pub(all) suberror Wave1E2EErr {
  Failed(String)
}

///|
pub struct Wave1E2EBundle {
  fetches : Ref[Int32]
  comp : @Ui.UiComp[Unit, Wave1E2EModel, Wave1E2EMsg, @Ui.NoEnv]
}

///|
pub fn make_wave1_app() -> Wave1E2EBundle {
  let fetches = Ref(0)
  let client_only_q : @Ui.BoundQuery[Unit, String, Wave1E2EErr] = @Ui.BoundQuery::make_sync(
    "w1/client-data",
    server=false,
    _ => {
      if false {
        raise Failed("never")
      }
      fetches.val += 1
      "ClientQuery:" + fetches.val.to_string()
    },
    value_codec=@Ui.Codec::json(),
  )
  let co_slot = client_only_q.slot("co", fn(_, _) { Some(()) })
  let head_child : @Ui.UiComp[Int32, Unit, Unit, @Ui.NoEnv] = @UiHtml.component(
    "Wave1HeadChild",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    head=fn(_, ver : Int32) {
      let s = ver.to_string()
      [
        @Ui.head_title("PageV" + s),
        @Ui.head_meta_property(property="og:title", content="Wave1OG:" + s),
        @Ui.head_json_ld(
          Json::object({
            "wave": Json::number(1.0),
            "ver": Json::number(ver.to_double()),
          }),
          key="w1-ld",
        ),
      ]
    },
    view=fn(h, _) { @UiHtml.span(h).id("w1-child-ok").text_child("ok") },
  )
  let comp : @Ui.UiComp[Unit, Wave1E2EModel, Wave1E2EMsg, @Ui.NoEnv] = @UiHtml.component(
    "Wave1BrowserE2E",
    model_codec=@Ui.Codec::json(),
    queries=[co_slot.decl()],
    init=fn(ctx) { ctx.set({ title_ver: 1, pre_val: "ssr-init", ime_val: "" }) },
    update=fn(ctx, msg) {
      let st = ctx.model()
      match msg {
        BumpTitle => ctx.set({ ..st, title_ver: st.title_ver + 1 })
        SetPre(v) => ctx.set({ ..st, pre_val: v })
        SetIme(v) => ctx.set({ ..st, ime_val: v.to_upper() })
      }
    },
    head=fn(_, _) {
      [
        @Ui.head_title("RootFallback"),
        @Ui.head_title_template(fn(t) { t + " | Wave1" }),
      ]
    },
    view=fn(h, st) {
      let co_txt = match co_slot.read(h).view() {
        @Ui.Success(v) => v
        _ => "Unfetched"
      }
      @UiHtml.div(h)
      .id("w1-root")
      .children([
        h.child(head_child, st.title_ver),
        @UiHtml.input(h)
        .id("pre-input")
        .prop_str("value", st.pre_val)
        .on_input(fn(v) { SetPre(v) })
        .to_node(),
        @UiHtml.span(h).id("pre-echo").text_child(st.pre_val),
        @UiHtml.input(h)
        .id("ime-input")
        .prop_str("value", st.ime_val)
        .on_input(fn(v) { SetIme(v) })
        .to_node(),
        @UiHtml.span(h).id("ime-echo").text_child(st.ime_val),
        @UiHtml.button(h)
        .id("bump-title")
        .on_click(BumpTitle)
        .text_child("BumpTitle"),
        h.client_only(
          fallback=@UiHtml.span(h).id("co-box").text_child("FallbackSSR"),
          @UiHtml.div(h).id("co-box").text_child("HydratedClient:" + co_txt),
        ),
      ])
    },
  ).provide_query(client_only_q)
  { fetches, comp }
}
EOF

cat > "${APP_WS}/e2e-app/wave1_ssr/moon.pkg" <<'EOF'
import {
  "demo/e2e_app/wave1_shared",
  "opraying/ui/UiHtml",
}

pkgtype(kind: "executable")

supported_targets = "native+js"
EOF

cat > "${APP_WS}/e2e-app/wave1_ssr/main.mbt" <<'EOF'
///|
fn main {
  let bundle = @wave1_shared.make_wave1_app()
  let ssr = @UiHtml.render_to_html_sync(bundle.comp, ())
  let doc = "<!doctype html><html><head><meta charset=\"utf-8\">" +
    ssr.head_html() +
    "</head><body><div id=\"w1-app\">" +
    ssr.html() +
    "</div>" +
    ssr.hydration_script_tag() +
    "<script>" +
    "window.__w1Root=document.getElementById('w1-root');" +
    "window.__w1SsrTitle=document.title;" +
    "window.__w1SsrOg=document.querySelector('meta[property=\"og:title\"]')?.getAttribute('content')||'';" +
    "window.__w1SsrJsonLd=document.querySelector('script[type=\"application/ld+json\"]')?.textContent||'';" +
    "window.__w1SsrHtml=document.getElementById('w1-app').innerHTML;" +
    "window.__w1SsrFetches=" + bundle.fetches.val.to_string() + ";" +
    "window.__w1Errors=[];" +
    "window.addEventListener('error',e=>window.__w1Errors.push(String(e.message||e)));" +
    "document.getElementById('pre-input').value='typed-before-boot';" +
    "</script>" +
    "<script type=\"module\" src=\"/wave1-client.js\"></script></body></html>"
  println(doc)
}
EOF

cat > "${APP_WS}/e2e-app/wave1_client/moon.pkg" <<'EOF'
import {
  "demo/e2e_app/wave1_shared",
  "opraying/js/Window",
  "opraying/ui/UiDom",
}

pkgtype(kind: "executable")

supported_targets = "js"
EOF

cat > "${APP_WS}/e2e-app/wave1_client/main.mbt" <<'EOF'
///|
extern "js" fn mark_wave1_booted(get_fetches : () -> Int32) -> Unit =
  #| (getFetches) => { globalThis.__w1ClientFetches = getFetches; globalThis.__w1Booted = true; }

///|
fn main {
  let bundle = @wave1_shared.make_wave1_app()
  let doc = @Window.document() catch { _ => abort("no document") }
  ignore(@UiDom.hydrate_by_id(doc, "w1-app", bundle.comp, ()) catch {
    err => abort("wave1 hydrate failed: \{err}")
  })
  mark_wave1_booted(() => bundle.fetches.val)
}
EOF

echo "==> building native SSR + zero-bundler JS clients (e2e-app)"
(
  cd "${APP_WS}/e2e-app"
  moon build ssr wave1_ssr --target native --release
  moon build client router_client wave1_client --target js --release
)
"${APP_WS}/_build/native/release/build/demo/e2e_app/ssr/ssr.exe" > "${WORK}/www/index.html"
"${APP_WS}/_build/native/release/build/demo/e2e_app/wave1_ssr/wave1_ssr.exe" > "${WORK}/www/wave1.html"
cp "${APP_WS}/_build/js/release/build/demo/e2e_app/client/client.js" "${WORK}/www/e2e-client.js"
cp "${APP_WS}/_build/js/release/build/demo/e2e_app/router_client/router_client.js" "${WORK}/www/router-client.js"
cp "${APP_WS}/_build/js/release/build/demo/e2e_app/wave1_client/wave1_client.js" "${WORK}/www/wave1-client.js"

cat > "${WORK}/www/router.html" <<'EOF'
<!doctype html><html><head><meta charset="utf-8"><title>Router E2E</title></head>
<body><div id="app"></div>
<script>window.__mbtRouterErrors=[];window.addEventListener('error',e=>window.__mbtRouterErrors.push(String(e.message||e)));</script>
<script type="module" src="/router-client.js"></script></body></html>
EOF

echo "==> building examples/tasks native SSR + zero-bundler JS client"
(
  cd "${ROOT}"
  moon build examples/tasks/ssr --target native --release
  moon build examples/tasks/client --target js --release
)
"${ROOT}/_build/native/release/build/examples/tasks/ssr/ssr.exe" > "${WORK}/www/tasks.html"
cp "${ROOT}/_build/js/release/build/examples/tasks/client/client.js" "${WORK}/www/tasks-client.js"

# Serve all pages + ES module JS files from one localhost HTTP server.
node -e '
const http = require("http");
const fs = require("fs");
const path = require("path");
const www = process.argv[1];
const portFile = process.argv[2];
const srv = http.createServer((req, res) => {
  const urlPath = (req.url || "/").split("?")[0];
  if (urlPath.endsWith(".js")) {
    const fp = path.join(www, urlPath.slice(1));
    if (fs.existsSync(fp)) {
      res.writeHead(200, { "content-type": "application/javascript; charset=utf-8" });
      fs.createReadStream(fp).pipe(res);
      return;
    }
  }
  if (urlPath === "/tasks" || urlPath === "/tasks.html") {
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    fs.createReadStream(path.join(www, "tasks.html")).pipe(res);
    return;
  }
  if (urlPath === "/router" || urlPath.startsWith("/items/")) {
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    fs.createReadStream(path.join(www, "router.html")).pipe(res);
    return;
  }
  if (urlPath === "/wave1") {
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    fs.createReadStream(path.join(www, "wave1.html")).pipe(res);
    return;
  }
  res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
  fs.createReadStream(path.join(www, "index.html")).pipe(res);
});
srv.listen(0, "127.0.0.1", () => {
  fs.writeFileSync(portFile, String(srv.address().port));
});
setInterval(() => {}, 60000);
' "${WORK}/www" "${WORK}/port.txt" &
SRV_PID=$!
for _ in $(seq 1 50); do
  [[ -s "${WORK}/port.txt" ]] && break
  sleep 0.1
done
PORT="$(cat "${WORK}/port.txt")"
if [[ -z "${PORT}" ]]; then
  echo "error: local HTTP server failed to start" >&2
  exit 1
fi

PW_WS="${WORK}/pw-runner"
mkdir -p "${PW_WS}/node_modules"
PW_NM_PARENT="$(dirname "${PW_CORE_DIR}")"
for entry in "${PW_NM_PARENT}"/*; do
  [[ -e "${entry}" ]] || continue
  ln -sf "${entry}" "${PW_WS}/node_modules/$(basename "${entry}")"
done
if [[ ! -e "${PW_WS}/node_modules/effect" && -d "${ROOT}/../mbt-effect-ui/node_modules/effect" ]]; then
  ln -sf "$(cd "${ROOT}/../mbt-effect-ui/node_modules/effect" && pwd)" "${PW_WS}/node_modules/effect"
fi
printf '%s\n' '{ "type": "module" }' > "${PW_WS}/package.json"

cat > "${PW_WS}/moon.mod" <<EOF
name = "demo/pw_runner"
version = "0.1.0"
import {
  "${PW_SPEC}",
  "${EFFECT_SPEC}",
}
preferred_target = "js"
supported_targets = "js"
EOF

cat > "${PW_WS}/moon.pkg" <<'EOF'
import {
  "opraying/effect/Async",
  "opraying/effect/Effect",
  "opraying/playwright/Errors",
  "opraying/playwright/Model",
  "opraying/playwright/Playwright",
}

pkgtype(kind: "executable")

supported_targets = "js"
EOF

cat > "${PW_WS}/target.mbt" <<EOF
///|
let index_url : String = "http://127.0.0.1:${PORT}/"

///|
let tasks_url : String = "http://127.0.0.1:${PORT}/tasks"

///|
let router_url : String = "http://127.0.0.1:${PORT}/router"

///|
let wave1_url : String = "http://127.0.0.1:${PORT}/wave1"

///|
let chrome_path : String = "${CHROME_BIN}"
EOF

cat > "${PW_WS}/main.mbt" <<'EOF'
///|
fn assert_str_eq(label : String, actual : String, expected : String) -> Unit {
  if actual != expected {
    abort("browser e2e failed [\{label}]: expected=\{expected}, actual=\{actual}")
  }
}

///|
fn assert_bool_eq(label : String, actual : Bool, expected : Bool) -> Unit {
  if actual != expected {
    abort("browser e2e failed [\{label}]: expected=\{expected}, actual=\{actual}")
  }
}

///|
fn has_text(text : String) -> String {
  "document.body.innerText.includes(" + ToJson::to_json(text).stringify() + ")"
}

///|
async fn main {
  let launch = @Model.LaunchOptions::make(
    headless=true,
    executable_path=chrome_path,
    timeout=20000,
  )
  let layer = @Playwright.Browser::layer(
    @Playwright.chromium(),
    options=launch,
  )
  let wait_opts = @Model.WaitForFunctionOptions::make(timeout=5000)
  let prog : @Effect.Effect[
    Unit,
    @Errors.PlaywrightError,
    @Effect.Provided[@Playwright.Browser],
  ] = @Effect.gen(g => {
    let browser = @Playwright.browser().bind(g)
    let page = browser.new_page().bind(g)
    ignore(page.goto(index_url).bind(g))
    page.wait_for_load_state().bind(g)
    page
    .wait_for_function("Boolean(globalThis.__mbtClientBooted)", options=wait_opts)
    .bind(g)

    // 1. True in-place SSR DOM node preservation + zero client query refetch
    let preserved_root = page
      .evaluate_json("window.__preHydrateRoot === document.getElementById('e2e-root')")
      .bind(g)
    assert_str_eq("SSR DOM node identity preserved", preserved_root, "true")
    page.locator("#banner-text").expect_text("Banner:Ready").bind(g)
    let client_fetches = page
      .evaluate_json("Number(globalThis.__mbtQueryFetches ? globalThis.__mbtQueryFetches() : -1)")
      .bind(g)
    assert_str_eq("client query fetches", client_fetches, "0")

    // 2. UiKit Checkbox ARIA toggle in real DOM
    let cb = page.locator("#cb-btn")
    cb.expect_attribute("aria-checked", Some("false")).bind(g)
    cb.click().bind(g)
    cb.expect_attribute("aria-checked", Some("true")).bind(g)

    // 3. Unit child_on roundtrip
    page.locator("#unit-count").expect_text("0").bind(g)
    page.locator("#unit-btn").click().bind(g)
    page.locator("#unit-count").expect_text("1").bind(g)

    // 4. ElemRef focus + controlled <input> focus preserved across typing
    page.locator("#focus-btn").click().bind(g)
    page.locator("#focus-ok").expect_text("true").bind(g)
    let active_id = page
      .evaluate_json("document.activeElement ? document.activeElement.id : ''")
      .bind(g)
    assert_str_eq("document.activeElement.id after focus", active_id, "\"target-input\"")
    page.keyboard().type_text("hello").bind(g)
    page.locator("#typed-echo").expect_text("hello").bind(g)
    let active_after_type = page
      .evaluate_json("document.activeElement ? document.activeElement.id : ''")
      .bind(g)
    assert_str_eq("activeElement preserved across typing", active_after_type, "\"target-input\"")

    // 5. ElemRef measure real DOMRect (>0 width & height)
    page.locator("#measure-btn").click().bind(g)
    page.locator("#measured-out").expect_text("160x44").bind(g)

    // 6. SharedSlot reactive propagation down & send_shared up
    page.locator("#shared-readout").expect_text("Shared:1").bind(g)
    page.locator("#bump-shared").click().bind(g)
    page.locator("#shared-readout").expect_text("Shared:2").bind(g)

    // 7. Real Chromium Top-Layer <dialog popover="manual"> (:popover-open) + Escape close
    let dlg_popup = page.get_by_test_id("demo-popup")
    assert_bool_eq("dialog hidden initially", dlg_popup.is_visible().bind(g), false)
    page.locator("#open-dialog").click().bind(g)
    dlg_popup.expect_visible().bind(g)
    let in_top_layer = page
      .evaluate_json("Boolean(document.querySelector('[data-testid=\"demo-dialog\"]')?.matches(':popover-open'))")
      .bind(g)
    assert_str_eq("dialog :popover-open in top layer", in_top_layer, "true")
    page.keyboard().press("Escape").bind(g)
    dlg_popup.expect_hidden().bind(g)
    // Verify root DOM node is STILL the original SSR node after all updates!
    let still_preserved = page
      .evaluate_json("window.__preHydrateRoot === document.getElementById('e2e-root')")
      .bind(g)
    assert_str_eq("SSR DOM node preserved after updates", still_preserved, "true")
    page.close().bind(g)

    // 8. examples/tasks: native SSR + zero-bundler JS client full user journey
    let tasks = browser.new_page().bind(g)
    ignore(tasks.goto(tasks_url).bind(g))
    tasks.wait_for_load_state().bind(g)
    tasks.wait_for_function("globalThis.__tasksBooted === true", options=wait_opts).bind(g)
    assert_str_eq(
      "tasks: SSR main DOM identity preserved",
      tasks.evaluate_json("window.__preHydrateMain === document.querySelector('main.tasks-app')").bind(g),
      "true",
    )
    assert_str_eq(
      "tasks: no client refetch after hydration",
      tasks.evaluate_json("globalThis.__tasksFetches()").bind(g),
      "0",
    )
    let submit = tasks.locator("[data-testid=new-task] button[type=submit]")
    submit.click().bind(g)
    tasks.wait_for_function(has_text("Give the task a title"), options=wait_opts).bind(g)
    tasks.get_by_test_id("title").click().bind(g)
    tasks.keyboard().type_text("Write docs").bind(g)
    assert_str_eq(
      "tasks: input stayed focused during typing",
      tasks.evaluate_json("document.activeElement?.getAttribute('data-testid') || ''").bind(g),
      "\"title\"",
    )
    submit.click().bind(g)
    tasks
    .wait_for_function(
      has_text("Added \"Write docs\"") + " && " + has_text("4 left"),
      options=wait_opts,
    )
    .bind(g)
    tasks.get_by_label("Mark Buy milk done").click().bind(g)
    tasks.wait_for_function(has_text("3 left"), options=wait_opts).bind(g)
    tasks
    .get_by_label("Mark Buy milk done")
    .expect_attribute("aria-checked", Some("true"))
    .bind(g)
    tasks.locator("[role=tablist] > [role=tab]:nth-of-type(3)").click().bind(g)
    tasks
    .wait_for_function(
      has_text("Buy milk") + " && !" + has_text("Ship release"),
      options=wait_opts,
    )
    .bind(g)
    tasks.locator("[role=tablist] > [role=tab]:nth-of-type(1)").click().bind(g)
    tasks.wait_for_function(has_text("Ship release"), options=wait_opts).bind(g)
    tasks.get_by_test_id("delete-2").click().bind(g)
    let confirm = tasks.get_by_test_id("confirm")
    confirm.expect_visible().bind(g)
    assert_str_eq(
      "tasks: confirm dialog in top layer",
      tasks.evaluate_json("Boolean(document.querySelector('[popover]')?.matches(':popover-open'))").bind(g),
      "true",
    )
    tasks.get_by_test_id("confirm-delete").click().bind(g)
    tasks
    .wait_for_function(
      has_text("Deleted task #2") + " && !document.querySelector('[data-testid=task-2]')",
      options=wait_opts,
    )
    .bind(g)
    tasks.get_by_test_id("open-3").click().bind(g)
    tasks.wait_for_function(has_text("Status: to do"), options=wait_opts).bind(g)
    tasks.get_by_test_id("back").click().bind(g)
    tasks
    .wait_for_function(
      "Boolean(document.querySelector('[data-testid=task-3]'))",
      options=wait_opts,
    )
    .bind(g)
    assert_str_eq(
      "tasks: no runtime errors",
      tasks.evaluate_json("globalThis.__tasksErrors").bind(g),
      "[]",
    )
    tasks.close().bind(g)

    // 9. BrowserRouter: ?search parsing, patch_search, <a href> interception, router_push, and popstate go_back()
    let rpage = browser.new_page().bind(g)
    ignore(rpage.goto(router_url + "?q=moon&tag=a&tag=b").bind(g))
    rpage.wait_for_load_state().bind(g)
    rpage.wait_for_function("Boolean(globalThis.__mbtRouterBooted)", options=wait_opts).bind(g)
    rpage.locator("#route-label").expect_text("Home").bind(g)
    rpage.locator("#search-readout").expect_text("q=moon;tags=a,b").bind(g)
    rpage.locator("#patch-search-btn").click().bind(g)
    rpage.wait_for_function("window.location.search === '?q=wave1'", options=wait_opts).bind(g)
    rpage.locator("#search-readout").expect_text("q=wave1;tags=").bind(g)
    assert_str_eq(
      "router: no full page reload on patch_search",
      rpage.evaluate_json("globalThis.__mbtRouterBootCount").bind(g),
      "1",
    )
    rpage.locator("#link-item-7").click().bind(g)
    rpage.wait_for_url("**/items/7").bind(g)
    rpage.locator("#route-label").expect_text("Item:7").bind(g)
    assert_str_eq(
      "router: no full page reload on link click",
      rpage.evaluate_json("globalThis.__mbtRouterBootCount").bind(g),
      "1",
    )
    rpage.locator("#push-item-99").click().bind(g)
    rpage.wait_for_url("**/items/99").bind(g)
    rpage.locator("#route-label").expect_text("Item:99").bind(g)
    ignore(rpage.go_back().bind(g))
    rpage.wait_for_url("**/items/7").bind(g)
    rpage.locator("#route-label").expect_text("Item:7").bind(g)
    assert_str_eq(
      "router: no runtime errors",
      rpage.evaluate_json("globalThis.__mbtRouterErrors").bind(g),
      "[]",
    )
    rpage.close().bind(g)

    // 10. Wave 1 Browser E2E: Component Head SSR + Client Sync, client_only + server=false query, IME composition, Pre-hydration Edits (#11549)
    let wpage = browser.new_page().bind(g)
    ignore(wpage.goto(wave1_url).bind(g))
    wpage.wait_for_load_state().bind(g)
    wpage.wait_for_function("Boolean(globalThis.__w1Booted)", options=wait_opts).bind(g)

    // 10a. Head SSR metadata + dynamic client title & og:title sync
    assert_str_eq(
      "wave1: SSR title rendered",
      wpage.evaluate_json("window.__w1SsrTitle").bind(g),
      "\"PageV1 | Wave1\"",
    )
    assert_str_eq(
      "wave1: SSR og:title meta rendered",
      wpage.evaluate_json("window.__w1SsrOg").bind(g),
      "\"Wave1OG:1\"",
    )
    assert_str_eq(
      "wave1: SSR JSON-LD rendered",
      wpage.evaluate_json("JSON.parse(window.__w1SsrJsonLd).ver").bind(g),
      "1",
    )
    wpage.locator("#bump-title").click().bind(g)
    wpage.wait_for_function("document.title === 'PageV2 | Wave1'", options=wait_opts).bind(g)
    assert_str_eq(
      "wave1: dynamic client og:title updated",
      wpage.evaluate_json("document.querySelector('meta[property=\"og:title\"]')?.getAttribute('content') || ''").bind(g),
      "\"Wave1OG:2\"",
    )

    // 10b. client_only + server=false query: fallback in SSR HTML, replaced in-place by client query result
    assert_str_eq(
      "wave1: SSR server=false fetches == 0",
      wpage.evaluate_json("window.__w1SsrFetches").bind(g),
      "0",
    )
    assert_str_eq(
      "wave1: SSR rendered FallbackSSR inside deferred marker",
      wpage.evaluate_json("window.__w1SsrHtml.includes('FallbackSSR') && window.__w1SsrHtml.includes('<!--$d:') && !window.__w1SsrHtml.includes('ClientQuery:')").bind(g),
      "true",
    )
    assert_str_eq(
      "wave1: w1-root preserved in-place across client_only swap",
      wpage.evaluate_json("window.__w1Root === document.getElementById('w1-root')").bind(g),
      "true",
    )
    wpage.locator("#co-box").expect_text("HydratedClient:ClientQuery:1").bind(g)
    assert_str_eq(
      "wave1: client_only query ran once on client",
      wpage.evaluate_json("globalThis.__w1ClientFetches()").bind(g),
      "1",
    )

    // 10c. Pre-hydration user input preservation (#11549)
    assert_str_eq(
      "wave1: pre-hydration input value preserved in DOM",
      wpage.evaluate_json("document.getElementById('pre-input').value").bind(g),
      "\"typed-before-boot\"",
    )
    wpage.locator("#pre-echo").expect_text("typed-before-boot").bind(g)

    // 10d. Controlled <input> IME composition protection (non-clobbered composition + selectionStart preserved)
    let ime_during = wpage.evaluate_json(
      "(() => { const el = document.getElementById('ime-input'); el.focus(); el.dispatchEvent(new CompositionEvent('compositionstart', { bubbles: true })); el.value = 'ni'; el.dispatchEvent(new InputEvent('input', { bubbles: true, isComposing: true })); return el.value + '|' + document.getElementById('ime-echo').textContent; })()"
    ).bind(g)
    // Even though controlled transform converts to_upper(), DOM input value remains lowercase 'ni' while composing!
    assert_str_eq("wave1: IME composing value not clobbered by controlled transform", ime_during, "\"ni|NI\"")
    let ime_after = wpage.evaluate_json(
      "(() => { const el = document.getElementById('ime-input'); el.value = 'nihao'; el.setSelectionRange(2, 2); el.dispatchEvent(new CompositionEvent('compositionend', { bubbles: true, data: 'nihao' })); return el.value + '|' + el.selectionStart + '|' + document.getElementById('ime-echo').textContent + '|' + (document.activeElement === el); })()"
    ).bind(g)
    assert_str_eq("wave1: IME compositionend finalized controlled transform & cursor", ime_after, "\"NIHAO|2|NIHAO|true\"")
    assert_str_eq(
      "wave1: no runtime errors",
      wpage.evaluate_json("globalThis.__w1Errors").bind(g),
      "[]",
    )
    wpage.close().bind(g)
  })
  try prog.provide_layer(layer) |> @Async.wait catch {
    err => abort("playwright browser e2e error: \{err}")
  }
  println("browser e2e: ok")
}
EOF

echo "==> launching Headless Chromium via opraying/playwright"
(
  cd "${PW_WS}"
  moon check . --target js --deny-warn
  moon run . --target js
)
