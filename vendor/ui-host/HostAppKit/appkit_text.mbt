///|
/// CSS-faithful text pipeline for `Label` / `Paragraph` nodes.
///
/// `NSTextField` labels are driven through an `NSAttributedString` so that the CSS
/// typography resolved by `FabricStyle` (`line-height`, `letter-spacing`,
/// `text-decoration`, `line-clamp`) is honoured, and so that the measured box equals
/// the CSS line box (`lines × line-height` tall, glyph-advance wide) instead of the
/// AppKit cell box (natural font height, `+2pt` cell padding on each side).

///|
/// Horizontal padding `NSTextFieldCell` reserves on each side of its text
/// (`NSTextContainer.lineFragmentPadding`). The field is outset by this amount so
/// glyphs start exactly at the CSS content edge.
let appkit_text_cell_pad : Double = 2.0

///|
fn appkit_node_has_class(node : AppKitNode) -> Bool {
  match node.props.get("class") {
    Some(ClassName(s)) => !s.is_empty()
    _ => false
  }
}

///|
/// A label renders on a single truncating line unless it wraps (`Paragraph`,
/// `wrap=Wrap`) or carries a multi-line clamp; `truncate` (`max_lines == 1`) always wins.
fn appkit_label_single_line(node : AppKitNode) -> Bool {
  if node.text_max_lines == 1 {
    true
  } else if node.text_max_lines > 1 {
    false
  } else {
    node.kind == Label && node.wrap_mode != Wrap
  }
}

///|
/// Natural line height of `font` as laid out by TextKit (ascent + descent + leading).
fn appkit_font_natural_line_height(font : @AppKit.NSFont) -> Double {
  font.ascender() - font.descender() + font.leading()
}

///|
/// Effective CSS `line-height` in points: the resolved (own or inherited) value,
/// else CSS `line-height: normal` for class-styled text, else `0.0` (plain AppKit
/// metrics for native-first labels without any Tailwind class).
///
/// `normal` follows the browser: ascent, descent and line gap are each rounded to
/// whole pixels before being summed (11px system font -> 13px, 10px -> 12px).
/// There is no implicit Tailwind-preflight `1.5`: an app that wants it puts
/// `leading-normal` on its root and lets the ratio inherit, exactly like CSS.
fn appkit_effective_line_height(
  node : AppKitNode,
  font : @AppKit.NSFont,
) -> Double {
  if node.text_line_height > 0.0 {
    node.text_line_height
  } else if appkit_node_has_class(node) {
    font.ascender().round() +
    (-font.descender()).round() +
    font.leading().round()
  } else {
    0.0
  }
}

///|
priv struct AttrKeyCache {
  font : @Foundation.NSObject
  paragraph_style : @Foundation.NSObject
  foreground_color : @Foundation.NSObject
  baseline_offset : @Foundation.NSObject
  kern : @Foundation.NSObject
  underline : @Foundation.NSObject
  strikethrough : @Foundation.NSObject
  shadow : @Foundation.NSObject
  background_color : @Foundation.NSObject
}

///|
let attr_key_cache : Ref[AttrKeyCache?] = { val: None, }

///|
fn ns_attr_key(name : String?, fallback : String) -> @Foundation.NSObject {
  @Foundation.NSString::of(name.unwrap_or(fallback)).as_nsobject()
}

///|
fn get_attr_keys() -> AttrKeyCache {
  match attr_key_cache.val {
    Some(c) => c
    None => {
      let c : AttrKeyCache = {
        font: ns_attr_key(@AppKit.ns_font_attribute_name(), "NSFont"),
        paragraph_style: ns_attr_key(
          @AppKit.ns_paragraph_style_attribute_name(),
          "NSParagraphStyle",
        ),
        foreground_color: ns_attr_key(
          @AppKit.ns_foreground_color_attribute_name(),
          "NSColor",
        ),
        baseline_offset: ns_attr_key(
          @AppKit.ns_baseline_offset_attribute_name(),
          "NSBaselineOffset",
        ),
        kern: ns_attr_key(@AppKit.ns_kern_attribute_name(), "NSKern"),
        underline: ns_attr_key(
          @AppKit.ns_underline_style_attribute_name(),
          "NSUnderline",
        ),
        strikethrough: ns_attr_key(
          @AppKit.ns_strikethrough_style_attribute_name(),
          "NSStrikethrough",
        ),
        shadow: ns_attr_key(@AppKit.ns_shadow_attribute_name(), "NSShadow"),
        background_color: ns_attr_key(
          @AppKit.ns_background_color_attribute_name(),
          "NSBackgroundColor",
        ),
      }
      attr_key_cache.val = Some(c)
      c
    }
  }
}

///|
let paragraph_style_hot : Ref[
  Map[(Int32, Bool, Int64), @AppKit.NSMutableParagraphStyle],
] = { val: Map([]), }

///|
let paragraph_style_warm : Ref[
  Map[(Int32, Bool, Int64), @AppKit.NSMutableParagraphStyle],
] = { val: Map([]), }

///|
let cached_ns_number_one : Ref[@Foundation.NSObject?] = { val: None, }

///|
fn get_ns_number_one() -> @Foundation.NSObject {
  match cached_ns_number_one.val {
    Some(v) => v
    None => {
      let v = @Foundation.NSNumber::number_with_integer(1L).as_nsobject()
      cached_ns_number_one.val = Some(v)
      v
    }
  }
}

///|
fn color_token_key(color : @UiHostCore.ColorToken) -> Int64 {
  match color {
    Primary => -2L
    Secondary => -3L
    Tertiary => -4L
    Accent => -5L
    Blue => -6L
    Green => -7L
    Orange => -8L
    Teal => -9L
    Purple => -10L
    Pink => -11L
    Danger => -12L
  }
}

