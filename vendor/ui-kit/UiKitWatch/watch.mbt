///|
/// Cross-watch compact components shared by watchOS and Wear OS (`opraying/ui-kit/UiKitWatch`).

///|
pub fn is_available(
  platform_id : String,
  form_factor_wire~ : String = "",
) -> Bool {
  platform_id == "watchos" || form_factor_wire == "watch"
}

///|
pub fn is_watch_form_factor(
  platform_id : String,
  form_factor_wire : String,
) -> Bool {
  platform_id == "watchos" || form_factor_wire == "watch"
}

///|
fn effective_testid(testid : String?, id : String) -> String? {
  match testid {
    Some(t) if !t.is_empty() => Some(t)
    _ => if !id.is_empty() { Some(id) } else { None }
  }
}

///|
/// Compact circular-safe vertical watch stack.
pub fn[Msg, R] watch_face_stack(
  title : String,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let body : Array[@Ui.ViewNode[Msg, R]] = [
    @UiKitSystem.label(title, class="text-xs font-bold text-accent"),
  ]
  for c in children {
    body.push(c)
  }
  @UiKitSystem.vstack(
    spacing=6.0,
    align=Center,
    class="w-full p-2.5 rounded-[16px] bg-surface border border-line gap-1.5 items-center",
    key?,
    testid?=effective_testid(testid, id),
    body,
  )
}

///|
/// Compact complication pill badge.
pub fn[Msg, R] complication_badge(
  label : String,
  value : String,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.vstack(
    spacing=2.0,
    align=Center,
    class="px-2.5 py-1.5 rounded-[12px] bg-elevated border border-line items-center gap-0.5",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.label(value, class="text-sm font-bold text-label"),
      @UiKitSystem.label(label, class="text-xs text-muted"),
    ],
  )
}

///|
/// Cross-watch rotary / Digital Crown value focus box.
pub fn[Msg, R] rotary_crown_picker(
  label : String,
  value_text : String,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.vstack(
    spacing=2.0,
    align=Center,
    class="w-full px-3 py-2 rounded-[14px] bg-elevated border border-accent items-center gap-0.5",
    key?,
    testid?=effective_testid(testid, id),
    [
      @UiKitSystem.label(label, class="text-xs text-muted"),
      @UiKitSystem.label(
        value_text,
        class="text-base font-mono font-bold text-accent",
      ),
    ],
  )
}

///|
/// watchOS-compatible alias of `rotary_crown_picker`.
pub fn[Msg, R] digital_crown_picker(
  label : String,
  value_text : String,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  rotary_crown_picker(label, value_text, key?, testid?, id~)
}

///|
/// Compact Smart Stack / Wear Tile glance summary card.
pub fn[Msg, R] glance_card(
  title : String,
  value : String,
  detail~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let children : Array[@Ui.ViewNode[Msg, R]] = [
    @UiKitSystem.label(title, class="text-xs font-semibold text-muted"),
    @UiKitSystem.label(value, class="text-base font-bold text-label"),
  ]
  if !detail.is_empty() {
    children.push(@UiKitSystem.label(detail, class="text-xs text-accent"))
  }
  @UiKitSystem.vstack(
    spacing=4.0,
    class="w-full p-2.5 rounded-[14px] bg-surface border border-line gap-1",
    key?,
    testid?=effective_testid(testid, id),
    children,
  )
}
