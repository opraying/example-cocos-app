///|
/// Portable semantic buttons, badges, chips, and avatars (`holt/ui/components`)
/// delegating rendering directly to `@UiKit` + `@UiKitSkinCore` over `@Ui.ViewNode[Msg, R]`.

///|
#derive(Eq)
pub(all) enum ButtonVariant {
  Primary
  Secondary
  Outline
  Ghost
  Destructive
}

///|
#derive(Eq)
pub(all) enum ButtonSize {
  Sm
  Md
  Lg
}

///|
fn variant_part_key(variant : ButtonVariant) -> String {
  match variant {
    Primary => "primary"
    Secondary => "secondary"
    Outline => "outline"
    Ghost => "ghost"
    Destructive => "danger"
  }
}

///|
fn size_part_key(size : ButtonSize) -> String {
  match size {
    Sm => "sm"
    Md => "md"
    Lg => "lg"
  }
}

///|
fn[Msg, R] styled_button(
  label : String,
  variant~ : ButtonVariant = Primary,
  size~ : ButtonSize = Md,
  disabled~ : Bool = false,
  on_click~ : (() -> Unit)? = None,
  on_press? : Msg,
  class~ : String = "",
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let vkey = variant_part_key(variant)
  let skey = size_part_key(size)
  let extra = if disabled && !class.is_empty() {
    "opacity-40 \{class}"
  } else if disabled {
    "opacity-40"
  } else {
    class
  }
  let tid = if id.is_empty() { None } else { Some(id) }
  let press_msg = if disabled { None } else { on_press }
  let press_cb = if disabled { None } else { on_click }
  @UiKit.button(
    label,
    design=@UiKitSkinCore.default_design(),
    variant=vkey,
    size=skey,
    disabled~,
    on_press?=press_msg,
    on_press_cb?=press_cb,
    extra_class=extra,
    testid?=tid,
  )
}
