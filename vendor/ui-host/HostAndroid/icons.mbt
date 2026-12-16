///|
/// Pure Android display, MeasureSpec, color palette, icon glyph, and wire
/// parsing helpers. Safe to call and unit-test on non-Android host platforms
/// without an attached JVM.

///|
/// Return `true` when running inside an active Android NDK/JNI runtime, and
/// `false` on desktop/CI hosts where no JVM is attached.
pub fn is_android_runtime() -> Bool {
  @JniRuntime.is_android()
}

///|
/// Sanitize a display density multiplier so zero or negative inputs fall back
/// cleanly to `1.0`.
pub fn sanitize_density(density : Double) -> Double {
  if density > 0.0 {
    density
  } else {
    1.0
  }
}

///|
/// Convert logical density-independent pixels (`dp`) into physical Android
/// pixels (`px`) using `density`.
pub fn dp_to_px(dp : Double, density : Double) -> Int32 {
  let d = sanitize_density(density)
  (dp * d).round().to_int()
}

///|
/// Convert physical Android pixels (`px`) back into logical `dp` using
/// `density`.
pub fn px_to_dp(px : Int32, density : Double) -> Double {
  let d = sanitize_density(density)
  px.to_double() / d
}

///|
/// Pack a size (0..0x3FFFFFFF) and mode (`UNSPECIFIED = 0`,
/// `EXACTLY = 0x40000000`, `AT_MOST = -0x80000000`) into an Android
/// `View.MeasureSpec` 32-bit bitmask without requiring a live JVM.
pub fn measure_spec_make(size : Int32, mode : Int32) -> Int32 {
  let clamped = if size < 0 { 0 } else { size & 0x3FFFFFFF }
  let masked_mode = mode & -1073741824
  clamped | masked_mode
}

///|
/// Extract the 30-bit pixel size field from an Android `View.MeasureSpec`.
pub fn measure_spec_size(spec : Int32) -> Int32 {
  spec & 0x3FFFFFFF
}

///|
/// Extract the 2-bit mode field (`UNSPECIFIED`, `EXACTLY`, or `AT_MOST`) from
/// an Android `View.MeasureSpec`.
pub fn measure_spec_mode(spec : Int32) -> Int32 {
  spec & -1073741824
}

///|
/// Clamp a floating-point value to the inclusive range `[lo, hi]`.
pub fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// Resolve a `@UiHostCore.SurfaceToken` to an Android 32-bit ARGB color integer
/// for the requested Light (`dark = false`) or Dark (`dark = true`) scheme.
pub fn surface_argb(
  token : @UiHostCore.SurfaceToken,
  dark~ : Bool = false,
) -> Int32 {
  if dark {
    match token {
      None => 0x00000000
      Window => (0xFF14161A : UInt32).reinterpret_as_int()
      Sidebar => (0xFF1B1E24 : UInt32).reinterpret_as_int()
      Toolbar => (0xFF1F232A : UInt32).reinterpret_as_int()
      Card => (0xFF232730 : UInt32).reinterpret_as_int()
      SubtleCard => (0xFF2A2F3A : UInt32).reinterpret_as_int()
      SelectedRow => (0xFF23395B : UInt32).reinterpret_as_int()
      Banner => (0xFF1F334D : UInt32).reinterpret_as_int()
      Popover => (0xFF262B35 : UInt32).reinterpret_as_int()
    }
  } else {
    match token {
      None => 0x00000000
      Window => (0xFFF6F7F9 : UInt32).reinterpret_as_int()
      Sidebar => (0xFFECEFF4 : UInt32).reinterpret_as_int()
      Toolbar => (0xFFF1F3F6 : UInt32).reinterpret_as_int()
      Card => (0xFFFFFFFF : UInt32).reinterpret_as_int()
      SubtleCard => (0xFFF0F2F6 : UInt32).reinterpret_as_int()
      SelectedRow => (0xFFDCE8FC : UInt32).reinterpret_as_int()
      Banner => (0xFFE3EEFF : UInt32).reinterpret_as_int()
      Popover => (0xFFFFFFFF : UInt32).reinterpret_as_int()
    }
  }
}

