///|
struct LegacyWatchExtensionsDriver {}

///|
impl @extensions.ExtensionsDriver for LegacyWatchExtensionsDriver

///|
test "Legacy ExtensionsDriver implementors keep honest watch complication and wear tile defaults" {
  let host = @extensions.ExtensionsHost::new(LegacyWatchExtensionsDriver::{ })

  assert_eq(host.is_watch_extensions_supported(), false)
  assert_eq(host.is_watch_complications_supported(), false)
  assert_eq(host.is_wear_tiles_supported(), false)
  let entry = @extensions.WatchComplicationEntry::new(
    "steps",
    @extensions.WatchComplicationFamily::Circular,
    "Steps",
    "8420",
    progress=Some(0.84),
    updated_at_ms=1700000001000L,
  )
  assert_eq(
    host.set_watch_complications([entry]),
    Err("watch complications unsupported on this platform"),
  )
  assert_eq(
    host.clear_watch_complications(),
    Err("watch complications unsupported on this platform"),
  )
  let tile = @extensions.WearTileSpec::new(
    "daily-goal",
    "Daily Goal",
    "8,420 / 10,000 steps",
    subtitle=Some("84% complete"),
    updated_at_ms=1700000002000L,
  )
  assert_eq(
    host.set_wear_tile(tile),
    Err("wear tiles unsupported on this platform"),
  )
}

///|
test "MemoryExtensionsDriver watch complications and Wear OS tiles CRUD and validation" {
  let drv = @extensions.MemoryExtensionsDriver::new()
  let host = @extensions.ExtensionsHost::new(drv)

  assert_eq(host.is_watch_extensions_supported(), true)
  assert_eq(host.is_watch_complications_supported(), true)
  assert_eq(host.is_wear_tiles_supported(), true)
  assert_eq(drv.watch_complications(), [])
  assert_eq(drv.latest_wear_tile(), None)

  // All WatchComplicationFamily wire names roundtrip
  for
    fam in [
      @extensions.WatchComplicationFamily::Corner,
      @extensions.WatchComplicationFamily::Circular,
      @extensions.WatchComplicationFamily::Rectangular,
      @extensions.WatchComplicationFamily::Inline,
      @extensions.WatchComplicationFamily::ExtraLarge,
    ] {
    assert_eq(
      @extensions.WatchComplicationFamily::from_wire_name(fam.wire_name()),
      Some(fam),
    )
  }

  let c1 = @extensions.WatchComplicationEntry::new(
    "hr",
    @extensions.WatchComplicationFamily::Corner,
    "Heart Rate",
    "72 bpm",
    short_text=Some("72"),
    progress=Some(0.6),
    tint_hex=Some("#FF3B30"),
    deep_link=Some("app://health/hr"),
    updated_at_ms=1700000100000L,
  )
  let c2 = @extensions.WatchComplicationEntry::new(
    "ring",
    @extensions.WatchComplicationFamily::Rectangular,
    "Activity",
    "450 kcal",
    updated_at_ms=1700000100500L,
  )
  assert_eq(host.set_watch_complications([c1, c2]), Ok(()))
  assert_eq(drv.watch_complications(), [c1, c2])

  // Validation rejects empty id, empty title, or out-of-range progress
  assert_true(
    host.set_watch_complications([
      @extensions.WatchComplicationEntry::new(
        "",
        @extensions.WatchComplicationFamily::Inline,
        "Bad",
        "0",
      ),
    ])
    is Err(_),
  )
  assert_true(
    host.set_watch_complications([
      @extensions.WatchComplicationEntry::new(
        "bad-prog",
        @extensions.WatchComplicationFamily::Circular,
        "Prog",
        "120%",
        progress=Some(1.2),
      ),
    ])
    is Err(_),
  )

  // Clear complications
  assert_eq(host.clear_watch_complications(), Ok(()))
  assert_eq(drv.watch_complications(), [])

  // Wear OS tile publish & validation
  let tile = @extensions.WearTileSpec::new(
    "workout-tile",
    "Next Run",
    "5K Tempo at 18:00",
    subtitle=Some("Coach Plan"),
    deep_link=Some("app://runs/next"),
    updated_at_ms=1700000200000L,
  )
  assert_eq(host.set_wear_tile(tile), Ok(()))
  assert_eq(drv.wear_tile("workout-tile"), Some(tile))
  assert_eq(drv.latest_wear_tile(), Some(tile))
  assert_true(
    host.set_wear_tile(@extensions.WearTileSpec::new("", "Title", "Body"))
    is Err(_),
  )

  // Fine-grained toggles: complications-only (watchOS) vs tiles-only
  drv.set_wear_tiles_supported(false)
  assert_eq(host.is_watch_complications_supported(), true)
  assert_eq(host.is_wear_tiles_supported(), false)
  assert_eq(host.is_watch_extensions_supported(), true)
  assert_eq(host.set_watch_complications([c1]), Ok(()))
  assert_eq(
    host.set_wear_tile(tile),
    Err("wear tiles unsupported on this platform"),
  )

  // Toggling watch extensions support off returns honest errors
  drv.set_watch_extensions_supported(false)
  assert_eq(host.is_watch_extensions_supported(), false)
  assert_eq(host.is_watch_complications_supported(), false)
  assert_eq(host.is_wear_tiles_supported(), false)
  assert_eq(
    host.set_watch_complications([c1]),
    Err("watch complications unsupported on this platform"),
  )
  assert_eq(
    host.clear_watch_complications(),
    Err("watch complications unsupported on this platform"),
  )
  assert_eq(
    host.set_wear_tile(tile),
    Err("wear tiles unsupported on this platform"),
  )
}