///|
let plain_label_attrs_hot : Ref[
  Map[
    (AppKitFontKey, Int32, Bool, Int64, Int64, Int32, Int64),
    @Foundation.NSDictionary,
  ],
] = { val: Map([]), }

///|
let plain_label_attrs_warm : Ref[
  Map[
    (AppKitFontKey, Int32, Bool, Int64, Int64, Int32, Int64),
    @Foundation.NSDictionary,
  ],
] = { val: Map([]), }

///|
fn text_align_code(align : @AppKit.NSTextAlignment) -> Int32 {
  if align == @AppKit.NSTextAlignment::left() {
    0
  } else if align == appkit_text_alignment_center() {
    1
  } else if align == appkit_text_alignment_right() {
    2
  } else {
    3
  }
}

///|
fn get_cached_paragraph_style(
  align : @AppKit.NSTextAlignment,
  align_code : Int32,
  single : Bool,
  lh : Double,
) -> @AppKit.NSMutableParagraphStyle {
  let key = (align_code, single, lh.reinterpret_as_int64())
  let hot = paragraph_style_hot.val
  match hot.get(key) {
    Some(ps) => ps
    None => {
      let warm = paragraph_style_warm.val
      match warm.get(key) {
        Some(ps) => {
          if hot.length() >= 128 {
            warm.clear()
            paragraph_style_warm.val = hot
            paragraph_style_hot.val = warm
          }
          paragraph_style_hot.val[key] = ps
          ps
        }
        None => {
          if hot.length() >= 128 {
            warm.clear()
            paragraph_style_warm.val = hot
            paragraph_style_hot.val = warm
          }
          let break_mode = if single {
            @AppKit.NSLineBreakMode::by_truncating_tail()
          } else {
            @AppKit.NSLineBreakMode::by_word_wrapping()
          }
          let ps = @AppKit.NSMutableParagraphStyle::new()
          ps.set_alignment(align)
          ps.set_line_break_mode(break_mode)
          if lh > 0.0 {
            ps.set_minimum_line_height(lh)
            ps.set_maximum_line_height(lh)
          }
          paragraph_style_hot.val[key] = ps
          ps
        }
      }
    }
  }
}

///|
fn appkit_node_is_label(node : AppKitNode) -> Bool {
  node.kind == Label || node.kind == Paragraph
}

///|
/// Font of a `Label` / `Paragraph` (the node owns it; a selectable label's
/// `NSTextField` mirrors it).
fn appkit_label_font(node : AppKitNode) -> @AppKit.NSFont {
  match node.label_font {
    Some(f) => f
    None => @AppKit.NSFont::system_font_of_size(13.0)
  }
}

///|
fn appkit_label_set_font(
  node : AppKitNode,
  font : @AppKit.NSFont,
  key : AppKitFontKey,
) -> Unit {
  node.label_font = Some(font)
  node.font_key = key
  match node.field {
    Some(tf) => tf.as_nscontrol().set_font(Some(font))
    None => ()
  }
}

///|
fn appkit_label_set_color(
  node : AppKitNode,
  color : @AppKit.NSColor,
  color_key~ : Int64 = -999L,
) -> Unit {
  node.label_color = Some(color)
  node.label_color_key = color_key
  match node.field {
    Some(tf) => tf.set_text_color(Some(color))
    None => ()
  }
}

///|
fn appkit_label_set_alignment(
  node : AppKitNode,
  align : @AppKit.NSTextAlignment,
) -> Unit {
  node.label_align = align
  match node.field {
    Some(tf) => tf.as_nscontrol().set_alignment(align)
    None => ()
  }
}

///|
/// Labels whose attributed string is stale. Typography arrives as several
/// independent props and style patches while a node is being built; the string
/// is rebuilt once, when the label is next measured, laid out or committed.
let pending_label_syncs : Array[AppKitNode] = []

///|
/// Mark the label's attributed string stale (font, colour, alignment, text or
/// CSS typography changed). Cheap and idempotent; `flush_label_text` rebuilds.
fn sync_label_text(node : AppKitNode) -> Unit {
  if !appkit_node_is_label(node) {
    return
  }
  clear_label_measures(node)
  node.text_raw_baseline = None
  if !node.label_dirty {
    node.label_dirty = true
    pending_label_syncs.push(node)
  }
}

///|
/// Mark the label's attributed string stale after a paint-only change (colour
/// or text-shadow) without invalidating memoized text measurements or baseline.
fn sync_label_text_paint_only(node : AppKitNode) -> Unit {
  if !appkit_node_is_label(node) {
    return
  }
  if !node.label_dirty {
    node.label_dirty = true
    pending_label_syncs.push(node)
  }
}

///|
fn flush_label_text(node : AppKitNode) -> Unit {
  if node.label_dirty {
    node.label_dirty = false
    rebuild_label_text(node)
  }
}

///|
fn flush_pending_label_syncs() -> Unit {
  if pending_label_syncs.is_empty() {
    return
  }
  let pending = pending_label_syncs.copy()
  pending_label_syncs.clear()
  for node in pending {
    if node.label_dirty {
      node.label_dirty = false
      rebuild_label_text(node)
      if node.last_w > 0.0 || node.last_h > 0.0 {
        layout_text_child(node, node.last_w, node.last_h)
      }
    }
  }
}

