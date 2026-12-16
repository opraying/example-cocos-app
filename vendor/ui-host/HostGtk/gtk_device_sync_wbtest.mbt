///|
test "gtk_color_scheme_for reads prefer-dark and dark theme variants" {
  assert_eq(
    gtk_color_scheme_for(prefer_dark=false, theme_name="Adwaita"),
    Light,
  )
  assert_eq(gtk_color_scheme_for(prefer_dark=true, theme_name="Adwaita"), Dark)
  assert_eq(
    gtk_color_scheme_for(prefer_dark=false, theme_name="Adwaita-dark"),
    Dark,
  )
  assert_eq(
    gtk_color_scheme_for(prefer_dark=false, theme_name="Default:dark"),
    Dark,
  )
  assert_eq(gtk_color_scheme_for(prefer_dark=false, theme_name=""), Light)
}

///|
test "GTK_THEME overrides gtk-theme-name for the colour scheme" {
  let dark = gtk_effective_theme_name("Adwaita", Some("Adwaita:dark"))
  assert_eq(dark, "Adwaita:dark")
  assert_eq(gtk_color_scheme_for(prefer_dark=false, theme_name=dark), Dark)
  assert_eq(gtk_effective_theme_name("Adwaita", Some("")), "Adwaita")
  assert_eq(gtk_effective_theme_name("Adwaita-dark", None), "Adwaita-dark")
  assert_true(
    gtk_theme_is_high_contrast(
      gtk_effective_theme_name("Adwaita", Some("HighContrast")),
    ),
  )
}

///|
test "gtk_theme_is_high_contrast detects HighContrast themes" {
  assert_true(gtk_theme_is_high_contrast("HighContrast"))
  assert_true(gtk_theme_is_high_contrast("HighContrastInverse"))
  assert_false(gtk_theme_is_high_contrast("Adwaita"))
}

///|
test "gtk_layout_direction_for and gtk_app_state_for map GTK state" {
  assert_eq(gtk_layout_direction_for(@Gtk.TextDirection::Rtl), Rtl)
  assert_eq(gtk_layout_direction_for(@Gtk.TextDirection::Ltr), Ltr)
  assert_eq(gtk_layout_direction_for(@Gtk.TextDirection::None), Ltr)
  assert_eq(
    gtk_app_state_for(visible=true, suspended=false, active=true),
    Active,
  )
  assert_eq(
    gtk_app_state_for(visible=true, suspended=false, active=false),
    Inactive,
  )
  assert_eq(
    gtk_app_state_for(visible=true, suspended=true, active=false),
    Background,
  )
  assert_eq(
    gtk_app_state_for(visible=false, suspended=false, active=true),
    Background,
  )
}

///|
test "an app colour scheme on the hub drives GTK prefer-dark" {
  assert_true(gtk_prefer_dark_for(Dark))
  assert_true(!gtk_prefer_dark_for(Light))
  if !@Gtk.init_check() {
    return
  }
  let win = @Gtk.Window::new()
  let (surface, _session) = mount_window_session(win)
  let hub = @UiHostCore.HostDeviceHub::new()
  surface.attach_device_hub(hub)
  let settings = @Gtk.Settings::get_for_display(surface.root_box.display())
  assert_true(!settings.is_dark_mode())
  hub.set_color_scheme(Dark)
  assert_true(settings.is_dark_mode())
  // The settings notification fed the same scheme back: still Dark.
  assert_eq(hub.state().color_scheme, Dark)
  hub.set_color_scheme(Light)
  assert_true(!settings.is_dark_mode())
  surface.close()
  // Closed surfaces stop following the hub.
  hub.set_color_scheme(Dark)
  assert_true(!settings.is_dark_mode())
}
