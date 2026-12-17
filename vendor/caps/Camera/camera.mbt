///|
/// Portable camera preview, photo capture, QR/barcode scanning, and photo picker
/// contracts (`caps/camera`, `supported_targets = "native+js"`).

///|
#derive(Eq, Debug)
pub(all) enum CameraFacing {
  Front
  Back
  External
}

///|
#derive(Eq, Debug)
pub(all) struct CameraConfig {
  facing : CameraFacing
  width : Int32
  height : Int32
  torch : Bool
}

///|
pub fn CameraConfig::default() -> CameraConfig {
  { facing: Back, width: 1280, height: 720, torch: false, }
}

///|
#derive(Eq, Debug)
pub(all) struct CapturedPhoto {
  width : Int32
  height : Int32
  mime_type : String
  bytes : Bytes
  path : String?
}

///|
#derive(Eq, Debug)
pub(all) struct BarcodeResult {
  format : String
  value : String
}

///|
#derive(Eq, Debug)
pub(all) struct PickedMedia {
  path : String
  mime_type : String
  width : Int32
  height : Int32
}

///|
pub(open) trait CameraDriver {
  fn is_supported(Self) -> Bool
  fn create_preview(Self, Int32, CameraConfig) -> Result[Int32, String]
  fn destroy_preview(Self, Int32) -> Unit
  fn take_photo(Self, Int32) -> Result[CapturedPhoto, String]
  fn scan_barcodes(Self, Int32) -> Array[BarcodeResult]
  fn pick_photos(Self, Int32) -> Array[PickedMedia]
}

///|
pub struct MemoryCameraDriver {
  priv supported : Bool
  priv mut next_handle : Int32
  priv previews : Map[Int32, CameraConfig]
  priv queued_barcodes : Array[BarcodeResult]
  priv queued_picks : Array[PickedMedia]
}

///|
pub fn MemoryCameraDriver::new(supported~ : Bool = true) -> MemoryCameraDriver {
  {
    supported,
    next_handle: 1,
    previews: Map([]),
    queued_barcodes: [],
    queued_picks: [],
  }
}

///|
pub fn MemoryCameraDriver::queue_barcode(
  self : MemoryCameraDriver,
  format : String,
  value : String,
) -> Unit {
  self.queued_barcodes.push({ format, value, })
}

///|
pub fn MemoryCameraDriver::queue_pick(
  self : MemoryCameraDriver,
  media : PickedMedia,
) -> Unit {
  self.queued_picks.push(media)
}

///|
pub impl CameraDriver for MemoryCameraDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl CameraDriver for MemoryCameraDriver with fn create_preview(
  self,
  _node_id,
  cfg,
) {
  if !self.supported {
    return Err("camera unsupported")
  }
  let h = self.next_handle
  self.next_handle += 1
  self.previews.set(h, cfg)
  Ok(h)
}

///|
pub impl CameraDriver for MemoryCameraDriver with fn destroy_preview(
  self,
  handle,
) {
  ignore(self.previews.remove(handle))
}

///|
pub impl CameraDriver for MemoryCameraDriver with fn take_photo(self, handle) {
  match self.previews.get(handle) {
    Some(cfg) =>
      Ok({
        width: cfg.width,
        height: cfg.height,
        mime_type: "image/jpeg",
        bytes: b"\xff\xd8\xff\xe0",
        path: Some("/mem/photo_\{handle}.jpg"),
      })
    None => Err("unknown camera preview handle \{handle}")
  }
}

///|
pub impl CameraDriver for MemoryCameraDriver with fn scan_barcodes(self, handle) {
  if !self.previews.contains(handle) {
    return []
  }
  let out = self.queued_barcodes.copy()
  self.queued_barcodes.clear()
  out
}

///|
pub impl CameraDriver for MemoryCameraDriver with fn pick_photos(
  self,
  max_count,
) {
  let limit = if max_count <= 0 { 1 } else { max_count }
  let out : Array[PickedMedia] = []
  while out.length() < limit && self.queued_picks.length() > 0 {
    out.push(self.queued_picks.remove(0))
  }
  out
}

///|
pub struct CameraHost {
  priv driver : &CameraDriver
  priv node_handles : Map[Int32, Int32]
}

///|
pub fn[D : CameraDriver] CameraHost::new(driver : D) -> CameraHost {
  { driver, node_handles: Map([]), }
}

///|
pub fn CameraHost::new_dyn(driver : &CameraDriver) -> CameraHost {
  { driver, node_handles: Map([]), }
}

///|
pub fn CameraHost::is_supported(self : CameraHost) -> Bool {
  self.driver.is_supported()
}

///|
pub fn CameraHost::open_preview(
  self : CameraHost,
  node_id : Int32,
  cfg~ : CameraConfig = CameraConfig::default(),
) -> Result[Int32, String] {
  match self.driver.create_preview(node_id, cfg) {
    Ok(h) => {
      self.node_handles.set(node_id, h)
      Ok(h)
    }
    Err(e) => Err(e)
  }
}

///|
pub fn CameraHost::close_preview(self : CameraHost, node_id : Int32) -> Unit {
  match self.node_handles.get(node_id) {
    Some(h) => {
      self.driver.destroy_preview(h)
      ignore(self.node_handles.remove(node_id))
    }
    None => ()
  }
}

///|
pub fn CameraHost::take_photo(
  self : CameraHost,
  node_id : Int32,
) -> Result[CapturedPhoto, String] {
  match self.node_handles.get(node_id) {
    Some(h) => self.driver.take_photo(h)
    None => Err("no preview for node \{node_id}")
  }
}

///|
pub fn CameraHost::scan_barcodes(
  self : CameraHost,
  node_id : Int32,
) -> Array[BarcodeResult] {
  match self.node_handles.get(node_id) {
    Some(h) => self.driver.scan_barcodes(h)
    None => []
  }
}

///|
pub fn CameraHost::pick_photos(
  self : CameraHost,
  max_count~ : Int32 = 1,
) -> Array[PickedMedia] {
  self.driver.pick_photos(max_count)
}
