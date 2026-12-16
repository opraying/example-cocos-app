///|
/// Return `true` when the `UIKit` Objective-C runtime is loaded in the current
/// process (`true` on iOS / iPadOS / visionOS / tvOS / Simulator, `false` on
/// plain macOS host checks).
pub fn is_uikit_available() -> Bool {
  @UIKit.is_uikit_available()
}

///|
/// Resolve a `@UiHostCore.ColorToken` to a pure sRGB `(r, g, b, a)` fallback tuple
/// for Light or Dark mode (host-safe on all platforms).
pub fn resolve_color_rgba(
  color : @UiHostCore.ColorToken,
  dark~ : Bool = false,
) -> (Double, Double, Double, Double) {
  match color {
    Primary => if dark { (1.0, 1.0, 1.0, 1.0) } else { (0.0, 0.0, 0.0, 1.0) }
    Secondary =>
      if dark {
        (0.92, 0.92, 0.96, 0.6)
      } else {
        (0.24, 0.24, 0.26, 0.6)
      }
    Tertiary =>
      if dark {
        (0.92, 0.92, 0.96, 0.3)
      } else {
        (0.24, 0.24, 0.26, 0.3)
      }
    Accent | Blue =>
      if dark {
        (0.04, 0.52, 1.0, 1.0)
      } else {
        (0.0, 0.48, 1.0, 1.0)
      }
    Green =>
      if dark {
        (0.19, 0.82, 0.35, 1.0)
      } else {
        (0.20, 0.78, 0.35, 1.0)
      }
    Orange => if dark { (1.0, 0.62, 0.04, 1.0) } else { (1.0, 0.58, 0.0, 1.0) }
    Teal => if dark { (0.25, 0.78, 0.88, 1.0) } else { (0.19, 0.69, 0.78, 1.0) }
    Purple =>
      if dark {
        (0.75, 0.35, 0.95, 1.0)
      } else {
        (0.69, 0.32, 0.87, 1.0)
      }
    Pink => if dark { (1.0, 0.22, 0.37, 1.0) } else { (1.0, 0.18, 0.33, 1.0) }
    Danger => if dark { (1.0, 0.27, 0.23, 1.0) } else { (1.0, 0.23, 0.19, 1.0) }
  }
}

///|
/// Resolve a `@UiHostCore.SurfaceToken` to an sRGB `(r, g, b, a)` fallback tuple
/// for Light or Dark mode (host-safe on all platforms).
pub fn resolve_surface_rgba(
  surface : @UiHostCore.SurfaceToken,
  dark~ : Bool = false,
) -> (Double, Double, Double, Double)? {
  match surface {
    None => None
    Window =>
      Some(if dark { (0.09, 0.09, 0.10, 1.0) } else { (0.98, 0.98, 0.99, 1.0) })
    Sidebar =>
      Some(if dark { (0.13, 0.13, 0.14, 1.0) } else { (0.95, 0.95, 0.97, 1.0) })
    Toolbar =>
      Some(if dark { (0.14, 0.14, 0.15, 1.0) } else { (0.96, 0.96, 0.98, 1.0) })
    Card =>
      Some(if dark { (0.16, 0.16, 0.18, 1.0) } else { (1.0, 1.0, 1.0, 1.0) })
    SubtleCard =>
      Some(if dark { (0.20, 0.20, 0.22, 1.0) } else { (0.93, 0.93, 0.95, 1.0) })
    SelectedRow =>
      Some(if dark { (0.04, 0.52, 1.0, 0.24) } else { (0.0, 0.48, 1.0, 0.14) })
    Banner =>
      Some(
        if dark {
          (0.19, 0.82, 0.35, 0.22)
        } else {
          (0.20, 0.78, 0.35, 0.14)
        },
      )
    Popover =>
      Some(if dark { (0.17, 0.17, 0.19, 1.0) } else { (1.0, 1.0, 1.0, 1.0) })
  }
}