///|
test "ExtensionsHost::dispatch_op watch complications and wear tile roundtrip" {
  let drv = @extensions.MemoryExtensionsDriver::new()
  let host = @extensions.ExtensionsHost::new(drv)

  let r_sup = host.dispatch_op("{\"op\":\"is_watch_extensions_supported\"}")
  assert_true(r_sup.contains("\"ok\":true"))
  assert_true(r_sup.contains("\"supported\":true"))
  let r_comp = host.dispatch_op("{\"op\":\"is_watch_complications_supported\"}")
  assert_true(r_comp.contains("\"ok\":true"))
  assert_true(r_comp.contains("\"supported\":true"))
  let r_tiles = host.dispatch_op("{\"op\":\"is_wear_tiles_supported\"}")
  assert_true(r_tiles.contains("\"ok\":true"))
  assert_true(r_tiles.contains("\"supported\":true"))

  let r_set = host.dispatch_op(
    "{\"op\":\"set_watch_complications\",\"entries\":[{\"id\":\"bat\",\"family\":\"circular\",\"title\":\"Battery\",\"value\":\"92%\",\"short_text\":\"92\",\"progress\":0.92,\"tint_hex\":\"#34C759\",\"deep_link\":\"app://battery\",\"updated_at_ms\":4200}]}",
  )
  assert_true(r_set.contains("\"ok\":true"))
  assert_true(r_set.contains("\"count\":1"))
  assert_eq(drv.watch_complications().length(), 1)
  assert_eq(drv.watch_complications()[0].id, "bat")
  assert_eq(
    drv.watch_complications()[0].family,
    @extensions.WatchComplicationFamily::Circular,
  )

  let r_bad_fam = host.dispatch_op(
    "{\"op\":\"set_watch_complications\",\"entries\":[{\"id\":\"x\",\"family\":\"giant\",\"title\":\"T\",\"value\":\"V\"}]}",
  )
  assert_true(r_bad_fam.contains("\"ok\":false"))

  let r_clear = host.dispatch_op("{\"op\":\"clear_watch_complications\"}")
  assert_true(r_clear.contains("\"ok\":true"))
  assert_eq(drv.watch_complications(), [])

  let r_tile = host.dispatch_op(
    "{\"op\":\"set_wear_tile\",\"id\":\"weather\",\"title\":\"Weather\",\"body\":\"21C Sunny\",\"subtitle\":\"SF\",\"deep_link\":\"app://weather\",\"updated_at_ms\":5000}",
  )
  assert_true(r_tile.contains("\"ok\":true"))
  assert_true(r_tile.contains("\"id\":\"weather\""))
  match drv.wear_tile("weather") {
    Some(t) => {
      assert_eq(t.title, "Weather")
      assert_eq(t.body, "21C Sunny")
      assert_eq(t.subtitle, Some("SF"))
    }
    None => fail("expected wear tile 'weather'")
  }
}
