///|
test "PushHost channel registration, token request, incoming message, and local delivery" {
  let drv = @push.MemoryPushDriver::new(token="fcm-token-xyz")
  let host = @push.PushHost::new(drv)
  assert_true(host.is_supported())
  assert_true(
    host.register_channel({
      id: "alerts",
      name: "Alerts",
      description: "Important alerts",
      importance: @push.PushChannelImportance::High,
    }),
  )
  assert_eq(drv.channel_count(), 1)

  let mut got_token = ""
  host.request_token(fn(res) {
    match res {
      Ok(t) => got_token = t
      Err(_) => ()
    }
  })
  assert_eq(got_token, "fcm-token-xyz")

  let mut received = ""
  host.on_message(fn(m) { received = m.title })
  let sample : @push.PushMessage = {
    id: "m1",
    channel_id: "alerts",
    title: "New message",
    body: "Hello from push",
    payload_json: "{\"route\":\"/chat\"}",
  }
  drv.simulate_incoming(sample)
  assert_eq(received, "New message")
  assert_true(host.deliver_local(sample))
  assert_eq(drv.delivered_count(), 1)
}
