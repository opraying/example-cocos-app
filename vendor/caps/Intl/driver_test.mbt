///|
test "BCP-47 parsing, NumberFormat, DateTimeFormat, PluralRules, Collator, DisplayNames, RelativeTime, ListFormat" {
  let intl : &@intl.IntlDriver = @intl.FallbackIntlDriver::new()

  let zh = @intl.parse_bcp47("zh_hans_cn-u-nu-latn")
  assert_eq(zh.raw, "zh-Hans-CN")
  assert_eq(zh.language, "zh")
  assert_eq(zh.script, Some("Hans"))
  assert_eq(zh.region, Some("CN"))
  assert_eq(zh.extensions.get("nu"), Some("latn"))

  let bad : Result[@intl.LocaleId, @intl.IntlError] = Ok(
    @intl.parse_bcp47("123-bad"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad is Err(@intl.IntlError::InvalidLocale(_)))

  let en_us = @intl.parse_bcp47("en-US")
  let de_de = @intl.parse_bcp47("de-DE")
  let ru_ru = @intl.parse_bcp47("ru-RU")
  let ar_sa = @intl.parse_bcp47("ar-SA")

  assert_eq(
    intl.format_number(en_us, @intl.NumberFormatOptions::default(), 1234567.89),
    "1,234,567.89",
  )
  assert_eq(
    intl.format_number(
      de_de,
      {
        style: @intl.Currency("EUR"),
        use_grouping: true,
        minimum_fraction_digits: 2,
        maximum_fraction_digits: 2,
      },
      1234.5,
    ),
    "€1.234,50",
  )
  assert_eq(
    intl.format_number(
      en_us,
      {
        style: @intl.Percent,
        use_grouping: false,
        minimum_fraction_digits: 1,
        maximum_fraction_digits: 1,
      },
      0.425,
    ),
    "42.5%",
  )

  // 2026-11-23T00:00:00Z = 1795392000000 ms
  assert_eq(
    intl.format_date_time(
      en_us,
      { date_style: @intl.Iso8601, include_time: true, },
      1795392000000L,
    ),
    "2026-11-23 00:00:00",
  )
  assert_eq(
    intl.format_date_time(
      en_us,
      @intl.DateTimeFormatOptions::default(),
      1795392000000L,
    ),
    "11/23/2026",
  )
  assert_eq(
    intl.format_date_time(
      zh,
      { date_style: @intl.Medium, include_time: false, },
      1795392000000L,
    ),
    "2026年11月23日",
  )

  // PluralRules cardinal + ordinal + range
  assert_eq(intl.select_plural(en_us, @intl.Cardinal, 1.0), @intl.One)
  assert_eq(intl.select_plural(en_us, @intl.Cardinal, 2.0), @intl.Other)
  assert_eq(intl.select_plural(en_us, @intl.Ordinal, 3.0), @intl.Few)
  assert_eq(intl.select_plural(ru_ru, @intl.Cardinal, 2.0), @intl.Few)
  assert_eq(intl.select_plural(ru_ru, @intl.Cardinal, 5.0), @intl.Many)
  assert_eq(intl.select_plural(ar_sa, @intl.Cardinal, 0.0), @intl.Zero)
  assert_eq(intl.select_plural(ar_sa, @intl.Cardinal, 2.0), @intl.Two)
  assert_eq(intl.select_plural(zh, @intl.Cardinal, 1.0), @intl.Other)
  assert_eq(
    intl.select_plural_range(en_us, @intl.Cardinal, 1.0, 2.0),
    @intl.Other,
  )
  assert_eq(intl.plural_categories(ar_sa, @intl.Cardinal).length(), 6)

  // Collator (numeric + case)
  assert_eq(
    intl.compare_strings(
      en_us,
      { sensitivity: @intl.Variant, numeric: true, },
      "item2",
      "item10",
    ),
    -1,
  )
  assert_eq(
    intl.compare_strings(
      en_us,
      { sensitivity: @intl.Base, numeric: false, },
      "Café",
      "cafe",
    ),
    0,
  )

  // DisplayNames, RelativeTimeFormat, ListFormat
  assert_eq(
    intl.display_name(
      en_us,
      { kind: @intl.Region, style: @intl.Long, fallback_none: true, },
      "JP",
    ),
    Some("Japan"),
  )
  assert_eq(
    intl.format_relative_time(
      en_us,
      { style: @intl.Long, numeric_always: false, },
      -1.0,
      @intl.Day,
    ),
    "yesterday",
  )
  assert_eq(
    intl.format_list(
      en_us,
      { list_type: @intl.Conjunction, style: @intl.Long, },
      ["apples", "oranges", "bananas"],
    ),
    "apples, oranges, and bananas",
  )
}

///|
test "UAX #29 Segmenter fallback handles UTF-16 surrogates, emoji ZWJ, flags, CRLF, words, and sentences" {
  let seg : &@intl.SegmenterDriver = @intl.UnicodeSegmenterFallback::new()
  let en = @intl.parse_bcp47("en-US")

  // Graphemes: ASCII + CRLF + Emoji ZWJ + pair of Regional Indicator flags
  let text = "a\r\n👩‍🔬🇺🇸🇬🇧"
  let g = seg.boundaries(@intl.Grapheme, en, text)
  assert_eq(g.length(), 5)
  assert_eq(g[0].segment, "a")
  assert_eq((g[0].start_utf16, g[0].end_utf16), (0, 1))
  assert_eq(g[1].segment, "\r\n")
  assert_eq((g[1].start_utf16, g[1].end_utf16), (1, 3))
  assert_eq(g[2].segment, "👩‍🔬") // U+1F469 (2) + U+200D (1) + U+1F52C (2) = 5 UTF-16 units
  assert_eq((g[2].start_utf16, g[2].end_utf16), (3, 8))
  assert_eq(g[3].segment, "🇺🇸") // 4 UTF-16 units
  assert_eq((g[3].start_utf16, g[3].end_utf16), (8, 12))
  assert_eq(g[4].segment, "🇬🇧") // 4 UTF-16 units
  assert_eq((g[4].start_utf16, g[4].end_utf16), (12, 16))

  // Words + packed word wire format (end * 2 + is_word_like)
  let w = seg.boundaries(@intl.Word, en, "Don't stop, 42.5!")
  let word_texts : Array[String] = []
  let likes : Array[Bool] = []
  for item in w {
    word_texts.push(item.segment)
    likes.push(item.is_word_like)
  }
  assert_eq(word_texts, ["Don't", " ", "stop", ",", " ", "42.5", "!"])
  assert_eq(likes, [true, false, true, false, false, true, false])
  let packed = @intl.pack_caps_word_ends(@intl.Word, w)
  // "Don't" ends at 5 (word-like => 11); " " ends at 6 (not word-like => 12)
  assert_eq(packed[0], 11)
  assert_eq(packed[1], 12)

  // Sentences (keeps decimals intact, splits on terminal punctuation + space)
  let s = seg.boundaries(
    @intl.Sentence,
    en,
    "Pi is 3.14 today. Did you test it? Yes!",
  )
  assert_eq(s.length(), 3)
  assert_eq(s[0].segment, "Pi is 3.14 today. ")
  assert_eq(s[1].segment, "Did you test it? ")
  assert_eq(s[2].segment, "Yes!")

  // Confirm all 5 opraying/* target mappings are covered
  let mappings = @intl.platform_intl_mappings()
  assert_eq(mappings.length(), 5)
  for m in mappings {
    assert_true(m.retires_caps_intl_icu)
  }
}

///|
test "intl_cap_table and IntlSession support open/format/segmentWords/close and to_dts" {
  let mount = @intl.intl_cap_mount()
  let live = mount.instance()
  assert_eq(live.dispatch("canonicalLocale", [Str("en_us")]), Ok(Str("en-US")))
  assert_eq(
    live.dispatch("pluralCategory", [Str("en-US"), Number(2.0)]),
    Ok(Str("other")),
  )
  assert_eq(
    live.dispatch("segmentWords", [Str("en-US"), Str("Hello, world!")]),
    Ok(Int(5)),
  )
  let id = match
    live.dispatch("open", [
      Number(0.0),
      Str("en-US"),
      Number(0.0),
      Number(0.0),
      Number(0.0),
    ]) {
    Ok(Int(id)) => id
    _ => abort("unexpected intl.open")
  }
  assert_eq(
    live.dispatch_ordinal(2, [Number(id.to_double()), Number(1.0)]),
    Ok(Str("one")),
  )
  assert_eq(
    live.dispatch("relativeFormat", [
      Number(id.to_double()),
      Number(-1.0),
      Str("day"),
    ]),
    Ok(Str("yesterday")),
  )
  assert_eq(
    live.dispatch("listFormat", [Number(id.to_double()), Str("a\u{001f}b")]),
    Ok(Str("a and b")),
  )
  assert_true(live.dispatch("close", [Number(id.to_double())]) is Ok(Void))
  assert_true(
    live.dispatch("pluralSelect", [Number(id.to_double()), Number(1.0)])
    is Err({ code: NotFound, .. }),
  )
  let dts = @intl.intl_cap_table().to_dts()
  assert_true(dts.contains("export declare namespace intl {"))
  assert_true(dts.contains("function canonicalLocale(tag: string): string;"))

  let reload_id = match
    live.dispatch("open", [
      Number(0.0),
      Str("en-US"),
      Number(0.0),
      Number(0.0),
      Number(0.0),
    ]) {
    Ok(Int(hid)) => hid
    _ => abort("unexpected intl.open before reload")
  }
  live.reload()
  assert_true(
    live.dispatch("pluralSelect", [Number(reload_id.to_double()), Number(1.0)])
    is Err({ code: NotFound, .. }),
  )
  live.close()
}
