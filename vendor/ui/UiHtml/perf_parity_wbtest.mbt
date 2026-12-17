// Differential parity tests for the SSR escaping and Markdown block-prefix
// scanner rewrites. Each `ref_*` function is a verbatim copy of the previous
// implementation.

///|
/// Escape text content for safe HTML5 interpolation.
fn ref_escape_html_text(raw : String) -> String {
  let buf = StringBuilder()
  for ch in raw {
    match ch {
      '&' => buf.write_string("&amp;")
      '<' => buf.write_string("&lt;")
      '>' => buf.write_string("&gt;")
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Escape an HTML5 double-quoted attribute value.
fn ref_escape_html_attr(raw : String) -> String {
  let buf = StringBuilder()
  for ch in raw {
    match ch {
      '&' => buf.write_string("&amp;")
      '<' => buf.write_string("&lt;")
      '>' => buf.write_string("&gt;")
      '"' => buf.write_string("&quot;")
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn ref_write_rendered_node(
  node : @Ui.RenderedNode,
  buf : StringBuilder,
  last_was_text : Ref[Bool],
) -> Unit {
  match node {
    REmpty => ()
    RText(s) =>
      if s != "" {
        if last_was_text.val {
          buf.write_string("<!--$-->")
        }
        buf.write_string(ref_escape_html_text(s))
        last_was_text.val = true
      }
    RDynText(compute) => {
      let s = compute()
      if s != "" {
        if last_was_text.val {
          buf.write_string("<!--$-->")
        }
        buf.write_string(ref_escape_html_text(s))
        last_was_text.val = true
      }
    }
    RFragment(items) =>
      for c in items {
        ref_write_rendered_node(c, buf, last_was_text)
      }
    RElement(tag~, attrs~, dyn_attrs~, props~, children~, ..) => {
      last_was_text.val = false
      buf.write_char('<')
      buf.write_string(tag)
      let mut has_value_attr = false
      for pair in attrs {
        if pair.0 == "value" {
          has_value_attr = true
        }
        buf.write_char(' ')
        buf.write_string(pair.0)
        if pair.1 != "" {
          buf.write_string("=\"")
          buf.write_string(ref_escape_html_attr(pair.1))
          buf.write_char('"')
        }
      }
      for pair in dyn_attrs {
        let val = (pair.1)()
        if pair.0 == "value" {
          has_value_attr = true
        }
        buf.write_char(' ')
        buf.write_string(pair.0)
        if val != "" {
          buf.write_string("=\"")
          buf.write_string(ref_escape_html_attr(val))
          buf.write_char('"')
        }
      }
      // Reflect controlled `value` / `checked` props into SSR markup so initial HTML matches client state.
      for pair in props {
        match pair {
          ("value", Str(v)) if !has_value_attr => {
            buf.write_string(" value=\"")
            buf.write_string(ref_escape_html_attr(v))
            buf.write_char('"')
          }
          ("checked", Bool(true)) => buf.write_string(" checked")
          _ => ()
        }
      }
      buf.write_char('>')
      if !is_void_tag(tag) {
        let child_last_text = Ref(false)
        for c in children {
          ref_write_rendered_node(c, buf, child_last_text)
        }
        buf.write_string("</")
        buf.write_string(tag)
        buf.write_char('>')
      }
    }
  }
}

///|
fn ref_heading_level(line : String) -> (Int32, String)? {
  let chars = line.to_array()
  let mut hashes = 0
  while hashes < chars.length() && hashes < 6 && chars[hashes] == '#' {
    hashes += 1
  }
  if hashes > 0 && hashes < chars.length() && chars[hashes] == ' ' {
    Some(
      (hashes, slice_chars(chars, hashes + 1, chars.length()).trim().to_owned()),
    )
  } else {
    None
  }
}

///|
fn ref_is_ordered_item(line : String) -> String? {
  let chars = line.to_array()
  let mut i = 0
  while i < chars.length() && chars[i] >= '0' && chars[i] <= '9' {
    i += 1
  }
  if i > 0 && i + 1 < chars.length() && chars[i] == '.' && chars[i + 1] == ' ' {
    Some(slice_chars(chars, i + 2, chars.length()))
  } else {
    None
  }
}

///|
fn ref_is_horizontal_rule(trimmed : String) -> Bool {
  if trimmed.length() < 3 {
    return false
  }
  let chars = trimmed.to_array()
  let first = chars[0]
  if first != '-' && first != '*' && first != '_' {
    return false
  }
  for c in chars {
    if c != first {
      return false
    }
  }
  true
}

///|
priv struct HRng {
  mut s : UInt64
}

///|
fn HRng::next(self : HRng, n : Int32) -> Int32 {
  self.s = self.s * 6364136223846793005UL + 1442695040888963407UL
  ((self.s >> 33).to_int() & 0x7fffffff) % n
}

///|
fn parity_atoms() -> Array[String] {
  [
    "a",
    "Z",
    " ",
    "&",
    "<",
    ">",
    "\"",
    "'",
    "#",
    "##",
    "1",
    "9",
    "0",
    ".",
    "-",
    "*",
    "_",
    "é",
    "😀",
    "\n",
    "&amp;",
    "x y",
    String::from_array([(0xD800).unsafe_to_char()]),
    String::from_array([(0xDFFF).unsafe_to_char(), 'q']),
  ]
}

///|
fn rand_text(rng : HRng, max : Int32) -> String {
  let parity_atoms = parity_atoms()
  let sb = StringBuilder()
  for _ in 0..<rng.next(max) {
    sb.write_string(parity_atoms[rng.next(parity_atoms.length())])
  }
  sb.to_string()
}

///|
test "escape_html_text / escape_html_attr match the char-by-char reference" {
  let rng = { s: 19, }
  for _ in 0..<5000 {
    let s = rand_text(rng, 12)
    assert_eq(escape_html_text(s), ref_escape_html_text(s))
    assert_eq(escape_html_attr(s), ref_escape_html_attr(s))
  }
  // unchanged inputs are returned without copying
  let clean = "plain text é 😀"
  assert_true(physical_equal(escape_html_text(clean), clean))
  assert_true(physical_equal(escape_html_attr(clean), clean))
}

///|
fn gen_view(rng : HRng, depth : Int32) -> @Ui.ViewNode[Unit, @Ui.NoEnv] {
  match rng.next(if depth > 3 { 3 } else { 5 }) {
    0 => @Ui.ViewNode::fragment([])
    1 => @Ui.ViewNode::text(rand_text(rng, 6))
    2 => {
      let t = rand_text(rng, 6)
      @Ui.ViewBuilder::make("b").dyn_text_child(fn() { t })
    }
    3 =>
      @Ui.ViewNode::fragment(
        Array::makei(rng.next(3), fn(_) { gen_view(rng, depth + 1) }),
      )
    _ => {
      let tags = ["div", "input", "br", "span"]
      let names = ["value", "class", "title", "checked"]
      let b : @Ui.ViewBuilder[Unit, @Ui.NoEnv] = @Ui.ViewBuilder::make(
        tags[rng.next(4)],
      )
      for _ in 0..<rng.next(6) {
        let name = names[rng.next(4)]
        let v = rand_text(rng, 4)
        match rng.next(4) {
          0 => ignore(b.attr(name, v))
          1 => ignore(b.dyn_attr(name, fn() { v }))
          2 => ignore(b.prop_str("value", v))
          _ => ignore(b.prop_bool("checked", rng.next(2) == 0))
        }
      }
      b.children(Array::makei(rng.next(3), fn(_) { gen_view(rng, depth + 1) }))
    }
  }
}

///|
test "render_node_to_html matches the escape-then-copy reference" {
  let rng = { s: 23, }
  for _ in 0..<1500 {
    let node = gen_view(rng, 0)
    let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = component(
      "parity",
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, _) { ctx.set(()) },
      view=fn(_, _) { node },
    )
    let tree = @Ui.MountedTree::mount(comp, (), @Ui.RuntimeContext::new())
    let rendered = tree.render()
    let buf = StringBuilder()
    ref_write_rendered_node(rendered, buf, Ref(false))
    assert_eq(render_node_to_html(rendered), buf.to_string())
    tree.dispose()
  }
}

///|
test "markdown block-prefix scanners match the to_array reference" {
  let rng = { s: 29, }
  for _ in 0..<20000 {
    let s = rand_text(rng, 8)
    assert_eq(heading_level(s), ref_heading_level(s))
    assert_eq(is_ordered_item(s), ref_is_ordered_item(s))
    assert_eq(is_horizontal_rule(s), ref_is_horizontal_rule(s))
  }
  for
    s in [
      "# a", "###### six", "####### seven", "#", "#x", "1. a", "12. 😀", "1.",
      "---", "***", "-_-", "___ ",
    ] {
    assert_eq(heading_level(s), ref_heading_level(s))
    assert_eq(is_ordered_item(s), ref_is_ordered_item(s))
    assert_eq(is_horizontal_rule(s), ref_is_horizontal_rule(s))
  }
}
