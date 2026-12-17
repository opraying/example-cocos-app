///|
struct LegacyTwoMethodShareDriver {
  supported : Bool
}

///|
impl @share.ShareDriver for LegacyTwoMethodShareDriver with fn is_supported(
  self,
) {
  self.supported
}

///|
impl @share.ShareDriver for LegacyTwoMethodShareDriver with fn share(_self, _c) {
  @share.ShareResult::Completed(Some("legacy"))
}

///|
test "legacy 2-method ShareDriver compiles and returns honest defaults" {
  let drv : LegacyTwoMethodShareDriver = { supported: true, }
  let host = @share.ShareHost::new(drv)
  assert_true(host.is_supported())
  assert_eq(
    host.share(@share.ShareContent::new(text=Some("hi"))),
    @share.ShareResult::Completed(Some("legacy")),
  )
  assert_false(host.can_compose_mail())
  let mail_out = host.compose_mail(
    @share.MailComposeSpec::new(to=["a@example.com"], subject="Hello"),
  )
  assert_true(mail_out is @share.ComposeOutcome::Unavailable(_))

  assert_false(host.can_compose_message())
  let sms_out = host.compose_message(
    @share.MessageComposeSpec::new(recipients=["+15550001111"], body="Hey"),
  )
  assert_true(sms_out is @share.ComposeOutcome::Unavailable(_))

  let browser_res = host.open_in_app_browser(
    @share.InAppBrowserSpec::new("https://example.com"),
  )
  assert_true(browser_res is Err(_))
  assert_false(host.close_in_app_browser())
  assert_eq(host.drain_inbound_shares().length(), 0)
  assert_eq(host.on_inbound_share(fn(_item) { () }), -1)
  assert_false(host.off_inbound_share(1))
}

///|
test "RFC 3986 percent encoding, build_mailto_uri, and build_sms_uri" {
  assert_eq(@share.percent_encode_rfc3986("AZaz09-._~"), "AZaz09-._~")
  assert_eq(
    @share.percent_encode_rfc3986("Hello World & café!"),
    "Hello%20World%20%26%20caf%C3%A9%21",
  )

  let mail_spec = @share.MailComposeSpec::new(
    to=["alice@example.com", "bob+dev@example.com"],
    cc=["carol@example.com"],
    bcc=["dave@example.com"],
    subject="Q&A: 100% Ready?",
    body="Line 1\nLine 2 & café",
  )
  assert_eq(
    @share.build_mailto_uri(mail_spec),
    "mailto:alice@example.com,bob+dev@example.com?cc=carol@example.com&bcc=dave@example.com&subject=Q%26A%3A%20100%25%20Ready%3F&body=Line%201%0ALine%202%20%26%20caf%C3%A9",
  )

  let minimal_mail = @share.MailComposeSpec::new(to=["team@example.com"])
  assert_eq(@share.build_mailto_uri(minimal_mail), "mailto:team@example.com")

  let sms_spec = @share.MessageComposeSpec::new(
    recipients=["+15551234567", "+15559876543"],
    body="Meet @ 5:00? Yes & thanks!",
  )
  assert_eq(
    @share.build_sms_uri(sms_spec),
    "sms:+15551234567,+15559876543?body=Meet%20%40%205%3A00%3F%20Yes%20%26%20thanks%21",
  )

  let empty_body_sms = @share.MessageComposeSpec::new(recipients=[
    "+15551234567",
  ])
  assert_eq(@share.build_sms_uri(empty_body_sms), "sms:+15551234567")
}

///|
test "MemoryShareDriver and ShareHost mail, message, and in-app browser flows" {
  let drv = @share.MemoryShareDriver::new()
  let host = @share.ShareHost::new(drv)
  assert_true(host.can_compose_mail())
  assert_true(host.can_compose_message())

  // Attachment path validation
  let unsafe_mail = @share.MailComposeSpec::new(to=["sec@example.com"], attachments=[
    @share.MailAttachment::new("../etc/passwd", "text/plain", "passwd"),
  ])
  assert_true(
    host.compose_mail(unsafe_mail) is @share.ComposeOutcome::Failed(_),
  )
  assert_eq(drv.recorded_mails().length(), 0)

  let ok_mail = @share.MailComposeSpec::new(
    to=["hello@example.com"],
    subject="Report",
    body="<p>Hi</p>",
    is_html=true,
    attachments=[
      @share.MailAttachment::new(
        "/tmp/report.pdf", "application/pdf", "report.pdf",
      ),
    ],
  )
  assert_eq(host.compose_mail(ok_mail), @share.ComposeOutcome::Sent)
  assert_eq(drv.recorded_mails().length(), 1)

  drv.set_next_compose_outcome(@share.ComposeOutcome::SavedDraft)
  let ok_msg = @share.MessageComposeSpec::new(
    recipients=["+15551112222"],
    body="Ping",
  )
  assert_eq(host.compose_message(ok_msg), @share.ComposeOutcome::SavedDraft)
  assert_eq(drv.recorded_messages().length(), 1)

  // Unsupported toggle
  drv.set_mail_supported(false)
  assert_false(host.can_compose_mail())
  assert_true(
    host.compose_mail(ok_mail) is @share.ComposeOutcome::Unavailable(_),
  )

  // In-app browser URL validation + open/close lifecycle
  assert_true(
    host.open_in_app_browser(
      @share.InAppBrowserSpec::new("javascript:alert(1)"),
    )
    is Err(_),
  )
  assert_false(drv.is_browser_open())
  assert_false(host.close_in_app_browser())

  let browser_spec = @share.InAppBrowserSpec::new(
    "https://example.com/docs",
    bar_tint_hex=Some("#112233"),
    control_tint_hex=Some("#FFFFFF"),
    reader_mode=true,
    dismiss_style=@share.BrowserDismissStyle::Close,
  )
  assert_eq(host.open_in_app_browser(browser_spec), Ok(()))
  assert_true(drv.is_browser_open())
  assert_eq(drv.opened_browsers().length(), 1)
  assert_true(host.close_in_app_browser())
  assert_false(drv.is_browser_open())
  assert_false(host.close_in_app_browser())
}

