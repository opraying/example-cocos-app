///|
/// Browser DOM `<iframe>` WebView plugin (`ui:custom:webview`) for `HostDom`.

///|
extern "js" fn dom_webview_init_el_js(el : @JsRuntime.Any) -> Unit =
  #|(el) => {
  #|  if (!el || !el.style) return;
  #|  el.style.border = "0";
  #|  if (typeof el.setAttribute === "function") {
  #|    el.setAttribute("data-webview-surface", "true");
  #|  }
  #|}

///|
extern "js" fn dom_webview_set_size_js(
  el : @JsRuntime.Any,
  w : Double,
  h : Double,
) -> Unit =
  #|(el, w, h) => {
  #|  if (!el || !el.style) return;
  #|  el.style.width = `${w}px`;
  #|  el.style.height = `${h}px`;
  #|}

///|
extern "js" fn dom_webview_set_src_js(
  el : @JsRuntime.Any,
  url : String,
) -> Unit =
  #|(el, url) => {
  #|  if (!el) return;
  #|  try { el.removeAttribute && el.removeAttribute("srcdoc"); } catch {}
  #|  el.src = url;
  #|  if (typeof el.setAttribute === "function") el.setAttribute("src", url);
  #|}

///|
extern "js" fn dom_webview_set_html_js(
  el : @JsRuntime.Any,
  html : String,
) -> Unit =
  #|(el, html) => {
  #|  if (!el) return;
  #|  el.srcdoc = html;
  #|  if (typeof el.setAttribute === "function") el.setAttribute("srcdoc", html);
  #|}

///|
extern "js" fn dom_webview_history_js(
  el : @JsRuntime.Any,
  delta : Int32,
) -> Bool =
  #|(el, delta) => {
  #|  try {
  #|    if (el && el.contentWindow && el.contentWindow.history && typeof el.contentWindow.history.go === "function") {
  #|      el.contentWindow.history.go(delta);
  #|      return true;
  #|    }
  #|  } catch {}
  #|  return false;
  #|}

///|
extern "js" fn dom_webview_reload_js(el : @JsRuntime.Any) -> Bool =
  #|(el) => {
  #|  try {
  #|    if (el && el.contentWindow && el.contentWindow.location && typeof el.contentWindow.location.reload === "function") {
  #|      el.contentWindow.location.reload();
  #|      return true;
  #|    }
  #|  } catch {}
  #|  return true;
  #|}

///|
extern "js" fn dom_webview_stop_js(el : @JsRuntime.Any) -> Unit =
  #|(el) => {
  #|  try {
  #|    if (el && el.contentWindow && typeof el.contentWindow.stop === "function") {
  #|      el.contentWindow.stop();
  #|    }
  #|  } catch {}
  #|}

///|
extern "js" fn dom_webview_post_msg_js(
  el : @JsRuntime.Any,
  data : String,
) -> Unit =
  #|(el, data) => {
  #|  try {
  #|    if (el && el.contentWindow && typeof el.contentWindow.postMessage === "function") {
  #|      el.contentWindow.postMessage(data, "*");
  #|    }
  #|  } catch {}
  #|}

///|
extern "js" fn dom_webview_eval_js(
  el : @JsRuntime.Any,
  script : String,
) -> Unit =
  #|(el, script) => {
  #|  try {
  #|    if (el && el.contentWindow && typeof el.contentWindow.eval === "function") {
  #|      el.contentWindow.eval(script);
  #|    }
  #|  } catch {}
  #|}

