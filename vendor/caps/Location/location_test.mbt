///|
test "haversine_distance_m zero, known cities, and antipodal stability" {
  // Identical coordinates -> 0.0m
  let zero = @location.haversine_distance_m(
    37.7749, -122.4194, 37.7749, -122.4194,
  )
  assert_true(zero >= 0.0 && zero < 1.0e-6)

  // San Francisco (37.7749, -122.4194) to New York (40.7128, -74.0060) ~ 4,129 km
  let sf_nyc = @location.haversine_distance_m(
    37.7749, -122.4194, 40.7128, -74.0060,
  )
  assert_true(sf_nyc > 4120000.0 && sf_nyc < 4140000.0)

  // 1 degree along equator ~ 111,195 m
  let eq_deg = @location.haversine_distance_m(0.0, 0.0, 0.0, 1.0)
  assert_true(eq_deg > 111100.0 && eq_deg < 111300.0)

  // Antipodal points -> half circumference (~20,015 km), no NaN
  let anti = @location.haversine_distance_m(0.0, 0.0, 0.0, 180.0)
  assert_true(!anti.is_nan() && anti > 20000000.0 && anti < 20030000.0)
}

///|
test "LocationHost locate, watch with distance_filter, and stop_watch" {
  let drv = @location.MemoryLocationDriver::new()
  let host = @location.LocationHost::new(drv)
  assert_true(host.is_supported())

  let req = @location.LocationRequest::new(
    precision=@location.LocationPrecision::Precise,
    background=false,
    distance_filter_m=50.0,
  )

  // Before any location is pushed -> unavailable
  let mut initial_err = ""
  host.locate(req, fn(res) {
    match res {
      Err(e) => initial_err = e
      Ok(_) => ()
    }
  })
  assert_eq(initial_err, "location unavailable")

  let received : Array[@location.Coordinates] = []
  let wid = host.start_watch(req, fn(c) { received.push(c) })
  assert_true(wid > 0)
  assert_eq(drv.active_watch_count(), 1)

  // First push always delivered
  let p1 = @location.Coordinates::new(37.7749, -122.4194, timestamp_ms=1000L)
  drv.push_location(p1)
  assert_eq(received.length(), 1)

  // Move ~11m north (< 50m filter) -> filtered out
  let p2 = @location.Coordinates::new(37.7750, -122.4194, timestamp_ms=2000L)
  drv.push_location(p2)
  assert_eq(received.length(), 1)

  // Move ~111m north (>= 50m filter) -> delivered
  let p3 = @location.Coordinates::new(37.7759, -122.4194, timestamp_ms=3000L)
  drv.push_location(p3)
  assert_eq(received.length(), 2)
  assert_eq(received[1], p3)

  // Locate returns latest pushed coordinates
  let mut got : @location.Coordinates? = None
  host.locate(req, fn(res) {
    match res {
      Ok(c) => got = Some(c)
      Err(_) => ()
    }
  })
  assert_eq(got, Some(p3))

  // Stop watch -> subsequent pushes not delivered
  host.stop_watch(wid)
  assert_eq(drv.active_watch_count(), 0)
  drv.push_location(
    @location.Coordinates::new(37.8000, -122.4194, timestamp_ms=4000L),
  )
  assert_eq(received.length(), 2)
}

///|
test "MemoryLocationDriver geofence enter/exit transitions and removal" {
  let drv = @location.MemoryLocationDriver::new()
  let host = @location.LocationHost::new(drv)
  let events : Array[@location.GeofenceEvent] = []
  host.on_geofence(fn(ev) { events.push(ev) })

  assert_true(
    host.add_geofence({
      id: "hq",
      lat: 37.3346,
      lon: -122.0090,
      radius_m: 200.0,
    }),
  )
  assert_false(
    host.add_geofence({ id: "bad", lat: 0.0, lon: 0.0, radius_m: 0.0, }),
  )
  assert_eq(drv.geofence_count(), 1)

  // Outside geofence (~5 km away) -> no event
  drv.push_location(@location.Coordinates::new(37.3800, -122.0090))
  assert_eq(events.length(), 0)

  // Enter geofence (~50 m from center) -> Entered("hq")
  drv.push_location(@location.Coordinates::new(37.3350, -122.0090))
  assert_eq(events, [@location.GeofenceEvent::Entered("hq")])

  // Stay inside -> no duplicate Entered
  drv.push_location(@location.Coordinates::new(37.3347, -122.0091))
  assert_eq(events.length(), 1)

  // Exit geofence (~1 km away) -> Exited("hq")
  drv.push_location(@location.Coordinates::new(37.3450, -122.0090))
  assert_eq(events, [
    @location.GeofenceEvent::Entered("hq"),
    @location.GeofenceEvent::Exited("hq"),
  ])

  // Remove geofence -> no further events
  assert_true(host.remove_geofence("hq"))
  assert_false(host.remove_geofence("hq"))
  drv.push_location(@location.Coordinates::new(37.3346, -122.0090))
  assert_eq(events.length(), 2)
}

///|
test "LocationHost reverse_geocode and unsupported driver behavior" {
  let drv = @location.MemoryLocationDriver::new()
  let sf : @location.ReverseGeocode = {
    name: "Ferry Building",
    locality: "San Francisco",
    region: "CA",
    country: "US",
    postal_code: "94111",
  }
  drv.register_geocode(37.7955, -122.3937, sf, max_distance_m=1000.0)
  let host = @location.LocationHost::new(drv)

  let mut matched : @location.ReverseGeocode? = None
  host.reverse_geocode(37.7956, -122.3938, fn(res) {
    match res {
      Ok(place) => matched = Some(place)
      Err(_) => ()
    }
  })
  assert_eq(matched, Some(sf))

  let mut far_err = ""
  host.reverse_geocode(40.7128, -74.0060, fn(res) {
    match res {
      Err(e) => far_err = e
      Ok(_) => ()
    }
  })
  assert_eq(far_err, "no reverse geocode match")

  let unsup = @location.LocationHost::new(
    @location.MemoryLocationDriver::new(supported=false),
  )
  assert_false(unsup.is_supported())
  assert_eq(
    unsup.start_watch(@location.LocationRequest::new(), fn(_) { () }),
    -1,
  )
  assert_false(
    unsup.add_geofence({ id: "g", lat: 0.0, lon: 0.0, radius_m: 100.0, }),
  )
}
