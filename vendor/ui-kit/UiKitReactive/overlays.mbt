///|
/// Portable overlays, popovers, tooltips, menus, and stack dismissal (`holt/ui/components`)
/// delegating placement to `@UiKitBehaviors` over `@Ui.ViewNode[Msg, R]`.

///|
priv struct StackOverlayItem {
  id : String
  close_on_escape : Bool
  on_close : () -> Unit
}

///|
/// Component-layer `OverlayStackController` coordinating top-of-stack `Escape`
/// dismissal and `@fabric.ModalOutsidePressGuard` double-check outside-click
/// dismissal across stacked modals, popovers, and multi-level submenus.
pub struct OverlayStackController {
  priv entries : Array[StackOverlayItem]
  priv outside_guard : @fabric.ModalOutsidePressGuard
}

///|
/// Create an empty `OverlayStackController`.
pub fn OverlayStackController::new() -> OverlayStackController {
  { entries: [], outside_guard: @fabric.ModalOutsidePressGuard::new(), }
}

///|
/// Push (or promote to top) an open overlay `id` onto the stack.
pub fn OverlayStackController::push(
  self : OverlayStackController,
  id : String,
  close_on_escape~ : Bool = true,
  on_close~ : () -> Unit = fn() { () },
) -> Unit {
  self.entries.retain(fn(e) { e.id != id })
  self.entries.push({ id, close_on_escape, on_close, })
}

///|
/// Remove an overlay `id` from the stack.
pub fn OverlayStackController::remove(
  self : OverlayStackController,
  id : String,
) -> Unit {
  self.entries.retain(fn(e) { e.id != id })
}

///|
/// Return the current number of open overlays on the stack.
pub fn OverlayStackController::depth(self : OverlayStackController) -> Int32 {
  self.entries.length()
}

///|
/// Return the topmost open overlay ID, if any.
pub fn OverlayStackController::top_id(self : OverlayStackController) -> String? {
  let n = self.entries.length()
  if n == 0 {
    None
  } else {
    Some(self.entries[n - 1].id)
  }
}

///|
/// Return `true` if `id` is currently the topmost overlay on the stack.
pub fn OverlayStackController::is_top(
  self : OverlayStackController,
  id : String,
) -> Bool {
  self.top_id() == Some(id)
}

///|
/// Return `true` if `ModalOutsidePressGuard` is currently armed.
pub fn OverlayStackController::is_outside_press_armed(
  self : OverlayStackController,
) -> Bool {
  self.outside_guard.is_armed()
}

///|
/// Dismiss ONLY the topmost overlay on `Escape` (if `close_on_escape` is enabled),
/// disarming `ModalOutsidePressGuard` so lower overlays are unaffected.
pub fn OverlayStackController::handle_escape(
  self : OverlayStackController,
) -> Bool {
  let n = self.entries.length()
  if n == 0 {
    return false
  }
  let top = self.entries[n - 1]
  if !top.close_on_escape {
    return false
  }
  ignore(self.entries.pop())
  self.outside_guard.reset()
  (top.on_close)()
  true
}

///|
/// Record a pointer-down against `ModalOutsidePressGuard` for the topmost overlay.
pub fn OverlayStackController::on_pointer_down_outside(
  self : OverlayStackController,
  inside_top : Bool,
  window_x~ : Double = 0.0,
  window_y~ : Double = 0.0,
  ctrl_click~ : Bool = false,
) -> Unit {
  if self.entries.is_empty() {
    self.outside_guard.reset()
    return
  }
  self.outside_guard.on_pointer_down(
    inside_top,
    window_x~,
    window_y~,
    ctrl_click~,
  )
}

///|
/// Record a pointer-up against `ModalOutsidePressGuard`; dismisses ONLY the
/// topmost overlay if both down & up were outside with stationary window.
pub fn OverlayStackController::on_pointer_up_outside(
  self : OverlayStackController,
  inside_top : Bool,
  window_x~ : Double = 0.0,
  window_y~ : Double = 0.0,
) -> Bool {
  if self.entries.is_empty() {
    self.outside_guard.reset()
    return false
  }
  if self.outside_guard.on_pointer_up(inside_top, window_x~, window_y~) {
    match self.entries.pop() {
      Some(top) => {
        (top.on_close)()
        true
      }
      None => false
    }
  } else {
    false
  }
}

///|
/// Edge-flipping placement result for multi-level submenus.
#derive(Eq, Debug)
pub(all) struct SubmenuFlipResult {
  placement : OverlaySide
  x : Double
  y : Double
  flipped : Bool
  growth_origin_x : Double
}

