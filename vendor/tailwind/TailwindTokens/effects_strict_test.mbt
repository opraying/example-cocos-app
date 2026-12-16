///|
test "parse_box_shadows rejects invalid CSS shadows per W3C Backgrounds (B-P2-01)" {
  // Exact ring0-probe B-P2-01 cases
  assert_eq(
    @TailwindTokens.parse_box_shadows("2px 4px 6px bogus_invalid_token"),
    None,
  )
  assert_eq(@TailwindTokens.parse_box_shadows("1px 2px 3px 4px 5px"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("0px 4px -5px #000000"), None)

  // Unknown tokens in any position
  assert_eq(@TailwindTokens.parse_box_shadows("bogus 2px 4px"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("2px bogus 4px"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("2px 4px #000 extra"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("50% 4px 6px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("2 4 6 #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("nanpx 4px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("infpx 4px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("1.px 4px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("0 4px 6px var(--other)"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("0 4px 6px var(--color-)"), None)
  assert_eq(
    @TailwindTokens.parse_box_shadows("0 4px 6px var(--color-bad!name)"),
    None,
  )

  // Too few or too many length tokens, or non-contiguous (split) lengths
  assert_eq(@TailwindTokens.parse_box_shadows(""), None)
  assert_eq(@TailwindTokens.parse_box_shadows("   "), None)
  assert_eq(@TailwindTokens.parse_box_shadows("none"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("#000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("inset #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("2px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("1px 2px 3px 4px 5px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("1px #000 2px"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("1px inset 2px"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("1px 2px #000 3px"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("1px 2px inset 3px"), None)

  // Duplicate `inset` or duplicate color tokens
  assert_eq(
    @TailwindTokens.parse_box_shadows("inset inset 0 2px 4px #000"),
    None,
  )
  assert_eq(
    @TailwindTokens.parse_box_shadows("inset 0 2px 4px #000 inset"),
    None,
  )
  assert_eq(@TailwindTokens.parse_box_shadows("inset 0 2px 4px INSET"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("0 2px 4px red blue"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("#000 0 2px 4px #fff"), None)
  assert_eq(
    @TailwindTokens.parse_box_shadows("0 2px 4px var(--color-edge) #000"),
    None,
  )
  assert_eq(
    @TailwindTokens.parse_box_shadows("#000 0 2px 4px var(--color-edge)"),
    None,
  )
  assert_eq(
    @TailwindTokens.parse_box_shadows(
      "0 2px 4px var(--color-edge) var(--color-primary)",
    ),
    None,
  )

  // Negative blur radius rejected across units and with spread/inset
  assert_eq(@TailwindTokens.parse_box_shadows("0 4px -0.5px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("0 4px -1px 2px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("inset 0 4px -1rem #000"), None)

  // Malformed comma lists, unbalanced parentheses, or one bad layer in multi-shadow
  assert_eq(@TailwindTokens.parse_box_shadows(", 0 2px 4px #000"), None)
  assert_eq(@TailwindTokens.parse_box_shadows("0 2px 4px #000,"), None)
  assert_eq(
    @TailwindTokens.parse_box_shadows("0 2px 4px #000, , 0 4px 8px #000"),
    None,
  )
  assert_eq(
    @TailwindTokens.parse_box_shadows("0 2px 4px rgba(0, 0, 0, 0.2"),
    None,
  )
  assert_eq(
    @TailwindTokens.parse_box_shadows("0 2px 4px rgba(0, 0, 0, 0.2))"),
    None,
  )
  assert_eq(
    @TailwindTokens.parse_box_shadows("0 1px 2px #000, 0 2px -5px #000"),
    None,
  )
  assert_eq(
    @TailwindTokens.parse_box_shadows("0 1px 2px #000, 1px 2px 3px 4px 5px"),
    None,
  )
  assert_eq(
    @TailwindTokens.parse_box_shadows("0 1px 2px #000, 0 2px bogus"),
    None,
  )
}

///|
test "parse_box_shadows accepts valid W3C CSS shadows and round-trips Tailwind ladders" {
  // 2, 3, and 4 lengths, negative dx/dy/spread, zero blur, rem/em/pt, inset/color order
  let two = @TailwindTokens.parse_box_shadows("2px 4px").unwrap()
  assert_eq(two.length(), 1)
  assert_eq(two[0].dx, 2.0)
  assert_eq(two[0].dy, 4.0)
  assert_eq(two[0].blur, 0.0)
  assert_eq(two[0].spread, 0.0)
  assert_eq(two[0].inset, false)

  let neg_offsets_spread = @TailwindTokens.parse_box_shadows(
    "-2px -4px 6px -3px rgba(0, 0, 0, 0.25)",
  ).unwrap()
  assert_eq(neg_offsets_spread.length(), 1)
  assert_eq(neg_offsets_spread[0].dx, -2.0)
  assert_eq(neg_offsets_spread[0].dy, -4.0)
  assert_eq(neg_offsets_spread[0].blur, 6.0)
  assert_eq(neg_offsets_spread[0].spread, -3.0)
  assert_eq(neg_offsets_spread[0].color, 0x00000040U)

  let zero_blur = @TailwindTokens.parse_box_shadows("0 4px -0px #000").unwrap()
  assert_eq(zero_blur[0].blur, 0.0)
  assert_eq(zero_blur[0].color, 0x000000FFU)

  let units = @TailwindTokens.parse_box_shadows(
    "0 0.25rem 0.5rem -0.125rem rgb(0 0 0 / 0.2)",
  ).unwrap()
  assert_eq(units[0].dx, 0.0)
  assert_eq(units[0].dy, 4.0)
  assert_eq(units[0].blur, 8.0)
  assert_eq(units[0].spread, -2.0)
  assert_eq(units[0].color, 0x00000033U)

  // Valid component permutations (`inset` and color before/after contiguous lengths)
  let p1 = @TailwindTokens.parse_box_shadows("#ff0000 inset 2px 4px").unwrap()
  assert_true(p1[0].inset)
  assert_eq(p1[0].color, 0xFF0000FFU)
  assert_eq(p1[0].dx, 2.0)
  assert_eq(p1[0].dy, 4.0)

  let p2 = @TailwindTokens.parse_box_shadows(
    "rgb(255 0 0 / 0.5) 2px 4px 6px INSET",
  ).unwrap()
  assert_true(p2[0].inset)
  assert_eq(p2[0].color, 0xFF000080U)
  assert_eq(p2[0].blur, 6.0)

  let tok_layer = @TailwindTokens.parse_box_shadows(
    "0px 4px 0px 0px var(--color-edge)",
  ).unwrap()
  assert_eq(tok_layer[0].token, "edge")
  assert_eq(tok_layer[0].dy, 4.0)

  // CSS Color 4 color-mix with nested commas and spaces
  let cm = @TailwindTokens.parse_box_shadows(
    "0 2px 6px color-mix(in srgb, #ff0000 50%, #0000ff), inset 0 1px 0 oklch(0.9 0.02 250 / 50%)",
  ).unwrap()
  assert_eq(cm.length(), 2)
  assert_eq(cm[0].inset, false)
  assert_eq(cm[1].inset, true)

  // Every built-in default shadow ladder entry round-trips via box_shadows_to_css
  for k, layers in @TailwindTokens.default_shadows() {
    if layers.length() > 0 {
      let css = @TailwindTokens.box_shadows_to_css(layers)
      match @TailwindTokens.parse_box_shadows(css) {
        Some(parsed) => assert_eq(parsed.length(), layers.length())
        None => fail("default shadow '\{k}' failed round-trip: \{css}")
      }
    }
  }
}

///|
test "FilterOp, parse_drop_shadow, and FilterSpec backwards compatibility" {
  // Structured DropShadow parsing (2 or 3 lengths, optional color, Tailwind var fallback)
  assert_eq(
    @TailwindTokens.parse_drop_shadow("0 4px 4px red"),
    Some(
      @TailwindTokens.FilterOp::DropShadow(
        dx=0.0,
        dy=4.0,
        blur=4.0,
        color=0xFF0000FFU,
      ),
    ),
  )
  assert_eq(
    @TailwindTokens.parse_drop_shadow("2px 4px #00ff00"),
    Some(
      @TailwindTokens.FilterOp::DropShadow(
        dx=2.0,
        dy=4.0,
        blur=0.0,
        color=0x00FF00FFU,
      ),
    ),
  )
  assert_eq(
    @TailwindTokens.parse_drop_shadow(
      "0 4px 4px var(--tw-drop-shadow-color, rgb(0 0 0 / 0.15))",
    ),
    Some(
      @TailwindTokens.FilterOp::DropShadow(
        dx=0.0,
        dy=4.0,
        blur=4.0,
        color=0x00000026U,
      ),
    ),
  )
  assert_eq(
    @TailwindTokens.parse_drop_shadow(
      "0 4px 4px var(--tw-drop-shadow-color, rgb(0 0 0 / 0.15))",
      color_override=Some(0x2B7FFFFFU),
    ),
    Some(
      @TailwindTokens.FilterOp::DropShadow(
        dx=0.0,
        dy=4.0,
        blur=4.0,
        color=0x2B7FFFFFU,
      ),
    ),
  )
  // Invalid drop-shadow syntax rejected (inset, 4th spread length, negative blur, unknown token)
  assert_eq(@TailwindTokens.parse_drop_shadow("inset 0 4px 4px #000"), None)
  assert_eq(@TailwindTokens.parse_drop_shadow("0 4px 4px 2px #000"), None)
  assert_eq(@TailwindTokens.parse_drop_shadow("0 4px -2px #000"), None)
  assert_eq(@TailwindTokens.parse_drop_shadow("0 4px 4px bogus"), None)
  assert_eq(@TailwindTokens.parse_drop_shadow("0 4px 4px red blue"), None)

  // Ordered FilterOp formatting & Show
  let ops_a : Array[@TailwindTokens.FilterOp] = [
    Brightness(1.1),
    Blur(8.0),
    DropShadow(dx=0.0, dy=4.0, blur=4.0, color=0xFF0000FFU),
  ]
  let ops_b : Array[@TailwindTokens.FilterOp] = [
    Blur(8.0),
    Brightness(1.1),
    DropShadow(dx=0.0, dy=4.0, blur=4.0, color=0xFF0000FFU),
  ]
  assert_eq(
    @TailwindTokens.filters_to_css(ops_a),
    "brightness(1.1) blur(8px) drop-shadow(0px 4px 4px rgb(255, 0, 0))",
  )
  assert_eq(
    @TailwindTokens.filters_to_css(ops_b),
    "blur(8px) brightness(1.1) drop-shadow(0px 4px 4px rgb(255, 0, 0))",
  )
  assert_eq("\{ops_a[0]}", "brightness(1.1)")

  // FilterSpec::from_ops populates both ordered ops and legacy flat fields
  let fa = @TailwindTokens.FilterSpec::from_ops(ops_a)
  let fb = @TailwindTokens.FilterSpec::from_ops(ops_b)
  assert_not_eq(fa, fb)
  assert_eq(fa.brightness, Some(1.1))
  assert_eq(fa.blur_px, Some(8.0))
  assert_true(fa.drop_shadow is Some(_))
  assert_eq(fa.ops, ops_a)
  assert_eq(fb.ops, ops_b)
  assert_eq(
    fa.to_css(),
    "brightness(1.1) blur(8px) drop-shadow(0px 4px 4px rgb(255, 0, 0))",
  )
  assert_eq(
    fb.to_css(),
    "blur(8px) brightness(1.1) drop-shadow(0px 4px 4px rgb(255, 0, 0))",
  )

  // Legacy flat-field mutation remains 100% compatible
  let legacy = @TailwindTokens.FilterSpec::default()
  assert_true(legacy.is_empty())
  assert_eq(legacy.ops.length(), 0)
  legacy.blur_px = Some(8.0)
  legacy.brightness = Some(1.1)
  assert_true(!legacy.is_empty())
  assert_eq(legacy.to_css(), "blur(8px) brightness(1.1)")
  assert_eq(legacy.effective_ops(), [Blur(8.0), Brightness(1.1)])

  // copy() isolates ops array
  let cloned = fa.copy()
  cloned.push_op(Contrast(1.25))
  assert_eq(fa.ops.length(), 3)
  assert_eq(cloned.ops.length(), 4)
}