///|
/// Rebuild the label's attributed string from the node's font, colour, alignment
/// and CSS typography state, and hand it to the display-only text view (or to
/// the `NSTextField` of a selectable label).
fn rebuild_label_text(node : AppKitNode) -> Unit {
  let font = appkit_label_font(node)
  let single = appkit_label_single_line(node)
  let lh = appkit_effective_line_height(node, font)
  node.text_eff_line_height = lh
  let align_code = text_align_code(node.label_align)
  let ps = get_cached_paragraph_style(node.label_align, align_code, single, lh)
  let ak = get_attr_keys()
  sync_label_shadow_layer(node)
  let attributed = if !node.rich_runs.is_empty() {
    let out = @Foundation.NSMutableAttributedString::new_with_string("")
    let shown_buf = StringBuilder()
    let base_off = if lh > 0.0 {
      (lh - appkit_font_natural_line_height(font)) / 2.0
    } else {
      0.0
    }
    let default_fg = match node.label_color {
      Some(c) => c
      None => @AppKit.NSColor::label_color()
    }
    for r in node.rich_runs {
      let seg = appkit_apply_text_transform(r.text, r.text_transform)
      shown_buf.write_string(seg)
      let rkeys : Array[@Foundation.NSObject] = [
        ak.font,
        ak.paragraph_style,
        ak.foreground_color,
      ]
      let rvals : Array[@Foundation.NSObject] = [
        r.font.as_nsobject(),
        ps.as_nsobject(),
        (match r.color {
          Some(c) => c
          None => default_fg
        }).as_nsobject(),
      ]
      if base_off != 0.0 {
        rkeys.push(ak.baseline_offset)
        rvals.push(
          @Foundation.NSNumber::number_with_double(base_off).as_nsobject(),
        )
      }
      if r.letter_spacing != 0.0 {
        rkeys.push(ak.kern)
        rvals.push(
          @Foundation.NSNumber::number_with_double(r.letter_spacing).as_nsobject(),
        )
      }
      if r.decoration == 1 || r.decoration == 4 {
        rkeys.push(ak.underline)
        rvals.push(get_ns_number_one())
      }
      if r.decoration == 2 || r.decoration == 4 {
        rkeys.push(ak.strikethrough)
        rvals.push(get_ns_number_one())
      }
      match r.bg_color {
        Some(bg) => {
          rkeys.push(ak.background_color)
          rvals.push(bg.as_nsobject())
        }
        None => ()
      }
      if node.text_shadows.length() > 0 {
        let s = node.text_shadows[0]
        let sh = @AppKit.NSShadow::new()
        sh.set_shadow_offset(@CoreFoundation.CGSize::new(s.dx, -s.dy))
        sh.set_shadow_blur_radius(s.blur)
        sh.set_shadow_color(Some(rgba_to_nscolor(s.color)))
        rkeys.push(ak.shadow)
        rvals.push(sh.as_nsobject())
      }
      let rattrs = @Foundation.NSDictionary::from_objects(rkeys, rvals)
      out.append_attributed_string(
        @Foundation.NSMutableAttributedString::new_with_string_attributes(
          seg,
          attrs=rattrs,
        ).as_nsattributedstring(),
      )
    }
    node.label_shown = shown_buf.to_string()
    out.as_nsattributedstring()
  } else {
    let attrs = if node.text_shadows.is_empty() && node.label_color_key != -999L {
      let dict_key = (
        node.font_key,
        align_code,
        single,
        lh.reinterpret_as_int64(),
        node.text_letter_spacing.reinterpret_as_int64(),
        node.text_decoration,
        node.label_color_key,
      )
      let hot = plain_label_attrs_hot.val
      match hot.get(dict_key) {
        Some(cached) => cached
        None => {
          let warm = plain_label_attrs_warm.val
          match warm.get(dict_key) {
            Some(cached) => {
              if hot.length() >= 512 {
                warm.clear()
                plain_label_attrs_warm.val = hot
                plain_label_attrs_hot.val = warm
              }
              plain_label_attrs_hot.val[dict_key] = cached
              cached
            }
            None => {
              if hot.length() >= 512 {
                warm.clear()
                plain_label_attrs_warm.val = hot
                plain_label_attrs_hot.val = warm
              }
              let keys : Array[@Foundation.NSObject] = [
                ak.font,
                ak.paragraph_style,
                ak.foreground_color,
              ]
              let vals : Array[@Foundation.NSObject] = [
                font.as_nsobject(),
                ps.as_nsobject(),
                (match node.label_color {
                  Some(c) => c
                  None => @AppKit.NSColor::label_color()
                }).as_nsobject(),
              ]
              if lh > 0.0 {
                let off = (lh - appkit_font_natural_line_height(font)) / 2.0
                if off != 0.0 {
                  keys.push(ak.baseline_offset)
                  vals.push(
                    @Foundation.NSNumber::number_with_double(off).as_nsobject(),
                  )
                }
              }
              if node.text_letter_spacing != 0.0 {
                keys.push(ak.kern)
                vals.push(
                  @Foundation.NSNumber::number_with_double(
                    node.text_letter_spacing,
                  ).as_nsobject(),
                )
              }
              if node.text_decoration == 1 || node.text_decoration == 4 {
                keys.push(ak.underline)
                vals.push(get_ns_number_one())
              }
              if node.text_decoration == 2 || node.text_decoration == 4 {
                keys.push(ak.strikethrough)
                vals.push(get_ns_number_one())
              }
              let built = @Foundation.NSDictionary::from_objects(keys, vals)
              plain_label_attrs_hot.val[dict_key] = built
              built
            }
          }
        }
      }
    } else {
      let keys : Array[@Foundation.NSObject] = [
        ak.font,
        ak.paragraph_style,
        ak.foreground_color,
      ]
      let vals : Array[@Foundation.NSObject] = [
        font.as_nsobject(),
        ps.as_nsobject(),
        (match node.label_color {
          Some(c) => c
          None => @AppKit.NSColor::label_color()
        }).as_nsobject(),
      ]
      if lh > 0.0 {
        // TextKit bottom-aligns glyphs inside a taller line fragment; CSS centres the
        // content area (half-leading above and below). Shift the baseline to match.
        let off = (lh - appkit_font_natural_line_height(font)) / 2.0
        if off != 0.0 {
          keys.push(ak.baseline_offset)
          vals.push(@Foundation.NSNumber::number_with_double(off).as_nsobject())
        }
      }
      if node.text_letter_spacing != 0.0 {
        keys.push(ak.kern)
        vals.push(
          @Foundation.NSNumber::number_with_double(node.text_letter_spacing).as_nsobject(),
        )
      }
      if node.text_decoration == 1 || node.text_decoration == 4 {
        keys.push(ak.underline)
        vals.push(get_ns_number_one())
      }
      if node.text_decoration == 2 || node.text_decoration == 4 {
        keys.push(ak.strikethrough)
        vals.push(get_ns_number_one())
      }
      if node.text_shadows.length() > 0 {
        let s = node.text_shadows[0]
        let sh = @AppKit.NSShadow::new()
        // NSShadow offsets are in the base (y-up) space even inside flipped views.
        sh.set_shadow_offset(@CoreFoundation.CGSize::new(s.dx, -s.dy))
        sh.set_shadow_blur_radius(s.blur)
        sh.set_shadow_color(Some(rgba_to_nscolor(s.color)))
        keys.push(ak.shadow)
        vals.push(sh.as_nsobject())
      }
      @Foundation.NSDictionary::from_objects(keys, vals)
    }
    // `text-transform` rewrites only the displayed copy; `label_text` keeps the source.
    let shown = appkit_apply_text_transform(
      node.label_text,
      node.text_transform,
    )
    node.label_shown = shown
    @Foundation.NSMutableAttributedString::new_with_string_attributes(
      shown,
      attrs~,
    ).as_nsattributedstring()
  }
  match node.field {
    Some(tf) => {
      let break_mode = if single {
        @AppKit.NSLineBreakMode::by_truncating_tail()
      } else {
        @AppKit.NSLineBreakMode::by_word_wrapping()
      }
      let ctl = tf.as_nscontrol()
      tf.set_maximum_number_of_lines(
        if single {
          1L
        } else if node.text_max_lines > 1 {
          node.text_max_lines.to_int64()
        } else {
          0L
        },
      )
      match ctl.cell() {
        Some(cell) => {
          cell.set_wraps(!single)
          cell.set_truncates_last_visible_line(
            !single && node.text_max_lines > 1,
          )
        }
        None => ()
      }
      ctl.set_line_break_mode(break_mode)
      ctl.set_attributed_string_value(attributed)
      node.label_attr = None
    }
    None => node.label_attr = Some(attributed)
  }
}

