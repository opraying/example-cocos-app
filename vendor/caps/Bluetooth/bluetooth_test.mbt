///|
test "BleHost Central scan, filter, connect, read/write, and notify" {
  let drv = @bluetooth.MemoryBleDriver::new()
  let host = @bluetooth.BleHost::new(drv)
  assert_true(host.is_powered_on())

  let hr_svc = "0000180d-0000-1000-8000-00805f9b34fb"
  let hr_char = "00002a37-0000-1000-8000-00805f9b34fb"
  let ctrl_char = "00002a39-0000-1000-8000-00805f9b34fb"

  let sensor : @bluetooth.BlePeripheral = {
    id: "dev-hr-01",
    name: "Polar H10",
    rssi: -52,
    service_uuids: [hr_svc],
    connectable: true,
  }
  let beacon : @bluetooth.BlePeripheral = {
    id: "dev-beacon-01",
    name: "Eddystone",
    rssi: -70,
    service_uuids: ["0000feaa-0000-1000-8000-00805f9b34fb"],
    connectable: false,
  }
  drv.add_peripheral(sensor, [
    {
      uuid: hr_svc,
      characteristics: [
        {
          uuid: hr_char,
          properties: @bluetooth.BLE_PROP_READ | @bluetooth.BLE_PROP_NOTIFY,
          value: b"\x00\x48",
        },
        {
          uuid: ctrl_char,
          properties: @bluetooth.BLE_PROP_READ | @bluetooth.BLE_PROP_WRITE,
          value: b"\x00",
        },
      ],
    },
  ])
  drv.add_peripheral(beacon, [])

  // Filtered scan returns only Heart Rate peripheral
  let found : Array[String] = []
  assert_true(host.start_scan([hr_svc], fn(p) { found.push(p.id) }))
  assert_true(drv.is_scanning())
  assert_eq(found, ["dev-hr-01"])
  host.stop_scan()
  assert_false(drv.is_scanning())

  // Connecting to non-connectable beacon fails
  let mut beacon_err = ""
  host.connect("dev-beacon-01", fn(res) {
    match res {
      Err(e) => beacon_err = e
      Ok(_) => ()
    }
  })
  assert_true(beacon_err.contains("not connectable"))

  // Connect to HR sensor
  let mut connected_ok = false
  host.connect("dev-hr-01", fn(res) {
    match res {
      Ok(_) => connected_ok = true
      Err(_) => ()
    }
  })
  assert_true(connected_ok)
  assert_true(drv.is_connected("dev-hr-01"))

  // Read HR characteristic
  let mut read_bytes = b""
  host.read_characteristic("dev-hr-01", hr_svc, hr_char, fn(res) {
    match res {
      Ok(b) => read_bytes = b
      Err(_) => ()
    }
  })
  assert_eq(read_bytes, b"\x00\x48")

  // Write with response succeeds on ctrl_char; without response rejected by property bitmask
  let mut write_ok = false
  host.write_characteristic(
    "dev-hr-01",
    hr_svc,
    ctrl_char,
    b"\x01",
    @bluetooth.BleWriteMode::WithResponse,
    fn(res) {
      match res {
        Ok(_) => write_ok = true
        Err(_) => ()
      }
    },
  )
  assert_true(write_ok)

  let mut write_err = ""
  host.write_characteristic(
    "dev-hr-01",
    hr_svc,
    ctrl_char,
    b"\x02",
    @bluetooth.BleWriteMode::WithoutResponse,
    fn(res) {
      match res {
        Err(e) => write_err = e
        Ok(_) => ()
      }
    },
  )
  assert_true(write_err.contains("not permitted"))

  // Subscribe and receive simulated notifications
  let notifications : Array[Bytes] = []
  assert_true(
    host.subscribe_characteristic("dev-hr-01", hr_svc, hr_char, fn(v) {
      notifications.push(v)
    }),
  )
  assert_true(
    drv.notify_characteristic("dev-hr-01", hr_svc, hr_char, b"\x00\x50"),
  )
  assert_eq(notifications, [b"\x00\x50"])

  host.unsubscribe_characteristic("dev-hr-01", hr_svc, hr_char)
  assert_false(
    drv.notify_characteristic("dev-hr-01", hr_svc, hr_char, b"\x00\x55"),
  )
  assert_eq(notifications.length(), 1)

  host.disconnect("dev-hr-01")
  assert_false(drv.is_connected("dev-hr-01"))
}

///|
test "BleHost Peripheral advertising and powered-off handling" {
  let drv = @bluetooth.MemoryBleDriver::new()
  let host = @bluetooth.BleHost::new(drv)
  let svc : @bluetooth.BleServiceSpec = {
    uuid: "12345678-1234-1234-1234-123456789abc",
    characteristics: [
      {
        uuid: "87654321-4321-4321-4321-cba987654321",
        properties: @bluetooth.BLE_PROP_READ |
        @bluetooth.BLE_PROP_WRITE_WITHOUT_RESPONSE,
        value: b"app",
      },
    ],
  }
  assert_true(host.start_advertising("CapsPeripheral", [svc]))
  assert_true(drv.is_advertising())
  assert_eq(drv.advertised_name(), "CapsPeripheral")
  assert_eq(drv.advertised_services().length(), 1)

  host.stop_advertising()
  assert_false(drv.is_advertising())

  drv.set_powered_on(false)
  assert_false(host.is_powered_on())
  assert_false(host.start_scan([], fn(_) { () }))
  assert_false(host.start_advertising("CapsPeripheral", [svc]))
}
