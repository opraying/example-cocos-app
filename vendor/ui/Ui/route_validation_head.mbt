/// - **Overlay**: builder-values — Pure-MoonBit route pattern matching (`UiRoute`, `TypedRoutes`), form validation (`FormValidator`, `FormState`, `FieldView`), and document `Head` metadata.

///|
priv enum RouteSeg {
  Lit(String)
  Param(String)
  Wildcard
}

///|
/// A typed route pattern created with `UiRoute::make` (e.g. `"/tasks/:id"` or catch-all `"/*"`).
pub struct UiRoute {
  priv pattern : String
  priv segs : Array[RouteSeg]
}

///|
fn hex_nibble(ch : Char) -> Int32? {
  if ch >= '0' && ch <= '9' {
    Some(ch.to_int() - '0'.to_int())
  } else if ch >= 'a' && ch <= 'f' {
    Some(ch.to_int() - 'a'.to_int() + 10)
  } else if ch >= 'A' && ch <= 'F' {
    Some(ch.to_int() - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
/// Linear-time percent decoder (`%XX` UTF-8 sequences). Returns `None` on malformed escapes (`#11215`).
fn decode_uri_component_linear(raw : String) -> String? {
  if !raw.contains("%") {
    return Some(raw)
  }
  let chars = raw.to_array()
  let n = chars.length()
  let bytes : Array[Byte] = Array(capacity=n)
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if ch == '%' {
      if i + 2 >= n {
        return None
      }
      match (hex_nibble(chars[i + 1]), hex_nibble(chars[i + 2])) {
        (Some(hi), Some(lo)) => {
          bytes.push(((hi << 4) | lo).to_byte())
          i += 3
        }
        _ => return None
      }
    } else {
      let code = ch.to_int()
      if code < 0x80 {
        bytes.push(code.to_byte())
      } else if code < 0x800 {
        bytes.push((0xC0 | (code >> 6)).to_byte())
        bytes.push((0x80 | (code & 0x3F)).to_byte())
      } else if code < 0x10000 {
        bytes.push((0xE0 | (code >> 12)).to_byte())
        bytes.push((0x80 | ((code >> 6) & 0x3F)).to_byte())
        bytes.push((0x80 | (code & 0x3F)).to_byte())
      } else {
        bytes.push((0xF0 | (code >> 18)).to_byte())
        bytes.push((0x80 | ((code >> 12) & 0x3F)).to_byte())
        bytes.push((0x80 | ((code >> 6) & 0x3F)).to_byte())
        bytes.push((0x80 | (code & 0x3F)).to_byte())
      }
      i += 1
    }
  }
  // Validate and decode UTF-8 bytes linearly.
  let out = StringBuilder()
  let m = bytes.length()
  let mut k = 0
  while k < m {
    let b0 = bytes[k].to_int()
    if b0 < 0x80 {
      out.write_char(Int32::unsafe_to_char(b0))
      k += 1
    } else if (b0 & 0xE0) == 0xC0 {
      if k + 1 >= m {
        return None
      }
      let b1 = bytes[k + 1].to_int()
      if (b1 & 0xC0) != 0x80 {
        return None
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      if cp < 0x80 {
        return None
      }
      out.write_char(Int32::unsafe_to_char(cp))
      k += 2
    } else if (b0 & 0xF0) == 0xE0 {
      if k + 2 >= m {
        return None
      }
      let b1 = bytes[k + 1].to_int()
      let b2 = bytes[k + 2].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return None
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      if cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF) {
        return None
      }
      out.write_char(Int32::unsafe_to_char(cp))
      k += 3
    } else if (b0 & 0xF8) == 0xF0 {
      if k + 3 >= m {
        return None
      }
      let b1 = bytes[k + 1].to_int()
      let b2 = bytes[k + 2].to_int()
      let b3 = bytes[k + 3].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        return None
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      if cp < 0x10000 || cp > 0x10FFFF {
        return None
      }
      out.write_char(Int32::unsafe_to_char(cp))
      k += 4
    } else {
      return None
    }
  }
  Some(out.to_string())
}

///|
fn upper_hex_byte(b : Int32) -> String {
  let digits = "0123456789ABCDEF"
  let hi = (b >> 4) & 0xF
  let lo = b & 0xF
  digits[hi:hi + 1].to_owned() + digits[lo:lo + 1].to_owned()
}

///|
fn is_unreserved_search_byte(b : Int32) -> Bool {
  (b >= 0x41 && b <= 0x5A) ||
  (b >= 0x61 && b <= 0x7A) ||
  (b >= 0x30 && b <= 0x39) ||
  b == 0x2D ||
  b == 0x2E ||
  b == 0x5F ||
  b == 0x2A
}

///|
/// Encode a search key or value as `application/x-www-form-urlencoded` (space -> `+`).
pub fn encode_search_component(raw : String) -> String {
  let buf = StringBuilder()
  for ch in raw {
    let code = ch.to_int()
    if code == 0x20 {
      buf.write_char('+')
    } else if code < 0x80 && is_unreserved_search_byte(code) {
      buf.write_char(ch)
    } else if code < 0x80 {
      buf.write_char('%')
      buf.write_string(upper_hex_byte(code))
    } else if code < 0x800 {
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0xC0 | (code >> 6)))
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0x80 | (code & 0x3F)))
    } else if code < 0x10000 {
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0xE0 | (code >> 12)))
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0x80 | ((code >> 6) & 0x3F)))
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0x80 | (code & 0x3F)))
    } else {
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0xF0 | (code >> 18)))
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0x80 | ((code >> 12) & 0x3F)))
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0x80 | ((code >> 6) & 0x3F)))
      buf.write_char('%')
      buf.write_string(upper_hex_byte(0x80 | (code & 0x3F)))
    }
  }
  buf.to_string()
}

///|
/// Check whether a route segment is safe (rejects empty, `.`, `..`, `%2e` variants, control chars, `\`, `?`, `#`, `/`, trailing space, `#11626`).
pub fn is_safe_path_segment(seg : String) -> Bool {
  if seg == "" || seg == "." || seg == ".." || seg.has_suffix(" ") {
    return false
  }
  let lower = seg.to_lower()
  if lower == "%2e" || lower == "%2e%2e" || lower == ".%2e" || lower == "%2e." {
    return false
  }
  for ch in seg {
    let c = ch.to_int()
    if c < 0x20 || ch == '/' || ch == '\\' || ch == '?' || ch == '#' {
      return false
    }
  }
  true
}

///|
/// Reject dangerous script/SVG/HTML navigation protocols (`javascript:`, `vbscript:`,
/// `data:text/html`, `data:image/svg+xml`, `data:application/xhtml+xml`), stripping all
/// ASCII control characters (`<= 0x20 || 0x7F`).
pub fn is_dangerous_url(url : String) -> Bool {
  let scheme = StringBuilder()
  let mut found_colon = false
  let mut colon_idx = -1
  let mut i = 0
  for ch in url {
    let c = ch.to_int()
    if c <= 0x20 || c == 0x7F {
      i += 1
      continue
    }
    if ch == ':' {
      found_colon = true
      colon_idx = i
      break
    }
    if ch == '/' || ch == '?' || ch == '#' {
      return false
    }
    scheme.write_char(ch)
    i += 1
  }
  if !found_colon {
    return false
  }
  let s = scheme.to_string().to_lower()
  if s == "javascript" || s == "vbscript" {
    return true
  }
  if s == "data" && colon_idx >= 0 {
    let media = StringBuilder()
    let mut past_colon = false
    let mut idx = 0
    for ch in url {
      if !past_colon {
        if idx == colon_idx {
          past_colon = true
        }
        idx += 1
        continue
      }
      let c = ch.to_int()
      if c <= 0x20 || c == 0x7F {
        continue
      }
      if ch == ';' || ch == ',' {
        break
      }
      media.write_char(ch)
    }
    let mt = media.to_string().to_lower()
    return mt == "text/html" ||
      mt == "image/svg+xml" ||
      mt == "application/xhtml+xml"
  }
  false
}

