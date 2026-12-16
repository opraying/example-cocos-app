///|
/// Single-source-of-truth Web CSS Reset (`@layer reset`), Web Platform Base
/// (`@layer base`), Semantic Theme Token Bridge (`@layer theme`), and
/// `@UiNative` Primitive Defaults (`@layer uin-base`) shared identically by
/// `HostDom` (client browser runtime) and `HostSsr` (native + js SSR/SSG).
///
/// Cascade layer order declared at top:
/// `@layer reset, theme, base, uin-base, components, utilities;`
/// This guarantees Tailwind utility classes (`@layer utilities` or unlayered)
/// and component recipes (`@layer components`) always override reset/base rules
/// without `!important`.

///|
/// Web viewport & interaction preset controlling how browser defaults behave:
/// - `Document`: natural webpage/documentation scrolling (`min-height: 100dvh`),
///   selectable text, smooth anchor scroll. Ideal for marketing sites & docs.
/// - `AppShell`: locked full-viewport native desktop/IDE frame (`height: 100dvh`,
///   `overflow: hidden`, `overscroll-behavior: none`), non-selectable UI chrome
///   (with automatic `user-select: text` allowlist for inputs, code blocks, and
///   `[data-selectable="true"]`), and subtle thin native-style scrollbars.
#derive(Eq, Debug)
pub(all) enum WebViewportMode {
  Document
  AppShell
}

///|
/// Configuration for `web_base_css_with_options`.
#derive(Eq, Debug)
pub(all) struct WebBaseCssOptions {
  include_reset : Bool
  include_base : Bool
  include_uin_components : Bool
  viewport_mode : WebViewportMode
}

///|
/// Default Web base CSS options (`Document` viewport mode with full reset,
/// Web platform base, and `@UiNative` component defaults).
pub fn WebBaseCssOptions::default() -> WebBaseCssOptions {
  {
    include_reset: true,
    include_base: true,
    include_uin_components: true,
    viewport_mode: Document,
  }
}

///|
/// Document / website preset (`min-height: 100dvh`, natural scroll, selectable text).
pub fn WebBaseCssOptions::document() -> WebBaseCssOptions {
  WebBaseCssOptions::default()
}

///|
/// Native desktop / IDE app-shell preset (`height: 100dvh`, locked outer viewport,
/// `overscroll-behavior: none`, chrome `user-select: none`, thin scrollbars).
pub fn WebBaseCssOptions::app_shell() -> WebBaseCssOptions {
  { ..WebBaseCssOptions::default(), viewport_mode: AppShell, }
}

///|
const WEB_LAYER_PRELUDE : String = "@layer reset, theme, base, uin-base, components, utilities;\n"

