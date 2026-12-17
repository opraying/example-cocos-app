///|
test "VtScreen parses ANSI SGR/erase/scrollback and MuxState splits/zooms cleanly" {
  let pty = @terminal.PtySession::in_memory_shell(cols=40, rows=5)
  pty.exec("uname")
  pty.exec("echo app-vt")
  let lines = pty.screen.visible_lines()
  assert_true(lines.length() == 5)
  let joined = lines.join("\n")
  assert_true(joined.contains("caps-mbt (This Mac)"))
  assert_true(joined.contains("app-vt"))

  pty.screen.feed("\u001b[1;31mERR\u001b[0m")
  let c0 = pty.screen.cell_at(0, pty.screen.cy)
  assert_eq(c0.ch, 'E')
  assert_eq(c0.fg, 1)
  assert_eq(c0.bold, true)

  pty.exec("clear")
  assert_eq(pty.screen.row_string(0), "")

  let mux = @terminal.MuxState::new()
  let p1 = mux.tabs[0].focus_pane_id
  let p2 = mux.split_active(@terminal.Horizontal).unwrap()
  let p3 = mux.split_active(@terminal.Vertical).unwrap()
  assert_true(p1 != p2 && p2 != p3)
  let leaves = mux.layout_active(800.0, 600.0, header_h=52.0)
  assert_eq(leaves.length(), 3)
  assert_true(leaves[0].bounds.w > 100.0 && leaves[1].bounds.h > 100.0)
  assert_true(mux.toggle_zoom())
  let zoomed = mux.layout_active(800.0, 600.0, header_h=52.0)
  assert_true(zoomed[2].bounds.w > 700.0)
  assert_true(mux.close_active_pane())
  assert_eq(@terminal.panes_of(mux.tabs[0].root).length(), 2)
}
