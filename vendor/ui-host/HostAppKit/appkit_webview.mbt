///|
/// AppKit `WKWebView` plugin (`ui:custom:webview`) built on top of `UiHostSession`
/// extensibility (`define_view`, `run_command`, `register_op_namespace`,
/// `add_after_flush_hook`, `add_dispose_hook`).

///|
priv struct AppKitWebViewState {
  id : Int32
  wk : @WebKit.WKWebView
  mut url : String
  mut base_url : String?
  mut user_agent : String?
  mut pending_url : String?
  mut pending_html : String?
  mut allow_js : Bool
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut dirty : Bool
  mut ready_emitted : Bool
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
/// Handle to live `WKWebView` instances managed by `register_webview_view`.
pub struct AppKitWebViewRegistry {
  priv states : Map[Int32, AppKitWebViewState]
}

///|
pub fn AppKitWebViewRegistry::webview_of(
  self : AppKitWebViewRegistry,
  host_node_id : Int32,
) -> @WebKit.WKWebView? {
  match self.states.get(host_node_id) {
    Some(st) => Some(st.wk)
    None => None
  }
}

///|
pub fn AppKitWebViewRegistry::node_count(self : AppKitWebViewRegistry) -> Int32 {
  self.states.length()
}

///|
fn appkit_webview_load_url_now(
  st : AppKitWebViewState,
  raw : String,
  emit_events : Bool,
) -> Result[String, String] {
  match @UiWebView.validate_webview_url(raw) {
    Err(msg) => {
      if emit_events {
        match st.emit {
          Some(emit) => emit(Custom("load_error", [Str(raw), Str(msg)]))
          None => ()
        }
      }
      Err(msg)
    }
    Ok(valid) =>
      match @Foundation.NSURL::url_with_string(valid) {
        Some(nsurl) => {
          let req = @Foundation.NSURLRequest::request_with_url(nsurl)
          ignore(st.wk.load_request(req))
          st.url = valid
          if emit_events {
            match st.emit {
              Some(emit) => emit(Custom("load_start", [Str(valid)]))
              None => ()
            }
          }
          Ok(valid)
        }
        None => Err("invalid NSURL for webview: \{valid}")
      }
  }
}

///|
fn appkit_webview_load_html_now(
  st : AppKitWebViewState,
  html : String,
  emit_events : Bool,
) -> Unit {
  let base_nsurl : @Foundation.NSURL? = match st.base_url {
    Some(b) => @Foundation.NSURL::url_with_string(b)
    None => None
  }
  match base_nsurl {
    Some(bu) => ignore(st.wk.load_html_string(html, base_url=bu))
    None => ignore(st.wk.load_html_string(html))
  }
  st.url = st.base_url.unwrap_or("about:blank")
  if emit_events {
    match st.emit {
      Some(emit) => emit(Custom("load_start", [Str(st.url)]))
      None => ()
    }
  }
}

///|
fn appkit_webview_sync(st : AppKitWebViewState, emit_events : Bool) -> Unit {
  st.dirty = false
  let (w, h) = @UiWebView.webview_effective_size(
    st.layout_w,
    st.layout_h,
    st.prop_w,
    st.prop_h,
  )
  if w > 0.0 && h > 0.0 {
    st.wk.as_nsview().set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
    if emit_events && !st.ready_emitted {
      st.ready_emitted = true
      match st.emit {
        Some(emit) => emit(Custom("ready", [Num(w), Num(h)]))
        None => ()
      }
    }
  }
  match st.user_agent {
    Some(ua) => st.wk.set_custom_user_agent(Some(@Foundation.NSString::of(ua)))
    None => ()
  }
  match st.pending_url {
    Some(u) => {
      st.pending_url = None
      ignore(appkit_webview_load_url_now(st, u, emit_events))
    }
    None =>
      match st.pending_html {
        Some(h_str) => {
          st.pending_html = None
          appkit_webview_load_html_now(st, h_str, emit_events)
        }
        None => ()
      }
  }
}

///|
/// Register the AppKit `WKWebView` plugin (`ui:custom:webview`) on `session`
/// backed by `surface`.
pub fn register_webview_view(
  surface : AppKitSurface,
  session : @UiHost.UiHostSession[Int32],
) -> AppKitWebViewRegistry {
  let states : Map[Int32, AppKitWebViewState] = Map([])
  let registry : AppKitWebViewRegistry = { states, }

  session.define_view(
    @UiWebView.WEBVIEW_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let (id, view) = surface.create_custom_view(
          name=@UiWebView.WEBVIEW_VIEW_NAME,
        )
        let cfg = @WebKit.WKWebViewConfiguration::new()
        let wk = @WebKit.WKWebView::new_with_frame_configuration(
          @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0),
          cfg,
        )
        view.add_subview(wk.as_nsview())
        states[id] = {
          id,
          wk,
          url: "",
          base_url: None,
          user_agent: None,
          pending_url: None,
          pending_html: None,
          allow_js: true,
          prop_w: 0.0,
          prop_h: 0.0,
          layout_w: 0.0,
          layout_h: 0.0,
          dirty: false,
          ready_emitted: false,
          emit: None,
        }
        id
      },
      attach=fn(id, emit) {
        match states.get(id) {
          Some(st) => st.emit = Some(emit)
          None => ()
        }
      },
      measure_leaf=fn(id, _aw, _ah) {
        match states.get(id) {
          Some(st) => (st.prop_w.max(0.0), st.prop_h.max(0.0))
          None => (0.0, 0.0)
        }
      },
      set_prop=fn(id, prop) {
        guard states.get(id) is Some(st) else { return }
        match prop {
          Width(n) | CustomProp("width", Num(n)) => {
            st.prop_w = n
            st.dirty = true
          }
          Height(n) | CustomProp("height", Num(n)) => {
            st.prop_h = n
            st.dirty = true
          }
          CustomProp("src", Str(u)) | CustomProp("url", Str(u)) => {
            st.pending_url = Some(u)
            st.pending_html = None
            st.dirty = true
          }
          CustomProp("html", Str(h_str)) => {
            st.pending_html = Some(h_str)
            st.dirty = true
          }
          CustomProp("base_url", Str(b)) => {
            st.base_url = Some(b)
            st.dirty = true
          }
          CustomProp("user_agent", Str(ua)) => {
            st.user_agent = Some(ua)
            st.dirty = true
          }
          CustomProp("allow_js", Bool(b)) => st.allow_js = b
          _ => ()
        }
      },
      unset_prop=fn(id, key) {
        guard states.get(id) is Some(st) else { return }
        match key {
          "width" => {
            st.prop_w = 0.0
            st.dirty = true
          }
          "height" => {
            st.prop_h = 0.0
            st.dirty = true
          }
          "src" | "url" => {
            st.pending_url = None
            st.url = ""
          }
          "html" => st.pending_html = None
          "base_url" => st.base_url = None
          "user_agent" => {
            st.user_agent = None
            st.wk.set_custom_user_agent(None)
          }
          "allow_js" => st.allow_js = true
          _ => ()
        }
      },
      set_frame=fn(id, _x, _y, w, h) {
        guard states.get(id) is Some(st) else { return }
        if st.layout_w != w || st.layout_h != h {
          st.layout_w = w
          st.layout_h = h
          st.dirty = true
        }
      },
      run_command=fn(id, name, arg) {
        guard states.get(id) is Some(st) else {
          return Err("webview node not found: \{id}")
        }
        match (name, arg) {
          ("load_url", Str(u)) =>
            match appkit_webview_load_url_now(st, u, true) {
              Ok(valid) => Ok(Str(valid))
              Err(msg) => Err(msg)
            }
          ("load_html", Str(html_str)) => {
            appkit_webview_load_html_now(st, html_str, true)
            Ok(Bool(true))
          }
          ("go_back", _) =>
            if st.wk.can_go_back() {
              ignore(st.wk.go_back())
              Ok(Bool(true))
            } else {
              Ok(Bool(false))
            }
          ("go_forward", _) =>
            if st.wk.can_go_forward() {
              ignore(st.wk.go_forward())
              Ok(Bool(true))
            } else {
              Ok(Bool(false))
            }
          ("reload", _) => {
            ignore(st.wk.reload())
            Ok(Bool(true))
          }
          ("stop_loading", _) => {
            st.wk.stop_loading()
            Ok(Bool(true))
          }
          ("eval_js", Str(script)) => {
            if !st.allow_js {
              return Err("javascript disabled")
            }
            st.wk.evaluate_java_script(script, fn(_res, err) {
              match states.get(id) {
                Some(live) =>
                  match live.emit {
                    Some(emit) =>
                      emit(Custom("eval_result", [Bool(err is None)]))
                    None => ()
                  }
                None => ()
              }
            })
            Ok(Bool(true))
          }
          ("post_message", Str(_msg)) => Ok(Bool(true))
          ("info", _) => {
            let (w, h) = @UiWebView.webview_effective_size(
              st.layout_w,
              st.layout_h,
              st.prop_w,
              st.prop_h,
            )
            let live_url = match st.wk.url() {
              Some(u) => u.absolute_string().unwrap_or(st.url)
              None => st.url
            }
            let effective_url = if live_url.is_empty() {
              st.url
            } else {
              live_url
            }
            let title = st.wk.title().unwrap_or("")
            Ok(
              Str(
                @UiWebView.webview_info_json(
                  "appkit-webkit",
                  st.id,
                  effective_url,
                  title,
                  st.wk.is_loading(),
                  st.wk.can_go_back(),
                  st.wk.can_go_forward(),
                  st.allow_js,
                  w,
                  h,
                ),
              ),
            )
          }
          _ => Err("unknown webview command: \{name}")
        }
      },
      destroy=fn(id) {
        match states.get(id) {
          Some(st) => {
            st.wk.stop_loading()
            st.wk.as_nsview().remove_from_superview()
            st.emit = None
            states.remove(id)
          }
          None => ()
        }
      },
    ),
  )

  ignore(
    session.add_after_flush_hook(fn() {
      for _, st in states {
        if st.dirty {
          appkit_webview_sync(st, true)
        }
      }
    }),
  )
  session.register_op_namespace(@UiWebView.WEBVIEW_OP_PREFIX, fn(
    name,
    _target,
    _arg,
  ) {
    match name {
      "webview:info" =>
        Ok(
          Str(
            @UiWebView.webview_plugin_info_json(
              "appkit-webkit",
              states.length(),
            ),
          ),
        )
      _ => Err("unknown webview op: \{name}")
    }
  })
  ignore(
    session.add_dispose_hook(fn() {
      for _, st in states {
        st.wk.stop_loading()
        st.wk.as_nsview().remove_from_superview()
        st.emit = None
      }
      states.clear()
    }),
  )
  registry
}
