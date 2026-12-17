///|
test "ShareHost validates paths and invokes ShareDriver" {
  let drv = @share.MemoryShareDriver::new()
  let host = @share.ShareHost::new(drv)
  let bad = host.share(@share.ShareContent::new(files=["../secret.txt"]))
  assert_true(bad is @share.ShareResult::Failed(_))

  let empty = host.share(@share.ShareContent::new())
  assert_true(empty is @share.ShareResult::Failed(_))

  let ok = host.share(
    @share.ShareContent::new(
      title=Some("Report"),
      url=Some("https://example.com"),
    ),
  )
  assert_eq(ok, @share.ShareResult::Completed(Some("mem.share")))
  assert_eq(drv.recorded().length(), 1)
}
