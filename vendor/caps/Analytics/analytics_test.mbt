///|
test "validate_analytics_event enforces GA4/Firebase name, prefix, and param limits" {
  // Valid event with 40-char name and 100-char string value
  let name40 = "a_12345678901234567890123456789012345678"
  assert_eq(name40.length(), 40)
  let val100 = "0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789"
  assert_eq(val100.length(), 100)
  assert_eq(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new(name40, params=[
        ("p_str", @analytics.AnalyticsParamValue::Str(val100)),
        ("p_int", @analytics.AnalyticsParamValue::Int(42L)),
        ("p_flt", @analytics.AnalyticsParamValue::Float(3.5)),
        ("p_bool", @analytics.AnalyticsParamValue::Bool(true)),
      ]),
    ),
    Ok(()),
  )

  // Reject empty, >40 chars, non-letter start, invalid chars
  assert_true(
    @analytics.validate_analytics_event(@analytics.AnalyticsEvent::new(""))
    is Err(_),
  )
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new(name40 + "x"),
    )
    is Err(_),
  )
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("1_bad_start"),
    )
    is Err(_),
  )
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("_leading_underscore"),
    )
    is Err(_),
  )
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("bad-dash"),
    )
    is Err(_),
  )

  // Reject reserved prefixes firebase_, google_, ga_
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("firebase_custom"),
    )
    is Err(_),
  )
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("google_custom"),
    )
    is Err(_),
  )
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("ga_session"),
    )
    is Err(_),
  )

  // Reject > 25 params
  let params26 : Array[(String, @analytics.AnalyticsParamValue)] = []
  for i = 0; i < 26; i = i + 1 {
    params26.push(("k_\{i}", @analytics.AnalyticsParamValue::Int(i.to_int64())))
  }
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("too_many", params=params26),
    )
    is Err(_),
  )

  // Reject invalid param key and >100 char string value
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("valid_ev", params=[
        ("1bad", @analytics.AnalyticsParamValue::Int(1L)),
      ]),
    )
    is Err(_),
  )
  assert_true(
    @analytics.validate_analytics_event(
      @analytics.AnalyticsEvent::new("valid_ev", params=[
        ("msg", @analytics.AnalyticsParamValue::Str(val100 + "!")),
      ]),
    )
    is Err(_),
  )
}

///|
test "build_ga4_mp_payload_json serializes client_id, user_id, user_properties, and ecommerce items" {
  let item = @analytics.AnalyticsItem::new(
    "sku_pro",
    "Pro Subscription",
    item_category=Some("saas"),
    price=Some(19.99),
    quantity=2,
    currency=Some("USD"),
  )
  let ev = @analytics.AnalyticsEvent::new(
    "purchase",
    params=[
      ("currency", @analytics.AnalyticsParamValue::Str("USD")),
      ("value", @analytics.AnalyticsParamValue::Float(39.98)),
      ("coupon_applied", @analytics.AnalyticsParamValue::Bool(true)),
      ("order_seq", @analytics.AnalyticsParamValue::Int(7L)),
    ],
    items=[item],
    timestamp_ms=1700000000000L,
  )
  let json_str = @analytics.build_ga4_mp_payload_json(
    "client-abc.123",
    Some("user-42"),
    [("plan", "pro"), ("region", "us")],
    [ev],
  )
  assert_true(json_str.contains("\"client_id\":\"client-abc.123\""))
  assert_true(json_str.contains("\"user_id\":\"user-42\""))
  assert_true(json_str.contains("\"plan\":{\"value\":\"pro\"}"))
  assert_true(json_str.contains("\"region\":{\"value\":\"us\"}"))
  assert_true(json_str.contains("\"name\":\"purchase\""))
  assert_true(json_str.contains("\"item_id\":\"sku_pro\""))
  assert_true(json_str.contains("\"item_name\":\"Pro Subscription\""))
  assert_true(json_str.contains("\"item_category\":\"saas\""))
  assert_true(json_str.contains("\"quantity\":2"))
}

