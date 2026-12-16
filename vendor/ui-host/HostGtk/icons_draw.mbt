///|
/// Symbol icons for GTK: SF Symbol names resolve to the bundled Lucide
/// outlines in `icons_symbolic.mbt` and are drawn with Cairo, tinted with the
/// widget's CSS `color`, at the widget's device scale. Nothing depends on an
/// installed icon theme, so symbols render on any Linux box; a name with no
/// outline draws nothing (no "image-missing" placeholder). Freedesktop icon
/// names (`*-symbolic` and other names with a `-`) still go to the icon
/// theme when it has them.

///|
/// One command of a symbol outline, on the 24x24 Lucide grid.
priv enum SymbolCmd {
  MoveTo(Double, Double)
  LineTo(Double, Double)
  CurveTo(Double, Double, Double, Double, Double, Double)
  Close
}

///|
/// One element of an outline: stroked (2 px on the 24 px grid, round caps
/// and joins), plus filled when `filled`.
priv struct SymbolElement {
  filled : Bool
  cmds : Array[SymbolCmd]
}

///|
/// The bundled outline for `symbol` (`None` when the table has no entry).
fn gtk_symbol_outline(symbol : String) -> String? {
  if symbol.is_empty() {
    return None
  }
  let mut lo = 0
  let mut hi = gtk_symbol_outlines.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let (k, v) = gtk_symbol_outlines[mid]
    let cmp = symbol.compare(k)
    if cmp == 0 {
      return Some(v)
    } else if cmp < 0 {
      hi = mid
    } else {
      lo = mid + 1
    }
  }
  None
}

///|
/// Whether HostGtk can draw `symbol` from its bundled outlines.
pub fn gtk_has_symbol_icon(symbol : String) -> Bool {
  gtk_symbol_outline(symbol) is Some(_)
}

///|
/// Parse an outline (`M` / `L` / `C` / `Z` with absolute coordinates,
/// elements split by `|`, `F` prefix = filled). Malformed input yields
/// the elements parsed so far.
fn parse_symbol_outline(src : String) -> Array[SymbolElement] {
  let out : Array[SymbolElement] = []
  let src = src.to_array()
  let n = src.length()
  let mut i = 0
  let mut cmds : Array[SymbolCmd] = []
  let mut filled = false
  let nums : Array[Double] = []
  fn skip_sep(j : Int32) -> Int32 {
    let mut k = j
    while k < n && (src[k] == ' ' || src[k] == ',') {
      k += 1
    }
    k
  }

  // Parse one number at i: [-]digits[.digits]; returns (value, next).
  fn read_num(j : Int32) -> (Double, Int32)? {
    let mut k = skip_sep(j)
    let mut neg = false
    if k < n && src[k] == '-' {
      neg = true
      k += 1
    }
    let start = k
    let mut v = 0.0
    while k < n && src[k] >= '0' && src[k] <= '9' {
      v = v * 10.0 + (src[k].to_int() - '0'.to_int()).to_double()
      k += 1
    }
    if k < n && src[k] == '.' {
      k += 1
      let mut scale = 0.1
      while k < n && src[k] >= '0' && src[k] <= '9' {
        v = v + (src[k].to_int() - '0'.to_int()).to_double() * scale
        scale = scale * 0.1
        k += 1
      }
    }
    if k == start {
      return None
    }
    Some((if neg { -v } else { v }, k))
  }

  fn read_nums(j : Int32, count : Int32) -> Int32? {
    nums.clear()
    let mut k = j
    for _ in 0..<count {
      guard read_num(k) is Some((v, next)) else { return None }
      nums.push(v)
      k = next
    }
    Some(k)
  }

  while i < n {
    let c = src[i]
    if c == '|' {
      if !cmds.is_empty() {
        out.push({ filled, cmds, })
      }
      cmds = []
      filled = false
      i += 1
    } else if c == 'F' {
      filled = true
      i += 1
    } else if c == 'M' || c == 'L' {
      guard read_nums(i + 1, 2) is Some(next) else { break }
      cmds.push(
        if c == 'M' {
          MoveTo(nums[0], nums[1])
        } else {
          LineTo(nums[0], nums[1])
        },
      )
      i = next
    } else if c == 'C' {
      guard read_nums(i + 1, 6) is Some(next) else { break }
      cmds.push(CurveTo(nums[0], nums[1], nums[2], nums[3], nums[4], nums[5]))
      i = next
    } else if c == 'Z' {
      cmds.push(Close)
      i += 1
    } else if c == ' ' {
      i += 1
    } else {
      break
    }
  }
  if !cmds.is_empty() {
    out.push({ filled, cmds, })
  }
  out
}

///|
/// Add `elements` to `cr` as Cairo paths and paint them in the current
/// source colour, scaled from the 24x24 grid to `side` units.
fn gtk_draw_symbol_elements(
  cr : @Cairo.Context,
  elements : Array[SymbolElement],
  side : Double,
) -> Unit {
  let k = side / 24.0
  cr.save()
  cr.scale(k, k)
  cr.set_line_width(2.0)
  cr.set_line_cap(@Cairo.LineCap::Round)
  cr.set_line_join(@Cairo.LineJoin::Round)
  for el in elements {
    cr.new_path()
    for cmd in el.cmds {
      match cmd {
        MoveTo(x, y) => cr.move_to(x, y)
        LineTo(x, y) => cr.line_to(x, y)
        CurveTo(x1, y1, x2, y2, x, y) => cr.curve_to(x1, y1, x2, y2, x, y)
        Close => cr.close_path()
      }
    }
    if el.filled {
      cr.fill_preserve()
    }
    cr.stroke()
  }
  cr.restore()
}