///|
/// Modern Tailwind v4-aligned browser CSS reset (unwrapped rules for `@layer reset`).
const WEB_RESET_CSS : String =
  #|*, ::after, ::before, ::backdrop, ::file-selector-button {
  #|  box-sizing: border-box;
  #|  margin: 0;
  #|  padding: 0;
  #|  border: 0 solid;
  #|}
  #|html, :host {
  #|  line-height: 1.5;
  #|  -webkit-text-size-adjust: 100%;
  #|  tab-size: 4;
  #|  font-family: var(--font-sans, var(--uin-font-sans));
  #|  -webkit-tap-highlight-color: transparent;
  #|}
  #|body { line-height: inherit; }
  #|hr { height: 0; color: inherit; border-top-width: 1px; }
  #|abbr:where([title]) { -webkit-text-decoration: underline dotted; text-decoration: underline dotted; }
  #|h1, h2, h3, h4, h5, h6 { font-size: inherit; font-weight: inherit; }
  #|a { color: inherit; -webkit-text-decoration: inherit; text-decoration: inherit; }
  #|b, strong { font-weight: bolder; }
  #|code, kbd, samp, pre {
  #|  font-family: var(--font-mono, var(--uin-font-mono));
  #|  font-feature-settings: normal;
  #|  font-variation-settings: normal;
  #|  font-size: 1em;
  #|}
  #|small { font-size: 80%; }
  #|sub, sup { font-size: 75%; line-height: 0; position: relative; vertical-align: baseline; }
  #|sub { bottom: -0.25em; }
  #|sup { top: -0.5em; }
  #|table { text-indent: 0; border-color: inherit; border-collapse: collapse; }
  #|:-moz-focusring { outline: auto; }
  #|progress { vertical-align: baseline; }
  #|summary { display: list-item; }
  #|ol, ul, menu { list-style: none; }
  #|img, svg, video, canvas, audio, iframe, embed, object { display: block; vertical-align: middle; }
  #|img, video { max-width: 100%; height: auto; }
  #|button, input, select, optgroup, textarea, ::file-selector-button {
  #|  font: inherit;
  #|  font-feature-settings: inherit;
  #|  font-variation-settings: inherit;
  #|  letter-spacing: inherit;
  #|  color: inherit;
  #|  border-radius: 0;
  #|  background-color: transparent;
  #|  opacity: 1;
  #|}
  #|:where(select:is([multiple], [size])) optgroup { font-weight: bolder; }
  #|:where(select:is([multiple], [size])) optgroup option { padding-inline-start: 20px; }
  #|::file-selector-button { margin-inline-end: 4px; }
  #|::placeholder { opacity: 1; color: color-mix(in oklab, currentColor 50%, transparent); }
  #|textarea { resize: vertical; }
  #|::-webkit-search-decoration { -webkit-appearance: none; }
  #|::-webkit-date-and-time-value { min-height: 1lh; text-align: inherit; }
  #|::-webkit-datetime-edit { display: inline-flex; }
  #|::-webkit-datetime-edit-fields-wrapper { padding: 0; }
  #|::-webkit-datetime-edit, ::-webkit-datetime-edit-year-field, ::-webkit-datetime-edit-month-field, ::-webkit-datetime-edit-day-field, ::-webkit-datetime-edit-hour-field, ::-webkit-datetime-edit-minute-field, ::-webkit-datetime-edit-second-field, ::-webkit-datetime-edit-millisecond-field, ::-webkit-datetime-edit-meridiem-field { padding-block: 0; }
  #|:-moz-ui-invalid { box-shadow: none; }
  #|button, input:where([type="button"], [type="reset"], [type="submit"]), ::file-selector-button { appearance: button; }
  #|::-webkit-inner-spin-button, ::-webkit-outer-spin-button { height: auto; }
  #|[hidden]:where(:not([hidden="until-found"])) { display: none !important; }

///|
/// Semantic light theme token bridge (`--uin-*` automatically tracks `--color-*`
/// from `DesignSystemSpec` when present, falling back to native-style defaults).
const WEB_THEME_LIGHT_VARS : String =
  #|:root {
  #|  color-scheme: light;
  #|  --uin-font-sans: var(--font-sans, -apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", "Segoe UI", Roboto, sans-serif);
  #|  --uin-font-mono: var(--font-mono, ui-monospace, "SF Mono", Menlo, Consolas, monospace);
  #|  --uin-bg-window: var(--color-background, #f5f5f7);
  #|  --uin-bg-sidebar: var(--color-sidebar, var(--color-panel, rgba(242, 242, 247, 0.88)));
  #|  --uin-bg-toolbar: var(--color-panel, rgba(255, 255, 255, 0.82));
  #|  --uin-bg-card: var(--color-card, #ffffff);
  #|  --uin-bg-subtle: var(--color-panel, rgba(0, 0, 0, 0.04));
  #|  --uin-bg-selected: var(--color-selection, rgba(0, 122, 255, 0.14));
  #|  --uin-bg-banner: var(--color-primary-soft, rgba(0, 122, 255, 0.10));
  #|  --uin-bg-popover: var(--color-popover, #ffffff);
  #|  --uin-fg-primary: var(--color-foreground, #1d1d1f);
  #|  --uin-fg-secondary: var(--color-muted-foreground, #6e6e73);
  #|  --uin-fg-tertiary: var(--color-muted-foreground, #8e8e93);
  #|  --uin-accent: var(--color-primary, #007aff);
  #|  --uin-blue: #007aff;
  #|  --uin-green: var(--color-success, #28a745);
  #|  --uin-orange: var(--color-warning, #ff9500);
  #|  --uin-teal: #30b0c7;
  #|  --uin-purple: #af52de;
  #|  --uin-pink: #ff2d55;
  #|  --uin-danger: var(--color-danger, #ff3b30);
  #|  --uin-border: var(--color-border, rgba(0, 0, 0, 0.12));
  #|  --uin-control-bg: var(--color-field, var(--color-card, #ffffff));
  #|  --uin-control-hover: var(--color-hover, rgba(0, 0, 0, 0.05));
  #|  --uin-shadow-card: 0 1px 2px rgba(0, 0, 0, 0.06);
  #|  --uin-shadow-popover: 0 10px 30px rgba(0, 0, 0, 0.16), 0 1px 4px rgba(0, 0, 0, 0.08);
  #|  --uin-safe-top: env(safe-area-inset-top, 0px);
  #|  --uin-safe-right: env(safe-area-inset-right, 0px);
  #|  --uin-safe-bottom: env(safe-area-inset-bottom, 0px);
  #|  --uin-safe-left: env(safe-area-inset-left, 0px);
  #|}

