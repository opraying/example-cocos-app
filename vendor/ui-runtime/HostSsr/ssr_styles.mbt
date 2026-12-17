///|
/// Portable base theme stylesheet (`@layer reset, theme, base, uin-base`) delegating
/// directly to `@UiHostCore.web_base_css` for 100% parity with `HostDom` across
/// `native + js` with zero duplication.

///|
/// Base layered Web stylesheet matching `HostDom/styles.mbt`.
pub fn ssr_base_theme_css(
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
) -> String {
  @UiHostCore.web_base_css(viewport_mode~)
}

///|
/// Base layered Web stylesheet configured by `options`.
pub fn ssr_base_theme_css_with_options(
  options : @UiHostCore.WebBaseCssOptions,
) -> String {
  @UiHostCore.web_base_css_with_options(options)
}

///|
fn ssr_surface_class(tok : @UiHostCore.SurfaceToken) -> String? {
  match tok {
    None => Option::None
    Window => Some("uin-surface-window")
    Sidebar => Some("uin-surface-sidebar")
    Toolbar => Some("uin-surface-toolbar")
    Card => Some("uin-surface-card")
    SubtleCard => Some("uin-surface-subtle-card")
    SelectedRow => Some("uin-surface-selected-row")
    Banner => Some("uin-surface-banner")
    Popover => Some("uin-surface-popover")
  }
}

///|
fn ssr_role_class(role : @UiHostCore.TextRole) -> String {
  match role {
    HeroTitle => "uin-role-hero-title"
    Title => "uin-role-title"
    SectionHeader => "uin-role-section-header"
    Body => "uin-role-body"
    Caption => "uin-role-caption"
    Mono => "uin-role-mono"
  }
}

///|
fn ssr_color_class(c : @UiHostCore.ColorToken) -> String {
  match c {
    Primary => "uin-color-primary"
    Secondary => "uin-color-secondary"
    Tertiary => "uin-color-tertiary"
    Accent => "uin-color-accent"
    Blue => "uin-color-blue"
    Green => "uin-color-green"
    Orange => "uin-color-orange"
    Teal => "uin-color-teal"
    Purple => "uin-color-purple"
    Pink => "uin-color-pink"
    Danger => "uin-color-danger"
  }
}

///|
fn ssr_variant_class(variant : String) -> String? {
  match variant {
    "accent" | "primary" | "suggested" => Some("uin-button-accent")
    "danger" | "destructive" => Some("uin-button-danger")
    "plain" | "ghost" | "flat" | "borderless" => Some("uin-button-plain")
    _ => Option::None
  }
}

///|
fn ssr_font_weight_css(w : @UiHostCore.FontWeight) -> String {
  match w {
    Regular => "400"
    Medium => "500"
    Semibold => "600"
    Bold => "700"
  }
}

///|
fn ssr_align_css(a : @UiHostCore.Align) -> String {
  match a {
    Start => "flex-start"
    Center => "center"
    End => "flex-end"
    Stretch => "stretch"
  }
}

///|
fn ssr_justify_css(j : @UiHostCore.Justify) -> String {
  match j {
    Start => "flex-start"
    Center => "center"
    End => "flex-end"
    SpaceBetween => "space-between"
    SpaceAround => "space-around"
    SpaceEvenly => "space-evenly"
  }
}

///|
fn ssr_px(v : Double) -> String {
  "\{v}px"
}