///|
/// Apply a search parameter patch (`Some(v)` sets, `None` deletes) onto `current_url`,
/// preserving undeclared search parameters and `#hash` fragments.
pub fn apply_search_patch(
  current_url : String,
  pairs : ArrayView[(String, String?)],
) -> String {
  let (before_hash, hash_suffix) = match current_url.find("#") {
    Some(i) => (current_url[:i].to_owned(), current_url[i:].to_owned())
    None => (current_url, "")
  }
  let (pathname, raw_query) = match before_hash.find("?") {
    Some(i) => (before_hash[:i].to_owned(), before_hash[i + 1:].to_owned())
    None => (before_hash, "")
  }
  let patched_keys : Map[String, Bool] = Map([])
  let ordered_set : Array[(String, String)] = []
  for pair in pairs {
    patched_keys[pair.0] = true
    match pair.1 {
      Some(v) => {
        let mut replaced = false
        for idx, prev in ordered_set {
          if prev.0 == pair.0 {
            ordered_set[idx] = (pair.0, v)
            replaced = true
            break
          }
        }
        if !replaced {
          ordered_set.push((pair.0, v))
        }
      }
      None => {
        // Remove any earlier Some(v) for the same key in this patch batch.
        let kept : Array[(String, String)] = []
        for prev in ordered_set {
          if prev.0 != pair.0 {
            kept.push(prev)
          }
        }
        ordered_set.clear()
        for prev in kept {
          ordered_set.push(prev)
        }
      }
    }
  }
  let out_pairs : Array[String] = []
  if raw_query != "" {
    for raw_pair in raw_query.split("&") {
      let p = raw_pair.to_owned()
      if p == "" {
        continue
      }
      let raw_k = match p.find("=") {
        Some(at) => p[:at].to_owned()
        None => p
      }
      let k_decoded = decode_uri_component_linear(
        raw_k.replace_all(old="+", new=" "),
      )
      match k_decoded {
        Some(k) if patched_keys.contains(k) => ()
        _ => out_pairs.push(p)
      }
    }
  }
  for kv in ordered_set {
    out_pairs.push(
      encode_search_component(kv.0) + "=" + encode_search_component(kv.1),
    )
  }
  let base_path = if pathname == "" { "/" } else { pathname }
  if out_pairs.is_empty() {
    base_path + hash_suffix
  } else {
    base_path + "?" + out_pairs.join("&") + hash_suffix
  }
}

///|
/// Linear-time O(n) path preprocessing: strips query/hash, trims trailing slashes with an index loop (`#11422`),
/// and splits non-empty path segments.
fn split_path_segments(path : String) -> Array[String] {
  let mut clean_end = path.length()
  match path.find("?") {
    Some(i) if i < clean_end => clean_end = i
    _ => ()
  }
  match path.find("#") {
    Some(i) if i < clean_end => clean_end = i
    _ => ()
  }
  // Linear trailing slash trim (avoids quadratic regex backtracking on long slash runs, #11422).
  let chars = path[:clean_end].to_owned().to_array()
  let mut trimmed_end = chars.length()
  while trimmed_end > 1 && chars[trimmed_end - 1] == '/' {
    trimmed_end -= 1
  }
  let out : Array[String] = []
  let mut seg_start = 0
  for i in 0..<=trimmed_end {
    let at_end = i == trimmed_end
    if at_end || chars[i] == '/' {
      if i > seg_start {
        let buf = StringBuilder()
        for j in seg_start..<i {
          buf.write_char(chars[j])
        }
        out.push(buf.to_string())
      }
      seg_start = i + 1
    }
  }
  out
}

///|
/// Parse URL search query pairs (`a=1&b=2&a=3`) in O(n) linear time without quadratic array copies (`#11422`).
/// Returns `None` if any key or value contains a malformed percent-escape.
pub fn parse_search_params(search : String) -> Map[String, Array[String]]? {
  let out : Map[String, Array[String]] = Map([])
  let body = if search.has_prefix("?") { search[1:].to_owned() } else { search }
  if body == "" {
    return Some(out)
  }
  for raw_pair in body.split("&") {
    let pair = raw_pair.to_owned()
    if pair == "" {
      continue
    }
    let (raw_k, raw_v) = match pair.find("=") {
      Some(at) => (pair[:at].to_owned(), pair[at + 1:].to_owned())
      None => (pair, "")
    }
    let k_plus = raw_k.replace_all(old="+", new=" ")
    let v_plus = raw_v.replace_all(old="+", new=" ")
    let key = match decode_uri_component_linear(k_plus) {
      Some(s) => s
      None => return None
    }
    let val = match decode_uri_component_linear(v_plus) {
      Some(s) => s
      None => return None
    }
    match out.get(key) {
      Some(arr) => arr.push(val)
      None => out[key] = [val]
    }
  }
  Some(out)
}

///|
/// Create a route pattern (`UiRoute::make("/items/:id", param_names=["id"])`, or catch-all `"/*"`).
pub fn UiRoute::make(
  path : String,
  param_names~ : ArrayView[String] = [],
) -> UiRoute {
  ignore(param_names)
  let raw_segs = split_path_segments(path)
  let segs : Array[RouteSeg] = Array(capacity=raw_segs.length())
  for s in raw_segs {
    if s == "*" {
      segs.push(Wildcard)
    } else if s.has_prefix(":") && s.length() > 1 {
      segs.push(Param(s[1:].to_owned()))
    } else {
      segs.push(Lit(s))
    }
  }
  { pattern: path, segs, }
}

///|
/// Return the original pattern string of this `UiRoute`.
pub fn UiRoute::pattern(self : UiRoute) -> String {
  self.pattern
}

///|
/// A parsed matched route entry containing `tag`, `params`, `search`, and `hash`.
#derive(Eq, Debug)
pub struct MatchedRoute {
  priv tag_name : String
  priv params_map : Map[String, String]
  priv search_str : String
  priv hash_str : String
}

///|
/// Construct a `MatchedRoute` value from variant `tag` and key-value `params`.
pub fn MatchedRoute::make(
  tag : String,
  params~ : ArrayView[(String, String)] = [],
  search~ : String = "",
  hash~ : String = "",
) -> MatchedRoute {
  let params_map : Map[String, String] = Map([])
  for pair in params {
    params_map[pair.0] = pair.1
  }
  { tag_name: tag, params_map, search_str: search, hash_str: hash, }
}

///|
/// Return the matched route tag name.
pub fn MatchedRoute::tag(self : MatchedRoute) -> String {
  self.tag_name
}

///|
/// Look up a captured path parameter by name.
pub fn MatchedRoute::param(self : MatchedRoute, name : String) -> String? {
  self.params_map.get(name)
}

///|
/// Return the raw query string (without leading `?`, or empty).
pub fn MatchedRoute::search(self : MatchedRoute) -> String {
  self.search_str
}

///|
/// Return the raw hash fragment (without leading `#`, or empty).
pub fn MatchedRoute::hash(self : MatchedRoute) -> String {
  self.hash_str
}

///|
/// Parse and return all query parameters as `Map[String, Array[String]]`.
pub fn MatchedRoute::search_map(
  self : MatchedRoute,
) -> Map[String, Array[String]] {
  parse_search_params(self.search_str).unwrap_or(Map([]))
}

///|
/// Return the first query parameter value for `key`, if present.
pub fn MatchedRoute::search_param(self : MatchedRoute, key : String) -> String? {
  match self.search_map().get(key) {
    Some(arr) if !arr.is_empty() => Some(arr[0])
    _ => None
  }
}

///|
/// Return all query parameter values for `key` (in order).
pub fn MatchedRoute::search_params_all(
  self : MatchedRoute,
  key : String,
) -> Array[String] {
  match self.search_map().get(key) {
    Some(arr) => arr.copy()
    None => []
  }
}

///|
/// Result of a `TypedRoutes::patch_search` command (`Router.PatchOutcome`).
#derive(Eq, Debug)
pub(all) enum PatchOutcome {
  Navigated
  Blocked
  Stale
}

///|
pub impl Show for PatchOutcome with fn output(self, logger) {
  let label = match self {
    Navigated => "navigated"
    Blocked => "blocked"
    Stale => "stale"
  }
  logger.write_string(label)
}

///|
/// A declarative URL redirect rule attached to `TypedRoutes` (`Route.redirect`).
pub struct RouteRedirect {
  priv from_route : UiRoute
  priv to_fn : (MatchedRoute) -> String
  priv status_code : Int32
}

