///|
test "IapHost query, purchase, acknowledge, and restore lifecycle" {
  let drv = @iap.MemoryIapDriver::new()
  drv.register_product({
    id: "pro_monthly",
    title: "App Pro",
    description: "Monthly subscription",
    formatted_price: "$4.99",
    price_micros: 4990000L,
    currency_code: "USD",
    kind: @iap.IapProductKind::Subscription,
  })
  let host = @iap.IapHost::new(drv)
  assert_true(host.is_available())

  let mut queried = 0
  host.query_products(
    ["pro_monthly", "missing"],
    @iap.IapProductKind::Subscription,
    fn(res) {
      match res {
        Ok(items) => queried = items.length()
        Err(_) => ()
      }
    },
  )
  assert_eq(queried, 1)

  let mut token = ""
  let mut state = @iap.IapPurchaseState::Cancelled
  host.launch_purchase("pro_monthly", fn(p) {
    token = p.purchase_token
    state = p.state
  })
  assert_eq(state, @iap.IapPurchaseState::Purchased)
  assert_true(token.length() > 0)

  let mut ack_ok = false
  host.acknowledge_purchase(token, fn(res) { ack_ok = res is Ok(_) })
  assert_true(ack_ok)

  let mut restored_ack = false
  host.restore_purchases(fn(res) {
    match res {
      Ok(items) if items.length() == 1 => restored_ack = items[0].acknowledged
      _ => ()
    }
  })
  assert_true(restored_ack)
}