///|
/// Compute multi-level submenu placement with viewport edge-flipping and
/// reversed animation growth origin (`0.0` when opening right, `1.0` when flipped left).
pub fn compute_submenu_flip(
  anchor : OverlayRect,
  submenu_w~ : Double,
  submenu_h~ : Double,
  viewport_w~ : Double,
  viewport_h~ : Double,
  preferred~ : OverlaySide = Right,
  offset~ : Double = 2.0,
  margin~ : Double = 8.0,
) -> SubmenuFlipResult {
  let right_x = anchor.x + anchor.width + offset
  let left_x = anchor.x - offset - submenu_w
  let fits_right = right_x + submenu_w <= viewport_w - margin
  let fits_left = left_x >= margin
  let (placement, raw_x, flipped) : (OverlaySide, Double, Bool) = match
    preferred {
    Left =>
      if fits_left || !fits_right {
        (Left, left_x, false)
      } else {
        (Right, right_x, true)
      }
    _ =>
      if fits_right || !fits_left {
        (Right, right_x, false)
      } else {
        (Left, left_x, true)
      }
  }
  let max_x = (viewport_w - margin - submenu_w).max(margin)
  let x = raw_x.clamp(min=margin, max=max_x)
  let max_y = (viewport_h - margin - submenu_h).max(margin)
  let y = anchor.y.clamp(min=margin, max=max_y)
  let growth_origin_x = match placement {
    Left => 1.0
    _ => 0.0
  }
  { placement, x, y, flipped, growth_origin_x, }
}

///|
pub using @UiKitBehaviors {
  type MenuEntry,
  menu_item,
  menu_separator,
  menu_submenu,
}

///|
fn[Msg, R] build_overlay_box(
  trigger : @Ui.ViewNode[Msg, R]?,
  panel : @Ui.ViewNode[Msg, R],
  placement : OverlaySide,
  align : OverlayAlign,
  offset : Double,
  on_close : () -> Unit,
  id : String,
) -> @Ui.ViewNode[Msg, R] {
  let pop = comp_with_identity(
      @Ui.ViewBuilder::make("ui:popover"),
      id + "-overlay",
      None,
      None,
    )
    .prop_bool("open", true)
    .prop_str("placement", placement.name())
    .prop_str("align", align.name())
    .prop_num("offset", offset)
    .on_ex("dismiss", fn(_) {
      on_close()
      None
    })
    .on_ex("keydown", fn(ev) {
      if ev.key() == "Escape" {
        on_close()
      }
      None
    })
    .children([panel])
  match trigger {
    Some(trig) => comp_col(children=[trig, pop])
    None => pop
  }
}

///|
pub fn[Msg, R] modal_dialog(
  open : @Reactive.Signal[Bool],
  title~ : String,
  body~ : () -> @Ui.ViewNode[Msg, R],
  on_close~ : (() -> Unit)? = None,
  stack~ : OverlayStackController? = None,
  id~ : String = "kit-modal",
) -> @Ui.ViewNode[Msg, R] {
  let close_cb = fn() {
    match stack {
      Some(st) => st.remove(id)
      None => ()
    }
    ignore(open.set(false))
    match on_close {
      Some(cb) => cb()
      None => ()
    }
  }
  reactive_show(
    fn() { open.get() },
    fn() {
      match stack {
        Some(st) => st.push(id, close_on_escape=true, on_close=close_cb)
        None => ()
      }
      let header_row = comp_row(
        class="w-full items-center justify-between gap-4",
        children=[
          comp_text(title, class="text-base font-bold text-foreground"),
          styled_button(
            "Close",
            size=Sm,
            variant=Ghost,
            on_click=Some(close_cb),
            id=id + "-close",
          ),
        ],
      )
      @UiKit.dialog(
        [header_row, body()],
        open=true,
        design=@UiKitSkinCore.default_design(),
        close_on_backdrop=true,
        on_dismiss_cb=close_cb,
        on_escape_cb=close_cb,
        backdrop_extra_class="fixed inset-0 z-50 w-full h-full items-center justify-center p-6",
        panel_testid=id,
        testid=id + "-backdrop",
      )
    },
    key="modal-" + id,
  )
}

///|
pub fn[Msg, R] toast_banner(
  visible : @Reactive.Signal[Bool],
  message~ : () -> String,
  tone~ : Tone = Info,
  id~ : String = "kit-toast",
) -> @Ui.ViewNode[Msg, R] {
  let box_cls = tone_surface_class(tone)
  let tid = if id.is_empty() { None } else { Some(id) }
  reactive_show(
    fn() { visible.get() },
    fn() {
      reactive_dyn(key="toast-body-" + id, fn() {
        @UiKit.toast(
          title=message(),
          design=@UiKitSkinCore.default_design(),
          action=styled_button(
            "Dismiss",
            size=Sm,
            variant=Ghost,
            on_click=Some(fn() { ignore(visible.set(false)) }),
            id=id + "-dismiss",
          ),
          title_extra_class="text-xs font-semibold",
          extra_class="w-auto max-w-none flex-row items-center justify-between gap-3 px-4 \{box_cls}",
          testid?=tid,
        )
      })
    },
    key="toast-" + id,
  )
}