///|
/// Define a redirect from pattern `from` (e.g. `"/old/:id"`) to target template `to` (e.g. `"/items/:id"`).
pub fn UiRoute::redirect(
  from : String,
  to : String,
  status~ : Int32 = 301,
) -> RouteRedirect {
  UiRoute::redirect_with(
    from,
    fn(mr) {
      let (to_base, to_suffix) = match to.find("?") {
        Some(i) => (to[:i].to_owned(), to[i:].to_owned())
        None =>
          match to.find("#") {
            Some(i) => (to[:i].to_owned(), to[i:].to_owned())
            None => (to, "")
          }
      }
      let out = if to_base == "/" {
        "/"
      } else {
        let segs : Array[String] = []
        for raw_seg in to_base.split("/") {
          let seg = raw_seg.to_owned()
          if seg == "" {
            continue
          }
          if seg == "*" {
            let rest = mr.param("*").unwrap_or("")
            if rest != "" {
              segs.push(rest)
            }
          } else if seg.has_prefix(":") && seg.length() > 1 {
            segs.push(mr.param(seg[1:].to_owned()).unwrap_or(""))
          } else {
            segs.push(seg)
          }
        }
        "/" + segs.join("/")
      }
      let with_query = if to_suffix == "" && mr.search_str != "" {
        out + "?" + mr.search_str
      } else {
        out + to_suffix
      }
      if !with_query.contains("#") && mr.hash_str != "" {
        with_query + "#" + mr.hash_str
      } else {
        with_query
      }
    },
    status~,
  )
}

///|
/// Define a redirect from pattern `from` using a dynamic target builder `(MatchedRoute) -> String`.
pub fn UiRoute::redirect_with(
  from : String,
  to : (MatchedRoute) -> String,
  status~ : Int32 = 301,
) -> RouteRedirect {
  { from_route: UiRoute::make(from), to_fn: to, status_code: status, }
}

///|
/// Server-side HTTP route resolution outcome (`HtmlServerHttp`: 200 / 301 / 302 / 404).
#derive(Eq, Debug)
pub(all) enum HttpRouteResolution[R] {
  Matched(route~ : R, status~ : Int32)
  Redirect(location~ : String, status~ : Int32)
  NotFound
}

///|
/// A bidirectional ADT router mapping URLs to/from MoonBit route enum `R`.
pub struct TypedRoutes[R] {
  priv entries : Array[(String, UiRoute)]
  priv redirects : Array[RouteRedirect]
  priv decode : (MatchedRoute) -> R?
  priv encode : (R) -> MatchedRoute
}

///|
/// Construct a `TypedRoutes[R]` from named `(tag, UiRoute)` entries and `decode`/`encode` codecs.
pub fn[R] TypedRoutes::make(
  routes : ArrayView[(String, UiRoute)],
  decode~ : (MatchedRoute) -> R?,
  encode~ : (R) -> MatchedRoute,
  redirects~ : ArrayView[RouteRedirect] = [],
) -> TypedRoutes[R] {
  let entries : Array[(String, UiRoute)] = Array(capacity=routes.length())
  for pair in routes {
    entries.push(pair)
  }
  let redirs : Array[RouteRedirect] = Array(capacity=redirects.length())
  for r in redirects {
    redirs.push(r)
  }
  { entries, redirects: redirs, decode, encode, }
}

///|
/// Return a copy of this `TypedRoutes[R]` with additional `RouteRedirect` rules.
pub fn[R] TypedRoutes::with_redirects(
  self : TypedRoutes[R],
  redirects : ArrayView[RouteRedirect],
) -> TypedRoutes[R] {
  let next = self.redirects.copy()
  for r in redirects {
    next.push(r)
  }
  {
    entries: self.entries,
    redirects: next,
    decode: self.decode,
    encode: self.encode,
  }
}

///|
fn extract_search_and_hash(url : String) -> (String, String) {
  let (before_hash, hash_str) = match url.find("#") {
    Some(i) => (url[:i].to_owned(), url[i + 1:].to_owned())
    None => (url, "")
  }
  let search_str = match before_hash.find("?") {
    Some(i) => before_hash[i + 1:].to_owned()
    None => ""
  }
  (search_str, hash_str)
}

///|
fn match_route_pattern(
  route : UiRoute,
  decoded_segs : Array[String],
) -> Map[String, String]? {
  let rlen = route.segs.length()
  let has_tail_wildcard = rlen > 0 && route.segs[rlen - 1] is Wildcard
  if has_tail_wildcard {
    if decoded_segs.length() < rlen - 1 {
      return None
    }
  } else if rlen != decoded_segs.length() {
    return None
  }
  let params_map : Map[String, String] = Map([])
  for i, rseg in route.segs {
    match rseg {
      Lit(lit) => if decoded_segs[i] != lit { return None }
      Param(name) => {
        let val = decoded_segs[i]
        if !is_safe_path_segment(val) {
          return None
        }
        params_map[name] = val
      }
      Wildcard => {
        let rest : Array[String] = []
        for j in i..<decoded_segs.length() {
          rest.push(decoded_segs[j])
        }
        params_map["*"] = rest.join("/")
      }
    }
  }
  Some(params_map)
}

///|
fn[R] TypedRoutes::parse_internal(
  self : TypedRoutes[R],
  url : String,
  hops_left : Int32,
) -> (R?, Bool) {
  let raw_segs = split_path_segments(url)
  let (search_str, hash_str) = extract_search_and_hash(url)
  let decoded_segs : Array[String] = Array(capacity=raw_segs.length())
  let mut malformed = false
  for part in raw_segs {
    match decode_uri_component_linear(part) {
      Some(d) => decoded_segs.push(d)
      None => {
        malformed = true
        decoded_segs.push(part)
      }
    }
  }
  if search_str != "" && parse_search_params(search_str) is None {
    malformed = true
  }
  if !malformed && hops_left > 0 {
    for redir in self.redirects {
      match match_route_pattern(redir.from_route, decoded_segs) {
        Some(params_map) => {
          let mr : MatchedRoute = {
            tag_name: "",
            params_map,
            search_str,
            hash_str,
          }
          let target = (redir.to_fn)(mr)
          return self.parse_internal(target, hops_left - 1)
        }
        None => ()
      }
    }
  }
  let mut catch_all_entry : (String, UiRoute)? = None
  for pair in self.entries {
    if pair.1.segs.length() == 1 && pair.1.segs[0] is Wildcard {
      catch_all_entry = Some(pair)
      continue
    }
    if malformed {
      continue
    }
    let tag_name = pair.0
    let route = pair.1
    match match_route_pattern(route, decoded_segs) {
      Some(params_map) => {
        let mr : MatchedRoute = { tag_name, params_map, search_str, hash_str, }
        match (self.decode)(mr) {
          Some(r) => return (Some(r), false)
          None => ()
        }
      }
      None => ()
    }
  }
  match catch_all_entry {
    Some((tag_name, _)) => {
      let params_map : Map[String, String] = Map([])
      params_map["*"] = decoded_segs.join("/")
      let mr : MatchedRoute = { tag_name, params_map, search_str, hash_str, }
      ((self.decode)(mr), true)
    }
    None => (None, false)
  }
}

///|
/// Parse a URL path/query/hash string into `R?`.
/// Decodes percent-escaped path segments; malformed percent-escapes or malformed search escapes
/// route directly to a declared `"/*"` catch-all route (preserving raw segments in `params["*"]`),
/// or return `None` when no catch-all route is declared (`#11215`, `#11422`).
/// Rejects empty, `.`, and `..` path parameters (`#11626`) and resolves declared redirects.
pub fn[R] TypedRoutes::parse(self : TypedRoutes[R], url : String) -> R? {
  self.parse_internal(url, 4).0
}

