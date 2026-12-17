///|
struct MinimalMapsDriver {
  tag : Int32
}

///|
impl @maps.MapsDriver for MinimalMapsDriver

///|
fn ids_of(cs : Array[@maps.MarkerCluster]) -> Array[Array[String]] {
  cs.map(fn(c) { c.marker_ids })
}

///|
/// Four markers roughly 1 km apart in San Francisco plus one in Tokyo.
fn city_markers() -> Array[@maps.MapMarker] {
  [
    @maps.MapMarker::new("a", 37.7749, -122.4194, title="A"),
    @maps.MapMarker::new("b", 37.7839, -122.4194, title="B"),
    @maps.MapMarker::new("c", 37.7749, -122.4084, title="C"),
    @maps.MapMarker::new("d", 37.7839, -122.4084, title="D"),
    @maps.MapMarker::new("tokyo", 35.6762, 139.6503, title="Tokyo"),
  ]
}

///|
test "world pixel projection is Web Mercator" {
  let (x0, y0) = @maps.lat_lng_to_world_px(0.0, 0.0, 0.0)
  assert_eq(x0, 128.0)
  assert_true((y0 - 128.0).abs() < 0.000000001)
  let (x1, y1) = @maps.lat_lng_to_world_px(0.0, -180.0, 1.0)
  assert_eq(x1, 0.0)
  assert_true((y1 - 256.0).abs() < 0.000000001)
  // Latitude clamps at the Mercator limit (y stays inside the world square).
  let (_, ytop) = @maps.lat_lng_to_world_px(89.9, 0.0, 2.0)
  assert_true(ytop >= -0.000001 && ytop < 2.0)
  // Doubling zoom doubles pixel coordinates.
  let (xa, ya) = @maps.lat_lng_to_world_px(37.0, -122.0, 5.0)
  let (xb, yb) = @maps.lat_lng_to_world_px(37.0, -122.0, 6.0)
  assert_true((xb - 2.0 * xa).abs() < 0.000001)
  assert_true((yb - 2.0 * ya).abs() < 0.000001)
}

///|
test "map_distance_m haversine" {
  assert_eq(@maps.map_distance_m(10.0, 20.0, 10.0, 20.0), 0.0)
  // One degree of latitude is about 111.19 km.
  let d = @maps.map_distance_m(0.0, 0.0, 1.0, 0.0)
  assert_true((d - 111195.0).abs() < 100.0)
}

///|
test "clustering collapses at zoom 2 and splits at zoom 16" {
  let markers = city_markers()
  let low = @maps.cluster_map_markers(markers, 2.0, 60.0)
  assert_eq(low.length(), 2)
  assert_eq(ids_of(low), [["a", "b", "c", "d"], ["tokyo"]])
  assert_eq(low[0].count, 4)
  assert_eq(low[1].count, 1)
  // SF cluster center is the mean coordinate.
  assert_true((low[0].center_lat - 37.7794).abs() < 0.000000001)
  assert_true((low[0].center_lng - -122.4139).abs() < 0.000000001)
  assert_eq(low[1].center_lat, 35.6762)

  let high = @maps.cluster_map_markers(markers, 16.0, 60.0)
  assert_eq(high.length(), 5)
  assert_eq(high.map(fn(c) { c.count }), [1, 1, 1, 1, 1])
  assert_eq(ids_of(high), [["a"], ["b"], ["c"], ["d"], ["tokyo"]])

  // Cluster count never decreases as zoom increases and members are conserved.
  let mut prev = 0
  for z in [2.0, 6.0, 10.0, 12.0, 13.0, 14.0, 16.0] {
    let cs = @maps.cluster_map_markers(markers, z, 60.0)
    assert_true(cs.length() >= prev)
    prev = cs.length()
    assert_eq(cs.fold(init=0, fn(acc, c) { acc + c.count }), 5)
  }
}

