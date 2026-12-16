///|
/// SF Symbol names to Segoe Fluent Icons glyphs (with Unicode fallbacks), shared
/// by `HostWinUI3`. Pure data, no platform FFI.

///|
/// Shortlex-sorted `(symbol_name, segoe_fluent_glyph, unicode_fallback)` table
/// matching MoonBit's `String::compare` order. Verified by `icons_wbtest.mbt`.
let sf_symbol_segoe : ReadOnlyArray[(String, String, String)] = [
  ("cpu", "\u{E950}", "\u{25A3}"),
  ("doc", "\u{E8A5}", "\u{25A4}"),
  ("eye", "\u{E7B3}", "\u{25CE}"),
  ("map", "\u{E707}", "\u{25C8}"),
  ("pin", "\u{E718}", "\u{25C6}"),
  ("tag", "\u{E8EC}", "#"),
  ("bell", "\u{EA8F}", "\u{25CF}"),
  ("bolt", "\u{E945}", "\u{26A1}"),
  ("gear", "\u{E713}", "\u{2699}"),
  ("link", "\u{E71B}", "\u{26D3}"),
  ("lock", "\u{E72E}", "\u{25A0}"),
  ("moon", "\u{E708}", "\u{263E}"),
  ("play", "\u{E768}", "\u{25B6}"),
  ("plus", "\u{E710}", "+"),
  ("star", "\u{E734}", "\u{2605}"),
  ("stop", "\u{E71A}", "\u{25A0}"),
  ("tram", "\u{EB4D}", "\u{25A0}"),
  ("tray", "\u{E715}", "\u{25A1}"),
  ("wifi", "\u{E701}", "\u{25D4}"),
  ("clock", "\u{E823}", "\u{25F7}"),
  ("ferry", "\u{E709}", "\u{25C7}"),
  ("globe", "\u{E774}", "\u{25CE}"),
  ("heart", "\u{EB51}", "\u{2665}"),
  ("house", "\u{E80F}", "\u{2302}"),
  ("minus", "\u{E738}", "\u{2212}"),
  ("pause", "\u{E769}", "\u{23F8}"),
  ("trash", "\u{E74D}", "\u{2716}"),
  ("xmark", "\u{E711}", "\u{2715}"),
  ("circle", "\u{EA3A}", "\u{25CB}"),
  ("folder", "\u{E8B7}", "\u{25A3}"),
  ("pencil", "\u{E70F}", "\u{270E}"),
  ("person", "\u{E77B}", "\u{25CF}"),
  ("safari", "\u{E707}", "\u{25CE}"),
  ("message", "\u{E8BD}", "\u{25CB}"),
  ("network", "\u{E968}", "\u{25CE}"),
  ("sun.max", "\u{E706}", "\u{2600}"),
  ("arrow.up", "\u{E70E}", "\u{25B4}"),
  ("bookmark", "\u{E8A4}", "\u{2605}"),
  ("calendar", "\u{E787}", "\u{25A6}"),
  ("doc.text", "\u{E8A5}", "\u{25A4}"),
  ("ellipsis", "\u{E712}", "\u{2026}"),
  ("envelope", "\u{E715}", "\u{2709}"),
  ("eye.fill", "\u{E7B3}", "\u{25CE}"),
  ("keyboard", "\u{E765}", "\u{2328}"),
  ("map.fill", "\u{E707}", "\u{25C8}"),
  ("person.2", "\u{E716}", "\u{25CF}"),
  ("pin.fill", "\u{E718}", "\u{25C6}"),
  ("sparkles", "\u{E734}", "\u{2728}"),
  ("tag.fill", "\u{E8EC}", "#"),
  ("terminal", "\u{E756}", ">_"),
  ("bell.fill", "\u{EA8F}", "\u{25CF}"),
  ("bolt.fill", "\u{E945}", "\u{26A1}"),
  ("chart.bar", "\u{E9D2}", "\u{25AE}"),
  ("checklist", "\u{E8FD}", "\u{2611}"),
  ("checkmark", "\u{E73E}", "\u{2713}"),
  ("eye.slash", "\u{ED1A}", "\u{25CB}"),
  ("gearshape", "\u{E713}", "\u{2699}"),
  ("lock.fill", "\u{E72E}", "\u{25A0}"),
  ("lock.open", "\u{E785}", "\u{25A1}"),
  ("moon.fill", "\u{E708}", "\u{263E}"),
  ("paperclip", "\u{E723}", "\u{2387}"),
  ("play.fill", "\u{E768}", "\u{25B6}"),
  ("rotate.3d", "\u{E7AD}", "\u{21BB}"),
  ("snowflake", "\u{E9CA}", "\u{2744}"),
  ("star.fill", "\u{E734}", "\u{2605}"),
  ("stop.fill", "\u{E71A}", "\u{25A0}"),
  ("tram.fill", "\u{EB4D}", "\u{25A0}"),
  ("tray.fill", "\u{E715}", "\u{25A1}"),
  ("tray.full", "\u{E715}", "\u{25A1}"),
  ("archivebox", "\u{E7B8}", "\u{25A2}"),
  ("arrow.down", "\u{E70D}", "\u{25BE}"),
  ("arrow.left", "\u{E76B}", "\u{2039}"),
  ("chevron.up", "\u{E70E}", "\u{25B4}"),
  ("clock.fill", "\u{E823}", "\u{25F7}"),
  ("doc.on.doc", "\u{E8C8}", "\u{2398}"),
  ("ferry.fill", "\u{E709}", "\u{25C7}"),
  ("fork.knife", "\u{ED56}", "\u{2726}"),
  ("heart.fill", "\u{EB51}", "\u{2665}"),
  ("house.fill", "\u{E80F}", "\u{2302}"),
  ("memorychip", "\u{E950}", "\u{25A3}"),
  ("mountain.2", "\u{E909}", "\u{25B2}"),
  ("pause.fill", "\u{E769}", "\u{23F8}"),
  ("trash.fill", "\u{E74D}", "\u{2716}"),
  ("arrow.right", "\u{E76C}", "\u{203A}"),
  ("bubble.left", "\u{E8BD}", "\u{25CB}"),
  ("folder.fill", "\u{E8B7}", "\u{25A3}"),
  ("info.circle", "\u{E946}", "\u{2139}"),
  ("list.bullet", "\u{E8FD}", "\u{2611}"),
  ("person.fill", "\u{E77B}", "\u{25CF}"),
  ("plus.circle", "\u{E710}", "+"),
  ("speedometer", "\u{EC4A}", "\u{25D4}"),
  ("water.waves", "\u{E701}", "\u{2248}"),
  ("chevron.down", "\u{E70D}", "\u{25BE}"),
  ("chevron.left", "\u{E76B}", "\u{2039}"),
  ("message.fill", "\u{E8BD}", "\u{25CB}"),
  ("minus.circle", "\u{E738}", "\u{2212}"),
  ("sidebar.left", "\u{E700}", "\u{2630}"),
  ("sun.max.fill", "\u{E706}", "\u{2600}"),
  ("xmark.circle", "\u{E711}", "\u{2715}"),
  ("bookmark.fill", "\u{E8A4}", "\u{2605}"),
  ("chevron.right", "\u{E76C}", "\u{203A}"),
  ("circle.dotted", "\u{EA3A}", "\u{25CB}"),
  ("doc.text.fill", "\u{E8A5}", "\u{25A4}"),
  ("envelope.fill", "\u{E715}", "\u{2709}"),
  ("person.2.fill", "\u{E716}", "\u{25CF}"),
  ("person.circle", "\u{E77B}", "\u{25CF}"),
  ("recordingtape", "\u{E7C8}", "\u{25C9}"),
  ("speaker.slash", "\u{E74F}", "\u{2715}"),
  ("chart.bar.fill", "\u{E9D2}", "\u{25AE}"),
  ("eye.slash.fill", "\u{ED1A}", "\u{25CB}"),
  ("gearshape.fill", "\u{E713}", "\u{2699}"),
  ("lock.open.fill", "\u{E785}", "\u{25A1}"),
  ("speaker.wave.2", "\u{E767}", "\u{266A}"),
  ("speaker.wave.3", "\u{E767}", "\u{266A}"),
  ("wand.and.stars", "\u{E734}", "\u{2728}"),
  ("archivebox.fill", "\u{E7B8}", "\u{25A2}"),
  ("arrow.clockwise", "\u{E72C}", "\u{21BB}"),
  ("compass.drawing", "\u{E707}", "\u{25CE}"),
  ("ellipsis.circle", "\u{E712}", "\u{2026}"),
  ("magnifyingglass", "\u{E721}", "\u{2315}"),
  ("mountain.2.fill", "\u{E909}", "\u{25B2}"),
  ("square.grid.2x2", "\u{F0E2}", "\u{25A6}"),
  ("textformat.size", "\u{E8D2}", "Aa"),
  ("building.columns", "\u{E80F}", "\u{2302}"),
  ("checkmark.circle", "\u{E73E}", "\u{2713}"),
  ("checkmark.shield", "\u{EA18}", "\u{2713}"),
  ("doc.on.clipboard", "\u{E8C8}", "\u{2398}"),
  ("info.circle.fill", "\u{E946}", "\u{2139}"),
  ("plus.circle.fill", "\u{E710}", "+"),
  ("line.3.horizontal", "\u{E700}", "\u{2630}"),
  ("minus.circle.fill", "\u{E738}", "\u{2212}"),
  ("square.and.pencil", "\u{E70F}", "\u{270E}"),
  ("waveform.path.ecg", "\u{E9D9}", "\u{223F}"),
  ("xmark.circle.fill", "\u{E711}", "\u{2715}"),
  ("square.3.layers.3d", "\u{E81E}", "\u{25A7}"),
  ("questionmark.circle", "\u{E897}", "?"),
  ("slider.horizontal.3", "\u{E9E9}", "\u{2699}"),
  ("square.and.arrow.up", "\u{E72D}", "\u{2197}"),
  ("tray.and.arrow.down", "\u{E74E}", "\u{2193}"),
  ("checkmark.circle.fill", "\u{E73E}", "\u{2713}"),
  ("square.and.arrow.down", "\u{E74E}", "\u{2193}"),
  ("circle.lefthalf.filled", "\u{EA3A}", "\u{25D0}"),
  ("exclamationmark.circle", "\u{E783}", "!"),
  ("exclamationmark.octagon", "\u{E783}", "!"),
  ("exclamationmark.triangle", "\u{E7BA}", "\u{26A0}"),
  ("arrow.triangle.2.circlepath", "\u{E72C}", "\u{21BB}"),
  ("exclamationmark.triangle.fill", "\u{E7BA}", "\u{26A0}"),
  ("chevron.left.forwardslash.chevron.right", "\u{E756}", ">_"),
]

