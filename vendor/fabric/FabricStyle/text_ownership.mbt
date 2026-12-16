///|
/// Exact CSS cascade ownership bitmask (`OWN_TEXT_*`) for typography utilities,
/// re-exported from `opraying/tailwind/Tailwind` and integrated into single-pass
/// `StyleEngine::resolve` (`ResolvedNodeStyle.own_text_mask`).

///|
/// Typography cascade ownership bit: explicit text color.
pub const OWN_TEXT_COLOR : Int32 = @Tailwind.OWN_TEXT_COLOR

///|
/// Typography cascade ownership bit: explicit font size.
pub const OWN_TEXT_FONT_SIZE : Int32 = @Tailwind.OWN_TEXT_FONT_SIZE

///|
/// Typography cascade ownership bit: explicit font weight.
pub const OWN_TEXT_FONT_WEIGHT : Int32 = @Tailwind.OWN_TEXT_FONT_WEIGHT

///|
/// Typography cascade ownership bit: explicit font family.
pub const OWN_TEXT_FONT_FAMILY : Int32 = @Tailwind.OWN_TEXT_FONT_FAMILY

///|
/// Typography cascade ownership bit: explicit italic / non-italic.
pub const OWN_TEXT_ITALIC : Int32 = @Tailwind.OWN_TEXT_ITALIC

///|
/// Typography cascade ownership bit: explicit line height.
pub const OWN_TEXT_LINE_HEIGHT : Int32 = @Tailwind.OWN_TEXT_LINE_HEIGHT

///|
/// Typography cascade ownership bit: explicit letter spacing.
pub const OWN_TEXT_LETTER_SPACING : Int32 = @Tailwind.OWN_TEXT_LETTER_SPACING

///|
/// Typography cascade ownership bit: explicit text alignment.
pub const OWN_TEXT_ALIGN : Int32 = @Tailwind.OWN_TEXT_ALIGN

///|
/// Typography cascade ownership bit: explicit line clamp / truncate.
pub const OWN_TEXT_MAX_LINES : Int32 = @Tailwind.OWN_TEXT_MAX_LINES

///|
/// Typography cascade ownership bit: explicit text decoration.
pub const OWN_TEXT_DECORATION : Int32 = @Tailwind.OWN_TEXT_DECORATION

///|
/// Action code for `@FabricKernel.style_own_bit_present`:
/// `Override` = 1 (set), `Unset` = 2 (restore fallback), `Unchanged` = 0.
fn[T] own_bit_action(p : PropOverride[T]) -> Int32 {
  match p {
    Override(_) => 1
    Unset => 2
    Unchanged => 0
  }
}

///|
/// Apply one ownership bit through the verified presence kernel, then
/// materialize the resulting presence back into the `Int32` mask.
fn own_bit_apply(
  mask : Int32,
  bit : Int32,
  action : Int32,
  fallback_mask : Int32,
) -> Int32 {
  let present = (mask & bit) != 0
  let fallback_present = (fallback_mask & bit) != 0
  if @FabricKernel.style_own_bit_present(present, action, fallback_present) {
    mask | bit
  } else {
    mask & bit.lnot()
  }
}

///|
fn apply_patch_own_text_mask(
  mask : Int32,
  patch : StylePatch,
  fallback_mask : Int32,
) -> Int32 {
  let m = own_bit_apply(
    mask,
    OWN_TEXT_COLOR,
    own_bit_action(patch.text_color),
    fallback_mask,
  )
  let m = own_bit_apply(
    m,
    OWN_TEXT_FONT_SIZE,
    own_bit_action(patch.font_size),
    fallback_mask,
  )
  let m = own_bit_apply(
    m,
    OWN_TEXT_FONT_WEIGHT,
    own_bit_action(patch.font_weight),
    fallback_mask,
  )
  let m = own_bit_apply(
    m,
    OWN_TEXT_FONT_FAMILY,
    own_bit_action(patch.font_family),
    fallback_mask,
  )
  let m = own_bit_apply(
    m,
    OWN_TEXT_ITALIC,
    own_bit_action(patch.italic),
    fallback_mask,
  )
  own_bit_apply(
    m,
    OWN_TEXT_DECORATION,
    own_bit_action(patch.text_decoration),
    fallback_mask,
  )
}

///|
/// Return the exact CSS cascade ownership bitmask (`OWN_TEXT_*`) of typography
/// properties explicitly declared by `class_str` under `inherited`, `states`,
/// and `position`, including single-pass `window-inactive:*` handling.
pub fn StyleEngine::own_text_mask(
  self : StyleEngine,
  class_str : StringView,
  inherited~ : InheritedContext = get_default_inherited_context(),
  states~ : UInt32 = 0U,
  position~ : UInt32 = 0U,
) -> Int32 {
  if class_str.is_empty() {
    return 0
  }
  let effective_states = mask_states_for_disabled(states)
  let effective_window_active = inherited.window_active &&
    (states & STATE_WINDOW_INACTIVE) == 0U
  let tw_states = (effective_states & STATE_WINDOW_INACTIVE.lnot()) |
    (if effective_window_active { 0U } else { STATE_WINDOW_INACTIVE })
  let tw_ctx : @Tailwind.TwContext = {
    ..get_default_tw_context(),
    dark: inherited.dark,
    window_width: inherited.viewport_w,
    window_height: inherited.viewport_h,
    container_width: inherited.container_w,
    rtl: inherited.rtl,
    reduce_motion: inherited.reduce_motion,
    states: tw_states,
    position,
    current_color: inherited.text_color.to_u32(),
    safe_area: inherited.safe_area,
  }
  self.parse_entry(class_str).compiled.own_text_mask(tw_ctx)
}