///|
/// Resolve a `@UiHostCore.ColorToken` to an Android 32-bit ARGB color integer
/// for Light or Dark mode.
pub fn color_argb(
  token : @UiHostCore.ColorToken,
  dark~ : Bool = false,
) -> Int32 {
  if dark {
    match token {
      Primary => (0xFFF3F5F8 : UInt32).reinterpret_as_int()
      Secondary => (0xFFB0B8C5 : UInt32).reinterpret_as_int()
      Tertiary => (0xFF7E8796 : UInt32).reinterpret_as_int()
      Accent => (0xFF5C9DFF : UInt32).reinterpret_as_int()
      Blue => (0xFF60A5FA : UInt32).reinterpret_as_int()
      Green => (0xFF4ADE80 : UInt32).reinterpret_as_int()
      Orange => (0xFFFB923C : UInt32).reinterpret_as_int()
      Teal => (0xFF2DD4BF : UInt32).reinterpret_as_int()
      Purple => (0xFFC084FC : UInt32).reinterpret_as_int()
      Pink => (0xFFF472B6 : UInt32).reinterpret_as_int()
      Danger => (0xFFF87171 : UInt32).reinterpret_as_int()
    }
  } else {
    match token {
      Primary => (0xFF171A21 : UInt32).reinterpret_as_int()
      Secondary => (0xFF5B6472 : UInt32).reinterpret_as_int()
      Tertiary => (0xFF8A94A6 : UInt32).reinterpret_as_int()
      Accent => (0xFF1A73E8 : UInt32).reinterpret_as_int()
      Blue => (0xFF2563EB : UInt32).reinterpret_as_int()
      Green => (0xFF16A34A : UInt32).reinterpret_as_int()
      Orange => (0xFFEA580C : UInt32).reinterpret_as_int()
      Teal => (0xFF0D9488 : UInt32).reinterpret_as_int()
      Purple => (0xFF9333EA : UInt32).reinterpret_as_int()
      Pink => (0xFFDB2777 : UInt32).reinterpret_as_int()
      Danger => (0xFFDC2626 : UInt32).reinterpret_as_int()
    }
  }
}

///|
/// Default 1dp hairline border / divider ARGB color for Light or Dark mode.
pub fn border_argb(dark~ : Bool = false) -> Int32 {
  if dark {
    (0xFF343B48 : UInt32).reinterpret_as_int()
  } else {
    (0xFFD5DBE4 : UInt32).reinterpret_as_int()
  }
}

