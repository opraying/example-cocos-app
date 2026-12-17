///|
priv struct IntlHandle {
  locale : LocaleId
  type_ : Int32
  style : DisplayNameStyle
  numeric_always : Bool
}

///|
/// Per-session Intl formatter & UAX #29 segmenter handle table.
pub struct IntlSession {
  priv driver : &IntlDriver
  priv segmenter : &SegmenterDriver
  priv handles : Map[Int32, IntlHandle]
  priv mut next_id : Int32
}

///|
pub fn IntlSession::new(
  driver~ : &IntlDriver? = None,
  segmenter~ : &SegmenterDriver? = None,
) -> IntlSession {
  let drv : &IntlDriver = match driver {
    Some(d) => d
    None => FallbackIntlDriver::new()
  }
  let seg : &SegmenterDriver = match segmenter {
    Some(s) => s
    None => UnicodeSegmenterFallback::new()
  }
  { driver: drv, segmenter: seg, handles: Map([]), next_id: 1, }
}

///|
pub fn IntlSession::close_all(self : IntlSession) -> Unit {
  self.handles.clear()
}

///|
fn parse_intl_style(code : Int32) -> DisplayNameStyle {
  if code == 1 {
    Short
  } else if code == 2 {
    Narrow
  } else {
    Long
  }
}

///|
fn parse_relative_unit_name(unit : String) -> RelativeTimeUnit? {
  let u = unit.to_lower()
  if u == "year" || u == "years" {
    Some(Year)
  } else if u == "quarter" || u == "quarters" {
    Some(Quarter)
  } else if u == "month" || u == "months" {
    Some(Month)
  } else if u == "week" || u == "weeks" {
    Some(Week)
  } else if u == "day" || u == "days" {
    Some(Day)
  } else if u == "hour" || u == "hours" {
    Some(Hour)
  } else if u == "minute" || u == "minutes" {
    Some(Minute)
  } else if u == "second" || u == "seconds" {
    Some(Second)
  } else {
    None
  }
}

///|
fn split_unit_sep(s : String) -> Array[String] {
  if s == "" {
    return []
  }
  let out : Array[String] = []
  let cur = StringBuilder()
  for ch in s {
    if ch == '\u{001f}' {
      out.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(ch)
    }
  }
  out.push(cur.to_string())
  out
}

///|
fn intl_plural_type(h : IntlHandle) -> PluralType {
  if h.type_ == 1 {
    Ordinal
  } else {
    Cardinal
  }
}

///|
pub fn IntlSession::open(
  self : IntlSession,
  _kind : Int32,
  locale_raw : String,
  type_ : Int32,
  style_code : Int32,
  numeric_always : Bool,
) -> Result[Int32, @HostValue.HostError] {
  let loc_raw = if locale_raw == "" { "en" } else { locale_raw }
  let locale = parse_bcp47(loc_raw) catch {
    e => return Err(@HostValue.HostError::bad_args("\{e}"))
  }
  let style = parse_intl_style(style_code)
  let id = self.next_id
  self.next_id += 1
  self.handles.set(id, { locale, type_, style, numeric_always, })
  Ok(id)
}

///|
pub fn IntlSession::close(self : IntlSession, id : Int32) -> Unit {
  self.handles.remove(id)
}

///|
fn IntlSession::get_handle(
  self : IntlSession,
  id : Int32,
) -> Result[IntlHandle, @HostValue.HostError] {
  match self.handles.get(id) {
    Some(h) => Ok(h)
    None => Err(@HostValue.HostError::not_found("intl handle closed"))
  }
}

