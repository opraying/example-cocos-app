///|
/// WinUI 3 `Image` support for `NativeKind::Image`: `ImageSource::RawBytes`
/// (PNG / JPEG) and `FilePath` decode into a fresh
/// `Microsoft.UI.Xaml.Media.Imaging.BitmapImage` (`IBitmapSource::SetSource`
/// over an `IRandomAccessStream`, see `winui3_brush.c`) assigned to a XAML
/// `Image`; `Symbol` swaps the node's Border child to a Segoe Fluent Icons
/// glyph `TextBlock` (the `Icon` mapping), tinted like `Icon`. `ImageFit`
/// maps to `Image.Stretch`.

///|
#borrow(data)
extern "C" fn c_image_set_bytes(
  image_raw : UInt64,
  bitmap_raw : UInt64,
  data : Bytes,
  len : Int32,
) -> Int32 = "uin_winui3_image_set_bytes"

///|
#borrow(path)
extern "C" fn c_image_set_file(
  image_raw : UInt64,
  bitmap_raw : UInt64,
  path : String,
  len : Int32,
) -> Int32 = "uin_winui3_image_set_file"

///|
extern "C" fn c_image_clear(image_raw : UInt64) -> Int32 = "uin_winui3_image_clear"

///|
extern "C" fn c_image_set_stretch(image_raw : UInt64, stretch : Int32) -> Int32 = "uin_winui3_image_set_stretch"

///|
/// `Microsoft.UI.Xaml.Media.Stretch` for an `ImageFit`: `Contain` ->
/// `Uniform` (2), `Cover` -> `UniformToFill` (3), `Fill` -> `Fill` (1),
/// `Center` -> `None` (0, natural size, centred by the Border).
fn winui3_image_stretch(fit : @UiHostCore.ImageFit) -> Int32 {
  match fit {
    Contain => 2
    Cover => 3
    Fill => 1
    Center => 0
  }
}

///|
/// What an `Image` node shows for `src`: `Some(glyph_text)` for a symbol
/// (the Segoe glyph when the icon font loaded, else the text fallback; empty
/// for a name the Segoe table does not map), `None` for a bitmap source.
fn winui3_image_glyph(
  src : @UiHostCore.ImageSource,
  has_icon_font : Bool,
) -> String? {
  match src {
    Symbol(sym) => {
      let (glyph, fallback) = @HostSegoeIcons.sf_symbol_to_segoe_pair(sym)
      // Unmapped names come back verbatim: drawing "foo.bar" in the icon
      // font shows tofu boxes, so leave the glyph empty instead.
      if glyph == sym && fallback == sym {
        Some("")
      } else {
        Some(if has_icon_font { glyph } else { fallback })
      }
    }
    FilePath(_) | RawBytes(_) => None
  }
}

///|
/// Build the `Image` node: a Border (styled fill / border / radius like
/// containers) whose child is the XAML `Image` (`Stretch.Uniform`); the
/// glyph `TextBlock` is swapped in for `Symbol` sources.
fn WinUI3Surface::make_image_widget(
  self : WinUI3Surface,
) -> (
  WinUI3Widget,
  @Microsoft_UI_Xaml.IUIElement,
  @Microsoft_UI_Xaml.IFrameworkElement,
) raise @Win32Runtime.Win32Failure {
  let border_raw = @Roapi.ro_activate_instance(
    "Microsoft.UI.Xaml.Controls.Border",
  )
  let border = @Microsoft_UI_Xaml_Controls.IBorder::query(border_raw)
  let image = @Roapi.ro_activate_instance("Microsoft.UI.Xaml.Controls.Image")
  ignore(c_image_set_stretch(image.raw(), winui3_image_stretch(Contain)))
  let tb_raw = @Roapi.ro_activate_instance(
    "Microsoft.UI.Xaml.Controls.TextBlock",
  )
  let glyph = @Microsoft_UI_Xaml_Controls.ITextBlock::query(tb_raw)
  glyph.set_font_size(14.0)
  glyph.set_line_height(14.0)
  glyph.set_line_stacking_strategy(2)
  glyph.set_text_alignment(0)
  match self.icon_font {
    Some(ff) => glyph.set_font_family(ff) catch { _ => () }
    None => ()
  }
  @Microsoft_UI_Xaml.IFrameworkElement::query(tb_raw).set_vertical_alignment(
    @Microsoft_UI_Xaml.VerticalAlignment::Center,
  )
  border.set_child(@Microsoft_UI_Xaml.IUIElement::query(image))
  (
    WImage(border, image, glyph),
    @Microsoft_UI_Xaml.IUIElement::query(border_raw),
    @Microsoft_UI_Xaml.IFrameworkElement::query(border_raw),
  )
}

