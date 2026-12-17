/// - **Overlay**: portable-ssr — Isomorphic CSS-Native Server-Side Rendering over `@HostSsr.SsrSurface`, `@UiHost.UiHostSession::new_css_native`, and `@UiNativeReconciler.mount_into_session`.

///|
pub using @UiHostCore {type WebViewportMode, type WebBaseCssOptions}

///|
pub using @HostSsr {ssr_base_theme_css, ssr_base_theme_css_with_options}

///|
/// Rendered SSR output returned by `render_to_html` / `render_to_html_sync`.
pub struct NativeSsrResult[Model] {
  html : String
  css : String
  head_html : String
  html_attrs : String
  body_attrs : String
  model : Model
  state_json : Json
  failures : Array[(String, String, String)]
  timed_out : Bool
}

///|
fn sanitize_style_tag_body(css : String) -> String {
  css.replace(old="</style", new="<\\/style")
}

///|
/// Wrap rendered fragment HTML, compiled stylesheet, resolved `<head>` tags, and serialized
/// hydration state JSON into a complete XSS-safe HTML5 document.
pub fn[Model] NativeSsrResult::document_html(
  self : NativeSsrResult[Model],
  root_id~ : String = "app",
  state_script_id~ : String = "opraying-ui-state",
  style_id~ : String = "opraying-ui-native-tw-styles",
  client_script_src? : String,
  include_base_viewport~ : Bool = true,
  include_style~ : Bool = true,
) -> String {
  let sb = StringBuilder(
    capacity=self.html.length() +
      self.css.length() +
      self.head_html.length() +
      512,
  )
  sb.write_string("<!doctype html>\n<html")
  if !self.html_attrs.is_empty() {
    sb.write_char(' ')
    sb.write_string(self.html_attrs)
  }
  sb.write_string(">\n<head>\n<meta charset=\"utf-8\" />\n")
  if include_base_viewport {
    sb.write_string(
      "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />\n",
    )
  }
  if !self.head_html.is_empty() {
    sb.write_string(self.head_html)
    sb.write_char('\n')
  }
  if include_style && !self.css.is_empty() {
    sb.write_string("<style id=\"")
    sb.write_string(@UiHtml.escape_html_attr(style_id))
    sb.write_string("\" data-ui-tw=\"1\">")
    sb.write_string(sanitize_style_tag_body(self.css))
    sb.write_string("</style>\n")
  }
  sb.write_string("</head>\n<body")
  if !self.body_attrs.is_empty() {
    sb.write_char(' ')
    sb.write_string(self.body_attrs)
  }
  sb.write_string(">\n<div id=\"")
  sb.write_string(@UiHtml.escape_html_attr(root_id))
  sb.write_string("\">")
  sb.write_string(self.html)
  sb.write_string("</div>\n<script id=\"")
  sb.write_string(@UiHtml.escape_html_attr(state_script_id))
  sb.write_string("\" type=\"application/json\">")
  sb.write_string(@UiHtml.escape_script_json(self.state_json.stringify()))
  sb.write_string("</script>\n")
  match client_script_src {
    Some(src) if !src.is_empty() => {
      sb.write_string("<script src=\"")
      sb.write_string(@UiHtml.escape_html_attr(src))
      sb.write_string("\"></script>\n")
    }
    _ => ()
  }
  sb.write_string("</body>\n</html>")
  sb.to_string()
}

///|
fn[Model, Msg] finalize_ssr_result(
  surface : @HostSsr.SsrSurface,
  session : @UiHost.UiHostSession[Int32],
  root : @UiNativeReconciler.MountedNativeRoot[Int32, Model, Msg],
  head_overrides : ArrayView[@Ui.HeadEntry],
  include_root : Bool,
  include_base_css : Bool,
  include_theme_vars : Bool,
  viewport_mode : @UiHostCore.WebViewportMode,
  collect_css : Bool,
  sheet : @Tailwind.TailwindSheet?,
  design : @TailwindTokens.DesignSystemSpec?,
  timed_out : Bool,
) -> NativeSsrResult[Model] {
  root.flush()
  session.flush()
  let html = surface.to_html(include_root~)
  match sheet {
    Some(sh) => surface.collect_classes_into(sh)
    None => ()
  }
  let css = if collect_css {
    surface.collect_css(
      include_base_css~,
      include_theme_vars~,
      viewport_mode~,
      design?,
    )
  } else {
    ""
  }
  let resolved_base = root.resolved_head()
  let resolved = if head_overrides.is_empty() {
    resolved_base
  } else {
    @Ui.merge_head_overrides(resolved_base, head_overrides)
  }
  let head_html = @UiHtml.render_resolved_head(resolved)
  let html_attrs = @UiHtml.render_html_attrs(resolved)
  let body_attrs = @UiHtml.render_body_attrs(resolved)
  let model = root.model()
  let state_json = root.export_state_json()
  let failures = root.runtime().ssr_failures()
  if timed_out {
    failures.push(
      ("/", "ssr_timeout", "UiNativeSsr::render_to_html exceeded budget_ms"),
    )
  }
  root.dispose()
  {
    html,
    css,
    head_html,
    html_attrs,
    body_attrs,
    model,
    state_json,
    failures,
    timed_out,
  }
}