///|
/// Shortlex-sorted `(symbol_name, unicode_glyph)` table for zero-allocation
/// O(log N) binary search. Verified by `icons_wbtest.mbt`.
let android_sf_symbol_glyphs : ReadOnlyArray[(String, String)] = [
  ("cpu", "▣"),
  ("doc", "📄"),
  ("eye", "👁"),
  ("map", "🗺"),
  ("pin", "📌"),
  ("tag", "🏷"),
  ("bell", "🔔"),
  ("bolt", "⚡"),
  ("gear", "⚙"),
  ("link", "🔗"),
  ("lock", "🔒"),
  ("moon", "☾"),
  ("play", "▶"),
  ("plus", "+"),
  ("star", "★"),
  ("stop", "■"),
  ("tram", "🚊"),
  ("tray", "📥"),
  ("wifi", "📶"),
  ("clock", "🕒"),
  ("globe", "🗺"),
  ("heart", "♥"),
  ("house", "⌂"),
  ("minus", "−"),
  ("pause", "⏸"),
  ("trash", "🗑"),
  ("xmark", "✕"),
  ("circle", "○"),
  ("folder", "📁"),
  ("mappin", "📍"),
  ("pencil", "✎"),
  ("person", "👤"),
  ("message", "💬"),
  ("sun.max", "☀"),
  ("airplane", "✈"),
  ("arrow.up", "↑"),
  ("bookmark", "🔖"),
  ("calendar", "📅"),
  ("doc.text", "📄"),
  ("ellipsis", "⋯"),
  ("envelope", "✉"),
  ("eye.fill", "👁"),
  ("location", "📍"),
  ("map.fill", "🗺"),
  ("person.2", "👥"),
  ("pin.fill", "📌"),
  ("sparkles", "✦"),
  ("tag.fill", "🏷"),
  ("terminal", ">_"),
  ("bell.fill", "🔔"),
  ("bolt.fill", "⚡"),
  ("chart.bar", "📊"),
  ("checklist", "☰"),
  ("checkmark", "✓"),
  ("eye.slash", "⊘"),
  ("gearshape", "⚙"),
  ("lock.fill", "🔒"),
  ("lock.open", "🔓"),
  ("moon.fill", "☾"),
  ("paperclip", "📎"),
  ("play.fill", "▶"),
  ("snowflake", "❄"),
  ("star.fill", "★"),
  ("stop.fill", "■"),
  ("tram.fill", "🚊"),
  ("tray.fill", "📥"),
  ("tray.full", "📥"),
  ("archivebox", "🗄"),
  ("arrow.down", "↓"),
  ("arrow.left", "←"),
  ("chevron.up", "⌃"),
  ("clock.fill", "🕒"),
  ("doc.on.doc", "📋"),
  ("heart.fill", "♥"),
  ("house.fill", "⌂"),
  ("memorychip", "▣"),
  ("mountain.2", "⛰"),
  ("pause.fill", "⏸"),
  ("trash.fill", "🗑"),
  ("arrow.right", "→"),
  ("bubble.left", "💬"),
  ("circle.fill", "●"),
  ("folder.fill", "📁"),
  ("info.circle", "ℹ"),
  ("list.bullet", "☰"),
  ("person.fill", "👤"),
  ("plus.circle", "+"),
  ("water.waves", "🌊"),
  ("chevron.down", "⌄"),
  ("chevron.left", "‹"),
  ("message.fill", "💬"),
  ("minus.circle", "−"),
  ("sidebar.left", "☰"),
  ("sun.max.fill", "☀"),
  ("xmark.circle", "✕"),
  ("bookmark.fill", "🔖"),
  ("chevron.right", "›"),
  ("circle.dotted", "◌"),
  ("doc.text.fill", "📄"),
  ("envelope.fill", "✉"),
  ("location.fill", "📍"),
  ("person.2.fill", "👥"),
  ("person.circle", "👤"),
  ("speaker.slash", "🔇"),
  ("chart.bar.fill", "📊"),
  ("eye.slash.fill", "⊘"),
  ("gearshape.fill", "⚙"),
  ("lock.open.fill", "🔓"),
  ("speaker.wave.2", "🔊"),
  ("speaker.wave.3", "🔊"),
  ("wand.and.stars", "✦"),
  ("archivebox.fill", "🗄"),
  ("arrow.clockwise", "↻"),
  ("ellipsis.circle", "⋯"),
  ("magnifyingglass", "🔍"),
  ("mountain.2.fill", "⛰"),
  ("square.grid.2x2", "⊞"),
  ("textformat.size", "Aa"),
  ("building.columns", "🏛"),
  ("checkmark.circle", "✓"),
  ("doc.on.clipboard", "📋"),
  ("info.circle.fill", "ℹ"),
  ("plus.circle.fill", "+"),
  ("line.3.horizontal", "☰"),
  ("minus.circle.fill", "−"),
  ("square.and.pencil", "✎"),
  ("xmark.circle.fill", "✕"),
  ("mappin.and.ellipse", "📍"),
  ("questionmark.circle", "?"),
  ("slider.horizontal.3", "⚙"),
  ("square.and.arrow.up", "⬆"),
  ("tray.and.arrow.down", "⬇"),
  ("checkmark.circle.fill", "✓"),
  ("square.and.arrow.down", "⬇"),
  ("circle.lefthalf.filled", "◐"),
  ("exclamationmark.circle", "!"),
  ("exclamationmark.octagon", "!"),
  ("exclamationmark.triangle", "⚠"),
  ("arrow.triangle.2.circlepath", "↻"),
  ("exclamationmark.triangle.fill", "⚠"),
  ("chevron.left.forwardslash.chevron.right", ">_"),
]