///|
test "clustering is deterministic, group-aware, and handles edge cases" {
  let markers = city_markers()
  assert_eq(
    @maps.cluster_map_markers(markers, 2.0, 60.0),
    @maps.cluster_map_markers(markers, 2.0, 60.0),
  )
  assert_eq(@maps.cluster_map_markers([], 5.0, 60.0), [])

  // Radius <= 0 disables clustering.
  assert_eq(@maps.cluster_map_markers(markers, 2.0, 0.0).length(), 5)
  assert_eq(@maps.cluster_map_markers(markers, 2.0, -3.0).length(), 5)

  // Different groups never merge even when co-located.
  let grouped = [
    @maps.MapMarker::new("g1", 10.0, 10.0, cluster_group=Some("cafes")),
    @maps.MapMarker::new("g2", 10.0, 10.0, cluster_group=Some("parks")),
    @maps.MapMarker::new("g3", 10.0, 10.0, cluster_group=Some("cafes")),
    @maps.MapMarker::new("g4", 10.0, 10.0),
    @maps.MapMarker::new("g5", 10.0, 10.0),
  ]
  assert_eq(ids_of(@maps.cluster_map_markers(grouped, 3.0, 40.0)), [
    ["g1", "g3"],
    ["g2"],
    ["g4", "g5"],
  ])

  // Non-finite coordinates are skipped.
  let bad = [
    @maps.MapMarker::new("nan", 0.0 / 0.0, 1.0),
    @maps.MapMarker::new("ok", 1.0, 1.0),
  ]
  assert_eq(ids_of(@maps.cluster_map_markers(bad, 3.0, 40.0)), [["ok"]])
}

///|
test "MapCamera normalize wraps and clamps" {
  let c = @maps.MapCamera::new(
    95.0,
    190.0,
    zoom=30.0,
    bearing=-90.0,
    pitch=120.0,
  )
  assert_eq(
    c.normalize(),
    Ok({ lat: 90.0, lng: -170.0, zoom: 22.0, bearing: 270.0, pitch: 85.0, }),
  )
  assert_eq(
    @maps.MapCamera::new(-91.0, -181.0, zoom=-2.0, bearing=725.0).normalize(),
    Ok({ lat: -90.0, lng: 179.0, zoom: 0.0, bearing: 5.0, pitch: 0.0, }),
  )
  assert_true(@maps.MapCamera::new(0.0 / 0.0, 0.0).normalize() is Err(_))
}

///|
test "MapsDriver defaults are clean and unavailable" {
  let min : MinimalMapsDriver = { tag: 3, }
  assert_eq(min.tag, 3)
  let host = @maps.MapsHost::new_dyn(min)
  assert_false(host.is_available())
  assert_true(host.set_camera(@maps.MapCamera::new(1.0, 2.0)) is Err(_))
  assert_eq(host.get_camera(), None)
  assert_true(host.set_markers(city_markers()) is Err(_))
  assert_eq(host.get_markers().length(), 0)
  assert_true(host.set_shapes([]) is Err(_))
  assert_false(host.is_car_connected())
  assert_true(
    host.update_car_navigation(@maps.CarNavState::inactive()) is Err(_),
  )
  assert_eq(host.clusters().length(), 0)
}

