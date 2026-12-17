///|
/// Cross-platform Game Services capability (Apple `GameKit` / Game Center, Google
/// Play Games Services, in-memory driver for tests/headless): player
/// authentication, achievements, leaderboards, and system overlays.
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Authenticated (or anonymous) game player identity.
#derive(Eq, Debug)
pub(all) struct GamePlayer {
  player_id : String
  display_name : String
  avatar_url : String?
  authenticated : Bool
}

///|
/// Population a leaderboard query is scoped to.
#derive(Eq, Debug)
pub(all) enum LeaderboardScope {
  Global
  Friends
}

///|
/// Time window of a leaderboard query.
#derive(Eq, Debug)
pub(all) enum LeaderboardTimeSpan {
  Today
  Week
  AllTime
}

///|
/// One ranked leaderboard row (`rank` is 1-based).
#derive(Eq, Debug)
pub(all) struct LeaderboardEntry {
  rank : Int32
  player_id : String
  display_name : String
  score : Int64
  formatted_score : String
  timestamp_ms : Int64
}

///|
/// Progress toward an achievement (`percent` is clamped to `0.0..=100.0`).
#derive(Eq, Debug)
pub(all) struct AchievementProgress {
  id : String
  percent : Double
  unlocked : Bool
}

///|
/// Builds a normalized `AchievementProgress`: clamps `percent` into `0.0..=100.0`
/// (NaN becomes `0.0`) and unlocks at `>= 100.0`.
pub fn AchievementProgress::from_percent(
  id : String,
  percent : Double,
) -> AchievementProgress {
  let p = if percent != percent || percent < 0.0 {
    0.0
  } else if percent > 100.0 {
    100.0
  } else {
    percent
  }
  { id, percent: p, unlocked: p >= 100.0, }
}

///|
/// Returns the canonical wire string for a `LeaderboardScope`.
pub fn LeaderboardScope::code(self : LeaderboardScope) -> String {
  match self {
    Global => "global"
    Friends => "friends"
  }
}

///|
/// Returns the canonical wire string for a `LeaderboardTimeSpan`.
pub fn LeaderboardTimeSpan::code(self : LeaderboardTimeSpan) -> String {
  match self {
    Today => "today"
    Week => "week"
    AllTime => "all_time"
  }
}

///|
/// Platform driver contract for game services. Every method has a safe default
/// so drivers only implement what the platform supports.
pub(open) trait GameServicesDriver {
  fn is_available(Self) -> Bool = _
  fn authenticate(Self) -> Result[GamePlayer, String] = _
  fn report_achievement(Self, String, Double) -> Result[
    AchievementProgress,
    String,
  ] = _
  fn submit_score(Self, String, Int64) -> Result[Unit, String] = _
  fn load_scores(Self, String, LeaderboardScope, LeaderboardTimeSpan, Int32) -> Result[
    Array[LeaderboardEntry],
    String,
  ] = _
  fn show_achievements_overlay(Self) -> Bool = _
  fn show_leaderboard_overlay(Self, String) -> Bool = _
}

///|
impl GameServicesDriver with fn is_available(_self) {
  false
}

///|
impl GameServicesDriver with fn authenticate(_self) {
  Err("game services unavailable")
}

///|
impl GameServicesDriver with fn report_achievement(self, id, percent) {
  if !self.is_available() {
    return Err("game services unavailable")
  }
  Ok(AchievementProgress::from_percent(id, percent))
}

///|
impl GameServicesDriver with fn submit_score(_self, _leaderboard_id, _score) {
  Err("game services unavailable")
}

///|
impl GameServicesDriver with fn load_scores(
  _self,
  _leaderboard_id,
  _scope,
  _span,
  _max,
) {
  Err("game services unavailable")
}

///|
impl GameServicesDriver with fn show_achievements_overlay(_self) {
  false
}

///|
impl GameServicesDriver with fn show_leaderboard_overlay(_self, _leaderboard_id) {
  false
}

