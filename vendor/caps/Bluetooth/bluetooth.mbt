///|
/// Portable Bluetooth Low Energy (BLE) Central + Peripheral capability contract
/// (`supported_targets = "native+js"`, zero C stubs).
///
/// Maps to `CoreBluetooth` (`CBCentralManager` / `CBPeripheralManager`) on Apple,
/// `android.bluetooth.le` / `BluetoothGatt` / `BluetoothGattServer` on Android,
/// `Windows.Devices.Bluetooth` on Windows, BlueZ D-Bus on Linux, and Web Bluetooth.

///|
pub const BLE_PROP_BROADCAST : Int32 = 0x01

///|
pub const BLE_PROP_READ : Int32 = 0x02

///|
pub const BLE_PROP_WRITE_WITHOUT_RESPONSE : Int32 = 0x04

///|
pub const BLE_PROP_WRITE : Int32 = 0x08

///|
pub const BLE_PROP_NOTIFY : Int32 = 0x10

///|
pub const BLE_PROP_INDICATE : Int32 = 0x20

///|
#derive(Eq, Debug)
pub(all) enum BleWriteMode {
  WithResponse
  WithoutResponse
}

///|
#derive(Eq, Debug)
pub(all) struct BlePeripheral {
  id : String
  name : String
  rssi : Int32
  service_uuids : Array[String]
  connectable : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct BleCharacteristicSpec {
  uuid : String
  properties : Int32
  value : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct BleServiceSpec {
  uuid : String
  characteristics : Array[BleCharacteristicSpec]
}

///|
pub(open) trait BleDriver {
  fn is_powered_on(Self) -> Bool
  fn start_scan(Self, Array[String], (BlePeripheral) -> Unit) -> Bool
  fn stop_scan(Self) -> Unit
  fn connect(Self, String, (Result[Unit, String]) -> Unit) -> Unit
  fn disconnect(Self, String) -> Unit
  fn read_characteristic(
    Self,
    String,
    String,
    String,
    (Result[Bytes, String]) -> Unit,
  ) -> Unit
  fn write_characteristic(
    Self,
    String,
    String,
    String,
    Bytes,
    BleWriteMode,
    (Result[Unit, String]) -> Unit,
  ) -> Unit
  fn subscribe_characteristic(Self, String, String, String, (Bytes) -> Unit) -> Bool
  fn unsubscribe_characteristic(Self, String, String, String) -> Unit
  fn start_advertising(Self, String, Array[BleServiceSpec]) -> Bool
  fn stop_advertising(Self) -> Unit
}

///|
priv struct PeripheralRecord {
  info : BlePeripheral
  services : Array[BleServiceSpec]
}

///|
fn char_sub_key(
  peripheral_id : String,
  service_uuid : String,
  char_uuid : String,
) -> String {
  "\{peripheral_id}|\{service_uuid}|\{char_uuid}"
}

///|
fn matches_service_filter(
  peripheral : BlePeripheral,
  filter_uuids : Array[String],
) -> Bool {
  if filter_uuids.length() == 0 {
    return true
  }
  for want in filter_uuids {
    if peripheral.service_uuids.contains(want) {
      return true
    }
  }
  false
}

///|
pub struct MemoryBleDriver {
  priv mut powered_on : Bool
  priv mut scanning : Bool
  priv mut scan_filters : Array[String]
  priv mut scan_callback : ((BlePeripheral) -> Unit)?
  priv peripherals : Map[String, PeripheralRecord]
  priv peripheral_order : Array[String]
  priv connected : Map[String, Bool]
  priv subscribers : Map[String, Array[(Bytes) -> Unit]]
  priv mut advertising : Bool
  priv mut advertised_name : String
  priv mut advertised_services : Array[BleServiceSpec]
}

///|
pub fn MemoryBleDriver::new(powered_on~ : Bool = true) -> MemoryBleDriver {
  {
    powered_on,
    scanning: false,
    scan_filters: [],
    scan_callback: None,
    peripherals: Map([]),
    peripheral_order: [],
    connected: Map([]),
    subscribers: Map([]),
    advertising: false,
    advertised_name: "",
    advertised_services: [],
  }
}

///|
pub fn MemoryBleDriver::set_powered_on(
  self : MemoryBleDriver,
  on : Bool,
) -> Unit {
  self.powered_on = on
  if !on {
    self.scanning = false
    self.scan_callback = None
    self.advertising = false
  }
}

///|
pub fn MemoryBleDriver::add_peripheral(
  self : MemoryBleDriver,
  peripheral : BlePeripheral,
  services : Array[BleServiceSpec],
) -> Unit {
  if !self.peripherals.contains(peripheral.id) {
    self.peripheral_order.push(peripheral.id)
  }
  self.peripherals.set(peripheral.id, { info: peripheral, services, })
  if self.scanning {
    match self.scan_callback {
      Some(cb) =>
        if matches_service_filter(peripheral, self.scan_filters) {
          cb(peripheral)
        }
      None => ()
    }
  }
}

///|
pub fn MemoryBleDriver::is_scanning(self : MemoryBleDriver) -> Bool {
  self.scanning
}

///|
pub fn MemoryBleDriver::is_connected(
  self : MemoryBleDriver,
  peripheral_id : String,
) -> Bool {
  self.connected.get(peripheral_id).unwrap_or(false)
}

///|
pub fn MemoryBleDriver::is_advertising(self : MemoryBleDriver) -> Bool {
  self.advertising
}

///|
pub fn MemoryBleDriver::advertised_name(self : MemoryBleDriver) -> String {
  self.advertised_name
}

///|
pub fn MemoryBleDriver::advertised_services(
  self : MemoryBleDriver,
) -> Array[BleServiceSpec] {
  self.advertised_services.copy()
}

///|
fn MemoryBleDriver::find_characteristic_indices(
  self : MemoryBleDriver,
  peripheral_id : String,
  service_uuid : String,
  char_uuid : String,
) -> Result[(PeripheralRecord, Int32, Int32), String] {
  match self.peripherals.get(peripheral_id) {
    None => Err("unknown peripheral: \{peripheral_id}")
    Some(rec) => {
      for si = 0; si < rec.services.length(); si = si + 1 {
        let svc = rec.services[si]
        if svc.uuid == service_uuid {
          for ci = 0; ci < svc.characteristics.length(); ci = ci + 1 {
            if svc.characteristics[ci].uuid == char_uuid {
              return Ok((rec, si, ci))
            }
          }
          return Err("unknown characteristic: \{char_uuid}")
        }
      }
      Err("unknown service: \{service_uuid}")
    }
  }
}

///|
/// Simulates a remote peripheral sending a GATT notification/indication for a
/// characteristic, updating its cached value and notifying all subscribers.
pub fn MemoryBleDriver::notify_characteristic(
  self : MemoryBleDriver,
  peripheral_id : String,
  service_uuid : String,
  char_uuid : String,
  value : Bytes,
) -> Bool {
  match
    self.find_characteristic_indices(peripheral_id, service_uuid, char_uuid) {
    Err(_) => return false
    Ok((rec, si, ci)) => {
      let cur = rec.services[si].characteristics[ci]
      rec.services[si].characteristics[ci] = { ..cur, value, }
    }
  }
  let key = char_sub_key(peripheral_id, service_uuid, char_uuid)
  match self.subscribers.get(key) {
    Some(cbs) => {
      for cb in cbs {
        cb(value)
      }
      cbs.length() > 0
    }
    None => false
  }
}

///|
pub impl BleDriver for MemoryBleDriver with fn is_powered_on(self) {
  self.powered_on
}

///|
pub impl BleDriver for MemoryBleDriver with fn start_scan(
  self,
  service_uuids,
  on_peripheral,
) {
  if !self.powered_on {
    return false
  }
  self.scanning = true
  self.scan_filters = service_uuids.copy()
  self.scan_callback = Some(on_peripheral)
  for id in self.peripheral_order {
    match self.peripherals.get(id) {
      Some(rec) =>
        if matches_service_filter(rec.info, service_uuids) {
          on_peripheral(rec.info)
        }
      None => ()
    }
  }
  true
}

///|
pub impl BleDriver for MemoryBleDriver with fn stop_scan(self) {
  self.scanning = false
  self.scan_callback = None
}

///|
pub impl BleDriver for MemoryBleDriver with fn connect(
  self,
  peripheral_id,
  on_result,
) {
  if !self.powered_on {
    on_result(Err("bluetooth powered off"))
    return
  }
  match self.peripherals.get(peripheral_id) {
    None => on_result(Err("unknown peripheral: \{peripheral_id}"))
    Some(rec) =>
      if !rec.info.connectable {
        on_result(Err("peripheral not connectable: \{peripheral_id}"))
      } else {
        self.connected.set(peripheral_id, true)
        on_result(Ok(()))
      }
  }
}

///|
pub impl BleDriver for MemoryBleDriver with fn disconnect(self, peripheral_id) {
  self.connected.set(peripheral_id, false)
}

///|
pub impl BleDriver for MemoryBleDriver with fn read_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  on_result,
) {
  if !self.powered_on {
    on_result(Err("bluetooth powered off"))
    return
  }
  if !self.is_connected(peripheral_id) {
    on_result(Err("peripheral not connected: \{peripheral_id}"))
    return
  }
  match
    self.find_characteristic_indices(peripheral_id, service_uuid, char_uuid) {
    Err(e) => on_result(Err(e))
    Ok((rec, si, ci)) => {
      let ch = rec.services[si].characteristics[ci]
      if (ch.properties & BLE_PROP_READ) == 0 {
        on_result(Err("characteristic not readable: \{char_uuid}"))
      } else {
        on_result(Ok(ch.value))
      }
    }
  }
}

///|
pub impl BleDriver for MemoryBleDriver with fn write_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  value,
  mode,
  on_result,
) {
  if !self.powered_on {
    on_result(Err("bluetooth powered off"))
    return
  }
  if !self.is_connected(peripheral_id) {
    on_result(Err("peripheral not connected: \{peripheral_id}"))
    return
  }
  match
    self.find_characteristic_indices(peripheral_id, service_uuid, char_uuid) {
    Err(e) => on_result(Err(e))
    Ok((rec, si, ci)) => {
      let ch = rec.services[si].characteristics[ci]
      let required_flag = match mode {
        WithResponse => BLE_PROP_WRITE
        WithoutResponse => BLE_PROP_WRITE_WITHOUT_RESPONSE
      }
      if (ch.properties & required_flag) == 0 {
        on_result(Err("characteristic write mode not permitted: \{char_uuid}"))
      } else {
        rec.services[si].characteristics[ci] = { ..ch, value, }
        on_result(Ok(()))
      }
    }
  }
}

