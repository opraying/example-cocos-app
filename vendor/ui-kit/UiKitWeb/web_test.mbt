///|
fn find_tags(node : @Ui.ViewNode[Unit, @Ui.NoEnv], out : Array[String]) -> Unit {
  fn walk(n : @Ui.VNode[Unit]) -> Unit {
    match n {
      Empty | Text(_) | DynText(_) => ()
      Element(tag~, children~, ..) => {
        out.push(tag)
        for c in children {
          walk(c)
        }
      }
      Fragment(children) =>
        for c in children {
          walk(c)
        }
      Child(_) => ()
      BoundPlace(fallback~, ..) =>
        match fallback {
          Some(f) => walk(f)
          None => ()
        }
      ClientOnly(fallback~, ..) => walk(fallback)
    }
  }
  walk(node.to_vnode())
}

///|
test "UiKitWeb breadcrumb_strip and nav_link emit NativeKind::Link tags" {
  let node : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitWeb.breadcrumb_strip(
    [("Home", fn() { () }), ("Docs", fn() { () })],
    hrefs=["/", "/docs"],
    testid="crumbs",
  )
  let tags : Array[String] = []
  find_tags(node, tags)
  assert_true(tags.contains(@UiHostCore.NativeKind::Link.tag()))
  let nav : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitWeb.nav_link(
    "Guide",
    href="/guide",
    active=true,
    testid="nav-guide",
  )
  let nav_tags : Array[String] = []
  find_tags(nav, nav_tags)
  assert_true(nav_tags.contains(@UiHostCore.NativeKind::Link.tag()))
  let bar : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitWeb.browser_nav_bar("App", links=[
    nav,
  ])
  ignore(bar)

  let no_href_crumbs : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKitWeb.breadcrumb_strip(
    [("Workspace", fn() { () }), ("Settings", fn() { () })],
    testid="btn-crumbs",
  )
  let btn_tags : Array[String] = []
  find_tags(no_href_crumbs, btn_tags)
  assert_false(btn_tags.contains(@UiHostCore.NativeKind::Link.tag()))
  assert_true(btn_tags.contains(@UiHostCore.NativeKind::Button.tag()))
}