///|
const WEB_THEME_DARK_VARS : String =
  #|  color-scheme: dark;
  #|  --uin-bg-window: var(--color-background, #1c1c1e);
  #|  --uin-bg-sidebar: var(--color-sidebar, var(--color-panel, rgba(36, 36, 38, 0.92)));
  #|  --uin-bg-toolbar: var(--color-panel, rgba(44, 44, 46, 0.86));
  #|  --uin-bg-card: var(--color-card, #2c2c2e);
  #|  --uin-bg-subtle: var(--color-panel, rgba(255, 255, 255, 0.06));
  #|  --uin-bg-selected: var(--color-selection, rgba(10, 132, 255, 0.24));
  #|  --uin-bg-banner: var(--color-primary-soft, rgba(10, 132, 255, 0.18));
  #|  --uin-bg-popover: var(--color-popover, #2c2c2e);
  #|  --uin-fg-primary: var(--color-foreground, #f5f5f7);
  #|  --uin-fg-secondary: var(--color-muted-foreground, #aeaeb2);
  #|  --uin-fg-tertiary: var(--color-muted-foreground, #8e8e93);
  #|  --uin-accent: var(--color-primary, #0a84ff);
  #|  --uin-blue: #0a84ff;
  #|  --uin-green: var(--color-success, #30d158);
  #|  --uin-orange: var(--color-warning, #ff9f0a);
  #|  --uin-teal: #40c8e0;
  #|  --uin-purple: #bf5af2;
  #|  --uin-pink: #ff375f;
  #|  --uin-danger: var(--color-danger, #ff453a);
  #|  --uin-border: var(--color-border, rgba(255, 255, 255, 0.14));
  #|  --uin-control-bg: var(--color-field, var(--color-card, #3a3a3c));
  #|  --uin-control-hover: var(--color-hover, rgba(255, 255, 255, 0.08));
  #|  --uin-shadow-card: 0 1px 3px rgba(0, 0, 0, 0.35);
  #|  --uin-shadow-popover: 0 12px 32px rgba(0, 0, 0, 0.50), 0 1px 4px rgba(0, 0, 0, 0.30);

///|
/// Web platform base behavior layer (`@layer base`):
/// typography smoothing, semantic border color default, `color-scheme` sync,
/// accessible focus-visible ring, touch/tap polish, and reduced-motion guard.
const WEB_BASE_COMMON_CSS : String =
  #|*, ::after, ::before {
  #|  border-color: var(--color-border, var(--uin-border));
  #|}
  #|html, body {
  #|  font-family: var(--font-sans, var(--uin-font-sans));
  #|  -webkit-font-smoothing: antialiased;
  #|  -moz-osx-font-smoothing: grayscale;
  #|  text-rendering: optimizeLegibility;
  #|  background-color: var(--color-background, var(--uin-bg-window));
  #|  color: var(--color-foreground, var(--uin-fg-primary));
  #|}
  #|button:not(:disabled), [role="button"]:not([aria-disabled="true"]), summary {
  #|  cursor: pointer;
  #|  touch-action: manipulation;
  #|}
  #|a, input, select, textarea { touch-action: manipulation; }
  #|:focus-visible {
  #|  outline: 2px solid var(--color-ring, var(--uin-accent));
  #|  outline-offset: 2px;
  #|}
  #|::selection {
  #|  background: var(--color-selection, var(--uin-bg-selected));
  #|}
  #|input[type="checkbox"], input[type="radio"], input[type="range"], progress {
  #|  accent-color: var(--color-primary, var(--uin-accent));
  #|}
  #|input[type="color"]::-webkit-color-swatch-wrapper { padding: 0; }
  #|input[type="color"]::-webkit-color-swatch { border: none; border-radius: 4px; }
  #|@media (prefers-reduced-motion: reduce) {
  #|  html { scroll-behavior: auto !important; }
  #|  *, *::before, *::after {
  #|    animation-duration: 0.01ms !important;
  #|    animation-iteration-count: 1 !important;
  #|    transition-duration: 0.01ms !important;
  #|  }
  #|}