///|
fn make_ssr_hub(
  dark : Bool,
  device_hub : @UiHostCore.HostDeviceHub?,
) -> @UiHostCore.HostDeviceHub {
  match device_hub {
    Some(hub) => hub
    None =>
      @UiHostCore.HostDeviceHub::new(initial={
        ..@UiHostCore.DeviceState::default(),
        color_scheme: if dark {
          Dark
        } else {
          Light
        },
        dimensions: { width: 1280.0, height: 820.0, scale: 1.0, },
      })
  }
}

///|
/// Asynchronously render a requirement-free `@Ui.UiComp` to HTML + Tailwind CSS + hydration JSON
/// using isomorphic `@HostSsr.SsrSurface`, settling async queries within `budget` rounds.
pub async fn[Props, Model, Msg] render_to_html(
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  url~ : String = "/",
  design? : @TailwindTokens.DesignSystemSpec,
  dark~ : Bool = false,
  device_hub? : @UiHostCore.HostDeviceHub,
  head~ : ArrayView[@Ui.HeadEntry] = [],
  include_root~ : Bool = false,
  include_base_css~ : Bool = true,
  include_theme_vars~ : Bool = true,
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
  collect_css~ : Bool = true,
  sheet? : @Tailwind.TailwindSheet,
  budget_ms~ : Int32 = 500,
  setup_surface? : (@HostSsr.SsrSurface) -> Unit,
  setup_session? : (@UiHost.UiHostSession[Int32]) -> Unit,
) -> NativeSsrResult[Model] {
  let hub = make_ssr_hub(dark, device_hub)
  let (surface, session) = @HostSsr.mount_session(
    design?,
    dark~,
    device_hub=hub,
    setup?=setup_surface,
  )
  match setup_session {
    Some(f) => f(session)
    None => ()
  }
  let root = @UiNativeReconciler.mount_into_session(
    session,
    session.root_node(),
    comp,
    props,
    initial_url=url,
    auto_flush=true,
    owns_session=true,
    is_server=true,
  )
  let settled = root.settle_with_budget(budget_ms~)
  finalize_ssr_result(
    surface,
    session,
    root,
    head,
    include_root,
    include_base_css,
    include_theme_vars,
    viewport_mode,
    collect_css,
    sheet,
    design,
    !settled,
  )
}

///|
/// Synchronously render a requirement-free `@Ui.UiComp` to HTML + Tailwind CSS + hydration JSON.
pub fn[Props, Model, Msg] render_to_html_sync(
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  url~ : String = "/",
  design? : @TailwindTokens.DesignSystemSpec,
  dark~ : Bool = false,
  device_hub? : @UiHostCore.HostDeviceHub,
  head~ : ArrayView[@Ui.HeadEntry] = [],
  include_root~ : Bool = false,
  include_base_css~ : Bool = true,
  include_theme_vars~ : Bool = true,
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
  collect_css~ : Bool = true,
  sheet? : @Tailwind.TailwindSheet,
  setup_surface? : (@HostSsr.SsrSurface) -> Unit,
  setup_session? : (@UiHost.UiHostSession[Int32]) -> Unit,
) -> NativeSsrResult[Model] {
  let hub = make_ssr_hub(dark, device_hub)
  let (surface, session) = @HostSsr.mount_session(
    design?,
    dark~,
    device_hub=hub,
    setup?=setup_surface,
  )
  match setup_session {
    Some(f) => f(session)
    None => ()
  }
  let root = @UiNativeReconciler.mount_into_session(
    session,
    session.root_node(),
    comp,
    props,
    initial_url=url,
    auto_flush=true,
    owns_session=true,
    is_server=true,
  )
  finalize_ssr_result(
    surface, session, root, head, include_root, include_base_css, include_theme_vars,
    viewport_mode, collect_css, sheet, design, false,
  )
}
