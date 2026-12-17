///|
/// Cross-platform In-App Purchase capability (`Google Play Billing` on Android,
/// `StoreKit 2` on Apple, `MemoryIapDriver` on tests/headless).

///|
#derive(Eq, Debug)
pub(all) enum IapProductKind {
  Consumable
  NonConsumable
  Subscription
}

///|
pub extend IapProductKind with Eq::{equal, not_equal}

///|
#derive(Eq, Debug)
pub(all) struct IapProduct {
  id : String
  title : String
  description : String
  formatted_price : String
  price_micros : Int64
  currency_code : String
  kind : IapProductKind
}

///|
pub extend IapProduct with Eq::{equal, not_equal}

///|
#derive(Eq, Debug)
pub(all) enum IapPurchaseState {
  Purchased
  Pending
  Cancelled
  Failed(String)
}

///|
pub extend IapPurchaseState with Eq::{equal, not_equal}

///|
#derive(Eq, Debug)
pub(all) struct IapPurchase {
  product_id : String
  purchase_token : String
  order_id : String?
  acknowledged : Bool
  state : IapPurchaseState
}

///|
pub extend IapPurchase with Eq::{equal, not_equal}

///|
pub(open) trait IapDriver {
  fn is_available(Self) -> Bool
  fn query_products(
    Self,
    Array[String],
    IapProductKind,
    (Result[Array[IapProduct], String]) -> Unit,
  ) -> Unit
  fn launch_purchase(Self, String, (IapPurchase) -> Unit) -> Unit
  fn acknowledge_purchase(Self, String, (Result[Unit, String]) -> Unit) -> Unit
  fn restore_purchases(Self, (Result[Array[IapPurchase], String]) -> Unit) -> Unit
  fn can_use_wallet_pay(Self, Array[WalletNetwork]) -> Bool = _
  fn present_wallet_pay(Self, WalletPayRequest) -> WalletPayResult = _
}

///|
pub struct MemoryIapDriver {
  priv available : Bool
  priv products : Map[String, IapProduct]
  priv purchases : Array[IapPurchase]
  priv mut next_token : Int32
  priv mut wallet_pay_supported_networks : Array[WalletNetwork]
  priv mut wallet_pay_next_result : WalletPayResult?
  priv mut wallet_pay_next_tx : Int32
  priv wallet_pay_requests : Array[WalletPayRequest]
}

///|
pub fn MemoryIapDriver::new(available~ : Bool = true) -> MemoryIapDriver {
  {
    available,
    products: Map([]),
    purchases: [],
    next_token: 1,
    wallet_pay_supported_networks: [Visa, MasterCard, Amex, Discover],
    wallet_pay_next_result: None,
    wallet_pay_next_tx: 1,
    wallet_pay_requests: [],
  }
}

///|
pub fn MemoryIapDriver::register_product(
  self : MemoryIapDriver,
  product : IapProduct,
) -> Unit {
  self.products.set(product.id, product)
}

///|
pub impl IapDriver for MemoryIapDriver with fn is_available(self) {
  self.available
}

///|
pub impl IapDriver for MemoryIapDriver with fn query_products(
  self,
  ids,
  kind,
  on_result,
) {
  if !self.available {
    on_result(Err("iap unavailable"))
    return
  }
  let out : Array[IapProduct] = []
  for id in ids {
    match self.products.get(id) {
      Some(p) if p.kind == kind => out.push(p)
      _ => ()
    }
  }
  on_result(Ok(out))
}

///|
pub impl IapDriver for MemoryIapDriver with fn launch_purchase(
  self,
  product_id,
  on_result,
) {
  if !self.available {
    on_result({
      product_id,
      purchase_token: "",
      order_id: None,
      acknowledged: false,
      state: Failed("iap unavailable"),
    })
    return
  }
  match self.products.get(product_id) {
    Some(_) => {
      let n = self.next_token
      self.next_token += 1
      let p : IapPurchase = {
        product_id,
        purchase_token: "mem_tok_\{n}",
        order_id: Some("GPA.MEM-\{n}"),
        acknowledged: false,
        state: Purchased,
      }
      self.purchases.push(p)
      on_result(p)
    }
    None =>
      on_result({
        product_id,
        purchase_token: "",
        order_id: None,
        acknowledged: false,
        state: Failed("unknown product: \{product_id}"),
      })
  }
}

///|
pub impl IapDriver for MemoryIapDriver with fn acknowledge_purchase(
  self,
  purchase_token,
  on_result,
) {
  if !self.available {
    on_result(Err("iap unavailable"))
    return
  }
  for i = 0; i < self.purchases.length(); i = i + 1 {
    if self.purchases[i].purchase_token == purchase_token {
      self.purchases[i] = { ..self.purchases[i], acknowledged: true, }
      on_result(Ok(()))
      return
    }
  }
  on_result(Err("unknown purchase token: \{purchase_token}"))
}

///|
pub impl IapDriver for MemoryIapDriver with fn restore_purchases(
  self,
  on_result,
) {
  if !self.available {
    on_result(Err("iap unavailable"))
    return
  }
  on_result(Ok(self.purchases.copy()))
}

///|
pub struct IapHost {
  priv driver : &IapDriver
}

///|
pub fn[D : IapDriver] IapHost::new(driver : D) -> IapHost {
  { driver, }
}

///|
pub fn IapHost::new_dyn(driver : &IapDriver) -> IapHost {
  { driver, }
}

///|
pub fn IapHost::is_available(self : IapHost) -> Bool {
  self.driver.is_available()
}

///|
pub fn IapHost::query_products(
  self : IapHost,
  ids : Array[String],
  kind : IapProductKind,
  on_result : (Result[Array[IapProduct], String]) -> Unit,
) -> Unit {
  self.driver.query_products(ids, kind, on_result)
}

///|
pub fn IapHost::launch_purchase(
  self : IapHost,
  product_id : String,
  on_result : (IapPurchase) -> Unit,
) -> Unit {
  self.driver.launch_purchase(product_id, on_result)
}

///|
pub fn IapHost::acknowledge_purchase(
  self : IapHost,
  purchase_token : String,
  on_result : (Result[Unit, String]) -> Unit,
) -> Unit {
  self.driver.acknowledge_purchase(purchase_token, on_result)
}

///|
pub fn IapHost::restore_purchases(
  self : IapHost,
  on_result : (Result[Array[IapPurchase], String]) -> Unit,
) -> Unit {
  self.driver.restore_purchases(on_result)
}
