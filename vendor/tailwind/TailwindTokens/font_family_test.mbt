///|
test "normalize_font_family_stack keeps named families ahead of the generic keyword" {
  let norm = @TailwindTokens.normalize_font_family_stack
  // Generic / system keyword first: collapses to the canonical token.
  assert_eq(norm("ui-monospace, SFMono-Regular, Menlo, monospace"), "mono")
  assert_eq(
    norm("-apple-system, BlinkMacSystemFont, \"SF Pro Text\", sans-serif"),
    "sans",
  )
  assert_eq(norm("ui-sans-serif, system-ui, sans-serif"), "sans")
  assert_eq(norm("system"), "sans")
  // Named families before the generic keyword survive, unquoted, in order.
  assert_eq(
    norm("\"Google Sans Text\", Roboto, 'Noto Sans', system-ui, sans-serif"),
    "Google Sans Text, Roboto, Noto Sans, sans",
  )
  assert_eq(
    norm("\"SF Mono\", ui-monospace, Menlo, monospace"),
    "SF Mono, mono",
  )
  assert_eq(norm("Nunito, ui-rounded, system-ui"), "Nunito, rounded")
  assert_eq(norm("Georgia, serif"), "Georgia, serif")
  // No generic keyword: single names keep the legacy keyword heuristics.
  assert_eq(norm("Inter"), "Inter")
  assert_eq(norm("Menlo"), "mono")
  assert_eq(norm("Inter, Helvetica"), "Inter, Helvetica")
}