///|
pub impl BleDriver for MemoryBleDriver with fn subscribe_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  on_notify,
) {
  if !self.powered_on || !self.is_connected(peripheral_id) {
    return false
  }
  match
    self.find_characteristic_indices(peripheral_id, service_uuid, char_uuid) {
    Err(_) => return false
    Ok((rec, si, ci)) => {
      let ch = rec.services[si].characteristics[ci]
      if (ch.properties & (BLE_PROP_NOTIFY | BLE_PROP_INDICATE)) == 0 {
        return false
      }
    }
  }
  let key = char_sub_key(peripheral_id, service_uuid, char_uuid)
  match self.subscribers.get(key) {
    Some(list) => list.push(on_notify)
    None => self.subscribers.set(key, [on_notify])
  }
  true
}

///|
pub impl BleDriver for MemoryBleDriver with fn unsubscribe_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
) {
  let key = char_sub_key(peripheral_id, service_uuid, char_uuid)
  self.subscribers.remove(key)
}

///|
pub impl BleDriver for MemoryBleDriver with fn start_advertising(
  self,
  local_name,
  services,
) {
  if !self.powered_on {
    return false
  }
  self.advertising = true
  self.advertised_name = local_name
  self.advertised_services = services.copy()
  true
}

///|
pub impl BleDriver for MemoryBleDriver with fn stop_advertising(self) {
  self.advertising = false
}

