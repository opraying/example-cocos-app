///|
/// `moon bench` cases for CSS color parsing.

///|
test "bench: Color::parse hex/rgb/oklch (6 strings)" (b : @bench.T) {
  let inputs = [
    "#3b82f6", "#0f172acc", "rgb(59 130 246)", "rgb(59, 130, 246, 0.5)", "oklch(62.3% 0.214 259.8)",
    "oklab(0.6 -0.1 0.1)",
  ]
  b.bench(() => {
    for s in inputs {
      b.keep(@Colors.Color::parse(s))
    }
  })
}

///|
test "bench: Color::parse hsl/hwb/lab/lch/color() (6 strings)" (b : @bench.T) {
  let inputs = [
    "hsl(217 91% 60%)", "hsla(217deg, 91%, 60%, 0.5)", "hwb(200 10% 20%)", "lab(50% 40 -20)",
    "lch(60% 50 120)", "color(display-p3 0.2 0.5 0.9)",
  ]
  b.bench(() => {
    for s in inputs {
      b.keep(@Colors.Color::parse(s))
    }
  })
}

///|
test "bench: srgb_to_linear 8-bit channels (256)" (b : @bench.T) {
  b.bench(() => {
    let mut acc = 0.0
    for k in 0..<256 {
      acc = acc + @Colors.srgb_to_linear(k.to_double() / 255.0)
    }
    b.keep(acc)
  })
}
