///|
test "gtk_sf_symbol_icons and gtk_gdk_key_names are strictly sorted" {
  for i in 1..<gtk_sf_symbol_icons.length() {
    assert_true(gtk_sf_symbol_icons[i - 1].0 < gtk_sf_symbol_icons[i].0)
  }
  for i in 1..<gtk_gdk_key_names.length() {
    assert_true(gtk_gdk_key_names[i - 1].0 < gtk_gdk_key_names[i].0)
  }
  assert_eq(sf_symbol_to_icon_name(""), "")
  assert_eq(sf_symbol_to_icon_name("plus"), "list-add-symbolic")
  assert_eq(sf_symbol_to_icon_name("magnifyingglass"), "system-search-symbolic")
  assert_eq(
    sf_symbol_to_icon_name("custom-icon-symbolic"),
    "custom-icon-symbolic",
  )
}

///|
test "symbol outlines: sorted, cover the freedesktop table and Studio symbols" {
  for i in 1..<gtk_symbol_outlines.length() {
    assert_true(gtk_symbol_outlines[i - 1].0 < gtk_symbol_outlines[i].0)
  }
  // Every name the freedesktop table maps has a bundled outline, so no SF
  // name depends on the installed icon theme.
  for pair in gtk_sf_symbol_icons {
    assert_true(gtk_has_symbol_icon(pair.0))
  }
  // Verx Studio workspace tabs, sidebar panels and toolbar buttons.
  for
    sym in [
      "sparkles", "square.3.layers.3d", "speedometer", "recordingtape", "magnifyingglass",
      "rotate.3d", "doc.text", "terminal", "network", "waveform.path.ecg", "chart.bar",
      "checkmark.shield", "gearshape", "keyboard", "camera",
    ] {
    assert_true(gtk_has_symbol_icon(sym))
  }
  assert_true(!gtk_has_symbol_icon(""))
  assert_true(!gtk_has_symbol_icon("no.such.symbol"))
  assert_true(!gtk_has_symbol_icon("list-add-symbolic"))
  assert_true(gtk_is_theme_icon_name("list-add-symbolic"))
  assert_true(!gtk_is_theme_icon_name("square.3.layers.3d"))
}

///|
fn symbol_cmds_text(cmds : Array[SymbolCmd]) -> String {
  let parts = cmds.map(fn(c) {
    match c {
      MoveTo(x, y) => "M\{x},\{y}"
      LineTo(x, y) => "L\{x},\{y}"
      CurveTo(a, b, c, d, e, f) => "C\{a},\{b},\{c},\{d},\{e},\{f}"
      Close => "Z"
    }
  })
  parts.join(" ")
}

///|
test "parse_symbol_outline reads M / L / C / Z, elements and fills" {
  let els = parse_symbol_outline("M1 2L3.5 -4C5 6 7 8 9 10Z|FM0 0L1.25 2")
  assert_eq(els.length(), 2)
  assert_eq(els[0].filled, false)
  assert_eq(symbol_cmds_text(els[0].cmds), "M1,2 L3.5,-4 C5,6,7,8,9,10 Z")
  assert_eq(els[1].filled, true)
  assert_eq(symbol_cmds_text(els[1].cmds), "M0,0 L1.25,2")
  // Malformed input keeps what parsed.
  let bad = parse_symbol_outline("M1 2L")
  assert_eq(bad.length(), 1)
  assert_eq(symbol_cmds_text(bad[0].cmds), "M1,2")
  assert_eq(parse_symbol_outline("").length(), 0)
}

///|
test "every bundled outline parses completely inside the 24x24 grid" {
  for pair in gtk_symbol_outlines {
    let (name, src) = pair
    let mut letters = 0
    for ch in src {
      if ch == 'M' || ch == 'L' || ch == 'C' || ch == 'Z' {
        letters += 1
      }
    }
    let els = parse_symbol_outline(src)
    let mut cmds = 0
    for el in els {
      cmds += el.cmds.length()
      assert_true(el.cmds[0] is MoveTo(_, _))
      for cmd in el.cmds {
        let pts = match cmd {
          MoveTo(x, y) | LineTo(x, y) => [x, y]
          CurveTo(a, b, c, d, e, f) => [a, b, c, d, e, f]
          Close => []
        }
        for v in pts {
          if v < -1.0 || v > 25.0 {
            fail("\{name}: coordinate \{v} outside the grid")
          }
        }
      }
    }
    if cmds != letters {
      fail("\{name}: parsed \{cmds} of \{letters} commands")
    }
  }
}