///|
pub fn IntlSession::plural_select(
  self : IntlSession,
  id : Int32,
  value : Double,
) -> Result[String, @HostValue.HostError] {
  let h = match self.get_handle(id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let cat = self.driver.select_plural(h.locale, intl_plural_type(h), value) catch {
    e => return Err(@HostValue.HostError::internal("\{e}"))
  }
  Ok(cat.as_str())
}

///|
pub fn IntlSession::plural_select_range(
  self : IntlSession,
  id : Int32,
  start : Double,
  end_ : Double,
) -> Result[String, @HostValue.HostError] {
  let h = match self.get_handle(id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let cat = self.driver.select_plural_range(
    h.locale,
    intl_plural_type(h),
    start,
    end_,
  ) catch {
    e => return Err(@HostValue.HostError::internal("\{e}"))
  }
  Ok(cat.as_str())
}

///|
pub fn IntlSession::plural_categories(
  self : IntlSession,
  id : Int32,
) -> Result[String, @HostValue.HostError] {
  let h = match self.get_handle(id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let cats = self.driver.plural_categories(h.locale, intl_plural_type(h)) catch {
    e => return Err(@HostValue.HostError::internal("\{e}"))
  }
  Ok(cats.map(fn(c) { c.as_str() }).join(","))
}

///|
pub fn IntlSession::relative_format(
  self : IntlSession,
  id : Int32,
  value : Double,
  unit_name : String,
) -> Result[String, @HostValue.HostError] {
  let h = match self.get_handle(id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let unit = match parse_relative_unit_name(unit_name) {
    Some(u) => u
    None =>
      return Err(@HostValue.HostError::bad_args("unsupported relative unit"))
  }
  let txt = self.driver.format_relative_time(
    h.locale,
    { style: h.style, numeric_always: h.numeric_always, },
    value,
    unit,
  ) catch {
    e => return Err(@HostValue.HostError::internal("\{e}"))
  }
  Ok(txt)
}

///|
pub fn IntlSession::list_format(
  self : IntlSession,
  id : Int32,
  items_packed : String,
) -> Result[String, @HostValue.HostError] {
  let h = match self.get_handle(id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let lt : ListFormatType = if h.type_ == 1 {
    Disjunction
  } else if h.type_ == 2 {
    Unit
  } else {
    Conjunction
  }
  let txt = self.driver.format_list(
    h.locale,
    { list_type: lt, style: h.style, },
    split_unit_sep(items_packed),
  ) catch {
    e => return Err(@HostValue.HostError::internal("\{e}"))
  }
  Ok(txt)
}

///|
pub fn IntlSession::display_of(
  self : IntlSession,
  id : Int32,
  kind_code : Int32,
  code : String,
) -> Result[String, @HostValue.HostError] {
  let h = match self.get_handle(id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let dk : DisplayNameKind = match kind_code {
    1 => Region
    2 => Script
    3 => Currency
    4 => Calendar
    5 => DateTimeField
    _ => Language
  }
  let res = self.driver.display_name(
    h.locale,
    { kind: dk, style: h.style, fallback_none: false, },
    code,
  ) catch {
    e => return Err(@HostValue.HostError::internal("\{e}"))
  }
  Ok(res.unwrap_or(""))
}

///|
pub fn IntlSession::canonical_locale(
  _self : IntlSession,
  tag : String,
) -> Result[String, @HostValue.HostError] {
  let loc = parse_bcp47(tag) catch {
    e => return Err(@HostValue.HostError::bad_args("\{e}"))
  }
  Ok(loc.raw)
}

///|
pub fn IntlSession::plural_category(
  self : IntlSession,
  tag : String,
  value : Double,
) -> Result[String, @HostValue.HostError] {
  let loc = parse_bcp47(tag) catch {
    e => return Err(@HostValue.HostError::bad_args("\{e}"))
  }
  let cat = self.driver.select_plural(loc, Cardinal, value) catch {
    e => return Err(@HostValue.HostError::internal("\{e}"))
  }
  Ok(cat.as_str())
}

///|
pub fn IntlSession::segment_words(
  self : IntlSession,
  tag : String,
  text : String,
) -> Result[Int32, @HostValue.HostError] {
  let loc = parse_bcp47(tag) catch {
    e => return Err(@HostValue.HostError::bad_args("\{e}"))
  }
  let bounds = self.segmenter.boundaries(Word, loc, text) catch {
    e => return Err(@HostValue.HostError::internal("\{e}"))
  }
  Ok(bounds.length())
}

///|
fn arg_num(args : Array[@HostValue.HostArg], index : Int32) -> Double {
  @HostValue.arg_number(args, index).unwrap_or(0.0)
}

///|
/// Capability contract of `intl`. Drives argument checking, ordinal dispatch,
/// TypeScript declarations, and guest facades.
pub fn intl_cap_table() -> @cap_table.CapTable[IntlSession] {
  @cap_table.CapTable::new(
    "intl",
    doc="BCP 47 locale canonicalization, CLDR plural/relative/list/display formatting, and UAX #29 segmentation.",
    [
      @cap_table.OpSpec::new(
        "open",
        args=[
          ("kind", Opt(Int)),
          ("locale", Opt(Str)),
          ("type", Opt(Int)),
          ("style", Opt(Int)),
          ("numericAlways", Opt(Int)),
        ],
        ret=Int,
        fn(s, args) {
          match
            s.open(
              @cap_table.arg_int(args, 0),
              @cap_table.arg_opt_str(args, 1).unwrap_or(""),
              @cap_table.arg_int(args, 2),
              @cap_table.arg_int(args, 3),
              @cap_table.arg_int(args, 4) != 0,
            ) {
            Ok(id) => Ok(Int(id))
            Err(e) => Err(e)
          }
        },
      ),
      @cap_table.OpSpec::new("close", args=[("id", Int)], ret=Void, fn(
        s,
        args,
      ) {
        s.close(@cap_table.arg_int(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new(
        "pluralSelect",
        args=[("id", Int), ("n", Num)],
        ret=Str,
        fn(s, args) {
          match s.plural_select(@cap_table.arg_int(args, 0), arg_num(args, 1)) {
            Ok(v) => Ok(Str(v))
            Err(e) => Err(e)
          }
        },
      ),
      @cap_table.OpSpec::new(
        "pluralSelectRange",
        args=[("id", Int), ("start", Num), ("end", Num)],
        ret=Str,
        fn(s, args) {
          match
            s.plural_select_range(
              @cap_table.arg_int(args, 0),
              arg_num(args, 1),
              arg_num(args, 2),
            ) {
            Ok(v) => Ok(Str(v))
            Err(e) => Err(e)
          }
        },
      ),
      @cap_table.OpSpec::new("pluralCategories", args=[("id", Int)], ret=Str, fn(
        s,
        args,
      ) {
        match s.plural_categories(@cap_table.arg_int(args, 0)) {
          Ok(v) => Ok(Str(v))
          Err(e) => Err(e)
        }
      }),
      @cap_table.OpSpec::new(
        "relativeFormat",
        args=[("id", Int), ("value", Num), ("unit", Str)],
        ret=Str,
        fn(s, args) {
          match
            s.relative_format(
              @cap_table.arg_int(args, 0),
              arg_num(args, 1),
              @HostValue.arg_str(args, 2),
            ) {
            Ok(v) => Ok(Str(v))
            Err(e) => Err(e)
          }
        },
      ),
      @cap_table.OpSpec::new(
        "listFormat",
        args=[("id", Int), ("items", Str)],
        ret=Str,
        fn(s, args) {
          match
            s.list_format(
              @cap_table.arg_int(args, 0),
              @HostValue.arg_str(args, 1),
            ) {
            Ok(v) => Ok(Str(v))
            Err(e) => Err(e)
          }
        },
      ),
      @cap_table.OpSpec::new(
        "displayOf",
        args=[("id", Int), ("kind", Int), ("code", Str)],
        ret=Str,
        fn(s, args) {
          match
            s.display_of(
              @cap_table.arg_int(args, 0),
              @cap_table.arg_int(args, 1),
              @HostValue.arg_str(args, 2),
            ) {
            Ok(v) => Ok(Str(v))
            Err(e) => Err(e)
          }
        },
      ),
      @cap_table.OpSpec::new("canonicalLocale", args=[("tag", Str)], ret=Str, fn(
        s,
        args,
      ) {
        match s.canonical_locale(@HostValue.arg_str(args, 0)) {
          Ok(v) => Ok(Str(v))
          Err(e) => Err(e)
        }
      }),
      @cap_table.OpSpec::new(
        "pluralCategory",
        args=[("tag", Str), ("n", Num)],
        ret=Str,
        fn(s, args) {
          match
            s.plural_category(@HostValue.arg_str(args, 0), arg_num(args, 1)) {
            Ok(v) => Ok(Str(v))
            Err(e) => Err(e)
          }
        },
      ),
      @cap_table.OpSpec::new(
        "segmentWords",
        args=[("tag", Str), ("text", Str)],
        ret=Int,
        fn(s, args) {
          match
            s.segment_words(
              @HostValue.arg_str(args, 0),
              @HostValue.arg_str(args, 1),
            ) {
            Ok(n) => Ok(Int(n))
            Err(e) => Err(e)
          }
        },
      ),
    ],
  )
}

///|
/// Package the `intl` capability for `CapSession::mount` or Hermes
/// `extension_of`.
pub fn intl_cap_mount(
  driver~ : &IntlDriver? = None,
  segmenter~ : &SegmenterDriver? = None,
) -> @cap_mount.CapMount[IntlSession] {
  @cap_mount.CapMount::new(
    intl_cap_table(),
    make_host=fn() { IntlSession::new(driver~, segmenter~) },
    on_reload=Destroy,
    destroy=fn(s) { s.close_all() },
  )
}
