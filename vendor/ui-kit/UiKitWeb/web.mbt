///|
/// Web-idiomatic components (`opraying/ui-kit/web`).

///|
pub fn is_available(platform_id : String) -> Bool {
  platform_id == "web" || platform_id == "browser"
}

///|
fn effective_testid(testid : String?, id : String) -> String? {
  match testid {
    Some(t) if !t.is_empty() => Some(t)
    _ => if !id.is_empty() { Some(id) } else { None }
  }
}

///|
/// Top browser navigation bar.
pub fn[Msg, R] browser_nav_bar(
  brand : String,
  links~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  actions~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.hstack(
    height=52.0,
    spacing=16.0,
    align=Center,
    justify=SpaceBetween,
    class="w-full h-[52px] px-4 bg-surface border-b border-line",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.hstack(spacing=16.0, align=Center, [
        @UiKitSystem.label(brand, class="text-sm font-bold text-label"),
        @UiKitSystem.hstack(spacing=8.0, align=Center, links),
      ]),
      @UiKitSystem.hstack(spacing=8.0, align=Center, actions),
    ],
  )
}

///|
/// Centered max-width responsive container.
pub fn[Msg, R] responsive_container(
  max_w~ : Double = 960.0,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.vstack(
    max_width=max_w,
    spacing=12.0,
    class="w-full mx-auto px-4 gap-3",
    key?,
    testid?=effective_testid(testid, id),
    children,
  )
}

///|
/// Semantic navigation link (`NativeKind::Link` -> `<a>`) for browser bars and menus.
pub fn[Msg, R] nav_link(
  label : String,
  href~ : String,
  on_press? : Msg,
  active~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let cls = if active {
    "px-2 py-1 rounded-[4px] text-xs font-bold text-label bg-selection"
  } else {
    "px-2 py-1 rounded-[4px] text-xs text-muted hover:text-label hover:bg-hover"
  }
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Link.tag())
    .attr("href", href)
    .attr("class", cls)
    .prop_str("class", cls)
  if active {
    b = b.attr("aria-current", "page")
  }
  match key {
    Some(k) => b = b.key(k)
    None => ()
  }
  match effective_testid(testid, id) {
    Some(t) => b = b.attr("data-testid", t)
    None => ()
  }
  match on_press {
    Some(msg) => b = b.on_ex("click", fn(_) { Some(msg) })
    None => ()
  }
  b.children([@UiKitSystem.label(label)])
}

///|
/// Web breadcrumb navigation strip.
pub fn[Msg, R] breadcrumb_strip(
  items : ArrayView[(String, () -> Unit)],
  hrefs? : ArrayView[String],
  on_navigate? : (String) -> Msg,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let children : Array[@Ui.ViewNode[Msg, R]] = []
  for i in 0..<items.length() {
    let (label, cb) = items[i]
    if i > 0 {
      children.push(@UiKitSystem.label("/", class="text-xs text-muted"))
    }
    let last = i == items.length() - 1
    let has_href = match hrefs {
      Some(hs) if i < hs.length() && !hs[i].is_empty() && hs[i] != "#" => true
      _ => false
    }
    let mut b = if has_href {
      let href = match hrefs {
        Some(hs) => hs[i]
        None => "/"
      }
      @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Link.tag())
      .attr("href", href)
      .attr("class", "px-1.5 py-0.5 rounded-[4px] hover:bg-hover")
      .prop_str("class", "px-1.5 py-0.5 rounded-[4px] hover:bg-hover")
    } else {
      @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Button.tag())
      .attr("type", "button")
      .attr(
        "class", "px-1.5 py-0.5 rounded-[4px] hover:bg-hover border-0 bg-transparent cursor-pointer",
      )
      .prop_str(
        "class", "px-1.5 py-0.5 rounded-[4px] hover:bg-hover border-0 bg-transparent cursor-pointer",
      )
    }
    b = b.on_ex("click", fn(_) {
      cb()
      match on_navigate {
        Some(f) => Some(f(label))
        None => None
      }
    })
    if last {
      b = b.attr("aria-current", "page")
    }
    b = b.key("crumb-\{i}")
    children.push(
      b.children([
        @UiKitSystem.label(
          label,
          class=if last {
            "text-xs font-bold text-label"
          } else {
            "text-xs text-muted"
          },
        ),
      ]),
    )
  }
  @UiKitSystem.hstack(
    wrap=Wrap,
    spacing=4.0,
    align=Center,
    class="flex-row flex-wrap items-center gap-1",
    key?,
    testid?=effective_testid(testid, id),
    children,
  )
}

///|
/// Full-width bottom web footer bar.
pub fn[Msg, R] sticky_footer_bar(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.hstack(
    height=44.0,
    spacing=16.0,
    align=Center,
    justify=SpaceBetween,
    class="w-full h-[44px] px-4 bg-surface border-t border-line",
    key?,
    testid?=effective_testid(testid, id),
    children,
  )
}