///|
/// Resolve a raw HTTP request URL into `Matched(route~, status~)` (200 or 404 for catch-all),
/// `Redirect(location~, status~)` (301/302 for explicit redirects or trailing-slash normalization), or `NotFound`.
pub fn[R] TypedRoutes::resolve_http(
  self : TypedRoutes[R],
  raw_url : String,
) -> HttpRouteResolution[R] {
  let (before_hash, hash_str) = match raw_url.find("#") {
    Some(i) => (raw_url[:i].to_owned(), raw_url[i + 1:].to_owned())
    None => (raw_url, "")
  }
  let (raw_path, search_str) = match before_hash.find("?") {
    Some(i) => (before_hash[:i].to_owned(), before_hash[i + 1:].to_owned())
    None => (before_hash, "")
  }
  let raw_segs = split_path_segments(raw_url)
  let decoded_segs : Array[String] = Array(capacity=raw_segs.length())
  let mut malformed = false
  for part in raw_segs {
    match decode_uri_component_linear(part) {
      Some(d) => decoded_segs.push(d)
      None => {
        malformed = true
        decoded_segs.push(part)
      }
    }
  }
  if search_str != "" && parse_search_params(search_str) is None {
    malformed = true
  }
  if !malformed {
    for redir in self.redirects {
      match match_route_pattern(redir.from_route, decoded_segs) {
        Some(params_map) => {
          let mr : MatchedRoute = {
            tag_name: "",
            params_map,
            search_str,
            hash_str,
          }
          let location = (redir.to_fn)(mr)
          return Redirect(location~, status=redir.status_code)
        }
        None => ()
      }
    }
    if raw_path.length() > 1 && raw_path.has_suffix("/") {
      let mut trimmed_end = raw_path.length()
      while trimmed_end > 1 && raw_path.unsafe_get(trimmed_end - 1) == '/' {
        trimmed_end -= 1
      }
      let norm_path = raw_path[:trimmed_end].to_owned()
      let norm_url = if search_str != "" {
        norm_path + "?" + search_str
      } else {
        norm_path
      }
      let (norm_route, norm_is_ca) = self.parse_internal(norm_url, 0)
      if norm_route is Some(_) && !norm_is_ca {
        return Redirect(location=norm_url, status=301)
      }
    }
  }
  match self.parse_internal(raw_url, 0) {
    (Some(route), false) => Matched(route~, status=200)
    (Some(route), true) => Matched(route~, status=404)
    (None, _) => NotFound
  }
}

///|
/// Print a typed route `R` back into its canonical URL string.
/// Aborts if any `:name` path parameter is empty, `.`, `..`, or unsafe (`#11626`).
pub fn[R] TypedRoutes::print(self : TypedRoutes[R], route : R) -> String {
  let mr = (self.encode)(route)
  for pair in self.entries {
    if pair.0 == mr.tag_name {
      let buf = StringBuilder()
      if pair.1.segs.is_empty() {
        buf.write_string("/")
      } else {
        for rseg in pair.1.segs {
          buf.write_string("/")
          match rseg {
            Lit(lit) => buf.write_string(lit)
            Param(name) => {
              let val = mr.params_map.get(name).unwrap_or("")
              if !is_safe_path_segment(val) {
                abort(
                  "TypedRoutes::print: invalid path param '" +
                  name +
                  "' value '" +
                  val +
                  "'",
                )
              }
              buf.write_string(val)
            }
            Wildcard => buf.write_string(mr.params_map.get("*").unwrap_or(""))
          }
        }
      }
      if mr.search_str != "" {
        buf.write_string("?")
        buf.write_string(mr.search_str)
      }
      if mr.hash_str != "" {
        buf.write_string("#")
        buf.write_string(mr.hash_str)
      }
      return buf.to_string()
    }
  }
  "/"
}

///|
/// Print a typed route `R` to its URL path string (alias for `TypedRoutes::print`, matching upstream `Route.href`).
pub fn[R] TypedRoutes::href(self : TypedRoutes[R], route : R) -> String {
  self.print(route)
}

///|
/// Patch query search parameters on the active route (`Some(v)` sets, `None` deletes),
/// preserving undeclared parameters and throttling browser `history.replaceState` (`Router.patchSearch`).
pub fn[R] TypedRoutes::patch_search(
  self : TypedRoutes[R],
  pairs : ArrayView[(String, String?)],
  expected_path? : String,
  history~ : String = "replace",
  scroll~ : Bool = false,
) -> IssuedCmd[PatchOutcome, NoEnv] {
  ignore(self)
  let json_pairs : Array[Json] = []
  for pair in pairs {
    let val_json : Json = match pair.1 {
      Some(v) => Json::string(v)
      None => Json::null()
    }
    json_pairs.push(Json::array([Json::string(pair.0), val_json]))
  }
  let obj : Map[String, Json] = Map([])
  obj["pairs"] = Json::array(json_pairs)
  obj["history"] = Json::string(history)
  obj["scroll"] = Json::boolean(scroll)
  IssuedCmd::host_effect(
    kind="router_patch_search",
    target=expected_path.unwrap_or(""),
    arg=Json::object(obj).stringify(),
    on_done=fn(res) {
      match res {
        "navigated" => Some(Navigated)
        "blocked" => Some(Blocked)
        "stale" => Some(Stale)
        _ => Some(Blocked)
      }
    },
  )
}

///|
/// Patch query search parameters while guarding that the Router's current pathname still matches `route`.
pub fn[R] TypedRoutes::patch_search_for(
  self : TypedRoutes[R],
  route : R,
  pairs : ArrayView[(String, String?)],
  history~ : String = "replace",
  scroll~ : Bool = false,
) -> IssuedCmd[PatchOutcome, NoEnv] {
  self.patch_search(pairs, expected_path=self.print(route), history~, scroll~)
}

///|
/// Issue a Router push command to the printed URL of `route`.
pub fn[R, Msg, Env] TypedRoutes::push_cmd(
  self : TypedRoutes[R],
  route : R,
  on_done? : (String) -> Msg,
) -> IssuedCmd[Msg, Env] {
  router_push_cmd(self.print(route), on_done?)
}

///|
/// Issue a Router replace command to the printed URL of `route`.
pub fn[R, Msg, Env] TypedRoutes::replace_cmd(
  self : TypedRoutes[R],
  route : R,
  on_done? : (String) -> Msg,
) -> IssuedCmd[Msg, Env] {
  router_replace_cmd(self.print(route), on_done?)
}

///|
/// Subscribe to router URL changes, emitting `on_route(r)` for matched URLs and ignoring unmatched ones.
pub fn[R, Msg, Env] TypedRoutes::subscription(
  self : TypedRoutes[R],
  on_route : (R) -> Msg,
  key~ : String = "router",
  on_unmatched? : (String) -> Msg,
) -> SubItem[Msg, Env] {
  SubItem::router(key, fn(url) {
    match self.parse(url) {
      Some(r) => Some(on_route(r))
      None =>
        match on_unmatched {
          Some(f) => Some(f(url))
          None => None
        }
    }
  })
}

///|
/// Subscribe to router URL changes, passing `R?` directly to `on_route`.
pub fn[R, Msg, Env] TypedRoutes::subscription_opt(
  self : TypedRoutes[R],
  on_route : (R?) -> Msg,
  key~ : String = "router",
) -> SubItem[Msg, Env] {
  SubItem::router(key, fn(url) { Some(on_route(self.parse(url))) })
}

///|
/// Build a navigation-blocking Subscription (`Router.blocked(key)`) that silently blocks push/replace.
pub fn[Msg, R] router_blocked_sub(key : String) -> SubItem[Msg, R] {
  {
    key: "router-blocked:" + key,
    kind: RouterBlockedSub(fn(_) { None }),
    phantom: None,
  }
}

///|
/// Build a navigation-blocking Subscription (`Router.blocked(key, f)`) that reports each blocked attempt.
pub fn[Msg, R] router_blocked_on_sub(
  key : String,
  on_blocked : (BlockedAttempt) -> Msg,
) -> SubItem[Msg, R] {
  {
    key: "router-blocked:" + key,
    kind: RouterBlockedSub(fn(att) { Some(on_blocked(att)) }),
    phantom: None,
  }
}

///|
/// Subscribe to `router.settled` events (replaying the latest settled navigation, then emitting subsequent settles).
pub fn[Msg, R] router_settled_sub(
  on_settled : (SettledNav) -> Msg,
  key~ : String = "router-settled",
) -> SubItem[Msg, R] {
  { key, kind: RouterSettledSub(on_settled), phantom: None, }
}

