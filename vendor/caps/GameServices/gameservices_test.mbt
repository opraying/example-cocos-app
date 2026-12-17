///|
/// Minimal driver relying purely on trait defaults.
struct MinimalGameServicesDriver {
  tag : Int32
}

///|
impl @gameservices.GameServicesDriver for MinimalGameServicesDriver

///|
/// Driver that only reports availability, to exercise the default achievement path.
struct AvailableOnlyDriver {
  tag : Int32
}

///|
impl @gameservices.GameServicesDriver for AvailableOnlyDriver with fn is_available(
  _self,
) {
  true
}

///|
test "AchievementProgress::from_percent clamps and unlocks at 100" {
  let f = @gameservices.AchievementProgress::from_percent
  assert_eq(f("a", -5.0), { id: "a", percent: 0.0, unlocked: false, })
  assert_eq(f("a", 42.5), { id: "a", percent: 42.5, unlocked: false, })
  assert_eq(f("a", 99.99).unlocked, false)
  assert_eq(f("a", 100.0), { id: "a", percent: 100.0, unlocked: true, })
  assert_eq(f("a", 250.0), { id: "a", percent: 100.0, unlocked: true, })
  assert_eq(f("a", 0.0 / 0.0).percent, 0.0)
}

///|
test "GameServicesDriver defaults are clean and unavailable" {
  let min : MinimalGameServicesDriver = { tag: 7, }
  assert_eq(min.tag, 7)
  let host = @gameservices.GameServicesHost::new_dyn(min)
  assert_false(host.is_available())
  assert_true(host.authenticate() is Err(_))
  assert_true(host.report_achievement("a", 10.0) is Err(_))
  assert_true(host.submit_score("lb", 5L) is Err(_))
  assert_true(host.load_scores("lb") is Err(_))
  assert_false(host.show_achievements_overlay())
  assert_false(host.show_leaderboard_overlay("lb"))

  let avail : AvailableOnlyDriver = { tag: 1, }
  assert_eq(avail.tag, 1)
  let h2 = @gameservices.GameServicesHost::new_dyn(avail)
  assert_eq(
    h2.report_achievement("x", 180.0),
    Ok({ id: "x", percent: 100.0, unlocked: true, }),
  )
}

///|
test "Memory driver auth gating, achievements never regress" {
  let drv = @gameservices.MemoryGameServicesDriver::new(
    player_id="p1",
    display_name="Ada",
    avatar_url=Some("https://img/ada.png"),
  )
  let host = @gameservices.GameServicesHost::new(drv)
  assert_true(host.is_available())
  assert_true(host.submit_score("lb", 1L) is Err(_))
  assert_true(host.report_achievement("a", 1.0) is Err(_))
  assert_false(host.show_achievements_overlay())

  drv.set_auth_error(Some("cancelled"))
  assert_eq(host.authenticate(), Err("cancelled"))
  assert_false(drv.is_signed_in())
  drv.set_auth_error(None)
  match host.authenticate() {
    Ok(p) => {
      assert_eq(p.player_id, "p1")
      assert_eq(p.display_name, "Ada")
      assert_eq(p.avatar_url, Some("https://img/ada.png"))
      assert_true(p.authenticated)
    }
    Err(e) => fail(e)
  }
  assert_true(drv.is_signed_in())

  assert_eq(
    host.report_achievement("ach", 60.0),
    Ok({ id: "ach", percent: 60.0, unlocked: false, }),
  )
  // Lower report keeps the best value.
  assert_eq(
    host.report_achievement("ach", 20.0),
    Ok({ id: "ach", percent: 60.0, unlocked: false, }),
  )
  assert_eq(
    host.report_achievement("ach", 1000.0),
    Ok({ id: "ach", percent: 100.0, unlocked: true, }),
  )
  assert_eq(drv.achievement_percent("ach"), Some(100.0))
  assert_true(host.report_achievement("  ", 5.0) is Err(_))

  assert_true(host.show_achievements_overlay())
  assert_true(host.show_leaderboard_overlay("lb1"))
  assert_eq(drv.achievements_overlay_count(), 1)
  assert_eq(drv.leaderboard_overlays(), ["lb1"])

  drv.set_available(false)
  assert_true(host.authenticate() is Err(_))
  assert_false(host.show_leaderboard_overlay("lb1"))
}