///|
const WEB_BASE_DOCUMENT_CSS : String =
  #|html { scroll-behavior: smooth; }
  #|html, body { min-height: 100dvh; }

///|
const WEB_BASE_APPSHELL_CSS : String =
  #|:root {
  #|  --uin-root-font-size: 13px;
  #|  --uin-root-line-height: 1.4;
  #|}
  #|html, body {
  #|  height: 100dvh;
  #|  width: 100vw;
  #|  overflow: hidden;
  #|  overscroll-behavior: none;
  #|}
  #|#app, .uin-root {
  #|  height: 100%;
  #|  width: 100%;
  #|  overflow: hidden;
  #|}
  #|body {
  #|  user-select: none;
  #|  -webkit-user-select: none;
  #|}
  #|input, textarea, [contenteditable="true"], pre, code, [data-selectable="true"], .selectable {
  #|  user-select: text;
  #|  -webkit-user-select: text;
  #|}
  #|* {
  #|  scrollbar-width: thin;
  #|  scrollbar-color: color-mix(in oklab, var(--color-foreground, var(--uin-fg-primary)) 22%, transparent) transparent;
  #|}
  #|::-webkit-scrollbar { width: 8px; height: 8px; }
  #|::-webkit-scrollbar-track { background: transparent; }
  #|::-webkit-scrollbar-thumb {
  #|  background: color-mix(in oklab, var(--color-foreground, var(--uin-fg-primary)) 20%, transparent);
  #|  border-radius: 999px;
  #|  border: 2px solid transparent;
  #|  background-clip: content-box;
  #|}
  #|::-webkit-scrollbar-thumb:hover {
  #|  background: color-mix(in oklab, var(--color-foreground, var(--uin-fg-primary)) 34%, transparent);
  #|  background-clip: content-box;
  #|}

