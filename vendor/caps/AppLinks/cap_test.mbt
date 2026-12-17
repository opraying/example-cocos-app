///|
fn al_call(
  m : @cap_mount.MountedCap[@app_links.AppLinksSession],
  op : String,
) -> String {
  match m.dispatch(op, []) {
    Ok(Str(s)) => s
    Ok(Null) => "null"
    Ok(_) => "other"
    Err(e) => e.to_string()
  }
}

///|
test "appLinks table: launch URL, buffered URLs, appUrl and pollEvents" {
  let links = @app_links.DeepLinkHost::new(initial_url=Some("app://launch"))
  let mount = @app_links.app_links_cap_mount(links)
  assert_true(mount.eager)
  let m = mount.instance()
  // The launch URL waits in the host's startup buffer until the session attaches.
  assert_eq(links.unheard_count(), 1)
  assert_eq(al_call(m, "appUrl"), "app://launch")
  assert_eq(links.unheard_count(), 0)
  links.push_url("app://next")
  assert_eq(al_call(m, "appUrl"), "app://next")
  inspect(
    al_call(m, "pollEvents"),
    content=(
      #|[{"url":"app://launch"},{"url":"app://next"}]
    ),
  )
  assert_eq(al_call(m, "pollEvents"), "[]")
  let none = @app_links.app_links_cap_mount(@app_links.DeepLinkHost::new()).instance()
  assert_eq(al_call(none, "appUrl"), "null")
}

///|
test "appLinks events, reload keeps URLs opened meanwhile, close detaches" {
  let links = @app_links.DeepLinkHost::new()
  let m = @app_links.app_links_cap_mount(links).instance()
  ignore(m.host())
  links.push_url("app://a")
  assert_true(m.has_pending())
  let ev = m.pump()
  assert_eq(ev.length(), 1)
  assert_eq(ev[0].channel, "deep_link")
  assert_eq(
    @app_links.app_links_cap_table().check_payload("deep_link", ev[0].payload),
    Ok(()),
  )
  m.reload()
  assert_false(m.host().is_attached())
  links.push_url("app://during-reload")
  assert_eq(links.unheard_count(), 1)
  assert_true(m.has_pending())
  let replayed = m.pump()
  assert_eq(links.unheard_count(), 0)
  inspect(
    replayed.map(fn(e) { e.payload.stringify() }).join("|"),
    content=(
      #|{"url":"app://during-reload"}
    ),
  )
  m.close()
  links.push_url("app://after-close")
  assert_eq(links.unheard_count(), 1)
}

///|
test "appLinks d.ts" {
  inspect(
    @app_links.app_links_cap_table().to_dts(),
    content=(
      #|// Generated from the `appLinks` CapTable (opraying/caps). Do not edit.
      #|
      #|/** Deep links opened in the app (OS URL handler, launch arguments). */
      #|export declare namespace appLinks {
      #|  /** A URL was opened in the app. */
      #|  interface DeepLinkEvent {
      #|    url: string;
      #|  }
      #|
      #|  /** The latest opened URL (the launch URL until another one is opened), or `null`. */
      #|  function appUrl(): string | null;
      #|  /** Listen for opened URLs; the ones opened before the first listener (launch URL included) are delivered to it. Returns the unsubscribe function. */
      #|  function onDeepLinkEvent(cb: (event: DeepLinkEvent) => void): () => void;
      #|}
      #|
    ),
  )
}