///|
priv struct ScoreRecord {
  player_id : String
  display_name : String
  mut score : Int64
  mut timestamp_ms : Int64
}

///|
/// Deterministic in-memory `GameServicesDriver` for tests and headless environments.
pub struct MemoryGameServicesDriver {
  priv mut available : Bool
  priv profile : GamePlayer
  priv mut signed_in : Bool
  priv mut auth_error : String?
  priv mut clock_ms : Int64
  priv friends : Array[String]
  priv boards : Map[String, Array[ScoreRecord]]
  priv achievements : Map[String, Double]
  priv mut achievements_overlay_count : Int32
  priv leaderboard_overlays : Array[String]
}

///|
/// Creates a `MemoryGameServicesDriver` whose local player is `player_id`.
pub fn MemoryGameServicesDriver::new(
  available~ : Bool = true,
  player_id~ : String = "mem-player-001",
  display_name~ : String = "Memory Player",
  avatar_url~ : String? = None,
  clock_ms~ : Int64 = 1700000000000L,
) -> MemoryGameServicesDriver {
  {
    available,
    profile: { player_id, display_name, avatar_url, authenticated: true, },
    signed_in: false,
    auth_error: None,
    clock_ms,
    friends: [],
    boards: Map([]),
    achievements: Map([]),
    achievements_overlay_count: 0,
    leaderboard_overlays: [],
  }
}

