///|
/// Styled edge sheet / drawer (`sheet_panel`) and high-risk confirmation dialog
/// (`alert_dialog`) components (`holt/ui/components`).

///|
#derive(Eq, Debug)
pub(all) enum SheetSide {
  Left
  Right
  Bottom
}

///|
fn sheet_backdrop_layout(side : SheetSide) -> String {
  match side {
    Left =>
      "fixed inset-0 z-50 w-full h-full flex-row items-stretch justify-start"
    Right =>
      "fixed inset-0 z-50 w-full h-full flex-row items-stretch justify-end"
    Bottom =>
      "fixed inset-0 z-50 w-full h-full flex-col items-stretch justify-end"
  }
}

///|
fn sheet_panel_layout(side : SheetSide) -> String {
  match side {
    Left =>
      "w-[320px] max-w-full h-full p-5 gap-4 bg-card border-r border-border shadow-lg"
    Right =>
      "w-[320px] max-w-full h-full p-5 gap-4 bg-card border-l border-border shadow-lg"
    Bottom =>
      "w-full min-h-[220px] max-h-[420px] p-5 gap-4 bg-card border-t border-border rounded-t-[14px] shadow-lg"
  }
}

///|
/// Edge drawer / sheet supporting `Left`, `Right`, and `Bottom` placement with
/// backdrop dismiss and optional `OverlayStackController` coordination.
pub fn[Msg, R] sheet_panel(
  open : @Reactive.Signal[Bool],
  title~ : String = "",
  side~ : SheetSide = Right,
  body~ : () -> @Ui.ViewNode[Msg, R],
  close_on_backdrop~ : Bool = true,
  on_close~ : (() -> Unit)? = None,
  stack~ : OverlayStackController? = None,
  id~ : String = "kit-sheet",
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
      let header_children : Array[@Ui.ViewNode[Msg, R]] = []
      if title != "" {
        header_children.push(
          comp_text(title, class="text-base font-bold text-foreground"),
        )
      }
      header_children.push(
        styled_button(
          "Close",
          size=Sm,
          variant=Ghost,
          on_click=Some(close_cb),
          id=id + "-close",
        ),
      )
      let side_name = match side {
        Left => "left"
        Right => "right"
        Bottom => "bottom"
      }
      @UiKit.sheet(
        [
          comp_row(
            class="w-full items-center justify-between gap-4",
            children=header_children,
          ),
          body(),
        ],
        open=true,
        side=side_name,
        design=@UiKitSkinCore.default_design(),
        close_on_backdrop~,
        on_dismiss_cb=close_cb,
        extra_class=sheet_panel_layout(side),
        backdrop_extra_class=sheet_backdrop_layout(side),
        panel_testid=id,
        testid=id + "-backdrop",
      )
    },
    key="sheet-" + id,
  )
}