///|
test "gtk_draw_symbol inks the outline in the given colour" {
  let px = 48
  let surf = @Cairo.Surface::create_image(@Cairo.Format::Argb32, px, px)
  let cr = @Cairo.Context::from_surface(surf)
  let gauge = parse_symbol_outline(gtk_symbol_outline("speedometer").unwrap())
  gtk_draw_symbol(cr, gauge, 48.0, 48.0, 0.0, 0.0, 1.0, 1.0)
  // No outline, nothing drawn.
  assert_true(gtk_symbol_outline("no.such.symbol") is None)
  gtk_draw_symbol(cr, [], 48.0, 48.0, 1.0, 0.0, 0.0, 1.0)
  surf.flush()
  let data = surf.data_bytes()
  let stride = surf.stride()
  let mut ink = 0
  let mut red = 0
  for y in 0..<px {
    for x in 0..<px {
      let o = y * stride + x * 4
      // Cairo ARGB32 little-endian: B, G, R, A (premultiplied).
      if data[o + 3].to_int() > 128 {
        ink += 1
        assert_true(data[o].to_int() > 128)
        if data[o + 2].to_int() > 0 {
          red += 1
        }
      }
    }
  }
  // The gauge arc + needle cover a few hundred pixels at 48 px, in blue.
  assert_true(ink > 150 && ink < px * px / 2)
  assert_eq(red, 0)
  // (12, 18) on the 24x24 grid is inside the gauge below the needle, not
  // inked; the arc passes through its top (12, 4) +- the 2 px stroke.
  let centre = 36 * stride + 24 * 4
  assert_eq(data[centre + 3].to_int(), 0)
  let top = 8 * stride + 24 * 4
  assert_true(data[top + 3].to_int() > 128)
}

///|
test "Icon / Image symbols use the bundled outlines; bitmaps and unmapped names hide them" {
  if !@Gtk.init_check() {
    return
  }
  let win = @Gtk.Window::new()
  let (surface, session) = mount_window_session(win)
  session.begin_batch()
  let root = session.root_node().id
  let image = session.create_node(Image)
  session.set_class(image, "w-[14px] h-[14px]")
  session.set_prop(image, ImageSource(Symbol("square.3.layers.3d")))
  let icon = session.create_node(Icon)
  session.set_prop(icon, Symbol("speedometer"))
  let unmapped = session.create_node(Image)
  session.set_prop(unmapped, ImageSource(Symbol("no.such.symbol")))
  let button = session.create_node(Button)
  session.set_prop(button, Title("Runtime"))
  session.set_prop(button, Symbol("speedometer"))
  for id in [image, icon, unmapped, button] {
    session.insert_before(root, id)
  }
  session.end_batch()
  session.relayout()
  guard surface.nodes.get(image).unwrap().widget is WPicture(_, pic, area) else {
    fail("Image node is not a picture holder")
  }
  assert_true(area.visible() && !pic.visible())
  guard surface.nodes.get(icon).unwrap().widget is WImage(_, img, iarea) else {
    fail("Icon node is not an image holder")
  }
  assert_true(iarea.visible() && !img.visible())
  // Natural size of an Icon symbol: 16 px until FontSize says otherwise.
  assert_eq(iarea.content_width(), 16)
  session.set_prop(icon, FontSize(20.0))
  assert_eq(iarea.content_width(), 20)
  // Unmapped names show nothing (no "image-missing" placeholder).
  guard surface.nodes.get(unmapped).unwrap().widget is WPicture(_, upic, uarea) else {
    fail("Image node is not a picture holder")
  }
  assert_true(!uarea.visible() && upic.visible())
  assert_true(upic.paintable() is None)
  // A bitmap source switches the holder back to the picture.
  session.set_prop(image, ImageSource(FilePath("/nonexistent.png")))
  assert_true(!area.visible() && pic.visible())
  // Button chrome: symbol DrawingArea + label in a row.
  guard surface.nodes.get(button).unwrap().widget is WButton(btn) else {
    fail("Button node is not a button")
  }
  guard btn.child() is Some(row) else { fail("button has no chrome row") }
  guard row.first_child() is Some(first) else { fail("empty chrome row") }
  assert_eq(first.type_name(), "GtkDrawingArea")
  surface.close()
}
