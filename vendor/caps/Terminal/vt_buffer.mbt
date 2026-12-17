///|
/// Portable UTF-8 VT screen buffer + ANSI CSI parser + deterministic PTY port
/// (`terminal/*` & `ghostty/*` `native+js` pure-MoonBit counterpart).

///|
#derive(Eq)
pub(all) struct TermCell {
  ch : Char
  fg : Int32
  bg : Int32
  bold : Bool
}

///|
pub struct VtScreen {
  mut cols : Int32
  mut rows : Int32
  mut cx : Int32
  mut cy : Int32
  mut fg : Int32
  mut bg : Int32
  mut bold : Bool
  priv mut cells : Array[TermCell]
  scrollback : Array[String]
}

///|
fn blank_cell() -> TermCell {
  { ch: ' ', fg: 7, bg: 0, bold: false, }
}

///|
pub fn VtScreen::new(cols~ : Int32 = 80, rows~ : Int32 = 24) -> VtScreen {
  let c = if cols > 0 { cols } else { 1 }
  let r = if rows > 0 { rows } else { 1 }
  let cells : Array[TermCell] = []
  for _i = 0; _i < c * r; _i = _i + 1 {
    cells.push(blank_cell())
  }
  {
    cols: c,
    rows: r,
    cx: 0,
    cy: 0,
    fg: 7,
    bg: 0,
    bold: false,
    cells,
    scrollback: [],
  }
}

///|
pub fn VtScreen::row_string(self : VtScreen, row : Int32) -> String {
  if row < 0 || row >= self.rows {
    return ""
  }
  let buf = StringBuilder()
  let base = row * self.cols
  let mut last_non_space = -1
  for col = 0; col < self.cols; col = col + 1 {
    if self.cells[base + col].ch != ' ' {
      last_non_space = col
    }
  }
  for col = 0; col <= last_non_space; col = col + 1 {
    buf.write_char(self.cells[base + col].ch)
  }
  buf.to_string()
}

///|
pub fn VtScreen::visible_lines(self : VtScreen) -> Array[String] {
  let out : Array[String] = []
  for r = 0; r < self.rows; r = r + 1 {
    out.push(self.row_string(r))
  }
  out
}

///|
pub fn VtScreen::cell_at(self : VtScreen, col : Int32, row : Int32) -> TermCell {
  if col < 0 || col >= self.cols || row < 0 || row >= self.rows {
    return blank_cell()
  }
  self.cells[row * self.cols + col]
}

///|
fn VtScreen::scroll_up(self : VtScreen) -> Unit {
  if self.rows <= 0 {
    return
  }
  self.scrollback.push(self.row_string(0))
  while self.scrollback.length() > 512 {
    ignore(self.scrollback.remove(0))
  }
  for r = 1; r < self.rows; r = r + 1 {
    let dst = (r - 1) * self.cols
    let src = r * self.cols
    for c = 0; c < self.cols; c = c + 1 {
      self.cells[dst + c] = self.cells[src + c]
    }
  }
  let last_base = (self.rows - 1) * self.cols
  for c = 0; c < self.cols; c = c + 1 {
    self.cells[last_base + c] = blank_cell()
  }
}

///|
fn VtScreen::newline(self : VtScreen) -> Unit {
  self.cx = 0
  if self.cy + 1 >= self.rows {
    self.scroll_up()
  } else {
    self.cy = self.cy + 1
  }
}

///|
fn VtScreen::clear_all(self : VtScreen) -> Unit {
  for i = 0; i < self.cells.length(); i = i + 1 {
    self.cells[i] = blank_cell()
  }
  self.cx = 0
  self.cy = 0
}

///|
fn VtScreen::clear_to_eol(self : VtScreen) -> Unit {
  let base = self.cy * self.cols
  for c = self.cx; c < self.cols; c = c + 1 {
    self.cells[base + c] = blank_cell()
  }
}

///|

///|
fn parse_ascii_int(s : String) -> Int32 {
  let mut val = 0
  let mut any = false
  for ch in s {
    let code = ch.to_int()
    if code >= 48 && code <= 57 {
      val = val * 10 + (code - 48)
      any = true
    } else {
      return 0
    }
  }
  if any {
    val
  } else {
    0
  }
}

///|
fn VtScreen::apply_sgr(self : VtScreen, params : String) -> Unit {
  if params == "" {
    self.fg = 7
    self.bg = 0
    self.bold = false
    return
  }
  for part in params.split(";") {
    let code = parse_ascii_int(part.to_owned())
    if code == 0 {
      self.fg = 7
      self.bg = 0
      self.bold = false
    } else if code == 1 {
      self.bold = true
    } else if code >= 30 && code <= 37 {
      self.fg = code - 30
    } else if code >= 40 && code <= 47 {
      self.bg = code - 40
    }
  }
}