///|
test "AnalyticsHost lifecycle: default params, consent mode v2, screen views, flush, and reset" {
  let drv = @analytics.MemoryAnalyticsDriver::new()
  let host = @analytics.AnalyticsHost::new(drv)

  assert_eq(host.app_instance_id(), Some("app-instance-1"))
  assert_eq(host.is_enabled(), true)
  assert_eq(host.consent(), @analytics.AnalyticsConsent::all_granted())

  assert_eq(host.set_user_id(Some("u-100")), true)
  assert_eq(host.set_user_property("tier", Some("enterprise")), true)
  assert_eq(
    host.set_default_param(
      "app_env",
      Some(@analytics.AnalyticsParamValue::Str("prod")),
    ),
    true,
  )

  // log_screen emits screen_view with default params merged
  assert_eq(
    host.log_screen("HomeScreen", screen_class=Some("HomeVC"), timestamp_ms=10L),
    Ok(()),
  )
  assert_eq(drv.pending_events().length(), 1)
  assert_eq(drv.pending_events()[0].name, "screen_view")
  assert_eq(drv.pending_events()[0].params.length(), 3)

  // Consent Mode v2: denying analytics_storage suppresses collection
  assert_eq(
    host.set_consent(
      @analytics.AnalyticsConsent::new(
        analytics_storage=@analytics.ConsentState::Denied,
        ad_storage=@analytics.ConsentState::Denied,
        ad_user_data=@analytics.ConsentState::Denied,
        ad_personalization=@analytics.ConsentState::Denied,
      ),
    ),
    true,
  )
  assert_eq(
    host.log_event(@analytics.AnalyticsEvent::new("suppressed_ev")),
    Ok(()),
  )
  assert_eq(drv.pending_events().length(), 1)
  assert_eq(drv.suppressed_event_count(), 1)

  // Re-grant consent, disable collection -> also suppressed
  assert_eq(host.set_consent(@analytics.AnalyticsConsent::all_granted()), true)
  assert_eq(host.set_enabled(false), true)
  assert_eq(
    host.log_event(@analytics.AnalyticsEvent::new("disabled_ev")),
    Ok(()),
  )
  assert_eq(drv.suppressed_event_count(), 2)

  // Flush serializes queued events and drains queue
  let payload = match host.flush_ga4_payload() {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_true(payload.contains("\"client_id\":\"app-instance-1\""))
  assert_true(payload.contains("\"user_id\":\"u-100\""))
  assert_true(payload.contains("\"tier\":{\"value\":\"enterprise\"}"))
  assert_true(payload.contains("\"screen_name\":\"HomeScreen\""))
  assert_true(payload.contains("\"app_env\":\"prod\""))
  assert_eq(drv.pending_events().length(), 0)

  // Reset clears identity, properties, default params, and rotates instance ID
  assert_eq(host.reset(), true)
  assert_eq(host.app_instance_id(), Some("app-instance-2"))
  assert_eq(drv.user_id(), None)
  assert_eq(drv.user_properties().length(), 0)
  assert_eq(drv.default_params().length(), 0)
}

///|
struct MinimalAnalyticsDriver {}

///|
impl @analytics.AnalyticsDriver for MinimalAnalyticsDriver

///|
test "Defaulted AnalyticsDriver and AnalyticsHost::dispatch_op roundtrip" {
  let minimal = @analytics.AnalyticsHost::new(MinimalAnalyticsDriver::{ })
  assert_eq(minimal.is_enabled(), false)
  assert_eq(minimal.consent(), @analytics.AnalyticsConsent::all_denied())
  assert_eq(minimal.app_instance_id(), None)
  assert_eq(minimal.set_enabled(true), false)
  assert_true(
    minimal.log_event(@analytics.AnalyticsEvent::new("btn_click")) is Err(_),
  )
  assert_true(minimal.flush_ga4_payload() is Err(_))

  let host = @analytics.AnalyticsHost::new(
    @analytics.MemoryAnalyticsDriver::new(),
  )
  let r_uid = host.dispatch_op("set_user_id", "{\"user_id\":\"usr-9\"}")
  assert_true(r_uid.contains("\"applied\":true"))

  let r_prop = host.dispatch_op(
    "set_user_property", "{\"name\":\"plan\",\"value\":\"pro\"}",
  )
  assert_true(r_prop.contains("\"applied\":true"))

  let r_def = host.dispatch_op(
    "set_default_param", "{\"key\":\"platform\",\"value\":\"ios\"}",
  )
  assert_true(r_def.contains("\"applied\":true"))

  let r_def_name = host.dispatch_op(
    "set_default_param", "{\"name\":\"channel\",\"value\":\"stable\"}",
  )
  assert_true(r_def_name.contains("\"applied\":true"))

  let r_ev = host.dispatch_op(
    "log_event", "{\"name\":\"checkout\",\"params\":{\"amount\":12.5,\"count\":2,\"vip\":true},\"items\":[{\"item_id\":\"i1\",\"item_name\":\"Widget\",\"price\":12.5,\"quantity\":2}]}",
  )
  assert_true(r_ev.contains("\"ok\":true"))

  let r_bad = host.dispatch_op("log_event", "{\"name\":\"firebase_illegal\"}")
  assert_true(r_bad.contains("\"ok\":false"))

  let r_screen = host.dispatch_op(
    "log_screen", "{\"screen_name\":\"Checkout\",\"screen_class\":\"CheckoutView\"}",
  )
  assert_true(r_screen.contains("\"ok\":true"))

  let r_flush = host.dispatch_op("flush_ga4_payload", "{}")
  assert_true(r_flush.contains("\"ok\":true"))
  assert_true(r_flush.contains("checkout"))
  assert_true(r_flush.contains("screen_view"))
  assert_true(r_flush.contains("channel"))
  assert_true(r_flush.contains("stable"))

  let r_consent = host.dispatch_op(
    "set_consent", "{\"analytics_storage\":\"denied\",\"ad_storage\":\"denied\"}",
  )
  assert_true(r_consent.contains("\"analytics_storage\":\"denied\""))

  let r_reset = host.dispatch_op("reset", "{}")
  assert_true(r_reset.contains("\"reset\":true"))

  let r_id = host.dispatch_op("app_instance_id", "{}")
  assert_true(r_id.contains("app-instance-2"))
}