///|
/// Swap a display-only label for a selectable `NSTextField` hosted inside the
/// same view (`selectable=true`); the text view stops drawing.
fn upgrade_label_to_field(node : AppKitNode) -> Unit {
  if node.field is Some(_) || !appkit_node_is_label(node) {
    return
  }
  let tf = if node.kind == Paragraph {
    @AppKit.NSTextField::wrapping_label_with_string("")
  } else {
    @AppKit.NSTextField::label("")
  }
  tf.as_nscontrol().set_font(Some(appkit_label_font(node)))
  match node.label_color {
    Some(c) => tf.set_text_color(Some(c))
    None => ()
  }
  tf.as_nscontrol().set_alignment(node.label_align)
  node.view.set_static_text(
    None,
    @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0),
  )
  node.view.add_subview(tf.as_nsview())
  node.field = Some(tf)
  node.cached_layer = None
  node.label_attr = None
  sync_label_text(node)
  flush_label_text(node)
  if node.last_w > 0.0 || node.last_h > 0.0 {
    layout_text_child(node, node.last_w, node.last_h)
  }
}

///|
/// Place a display-only label's text inside its border box: the content box
/// for wrapping text, a vertically centred line box for single-line text.
fn layout_static_label(node : AppKitNode, w : Double, h : Double) -> Unit {
  flush_label_text(node)
  let pad = node.insets
  let inner_w = (w - pad.left - pad.right).max(0.0)
  let inner_h = (h - pad.top - pad.bottom).max(0.0)
  let lh = node.text_eff_line_height
  if appkit_label_single_line(node) {
    let fit_h = if lh > 0.0 {
      lh
    } else {
      appkit_font_natural_line_height(appkit_label_font(node)).ceil()
    }
    let y_off = pad.top + ((inner_h - fit_h) / 2.0).max(0.0)
    node.view.set_static_text(
      node.label_attr,
      @CoreFoundation.CGRect::new(pad.left, y_off, inner_w, fit_h + 0.5),
    )
  } else {
    let clamped = node.text_max_lines > 1
    // Unclamped text may overflow its box (CSS `overflow: visible`): let one more
    // line start so a partially visible last line still paints.
    let text_h = if clamped || node.clips_to_bounds {
      inner_h + 0.5
    } else {
      inner_h + lh.max(16.0)
    }
    node.view.set_static_text(
      node.label_attr,
      @CoreFoundation.CGRect::new(pad.left, pad.top, inner_w, text_h),
      truncates_last_line=clamped,
    )
  }
}