///|
fn VtScreen::apply_csi(
  self : VtScreen,
  params : String,
  final_ch : Char,
) -> Unit {
  match final_ch {
    'm' => self.apply_sgr(params)
    'J' => {
      let mode = parse_ascii_int(params)
      if mode == 2 {
        self.clear_all()
      }
    }
    'K' => self.clear_to_eol()
    'H' => {
      self.cx = 0
      self.cy = 0
    }
    _ => ()
  }
}

///|
pub fn VtScreen::feed(self : VtScreen, text : String) -> Unit {
  let chars : Array[Char] = []
  for ch in text {
    chars.push(ch)
  }
  let n = chars.length()
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if ch == '\u001b' && i + 1 < n && chars[i + 1] == '[' {
      i = i + 2
      let params = StringBuilder()
      while i < n {
        let c = chars[i]
        let code = c.to_int()
        if code >= 64 && code <= 126 {
          self.apply_csi(params.to_string(), c)
          i = i + 1
          break
        }
        params.write_char(c)
        i = i + 1
      }
      continue
    }
    if ch == '\r' {
      self.cx = 0
      i = i + 1
      continue
    }
    if ch == '\n' {
      self.newline()
      i = i + 1
      continue
    }
    if ch == '\b' {
      if self.cx > 0 {
        self.cx = self.cx - 1
      }
      i = i + 1
      continue
    }
    if ch == '\t' {
      let next_stop = (self.cx / 4 + 1) * 4
      let limit = if next_stop < self.cols { next_stop } else { self.cols }
      while self.cx < limit {
        self.cells[self.cy * self.cols + self.cx] = {
          ch: ' ',
          fg: self.fg,
          bg: self.bg,
          bold: self.bold,
        }
        self.cx = self.cx + 1
      }
      i = i + 1
      continue
    }
    if self.cx >= self.cols {
      self.newline()
    }
    self.cells[self.cy * self.cols + self.cx] = {
      ch,
      fg: self.fg,
      bg: self.bg,
      bold: self.bold,
    }
    self.cx = self.cx + 1
    i = i + 1
  }
}

///|
pub fn VtScreen::resize(
  self : VtScreen,
  new_cols : Int32,
  new_rows : Int32,
) -> Unit {
  let c = if new_cols > 0 { new_cols } else { 1 }
  let r = if new_rows > 0 { new_rows } else { 1 }
  let next_cells : Array[TermCell] = []
  for row = 0; row < r; row = row + 1 {
    for col = 0; col < c; col = col + 1 {
      if row < self.rows && col < self.cols {
        next_cells.push(self.cells[row * self.cols + col])
      } else {
        next_cells.push(blank_cell())
      }
    }
  }
  self.cols = c
  self.rows = r
  self.cells = next_cells
  if self.cx >= c {
    self.cx = c - 1
  }
  if self.cy >= r {
    self.cy = r - 1
  }
}

///|
pub struct PtySession {
  screen : VtScreen
  hostname : String
  cwd : String
  priv handler : (String) -> String
}

///|
pub fn PtySession::in_memory_shell(
  hostname~ : String = "This Mac",
  cwd~ : String = "/Users/app/workspace",
  cols~ : Int32 = 72,
  rows~ : Int32 = 18,
  handler~ : ((String) -> String)? = None,
) -> PtySession {
  let screen = VtScreen::new(cols~, rows~)
  let h = match handler {
    Some(cb) => cb
    None =>
      fn(line : String) {
        let trimmed = line.trim().to_owned()
        if trimmed == "" {
          ""
        } else if trimmed == "help" {
          "commands: help, clear, pwd, uname, herdr status, echo <msg>\r\n"
        } else if trimmed == "pwd" {
          "\{cwd}\r\n"
        } else if trimmed == "uname" {
          "caps-mbt (\{hostname}) native+js\r\n"
        } else if trimmed == "clear" {
          "\u001b[2J\u001b[H"
        } else if trimmed == "herdr status" {
          "herdr: w3J active [w3J:pT, w3J:p1S, w3J:pQ, w3J:p11]\r\n"
        } else if trimmed.has_prefix("echo ") {
          trimmed[5:].to_owned() + "\r\n"
        } else {
          "zsh: ok `\{trimmed}`\r\n"
        }
      }
  }
  screen.feed("\u001b[1;32mcaps-sh\u001b[0m \{hostname} ready\r\n")
  { screen, hostname, cwd, handler: h, }
}

///|
pub fn PtySession::exec(self : PtySession, command_line : String) -> Unit {
  self.screen.feed("\u001b[36m$ \u001b[0m\{command_line}\r\n")
  let reply = (self.handler)(command_line)
  if reply != "" {
    self.screen.feed(reply)
  }
}