///|
/// Snap a numeric slider `value` to `[min_v, max_v]` and optional `step`.
pub fn snap_slider_value(
  value : Double,
  min_v : Double,
  max_v : Double,
  step : Double,
) -> Double {
  let clamped = if value < min_v {
    min_v
  } else if value > max_v {
    max_v
  } else {
    value
  }
  if step > 0.0 {
    let steps = ((clamped - min_v) / step).round()
    let snapped = min_v + steps * step
    if snapped < min_v {
      min_v
    } else if snapped > max_v {
      max_v
    } else {
      snapped
    }
  } else {
    clamped
  }
}

///|
/// Convert a `UIEdgeInsets` into a `@UiHostCore.Insets` struct.
pub fn insets_from_ui_edge_insets(
  edge : @UIKit.UIEdgeInsets,
) -> @UiHostCore.Insets {
  @UiHostCore.Insets::make(
    top=edge.top,
    right=edge.right,
    bottom=edge.bottom,
    left=edge.left,
  )
}

///|
/// Map a `@UiHostCore.FontWeight` to Apple's `UIFontWeight` scalar value.
pub fn font_weight_raw(weight : @UiHostCore.FontWeight) -> Double {
  match weight {
    Regular => 0.0
    Medium => 0.23
    Semibold => 0.30
    Bold => 0.40
  }
}

///|
fn resolve_uicolor(color : @UiHostCore.ColorToken) -> @UIKit.UIColor {
  match color {
    Primary => @UIKit.UIColor::label_color()
    Secondary => @UIKit.UIColor::secondary_label_color()
    Tertiary => @UIKit.UIColor::tertiary_label_color()
    Accent | Blue => @UIKit.UIColor::system_blue_color()
    Green => @UIKit.UIColor::system_green_color()
    Orange => @UIKit.UIColor::system_orange_color()
    Teal => @UIKit.UIColor::system_teal_color()
    Purple => @UIKit.UIColor::system_purple_color()
    Pink => @UIKit.UIColor::system_pink_color()
    Danger => @UIKit.UIColor::system_red_color()
  }
}

///|
fn resolve_surface_uicolor(
  surface : @UiHostCore.SurfaceToken,
) -> @UIKit.UIColor? {
  match surface {
    None => None
    Window => Some(@UIKit.UIColor::system_background_color())
    Sidebar => Some(@UIKit.UIColor::secondary_system_background_color())
    Toolbar => Some(@UIKit.UIColor::secondary_system_background_color())
    Card => Some(@UIKit.UIColor::secondary_system_grouped_background_color())
    SubtleCard => Some(@UIKit.UIColor::tertiary_system_fill_color())
    SelectedRow => @UIKit.UIColor::system_blue_color().with_alpha(0.16)
    Banner => @UIKit.UIColor::system_green_color().with_alpha(0.16)
    Popover => Some(@UIKit.UIColor::secondary_system_background_color())
  }
}

///|
fn resolve_uifont(
  role : @UiHostCore.TextRole,
  explicit_size : Double,
  explicit_weight : @UiHostCore.FontWeight?,
) -> @UIKit.UIFont {
  let sz = if explicit_size > 0.0 {
    explicit_size
  } else {
    role.default_font_size()
  }
  let weight = explicit_weight.unwrap_or(role.default_weight())
  let w = font_weight_raw(weight)
  if role == Mono {
    @UIKit.UIFont::monospaced_system_font_of_size(sz, weight=w)
  } else if w == 0.0 {
    @UIKit.UIFont::system_font_of_size(sz)
  } else {
    @UIKit.UIFont::system_font_of_size_weight(sz, w)
  }
}

///|
fn resolve_text_alignment(align : @UiHostCore.Align) -> @UIKit.NSTextAlignment {
  match align {
    Start => @UIKit.NSTextAlignment::from_raw(@UIKit.NS_TEXT_ALIGNMENT_LEFT)
    Center => @UIKit.NSTextAlignment::from_raw(@UIKit.NS_TEXT_ALIGNMENT_CENTER)
    End => @UIKit.NSTextAlignment::from_raw(@UIKit.NS_TEXT_ALIGNMENT_RIGHT)
    Stretch =>
      @UIKit.NSTextAlignment::from_raw(@UIKit.NS_TEXT_ALIGNMENT_JUSTIFIED)
  }
}