///|
/// Map an SF Symbol name to a Segoe Fluent Icons glyph codepoint string (or a
/// crisp Unicode fallback when rendered with Segoe UI / fallback fonts).
///
/// The returned tuple `(segoe_fluent_glyph, unicode_fallback)` lets Windows
/// labels/buttons to pick the Segoe Fluent Icons Private Use Area glyph when
/// using the `Segoe Fluent Icons` / `Segoe MDL2 Assets` font, or fall back to
/// universally supported Unicode symbols on standard `Segoe UI` controls.
pub fn sf_symbol_to_segoe_pair(symbol : String) -> (String, String) {
  if symbol.is_empty() {
    return ("", "")
  }
  let mut lo = 0
  let mut hi = sf_symbol_segoe.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let (k, segoe, fallback) = sf_symbol_segoe[mid]
    let cmp = symbol.compare(k)
    if cmp == 0 {
      return (segoe, fallback)
    } else if cmp < 0 {
      hi = mid
    } else {
      lo = mid + 1
    }
  }
  (symbol, symbol)
}

///|
/// Map an SF Symbol name to a Unicode fallback glyph suitable for standard
/// `Segoe UI` controls (buttons, labels, menu buttons).
pub fn sf_symbol_to_unicode_fallback(symbol : String) -> String {
  sf_symbol_to_segoe_pair(symbol).1
}

///|
/// Map an SF Symbol name to a Segoe Fluent Icons PUA glyph string.
pub fn sf_symbol_to_segoe_glyph(symbol : String) -> String {
  sf_symbol_to_segoe_pair(symbol).0
}