///|
/// Hold off navigation settlement (`router_settled_sub`) while this subscription is active (`Router.unsettled`, `#11261`).
/// Release this subscription once destination data finishes loading so the latest navigation settles cleanly.
pub fn[Msg, R] router_unsettled_sub(
  key~ : String = "router-unsettled",
) -> SubItem[Msg, R] {
  { key, kind: RouterUnsettledSub, phantom: None, }
}

///|
/// A single entry on a `RouterStack[R]` (`@effect/ui/RouterStack.Entry`).
#derive(Eq, Debug)
pub(all) struct StackEntry[R] {
  key : String
  route : R
}

///|
/// Immutable screen stack over typed routes `R` (`@effect/ui/RouterStack.Stack`).
#derive(Eq, Debug)
pub struct RouterStack[R] {
  priv next_seq : Int32
  priv stack : Array[StackEntry[R]]
}

///|
/// Create a `RouterStack[R]` seeded with `initial` as the root screen.
pub fn[R] RouterStack::make(initial : R) -> RouterStack[R] {
  { next_seq: 2, stack: [{ key: "screen-1", route: initial, }], }
}

///|
/// Return the currently active top `StackEntry[R]`.
pub fn[R] RouterStack::current(self : RouterStack[R]) -> StackEntry[R] {
  self.stack[self.stack.length() - 1]
}

///|
/// Return the number of screens currently in the stack.
pub fn[R] RouterStack::depth(self : RouterStack[R]) -> Int32 {
  self.stack.length()
}

///|
/// Return `true` when there is a previous screen to pop back to (`depth > 1`).
pub fn[R] RouterStack::can_go_back(self : RouterStack[R]) -> Bool {
  self.stack.length() > 1
}

///|
/// Return a snapshot copy of all entries from root to top.
pub fn[R] RouterStack::entries(self : RouterStack[R]) -> Array[StackEntry[R]] {
  self.stack.copy()
}

///|
/// Push a new screen onto the stack.
pub fn[R] RouterStack::push(self : RouterStack[R], route : R) -> RouterStack[R] {
  let next = self.stack.copy()
  next.push({ key: "screen-" + self.next_seq.to_string(), route, })
  { next_seq: self.next_seq + 1, stack: next, }
}

///|
/// Replace the top screen on the stack with `route`.
pub fn[R] RouterStack::replace(
  self : RouterStack[R],
  route : R,
) -> RouterStack[R] {
  let next = self.stack.copy()
  next[next.length() - 1] = {
    key: "screen-" + self.next_seq.to_string(),
    route,
  }
  { next_seq: self.next_seq + 1, stack: next, }
}

///|
/// Pop the top screen if `can_go_back()` is true; otherwise return unchanged.
pub fn[R] RouterStack::pop(self : RouterStack[R]) -> RouterStack[R] {
  if self.stack.length() <= 1 {
    return self
  }
  let next = self.stack.copy()
  ignore(next.pop())
  { next_seq: self.next_seq, stack: next, }
}

///|
/// Reset the stack to a single root screen `route`.
pub fn[R] RouterStack::reset(
  self : RouterStack[R],
  route : R,
) -> RouterStack[R] {
  {
    next_seq: self.next_seq + 1,
    stack: [{ key: "screen-" + self.next_seq.to_string(), route, }],
  }
}

///|
/// Issue a Router push navigation command to `url`.
pub fn[Msg, R] router_push_cmd(
  url : String,
  on_done? : (String) -> Msg,
) -> IssuedCmd[Msg, R] {
  IssuedCmd::host_effect(
    kind="router_push",
    arg=url,
    on_done=match on_done {
      Some(f) => fn(s) { Some(f(s)) }
      None => fn(_) { None }
    },
  )
}

///|
/// Issue a Router replace navigation command to `url`.
pub fn[Msg, R] router_replace_cmd(
  url : String,
  on_done? : (String) -> Msg,
) -> IssuedCmd[Msg, R] {
  IssuedCmd::host_effect(
    kind="router_replace",
    arg=url,
    on_done=match on_done {
      Some(f) => fn(s) { Some(f(s)) }
      None => fn(_) { None }
    },
  )
}

///|
/// Issue a Router history back command.
pub fn[Msg, R] router_back_cmd(on_done? : (String) -> Msg) -> IssuedCmd[Msg, R] {
  IssuedCmd::host_effect(
    kind="router_back",
    on_done=match on_done {
      Some(f) => fn(s) { Some(f(s)) }
      None => fn(_) { None }
    },
  )
}

///|
/// Issue a Router history forward command.
pub fn[Msg, R] router_forward_cmd(
  on_done? : (String) -> Msg,
) -> IssuedCmd[Msg, R] {
  IssuedCmd::host_effect(
    kind="router_forward",
    on_done=match on_done {
      Some(f) => fn(s) { Some(f(s)) }
      None => fn(_) { None }
    },
  )
}

// ---------------------------------------------------------------------------
// Form Validation (FormRule, FormFieldDef, FormValidator, FormState, FieldView)
// ---------------------------------------------------------------------------

///|
/// Controls when a validated form field begins displaying its validation result.
#derive(Eq, Debug)
pub(all) enum ValidationMode {
  OnSubmit
  OnBlur
  OnChange
}

///|
pub impl Show for ValidationMode with fn output(self, logger) {
  let s = match self {
    OnSubmit => "onSubmit"
    OnBlur => "onBlur"
    OnChange => "onChange"
  }
  logger.write_string(s)
}

///|
/// Derived UI validation state for a form field.
#derive(Eq, Debug)
pub(all) enum FieldView[A] {
  NotValidated(A)
  Validating(A)
  Valid(A)
  Invalid(A, Array[String])
}

