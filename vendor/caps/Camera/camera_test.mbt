///|
test "CameraHost preview, capture, barcode scan, and photo picker" {
  let drv = @camera.MemoryCameraDriver::new()
  drv.queue_barcode("qr", "https://example.com/pair")
  drv.queue_pick({
    path: "/tmp/img1.png",
    mime_type: "image/png",
    width: 640,
    height: 480,
  })
  let host = @camera.CameraHost::new(drv)
  assert_eq(host.is_supported(), true)
  assert_true(host.open_preview(42) is Ok(_))
  match host.take_photo(42) {
    Ok(photo) => assert_eq(photo.mime_type, "image/jpeg")
    Err(e) => fail(e)
  }
  assert_eq(host.scan_barcodes(42), [
    { format: "qr", value: "https://example.com/pair", },
  ])
  assert_eq(host.pick_photos(max_count=2).length(), 1)
  host.close_preview(42)
}
