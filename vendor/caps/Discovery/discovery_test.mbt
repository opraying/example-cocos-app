///|
test "DiscoveryHost DNS-SD publish, browse, and unpublish lifecycle" {
  let host = @discovery.DiscoveryHost::new(
    @discovery.MemoryDiscoveryDriver::new(),
  )
  let bid = match host.start_browse("_app._tcp") {
    Ok(id) => id
    Err(e) => fail(e)
  }
  let rec = @discovery.ServiceRecord::new("studio-mac", "_app._tcp", 9443)
  let rid = match host.publish(rec) {
    Ok(id) => id
    Err(e) => fail(e)
  }
  let ev1 = host.poll_events()
  assert_eq(ev1, [@discovery.DiscoveryEvent::Found(rec)])

  assert_eq(host.unpublish(rid), true)
  let ev2 = host.poll_events()
  assert_eq(ev2, [@discovery.DiscoveryEvent::Lost("studio-mac", "_app._tcp")])
  assert_eq(host.stop_browse(bid), true)
}