///|
/// `@UiNative` semantic primitive defaults (`@layer uin-base`).
const WEB_UIN_COMPONENTS_CSS : String =
  #|.uin-root {
  #|  font-family: var(--font-sans, var(--uin-font-sans));
  #|  font-size: var(--uin-root-font-size, 1rem);
  #|  line-height: var(--uin-root-line-height, 1.5);
  #|  -webkit-font-smoothing: antialiased;
  #|  -moz-osx-font-smoothing: grayscale;
  #|  text-rendering: optimizeLegibility;
  #|  color: var(--uin-fg-primary);
  #|  background: var(--uin-bg-window);
  #|  display: flex;
  #|  flex-direction: column;
  #|}
  #|.uin-safe-probe { position: fixed; top: 0; left: 0; width: 0; height: 0; contain: strict; padding: env(safe-area-inset-top, 0px) env(safe-area-inset-right, 0px) env(safe-area-inset-bottom, 0px) env(safe-area-inset-left, 0px); pointer-events: none; visibility: hidden; }
  #|.uin-vstack { display: flex; flex-direction: column; min-width: 0; min-height: 0; }
  #|.uin-hstack { display: flex; flex-direction: row; align-items: center; min-width: 0; min-height: 0; }
  #|p.uin-hstack { display: block; margin: 0; white-space: pre-wrap; word-break: break-word; }
  #|.uin-zstack { position: relative; display: grid; min-width: 0; min-height: 0; }
  #|.uin-zstack > * { grid-area: 1 / 1; }
  #|.uin-grid { display: grid; min-width: 0; min-height: 0; }
  #|.uin-scroll { display: flex; flex-direction: column; overflow-y: auto; overflow-x: hidden; min-width: 0; min-height: 0; }
  #|.uin-scroll > * { flex-shrink: 0; }
  #|.uin-scroll-horizontal { flex-direction: row; overflow-x: auto; overflow-y: hidden; }
  #|.uin-spacer { flex: 1 1 auto; pointer-events: none; }
  #|.uin-divider { border: 0; margin: 0; align-self: stretch; background: var(--uin-border); height: 1px; width: auto; flex-shrink: 0; }
  #|.uin-divider-vertical { width: 1px; height: auto; }
  #|.uin-surface-window { background: var(--uin-bg-window); }
  #|.uin-surface-sidebar { background: var(--uin-bg-sidebar); }
  #|.uin-surface-toolbar { background: var(--uin-bg-toolbar); border-bottom: 1px solid var(--uin-border); }
  #|.uin-surface-card { background: var(--uin-bg-card); border-radius: 10px; box-shadow: var(--uin-shadow-card); }
  #|.uin-surface-subtle-card { background: var(--uin-bg-subtle); border-radius: 8px; }
  #|.uin-surface-selected-row { background: var(--uin-bg-selected); border-radius: 7px; }
  #|.uin-surface-banner { background: var(--uin-bg-banner); border-radius: 8px; }
  #|.uin-surface-popover { background: var(--uin-bg-popover); border-radius: 10px; box-shadow: var(--uin-shadow-popover); }
  #|.uin-border { border: 1px solid var(--uin-border); }
  #|.uin-label { display: inline-block; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; flex-shrink: 0; }
  #|p .uin-label { display: inline; white-space: normal; overflow: visible; text-overflow: clip; }
  #|.uin-paragraph { margin: 0; white-space: pre-wrap; word-break: break-word; flex-shrink: 0; }
  #|.uin-role-hero-title { font-size: 24px; font-weight: 700; letter-spacing: -0.02em; }
  #|.uin-role-title { font-size: 18px; font-weight: 600; letter-spacing: -0.01em; }
  #|.uin-role-section-header { font-size: 11px; font-weight: 600; text-transform: uppercase; letter-spacing: 0.04em; color: var(--uin-fg-secondary); }
  #|.uin-role-body { font-size: 13px; font-weight: 400; }
  #|.uin-role-caption { font-size: 11px; font-weight: 400; color: var(--uin-fg-secondary); }
  #|.uin-role-mono { font-family: var(--uin-font-mono); font-size: 12px; }
  #|.uin-color-primary { color: var(--uin-fg-primary); }
  #|.uin-color-secondary { color: var(--uin-fg-secondary); }
  #|.uin-color-tertiary { color: var(--uin-fg-tertiary); }
  #|.uin-color-accent { color: var(--uin-accent); }
  #|.uin-color-blue { color: var(--uin-blue); }
  #|.uin-color-green { color: var(--uin-green); }
  #|.uin-color-orange { color: var(--uin-orange); }
  #|.uin-color-teal { color: var(--uin-teal); }
  #|.uin-color-purple { color: var(--uin-purple); }
  #|.uin-color-pink { color: var(--uin-pink); }
  #|.uin-color-danger { color: var(--uin-danger); }
  #|.uin-icon { display: inline-flex; align-items: center; justify-content: center; flex-shrink: 0; line-height: 1; font-size: 14px; }
  #|.uin-button { display: inline-flex; align-items: center; justify-content: center; gap: 6px; padding: 5px 12px; border-radius: 7px; border: 1px solid var(--uin-border); background: var(--uin-control-bg); color: var(--uin-fg-primary); font: inherit; font-weight: 500; cursor: pointer; }
  #|.uin-button:hover:not(:disabled) { background: var(--uin-control-hover); }
  #|.uin-button:disabled { opacity: 0.45; cursor: default; }
  #|.uin-button-accent { background: var(--uin-accent); border-color: transparent; color: #ffffff; }
  #|.uin-button-accent:hover:not(:disabled) { filter: brightness(1.06); background: var(--uin-accent); }
  #|.uin-button-danger { background: var(--uin-danger); border-color: transparent; color: #ffffff; }
  #|.uin-button-plain { background: transparent; border-color: transparent; }
  #|.uin-row-button { display: flex; flex-direction: row; align-items: center; width: 100%; border: 0; background: transparent; color: inherit; font: inherit; text-align: left; padding: 6px 8px; border-radius: 7px; cursor: pointer; }
  #|.uin-row-button:hover:not(:disabled) { background: var(--uin-control-hover); }
  #|.uin-row-button-selected { background: var(--uin-bg-selected); }
  #|.uin-hstack > .uin-row-button, .flex-row > .uin-row-button, .flex-row-reverse > .uin-row-button, .uin-grid > .uin-row-button, .grid > .uin-row-button { width: auto; }
  #|.uin-checkbox { display: inline-flex; align-items: center; gap: 6px; cursor: pointer; user-select: none; }
  #|.uin-checkbox input { accent-color: var(--uin-accent); }
  #|.uin-switch { display: inline-flex; align-items: center; gap: 8px; cursor: pointer; user-select: none; }
  #|.uin-switch input { accent-color: var(--uin-accent); width: 32px; height: 18px; cursor: pointer; }
  #|.uin-segmented { display: inline-flex; padding: 2px; border-radius: 8px; background: var(--uin-bg-subtle); border: 1px solid var(--uin-border); gap: 2px; }
  #|.uin-segmented-item { border: 0; background: transparent; color: var(--uin-fg-primary); font: inherit; font-weight: 500; padding: 4px 10px; border-radius: 6px; cursor: pointer; }
  #|.uin-segmented-item[aria-checked="true"] { background: var(--uin-bg-card); box-shadow: 0 1px 2px rgba(0, 0, 0, 0.12); }
  #|.uin-popover-wrap, .uin-menu-wrap { position: relative; display: inline-flex; flex-direction: column; }
  #|.uin-popover-panel, .uin-menu-popup { position: absolute; top: calc(100% + 6px); left: 0; z-index: 1000; background: var(--uin-bg-popover); border: 1px solid var(--uin-border); border-radius: 10px; box-shadow: var(--uin-shadow-popover); padding: 8px; min-width: 160px; display: flex; flex-direction: column; gap: 4px; }
  #|.uin-popover-panel[hidden], .uin-menu-popup[hidden] { display: none; }
  #|.uin-menu-item { border: 0; background: transparent; color: var(--uin-fg-primary); font: inherit; text-align: left; padding: 6px 10px; border-radius: 6px; cursor: pointer; }
  #|.uin-menu-item:hover { background: var(--uin-bg-selected); }
  #|.uin-input { font: inherit; color: var(--uin-fg-primary); background: var(--uin-control-bg); border: 1px solid var(--uin-border); border-radius: 7px; padding: 5px 10px; min-width: 0; outline: none; }
  #|.uin-input:focus { border-color: var(--uin-accent); box-shadow: 0 0 0 2px color-mix(in oklab, var(--uin-accent) 24%, transparent); }
  #|.uin-slider { accent-color: var(--uin-accent); cursor: pointer; }
  #|.uin-text-area { width: 240px; height: 96px; min-height: 60px; resize: vertical; line-height: 1.4; }
  #|.uin-radio { display: inline-flex; align-items: center; gap: 6px; cursor: pointer; user-select: none; }
  #|.uin-radio input { accent-color: var(--uin-accent); margin: 0; }
  #|.uin-stepper { width: 72px; }
  #|.uin-date-picker { min-width: 110px; }
  #|.uin-color-well { width: 44px; height: 24px; padding: 0 2px; border: 1px solid var(--uin-border); border-radius: 6px; background: var(--uin-control-bg); cursor: pointer; }
  #|.uin-glass { padding: 16px; gap: 12px; border-radius: 16px; border: 1px solid var(--uin-border); background: color-mix(in srgb, var(--uin-bg-card) 55%, transparent); backdrop-filter: blur(24px) saturate(180%); -webkit-backdrop-filter: blur(24px) saturate(180%); }
  #|.uin-glass.uin-glass-clear { background: color-mix(in srgb, var(--uin-bg-card) 18%, transparent); backdrop-filter: blur(8px); -webkit-backdrop-filter: blur(8px); }
  #|.uin-link { color: var(--uin-accent); text-decoration: none; cursor: pointer; display: inline-flex; flex-direction: row; align-items: center; }
  #|.uin-link:where(:not(.no-underline)):hover { text-decoration: underline; }
  #|.uin-heading { margin: 0; font-weight: 700; line-height: 1.25; color: var(--uin-fg-primary); }
  #|.uin-h1 { font-size: 2rem; }
  #|.uin-h2 { font-size: 1.5rem; }
  #|.uin-h3 { font-size: 1.25rem; }
  #|.uin-h4 { font-size: 1.125rem; }
  #|.uin-h5 { font-size: 1rem; }
  #|.uin-h6 { font-size: 0.875rem; }
  #|.uin-form { display: flex; flex-direction: column; min-width: 0; min-height: 0; margin: 0; }
  #|.uin-progress { accent-color: var(--uin-accent); height: 8px; border-radius: 4px; }
  #|canvas[data-gpu-surface="true"] { display: block; width: 100%; height: 100%; }
  #|@keyframes spin { to { transform: rotate(360deg); } }
  #|@keyframes ping { 75%, 100% { transform: scale(2); opacity: 0; } }
  #|@keyframes pulse { 50% { opacity: 0.5; } }
  #|@keyframes bounce { 0%, 100% { transform: translateY(-25%); animation-timing-function: cubic-bezier(0.8, 0, 1, 1); } 50% { transform: none; animation-timing-function: cubic-bezier(0, 0, 0.2, 1); } }