///|
/// Device-scale ceiling (`ceil((v + 0.001) * scale) / scale`) matching React
/// Native's `RCTCeilPixelValue` so Retina displays align on the 0.5pt pixel grid
/// without inflating text boxes by up to a full point.
fn ceil_to_scale_eps(v : Double, scale : Double) -> Double {
  if v <= 0.0 {
    return 0.0
  }
  let s = if scale > 0.0 { scale } else { 2.0 }
  ((v + 0.001) * s).ceil() / s
}

///|
/// Align an explicit `lines * line-height` value onto the device pixel grid
/// without bumping exact integer line-heights (e.g. `20.0` stays `20.0`,
/// `18.2` aligns to `18.5` at 2x scale).
fn align_line_height_to_scale(h : Double, scale : Double) -> Double {
  if h <= 0.0 {
    return 0.0
  }
  let s = if scale > 0.0 { scale } else { 2.0 }
  (h * s - 1.0e-6).ceil() / s
}

///|

///|
fn clear_label_measures(node : AppKitNode) -> Unit {
  node.unwrapped_w = -1.0
  node.unwrapped_h = -1.0
  node.last_wrap_avail = -1.0
  node.last_wrap_w = -1.0
  node.last_wrap_h = -1.0
  node.last_wrap_upper = -1.0
  if !node.label_measures.is_empty() {
    node.label_measures.clear()
  }
}

///|
fn build_text_measure_key(
  node : AppKitNode,
  single : Bool,
  selectable : Bool,
  avail_w_key : Double,
  scale : Double,
) -> AppKitTextMeasureKey {
  let lh = appkit_effective_line_height(node, appkit_label_font(node))
  let avail_w_q = if avail_w_key > 0.0 {
    (avail_w_key * 16.0).floor().to_int64()
  } else {
    -1L
  }
  let scale_q = (scale * 100.0).round().to_int()
  let mut flags : UInt64 = (node.text_transform & 0x7).to_uint64()
  if node.font_key.italic {
    flags = flags | 8UL
  }
  if single {
    flags = flags | 16UL
  }
  if appkit_node_has_class(node) {
    flags = flags | 32UL
  }
  if selectable {
    flags = flags | 64UL
  }
  flags = flags |
    ((node.font_key.weight.reinterpret_as_uint() & 0xFFFU).to_uint64() << 8)
  flags = flags |
    ((node.text_max_lines.reinterpret_as_uint() & 0xFFFFU).to_uint64() << 20)
  flags = flags | ((scale_q.reinterpret_as_uint() & 0xFFFFU).to_uint64() << 36)
  flags = flags |
    ((node.text_decoration.reinterpret_as_uint() & 0x7U).to_uint64() << 52)
  flags = flags |
    (
      (text_align_code(node.label_align).reinterpret_as_uint() & 0x7U).to_uint64() <<
      55
    )
  {
    text: node.label_text,
    font_family: node.font_key.family,
    font_size_bits: node.font_key.size_bits,
    line_height_bits: lh.reinterpret_as_int64(),
    letter_spacing_bits: node.text_letter_spacing.reinterpret_as_int64(),
    avail_w_q,
    flags,
  }
}

///|
fn text_has_newline(s : String) -> Bool {
  s.contains("\n") ||
  s.contains("\r") ||
  s.contains("\u{2028}") ||
  s.contains("\u{2029}")
}

///|
fn label_measures_lookup(node : AppKitNode, key : Double) -> (Double, Double)? {
  if key < 0.0 {
    if node.unwrapped_w >= 0.0 {
      return Some((node.unwrapped_w, node.unwrapped_h))
    }
  } else {
    if node.unwrapped_w >= 0.0 && key >= node.unwrapped_w {
      return Some((node.unwrapped_w, node.unwrapped_h))
    }
    if node.last_wrap_avail == key ||
      (
        node.text_max_lines <= 0 &&
        node.last_wrap_avail > 0.0 &&
        key >= node.last_wrap_w &&
        (key <= node.last_wrap_avail || key < node.last_wrap_upper)
      ) {
      return Some((node.last_wrap_w, node.last_wrap_h))
    }
  }
  if node.label_measures.is_empty() {
    return None
  }
  for e in node.label_measures {
    if e.0 == key {
      return Some((e.1, e.2))
    }
  }
  None
}

///|
fn label_measures_store(
  node : AppKitNode,
  key : Double,
  w : Double,
  h : Double,
  also_unconstrained : Bool,
  wrap_upper~ : Double = -1.0,
) -> Unit {
  if key < 0.0 || also_unconstrained {
    node.unwrapped_w = w
    node.unwrapped_h = h
  }
  if key > 0.0 {
    node.last_wrap_avail = key
    node.last_wrap_w = w
    node.last_wrap_h = h
    node.last_wrap_upper = if wrap_upper > key + 0.5 {
      wrap_upper - 0.5
    } else {
      key
    }
    if !also_unconstrained {
      if node.label_measures.length() >= 8 {
        node.label_measures.clear()
      }
      node.label_measures.push((key, w, h))
    }
  }
}

