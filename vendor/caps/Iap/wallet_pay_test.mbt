///|
/// Legacy driver implementing only the original 5 `IapDriver` methods to verify
/// that defaulted wallet pay methods compile without breaking existing drivers.
struct LegacyOnlyIapDriver {
  ready : Bool
}

///|
impl @iap.IapDriver for LegacyOnlyIapDriver with fn is_available(self) {
  self.ready
}

///|
impl @iap.IapDriver for LegacyOnlyIapDriver with fn query_products(
  _self,
  _ids,
  _kind,
  on_result,
) {
  on_result(Ok([]))
}

///|
impl @iap.IapDriver for LegacyOnlyIapDriver with fn launch_purchase(
  _self,
  product_id,
  on_result,
) {
  on_result({
    product_id,
    purchase_token: "",
    order_id: None,
    acknowledged: false,
    state: @iap.IapPurchaseState::Cancelled,
  })
}

///|
impl @iap.IapDriver for LegacyOnlyIapDriver with fn acknowledge_purchase(
  _self,
  _token,
  on_result,
) {
  on_result(Ok(()))
}

///|
impl @iap.IapDriver for LegacyOnlyIapDriver with fn restore_purchases(
  _self,
  on_result,
) {
  on_result(Ok([]))
}

///|
fn sample_wallet_request() -> @iap.WalletPayRequest {
  {
    merchant_id: "merchant.com.example.app",
    country_code: "US",
    currency_code: "USD",
    supported_networks: [
      @iap.WalletNetwork::Visa,
      @iap.WalletNetwork::MasterCard,
      @iap.WalletNetwork::Custom("elo"),
    ],
    line_items: [
      { label: "App Pro Pack", amount_minor: 1499L, is_pending: false, },
      { label: "Estimated Tax", amount_minor: 120L, is_pending: true, },
    ],
    required_billing_contact: true,
    required_shipping_contact: false,
  }
}

///|
test "IapHost wallet pay authorization, network filtering, and overrides" {
  let drv = @iap.MemoryIapDriver::new()
  let host = @iap.IapHost::new(drv)

  assert_true(host.can_use_wallet_pay([@iap.WalletNetwork::Visa]))
  assert_true(host.can_use_wallet_pay([]))
  assert_false(host.can_use_wallet_pay([@iap.WalletNetwork::Jcb]))

  let req = sample_wallet_request()
  assert_eq(req.total_minor(), 1619L)

  match host.present_wallet_pay(req) {
    @iap.WalletPayResult::Authorized(token_json~, network~, transaction_id~) => {
      assert_eq(network, "visa")
      assert_eq(transaction_id, "wallet_tx_1")
      assert_true(token_json.contains("merchant.com.example.app"))
      assert_true(token_json.contains("1619"))
    }
    _ => fail("expected Authorized")
  }
  assert_eq(drv.wallet_pay_request_count(), 1)
  assert_eq(drv.last_wallet_pay_request(), Some(req))

  // Custom network match
  drv.set_wallet_pay_networks([
    @iap.WalletNetwork::UnionPay,
    @iap.WalletNetwork::Custom("elo"),
  ])
  assert_false(host.can_use_wallet_pay([@iap.WalletNetwork::Visa]))
  assert_true(host.can_use_wallet_pay([@iap.WalletNetwork::Custom("elo")]))
  match host.present_wallet_pay(req) {
    @iap.WalletPayResult::Authorized(network~, transaction_id~, ..) => {
      assert_eq(network, "elo")
      assert_eq(transaction_id, "wallet_tx_2")
    }
    _ => fail("expected Authorized on custom network")
  }

  // One-shot simulated cancellation / failure override
  drv.set_wallet_pay_next_result(Some(@iap.WalletPayResult::Cancelled))
  assert_eq(host.present_wallet_pay(req), @iap.WalletPayResult::Cancelled)

  // Validation errors on malformed requests
  let empty_merchant : @iap.WalletPayRequest = { ..req, merchant_id: "", }
  assert_true(
    host.present_wallet_pay(empty_merchant) is @iap.WalletPayResult::Failed(_),
  )
  let empty_items : @iap.WalletPayRequest = { ..req, line_items: [], }
  assert_true(
    host.present_wallet_pay(empty_items) is @iap.WalletPayResult::Failed(_),
  )

  // Unavailable driver returns false / Unavailable
  let offline = @iap.IapHost::new(@iap.MemoryIapDriver::new(available=false))
  assert_false(offline.can_use_wallet_pay([@iap.WalletNetwork::Visa]))
  assert_true(
    offline.present_wallet_pay(req) is @iap.WalletPayResult::Unavailable(_),
  )
}

///|
test "IapDriver defaulted wallet pay methods preserve legacy driver compatibility" {
  let legacy : LegacyOnlyIapDriver = { ready: true, }
  let host = @iap.IapHost::new_dyn(legacy)
  assert_true(host.is_available())
  assert_false(host.can_use_wallet_pay([@iap.WalletNetwork::Visa]))
  assert_true(
    host.present_wallet_pay(sample_wallet_request())
    is @iap.WalletPayResult::Unavailable(_),
  )
}
