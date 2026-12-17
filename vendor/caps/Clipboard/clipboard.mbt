///|
/// Rich Clipboard capability (`Text`, `HTML`, `RGBA` images with 48 MiB guard,
/// `Files`, and privacy-safe `has_text`/`has_image` probes).

///|
pub const MAX_CLIPBOARD_IMAGE_BYTES : Int32 = 48 * 1024 * 1024

///|
#derive(Eq, Debug)
pub(all) struct ClipboardImageRgba {
  width : Int32
  height : Int32
  rgba : Bytes
}

///|
pub fn ClipboardImageRgba::new(
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Result[ClipboardImageRgba, String] {
  if width <= 0 || height <= 0 {
    return Err("clipboard image dimensions must be positive")
  }
  let needed = width.to_int64() * height.to_int64() * 4L
  if needed > MAX_CLIPBOARD_IMAGE_BYTES.to_int64() ||
    rgba.length() > MAX_CLIPBOARD_IMAGE_BYTES {
    return Err("clipboard image exceeds 48 MiB limit")
  }
  if rgba.length().to_int64() != needed {
    return Err("clipboard image RGBA buffer length mismatch")
  }
  Ok({ width, height, rgba, })
}

///|
#derive(Eq, Debug)
pub(all) struct ClipboardItem {
  text : String?
  html : String?
  image : ClipboardImageRgba?
  files : Array[String]
}

///|
pub fn ClipboardItem::empty() -> ClipboardItem {
  { text: None, html: None, image: None, files: [], }
}

///|
pub(open) trait ClipboardDriver {
  fn has_text(Self) -> Bool
  fn has_image(Self) -> Bool
  fn has_html(Self) -> Bool
  fn has_files(Self) -> Bool
  fn read_text(Self) -> String
  fn write_text(Self, String) -> Unit
  fn read_html(Self) -> String?
  fn write_item(Self, String, html~ : String?) -> Unit
  fn read_image_rgba(Self) -> ClipboardImageRgba?
  fn write_image_rgba(Self, ClipboardImageRgba) -> Result[Unit, String]
  fn read_files(Self) -> Array[String]
  fn write_files(Self, Array[String]) -> Unit
  fn write_concealed_text(Self, String) -> Bool = _
}

///|
impl ClipboardDriver with fn write_concealed_text(self, s) {
  self.write_text(s)
  true
}

///|
pub struct MemoryClipboardDriver {
  priv mut text : String?
  priv mut html : String?
  priv mut image : ClipboardImageRgba?
  priv mut files : Array[String]
  priv mut concealed : Bool
}

///|
pub fn MemoryClipboardDriver::new() -> MemoryClipboardDriver {
  { text: None, html: None, image: None, files: [], concealed: false, }
}

///|
pub fn MemoryClipboardDriver::last_concealed(
  self : MemoryClipboardDriver,
) -> Bool {
  self.concealed
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn has_text(self) {
  match self.text {
    Some(s) => s != ""
    None => false
  }
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn has_image(self) {
  !(self.image is None)
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn has_html(self) {
  match self.html {
    Some(s) => s != ""
    None => false
  }
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn has_files(self) {
  self.files.length() > 0
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn read_text(self) {
  self.text.unwrap_or("")
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn write_text(self, s) {
  self.text = Some(s)
  self.html = None
  self.image = None
  self.files = []
  self.concealed = false
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn write_concealed_text(
  self,
  s,
) {
  self.text = Some(s)
  self.html = None
  self.image = None
  self.files = []
  self.concealed = true
  true
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn read_html(self) {
  self.html
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn write_item(
  self,
  text,
  html~,
) {
  self.text = Some(text)
  self.html = html
  self.image = None
  self.files = []
  self.concealed = false
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn read_image_rgba(self) {
  self.image
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn write_image_rgba(
  self,
  img,
) {
  if img.rgba.length() > MAX_CLIPBOARD_IMAGE_BYTES {
    return Err("clipboard image exceeds 48 MiB limit")
  }
  self.text = None
  self.html = None
  self.image = Some(img)
  self.files = []
  self.concealed = false
  Ok(())
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn read_files(self) {
  self.files.copy()
}

///|
pub impl ClipboardDriver for MemoryClipboardDriver with fn write_files(
  self,
  paths,
) {
  self.text = None
  self.html = None
  self.image = None
  self.files = paths.copy()
  self.concealed = false
}

///|
pub struct ClipboardHost(&ClipboardDriver)

///|
pub fn[D : ClipboardDriver] ClipboardHost::new(driver : D) -> ClipboardHost {
  ClipboardHost(driver)
}

///|
pub fn ClipboardHost::new_dyn(driver : &ClipboardDriver) -> ClipboardHost {
  ClipboardHost(driver)
}

///|
pub fn ClipboardHost::has_text(self : ClipboardHost) -> Bool {
  self.0.has_text()
}

///|
pub fn ClipboardHost::has_image(self : ClipboardHost) -> Bool {
  self.0.has_image()
}

///|
pub fn ClipboardHost::has_html(self : ClipboardHost) -> Bool {
  self.0.has_html()
}

///|
pub fn ClipboardHost::has_files(self : ClipboardHost) -> Bool {
  self.0.has_files()
}

///|
pub fn ClipboardHost::read_text(self : ClipboardHost) -> String {
  self.0.read_text()
}

///|
pub fn ClipboardHost::write_text(self : ClipboardHost, s : String) -> Unit {
  self.0.write_text(s)
}

///|
pub fn ClipboardHost::write_concealed_text(
  self : ClipboardHost,
  s : String,
) -> Bool {
  self.0.write_concealed_text(s)
}

///|
pub fn ClipboardHost::read_html(self : ClipboardHost) -> String? {
  self.0.read_html()
}

///|
pub fn ClipboardHost::write_item(
  self : ClipboardHost,
  text : String,
  html~ : String? = None,
) -> Unit {
  self.0.write_item(text, html~)
}

///|
pub fn ClipboardHost::read_image_rgba(
  self : ClipboardHost,
) -> ClipboardImageRgba? {
  match self.0.read_image_rgba() {
    Some(img) if img.rgba.length() <= MAX_CLIPBOARD_IMAGE_BYTES => Some(img)
    _ => None
  }
}

///|
pub fn ClipboardHost::write_image_rgba(
  self : ClipboardHost,
  img : ClipboardImageRgba,
) -> Result[Unit, String] {
  self.0.write_image_rgba(img)
}

///|
pub fn ClipboardHost::read_files(self : ClipboardHost) -> Array[String] {
  self.0.read_files()
}

///|
pub fn ClipboardHost::write_files(
  self : ClipboardHost,
  paths : Array[String],
) -> Unit {
  self.0.write_files(paths)
}

///|
pub fn ClipboardHost::read_item(self : ClipboardHost) -> ClipboardItem {
  {
    text: if self.has_text() {
      Some(self.read_text())
    } else {
      None
    },
    html: self.read_html(),
    image: self.read_image_rgba(),
    files: self.read_files(),
  }
}