///|
/// Measure a display-only `Label` / `Paragraph` as a CSS box: glyph-advance
/// width and `lines × line-height` height. `inner_avail_w` is the content-box
/// width constraint (`None` = max-content). Backed by a bounded cross-node
/// `TextMeasureCache` on `surface` (keyed on layout-affecting typography only,
/// ignoring decorative colours) and device-scale ceiling.
fn measure_static_label(
  surface : AppKitSurface,
  node : AppKitNode,
  inner_avail_w : Double?,
) -> (Double, Double) {
  let single = appkit_label_single_line(node)
  let key = if single {
    -1.0
  } else {
    match inner_avail_w {
      Some(v) => v.max(1.0)
      None => -1.0
    }
  }
  match label_measures_lookup(node, key) {
    Some(hit) => return hit
    None => ()
  }
  let scale = surface.backing_scale()
  if node.rich_runs.is_empty() {
    let cache_key = build_text_measure_key(node, single, false, key, scale)
    match surface.text_measure_cache_get(cache_key) {
      Some((w, h, unwrapped_ok, wrap_upper)) => {
        label_measures_store(node, key, w, h, unwrapped_ok, wrap_upper~)
        return (w, h)
      }
      None => ()
    }
    if key > 0.0 {
      let un_key = build_text_measure_key(node, single, false, -1.0, scale)
      match surface.text_measure_cache_peek(un_key) {
        Some((w0, h0, _, _)) if key >= w0 => {
          label_measures_store(node, -1.0, w0, h0, true)
          return (w0, h0)
        }
        _ => ()
      }
    }
    flush_label_text(node)
    let lh = node.text_eff_line_height
    let mut raw_upper = -1.0
    let (raw_w, raw_h) = match node.label_attr {
      Some(attr) if !node.label_shown.is_empty() =>
        if key > 0.0 {
          let (mw, mh, upper) = node.view.static_text_measure_bracket(
            attr,
            width=key,
          )
          raw_upper = upper
          (mw, mh)
        } else {
          let sz = node.view.static_text_measure(attr)
          (sz.width, sz.height)
        }
      _ => (0.0, 0.0)
    }
    let w = ceil_to_scale_eps(raw_w, scale)
    let mut single_line_fit = false
    let h = if lh > 0.0 {
      let mut lines = (raw_h / lh).round().max(1.0)
      if !single && node.text_max_lines > 1 {
        lines = lines.min(node.text_max_lines.to_double())
      }
      if single {
        lines = 1.0
      }
      if lines <= 1.0 {
        single_line_fit = true
      }
      align_line_height_to_scale(lines * lh, scale)
    } else if raw_h > 0.0 {
      if !text_has_newline(node.label_shown) {
        let nat_lh = appkit_font_natural_line_height(appkit_label_font(node))
        if nat_lh > 0.0 && raw_h <= nat_lh * 1.45 {
          single_line_fit = true
        }
      }
      ceil_to_scale_eps(raw_h, scale)
    } else {
      single_line_fit = true
      ceil_to_scale_eps(
        appkit_font_natural_line_height(appkit_label_font(node)),
        scale,
      )
    }
    let unwrapped_ok = key < 0.0 || (single_line_fit && raw_w < key - 0.5)
    label_measures_store(node, key, w, h, unwrapped_ok, wrap_upper=raw_upper)
    surface.text_measure_cache_put(cache_key, (w, h, unwrapped_ok, raw_upper))
    if single_line_fit && key > 0.0 && raw_w < key - 0.5 {
      let un_key = build_text_measure_key(node, single, false, -1.0, scale)
      surface.text_measure_cache_put(un_key, (w, h, true, -1.0))
    }
    return (w, h)
  }
  flush_label_text(node)
  match label_measures_lookup(node, key) {
    Some(hit) => return hit
    None => ()
  }
  let lh = node.text_eff_line_height
  let mut raw_upper = -1.0
  let (raw_w, raw_h) = match node.label_attr {
    Some(attr) if !node.label_shown.is_empty() =>
      if key > 0.0 {
        let (mw, mh, upper) = node.view.static_text_measure_bracket(
          attr,
          width=key,
        )
        raw_upper = upper
        (mw, mh)
      } else {
        let sz = node.view.static_text_measure(attr)
        (sz.width, sz.height)
      }
    _ => (0.0, 0.0)
  }
  let w = ceil_to_scale_eps(raw_w, scale)
  let mut single_line_fit = false
  let h = if lh > 0.0 {
    let mut lines = (raw_h / lh).round().max(1.0)
    if !single && node.text_max_lines > 1 {
      lines = lines.min(node.text_max_lines.to_double())
    }
    if single {
      lines = 1.0
    }
    if lines <= 1.0 {
      single_line_fit = true
    }
    align_line_height_to_scale(lines * lh, scale)
  } else if raw_h > 0.0 {
    if !text_has_newline(node.label_shown) && !text_has_newline(node.rich_raw) {
      let nat_lh = appkit_font_natural_line_height(appkit_label_font(node))
      if nat_lh > 0.0 && raw_h <= nat_lh * 1.45 {
        single_line_fit = true
      }
    }
    ceil_to_scale_eps(raw_h, scale)
  } else {
    single_line_fit = true
    ceil_to_scale_eps(
      appkit_font_natural_line_height(appkit_label_font(node)),
      scale,
    )
  }
  let unwrapped_ok = key < 0.0 || (single_line_fit && raw_w < key - 0.5)
  label_measures_store(node, key, w, h, unwrapped_ok, wrap_upper=raw_upper)
  (w, h)
}