///|
pub struct BleHost {
  priv driver : &BleDriver
}

///|
pub fn[D : BleDriver] BleHost::new(driver : D) -> BleHost {
  { driver, }
}

///|
pub fn BleHost::new_dyn(driver : &BleDriver) -> BleHost {
  { driver, }
}

///|
pub fn BleHost::is_powered_on(self : BleHost) -> Bool {
  self.driver.is_powered_on()
}

///|
pub fn BleHost::start_scan(
  self : BleHost,
  service_uuids : Array[String],
  on_peripheral : (BlePeripheral) -> Unit,
) -> Bool {
  self.driver.start_scan(service_uuids, on_peripheral)
}

///|
pub fn BleHost::stop_scan(self : BleHost) -> Unit {
  self.driver.stop_scan()
}

///|
pub fn BleHost::connect(
  self : BleHost,
  peripheral_id : String,
  on_result : (Result[Unit, String]) -> Unit,
) -> Unit {
  self.driver.connect(peripheral_id, on_result)
}

///|
pub fn BleHost::disconnect(self : BleHost, peripheral_id : String) -> Unit {
  self.driver.disconnect(peripheral_id)
}

///|
pub fn BleHost::read_characteristic(
  self : BleHost,
  peripheral_id : String,
  service_uuid : String,
  char_uuid : String,
  on_result : (Result[Bytes, String]) -> Unit,
) -> Unit {
  self.driver.read_characteristic(
    peripheral_id, service_uuid, char_uuid, on_result,
  )
}

///|
pub fn BleHost::write_characteristic(
  self : BleHost,
  peripheral_id : String,
  service_uuid : String,
  char_uuid : String,
  value : Bytes,
  mode : BleWriteMode,
  on_result : (Result[Unit, String]) -> Unit,
) -> Unit {
  self.driver.write_characteristic(
    peripheral_id, service_uuid, char_uuid, value, mode, on_result,
  )
}

///|
pub fn BleHost::subscribe_characteristic(
  self : BleHost,
  peripheral_id : String,
  service_uuid : String,
  char_uuid : String,
  on_notify : (Bytes) -> Unit,
) -> Bool {
  self.driver.subscribe_characteristic(
    peripheral_id, service_uuid, char_uuid, on_notify,
  )
}

///|
pub fn BleHost::unsubscribe_characteristic(
  self : BleHost,
  peripheral_id : String,
  service_uuid : String,
  char_uuid : String,
) -> Unit {
  self.driver.unsubscribe_characteristic(peripheral_id, service_uuid, char_uuid)
}

///|
pub fn BleHost::start_advertising(
  self : BleHost,
  local_name : String,
  services : Array[BleServiceSpec],
) -> Bool {
  self.driver.start_advertising(local_name, services)
}

///|
pub fn BleHost::stop_advertising(self : BleHost) -> Unit {
  self.driver.stop_advertising()
}