///|
/// Apply `HostProp::ImageSource` to an `Image` node.
fn WinUI3Surface::set_image_source(
  self : WinUI3Surface,
  node : WinUI3Node,
  src : @UiHostCore.ImageSource,
) -> Unit {
  guard node.widget is WImage(border, image, glyph) else { return }
  match winui3_image_glyph(src, self.icon_font is Some(_)) {
    Some(text) => {
      node.symbol = match src {
        Symbol(sym) => sym
        _ => ""
      }
      glyph.set_text(text) catch {
        _ => ()
      }
      ignore(c_image_clear(image.raw()))
      border.set_child(@Microsoft_UI_Xaml.IUIElement::query(glyph.as_com())) catch {
        _ => ()
      }
      self.sync_image_glyph_size(node)
      self.apply_semantic_color(node)
    }
    None => {
      let was_glyph = !node.symbol.is_empty()
      node.symbol = ""
      if was_glyph {
        border.set_child(@Microsoft_UI_Xaml.IUIElement::query(image)) catch {
          _ => ()
        }
      }
      let hr = self.load_image_bitmap(image, src)
      if hr < 0 {
        ignore(c_image_clear(image.raw()))
      }
    }
  }
}

///|
/// Decode `src` into a new `BitmapImage` and assign it to `image`; returns
/// the HRESULT (`< 0` on failure, the Image is then cleared by the caller).
fn WinUI3Surface::load_image_bitmap(
  _self : WinUI3Surface,
  image : @Win32Runtime.ComPtr,
  src : @UiHostCore.ImageSource,
) -> Int32 {
  let empty = match src {
    RawBytes(b) => b.length() == 0
    FilePath(p) => p.is_empty()
    Symbol(_) => true
  }
  if empty {
    return c_image_clear(image.raw())
  }
  let bitmap = @Roapi.ro_activate_instance(
    "Microsoft.UI.Xaml.Media.Imaging.BitmapImage",
  ) catch {
    _ => return -2147467259 // E_FAIL
  }
  let hr = match src {
    RawBytes(b) => c_image_set_bytes(image.raw(), bitmap.raw(), b, b.length())
    FilePath(p) => c_image_set_file(image.raw(), bitmap.raw(), p, p.length())
    Symbol(_) => 0
  }
  // The Image holds its own reference to the BitmapImage now.
  ignore(bitmap.release())
  @Win32Runtime.keep_alive_com(image)
  hr
}

///|
/// Symbol glyphs fill the node's frame (`min(w, h)`), like `Icon` sized by
/// its font size.
fn WinUI3Surface::sync_image_glyph_size(
  _self : WinUI3Surface,
  node : WinUI3Node,
) -> Unit {
  guard node.widget is WImage(_, _, glyph) && !node.symbol.is_empty() else {
    return
  }
  let side = node.frame_w.min(node.frame_h)
  let sz = if side >= 6.0 { side } else { 14.0 }
  glyph.set_font_size(sz) catch {
    _ => ()
  }
  glyph.set_line_height(sz) catch {
    _ => ()
  }
}