///|
fn system_symbol_image(
  name : String,
  point_size~ : Double = 0.0,
) -> @UIKit.UIImage? {
  if name.is_empty() {
    return None
  }
  @UIKit.UIImage::system_symbol(name, point_size~, always_template=true)
}

///|
fn is_filled_button_variant(variant : String) -> Bool {
  match variant {
    "accent" | "primary" | "danger" | "destructive" => true
    _ => false
  }
}

///|
fn uikit_image_logical_size_from_metrics(
  size_w : Double,
  size_h : Double,
  pixel_w : Double,
  pixel_h : Double,
  scale : Double,
) -> (Double, Double) {
  if size_w > 0.0 && size_h > 0.0 {
    (size_w, size_h)
  } else {
    let s = if scale > 0.0 { scale } else { 1.0 }
    (pixel_w / s, pixel_h / s)
  }
}

///|
fn uikit_node_has_transform(node : UIKitNode) -> Bool {
  node.translate_x != 0.0 ||
  node.translate_y != 0.0 ||
  node.scale_x != 1.0 ||
  node.scale_y != 1.0 ||
  node.rotate_deg != 0.0 ||
  !node.transform_ops.is_empty()
}

///|
fn apply_node_transform(node : UIKitNode) -> Unit {
  let view = node.view
  if !uikit_node_has_transform(node) {
    view.set_transform(@CoreFoundation.CGAffineTransform::identity())
    return
  }
  let fw = node.last_w
  let fh = node.last_h
  let vis : @FabricStyle.ViewVisuals = {
    ..@FabricStyle.ViewVisuals::default(),
    transform: {
      tx: node.translate_x,
      ty: node.translate_y,
      sx: node.scale_x,
      sy: node.scale_y,
      rotate_deg: node.rotate_deg,
    },
    transform_ops: node.transform_ops,
    transform_origin: node.transform_origin,
  }
  let m = vis.resolve_transform_matrix(fw, fh, centered_anchor=true)
  view.set_transform(
    @CoreGraphics.cg_affine_transform_make(m.a, m.b, m.c, m.d, m.tx, m.ty),
  )
}

///|
fn refresh_text_style(node : UIKitNode) -> Unit {
  uikit_clear_label_measures(node)
  node.has_visual_font = false
  let font = resolve_uifont(node.text_role, node.font_size, node.font_weight)
  let color = resolve_uicolor(node.color)
  match node.label {
    Some(lbl) => {
      lbl.set_font(font)
      lbl.set_text_color(color)
    }
    None => ()
  }
  match node.field {
    Some(tf) => {
      tf.set_font(Some(font))
      tf.set_text_color(Some(color))
    }
    None => ()
  }
}

///|
fn configure_uibutton_style(
  surface : UIKitSurface,
  node : UIKitNode,
  btn : @UIKit.UIButton,
) -> Unit {
  let normal = @UIKit.UIControlState::normal()
  let variant = node.button_variant
  let is_filled = is_filled_button_variant(variant)
  let fg = if is_filled {
    @UIKit.UIColor::white_color()
  } else if node.color != Primary {
    resolve_uicolor(node.color)
  } else if variant == "plain" || variant == "ghost" || variant == "borderless" {
    @UIKit.UIColor::label_color()
  } else {
    @UIKit.UIColor::system_blue_color()
  }
  btn.set_title_color(color=fg, for_state=normal)
  btn.set_tint_color(fg)
  if variant == "accent" || variant == "primary" {
    btn
    .as_uiview()
    .set_background_color(Some(@UIKit.UIColor::system_blue_color()))
  } else if variant == "danger" || variant == "destructive" {
    btn
    .as_uiview()
    .set_background_color(Some(@UIKit.UIColor::system_red_color()))
  } else {
    surface.apply_node_chrome(node)
  }
  let sz = if node.font_size > 0.0 { node.font_size } else { 13.0 }
  let font = if is_filled {
    @UIKit.UIFont::system_font_of_size_weight(sz, 0.30)
  } else {
    @UIKit.UIFont::system_font_of_size(sz)
  }
  let image = if node.button_symbol.is_empty() {
    None
  } else {
    system_symbol_image(node.button_symbol, point_size=sz)
  }
  let has_title = !node.button_title.is_empty()
  let insets = if has_title && image is Some(_) {
    @UIKit.NSDirectionalEdgeInsets::new(4.0, 10.0, 4.0, 10.0)
  } else if !has_title && image is Some(_) {
    @UIKit.NSDirectionalEdgeInsets::new(4.0, 4.0, 4.0, 4.0)
  } else if variant == "plain" || variant == "ghost" || variant == "borderless" {
    @UIKit.NSDirectionalEdgeInsets::new(3.0, 6.0, 3.0, 6.0)
  } else {
    @UIKit.NSDirectionalEdgeInsets::new(5.0, 11.0, 5.0, 11.0)
  }
  apply_button_configuration(
    btn,
    title=node.button_title,
    font~,
    color=fg,
    image~,
    insets~,
    image_padding=5.0,
    symbol_point_size=sz,
  )
}