///|
/// Measure a selectable `Label` / `Paragraph` (`NSTextField`) as a CSS box: glyph-advance width (cell padding
/// removed) and `lines × line-height` height. `inner_avail_w` is the content-box width
/// constraint (`None` = max-content). Shares the bounded `TextMeasureCache` on `surface`.
fn measure_label_text(
  surface : AppKitSurface,
  node : AppKitNode,
  tf : @AppKit.NSTextField,
  inner_avail_w : Double?,
) -> (Double, Double) {
  let cell_pad = appkit_text_cell_pad * 2.0
  let single = appkit_label_single_line(node)
  let avail_key = if single {
    -1.0
  } else {
    match inner_avail_w {
      Some(v) => v.max(1.0)
      None => -1.0
    }
  }
  match label_measures_lookup(node, avail_key) {
    Some(hit) => return hit
    None => ()
  }
  let scale = surface.backing_scale()
  let cache_key_opt : AppKitTextMeasureKey? = if node.rich_runs.is_empty() {
    let ck = build_text_measure_key(node, single, true, avail_key, scale)
    match surface.text_measure_cache_get(ck) {
      Some((w, h, unwrapped_ok, _)) => {
        label_measures_store(node, avail_key, w, h, unwrapped_ok)
        return (w, h)
      }
      None => {
        if avail_key > 0.0 {
          let un_key = build_text_measure_key(node, single, true, -1.0, scale)
          match surface.text_measure_cache_peek(un_key) {
            Some((w0, h0, _, _)) if avail_key >= w0 => {
              label_measures_store(node, -1.0, w0, h0, true)
              return (w0, h0)
            }
            _ => ()
          }
        }
        Some(ck)
      }
    }
  } else {
    None
  }
  flush_label_text(node)
  let constraint = match inner_avail_w {
    Some(v) => v.max(1.0) + cell_pad
    None => 10000.0
  }
  tf.set_preferred_max_layout_width(
    if !single && inner_avail_w is Some(_) {
      constraint
    } else {
      0.0
    },
  )
  let sz = tf
    .as_nscontrol()
    .size_that_fits(
      @CoreFoundation.CGSize::new(
        if single {
          10000.0
        } else {
          constraint
        },
        10000.0,
      ),
    )
  let w = ceil_to_scale_eps((sz.width - cell_pad).max(0.0), scale)
  let lh = node.text_eff_line_height
  let mut single_line_fit = false
  let h = if lh > 0.0 {
    let mut lines = (sz.height / lh).round().max(1.0)
    if !single && node.text_max_lines > 1 {
      lines = lines.min(node.text_max_lines.to_double())
    }
    if single {
      lines = 1.0
    }
    if lines <= 1.0 {
      single_line_fit = true
    }
    align_line_height_to_scale(lines * lh, scale)
  } else {
    if sz.height > 0.0 && !text_has_newline(node.label_shown) {
      let nat_lh = appkit_font_natural_line_height(appkit_label_font(node))
      if nat_lh > 0.0 && sz.height <= nat_lh * 1.45 {
        single_line_fit = true
      }
    }
    ceil_to_scale_eps(sz.height, scale)
  }
  let unwrapped_ok = single_line_fit || avail_key < 0.0
  label_measures_store(node, avail_key, w, h, unwrapped_ok)
  match cache_key_opt {
    Some(ck) => {
      surface.text_measure_cache_put(ck, (w, h, unwrapped_ok, -1.0))
      if single_line_fit && avail_key > 0.0 {
        let un_key = build_text_measure_key(node, single, true, -1.0, scale)
        surface.text_measure_cache_put(un_key, (w, h, true, -1.0))
      }
    }
    None => ()
  }
  (w, h)
}

///|
/// Apply the Tailwind `placeholder:` colour (or a 50% tint of the field's own text
/// colour for class-styled inputs) so placeholders stay legible on design-system
/// surfaces instead of following the window's system appearance.
fn sync_field_placeholder(node : AppKitNode) -> Unit {
  if node.kind != TextField && node.kind != SearchField {
    return
  }
  guard node.field is Some(tf) else { return }
  if node.placeholder_text.is_empty() {
    tf.set_placeholder_attributed_string(None)
    tf.set_placeholder_string(None)
    return
  }
  let color : @AppKit.NSColor? = match node.placeholder_color {
    Some(c) => Some(rgba_to_nscolor(c))
    None =>
      if appkit_node_has_class(node) {
        match tf.text_color() {
          Some(c) => Some(c.color_with_alpha_component(0.5))
          None => None
        }
      } else {
        None
      }
  }
  match color {
    Some(c) => {
      let ak = get_attr_keys()
      let ps = get_cached_paragraph_style(
        node.label_align,
        text_align_code(node.label_align),
        true,
        0.0,
      )
      let keys : Array[@Foundation.NSObject] = [
        ak.foreground_color,
        ak.paragraph_style,
      ]
      let vals : Array[@Foundation.NSObject] = [
        c.as_nsobject(),
        ps.as_nsobject(),
      ]
      match tf.as_nscontrol().font() {
        Some(f) => {
          keys.push(ak.font)
          vals.push(f.as_nsobject())
        }
        None => ()
      }
      let attributed = @Foundation.NSMutableAttributedString::new_with_string_attributes(
        node.placeholder_text,
        attrs=@Foundation.NSDictionary::from_objects(keys, vals),
      )
      tf.set_placeholder_attributed_string(
        Some(attributed.as_nsattributedstring()),
      )
    }
    None => {
      tf.set_placeholder_attributed_string(None)
      tf.set_placeholder_string(
        Some(@Foundation.NSString::of(node.placeholder_text)),
      )
    }
  }
}

///|
/// Rounded system UI font (`ui-rounded` / SF Rounded).
fn appkit_rounded_system_font(size : Double, weight : Double) -> @AppKit.NSFont {
  let base = @AppKit.NSFont::system_font_of_size_weight(size, weight)
  match
    base
    .font_descriptor()
    .font_descriptor_with_design("NSCTFontUIFontDesignRounded") {
    Some(d) =>
      @AppKit.NSFont::font_with_descriptor_size(d, size).unwrap_or(base)
    None => base
  }
}

