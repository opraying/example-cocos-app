///|
/// Vector Icon & Canonical HDB1 Canvas Renderer (`UiKitIcons` + `UiCanvas` -> `@Ui.ViewNode`).

///|
fn kit_color_from_argb(hex : UInt32) -> @color.Color {
  let rgb = if hex <= 0xFFFFFFU { hex } else { hex & 0xFFFFFFU }
  @color.Color::from_rgb_hex(rgb)
}

///|
/// Mount canonical `"HDB1"` draw-batch `Bytes` into an `@Ui.ViewNode` `ui:custom:canvas`.
pub fn[Msg, R] drawing_batch_canvas(
  batch : Bytes,
  width : Double,
  height : Double,
  class~ : String = "",
  extra_props~ : Array[(String, String)] = [],
  on_click~ : (() -> Unit)? = None,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let wi = width.round().to_int().max(1)
  let hi = height.round().to_int().max(1)
  @UiKitReactive.comp_canvas(
    wi,
    hi,
    class~,
    draw_batch=Some(batch),
    extra_props~,
    on_click~,
    id~,
  )
}

///|
/// Render a crisp Lucide / SF-Symbol vector icon backed by `UiKitIcons` (HDB1 draw batch).
pub fn[Msg, R] icon_view(
  icon : @icons.IconId,
  size~ : Double = 16.0,
  color~ : UInt32? = None,
  stroke_width~ : Double = 1.75,
  prefer_native_symbol~ : Bool = false,
  palette~ : @skin.SemanticPalette? = None,
  on_click~ : (() -> Unit)? = None,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let pal = @skin.resolve_palette(palette)
  let c_hex = color.unwrap_or(pal.label)
  let spec = @icons.icon_view_spec(
    icon,
    size~,
    color=kit_color_from_argb(c_hex),
    stroke_width~,
    prefer_native_symbol~,
  )
  let props : Array[(String, String)] = [("iconName", icon.name())]
  match spec.sf_symbol {
    Some(sym) if prefer_native_symbol => props.push(("sfSymbol", sym))
    _ => ()
  }
  drawing_batch_canvas(
    spec.batch,
    size,
    size,
    class="shrink-0",
    extra_props=props,
    on_click~,
    id~,
  )
}

///|
/// Look up an icon by string name (e.g. `"search"`, `"settings"`, `"check"`).
pub fn[Msg, R] icon_by_name(
  name : String,
  size~ : Double = 16.0,
  color~ : UInt32? = None,
  fallback~ : @icons.IconId = @icons.Info,
  prefer_native_symbol~ : Bool = false,
  palette~ : @skin.SemanticPalette? = None,
  on_click~ : (() -> Unit)? = None,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let icon = @icons.IconId::from_name(name).unwrap_or(fallback)
  icon_view(
    icon,
    size~,
    color~,
    prefer_native_symbol~,
    palette~,
    on_click~,
    id~,
  )
}