///|
/// Style a `UIButton` through `UIButtonConfiguration` (iOS 15+): plain
/// style (no configuration background, so the view's background color and
/// chrome still show), `contentInsets`, `imagePadding` between symbol and
/// title, and the title font / color through
/// `titleTextAttributesTransformer` (a configured button ignores
/// `titleLabel.font` and the deprecated edge-inset properties).
/// `image_color` tints the symbol separately from the title.
fn apply_button_configuration(
  btn : @UIKit.UIButton,
  title~ : String,
  font~ : @UIKit.UIFont,
  color~ : @UIKit.UIColor,
  image~ : @UIKit.UIImage?,
  insets~ : @UIKit.NSDirectionalEdgeInsets,
  image_padding~ : Double = 0.0,
  image_color? : @UIKit.UIColor,
  symbol_point_size? : Double,
) -> Unit {
  let cfg = @UIKit.UIButtonConfiguration::plain_button_configuration()
  // A configured button sizes SF Symbols from this, not from the image.
  match symbol_point_size {
    Some(pt) if pt > 0.0 =>
      cfg.set_preferred_symbol_configuration_for_image(
        Some(
          @UIKit.UIImageSymbolConfiguration::configuration_with_point_size(pt),
        ),
      )
    _ => ()
  }
  cfg.set_title(
    if title.is_empty() {
      None
    } else {
      Some(@Foundation.NSString::of(title))
    },
  )
  cfg.set_image(image)
  cfg.set_image_padding(image_padding)
  cfg.set_content_insets(insets)
  cfg.set_base_foreground_color(Some(color))
  match image_color {
    Some(c) => cfg.set_image_color_transformer(fn(_) { c })
    None => ()
  }
  let font_key = @Foundation.NSString::of(
    @UIKit.ns_font_attribute_name().unwrap_or("NSFont"),
  ).as_nsobject()
  let color_key = @Foundation.NSString::of(
    @UIKit.ns_foreground_color_attribute_name().unwrap_or("NSColor"),
  ).as_nsobject()
  cfg.set_title_text_attributes_transformer(fn(_) {
    @Foundation.NSDictionary::from_objects([font_key, color_key], [
      font.as_nsobject(),
      color.as_nsobject(),
    ])
  })
  btn.set_configuration(Some(cfg))
}

///|
fn configure_checkbox_visual(node : UIKitNode, btn : @UIKit.UIButton) -> Unit {
  let sym = if node.checked { "checkmark.square.fill" } else { "square" }
  let sz = if node.font_size > 0.0 { node.font_size } else { 15.0 }
  let tint = if node.checked {
    @UIKit.UIColor::system_blue_color()
  } else {
    @UIKit.UIColor::secondary_label_color()
  }
  apply_button_configuration(
    btn,
    title=node.button_title,
    font=@UIKit.UIFont::system_font_of_size(sz),
    color=resolve_uicolor(node.color),
    image=system_symbol_image(sym, point_size=sz * 0.8),
    insets=@UIKit.NSDirectionalEdgeInsets::new(2.0, 2.0, 2.0, 0.0),
    image_padding=6.0,
    image_color=tint,
    // The legacy button squeezed the symbol into its row (about 0.8x).
    symbol_point_size=sz * 0.8,
  )
}