///|
priv struct DomWebViewState {
  id : Int32
  el : @Dom.Element
  mut url : String
  mut base_url : String?
  mut pending_url : String?
  mut pending_html : String?
  mut allow_js : Bool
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
fn dom_webview_push_history(st : DomWebViewState, url : String) -> Unit {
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
fn dom_webview_load_url_now(
  st : DomWebViewState,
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
      dom_webview_set_src_js(st.el.as_any(), valid)
      st.url = valid
      dom_webview_push_history(st, valid)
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
fn dom_webview_load_html_now(
  st : DomWebViewState,
  html : String,
  emit_events : Bool,
) -> Unit {
  dom_webview_set_html_js(st.el.as_any(), html)
  st.url = st.base_url.unwrap_or("about:blank")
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
fn dom_webview_sync(st : DomWebViewState, emit_events : Bool) -> Unit {
  st.dirty = false
  let (w, h) = @UiWebView.webview_effective_size(
    st.layout_w,
    st.layout_h,
    st.prop_w,
    st.prop_h,
  )
  if w > 0.0 && h > 0.0 {
    dom_webview_set_size_js(st.el.as_any(), w, h)
    if emit_events && !st.ready_emitted {
      st.ready_emitted = true
      match st.emit {
        Some(emit) => emit(Custom("ready", [Num(w), Num(h)]))
        None => ()
      }
    }
  }
  match st.pending_url {
    Some(u) => {
      st.pending_url = None
      ignore(dom_webview_load_url_now(st, u, emit_events))
    }
    None =>
      match st.pending_html {
        Some(h_str) => {
          st.pending_html = None
          dom_webview_load_html_now(st, h_str, emit_events)
        }
        None => ()
      }
  }
}

///|
/// Register the HTML `<iframe>` WebView plugin (`ui:custom:webview`) on `session`
/// backed by `surface`.
pub fn register_webview_view(
  surface : DomNativeSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  let states : Map[Int32, DomWebViewState] = Map([])
  session.define_view(
    @UiWebView.WEBVIEW_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let el = create_el_or_abort(surface.doc, "iframe")
        let id = surface.register_view(el)
        dom_webview_init_el_js(el.as_any())
        states[id] = {
          id,
          el,
          url: "",
          base_url: None,
          pending_url: None,
          pending_html: None,
          allow_js: true,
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
            match dom_webview_load_url_now(st, u, true) {
              Ok(valid) => Ok(Str(valid))
              Err(msg) => Err(msg)
            }
          ("load_html", Str(html_str)) => {
            dom_webview_load_html_now(st, html_str, true)
            Ok(Bool(true))
          }
          ("go_back", _) =>
            if st.hist_idx > 0 {
              st.hist_idx -= 1
              st.url = st.history[st.hist_idx]
              ignore(dom_webview_history_js(st.el.as_any(), -1))
              dom_webview_set_src_js(st.el.as_any(), st.url)
              Ok(Bool(true))
            } else {
              Ok(Bool(false))
            }
          ("go_forward", _) =>
            if st.hist_idx >= 0 && st.hist_idx + 1 < st.history.length() {
              st.hist_idx += 1
              st.url = st.history[st.hist_idx]
              ignore(dom_webview_history_js(st.el.as_any(), 1))
              dom_webview_set_src_js(st.el.as_any(), st.url)
              Ok(Bool(true))
            } else {
              Ok(Bool(false))
            }
          ("reload", _) => {
            ignore(dom_webview_reload_js(st.el.as_any()))
            Ok(Bool(true))
          }
          ("stop_loading", _) => {
            dom_webview_stop_js(st.el.as_any())
            Ok(Bool(true))
          }
          ("eval_js", Str(script)) => {
            if !st.allow_js {
              return Err("javascript disabled")
            }
            dom_webview_eval_js(st.el.as_any(), script)
            match st.emit {
              Some(emit) => emit(Custom("eval_result", [Bool(true)]))
              None => ()
            }
            Ok(Bool(true))
          }
          ("post_message", Str(msg)) => {
            dom_webview_post_msg_js(st.el.as_any(), msg)
            Ok(Bool(true))
          }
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
                  "dom-iframe",
                  st.id,
                  st.url,
                  "",
                  false,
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
      destroy=fn(id) {
        match states.get(id) {
          Some(st) => {
            dom_webview_stop_js(st.el.as_any())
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
          dom_webview_sync(st, true)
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
            @UiWebView.webview_plugin_info_json("dom-iframe", states.length()),
          ),
        )
      _ => Err("unknown webview op: \{name}")
    }
  })
  ignore(
    session.add_dispose_hook(fn() {
      for _, st in states {
        dom_webview_stop_js(st.el.as_any())
        st.emit = None
      }
      states.clear()
    }),
  )
}
