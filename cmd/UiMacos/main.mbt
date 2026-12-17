///|
/// macOS runner for the embedded UI-host playground: menu page first,
/// game canvas (`ui:custom:gpu`) mounted on Start.
/// Flags: `--seconds <n>` / `--smoke` (auto-quit), env `COCOS_APP_SECONDS`.

///|
fn parse_nonneg_int(text : String) -> Int32? {
  if text.length() == 0 {
    return None
  }
  let mut n = 0
  for c in text {
    let d = c.to_int() - '0'.to_int()
    if d < 0 || d > 9 {
      return None
    }
    n = n * 10 + d
  }
  Some(n)
}

///|
fn parse_seconds() -> Double {
  let mut seconds = match @env.get_env_var("COCOS_APP_SECONDS") {
    Some(s) => parse_nonneg_int(s).unwrap_or(0)
    None => 0
  }
  let args = @env.args()
  let mut i = 1
  while i < args.length() {
    if args[i] == "--seconds" && i + 1 < args.length() {
      i += 1
      seconds = parse_nonneg_int(args[i]).unwrap_or(seconds)
    } else if args[i] == "--smoke" {
      seconds = 8
    }
    i += 1
  }
  seconds.to_double()
}

///|
/// `--page <game|three>` or env `COCOS_APP_PAGE`: open directly on an
/// engine page instead of the menu (smoke runs / screenshots).
fn parse_page() -> String {
  let mut page = @env.get_env_var("COCOS_APP_PAGE").unwrap_or("")
  let args = @env.args()
  let mut i = 1
  while i < args.length() {
    if args[i] == "--page" && i + 1 < args.length() {
      i += 1
      page = args[i]
    }
    i += 1
  }
  page
}

///|
fn main {
  @uihost.run(seconds=parse_seconds(), start_page=parse_page())
}