///|
/// Draw parsed outline `elements` centred in a `w` x `h` box (side
/// `min(w, h)`) in colour `(r, g, b, a)`.
fn gtk_draw_symbol(
  cr : @Cairo.Context,
  elements : Array[SymbolElement],
  w : Double,
  h : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  let side = w.min(h)
  if elements.is_empty() || side <= 0.0 {
    return
  }
  cr.save()
  cr.translate((w - side) * 0.5, (h - side) * 0.5)
  cr.set_source_rgba(r, g, b, a)
  gtk_draw_symbol_elements(cr, elements, side)
  cr.restore()
}

///|
/// Point `area`'s draw function at `symbol`. It draws in the area's CSS
/// `color` at draw time: GTK redraws the area when that colour changes
/// (own or inherited classes, hover / selection, dark mode) and Cairo
/// renders at the surface's device scale.
fn gtk_symbol_area_set(area : @Gtk.DrawingArea, symbol : String) -> Unit {
  let elements = match gtk_symbol_outline(symbol) {
    Some(src) => parse_symbol_outline(src)
    None => []
  }
  area.set_draw_func(
    Some(fn(a, cr, w, h) {
      if elements.is_empty() {
        return
      }
      let c = a.as_gtk_widget().color()
      gtk_draw_symbol(
        cr,
        elements,
        w.to_double(),
        h.to_double(),
        c.red().to_double(),
        c.green().to_double(),
        c.blue().to_double(),
        c.alpha().to_double(),
      )
    }),
  )
  area.queue_draw()
}

///|
/// A name for the icon theme (not an SF Symbol name): freedesktop names have
/// a `-` (`list-add-symbolic`).
fn gtk_is_theme_icon_name(name : String) -> Bool {
  name.contains("-")
}

///|
/// Whether the display's icon theme has `name`.
fn gtk_theme_has_icon(widget : @Gtk.Widget, name : String) -> Bool {
  @Gtk.IconTheme::get_for_display(widget.display()).has_icon(name)
}

///|
/// A fresh symbol holder for `Icon` / `Image` nodes: a box with the
/// bitmap / theme child and a symbol `DrawingArea`, one visible at a time.
fn gtk_symbol_holder(child : @Gtk.Widget) -> (@Gtk.Box, @Gtk.DrawingArea) {
  let holder = @Gtk.Box::new(@Gtk.Orientation::Horizontal, 0)
  let area = @Gtk.DrawingArea::new()
  for w in [child, area.as_gtk_widget()] {
    w.set_hexpand(true)
    w.set_vexpand(true)
    holder.append(w)
  }
  area.set_visible(false)
  (holder, area)
}

///|
/// Show `symbol` in a holder: its bundled outline in `area` (returns
/// `true`), else `area` is hidden and `child` shown for the caller's
/// fallback (`false`).
fn gtk_holder_show_symbol(
  child : @Gtk.Widget,
  area : @Gtk.DrawingArea,
  symbol : String,
) -> Bool {
  if gtk_has_symbol_icon(symbol) {
    gtk_symbol_area_set(area, symbol)
    child.set_visible(false)
    area.set_visible(true)
    true
  } else {
    area.set_draw_func(None)
    area.set_visible(false)
    child.set_visible(true)
    false
  }
}

///|
/// `Icon` node symbol: bundled outline, else a themed freedesktop name,
/// else nothing (never GTK's "image-missing" placeholder).
fn gtk_image_set_symbol(
  img : @Gtk.Image,
  area : @Gtk.DrawingArea,
  symbol : String,
) -> Unit {
  if gtk_holder_show_symbol(img.as_gtk_widget(), area, symbol) {
    img.clear()
  } else if gtk_is_theme_icon_name(symbol) &&
    gtk_theme_has_icon(img.as_gtk_widget(), symbol) {
    img.set_from_icon_name(symbol)
  } else {
    img.clear()
  }
}

///|
/// `Image` node `ImageSource::Symbol`: like `gtk_image_set_symbol`, the
/// theme fallback as an icon paintable of the node's size.
fn gtk_picture_set_symbol(
  pic : @Gtk.Picture,
  area : @Gtk.DrawingArea,
  symbol : String,
  size : Double,
) -> Unit {
  let w = pic.as_gtk_widget()
  if gtk_holder_show_symbol(w, area, symbol) {
    pic.set_paintable(None)
  } else if gtk_is_theme_icon_name(symbol) && gtk_theme_has_icon(w, symbol) {
    let px = (if size > 0.0 { size } else { 16.0 }).ceil().to_int()
    let icon = @Gtk.IconTheme::get_for_display(w.display()).lookup_icon(
      symbol,
      None,
      px,
      w.scale_factor().max(1),
      w.direction(),
    )
    pic.set_paintable(Some(icon))
  } else {
    pic.set_paintable(None)
  }
}

///|
/// The icon widget for button chrome: a `size`-DIP symbol `DrawingArea`
/// in the button's colour, a themed icon for freedesktop names, or `None`.
fn gtk_symbol_chrome(
  probe : @Gtk.Widget,
  symbol : String,
  size~ : Int32 = 16,
) -> @Gtk.Widget? {
  if symbol.is_empty() {
    None
  } else if gtk_has_symbol_icon(symbol) {
    let area = @Gtk.DrawingArea::new()
    area.set_content_width(size)
    area.set_content_height(size)
    area.set_valign(@Gtk.Align::Center)
    gtk_symbol_area_set(area, symbol)
    Some(area.as_gtk_widget())
  } else if gtk_is_theme_icon_name(symbol) && gtk_theme_has_icon(probe, symbol) {
    Some(@Gtk.Image::new_from_icon_name(symbol).as_gtk_widget())
  } else {
    None
  }
}
