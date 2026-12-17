///|
test "web_base_css emits unified 5-layer cascade, reset, theme bridge, and Document vs AppShell modes" {
  let doc_css = @UiHostCore.web_base_css()
  assert_true(
    doc_css.has_prefix(
      "@layer reset, theme, base, uin-base, components, utilities;",
    ),
  )
  assert_true(doc_css.contains("@layer reset {"))
  assert_true(doc_css.contains("box-sizing: border-box;"))
  assert_true(doc_css.contains("border: 0 solid;"))
  assert_true(doc_css.contains("@layer theme {"))
  assert_true(doc_css.contains("color-scheme: light;"))
  assert_true(doc_css.contains("color-scheme: dark;"))
  assert_true(doc_css.contains("var(--color-primary, #007aff)"))
  assert_true(doc_css.contains("@layer base {"))
  assert_true(doc_css.contains("min-height: 100dvh;"))
  assert_true(doc_css.contains("prefers-reduced-motion: reduce"))
  assert_true(doc_css.contains("@layer uin-base {"))
  assert_true(doc_css.contains(".uin-root"))
  assert_true(doc_css.contains("p .uin-label"))
  assert_true(!doc_css.contains("overscroll-behavior: none;"))
  // Layer ordering check
  assert_true(doc_css.find("@layer reset {") < doc_css.find("@layer theme {"))
  assert_true(doc_css.find("@layer theme {") < doc_css.find("@layer base {"))
  assert_true(doc_css.find("@layer base {") < doc_css.find("@layer uin-base {"))

  let app_css = @UiHostCore.web_base_css(viewport_mode=AppShell)
  assert_true(app_css.contains("height: 100dvh;"))
  assert_true(app_css.contains("#app, .uin-root {"))
  assert_true(app_css.contains("canvas[data-gpu-surface=\"true\"]"))
  assert_true(app_css.contains("overscroll-behavior: none;"))
  assert_true(app_css.contains("user-select: none;"))
  assert_true(app_css.contains("[data-selectable=\"true\"]"))
  assert_true(app_css.contains("scrollbar-width: thin;"))
  assert_true(!app_css.contains("min-height: 100dvh;"))

  let minimal = @UiHostCore.web_base_css_with_options({
    include_reset: false,
    include_base: false,
    include_uin_components: false,
    viewport_mode: Document,
  })
  assert_true(!minimal.contains("@layer reset {"))
  assert_true(!minimal.contains("@layer base {"))
  assert_true(!minimal.contains("@layer uin-base {"))
  assert_true(minimal.contains("@layer theme {"))
}
