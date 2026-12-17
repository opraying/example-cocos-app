///|
/// Unified Intl and UAX #29 Segmenter driver contracts designed to retire
/// Apple-only `caps_intl_icu.c` (997 LOC) & `segmenter/bridge.c` (89 LOC)
/// and close the `HERMES_ENABLE_INTL=OFF` parity gap across all 6 targets.

///|
#derive(Eq, Debug)
pub(all) suberror IntlError {
  InvalidLocale(String)
  UnsupportedOption(String)
  UnsupportedGranularity(String)
  FormatFailed(String)
}

///|
pub impl Show for IntlError with fn output(self, logger) {
  let msg = match self {
    InvalidLocale(s) => "InvalidLocale(\{s})"
    UnsupportedOption(s) => "UnsupportedOption(\{s})"
    UnsupportedGranularity(s) => "UnsupportedGranularity(\{s})"
    FormatFailed(s) => "FormatFailed(\{s})"
  }
  logger.write_string(msg)
}

///|
#derive(Eq, Debug)
pub(all) struct LocaleId {
  raw : String
  language : String
  script : String?
  region : String?
  extensions : Map[String, String]
}

///|
fn ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    let cp = c.to_int()
    if cp >= 'A'.to_int() && cp <= 'Z'.to_int() {
      sb.write_char(Int32::unsafe_to_char(cp + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn ascii_upper(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    let cp = c.to_int()
    if cp >= 'a'.to_int() && cp <= 'z'.to_int() {
      sb.write_char(Int32::unsafe_to_char(cp - 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn ascii_title(s : String) -> String {
  let sb = StringBuilder()
  let mut first = true
  for c in s {
    let cp = c.to_int()
    if first {
      if cp >= 'a'.to_int() && cp <= 'z'.to_int() {
        sb.write_char(Int32::unsafe_to_char(cp - 32))
      } else {
        sb.write_char(c)
      }
      first = false
    } else if cp >= 'A'.to_int() && cp <= 'Z'.to_int() {
      sb.write_char(Int32::unsafe_to_char(cp + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn is_ascii_alpha(s : String) -> Bool {
  if s == "" {
    return false
  }
  for c in s {
    let cp = c.to_int()
    let ok = (cp >= 'a'.to_int() && cp <= 'z'.to_int()) ||
      (cp >= 'A'.to_int() && cp <= 'Z'.to_int())
    if !ok {
      return false
    }
  }
  true
}

///|
fn is_ascii_digit(s : String) -> Bool {
  if s == "" {
    return false
  }
  for c in s {
    let cp = c.to_int()
    if cp < '0'.to_int() || cp > '9'.to_int() {
      return false
    }
  }
  true
}

///|
fn is_ascii_alnum(s : String) -> Bool {
  if s == "" {
    return false
  }
  for c in s {
    let cp = c.to_int()
    let ok = (cp >= 'a'.to_int() && cp <= 'z'.to_int()) ||
      (cp >= 'A'.to_int() && cp <= 'Z'.to_int()) ||
      (cp >= '0'.to_int() && cp <= '9'.to_int())
    if !ok {
      return false
    }
  }
  true
}

///|
fn split_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for c in s {
    if c == sep {
      out.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(c)
    }
  }
  out.push(cur.to_string())
  out
}

///|
/// Parse and canonicalize a BCP-47 locale tag (including `-u-key-val` Unicode extensions).
pub fn parse_bcp47(tag : String) -> LocaleId raise IntlError {
  let trimmed = tag.trim().to_owned()
  if trimmed == "" {
    return {
      raw: "und",
      language: "und",
      script: None,
      region: None,
      extensions: {},
    }
  }
  // Normalize '_' to '-' so ICU ids like en_US also normalize cleanly.
  let norm_sb = StringBuilder()
  for c in trimmed {
    if c == '_' {
      norm_sb.write_char('-')
    } else {
      norm_sb.write_char(c)
    }
  }
  let parts = split_char(norm_sb.to_string(), '-')
  if parts.length() == 0 {
    raise IntlError::InvalidLocale(tag)
  }
  let lang = ascii_lower(parts[0])
  if !is_ascii_alpha(lang) || lang.length() < 2 || lang.length() > 3 {
    raise IntlError::InvalidLocale(tag)
  }
  let mut idx = 1
  let mut script : String? = None
  if idx < parts.length() &&
    parts[idx].length() == 4 &&
    is_ascii_alpha(parts[idx]) {
    script = Some(ascii_title(parts[idx]))
    idx = idx + 1
  }
  let mut region : String? = None
  if idx < parts.length() &&
    (
      (parts[idx].length() == 2 && is_ascii_alpha(parts[idx])) ||
      (parts[idx].length() == 3 && is_ascii_digit(parts[idx]))
    ) {
    region = Some(ascii_upper(parts[idx]))
    idx = idx + 1
  }
  let extensions : Map[String, String] = Map([])
  while idx < parts.length() {
    let part = ascii_lower(parts[idx])
    if !is_ascii_alnum(part) {
      raise IntlError::InvalidLocale(tag)
    }
    if part == "u" {
      idx = idx + 1
      while idx < parts.length() {
        let key = ascii_lower(parts[idx])
        if key.length() == 1 {
          break
        }
        if key.length() != 2 || !is_ascii_alnum(key) {
          raise IntlError::InvalidLocale(tag)
        }
        if idx + 1 < parts.length() && ascii_lower(parts[idx + 1]).length() > 2 {
          extensions.set(key, ascii_lower(parts[idx + 1]))
          idx = idx + 2
        } else {
          extensions.set(key, "true")
          idx = idx + 1
        }
      }
      continue
    }
    idx = idx + 1
  }
  let canonical = StringBuilder()
  canonical.write_string(lang)
  match script {
    Some(sc) => {
      canonical.write_char('-')
      canonical.write_string(sc)
    }
    None => ()
  }
  match region {
    Some(rg) => {
      canonical.write_char('-')
      canonical.write_string(rg)
    }
    None => ()
  }
  { raw: canonical.to_string(), language: lang, script, region, extensions, }
}

///|
#derive(Eq, Debug)
pub(all) enum NumberStyle {
  Decimal
  Currency(String)
  Percent
}

///|
#derive(Eq, Debug)
pub(all) struct NumberFormatOptions {
  style : NumberStyle
  use_grouping : Bool
  minimum_fraction_digits : Int32
  maximum_fraction_digits : Int32
}

///|
pub fn NumberFormatOptions::default() -> NumberFormatOptions {
  {
    style: Decimal,
    use_grouping: true,
    minimum_fraction_digits: 0,
    maximum_fraction_digits: 3,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum DateStyle {
  Short
  Medium
  Long
  Iso8601
}

///|
#derive(Eq, Debug)
pub(all) struct DateTimeFormatOptions {
  date_style : DateStyle
  include_time : Bool
}

///|
pub fn DateTimeFormatOptions::default() -> DateTimeFormatOptions {
  { date_style: Short, include_time: false, }
}

///|
#derive(Eq, Debug)
pub(all) enum PluralType {
  Cardinal
  Ordinal
}

///|
#derive(Eq, Debug)
pub(all) enum PluralCategory {
  Zero
  One
  Two
  Few
  Many
  Other
}

///|
pub fn PluralCategory::as_str(self : PluralCategory) -> String {
  match self {
    Zero => "zero"
    One => "one"
    Two => "two"
    Few => "few"
    Many => "many"
    Other => "other"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CollatorSensitivity {
  Base
  Accent
  Case
  Variant
}

///|
#derive(Eq, Debug)
pub(all) struct CollatorOptions {
  sensitivity : CollatorSensitivity
  numeric : Bool
}

///|
pub fn CollatorOptions::default() -> CollatorOptions {
  { sensitivity: Variant, numeric: false, }
}

///|
#derive(Eq, Debug)
pub(all) enum DisplayNameKind {
  Language
  Region
  Script
  Currency
  Calendar
  DateTimeField
}

///|
#derive(Eq, Debug)
pub(all) enum DisplayNameStyle {
  Long
  Short
  Narrow
}

///|
#derive(Eq, Debug)
pub(all) struct DisplayNamesOptions {
  kind : DisplayNameKind
  style : DisplayNameStyle
  fallback_none : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum RelativeTimeUnit {
  Year
  Quarter
  Month
  Week
  Day
  Hour
  Minute
  Second
}

///|
#derive(Eq, Debug)
pub(all) struct RelativeTimeFormatOptions {
  style : DisplayNameStyle
  numeric_always : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum ListFormatType {
  Conjunction
  Disjunction
  Unit
}

///|
#derive(Eq, Debug)
pub(all) struct ListFormatOptions {
  list_type : ListFormatType
  style : DisplayNameStyle
}

///|
#derive(Eq, Debug)
pub(all) enum SegmentGranularity {
  Grapheme
  Word
  Sentence
}

///|
#derive(Eq, Debug)
pub(all) struct SegmentBoundary {
  start_utf16 : Int32
  end_utf16 : Int32
  segment : String
  is_word_like : Bool
}

///|
/// Matches the host's `segment_boundaries` wire packing (`end * 2 + isWordLike` for words).
pub fn pack_caps_word_ends(
  granularity : SegmentGranularity,
  bounds : Array[SegmentBoundary],
) -> Array[Int32] {
  let out : Array[Int32] = []
  for b in bounds {
    match granularity {
      Word => {
        let like = if b.is_word_like { 1 } else { 0 }
        out.push(b.end_utf16 * 2 + like)
      }
      _ => out.push(b.end_utf16)
    }
  }
  out
}

///|
pub(open) trait IntlDriver {
  fn format_number(
    Self,
    locale : LocaleId,
    options : NumberFormatOptions,
    value : Double,
  ) -> String raise IntlError
  fn format_date_time(
    Self,
    locale : LocaleId,
    options : DateTimeFormatOptions,
    epoch_ms : Int64,
  ) -> String raise IntlError
  fn select_plural(
    Self,
    locale : LocaleId,
    plural_type : PluralType,
    value : Double,
  ) -> PluralCategory raise IntlError
  fn select_plural_range(
    Self,
    locale : LocaleId,
    plural_type : PluralType,
    start : Double,
    end : Double,
  ) -> PluralCategory raise IntlError
  fn plural_categories(Self, locale : LocaleId, plural_type : PluralType) -> Array[
    PluralCategory,
  ] raise IntlError
  fn compare_strings(
    Self,
    locale : LocaleId,
    options : CollatorOptions,
    a : String,
    b : String,
  ) -> Int32 raise IntlError
  fn display_name(
    Self,
    locale : LocaleId,
    options : DisplayNamesOptions,
    code : String,
  ) -> String? raise IntlError
  fn format_relative_time(
    Self,
    locale : LocaleId,
    options : RelativeTimeFormatOptions,
    value : Double,
    unit : RelativeTimeUnit,
  ) -> String raise IntlError
  fn format_list(
    Self,
    locale : LocaleId,
    options : ListFormatOptions,
    items : Array[String],
  ) -> String raise IntlError
}

///|
pub(open) trait SegmenterDriver {
  fn boundaries(
    Self,
    granularity : SegmentGranularity,
    locale : LocaleId,
    text : String,
  ) -> Array[SegmentBoundary] raise IntlError
}

///|
#derive(Eq, Debug)
pub(all) struct PlatformIntlMapping {
  target : String
  intl_api : String
  segmenter_api : String
  retires_caps_intl_icu : Bool
  sdk_gap : String
}

///|
pub fn platform_intl_mappings() -> Array[PlatformIntlMapping] {
  [
    {
      target: "macos/ios (opraying/objc2)",
      intl_api: "@Foundation.{NSNumberFormatter,NSDateFormatter,NSRelativeDateTimeFormatter,NSListFormatter,NSLocale} + @CoreFoundation.{CFLocale,CFNumberFormatter,CFDateFormatter}",
      segmenter_api: "@CoreFoundation.cf_string_tokenizer_create / advance_to_next_token / get_current_token_range + UnicodeSegmenterFallback for grapheme/word parity",
      retires_caps_intl_icu: true,
      sdk_gap: "PluralRules CLDR rule engine + DisplayNames ICU table not exposed in ObjC Foundation; either MoonBit CLDR plural/display table or public Foundation NSLocale::localized_string_for_* + MoonBit rules",
    },
    {
      target: "android (opraying/jni)",
      intl_api: "android.icu.number.NumberFormatter / android.icu.text.{DateFormat,PluralRules,RelativeDateTimeFormatter,ListFormatter,LocaleDisplayNames,Collator}",
      segmenter_api: "android.icu.text.BreakIterator (Grapheme/Word/Sentence via getCharacterInstance/getWordInstance/getSentenceInstance)",
      retires_caps_intl_icu: true,
      sdk_gap: "Add android.icu.text + android.icu.number packages to mbt-jni DEFAULT_GEN_PKGS (currently only AndroidIcuUtil.ULocale is generated)",
    },
    {
      target: "windows (opraying/win32)",
      intl_api: "System32/icu.dll (Win10 1903+) via opraying/win32/Icu (unumf_*/udat_*/uplrules_*/uldn_*/ucol_*) + Windows.Globalization",
      segmenter_api: "System32/icu.dll ubrk_open/ubrk_next/ubrk_getRuleStatus via opraying/win32/Icu",
      retires_caps_intl_icu: true,
      sdk_gap: "Extend mbt-win32 Win32Tools Icu allowlist to emit ubrk_*/unumf_*/udat_*/uplrules_*/uldn_*/ucol_* (currently only uchar_* properties emitted)",
    },
    {
      target: "linux (opraying/linux)",
      intl_api: "libicuuc/libicui18n C ABI shim (or MoonBit CLDR + GLib.utf8_collate_key)",
      segmenter_api: "libicuuc ubrk_* or Pango.break / UnicodeSegmenterFallback",
      retires_caps_intl_icu: true,
      sdk_gap: "ICU lacks GObject Introspection (.gir); add lightweight opraying/linux/Icu package or link system libicuuc via zig cc stub",
    },
    {
      target: "web (opraying/js)",
      intl_api: "@Intl.{NumberFormat,DateTimeFormat,PluralRules,Collator,DisplayNames,RelativeTimeFormat,ListFormat}",
      segmenter_api: "@Intl.Segmenter::new(locale~, granularity~) + Segmenter::segment(text)",
      retires_caps_intl_icu: true,
      sdk_gap: "Already complete in api-baselines/js/0.1.0/Intl.mbti (minor options record convenience wrapper)",
    },
  ]
}