///|
pub impl[A : Show] Show for FieldView[A] with fn output(self, logger) {
  match self {
    NotValidated(v) => {
      logger.write_string("NotValidated(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Validating(v) => {
      logger.write_string("Validating(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Valid(v) => {
      logger.write_string("Valid(")
      Show::output(v, logger)
      logger.write_string(")")
    }
    Invalid(v, errs) => {
      logger.write_string("Invalid(")
      Show::output(v, logger)
      logger.write_string(", [")
      for i, err in errs {
        if i > 0 {
          logger.write_string(", ")
        }
        Show::output(err, logger)
      }
      logger.write_string("])")
    }
  }
}

///|
/// A validation rule attached to a string form field.
pub struct FormRule {
  priv check : (String) -> String?
}

///|
/// Validate that a field's trimmed length is at least `min`.
pub fn FormRule::min_length(
  min : Int32,
  message~ : String = "Too short",
) -> FormRule {
  {
    check: fn(v) { if v.trim().length() < min { Some(message) } else { None } },
  }
}

///|
/// Validate that a field's trimmed length is at most `max`.
pub fn FormRule::max_length(
  max : Int32,
  message~ : String = "Too long",
) -> FormRule {
  {
    check: fn(v) { if v.trim().length() > max { Some(message) } else { None } },
  }
}

///|
/// Validate a basic email address (`local@domain.tld`).
pub fn FormRule::email(message~ : String = "Invalid email") -> FormRule {
  {
    check: fn(v) {
      let s = v.trim().to_owned()
      match s.find("@") {
        Some(at) if at > 0 => {
          let domain = s[at + 1:].to_owned()
          if domain.contains(".") &&
            !domain.has_prefix(".") &&
            !domain.has_suffix(".") {
            None
          } else {
            Some(message)
          }
        }
        _ => Some(message)
      }
    },
  }
}

///|
/// Construct a custom validation rule returning `Some(error_message)` on failure.
pub fn FormRule::custom(check : (String) -> String?) -> FormRule {
  { check, }
}

///|
/// Definition of a string form field accepted by `FormValidator::make_strings`.
pub struct FormFieldDef {
  priv name : String
  priv required_msg : String?
  priv rules : Array[FormRule]
  priv initial : String
}

///|
/// Declare a string form field with optional `required` message and `rules`.
pub fn form_field(
  name : String,
  required? : String,
  rules~ : ArrayView[FormRule] = [],
  initial~ : String = "",
) -> FormFieldDef {
  let rs : Array[FormRule] = Array(capacity=rules.length())
  for r in rules {
    rs.push(r)
  }
  { name, required_msg: required, rules: rs, initial, }
}

///|
/// Immutable JSON-serializable form state stored inside a component `Model`.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub struct FormState {
  values : Map[String, String]
  touched : Map[String, Bool]
  dirty : Map[String, Bool]
  submitted : Bool
}

///|
/// One derived validation pass over a `FormState`.
pub struct FormReport {
  priv views : Map[String, FieldView[String]]
  priv valid : Bool
}

///|
/// Read the derived `FieldView[String]` for `field_name` from this report.
pub fn FormReport::field_view(
  self : FormReport,
  field_name : String,
) -> FieldView[String] {
  self.views.get(field_name).unwrap_or(NotValidated(""))
}

///|
/// Return whether every field in this validation report is valid.
pub fn FormReport::is_valid(self : FormReport) -> Bool {
  self.valid
}

///|
/// Compiled string form validator supporting `OnSubmit`, `OnBlur`, and `OnChange` modes.
pub struct FormValidator {
  priv fields : Array[FormFieldDef]
  priv mode : ValidationMode
}

///|
/// Build a `FormValidator` from string `FormFieldDef`s and `mode`.
pub fn FormValidator::make_strings(
  fields : ArrayView[FormFieldDef],
  mode~ : ValidationMode = OnBlur,
) -> FormValidator {
  let fs : Array[FormFieldDef] = Array(capacity=fields.length())
  for f in fields {
    fs.push(f)
  }
  { fields: fs, mode, }
}

///|
/// Create the initial untouched `FormState`.
pub fn FormValidator::init(self : FormValidator) -> FormState {
  let values : Map[String, String] = Map([])
  for f in self.fields {
    values[f.name] = f.initial
  }
  { values, touched: Map([]), dirty: Map([]), submitted: false, }
}

///|
/// Update `field` with `value` and mark it dirty.
pub fn FormValidator::change(
  self : FormValidator,
  state : FormState,
  field : String,
  value : String,
) -> FormState {
  ignore(self)
  let values = state.values.copy()
  values[field] = value
  let dirty = state.dirty.copy()
  dirty[field] = true
  { ..state, values, dirty, }
}

///|
/// Mark `field` as blurred/touched.
pub fn FormValidator::blur(
  self : FormValidator,
  state : FormState,
  field : String,
) -> FormState {
  ignore(self)
  let touched = state.touched.copy()
  touched[field] = true
  { ..state, touched, }
}

///|
fn eval_field_errors(f : FormFieldDef, value : String) -> Array[String] {
  let errs : Array[String] = []
  let blank = value.trim().is_empty()
  match f.required_msg {
    Some(msg) if blank => {
      errs.push(msg)
      return errs
    }
    _ => ()
  }
  if !blank || f.required_msg is None {
    for rule in f.rules {
      match (rule.check)(value) {
        Some(msg) => errs.push(msg)
        None => ()
      }
    }
  }
  errs
}

///|
/// Validate `state` and produce a `FormReport` respecting `ValidationMode`.
pub fn FormValidator::validate(
  self : FormValidator,
  state : FormState,
) -> FormReport {
  let views : Map[String, FieldView[String]] = Map(
    [],
    capacity=self.fields.length(),
  )
  let mut all_valid = true
  for f in self.fields {
    let v = state.values.get(f.name).unwrap_or("")
    let errs = eval_field_errors(f, v)
    if !errs.is_empty() {
      all_valid = false
    }
    let show_result = if state.submitted {
      true
    } else {
      match self.mode {
        OnSubmit => false
        OnBlur => state.touched.get(f.name).unwrap_or(false)
        OnChange =>
          state.dirty.get(f.name).unwrap_or(false) ||
          state.touched.get(f.name).unwrap_or(false)
      }
    }
    if !show_result {
      views[f.name] = NotValidated(v)
    } else if errs.is_empty() {
      views[f.name] = Valid(v)
    } else {
      views[f.name] = Invalid(v, errs)
    }
  }
  { views, valid: all_valid, }
}

///|
/// Mark `state` as submitted and return `(next_state, is_valid)`.
pub fn FormValidator::submit(
  self : FormValidator,
  state : FormState,
) -> (FormState, Bool) {
  let next : FormState = { ..state, submitted: true, }
  let report = self.validate(next)
  (next, report.valid)
}

///|
/// Convenience helper returning `FieldView[String]` for one field.
pub fn FormValidator::field_view(
  self : FormValidator,
  state : FormState,
  field : String,
) -> FieldView[String] {
  self.validate(state).field_view(field)
}

// ---------------------------------------------------------------------------
// Document Head Entries & Component-Tree Folding (Head / HtmlHead)
// ---------------------------------------------------------------------------

///|
/// Declarative document `<head>` entry collected during SSR or mounted updates.
pub(all) enum HeadEntry {
  Title(String)
  TitleTemplate((String) -> String)
  Meta(name~ : String, content~ : String)
  MetaProperty(property~ : String, content~ : String, key~ : String?)
  MetaEx(
    name~ : String?,
    property~ : String?,
    content~ : String,
    key~ : String?,
  )
  Link(rel~ : String, href~ : String)
  LinkEx(
    rel~ : String,
    href~ : String,
    as_~ : String?,
    type_~ : String?,
    media~ : String?,
    crossorigin~ : String?,
    sizes~ : String?,
    hreflang~ : String?,
    key~ : String?,
  )
  Style(css~ : String, key~ : String?)
  JsonLd(value~ : Json, key~ : String?)
  HtmlLang(String)
  HtmlDir(String)
  HtmlClass(String)
  BodyClass(String)
  HtmlData(String, String)
  BodyData(String, String)
}

///|
/// Declare a document `<title>` head entry.
pub fn head_title(title : String) -> HeadEntry {
  Title(title)
}

///|
/// Declare a title template wrapping descendant titles (`Head.titleTemplate`).
pub fn head_title_template(apply : (String) -> String) -> HeadEntry {
  TitleTemplate(apply)
}

///|
/// Declare a `<meta name="..." content="...">` head entry (optionally keyed).
pub fn head_meta(name~ : String, content~ : String, key? : String) -> HeadEntry {
  match key {
    Some(_) => MetaEx(name=Some(name), property=None, content~, key~)
    None => Meta(name~, content~)
  }
}

///|
/// Declare a `<meta property="..." content="...">` head entry (e.g. `og:title`).
pub fn head_meta_property(
  property~ : String,
  content~ : String,
  key? : String,
) -> HeadEntry {
  MetaProperty(property~, content~, key~)
}

///|
/// Declare a `<link rel="..." href="...">` head entry.
pub fn head_link(rel~ : String, href~ : String) -> HeadEntry {
  Link(rel~, href~)
}

///|
/// Declare an extended `<link>` head entry with optional `as`, `type`, `media`, `crossorigin`, `sizes`, `hreflang`, and `key`.
pub fn head_link_ex(
  rel~ : String,
  href~ : String,
  as_? : String,
  type_? : String,
  media? : String,
  crossorigin? : String,
  sizes? : String,
  hreflang? : String,
  key? : String,
) -> HeadEntry {
  LinkEx(
    rel~,
    href~,
    as_~,
    type_~,
    media~,
    crossorigin~,
    sizes~,
    hreflang~,
    key~,
  )
}

///|
/// Sanitize inline `<style>` CSS text: normalize CRLF/CR to LF, replace NUL with U+FFFD,
/// and escape case-insensitive `</style` as `<\/style`.
pub fn sanitize_head_style(css : String) -> String {
  let norm = css
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
    .replace_all(old="\u{0000}", new="\u{FFFD}")
  let lower = norm.to_lower()
  if !lower.contains("</style") {
    return norm
  }
  let chars = norm.to_array()
  let lchars = lower.to_array()
  let n = chars.length()
  let pat : Array[Char] = ['<', '/', 's', 't', 'y', 'l', 'e']
  let buf = StringBuilder()
  let mut i = 0
  while i < n {
    if i + 7 <= n {
      let mut hit = true
      for j in 0..<7 {
        if lchars[i + j] != pat[j] {
          hit = false
          break
        }
      }
      if hit {
        buf.write_string("<\\/")
        for j in 2..<7 {
          buf.write_char(chars[i + j])
        }
        i += 7
        continue
      }
    }
    buf.write_char(chars[i])
    i += 1
  }
  buf.to_string()
}

///|
/// Declare an inline `<style>` head entry.
pub fn head_style(css : String, key? : String) -> HeadEntry {
  Style(css=sanitize_head_style(css), key~)
}

///|
fn write_canonical_json(value : Json, buf : StringBuilder) -> Unit {
  match value {
    Object(map) => {
      let keys : Array[String] = []
      for k, _ in map {
        keys.push(k)
      }
      keys.sort()
      buf.write_char('{')
      for i, k in keys {
        if i > 0 {
          buf.write_char(',')
        }
        buf.write_string(Json::string(k).stringify())
        buf.write_char(':')
        match map.get(k) {
          Some(v) => write_canonical_json(v, buf)
          None => buf.write_string("null")
        }
      }
      buf.write_char('}')
    }
    Array(items) => {
      buf.write_char('[')
      for i, item in items {
        if i > 0 {
          buf.write_char(',')
        }
        write_canonical_json(item, buf)
      }
      buf.write_char(']')
    }
    _ => buf.write_string(value.stringify())
  }
}

///|
/// Canonicalize a `Json` value for `<script type="application/ld+json">`:
/// sorts object keys recursively and escapes `<` as `\u003c` (`HtmlHead.canonicalJson`).
pub fn canonical_json_ld(value : Json) -> String {
  let buf = StringBuilder()
  write_canonical_json(value, buf)
  buf
  .to_string()
  .replace_all(old="<", new="\\u003c")
  .replace_all(old="\u{2028}", new="\\u2028")
  .replace_all(old="\u{2029}", new="\\u2029")
}

///|
/// Declare a `<script type="application/ld+json">` head entry.
pub fn head_json_ld(value : Json, key? : String) -> HeadEntry {
  JsonLd(value~, key~)
}

///|
/// Set `<html lang="...">`.
pub fn head_html_lang(lang : String) -> HeadEntry {
  HtmlLang(lang)
}

///|
/// Set `<html dir="...">` (`"ltr"` or `"rtl"`).
pub fn head_html_dir(dir : String) -> HeadEntry {
  HtmlDir(dir)
}

///|
/// Add whitespace-separated class tokens to `<html>`.
pub fn head_html_class(tokens : String) -> HeadEntry {
  HtmlClass(tokens)
}

///|
/// Add whitespace-separated class tokens to `<body>`.
pub fn head_body_class(tokens : String) -> HeadEntry {
  BodyClass(tokens)
}

///|
/// Set a `data-*` attribute on `<html>`.
pub fn head_html_data(name : String, value : String) -> HeadEntry {
  HtmlData(name, value)
}

///|
/// Set a `data-*` attribute on `<body>`.
pub fn head_body_data(name : String, value : String) -> HeadEntry {
  BodyData(name, value)
}

///|
/// Node in the component head tree collected before folding (`Head.Tree`).
pub(all) struct HeadTreeNode {
  path : String
  entries : Array[HeadEntry]
  children : Array[HeadTreeNode]
}

///|
/// Folded `<meta>` entry inside `ResolvedHead`.
#derive(Eq, Debug)
pub(all) struct ResolvedMeta {
  name : String?
  property : String?
  content : String
  key : String?
}

///|
/// Folded `<link>` entry inside `ResolvedHead`.
#derive(Eq, Debug)
pub(all) struct ResolvedLink {
  rel : String
  href : String
  as_ : String?
  type_ : String?
  media : String?
  crossorigin : String?
  sizes : String?
  hreflang : String?
  key : String?
}

///|
/// Folded `<style>` entry inside `ResolvedHead`.
#derive(Eq, Debug)
pub(all) struct ResolvedStyle {
  css : String
  key : String?
}

///|
/// Folded JSON-LD entry inside `ResolvedHead`.
#derive(Eq, Debug)
pub(all) struct ResolvedJsonLd {
  json : String
  key : String?
}

///|
/// Deterministic bottom-up folded `<head>` state across an active component tree (`HtmlHead`).
#derive(Eq, Debug)
pub(all) struct ResolvedHead {
  title : String?
  meta : Array[ResolvedMeta]
  links : Array[ResolvedLink]
  styles : Array[ResolvedStyle]
  json_ld : Array[ResolvedJsonLd]
  html_lang : String?
  html_dir : String?
  html_class : Array[String]
  body_class : Array[String]
  html_data : Map[String, String]
  body_data : Map[String, String]
}

///|
/// Return an empty `ResolvedHead`.
pub fn ResolvedHead::empty() -> ResolvedHead {
  {
    title: None,
    meta: [],
    links: [],
    styles: [],
    json_ld: [],
    html_lang: None,
    html_dir: None,
    html_class: [],
    body_class: [],
    html_data: Map([]),
    body_data: Map([]),
  }
}

///|
/// Compute the deduplication identity of a `ResolvedMeta` (`HtmlHead.identity`).
pub fn head_meta_identity(m : ResolvedMeta) -> String {
  match m.key {
    Some(k) => "meta key:" + k
    None =>
      match m.name {
        Some(n) => "meta name:" + n
        None =>
          match m.property {
            Some(p) => "meta property:" + p
            None => "meta content:" + m.content
          }
      }
  }
}

///|
/// Compute the deduplication identity of a `ResolvedLink` (`HtmlHead.identity`).
pub fn head_link_identity(l : ResolvedLink) -> String {
  if l.rel.to_lower() == "canonical" {
    "link canonical"
  } else {
    match l.key {
      Some(k) => "link key:" + k
      None => "link " + l.rel + " " + l.href
    }
  }
}

///|
/// Compute the deduplication identity of a `ResolvedStyle` (`HtmlHead.identity`).
pub fn head_style_identity(s : ResolvedStyle) -> String {
  match s.key {
    Some(k) => "style key:" + k
    None => "style css:" + s.css
  }
}

///|
/// Compute the deduplication identity of a `ResolvedJsonLd` (`HtmlHead.identity`).
pub fn head_json_ld_identity(j : ResolvedJsonLd) -> String {
  match j.key {
    Some(k) => "jsonld key:" + k
    None => "jsonld " + j.json
  }
}

///|
fn is_ascii_data_suffix_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '_' || ch == '-'
}

