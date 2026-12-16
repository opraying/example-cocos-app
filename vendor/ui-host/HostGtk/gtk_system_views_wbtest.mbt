///|
test "GTK system views: pure prop mapping helpers (host-safe)" {
  assert_eq(gtk_spin_digits(1.0), 0U)
  assert_eq(gtk_spin_digits(5.0), 0U)
  assert_eq(gtk_spin_digits(0.5), 1U)
  assert_eq(gtk_spin_digits(0.1), 1U)
  assert_eq(gtk_spin_digits(0.25), 2U)
  assert_eq(gtk_spin_digits(0.0), 0U)
  assert_eq(gtk_glass_class("clear"), "uin-glass-clear")
  assert_eq(gtk_glass_class("sheet"), "uin-glass-thick")
  assert_eq(gtk_glass_class("regular"), "uin-glass-regular")
  assert_eq(gtk_rgba_to_hex(0.0, 0.5176, 1.0), "#0084ff")
  assert_eq(gtk_rgba_to_hex(1.2, -0.1, 0.0), "#ff0000")
  assert_eq(gtk_date_label(1772719620000.0, "datetime"), "2026-03-05 14:07")
  assert_eq(gtk_date_label(1772719620000.0, "time"), "14:07")
}