///|
fn[Msg, R] render_menu_list(
  items : Array[MenuEntry],
  close_all : () -> Unit,
  prefix : String,
  preferred_dir~ : OverlaySide = Right,
  viewport_w~ : Double = 1024.0,
  viewport_h~ : Double = 768.0,
) -> @Ui.ViewNode[Msg, R] {
  let _aim = @UiKitBehaviors.MenuAimState::new()
  reactive_scoped(key="menu-list:" + prefix, fn() {
    let open_sub = owned_signal("")
    let rows : Array[@Ui.ViewNode[Msg, R]] = []
    for i in 0..<items.length() {
      match items[i] {
        Separator => rows.push(divider())
        Action(id~, label~, shortcut~, checked~, disabled~, on_select~) =>
          rows.push(
            comp_pressable(
              id="\{prefix}-\{id}",
              class=part_class("menu.item", extra="justify-between px-3 gap-4"),
              role="menuitem",
              disabled~,
              on_click=Some(fn() {
                close_all()
                on_select()
              }),
              children=[
                comp_row(class="items-center gap-2", children=[
                  comp_text(
                    if checked {
                      "✓"
                    } else {
                      " "
                    },
                    class="text-[12px] font-bold w-3 text-primary",
                  ),
                  comp_text(
                    label,
                    class=if disabled {
                      "text-[12px] text-muted-foreground"
                    } else {
                      "text-[12px] text-foreground"
                    },
                  ),
                ]),
                if shortcut != "" {
                  comp_text(
                    shortcut,
                    class="text-[12px] font-mono text-muted-foreground",
                  )
                } else {
                  @Ui.ViewNode::empty()
                },
              ],
            ),
          )
        Submenu(id~, label~, items=sub_items) => {
          let sub_id = id
          let flip_res = compute_submenu_flip(
            OverlayRect::new(viewport_w * 0.5, 0.0, 180.0, 32.0),
            submenu_w=180.0,
            submenu_h=160.0,
            viewport_w=if viewport_w > 0.0 { viewport_w } else { 1024.0 },
            viewport_h=if viewport_h > 0.0 { viewport_h } else { 768.0 },
            preferred=preferred_dir,
          )
          let sub_placement = flip_res.placement
          let trig = comp_pressable(
            id="\{prefix}-sub-\{sub_id}",
            class=part_class("menu.item", extra="justify-between px-3 gap-4"),
            role="menuitem",
            on_click=Some(fn() {
              let cur = open_sub.peek()
              ignore(open_sub.set(if cur == sub_id { "" } else { sub_id }))
            }),
            children=[
              comp_text("  " + label, class="text-[12px] text-foreground"),
              comp_text(
                match sub_placement {
                  Left => "◂"
                  _ => "▸"
                },
                class="text-[12px] text-muted-foreground",
              ),
            ],
          )
          rows.push(
            comp_col(children=[
              trig,
              reactive_show(
                fn() { open_sub.get() == sub_id },
                fn() {
                  build_overlay_box(
                    None,
                    render_menu_list(
                      sub_items,
                      close_all,
                      prefix + "-" + sub_id,
                      preferred_dir=sub_placement,
                      viewport_w~,
                      viewport_h~,
                    ),
                    sub_placement,
                    Start,
                    2.0,
                    fn() { ignore(open_sub.set("")) },
                    "\{prefix}-sub-ov-\{sub_id}",
                  )
                },
                key="sub-" + sub_id,
              ),
            ]),
          )
        }
      }
    }
    comp_col(
      class=part_class("menu.panel", extra="min-w-44"),
      role="menu",
      children=rows,
    )
  })
}

///|
pub fn[Msg, R] menu_popup(
  open : @Reactive.Signal[Bool],
  trigger~ : @Ui.ViewNode[Msg, R],
  items~ : Array[MenuEntry],
  placement~ : OverlaySide = Bottom,
  palette~ : @UiKitSkinCore.SemanticPalette? = None,
  id~ : String = "kit-menu",
) -> @Ui.ViewNode[Msg, R] {
  let _ = palette
  comp_col(children=[
    trigger,
    reactive_show(
      fn() { open.get() },
      fn() {
        build_overlay_box(
          None,
          render_menu_list(items, fn() { ignore(open.set(false)) }, id),
          placement,
          Start,
          4.0,
          fn() { ignore(open.set(false)) },
          id,
        )
      },
      key="menu-" + id,
    ),
  ])
}

///|
pub fn[Msg, R] context_menu(
  open : @Reactive.Signal[Bool],
  anchor_rect~ : () -> OverlayRect?,
  items~ : Array[MenuEntry],
  target~ : @Ui.ViewNode[Msg, R],
  palette~ : @UiKitSkinCore.SemanticPalette? = None,
  id~ : String = "kit-context-menu",
) -> @Ui.ViewNode[Msg, R] {
  let _ = palette
  let _ = anchor_rect
  comp_col(children=[
    target,
    reactive_show(
      fn() { open.get() },
      fn() {
        build_overlay_box(
          None,
          render_menu_list(items, fn() { ignore(open.set(false)) }, id),
          Bottom,
          Start,
          4.0,
          fn() { ignore(open.set(false)) },
          id,
        )
      },
      key="ctx-menu-" + id,
    ),
  ])
}