///|
/// Return the unwrapped Tailwind v4-aligned Web CSS Reset stylesheet.
pub fn web_reset_css() -> String {
  WEB_RESET_CSS
}

///|
/// Emit the complete, layered Web target stylesheet (`reset`, `theme`, `base`,
/// and `uin-base`) configured by `options`.
pub fn web_base_css_with_options(options : WebBaseCssOptions) -> String {
  let sb = StringBuilder(capacity=8192)
  sb.write_string(WEB_LAYER_PRELUDE)
  if options.include_reset {
    sb.write_string("@layer reset {\n")
    sb.write_string(WEB_RESET_CSS)
    sb.write_string("\n}\n")
  }
  sb.write_string("@layer theme {\n")
  sb.write_string(WEB_THEME_LIGHT_VARS)
  sb.write_string(
    "\n@media (prefers-color-scheme: dark) {\n  :root:not([data-uin-theme=\"light\"]):not([data-theme=\"light\"]) {\n",
  )
  sb.write_string(WEB_THEME_DARK_VARS)
  sb.write_string(
    "\n  }\n}\n[data-uin-theme=\"dark\"], [data-theme=\"dark\"], .dark {\n",
  )
  sb.write_string(WEB_THEME_DARK_VARS)
  sb.write_string(
    "\n}\n[data-uin-theme=\"light\"], [data-theme=\"light\"] {\n  color-scheme: light;\n}\n}\n",
  )
  if options.include_base {
    sb.write_string("@layer base {\n")
    sb.write_string(WEB_BASE_COMMON_CSS)
    sb.write_char('\n')
    match options.viewport_mode {
      Document => sb.write_string(WEB_BASE_DOCUMENT_CSS)
      AppShell => sb.write_string(WEB_BASE_APPSHELL_CSS)
    }
    sb.write_string("\n}\n")
  }
  if options.include_uin_components {
    sb.write_string("@layer uin-base {\n")
    sb.write_string(WEB_UIN_COMPONENTS_CSS)
    sb.write_string("\n}\n")
  }
  sb.to_string()
}

///|
/// Emit the layered Web target base stylesheet for `viewport_mode`
/// (`Document` by default; `AppShell` for full-viewport desktop/IDE apps).
pub fn web_base_css(viewport_mode~ : WebViewportMode = Document) -> String {
  web_base_css_with_options({
    ..WebBaseCssOptions::default(),
    viewport_mode,
  })
}
