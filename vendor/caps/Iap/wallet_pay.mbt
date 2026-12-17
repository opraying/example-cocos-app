///|
/// Cross-platform Wallet Pay extension (`Apple Pay` / `Google Pay` / `Payment Request`)
/// built on defaulted methods of `IapDriver`, implemented in `MemoryIapDriver`,
/// and exposed on `IapHost`.

///|
/// Payment card network supported by a wallet checkout sheet.
#derive(Eq, Debug)
pub(all) enum WalletNetwork {
  Visa
  MasterCard
  Amex
  Discover
  UnionPay
  Jcb
  Custom(String)
}

///|
/// Returns the canonical wire string identifier for a `WalletNetwork`.
pub fn WalletNetwork::code(self : WalletNetwork) -> String {
  match self {
    Visa => "visa"
    MasterCard => "mastercard"
    Amex => "amex"
    Discover => "discover"
    UnionPay => "unionpay"
    Jcb => "jcb"
    Custom(name) => name
  }
}

///|
/// Individual line item displayed on a native wallet payment summary sheet.
#derive(Eq, Debug)
pub(all) struct WalletLineItem {
  label : String
  amount_minor : Int64
  is_pending : Bool
}

///|
/// Checkout request parameters for presenting a native wallet payment sheet.
#derive(Eq, Debug)
pub(all) struct WalletPayRequest {
  merchant_id : String
  country_code : String
  currency_code : String
  supported_networks : Array[WalletNetwork]
  line_items : Array[WalletLineItem]
  required_billing_contact : Bool
  required_shipping_contact : Bool
}

///|
/// Computes the total amount in minor currency units across all line items.
pub fn WalletPayRequest::total_minor(self : WalletPayRequest) -> Int64 {
  let mut sum : Int64 = 0L
  for item in self.line_items {
    sum += item.amount_minor
  }
  sum
}

///|
/// Outcome of presenting a native wallet payment sheet.
#derive(Eq, Debug)
pub(all) enum WalletPayResult {
  Authorized(token_json~ : String, network~ : String, transaction_id~ : String)
  Cancelled
  Unavailable(String)
  Failed(String)
}

///|
/// Default `IapDriver` fallback: wallet pay is unavailable unless overridden.
impl IapDriver with fn can_use_wallet_pay(_self, _networks) {
  false
}

///|
/// Default `IapDriver` fallback: returns `Unavailable` unless overridden.
impl IapDriver with fn present_wallet_pay(_self, _req) {
  WalletPayResult::Unavailable("wallet pay not supported by driver")
}

///|
/// Configures the simulated card networks enrolled in `MemoryIapDriver`.
pub fn MemoryIapDriver::set_wallet_pay_networks(
  self : MemoryIapDriver,
  networks : Array[WalletNetwork],
) -> Unit {
  self.wallet_pay_supported_networks = networks.copy()
}

///|
/// Queues an explicit one-shot `WalletPayResult` to return from the next
/// `present_wallet_pay` call (pass `None` to restore automatic authorization).
pub fn MemoryIapDriver::set_wallet_pay_next_result(
  self : MemoryIapDriver,
  result : WalletPayResult?,
) -> Unit {
  self.wallet_pay_next_result = result
}

///|
/// Returns the number of wallet pay requests presented to this driver.
pub fn MemoryIapDriver::wallet_pay_request_count(
  self : MemoryIapDriver,
) -> Int32 {
  self.wallet_pay_requests.length()
}

///|
/// Returns the most recent `WalletPayRequest` presented, if any.
pub fn MemoryIapDriver::last_wallet_pay_request(
  self : MemoryIapDriver,
) -> WalletPayRequest? {
  let len = self.wallet_pay_requests.length()
  if len == 0 {
    None
  } else {
    Some(self.wallet_pay_requests[len - 1])
  }
}

///|
fn find_matching_network(
  enrolled : Array[WalletNetwork],
  requested : Array[WalletNetwork],
) -> WalletNetwork? {
  if enrolled.is_empty() {
    return None
  }
  if requested.is_empty() {
    return Some(enrolled[0])
  }
  for req_net in requested {
    for avail_net in enrolled {
      if req_net == avail_net {
        return Some(req_net)
      }
    }
  }
  None
}

///|
pub impl IapDriver for MemoryIapDriver with fn can_use_wallet_pay(
  self,
  networks,
) {
  if !self.available {
    return false
  }
  find_matching_network(self.wallet_pay_supported_networks, networks) is Some(_)
}

///|
pub impl IapDriver for MemoryIapDriver with fn present_wallet_pay(self, req) {
  self.wallet_pay_requests.push(req)
  if !self.available {
    return WalletPayResult::Unavailable("iap unavailable")
  }
  match self.wallet_pay_next_result {
    Some(forced) => {
      self.wallet_pay_next_result = None
      return forced
    }
    None => ()
  }
  if req.merchant_id.trim().to_owned() == "" {
    return WalletPayResult::Failed("merchant_id must not be empty")
  }
  if req.country_code.trim().to_owned() == "" ||
    req.currency_code.trim().to_owned() == "" {
    return WalletPayResult::Failed(
      "country_code and currency_code must not be empty",
    )
  }
  if req.line_items.is_empty() {
    return WalletPayResult::Failed("line_items must not be empty")
  }
  match
    find_matching_network(
      self.wallet_pay_supported_networks,
      req.supported_networks,
    ) {
    None =>
      WalletPayResult::Unavailable("no supported wallet network available")
    Some(net) => {
      let tx = self.wallet_pay_next_tx
      self.wallet_pay_next_tx += 1
      let net_code = net.code()
      let total = req.total_minor()
      let tx_id = "wallet_tx_\{tx}"
      let token_json = "{\"version\":\"memory_v1\",\"merchantId\":\"\{req.merchant_id}\",\"network\":\"\{net_code}\",\"currency\":\"\{req.currency_code}\",\"amountMinor\":\{total},\"transactionId\":\"\{tx_id}\"}"
      WalletPayResult::Authorized(
        token_json~,
        network=net_code,
        transaction_id=tx_id,
      )
    }
  }
}

///|
/// Checks whether the device supports wallet checkout for at least one of `networks`.
pub fn IapHost::can_use_wallet_pay(
  self : IapHost,
  networks : Array[WalletNetwork],
) -> Bool {
  self.driver.can_use_wallet_pay(networks)
}

///|
/// Presents the native wallet payment sheet for `req`.
pub fn IapHost::present_wallet_pay(
  self : IapHost,
  req : WalletPayRequest,
) -> WalletPayResult {
  self.driver.present_wallet_pay(req)
}
