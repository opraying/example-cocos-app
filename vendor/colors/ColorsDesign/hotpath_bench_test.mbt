///|
/// `moon bench` cases for the contrast / theme hot paths.

///|
fn bench_accents() -> Array[@Colors.Color] {
  [
    @Colors.Color::rgb(r=59, g=130, b=246),
    @Colors.Color::rgb(r=22, g=163, b=74),
    @Colors.Color::rgb(r=217, g=119, b=6),
    @Colors.Color::rgb(r=225, g=29, b=72),
  ]
}

///|
test "bench: wcag_contrast + contrast_apca (64 color pairs)" (b : @bench.T) {
  let cs = bench_accents()
  let rgbas = cs.map(c => c.to_rgba())
  let bgs = [
    @Colors.Rgba::white(),
    @Colors.Rgba::black(),
    @Colors.Color::rgb(r=17, g=19, b=24).to_rgba(),
    rgbas[1],
  ]
  b.bench(() => {
    for _ in 0..<4 {
      for fg in rgbas {
        for bg in bgs {
          b.keep(
            @ColorsDesign.wcag_contrast(fg, bg) +
            @ColorsDesign.contrast_apca(text=fg, bg~),
          )
        }
      }
    }
  })
}

///|
test "bench: solve_for_contrast (4 accents x 5 targets)" (b : @bench.T) {
  let cs = bench_accents()
  b.bench(() => {
    for c in cs {
      for t in [1.5, 3.0, 4.5, 7.0, 11.0] {
        b.keep(
          @ColorsDesign.solve_for_contrast(
            c.to_rgba(),
            @Colors.Rgba::white(),
            t,
          ),
        )
      }
    }
  })
}

///|
test "bench: generate_accessible_scale (4 accents)" (b : @bench.T) {
  let cs = bench_accents()
  b.bench(() => {
    for c in cs {
      b.keep(
        @ColorsDesign.generate_accessible_scale(
          c.to_rgba(),
          @Colors.Rgba::white(),
        ),
      )
    }
  })
}

///|
test "bench: generate_surface_scheme light + dark" (b : @bench.T) {
  let accent = @Colors.Color::rgb(r=59, g=130, b=246)
  b.bench(() => {
    b.keep(
      @ColorsDesign.generate_surface_scheme(
        @ColorsDesign.ThemeSeed::light(accent~),
      ),
    )
    b.keep(
      @ColorsDesign.generate_surface_scheme(
        @ColorsDesign.ThemeSeed::dark(accent~),
      ),
    )
  })
}

///|
test "bench: solve_fill_pair (4 accents)" (b : @bench.T) {
  let cs = bench_accents()
  b.bench(() => {
    for c in cs {
      b.keep(@ColorsDesign.solve_fill_pair(c))
    }
  })
}