///|
/// Toggles whether game services are available.
pub fn MemoryGameServicesDriver::set_available(
  self : MemoryGameServicesDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Configures a simulated sign-in failure (`None` clears it).
pub fn MemoryGameServicesDriver::set_auth_error(
  self : MemoryGameServicesDriver,
  err : String?,
) -> Unit {
  self.auth_error = err
}

///|
/// Updates the simulated wall-clock in milliseconds.
pub fn MemoryGameServicesDriver::set_clock_ms(
  self : MemoryGameServicesDriver,
  now_ms : Int64,
) -> Unit {
  self.clock_ms = now_ms
}

///|
/// Marks `player_id` as a friend of the local player.
pub fn MemoryGameServicesDriver::add_friend(
  self : MemoryGameServicesDriver,
  player_id : String,
) -> Unit {
  if !self.friends.contains(player_id) {
    self.friends.push(player_id)
  }
}

///|
/// Returns whether the local player is currently signed in.
pub fn MemoryGameServicesDriver::is_signed_in(
  self : MemoryGameServicesDriver,
) -> Bool {
  self.signed_in
}

///|
/// Records a best-score for any player on a leaderboard (test fixture helper).
pub fn MemoryGameServicesDriver::seed_score(
  self : MemoryGameServicesDriver,
  leaderboard_id : String,
  player_id : String,
  display_name : String,
  score : Int64,
  timestamp_ms : Int64,
) -> Unit {
  let board = match self.boards.get(leaderboard_id) {
    Some(b) => b
    None => {
      let b : Array[ScoreRecord] = []
      self.boards.set(leaderboard_id, b)
      b
    }
  }
  for r in board {
    if r.player_id == player_id {
      if score > r.score {
        r.score = score
        r.timestamp_ms = timestamp_ms
      }
      return
    }
  }
  board.push({ player_id, display_name, score, timestamp_ms, })
}

///|
/// Returns stored progress percent for an achievement, if ever reported.
pub fn MemoryGameServicesDriver::achievement_percent(
  self : MemoryGameServicesDriver,
  id : String,
) -> Double? {
  self.achievements.get(id)
}

///|
/// Returns how many times the achievements overlay was shown.
pub fn MemoryGameServicesDriver::achievements_overlay_count(
  self : MemoryGameServicesDriver,
) -> Int32 {
  self.achievements_overlay_count
}

///|
/// Returns the leaderboard ids for which overlays were shown, in order.
pub fn MemoryGameServicesDriver::leaderboard_overlays(
  self : MemoryGameServicesDriver,
) -> Array[String] {
  self.leaderboard_overlays.copy()
}

///|
fn MemoryGameServicesDriver::require_auth(
  self : MemoryGameServicesDriver,
) -> Result[Unit, String] {
  if !self.available {
    return Err("game services unavailable")
  }
  if !self.signed_in {
    return Err("player not authenticated")
  }
  Ok(())
}

///|
fn record_before(a : ScoreRecord, b : ScoreRecord) -> Bool {
  if a.score != b.score {
    a.score > b.score
  } else if a.timestamp_ms != b.timestamp_ms {
    a.timestamp_ms < b.timestamp_ms
  } else {
    a.player_id < b.player_id
  }
}

///|
pub impl GameServicesDriver for MemoryGameServicesDriver with fn is_available(
  self,
) {
  self.available
}

///|
pub impl GameServicesDriver for MemoryGameServicesDriver with fn authenticate(
  self,
) {
  if !self.available {
    return Err("game services unavailable")
  }
  match self.auth_error {
    Some(msg) => return Err(msg)
    None => ()
  }
  self.signed_in = true
  Ok(self.profile)
}

///|
pub impl GameServicesDriver for MemoryGameServicesDriver with fn report_achievement(
  self,
  id,
  percent,
) {
  match self.require_auth() {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  if id.trim().to_owned() == "" {
    return Err("achievement id must not be empty")
  }
  let incoming = AchievementProgress::from_percent(id, percent)
  // Achievement progress never regresses.
  let best = match self.achievements.get(id) {
    Some(prev) if prev > incoming.percent => prev
    _ => incoming.percent
  }
  self.achievements.set(id, best)
  Ok(AchievementProgress::from_percent(id, best))
}

///|
pub impl GameServicesDriver for MemoryGameServicesDriver with fn submit_score(
  self,
  leaderboard_id,
  score,
) {
  match self.require_auth() {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  if leaderboard_id.trim().to_owned() == "" {
    return Err("leaderboard id must not be empty")
  }
  self.seed_score(
    leaderboard_id,
    self.profile.player_id,
    self.profile.display_name,
    score,
    self.clock_ms,
  )
  Ok(())
}

///|
pub impl GameServicesDriver for MemoryGameServicesDriver with fn load_scores(
  self,
  leaderboard_id,
  scope,
  span,
  max,
) {
  match self.require_auth() {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  let window : Int64 = match span {
    Today => 86400000L
    Week => 604800000L
    AllTime => -1L
  }
  let picked : Array[ScoreRecord] = []
  match self.boards.get(leaderboard_id) {
    None => ()
    Some(board) =>
      for r in board {
        let in_window = window < 0L || r.timestamp_ms >= self.clock_ms - window
        let in_scope = match scope {
          Global => true
          Friends =>
            r.player_id == self.profile.player_id ||
            self.friends.contains(r.player_id)
        }
        if in_window && in_scope {
          picked.push(r)
        }
      }
  }
  // Insertion sort (stable, deterministic ranking).
  for i = 1; i < picked.length(); i = i + 1 {
    let cur = picked[i]
    let mut j = i - 1
    while j >= 0 && record_before(cur, picked[j]) {
      picked[j + 1] = picked[j]
      j = j - 1
    }
    picked[j + 1] = cur
  }
  let limit = if max <= 0 { picked.length() } else { max }
  let out : Array[LeaderboardEntry] = []
  for i = 0; i < picked.length() && i < limit; i = i + 1 {
    let r = picked[i]
    out.push({
      rank: i + 1,
      player_id: r.player_id,
      display_name: r.display_name,
      score: r.score,
      formatted_score: r.score.to_string(),
      timestamp_ms: r.timestamp_ms,
    })
  }
  Ok(out)
}

///|
pub impl GameServicesDriver for MemoryGameServicesDriver with fn show_achievements_overlay(
  self,
) {
  if !self.available || !self.signed_in {
    return false
  }
  self.achievements_overlay_count += 1
  true
}

///|
pub impl GameServicesDriver for MemoryGameServicesDriver with fn show_leaderboard_overlay(
  self,
  leaderboard_id,
) {
  if !self.available || !self.signed_in {
    return false
  }
  self.leaderboard_overlays.push(leaderboard_id)
  true
}

///|
/// High-level portable host facade over any `GameServicesDriver`.
pub struct GameServicesHost(&GameServicesDriver)

///|
/// Wraps a concrete `GameServicesDriver` in a `GameServicesHost`.
pub fn[D : GameServicesDriver] GameServicesHost::new(
  driver : D,
) -> GameServicesHost {
  GameServicesHost(driver)
}

///|
/// Wraps a trait object `&GameServicesDriver` in a `GameServicesHost`.
pub fn GameServicesHost::new_dyn(
  driver : &GameServicesDriver,
) -> GameServicesHost {
  GameServicesHost(driver)
}

///|
/// Returns whether game services are available on this host.
pub fn GameServicesHost::is_available(self : GameServicesHost) -> Bool {
  self.0.is_available()
}

///|
/// Signs in the local player (shows platform UI if required).
pub fn GameServicesHost::authenticate(
  self : GameServicesHost,
) -> Result[GamePlayer, String] {
  self.0.authenticate()
}

///|
/// Reports achievement progress (`percent` clamped to `0.0..=100.0`).
pub fn GameServicesHost::report_achievement(
  self : GameServicesHost,
  id : String,
  percent : Double,
) -> Result[AchievementProgress, String] {
  self.0.report_achievement(id, percent)
}

///|
/// Submits a score to a leaderboard.
pub fn GameServicesHost::submit_score(
  self : GameServicesHost,
  leaderboard_id : String,
  score : Int64,
) -> Result[Unit, String] {
  self.0.submit_score(leaderboard_id, score)
}

///|
/// Loads ranked leaderboard entries (`max <= 0` returns all).
pub fn GameServicesHost::load_scores(
  self : GameServicesHost,
  leaderboard_id : String,
  scope~ : LeaderboardScope = Global,
  span~ : LeaderboardTimeSpan = AllTime,
  max~ : Int32 = 25,
) -> Result[Array[LeaderboardEntry], String] {
  self.0.load_scores(leaderboard_id, scope, span, max)
}

///|
/// Presents the system achievements overlay.
pub fn GameServicesHost::show_achievements_overlay(
  self : GameServicesHost,
) -> Bool {
  self.0.show_achievements_overlay()
}

///|
/// Presents the system overlay for a leaderboard.
pub fn GameServicesHost::show_leaderboard_overlay(
  self : GameServicesHost,
  leaderboard_id : String,
) -> Bool {
  self.0.show_leaderboard_overlay(leaderboard_id)
}

///|
fn err_json(msg : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("error", Json::string(msg))
  Json::object(m).stringify()
}

///|
fn ok_json(fields : Map[String, Json]) -> String {
  fields.set("ok", Json::boolean(true))
  Json::object(fields).stringify()
}

///|
fn player_json(p : GamePlayer) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("player_id", Json::string(p.player_id))
  m.set("display_name", Json::string(p.display_name))
  m.set(
    "avatar_url",
    match p.avatar_url {
      Some(u) => Json::string(u)
      None => Json::null()
    },
  )
  m.set("authenticated", Json::boolean(p.authenticated))
  Json::object(m)
}

///|
fn entry_json(e : LeaderboardEntry) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("rank", Json::number(e.rank.to_double()))
  m.set("player_id", Json::string(e.player_id))
  m.set("display_name", Json::string(e.display_name))
  m.set("score", Json::number(e.score.to_double()))
  m.set("formatted_score", Json::string(e.formatted_score))
  m.set("timestamp_ms", Json::number(e.timestamp_ms.to_double()))
  Json::object(m)
}

///|
/// Dispatches a JSON game-services operation against this host.
///
/// Supported ops: `"isAvailable"`, `"authenticate"`, `"reportAchievement"`
/// (`id`, `percent`), `"submitScore"` (`leaderboard`, `score`), `"loadScores"`
/// (`leaderboard`, optional `scope` = `global|friends`, `timeSpan` =
/// `today|week|all_time`, `max`), `"showAchievements"`, and `"showLeaderboard"`
/// (`leaderboard`).
pub fn GameServicesHost::dispatch_op(
  self : GameServicesHost,
  req_json : String,
) -> String {
  let parsed = @json.parse(req_json) catch {
    err => return err_json("invalid json: \{err}")
  }
  let obj = match parsed {
    Object(m) => m
    _ => return err_json("request must be a JSON object")
  }
  let op = match obj.get("op") {
    Some(String(s)) => s
    _ => return err_json("missing string field 'op'")
  }
  let str_field = fn(key : String) -> String? {
    match obj.get(key) {
      Some(String(s)) => Some(s)
      _ => None
    }
  }
  match op {
    "isAvailable" => {
      let res : Map[String, Json] = Map([])
      res.set("available", Json::boolean(self.is_available()))
      ok_json(res)
    }
    "authenticate" =>
      match self.authenticate() {
        Ok(p) => {
          let res : Map[String, Json] = Map([])
          res.set("player", player_json(p))
          ok_json(res)
        }
        Err(msg) => err_json(msg)
      }
    "reportAchievement" => {
      let id = match str_field("id") {
        Some(s) => s
        None => return err_json("missing string field 'id'")
      }
      let percent = match obj.get("percent") {
        Some(Number(n, ..)) => n
        _ => return err_json("missing number field 'percent'")
      }
      match self.report_achievement(id, percent) {
        Ok(p) => {
          let res : Map[String, Json] = Map([])
          res.set("id", Json::string(p.id))
          res.set("percent", Json::number(p.percent))
          res.set("unlocked", Json::boolean(p.unlocked))
          ok_json(res)
        }
        Err(msg) => err_json(msg)
      }
    }
    "submitScore" => {
      let lb = match str_field("leaderboard") {
        Some(s) => s
        None => return err_json("missing string field 'leaderboard'")
      }
      let score = match obj.get("score") {
        Some(Number(n, ..)) => n.to_int64()
        _ => return err_json("missing number field 'score'")
      }
      match self.submit_score(lb, score) {
        Ok(_) => ok_json(Map([]))
        Err(msg) => err_json(msg)
      }
    }
    "loadScores" => {
      let lb = match str_field("leaderboard") {
        Some(s) => s
        None => return err_json("missing string field 'leaderboard'")
      }
      let scope = match str_field("scope") {
        None | Some("global") => Global
        Some("friends") => Friends
        Some(other) => return err_json("unknown scope: \{other}")
      }
      let span = match str_field("timeSpan") {
        None | Some("all_time") => AllTime
        Some("today") => Today
        Some("week") => Week
        Some(other) => return err_json("unknown timeSpan: \{other}")
      }
      let max = match obj.get("max") {
        Some(Number(n, ..)) => n.to_int()
        _ => 25
      }
      match self.load_scores(lb, scope~, span~, max~) {
        Ok(entries) => {
          let arr : Array[Json] = []
          for e in entries {
            arr.push(entry_json(e))
          }
          let res : Map[String, Json] = Map([])
          res.set("entries", Json::array(arr))
          ok_json(res)
        }
        Err(msg) => err_json(msg)
      }
    }
    "showAchievements" => {
      let res : Map[String, Json] = Map([])
      res.set("shown", Json::boolean(self.show_achievements_overlay()))
      ok_json(res)
    }
    "showLeaderboard" => {
      let lb = match str_field("leaderboard") {
        Some(s) => s
        None => return err_json("missing string field 'leaderboard'")
      }
      let res : Map[String, Json] = Map([])
      res.set("shown", Json::boolean(self.show_leaderboard_overlay(lb)))
      ok_json(res)
    }
    other => err_json("unknown gameservices op: \{other}")
  }
}
