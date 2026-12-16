///|
/// Headless in-memory WebView plugin (`ui:custom:webview`) for `MockNativeHost`
/// (`native+js`).

///|
priv struct MockWebViewState {
  id : Int32
  mut url : String
  mut title : String
  mut base_url : String?
  mut pending_url : String?
  mut pending_html : String?
  mut allow_js : Bool
  mut loading : Bool
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut dirty : Bool
  mut ready_emitted : Bool
  history : Array[String]
  mut hist_idx : Int32
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
fn mock_webview_push_history(st : MockWebViewState, url : String) -> Unit {
  if st.hist_idx + 1 < st.history.length() {
    let kept : Array[String] = []
    for i = 0; i <= st.hist_idx; i = i + 1 {
      kept.push(st.history[i])
    }
    st.history.clear()
    for item in kept {
      st.history.push(item)
    }
  }
  st.history.push(url)
  st.hist_idx = st.history.length() - 1
}

///|
fn mock_webview_load_url(
  st : MockWebViewState,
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
    Ok(valid) => {
      st.url = valid
      st.loading = false
      mock_webview_push_history(st, valid)
      if emit_events {
        match st.emit {
          Some(emit) => {
            emit(Custom("load_start", [Str(valid)]))
            emit(Custom("load_finish", [Str(valid)]))
          }
          None => ()
        }
      }
      Ok(valid)
    }
  }
}

///|
fn mock_webview_load_html(
  st : MockWebViewState,
  _html : String,
  emit_events : Bool,
) -> Unit {
  st.url = st.base_url.unwrap_or("about:blank")
  st.loading = false
  if emit_events {
    match st.emit {
      Some(emit) => {
        emit(Custom("load_start", [Str(st.url)]))
        emit(Custom("load_finish", [Str(st.url)]))
      }
      None => ()
    }
  }
}

///|
fn mock_webview_sync(st : MockWebViewState, emit_events : Bool) -> Unit {
  st.dirty = false
  let (w, h) = @UiWebView.webview_effective_size(
    st.layout_w,
    st.layout_h,
    st.prop_w,
    st.prop_h,
  )
  if w > 0.0 && h > 0.0 && emit_events && !st.ready_emitted {
    st.ready_emitted = true
    match st.emit {
      Some(emit) => emit(Custom("ready", [Num(w), Num(h)]))
      None => ()
    }
  }
  match st.pending_url {
    Some(u) => {
      st.pending_url = None
      ignore(mock_webview_load_url(st, u, emit_events))
    }
    None =>
      match st.pending_html {
        Some(h_str) => {
          st.pending_html = None
          mock_webview_load_html(st, h_str, emit_events)
        }
        None => ()
      }
  }
}

///|
/// Register the headless testing WebView plugin (`ui:custom:webview`) on
/// `session` backed by `host`.
pub fn register_webview_view(
  host : MockNativeHost,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  let states : Map[Int32, MockWebViewState] = Map([])
  session.define_view(
    @UiWebView.WEBVIEW_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let id = host.alloc_custom_node(@UiWebView.WEBVIEW_VIEW_NAME)
        states[id] = {
          id,
          url: "",
          title: "",
          base_url: None,
          pending_url: None,
          pending_html: None,
          allow_js: true,
          loading: false,
          prop_w: 0.0,
          prop_h: 0.0,
          layout_w: 0.0,
          layout_h: 0.0,
          dirty: false,
          ready_emitted: false,
          history: [],
          hist_idx: -1,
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
          CustomProp("title", Str(t)) => st.title = t
          CustomProp("base_url", Str(b)) => st.base_url = Some(b)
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
          "title" => st.title = ""
          "base_url" => st.base_url = None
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
            match mock_webview_load_url(st, u, true) {
              Ok(valid) => Ok(Str(valid))
              Err(msg) => Err(msg)
            }
          ("load_html", Str(html_str)) => {
            mock_webview_load_html(st, html_str, true)
            Ok(Bool(true))
          }
          ("go_back", _) =>
            if st.hist_idx > 0 {
              st.hist_idx -= 1
              st.url = st.history[st.hist_idx]
              Ok(Bool(true))
            } else {
              Ok(Bool(false))
            }
          ("go_forward", _) =>
            if st.hist_idx >= 0 && st.hist_idx + 1 < st.history.length() {
              st.hist_idx += 1
              st.url = st.history[st.hist_idx]
              Ok(Bool(true))
            } else {
              Ok(Bool(false))
            }
          ("reload", _) => {
            match st.emit {
              Some(emit) => {
                emit(Custom("load_start", [Str(st.url)]))
                emit(Custom("load_finish", [Str(st.url)]))
              }
              None => ()
            }
            Ok(Bool(true))
          }
          ("stop_loading", _) => {
            st.loading = false
            Ok(Bool(true))
          }
          ("eval_js", Str(script)) => {
            if !st.allow_js {
              return Err("javascript disabled")
            }
            match st.emit {
              Some(emit) =>
                emit(Custom("eval_result", [Bool(true), Str(script)]))
              None => ()
            }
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
            Ok(
              Str(
                @UiWebView.webview_info_json(
                  "testing-webview",
                  st.id,
                  st.url,
                  st.title,
                  st.loading,
                  st.hist_idx > 0,
                  st.hist_idx >= 0 && st.hist_idx + 1 < st.history.length(),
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
      destroy=fn(id) { states.remove(id) },
    ),
  )
  ignore(
    session.add_after_flush_hook(fn() {
      for _, st in states {
        if st.dirty {
          mock_webview_sync(st, true)
        }
      }
    }),
  )
  session.register_op_namespace(@UiWebView.WEBVIEW_OP_PREFIX, fn(
    name,
    _t,
    _arg,
  ) {
    match name {
      "webview:info" =>
        Ok(
          Str(
            @UiWebView.webview_plugin_info_json(
              "testing-webview",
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
        st.emit = None
      }
      states.clear()
    }),
  )
}