///|
fn layout_text_child(node : UIKitNode, w : Double, h : Double) -> Unit {
  match node.label {
    Some(lbl) => {
      let lx = node.insets.left
      let ly = node.insets.top
      let lw = (w - node.insets.left - node.insets.right).max(0.0)
      let lh = (h - node.insets.top - node.insets.bottom).max(0.0)
      lbl.as_uiview().set_frame(@CoreFoundation.CGRect::new(lx, ly, lw, lh))
    }
    None => ()
  }
}

///|
fn layout_switch_children(node : UIKitNode, w : Double, h : Double) -> Unit {
  guard node.switch_ is Some(sw) else { return }
  let sw_sz = sw.as_uiview().size_that_fits(@CoreFoundation.CGSize::new(w, h))
  let sw_w = if sw_sz.width > 0.0 { sw_sz.width } else { 51.0 }
  let sw_h = if sw_sz.height > 0.0 { sw_sz.height } else { 31.0 }
  let sw_y = ((h - sw_h) * 0.5).max(0.0)
  sw.as_uiview().set_frame(@CoreFoundation.CGRect::new(0.0, sw_y, sw_w, sw_h))
  match node.label {
    Some(lbl) => {
      let lx = sw_w + 8.0
      let lw = (w - lx).max(0.0)
      lbl.as_uiview().set_frame(@CoreFoundation.CGRect::new(lx, 0.0, lw, h))
    }
    None => ()
  }
}

///|
fn layout_progress_children(node : UIKitNode, w : Double, h : Double) -> Unit {
  match node.progress {
    Some(prog) => {
      let ph = 4.0
      let py = ((h - ph) * 0.5).max(0.0)
      prog.as_uiview().set_frame(@CoreFoundation.CGRect::new(0.0, py, w, ph))
    }
    None => ()
  }
  match node.spinner {
    Some(sp) => {
      let sz = sp.as_uiview().size_that_fits(@CoreFoundation.CGSize::new(w, h))
      let sw = if sz.width > 0.0 { sz.width } else { 20.0 }
      let sh = if sz.height > 0.0 { sz.height } else { 20.0 }
      let sx = ((w - sw) * 0.5).max(0.0)
      let sy = ((h - sh) * 0.5).max(0.0)
      sp.as_uiview().set_frame(@CoreFoundation.CGRect::new(sx, sy, sw, sh))
    }
    None => ()
  }
}

///|
fn sync_segmented_selection(
  node : UIKitNode,
  seg : @UIKit.UISegmentedControl,
) -> Unit {
  let mut idx = -1L
  for i in 0..<node.items.length() {
    if node.items[i].0 == node.selected_id {
      idx = i.to_int64()
      break
    }
  }
  if seg.selected_segment_index() != idx {
    node.applying.val = true
    seg.set_selected_segment_index(idx)
    node.applying.val = false
  }
}

///|
fn rebuild_menu_button_menu(
  surface : UIKitSurface,
  node : UIKitNode,
  btn : @UIKit.UIButton,
) -> Unit {
  if !is_uikit_available() {
    return
  }
  let elems : Array[@UIKit.UIMenuElement] = []
  let node_id = node.id
  for pair in node.items {
    let item_id = pair.0
    let item_label = pair.1
    let action = @UIKit.UIAction::action_with_handler(fn(_act) {
      surface.emit_event(node_id, ChangeStr(item_id))
    })
    action.set_title(item_label)
    elems.push(action.as_uimenuelement())
  }
  let arr = @Foundation.NSArrayOf::from_array(elems)
  let menu = @UIKit.UIMenu::menu_with_children(arr)
  btn.set_menu(Some(menu))
  btn.as_uicontrol().set_shows_menu_as_primary_action(true)
}