///|
test "Memory maps camera, markers, shapes and clusters via host" {
  let drv = @maps.MemoryMapsDriver::new()
  let host = @maps.MapsHost::new(drv)
  assert_true(host.is_available())
  assert_eq(host.get_camera(), None)
  host.set_camera(@maps.MapCamera::new(37.78, -122.41, zoom=2.0)).unwrap()
  assert_eq(host.get_camera().map(fn(c) { c.zoom }), Some(2.0))

  assert_true(host.set_markers([@maps.MapMarker::new("", 1.0, 1.0)]) is Err(_))
  assert_true(
    host.set_markers([
      @maps.MapMarker::new("x", 1.0, 1.0),
      @maps.MapMarker::new("x", 2.0, 2.0),
    ])
    is Err(_),
  )
  assert_true(
    host.set_markers([@maps.MapMarker::new("x", 91.0, 1.0)]) is Err(_),
  )
  assert_eq(host.get_markers().length(), 0)

  host.set_markers(city_markers()).unwrap()
  assert_eq(host.get_markers().length(), 5)
  // Camera zoom 2 -> two clusters; explicit zoom 16 -> five.
  assert_eq(host.clusters().length(), 2)
  assert_eq(host.clusters(zoom=16.0).length(), 5)
  host.set_camera(@maps.MapCamera::new(37.78, -122.41, zoom=16.0)).unwrap()
  assert_eq(host.clusters().length(), 5)

  let shapes = [
    @maps.MapShape::Polyline(
      "route",
      [(37.0, -122.0), (37.1, -122.1)],
      "#ff0000",
      4.0,
    ),
    @maps.MapShape::Polygon(
      "zone",
      [(0.0, 0.0), (0.0, 1.0), (1.0, 1.0)],
      "#000",
      "#0f08",
    ),
    @maps.MapShape::Circle("geo", 37.0, -122.0, 500.0, "#00f", "#00f4"),
  ]
  host.set_shapes(shapes).unwrap()
  assert_eq(drv.shapes(), shapes)
  assert_true(
    host.set_shapes([@maps.MapShape::Polyline("p", [(0.0, 0.0)], "#0", 1.0)])
    is Err(_),
  )
  assert_true(
    host.set_shapes([
      @maps.MapShape::Polygon("p", [(0.0, 0.0), (1.0, 1.0)], "#0", "#1"),
    ])
    is Err(_),
  )
  assert_true(
    host.set_shapes([@maps.MapShape::Circle("c", 0.0, 0.0, 0.0, "#0", "#1")])
    is Err(_),
  )
  assert_true(
    host.set_shapes([
      @maps.MapShape::Polyline("p", [(0.0, 0.0), (0.0, 200.0)], "#0", 1.0),
    ])
    is Err(_),
  )
  assert_true(
    host.set_shapes([
      @maps.MapShape::Circle("dup", 0.0, 0.0, 5.0, "#0", "#1"),
      @maps.MapShape::Circle("dup", 0.0, 0.0, 5.0, "#0", "#1"),
    ])
    is Err(_),
  )
  // Failed batches leave previous shapes untouched.
  assert_eq(drv.shapes().length(), 3)

  drv.set_available(false)
  assert_true(host.set_camera(@maps.MapCamera::new(0.0, 0.0)) is Err(_))
}

///|
test "Car navigation requires a connected head unit and valid state" {
  let drv = @maps.MemoryMapsDriver::new()
  let host = @maps.MapsHost::new(drv)
  let step : @maps.CarNavStep = {
    instruction: "Turn left onto Market St",
    road_name: Some("Market St"),
    maneuver: @maps.CarManeuver::TurnLeft,
    distance_m: 250.0,
  }
  let state : @maps.CarNavState = {
    active: true,
    destination_title: "Ferry Building",
    eta_seconds: 600L,
    remaining_distance_m: 2400.0,
    current_step: Some(step),
    next_step: Some({
      ..step,
      maneuver: @maps.CarManeuver::Arrive,
      distance_m: 30.0,
    }),
  }
  assert_false(host.is_car_connected())
  assert_true(host.update_car_navigation(state) is Err(_))
  assert_eq(drv.car_update_count(), 0)

  drv.set_car_connected(true)
  assert_true(host.is_car_connected())
  host.update_car_navigation(state).unwrap()
  assert_eq(drv.car_navigation(), Some(state))
  assert_eq(drv.car_update_count(), 1)

  assert_true(
    host.update_car_navigation({ ..state, destination_title: " ", }) is Err(_),
  )
  assert_true(
    host.update_car_navigation({ ..state, eta_seconds: -1L, }) is Err(_),
  )
  assert_true(
    host.update_car_navigation({ ..state, remaining_distance_m: -5.0, })
    is Err(_),
  )
  assert_true(
    host.update_car_navigation({ ..state, current_step: None, }) is Err(_),
  )
  assert_true(
    host.update_car_navigation({
      ..state,
      current_step: Some({ ..step, distance_m: 0.0 / 0.0, }),
    })
    is Err(_),
  )
  assert_eq(drv.car_update_count(), 1)

  // Ending the session clears the display; disconnecting also clears it.
  host.update_car_navigation(@maps.CarNavState::inactive()).unwrap()
  assert_eq(drv.car_navigation(), None)
  host.update_car_navigation(state).unwrap()
  drv.set_car_connected(false)
  assert_eq(drv.car_navigation(), None)

  for
    m in [
      @maps.CarManeuver::Straight,
      @maps.CarManeuver::TurnLeft,
      @maps.CarManeuver::TurnRight,
      @maps.CarManeuver::SlightLeft,
      @maps.CarManeuver::SlightRight,
      @maps.CarManeuver::UTurn,
      @maps.CarManeuver::Roundabout,
      @maps.CarManeuver::Arrive,
    ] {
    assert_eq(@maps.CarManeuver::parse(m.code()), Some(m))
  }
  assert_eq(@maps.CarManeuver::parse("warp"), None)
}

