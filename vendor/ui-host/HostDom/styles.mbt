///|
/// Map an SF Symbol name (or freedesktop icon name) to a crisp Unicode glyph
/// for zero-dependency semantic HTML5 rendering in Web browsers.
pub fn sf_symbol_to_glyph(symbol : String) -> String {
  @UiHostCore.sf_symbol_to_glyph(symbol)
}

///|
const DOM_STYLE_ELEMENT_ID : String = "opraying-ui-native-dom-styles"

///|
const DOM_TW_STYLE_ELEMENT_ID : String = "opraying-ui-native-tw-styles"

///|
fn dom_theme_css(
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
) -> String {
  @UiHostCore.web_base_css(viewport_mode~)
}

///|
/// Return the built-in layered Web CSS reset, platform base, theme token bridge,
/// and `@UiNative` defaults (`@layer reset, theme, base, uin-base, ...`) for
/// `DomNativeSurface`, SSR, or custom CSS-Native pipelines.
pub fn base_theme_css(
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
) -> String {
  @UiHostCore.web_base_css(viewport_mode~)
}

///|
/// Return the layered Web target base stylesheet configured by `options`.
pub fn base_theme_css_with_options(
  options : @UiHostCore.WebBaseCssOptions,
) -> String {
  @UiHostCore.web_base_css_with_options(options)
}