///|
/// An installed font `family` at the requested CSS weight, or `None` when the
/// family is not installed (AppKit would silently substitute another face).
fn appkit_installed_family_font(
  family : String,
  size : Double,
  weight : Double,
  italic : Bool,
) -> @AppKit.NSFont? {
  let fam_desc = @AppKit.NSFontDescriptor::font_descriptor_with_font_attributes(
    None,
  ).font_descriptor_with_family(family)
  let want = family.to_lower()
  let is_family = fn(f : @AppKit.NSFont) {
    f.family_name().map(fn(n) { n.to_lower() }) == Some(want)
  }
  guard @AppKit.NSFont::font_with_descriptor_size(fam_desc, size) is Some(plain) &&
    is_family(plain) else {
    return None
  }
  let traits = @Foundation.NSDictionary::from_objects(
    [@Foundation.NSString::of("NSCTFontWeightTrait").as_nsobject()],
    [@Foundation.NSNumber::number_with_double(weight).as_nsobject()],
  )
  let mut desc = fam_desc.font_descriptor_by_adding_attributes(
    @Foundation.NSDictionary::from_objects(
      [@Foundation.NSString::of("NSCTFontTraitsAttribute").as_nsobject()],
      [traits.as_nsobject()],
    ),
  )
  if italic {
    desc = desc.font_descriptor_with_symbolic_traits(
      desc.symbolic_traits() |
      @AppKit.NSFontDescriptorSymbolicTraits::trait_italic(),
    )
  }
  match @AppKit.NSFont::font_with_descriptor_size(desc, size) {
    Some(f) if is_family(f) => Some(f)
    _ => Some(plain)
  }
}

///|
/// Resolve a normalized font-family value (see
/// `@TailwindTokens.normalize_font_family_stack`): a canonical token (`sans`,
/// `mono`, `serif`, `rounded`), one custom family, or a comma-separated candidate
/// list walked in CSS priority order — the first installed family wins, the
/// trailing generic token is the fallback.
fn appkit_resolve_font_stack(
  size : Double,
  weight : Double,
  family : String?,
  italic : Bool,
) -> @AppKit.NSFont {
  guard family is Some(stack) && stack != "" else {
    return @AppKit.NSFont::resolve_styled(size~, weight~, italic~)
  }
  let mut last = ""
  for part in stack.split(",") {
    let name = part.trim().to_owned()
    if name == "" {
      continue
    }
    last = name
    match name {
      "sans" | "system" | "mono" | "serif" | "rounded" => break
      _ => ()
    }
    match appkit_installed_family_font(name, size, weight, italic) {
      Some(f) => return f
      None => ()
    }
  }
  if last == "rounded" {
    return appkit_rounded_system_font(size, weight)
  }
  @AppKit.NSFont::resolve_styled(size~, weight~, family=last, italic~)
}

///|
/// First-line baseline of a label, measured from the top of its border box:
/// top padding + half-leading + ascender (CSS inline formatting model).
fn appkit_label_first_baseline(node : AppKitNode) -> Double? {
  if node.kind != Label && node.kind != Paragraph {
    return None
  }
  let raw_b = match node.text_raw_baseline {
    Some(b) => b
    None => {
      let font = appkit_label_font(node)
      let natural = appkit_font_natural_line_height(font)
      let lh = appkit_effective_line_height(node, font)
      let half_leading = if lh > 0.0 { (lh - natural) * 0.5 } else { 0.0 }
      let b = half_leading + font.ascender()
      node.text_raw_baseline = Some(b)
      b
    }
  }
  Some(node.insets.top + raw_b)
}

///|
/// CSS `text-transform` (`1` uppercase, `2` lowercase, `3` capitalize) with full
/// Unicode case mapping. `capitalize` upper-cases the first letter of each word and
/// leaves the rest untouched, like CSS (unlike `-[NSString capitalizedString]`).
fn appkit_apply_text_transform(text : String, mode : Int32) -> String {
  match mode {
    1 => @Foundation.NSString::of(text).uppercase_string()
    2 => @Foundation.NSString::of(text).lowercase_string()
    3 => {
      let buf = StringBuilder()
      let mut at_word_start = true
      for c in text {
        let is_space = c == ' ' ||
          c == '\t' ||
          c == '\n' ||
          c == '\r' ||
          c == '\u{a0}'
        if at_word_start && !is_space {
          buf.write_string(
            @Foundation.NSString::of(c.to_string()).uppercase_string(),
          )
        } else {
          buf.write_char(c)
        }
        at_word_start = is_space
      }
      buf.to_string()
    }
    _ => text
  }
}

///|
/// Second `text-shadow` layer: the label's own layer shadow, which follows the
/// alpha of the drawn glyphs.
fn sync_label_shadow_layer(node : AppKitNode) -> Unit {
  if node.text_shadows.length() > 1 {
    // Labels with a transparent background no longer get a layer from the
    // background pass, so create it here.
    guard node.view.ensure_layer() is Some(layer) else { return }
    let s = node.text_shadows[1]
    let c = s.color
    node.view.set_clips_to_bounds(false)
    @QuartzCore.CATransaction::without_actions(fn() {
      layer.set_masks_to_bounds(false)
      layer.set_shadow(
        r=c.r().to_double() / 255.0,
        g=c.g().to_double() / 255.0,
        b=c.b().to_double() / 255.0,
        a=1.0,
        opacity=c.a().to_double() / 255.0,
        offset_x=s.dx,
        offset_y=s.dy,
        radius=(s.blur * 0.5).max(0.0),
      )
    })
    node.label_layer_shadow = true
  } else if node.label_layer_shadow {
    match node.view.layer() {
      Some(layer) =>
        @QuartzCore.CATransaction::without_actions(fn() {
          layer.set_shadow_opacity(0.0)
        })
      None => ()
    }
    node.label_layer_shadow = false
  }
}