///|
/// Return `true` when `name` is a lowercased `data-[a-z0-9_-]+` attribute excluding framework-reserved `data-mbt-head`.
pub fn is_safe_data_attr_name(name : String) -> Bool {
  match name.strip_prefix("data-") {
    Some(suffix) => {
      if suffix.is_empty() || name == "data-mbt-head" {
        return false
      }
      for ch in suffix {
        if !is_ascii_data_suffix_char(ch) {
          return false
        }
      }
      true
    }
    None => false
  }
}

///|
fn normalize_head_data_name(name : String) -> String? {
  let raw_suffix = match name.to_lower().strip_prefix("data-") {
    Some(s) => s.to_owned()
    None => name.to_lower()
  }
  if raw_suffix.is_empty() {
    return None
  }
  for ch in raw_suffix {
    if !is_ascii_data_suffix_char(ch) {
      return None
    }
  }
  let full = "data-" + raw_suffix
  if full == "data-mbt-head" {
    None
  } else {
    Some(full)
  }
}

///|
fn push_head_class_tokens(
  raw : String,
  seen : Map[String, Bool],
  out : Array[String],
) -> Unit {
  let buf = StringBuilder()
  let flush = fn() {
    let tok = buf.to_string()
    buf.reset()
    if tok != "" && !seen.contains(tok) {
      seen[tok] = true
      out.push(tok)
    }
  }
  for ch in raw {
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '\u{000C}' {
      flush()
    } else {
      buf.write_char(ch)
    }
  }
  flush()
}

///|
fn upsert_meta(
  items : Array[ResolvedMeta],
  idx_map : Map[String, Int32],
  m : ResolvedMeta,
) -> Unit {
  let id = head_meta_identity(m)
  match idx_map.get(id) {
    Some(idx) => items[idx] = m
    None => {
      idx_map[id] = items.length()
      items.push(m)
    }
  }
}