///|
/// Map a semantic SF Symbol name to a crisp Unicode glyph for Android
/// `TextView` / `Button` / `Image` symbol rendering.
pub fn sf_symbol_to_glyph(symbol : StringView) -> String {
  let slen = symbol.length()
  if slen == 0 {
    return ""
  }
  let mut lo = 0
  let mut hi = android_sf_symbol_glyphs.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let (k, v) = android_sf_symbol_glyphs[mid]
    let klen = k.length()
    let cmp = if slen != klen {
      slen.compare(klen)
    } else {
      symbol.lexical_compare(k[:])
    }
    if cmp == 0 {
      return v
    } else if cmp < 0 {
      hi = mid
    } else {
      lo = mid + 1
    }
  }
  symbol.to_owned()
}

///|
/// Map a haptic token string (`"generic"`, `"alignment"`, `"level_change"`,
/// `"selection"`, `"impact"`) to an Android `HapticFeedbackConstants` code.
pub fn haptic_token_to_android_constant(token : StringView) -> Int32 {
  match token {
    "selection" => @AndroidView.HapticFeedbackConstants_CLOCK_TICK
    "alignment" => @AndroidView.HapticFeedbackConstants_SEGMENT_TICK
    "level_change" => @AndroidView.HapticFeedbackConstants_TEXT_HANDLE_MOVE
    "impact" => @AndroidView.HapticFeedbackConstants_CONFIRM
    _ => @AndroidView.HapticFeedbackConstants_VIRTUAL_KEY
  }
}

///|
/// Parse a `set_selection` host-effect payload `"start,end"` into a validated
/// `(start, end)` range clamped to non-negative indices.
pub fn parse_selection_range(arg : StringView) -> (Int32, Int32)? {
  let parts : Array[StringView] = []
  for p in arg.split(",") {
    parts.push(p)
  }
  if parts.length() != 2 {
    return None
  }
  match
    (
      @UiHostCore.parse_double_wire(parts[0]),
      @UiHostCore.parse_double_wire(parts[1]),
    ) {
    (Some(s), Some(e)) => {
      let start = s.to_int().max(0)
      let end = e.to_int().max(start)
      Some((start, end))
    }
    _ => None
  }
}

///|
/// Parse a `native_share` host-effect JSON payload `{"text","title","url"}`
/// (with raw string fallback) into `(subject, body)`.
pub fn parse_share_payload(arg : String) -> (String, String) {
  let parsed : @json.Json? = Some(@json.parse(arg)) catch { _ => None }
  match parsed {
    Some(Object(m)) => {
      let text = match m.get("text") {
        Some(String(s)) => s
        _ => ""
      }
      let title = match m.get("title") {
        Some(String(s)) => s
        _ => ""
      }
      let url = match m.get("url") {
        Some(String(s)) => s
        _ => ""
      }
      let body = if url.is_empty() {
        text
      } else if text.is_empty() {
        url
      } else {
        text + "\n" + url
      }
      (title, body)
    }
    _ => ("", arg)
  }
}

///|
/// Split a `native_alert` host-effect payload `"title\nmessage"` into
/// `(title, message)`.
pub fn parse_alert_payload(arg : StringView) -> (String, String) {
  let parts : Array[StringView] = []
  for p in arg.split("\n") {
    parts.push(p)
  }
  if parts.is_empty() {
    ("", "")
  } else if parts.length() == 1 {
    (parts[0].to_owned(), "")
  } else {
    let title = parts[0].to_owned()
    let buf = StringBuilder()
    for i = 1; i < parts.length(); i = i + 1 {
      if i > 1 {
        buf.write_string("\n")
      }
      buf.write_string(parts[i].to_owned())
    }
    (title, buf.to_string())
  }
}
