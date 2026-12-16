/// - **Overlay**: builder-values — MoonBit source codegen for a complete `DesignSystemSpec` token patch.

///|
fn mbt_src_f64(x : Double) -> String {
  let s = x.to_string()
  if s.contains(".") || s.contains("e") || s.contains("n") {
    s
  } else {
    s + ".0"
  }
}

///|
fn mbt_src_u32(v : UInt32) -> String {
  let digits = "0123456789ABCDEF"
  let out = StringBuilder(capacity=11)
  out.write_string("0x")
  for shift in [28, 24, 20, 16, 12, 8, 4, 0] {
    let nib = ((v >> shift) & 0xFU).reinterpret_as_int()
    out.write_char(digits.get_char(nib).unwrap_or('0'))
  }
  out.write_char('U')
  out.to_string()
}

///|
fn mbt_src_string(s : String) -> String {
  let out = StringBuilder(capacity=s.length() + 2)
  out.write_char('"')
  for ch in s {
    match ch {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\n' | '\r' | '\t' => out.write_char(' ')
      _ => out.write_char(ch)
    }
  }
  out.write_char('"')
  out.to_string()
}

///|
fn write_mbt_map(
  out : StringBuilder,
  name : String,
  ty : String,
  entries : Array[(String, String)],
) -> Unit {
  out.write_string("  let \{name} : Map[String, \{ty}] = Map([")
  if entries.length() == 0 {
    out.write_string("])\n")
    return
  }
  out.write_string("\n")
  for e in entries {
    let (k, v) = e
    let key = mbt_src_string(k)
    // moonfmt keeps a tuple on one line only while it fits in 80 columns.
    if key.length() + v.length() + 9 <= 80 {
      out.write_string("    (\{key}, \{v}),\n")
    } else {
      out.write_string("    (\n      \{key}, \{v},\n    ),\n")
    }
  }
  out.write_string("  ])\n")
}

///|
/// Generate a moonfmt-style MoonBit function that rebuilds every token of this spec
/// (light / dark colors, spacing, radii, corner curve, border widths,
/// numbers, fonts, type scale, shadows, durations, springs, style vars) as a
/// `DesignTokensPatch` over `<style_pkg>.default_design_system()`.
///
/// `style_pkg` is the package alias that exposes the design-system types at
/// the paste site: `@style` in an app that re-exports these types, `@TailwindTokens`
/// for direct `opraying/tailwind` users. Component `parts` are not emitted,
/// so the base spec's recipes are kept.
pub fn DesignSystemSpec::to_moonbit_source(
  self : DesignSystemSpec,
  fn_name~ : String = "design_system",
  style_pkg~ : String = "@style",
) -> String {
  let t = self.tokens
  let p = style_pkg
  let out = StringBuilder(capacity=16384)
  out.write_string("///|\n")
  out.write_string(
    "/// `\{self.name}` design system: complete token patch over the default spec.\n",
  )
  out.write_string("pub fn \{fn_name}() -> \{p}.DesignSystemSpec {\n")
  let colors = fn(m : Map[String, UInt32]) -> Array[(String, String)] {
    sorted_map_keys(m).map(fn(k) { (k, mbt_src_u32(m[k])) })
  }
  let doubles = fn(m : Map[String, Double]) -> Array[(String, String)] {
    sorted_map_keys(m).map(fn(k) { (k, mbt_src_f64(m[k])) })
  }
  write_mbt_map(out, "light", "UInt32", colors(t.light))
  write_mbt_map(out, "dark", "UInt32", colors(t.dark))
  write_mbt_map(out, "radii", "Double", doubles(t.radii))
  write_mbt_map(out, "border_widths", "Double", doubles(t.border_widths))
  write_mbt_map(out, "numbers", "Double", doubles(t.numbers))
  write_mbt_map(
    out,
    "fonts",
    "String",
    sorted_map_keys(t.fonts).map(fn(k) { (k, mbt_src_string(t.fonts[k])) }),
  )
  write_mbt_map(
    out,
    "text_scale",
    "\{p}.TextScaleEntry",
    sorted_map_keys(t.text_scale).map(fn(k) {
      let e = t.text_scale[k]
      (
        k,
        "\{p}.TextScaleEntry::new(\{mbt_src_f64(e.font_size)}, \{mbt_src_f64(e.line_height)})",
      )
    }),
  )
  // Shadows are written in moonfmt's multi-line layout (the calls never fit
  // on one line).
  out.write_string(
    "  let shadows : Map[String, Array[\{p}.BoxShadowSpec]] = Map([\n",
  )
  for k in sorted_map_keys(t.shadows) {
    let layers = t.shadows[k]
    if layers.length() == 0 {
      out.write_string("    (\{mbt_src_string(k)}, []),\n")
      continue
    }
    out.write_string("    (\n      \{mbt_src_string(k)},\n      [\n")
    for l in layers {
      out.write_string("        \{p}.BoxShadowSpec::new(\n")
      out.write_string("          dx=\{mbt_src_f64(l.dx)},\n")
      out.write_string("          dy=\{mbt_src_f64(l.dy)},\n")
      out.write_string("          blur=\{mbt_src_f64(l.blur)},\n")
      out.write_string("          spread=\{mbt_src_f64(l.spread)},\n")
      out.write_string("          color=\{mbt_src_u32(l.color)},\n")
      out.write_string("          inset=\{l.inset},\n")
      if l.token.length() > 0 {
        out.write_string("          token=\{mbt_src_string(l.token)},\n")
      }
      out.write_string("        ),\n")
    }
    out.write_string("      ],\n    ),\n")
  }
  out.write_string("  ])\n")
  write_mbt_map(out, "durations", "Double", doubles(t.durations))
  write_mbt_map(
    out,
    "springs",
    "(Double, Double, Double)",
    sorted_map_keys(t.springs).map(fn(k) {
      let (stiffness, damping, mass) = t.springs[k]
      (
        k,
        "(\{mbt_src_f64(stiffness)}, \{mbt_src_f64(damping)}, \{mbt_src_f64(mass)})",
      )
    }),
  )
  write_mbt_map(
    out,
    "vars",
    "String",
    sorted_map_keys(t.vars).map(fn(k) { (k, mbt_src_string(t.vars[k])) }),
  )
  let curve = match t.corner_curve {
    Circular => "Circular"
    Continuous => "Continuous"
    Bevel => "Bevel"
    Square => "Square"
  }
  out.write_string(
    "  \{p}.default_design_system().extend_spec(name=\{mbt_src_string(self.name)}, tokens_patch={\n",
  )
  out.write_string("    light: Some(light),\n")
  out.write_string("    dark: Some(dark),\n")
  out.write_string("    spacing_unit: Some(\{mbt_src_f64(t.spacing_unit)}),\n")
  out.write_string("    numbers: Some(numbers),\n")
  out.write_string("    radii: Some(radii),\n")
  out.write_string("    corner_curve: Some(\{p}.CornerCurve::\{curve}),\n")
  out.write_string("    border_widths: Some(border_widths),\n")
  out.write_string("    fonts: Some(fonts),\n")
  out.write_string("    text_scale: Some(text_scale),\n")
  out.write_string("    shadows: Some(shadows),\n")
  out.write_string("    durations: Some(durations),\n")
  out.write_string("    springs: Some(springs),\n")
  out.write_string("    vars: Some(vars),\n")
  out.write_string("  })\n}\n")
  out.to_string()
}