///|
fn upsert_link(
  items : Array[ResolvedLink],
  idx_map : Map[String, Int32],
  l : ResolvedLink,
) -> Unit {
  let id = head_link_identity(l)
  match idx_map.get(id) {
    Some(idx) => items[idx] = l
    None => {
      idx_map[id] = items.length()
      items.push(l)
    }
  }
}

///|
fn upsert_style(
  items : Array[ResolvedStyle],
  idx_map : Map[String, Int32],
  s : ResolvedStyle,
) -> Unit {
  let id = head_style_identity(s)
  match idx_map.get(id) {
    Some(idx) => items[idx] = s
    None => {
      idx_map[id] = items.length()
      items.push(s)
    }
  }
}

///|
fn upsert_json_ld(
  items : Array[ResolvedJsonLd],
  idx_map : Map[String, Int32],
  j : ResolvedJsonLd,
) -> Unit {
  let id = head_json_ld_identity(j)
  match idx_map.get(id) {
    Some(idx) => items[idx] = j
    None => {
      idx_map[id] = items.length()
      items.push(j)
    }
  }
}

///|
/// Deterministically fold a component `HeadTreeNode` bottom-up into a single `ResolvedHead`:
/// - Child entries override ancestor entries; sibling children are ordered by `path`.
/// - `TitleTemplate` wraps descendant titles outward (never its own instance's `Title`).
/// - `Meta`/`Link`/`Style`/`JsonLd` deduplicate by identity; `HtmlClass`/`BodyClass` union preserving order.
pub fn merge_head_tree(tree : HeadTreeNode) -> ResolvedHead {
  let sorted_children = tree.children.copy()
  sorted_children.sort_by(fn(a, b) { a.path.compare(b.path) })
  let folded_children : Array[ResolvedHead] = Array(
    capacity=sorted_children.length(),
  )
  for c in sorted_children {
    folded_children.push(merge_head_tree(c))
  }
  let mut own_title : String? = None
  let mut template : ((String) -> String)? = None
  let meta : Array[ResolvedMeta] = []
  let meta_idx : Map[String, Int32] = Map([])
  let links : Array[ResolvedLink] = []
  let link_idx : Map[String, Int32] = Map([])
  let styles : Array[ResolvedStyle] = []
  let style_idx : Map[String, Int32] = Map([])
  let json_ld : Array[ResolvedJsonLd] = []
  let json_ld_idx : Map[String, Int32] = Map([])
  let mut html_lang : String? = None
  let mut html_dir : String? = None
  let html_class_seen : Map[String, Bool] = Map([])
  let html_class : Array[String] = []
  let body_class_seen : Map[String, Bool] = Map([])
  let body_class : Array[String] = []
  let html_data : Map[String, String] = Map([])
  let body_data : Map[String, String] = Map([])
  for entry in tree.entries {
    match entry {
      Title(t) => own_title = Some(t)
      TitleTemplate(f) => template = Some(f)
      Meta(name~, content~) =>
        upsert_meta(meta, meta_idx, {
          name: Some(name),
          property: None,
          content,
          key: None,
        })
      MetaProperty(property~, content~, key~) =>
        upsert_meta(meta, meta_idx, {
          name: None,
          property: Some(property),
          content,
          key,
        })
      MetaEx(name~, property~, content~, key~) =>
        upsert_meta(meta, meta_idx, { name, property, content, key, })
      Link(rel~, href~) =>
        upsert_link(links, link_idx, {
          rel,
          href,
          as_: None,
          type_: None,
          media: None,
          crossorigin: None,
          sizes: None,
          hreflang: None,
          key: None,
        })
      LinkEx(
        rel~,
        href~,
        as_~,
        type_~,
        media~,
        crossorigin~,
        sizes~,
        hreflang~,
        key~,
      ) =>
        upsert_link(links, link_idx, {
          rel,
          href,
          as_,
          type_,
          media,
          crossorigin,
          sizes,
          hreflang,
          key,
        })
      Style(css~, key~) =>
        upsert_style(styles, style_idx, { css: sanitize_head_style(css), key, })
      JsonLd(value~, key~) =>
        upsert_json_ld(json_ld, json_ld_idx, {
          json: canonical_json_ld(value),
          key,
        })
      HtmlLang(l) => html_lang = Some(l)
      HtmlDir(d) => html_dir = Some(d)
      HtmlClass(tokens) =>
        push_head_class_tokens(tokens, html_class_seen, html_class)
      BodyClass(tokens) =>
        push_head_class_tokens(tokens, body_class_seen, body_class)
      HtmlData(k, v) =>
        match normalize_head_data_name(k) {
          Some(dk) => html_data[dk] = v
          None => ()
        }
      BodyData(k, v) =>
        match normalize_head_data_name(k) {
          Some(dk) => body_data[dk] = v
          None => ()
        }
    }
  }
  let mut below_title : String? = None
  for child in folded_children {
    if child.title is Some(_) {
      below_title = child.title
    }
    for m in child.meta {
      upsert_meta(meta, meta_idx, m)
    }
    for l in child.links {
      upsert_link(links, link_idx, l)
    }
    for s in child.styles {
      upsert_style(styles, style_idx, s)
    }
    for j in child.json_ld {
      upsert_json_ld(json_ld, json_ld_idx, j)
    }
    if child.html_lang is Some(_) {
      html_lang = child.html_lang
    }
    if child.html_dir is Some(_) {
      html_dir = child.html_dir
    }
    for tok in child.html_class {
      if !html_class_seen.contains(tok) {
        html_class_seen[tok] = true
        html_class.push(tok)
      }
    }
    for tok in child.body_class {
      if !body_class_seen.contains(tok) {
        body_class_seen[tok] = true
        body_class.push(tok)
      }
    }
    for k, v in child.html_data {
      html_data[k] = v
    }
    for k, v in child.body_data {
      body_data[k] = v
    }
  }
  let resolved_title = match below_title {
    Some(bt) =>
      match template {
        Some(f) => Some(f(bt))
        None => Some(bt)
      }
    None => own_title
  }
  {
    title: resolved_title,
    meta,
    links,
    styles,
    json_ld,
    html_lang,
    html_dir,
    html_class,
    body_class,
    html_data,
    body_data,
  }
}

///|
/// Apply top-level `HeadEntry` overrides (e.g. from `render_to_html(..., head=[...])`)
/// on top of a folded component-tree `ResolvedHead`.
pub fn merge_head_overrides(
  base : ResolvedHead,
  overrides : ArrayView[HeadEntry],
) -> ResolvedHead {
  if overrides.is_empty() {
    return base
  }
  let base_entries : Array[HeadEntry] = []
  match base.title {
    Some(t) => base_entries.push(Title(t))
    None => ()
  }
  for m in base.meta {
    base_entries.push(
      MetaEx(name=m.name, property=m.property, content=m.content, key=m.key),
    )
  }
  for l in base.links {
    base_entries.push(
      LinkEx(
        rel=l.rel,
        href=l.href,
        as_=l.as_,
        type_=l.type_,
        media=l.media,
        crossorigin=l.crossorigin,
        sizes=l.sizes,
        hreflang=l.hreflang,
        key=l.key,
      ),
    )
  }
  for s in base.styles {
    base_entries.push(Style(css=s.css, key=s.key))
  }
  for j in base.json_ld {
    let parsed_j : Json = @json.parse(j.json) catch { _ => Json::null() }
    base_entries.push(JsonLd(value=parsed_j, key=j.key))
  }
  match base.html_lang {
    Some(l) => base_entries.push(HtmlLang(l))
    None => ()
  }
  match base.html_dir {
    Some(d) => base_entries.push(HtmlDir(d))
    None => ()
  }
  if !base.html_class.is_empty() {
    base_entries.push(HtmlClass(base.html_class.join(" ")))
  }
  if !base.body_class.is_empty() {
    base_entries.push(BodyClass(base.body_class.join(" ")))
  }
  for k, v in base.html_data {
    base_entries.push(HtmlData(k, v))
  }
  for k, v in base.body_data {
    base_entries.push(BodyData(k, v))
  }
  merge_head_tree({
    path: "",
    entries: base_entries,
    children: [
      { path: "~override", entries: overrides.to_owned(), children: [], },
    ],
  })
}
