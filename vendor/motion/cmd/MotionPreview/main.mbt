///|
/// Command line: `[example] [--state file] [--seconds N]` opens the window;
/// `--snapshot out.png [--at T] [--set input=value ...]` renders it headless.
priv struct Args {
  mut example : String?
  mut snapshot : String?
  mut at : Double
  mut state : String?
  mut seconds : Double
  sets : Array[(String, String)]
}

///|
fn parse_args(args : ArrayView[String]) -> Args {
  let out : Args = {
    example: None,
    snapshot: None,
    at: 0.0,
    state: None,
    seconds: 0.0,
    sets: [],
  }
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    let next = if i + 1 < args.length() { Some(args[i + 1]) } else { None }
    match (arg, next) {
      ("--snapshot", Some(v)) => {
        out.snapshot = Some(v)
        i += 2
      }
      ("--at", Some(v)) => {
        out.at = num(v, 0.0)
        i += 2
      }
      ("--state", Some(v)) => {
        out.state = Some(v)
        i += 2
      }
      ("--seconds", Some(v)) => {
        out.seconds = num(v, 0.0)
        i += 2
      }
      ("--set", _) => {
        i += 1
        while i < args.length() &&
              !args[i].has_prefix("--") &&
              args[i].find("=") is Some(eq) {
          out.sets.push((args[i][:eq].to_owned(), args[i][eq + 1:].to_owned()))
          i += 1
        }
      }
      _ => {
        if !arg.has_prefix("--") {
          out.example = Some(arg)
        }
        i += 1
      }
    }
  }
  out
}

///|
fn read_state(path : String) -> Saved? {
  Some(
    Saved::decode(
      @Foundation.NSString::string_with_contents_of_file_encoding(
        path,
        @Foundation.NSUTF8StringEncoding,
      ),
    ),
  ) catch {
    _ => None
  }
}

///|
fn write_state(path : String, saved : Saved) -> Unit {
  @Foundation.NSString::of(saved.encode()).write_to_file_atomically_encoding(
    path,
    true,
    @Foundation.NSUTF8StringEncoding,
  ) catch {
    _ => ()
  }
}

///|
fn main {
  let args = parse_args(@env.args()[1:])
  let names = items().map(e => e.name).join(", ")
  let saved = match args.state {
    Some(path) => read_state(path)
    None => None
  }
  let name = match (saved, args.example) {
    (Some(s), _) if !s.example.is_empty() => s.example
    (_, Some(n)) => n
    _ => "toggle"
  }
  guard find_item(name) is Some(example) else {
    println("mbt-motion preview: unknown example \{name}; have \{names}")
    @env.exit(1)
    return
  }
  if args.snapshot is Some(out) {
    let state : Saved = {
      example: name,
      time: args.at,
      speed: 1.0,
      playing: false,
      inputs: args.sets,
      window: None,
    }
    @env.exit(snapshot(example, state, out))
    return
  }
  run(example, saved, args.state, args.seconds)
}