///|
test "MemoryShareDriver inbound share listeners and drain queue" {
  let drv = @share.MemoryShareDriver::new()
  let host = @share.ShareHost::new(drv)
  let received : Array[@share.SharedInboundItem] = []
  let sub_id = host.on_inbound_share(fn(item) { received.push(item) })
  assert_true(sub_id > 0)

  let item1 = @share.SharedInboundItem::new(
    @share.InboundShareKind::Url,
    url=Some("https://example.com"),
    mime_type="text/uri-list",
    size_bytes=16L,
  )
  let item2 = @share.SharedInboundItem::new(
    @share.InboundShareKind::Image,
    file_path=Some("/var/mobile/photo.png"),
    mime_type="image/png",
    size_bytes=4096L,
  )
  drv.push_inbound_share(item1)
  assert_eq(received.length(), 1)
  assert_true(host.off_inbound_share(sub_id))
  assert_false(host.off_inbound_share(sub_id))

  drv.push_inbound_share(item2)
  // Listener was removed so only item1 was delivered live, while both are queued
  assert_eq(received.length(), 1)
  let drained = host.drain_inbound_shares()
  assert_eq(drained.length(), 2)
  assert_eq(drained[0], item1)
  assert_eq(drained[1], item2)
  // Second drain is empty
  assert_eq(host.drain_inbound_shares().length(), 0)
}

///|
test "ShareHost::dispatch_op handles compose, browser, inbound, URI, and errors" {
  let drv = @share.MemoryShareDriver::new()
  let host = @share.ShareHost::new(drv)

  let can_mail = host.dispatch_op("canComposeMail", "{}")
  assert_true(can_mail.contains("\"ok\":true"))
  assert_true(can_mail.contains("\"supported\":true"))

  let mail_res = host.dispatch_op(
    "composeMail", "{\"to\":[\"a@example.com\"],\"subject\":\"Hi\",\"body\":\"Hello\",\"isHtml\":false}",
  )
  assert_true(mail_res.contains("\"ok\":true"))
  assert_true(mail_res.contains("\"status\":\"sent\""))

  let msg_res = host.dispatch_op(
    "compose_message", "{\"recipients\":[\"+15550001\"],\"body\":\"Yo\"}",
  )
  assert_true(msg_res.contains("\"ok\":true"))
  assert_true(msg_res.contains("\"status\":\"sent\""))

  let open_res = host.dispatch_op(
    "openInAppBrowser", "{\"url\":\"https://example.com\",\"readerMode\":true,\"dismissStyle\":\"cancel\"}",
  )
  assert_true(open_res.contains("\"ok\":true"))

  let close_res = host.dispatch_op("close_in_app_browser", "{}")
  assert_true(close_res.contains("\"closed\":true"))

  drv.push_inbound_share(
    @share.SharedInboundItem::new(
      @share.InboundShareKind::Text,
      text=Some("shared note"),
      mime_type="text/plain",
      size_bytes=11L,
    ),
  )
  let drained = host.dispatch_op("drainInboundShares", "{}")
  assert_true(drained.contains("\"ok\":true"))
  assert_true(drained.contains("shared note"))

  let mailto = host.dispatch_op(
    "buildMailtoUri", "{\"to\":[\"u@example.com\"],\"subject\":\"Hi There\"}",
  )
  assert_true(mailto.contains("mailto:u@example.com?subject=Hi%20There"))

  let bad_op = host.dispatch_op("nonexistent_op", "{}")
  assert_true(bad_op.contains("\"ok\":false"))
  assert_true(bad_op.contains("unknown share op"))
}