///|
test "Memory driver leaderboards rank, scope and time span" {
  let drv = @gameservices.MemoryGameServicesDriver::new(
    player_id="me",
    display_name="Me",
    clock_ms=1000000000L,
  )
  let host = @gameservices.GameServicesHost::new(drv)
  let _ = host.authenticate()
  let day = 86400000L
  let now = 1000000000L
  drv.seed_score("lb", "bob", "Bob", 500L, now - 2L * day)
  drv.seed_score("lb", "cy", "Cy", 900L, now - 10L * day)
  drv.seed_score("lb", "dee", "Dee", 700L, now - 1000L)
  drv.add_friend("bob")
  drv.add_friend("bob")

  assert_eq(host.submit_score("lb", 700L), Ok(()))
  // Better score replaces; worse score is ignored.
  assert_eq(host.submit_score("lb", 800L), Ok(()))
  assert_eq(host.submit_score("lb", 100L), Ok(()))
  assert_true(host.submit_score("", 1L) is Err(_))

  let all = host.load_scores("lb").unwrap()
  assert_eq(all.map(fn(e) { e.player_id }), ["cy", "me", "dee", "bob"])
  assert_eq(all.map(fn(e) { e.rank }), [1, 2, 3, 4])
  assert_eq(all[0].formatted_score, "900")
  assert_eq(all[1].score, 800L)
  assert_eq(all[1].timestamp_ms, now)

  let week = host.load_scores("lb", span=Week).unwrap()
  assert_eq(week.map(fn(e) { e.player_id }), ["me", "dee", "bob"])
  let today = host.load_scores("lb", span=Today).unwrap()
  assert_eq(today.map(fn(e) { e.player_id }), ["me", "dee"])

  let friends = host.load_scores("lb", scope=Friends).unwrap()
  assert_eq(friends.map(fn(e) { e.player_id }), ["me", "bob"])
  assert_eq(friends.map(fn(e) { e.rank }), [1, 2])

  let top2 = host.load_scores("lb", max=2).unwrap()
  assert_eq(top2.length(), 2)
  assert_eq(host.load_scores("lb", max=0).unwrap().length(), 4)
  assert_eq(host.load_scores("empty").unwrap().length(), 0)
}

///|
test "GameServicesHost dispatch_op JSON surface" {
  let drv = @gameservices.MemoryGameServicesDriver::new(player_id="me")
  let host = @gameservices.GameServicesHost::new(drv)

  assert_true(
    host.dispatch_op("{\"op\":\"isAvailable\"}").contains("\"available\":true"),
  )
  let pre = host.dispatch_op(
    "{\"op\":\"submitScore\",\"leaderboard\":\"lb\",\"score\":5}",
  )
  assert_true(pre.contains("\"ok\":false"))

  let auth = host.dispatch_op("{\"op\":\"authenticate\"}")
  assert_true(auth.contains("\"ok\":true"))
  assert_true(auth.contains("\"player_id\":\"me\""))

  let ach = host.dispatch_op(
    "{\"op\":\"reportAchievement\",\"id\":\"a\",\"percent\":150}",
  )
  assert_true(ach.contains("\"unlocked\":true"))

  let sub = host.dispatch_op(
    "{\"op\":\"submitScore\",\"leaderboard\":\"lb\",\"score\":1234}",
  )
  assert_true(sub.contains("\"ok\":true"))
  let ld = host.dispatch_op(
    "{\"op\":\"loadScores\",\"leaderboard\":\"lb\",\"scope\":\"friends\",\"timeSpan\":\"today\"}",
  )
  assert_true(ld.contains("\"entries\""))
  assert_true(ld.contains("\"formatted_score\":\"1234\""))
  assert_true(ld.contains("\"rank\":1"))

  assert_true(
    host.dispatch_op("{\"op\":\"showAchievements\"}").contains("\"shown\":true"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"showLeaderboard\",\"leaderboard\":\"lb\"}")
    .contains("\"shown\":true"),
  )

  assert_true(host.dispatch_op("not json").contains("invalid json"))
  assert_true(host.dispatch_op("[]").contains("\"ok\":false"))
  assert_true(host.dispatch_op("{}").contains("missing string field 'op'"))
  assert_true(
    host.dispatch_op("{\"op\":\"nope\"}").contains("unknown gameservices op"),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"loadScores\",\"leaderboard\":\"lb\",\"scope\":\"x\"}",
    )
    .contains("unknown scope"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"reportAchievement\",\"id\":\"a\"}")
    .contains("percent"),
  )
}