///|
test "MapsHost dispatch_op JSON surface" {
  let drv = @maps.MemoryMapsDriver::new(car_connected=true)
  let host = @maps.MapsHost::new(drv)
  assert_true(
    host.dispatch_op("{\"op\":\"isAvailable\"}").contains("\"available\":true"),
  )
  assert_true(
    host.dispatch_op("{\"op\":\"getCamera\"}").contains("\"ok\":false"),
  )
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"setCamera\",\"lat\":37.78,\"lng\":-122.41,\"zoom\":2}",
    )
    .contains("\"ok\":true"),
  )
  assert_true(host.dispatch_op("{\"op\":\"getCamera\"}").contains("\"zoom\":2"))
  assert_true(
    host.dispatch_op("{\"op\":\"setCamera\",\"lat\":1}").contains("'lng'"),
  )

  let set = host.dispatch_op(
    "{\"op\":\"setMarkers\",\"markers\":[{\"id\":\"a\",\"lat\":37.7749,\"lng\":-122.4194,\"title\":\"A\"},{\"id\":\"b\",\"lat\":37.7839,\"lng\":-122.4194,\"clusterGroup\":null,\"draggable\":true}]}",
  )
  assert_true(set.contains("\"ok\":true"))
  assert_eq(host.get_markers().length(), 2)
  let low = host.dispatch_op("{\"op\":\"clusters\",\"radiusPx\":60}")
  assert_true(low.contains("\"count\":2"))
  let high = host.dispatch_op(
    "{\"op\":\"clusters\",\"zoom\":16,\"radiusPx\":60}",
  )
  assert_false(high.contains("\"count\":2"))
  assert_true(
    host
    .dispatch_op("{\"op\":\"setMarkers\",\"markers\":3}")
    .contains("must be an array"),
  )

  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"setShapes\",\"shapes\":[{\"type\":\"polyline\",\"id\":\"r\",\"points\":[[0,0],[1,1]],\"color\":\"#f00\",\"width\":3},{\"type\":\"circle\",\"id\":\"c\",\"lat\":0,\"lng\":0,\"radiusM\":100}]}",
    )
    .contains("\"ok\":true"),
  )
  assert_eq(drv.shapes().length(), 2)
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"setShapes\",\"shapes\":[{\"type\":\"blob\",\"id\":\"r\"}]}",
    )
    .contains("polyline|polygon|circle"),
  )

  assert_true(
    host
    .dispatch_op("{\"op\":\"isCarConnected\"}")
    .contains("\"connected\":true"),
  )
  let nav = host.dispatch_op(
    "{\"op\":\"updateCarNavigation\",\"active\":true,\"destination\":\"Home\",\"etaSeconds\":300,\"remainingM\":1200.5,\"current\":{\"instruction\":\"Go\",\"maneuver\":\"roundabout\",\"distanceM\":80,\"roadName\":\"Main\"}}",
  )
  assert_true(nav.contains("\"ok\":true"))
  assert_true(nav.contains("\"maneuver\":\"roundabout\""))
  assert_eq(drv.car_navigation().map(fn(s) { s.eta_seconds }), Some(300L))
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"updateCarNavigation\",\"active\":true,\"destination\":\"Home\",\"current\":{\"instruction\":\"x\",\"maneuver\":\"warp\"}}",
    )
    .contains("unknown maneuver"),
  )
  assert_true(
    host.dispatch_op("{\"op\":\"updateCarNavigation\"}").contains("'active'"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"updateCarNavigation\",\"active\":false}")
    .contains("\"ok\":true"),
  )
  assert_eq(drv.car_navigation(), None)

  assert_true(host.dispatch_op("bad").contains("invalid json"))
  assert_true(host.dispatch_op("{}").contains("missing string field 'op'"))
  assert_true(host.dispatch_op("{\"op\":\"zzz\"}").contains("unknown maps op"))
}
