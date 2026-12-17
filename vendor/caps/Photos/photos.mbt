///|
/// Cross-platform Photo Library & Media Gallery Saving capability
/// (`PHPhotoLibrary` / `MediaStore` / XDG Pictures / Windows Pictures /
/// Web File System & Share fallback, plus `MemoryPhotosDriver` for tests).
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Kind of media item stored in a device photo/media library.
#derive(Eq, Debug)
pub(all) enum MediaAssetKind {
  Photo
  Video
  Audio
  All
}

///|
/// Returns the canonical wire name for a `MediaAssetKind`.
pub fn MediaAssetKind::wire_name(self : MediaAssetKind) -> String {
  match self {
    Photo => "photo"
    Video => "video"
    Audio => "audio"
    All => "all"
  }
}

///|
/// Parses a `MediaAssetKind` from its wire name.
pub fn MediaAssetKind::from_wire_name(name : String) -> MediaAssetKind? {
  match name {
    "photo" => Some(Photo)
    "video" => Some(Video)
    "audio" => Some(Audio)
    "all" => Some(All)
    _ => None
  }
}

///|
/// Authorization state for accessing the device photo library.
#derive(Eq, Debug)
pub(all) enum PhotoAccessStatus {
  NotDetermined
  Authorized
  Limited
  Denied
  Restricted
  Unsupported
}

///|
/// Returns the canonical wire name for a `PhotoAccessStatus`.
pub fn PhotoAccessStatus::wire_name(self : PhotoAccessStatus) -> String {
  match self {
    NotDetermined => "not_determined"
    Authorized => "authorized"
    Limited => "limited"
    Denied => "denied"
    Restricted => "restricted"
    Unsupported => "unsupported"
  }
}

///|
/// Parses a `PhotoAccessStatus` from its wire name.
pub fn PhotoAccessStatus::from_wire_name(name : String) -> PhotoAccessStatus? {
  match name {
    "not_determined" => Some(NotDetermined)
    "authorized" => Some(Authorized)
    "limited" => Some(Limited)
    "denied" => Some(Denied)
    "restricted" => Some(Restricted)
    "unsupported" => Some(Unsupported)
    _ => None
  }
}

///|
/// Returns `true` when the authorization status allows reading assets.
pub fn PhotoAccessStatus::can_read(self : PhotoAccessStatus) -> Bool {
  match self {
    Authorized | Limited => true
    NotDetermined | Denied | Restricted | Unsupported => false
  }
}

///|
/// Metadata describing one asset in the device photo/media library.
#derive(Eq, Debug)
pub(all) struct PhotoAsset {
  id : String
  kind : MediaAssetKind
  filename : String
  width : Int32
  height : Int32
  duration_sec : Double
  created_at_ms : Int64
  is_favorite : Bool
  is_screenshot : Bool
  mime_type : String
}

///|
/// Constructs a `PhotoAsset` with sensible defaults for optional metadata.
pub fn PhotoAsset::new(
  id : String,
  kind : MediaAssetKind,
  filename : String,
  width~ : Int32 = 0,
  height~ : Int32 = 0,
  duration_sec~ : Double = 0.0,
  created_at_ms~ : Int64 = 0L,
  is_favorite~ : Bool = false,
  is_screenshot~ : Bool = false,
  mime_type~ : String = "application/octet-stream",
) -> PhotoAsset {
  {
    id,
    kind,
    filename,
    width,
    height,
    duration_sec,
    created_at_ms,
    is_favorite,
    is_screenshot,
    mime_type,
  }
}

///|
/// Metadata describing a user or smart album in the photo library.
#derive(Eq, Debug)
pub(all) struct PhotoAlbum {
  id : String
  title : String
  asset_count : Int32
  is_smart_album : Bool
}

///|
/// Constructs a `PhotoAlbum`.
pub fn PhotoAlbum::new(
  id : String,
  title : String,
  asset_count~ : Int32 = 0,
  is_smart_album~ : Bool = false,
) -> PhotoAlbum {
  { id, title, asset_count, is_smart_album, }
}

///|
/// Target system collection when saving a media file into the device library.
#derive(Eq, Debug)
pub(all) enum SaveTargetCollection {
  Photos
  Videos
  Downloads
  Music
  Pictures
}

///|
/// Returns the canonical wire name for a `SaveTargetCollection`.
pub fn SaveTargetCollection::wire_name(self : SaveTargetCollection) -> String {
  match self {
    Photos => "photos"
    Videos => "videos"
    Downloads => "downloads"
    Music => "music"
    Pictures => "pictures"
  }
}

///|
/// Parses a `SaveTargetCollection` from its wire name.
pub fn SaveTargetCollection::from_wire_name(
  name : String,
) -> SaveTargetCollection? {
  match name {
    "photos" => Some(Photos)
    "videos" => Some(Videos)
    "downloads" => Some(Downloads)
    "music" => Some(Music)
    "pictures" => Some(Pictures)
    _ => None
  }
}

// ============================================================================
// Driver trait & honest default implementations
// ============================================================================

///|
/// Platform backend contract for reading, organizing, and saving device photo
/// and media library assets.
///
/// Every method provides an honest unsupported default (`Unsupported`, `Err(...)`,
/// `-1`, or `false`) rather than faking success on platforms without a driver.
pub(open) trait PhotosDriver {
  fn access_status(Self) -> PhotoAccessStatus = _
  fn request_access(Self, Bool) -> PhotoAccessStatus = _
  fn manage_limited_library(Self) -> Result[Unit, String] = _
  fn list_assets(Self, MediaAssetKind, String?, Bool, Int32, Int32) -> Result[
    Array[PhotoAsset],
    String,
  ] = _
  fn asset_count(Self, MediaAssetKind, String?) -> Result[Int32, String] = _
  fn read_thumbnail_png(Self, String, Int32) -> Result[Bytes, String] = _
  fn export_original(Self, String, String) -> Result[String, String] = _
  fn list_albums(Self) -> Result[Array[PhotoAlbum], String] = _
  fn create_album(Self, String) -> Result[PhotoAlbum, String] = _
  fn add_to_album(Self, String, Array[String]) -> Result[Unit, String] = _
  fn delete_assets(Self, Array[String]) -> Result[Int32, String] = _
  fn save_to_library(Self, String, SaveTargetCollection, String?, String?) -> Result[
    String,
    String,
  ] = _
  fn on_library_changed(Self, () -> Unit) -> Int32 = _
  fn off_library_changed(Self, Int32) -> Bool = _
}

///|
impl PhotosDriver with fn access_status(_self) {
  PhotoAccessStatus::Unsupported
}

///|
impl PhotosDriver with fn request_access(_self, _read_write) {
  PhotoAccessStatus::Unsupported
}

///|
impl PhotosDriver with fn manage_limited_library(_self) {
  Err("limited photo library management unsupported on this platform")
}

///|
impl PhotosDriver with fn list_assets(
  _self,
  _kind,
  _album_id,
  _include_screenshots,
  _offset,
  _limit,
) {
  Err("photo library listing unsupported on this platform")
}

///|
impl PhotosDriver with fn asset_count(_self, _kind, _album_id) {
  Err("photo library asset count unsupported on this platform")
}

///|
impl PhotosDriver with fn read_thumbnail_png(_self, _asset_id, _max_size) {
  Err("photo thumbnail reading unsupported on this platform")
}

///|
impl PhotosDriver with fn export_original(_self, _asset_id, _dest_path) {
  Err("photo original export unsupported on this platform")
}

///|
impl PhotosDriver with fn list_albums(_self) {
  Err("photo album listing unsupported on this platform")
}

///|
impl PhotosDriver with fn create_album(_self, _title) {
  Err("photo album creation unsupported on this platform")
}

///|
impl PhotosDriver with fn add_to_album(_self, _album_id, _asset_ids) {
  Err("adding assets to photo album unsupported on this platform")
}

///|
impl PhotosDriver with fn delete_assets(_self, _asset_ids) {
  Err("deleting photo assets unsupported on this platform")
}

///|
impl PhotosDriver with fn save_to_library(
  _self,
  _src_path,
  _collection,
  _album_name,
  _mime_type,
) {
  Err("saving media to library unsupported on this platform")
}

///|
impl PhotosDriver with fn on_library_changed(_self, _cb) {
  -1
}

///|
impl PhotosDriver with fn off_library_changed(_self, _id) {
  false
}

///|
/// Zero-state `PhotosDriver` that relies exclusively on the honest unsupported
/// trait defaults. Useful as a fallback on platforms without photo library access.
pub struct UnsupportedPhotosDriver {}

///|
/// Creates an `UnsupportedPhotosDriver`.
pub fn UnsupportedPhotosDriver::new() -> UnsupportedPhotosDriver {
  UnsupportedPhotosDriver::{ }
}

///|
pub impl PhotosDriver for UnsupportedPhotosDriver

// ============================================================================
// Deterministic in-memory driver for headless tests
// ============================================================================

///|
/// Record of one `save_to_library` invocation captured by `MemoryPhotosDriver`.
#derive(Eq, Debug)
pub(all) struct SavedMediaRecord {
  asset_id : String
  src_path : String
  collection : SaveTargetCollection
  album_name : String?
  mime_type : String?
}

///|
priv struct MemoryAlbumEntry {
  id : String
  title : String
  is_smart_album : Bool
  asset_ids : Array[String]
}

///|
/// Valid minimal 1x1 transparent RGBA PNG (73 bytes) returned by
/// `MemoryPhotosDriver::read_thumbnail_png` when an asset has no custom thumbnail.
let default_1x1_png : Bytes = Bytes::from_array([
  b'\x89', b'\x50', b'\x4e', b'\x47', b'\x0d', b'\x0a', b'\x1a', b'\x0a', b'\x00',
  b'\x00', b'\x00', b'\x0d', b'\x49', b'\x48', b'\x44', b'\x52', b'\x00', b'\x00',
  b'\x00', b'\x01', b'\x00', b'\x00', b'\x00', b'\x01', b'\x08', b'\x06', b'\x00',
  b'\x00', b'\x00', b'\x1f', b'\x15', b'\xc4', b'\x89', b'\x00', b'\x00', b'\x00',
  b'\x10', b'\x49', b'\x44', b'\x41', b'\x54', b'\x78', b'\x01', b'\x01', b'\x05',
  b'\x00', b'\xfa', b'\xff', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
  b'\x05', b'\x00', b'\x01', b'\x64', b'\x78', b'\x95', b'\x38', b'\x00', b'\x00',
  b'\x00', b'\x00', b'\x49', b'\x45', b'\x4e', b'\x44', b'\xae', b'\x42', b'\x60',
  b'\x82',
])

///|
/// Deterministic in-memory `PhotosDriver` for headless tests and simulators.
pub struct MemoryPhotosDriver {
  priv mut status : PhotoAccessStatus
  priv mut request_result : PhotoAccessStatus?
  priv mut limited_picker_calls : Int32
  priv asset_order : Array[String]
  priv assets : Map[String, PhotoAsset]
  priv thumbnails : Map[String, Bytes]
  priv album_order : Array[String]
  priv albums : Map[String, MemoryAlbumEntry]
  priv exports : Array[(String, String)]
  priv saved : Array[SavedMediaRecord]
  priv mut next_album_num : Int32
  priv mut next_asset_num : Int32
  priv mut next_listener_id : Int32
  priv listeners : Map[Int32, () -> Unit]
  priv listener_order : Array[Int32]
}

///|
/// Creates a `MemoryPhotosDriver` with configurable initial `status`
/// (defaults to `Authorized`).
pub fn MemoryPhotosDriver::new(
  status~ : PhotoAccessStatus = Authorized,
) -> MemoryPhotosDriver {
  {
    status,
    request_result: None,
    limited_picker_calls: 0,
    asset_order: [],
    assets: Map([]),
    thumbnails: Map([]),
    album_order: [],
    albums: Map([]),
    exports: [],
    saved: [],
    next_album_num: 1,
    next_asset_num: 1,
    next_listener_id: 1,
    listeners: Map([]),
    listener_order: [],
  }
}

///|
/// Overrides the current authorization status.
pub fn MemoryPhotosDriver::set_access_status(
  self : MemoryPhotosDriver,
  status : PhotoAccessStatus,
) -> Unit {
  self.status = status
}

///|
/// Configures the status returned by the next `request_access` call.
/// Pass `None` to restore the default transition (`NotDetermined -> Authorized`).
pub fn MemoryPhotosDriver::set_request_access_result(
  self : MemoryPhotosDriver,
  result : PhotoAccessStatus?,
) -> Unit {
  self.request_result = result
}

///|
/// Returns how many times `manage_limited_library` succeeded.
pub fn MemoryPhotosDriver::limited_picker_calls(
  self : MemoryPhotosDriver,
) -> Int32 {
  self.limited_picker_calls
}

///|
/// Seeds or replaces an asset in the in-memory library.
pub fn MemoryPhotosDriver::seed_asset(
  self : MemoryPhotosDriver,
  asset : PhotoAsset,
  thumbnail_png~ : Bytes? = None,
) -> Unit {
  if !self.assets.contains(asset.id) {
    self.asset_order.push(asset.id)
  }
  self.assets.set(asset.id, asset)
  match thumbnail_png {
    Some(png) => self.thumbnails.set(asset.id, png)
    None => ()
  }
}

///|
/// Seeds or replaces an album in the in-memory library with optional member asset IDs.
pub fn MemoryPhotosDriver::seed_album(
  self : MemoryPhotosDriver,
  album : PhotoAlbum,
  asset_ids~ : Array[String] = [],
) -> Unit {
  if !self.albums.contains(album.id) {
    self.album_order.push(album.id)
  }
  let members : Array[String] = []
  for id in asset_ids {
    if !members.contains(id) {
      members.push(id)
    }
  }
  self.albums.set(album.id, {
    id: album.id,
    title: album.title,
    is_smart_album: album.is_smart_album,
    asset_ids: members,
  })
}

///|
/// Returns `(asset_id, dest_path)` pairs recorded by `export_original`.
pub fn MemoryPhotosDriver::exported_originals(
  self : MemoryPhotosDriver,
) -> Array[(String, String)] {
  self.exports.copy()
}

///|
/// Returns records of every `save_to_library` call.
pub fn MemoryPhotosDriver::saved_records(
  self : MemoryPhotosDriver,
) -> Array[SavedMediaRecord] {
  self.saved.copy()
}

///|
/// Manually fires all registered `on_library_changed` callbacks.
pub fn MemoryPhotosDriver::notify_library_changed(
  self : MemoryPhotosDriver,
) -> Unit {
  let ids = self.listener_order.copy()
  for id in ids {
    match self.listeners.get(id) {
      Some(cb) => cb()
      None => ()
    }
  }
}

///|
fn MemoryPhotosDriver::require_read_access(
  self : MemoryPhotosDriver,
) -> Result[Unit, String] {
  if self.status.can_read() {
    Ok(())
  } else {
    Err("photo library access not granted: \{self.status.wire_name()}")
  }
}

///|
fn MemoryPhotosDriver::require_write_access(
  self : MemoryPhotosDriver,
) -> Result[Unit, String] {
  match self.status {
    Authorized | Limited => Ok(())
    other => Err("photo library write access not granted: \{other.wire_name()}")
  }
}

///|
fn matches_kind(asset : PhotoAsset, kind : MediaAssetKind) -> Bool {
  match kind {
    All => true
    _ => asset.kind == kind
  }
}

///|
fn MemoryPhotosDriver::filtered_assets(
  self : MemoryPhotosDriver,
  kind : MediaAssetKind,
  album_id : String?,
  include_screenshots : Bool,
) -> Result[Array[PhotoAsset], String] {
  let ids : Array[String] = match album_id {
    None => self.asset_order
    Some(aid) =>
      match self.albums.get(aid) {
        Some(entry) => entry.asset_ids
        None => return Err("unknown photo album: \{aid}")
      }
  }
  let out : Array[PhotoAsset] = []
  for id in ids {
    match self.assets.get(id) {
      Some(asset) =>
        if matches_kind(asset, kind) &&
          (include_screenshots || !asset.is_screenshot) {
          out.push(asset)
        }
      None => ()
    }
  }
  Ok(out)
}

///|
fn basename_from_path(path : String) -> String {
  let mut last_sep = -1
  let n = path.length()
  for i in 0..<n {
    let ch = path[i]
    if ch == '/' || ch == '\\' {
      last_sep = i
    }
  }
  if last_sep >= 0 && last_sep + 1 < n {
    let sb = StringBuilder()
    for i in (last_sep + 1)..<n {
      sb.write_char(path[i].unsafe_to_char())
    }
    sb.to_string()
  } else {
    path
  }
}

///|
fn infer_kind_and_mime(
  collection : SaveTargetCollection,
  mime_type : String?,
) -> (MediaAssetKind, String) {
  match mime_type {
    Some(m) => {
      let kind = if m.has_prefix("video/") {
        MediaAssetKind::Video
      } else if m.has_prefix("audio/") {
        MediaAssetKind::Audio
      } else {
        MediaAssetKind::Photo
      }
      (kind, m)
    }
    None =>
      match collection {
        Photos | Pictures => (MediaAssetKind::Photo, "image/png")
        Videos => (MediaAssetKind::Video, "video/mp4")
        Music => (MediaAssetKind::Audio, "audio/mpeg")
        Downloads => (MediaAssetKind::Photo, "application/octet-stream")
      }
  }
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn access_status(self) {
  self.status
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn request_access(
  self,
  _read_write,
) {
  match self.request_result {
    Some(next) => {
      self.status = next
      next
    }
    None =>
      match self.status {
        NotDetermined => {
          self.status = Authorized
          Authorized
        }
        current => current
      }
  }
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn manage_limited_library(
  self,
) {
  match self.status {
    Limited => {
      self.limited_picker_calls += 1
      self.notify_library_changed()
      Ok(())
    }
    other =>
      Err(
        "manage_limited_library requires Limited access status, got \{other.wire_name()}",
      )
  }
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn list_assets(
  self,
  kind,
  album_id,
  include_screenshots,
  offset,
  limit,
) {
  match self.require_read_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if offset < 0 {
    return Err("offset must be non-negative")
  }
  if limit < 0 {
    return Err("limit must be non-negative")
  }
  let all = match self.filtered_assets(kind, album_id, include_screenshots) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  let n = all.length()
  if offset >= n || limit == 0 {
    return Ok([])
  }
  let end = if offset.to_int64() + limit.to_int64() > n.to_int64() {
    n
  } else {
    offset + limit
  }
  let page : Array[PhotoAsset] = []
  for i in offset..<end {
    page.push(all[i])
  }
  Ok(page)
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn asset_count(
  self,
  kind,
  album_id,
) {
  match self.require_read_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.filtered_assets(kind, album_id, true) {
    Ok(arr) => Ok(arr.length())
    Err(e) => Err(e)
  }
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn read_thumbnail_png(
  self,
  asset_id,
  max_size,
) {
  match self.require_read_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if max_size <= 0 {
    return Err("max_size must be positive")
  }
  if !self.assets.contains(asset_id) {
    return Err("unknown photo asset: \{asset_id}")
  }
  match self.thumbnails.get(asset_id) {
    Some(png) => Ok(png)
    None => Ok(default_1x1_png)
  }
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn export_original(
  self,
  asset_id,
  dest_path,
) {
  match self.require_read_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if dest_path.trim().to_owned() == "" {
    return Err("dest_path must not be empty")
  }
  if !self.assets.contains(asset_id) {
    return Err("unknown photo asset: \{asset_id}")
  }
  self.exports.push((asset_id, dest_path))
  Ok(dest_path)
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn list_albums(self) {
  match self.require_read_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let out : Array[PhotoAlbum] = []
  for id in self.album_order {
    match self.albums.get(id) {
      Some(entry) => {
        let mut live_count = 0
        for aid in entry.asset_ids {
          if self.assets.contains(aid) {
            live_count += 1
          }
        }
        out.push({
          id: entry.id,
          title: entry.title,
          asset_count: live_count,
          is_smart_album: entry.is_smart_album,
        })
      }
      None => ()
    }
  }
  Ok(out)
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn create_album(self, title) {
  match self.require_write_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let trimmed = title.trim().to_owned()
  if trimmed == "" {
    return Err("album title must not be empty")
  }
  let id = "album-\{self.next_album_num}"
  self.next_album_num += 1
  self.album_order.push(id)
  self.albums.set(id, {
    id,
    title: trimmed,
    is_smart_album: false,
    asset_ids: [],
  })
  self.notify_library_changed()
  Ok({ id, title: trimmed, asset_count: 0, is_smart_album: false, })
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn add_to_album(
  self,
  album_id,
  asset_ids,
) {
  match self.require_write_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let entry = match self.albums.get(album_id) {
    Some(e) => e
    None => return Err("unknown photo album: \{album_id}")
  }
  if entry.is_smart_album {
    return Err("cannot manually add assets to smart album: \{album_id}")
  }
  for aid in asset_ids {
    if !self.assets.contains(aid) {
      return Err("unknown photo asset: \{aid}")
    }
  }
  let mut changed = false
  for aid in asset_ids {
    if !entry.asset_ids.contains(aid) {
      entry.asset_ids.push(aid)
      changed = true
    }
  }
  if changed {
    self.notify_library_changed()
  }
  Ok(())
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn delete_assets(
  self,
  asset_ids,
) {
  match self.require_write_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut deleted = 0
  for aid in asset_ids {
    if self.assets.contains(aid) {
      self.assets.remove(aid)
      self.thumbnails.remove(aid)
      // Remove from asset_order
      let mut i = 0
      while i < self.asset_order.length() {
        if self.asset_order[i] == aid {
          ignore(self.asset_order.remove(i))
        } else {
          i += 1
        }
      }
      // Remove from every album's membership list
      for album_id in self.album_order {
        match self.albums.get(album_id) {
          Some(entry) => {
            let mut j = 0
            while j < entry.asset_ids.length() {
              if entry.asset_ids[j] == aid {
                ignore(entry.asset_ids.remove(j))
              } else {
                j += 1
              }
            }
          }
          None => ()
        }
      }
      deleted += 1
    }
  }
  if deleted > 0 {
    self.notify_library_changed()
  }
  Ok(deleted)
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn save_to_library(
  self,
  src_path,
  collection,
  album_name,
  mime_type,
) {
  match self.require_write_access() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let trimmed = src_path.trim().to_owned()
  if trimmed == "" {
    return Err("src_path must not be empty")
  }
  let asset_id = "saved-\{self.next_asset_num}"
  self.next_asset_num += 1
  let (kind, resolved_mime) = infer_kind_and_mime(collection, mime_type)
  let filename = basename_from_path(trimmed)
  let asset : PhotoAsset = {
    id: asset_id,
    kind,
    filename,
    width: if kind == Photo || kind == Video {
      1
    } else {
      0
    },
    height: if kind == Photo || kind == Video {
      1
    } else {
      0
    },
    duration_sec: 0.0,
    created_at_ms: 0L,
    is_favorite: false,
    is_screenshot: false,
    mime_type: resolved_mime,
  }
  self.asset_order.push(asset_id)
  self.assets.set(asset_id, asset)
  match album_name {
    Some(name) => {
      let clean_name = name.trim().to_owned()
      if clean_name != "" {
        let mut target_album_id : String? = None
        for aid in self.album_order {
          match self.albums.get(aid) {
            Some(entry) =>
              if entry.title == clean_name && !entry.is_smart_album {
                target_album_id = Some(aid)
              }
            None => ()
          }
        }
        let aid = match target_album_id {
          Some(existing) => existing
          None => {
            let new_id = "album-\{self.next_album_num}"
            self.next_album_num += 1
            self.album_order.push(new_id)
            self.albums.set(new_id, {
              id: new_id,
              title: clean_name,
              is_smart_album: false,
              asset_ids: [],
            })
            new_id
          }
        }
        match self.albums.get(aid) {
          Some(entry) => entry.asset_ids.push(asset_id)
          None => ()
        }
      }
    }
    None => ()
  }
  self.saved.push({
    asset_id,
    src_path: trimmed,
    collection,
    album_name,
    mime_type,
  })
  self.notify_library_changed()
  Ok(asset_id)
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn on_library_changed(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.listeners.set(id, cb)
  self.listener_order.push(id)
  id
}

///|
pub impl PhotosDriver for MemoryPhotosDriver with fn off_library_changed(
  self,
  id,
) {
  if !self.listeners.contains(id) {
    return false
  }
  self.listeners.remove(id)
  let mut i = 0
  while i < self.listener_order.length() {
    if self.listener_order[i] == id {
      ignore(self.listener_order.remove(i))
    } else {
      i += 1
    }
  }
  true
}

// ============================================================================
// Typed host facade & JSON RPC dispatcher
// ============================================================================

///|
/// High-level Photo Library host wrapping any `&PhotosDriver`.
pub struct PhotosHost(&PhotosDriver)

///|
/// Creates a `PhotosHost` from a concrete `PhotosDriver`.
pub fn[D : PhotosDriver] PhotosHost::new(driver : D) -> PhotosHost {
  PhotosHost(driver)
}

///|
/// Creates a `PhotosHost` from a trait object `&PhotosDriver`.
pub fn PhotosHost::new_dyn(driver : &PhotosDriver) -> PhotosHost {
  PhotosHost(driver)
}

///|
/// Returns the current photo library authorization status.
pub fn PhotosHost::access_status(self : PhotosHost) -> PhotoAccessStatus {
  self.0.access_status()
}

///|
/// Requests photo library access (`read_write = true` requests read+write,
/// `false` requests add-only / read-only according to platform semantics).
pub fn PhotosHost::request_access(
  self : PhotosHost,
  read_write~ : Bool = true,
) -> PhotoAccessStatus {
  self.0.request_access(read_write)
}

///|
/// Opens the platform limited-library selection UI when access is `Limited`.
pub fn PhotosHost::manage_limited_library(
  self : PhotosHost,
) -> Result[Unit, String] {
  self.0.manage_limited_library()
}

///|
/// Lists assets filtered by `kind`, optional `album_id`, `include_screenshots`,
/// and pagination (`offset`, `limit`).
pub fn PhotosHost::list_assets(
  self : PhotosHost,
  kind~ : MediaAssetKind = All,
  album_id~ : String? = None,
  include_screenshots~ : Bool = true,
  offset~ : Int32 = 0,
  limit~ : Int32 = 100,
) -> Result[Array[PhotoAsset], String] {
  self.0.list_assets(kind, album_id, include_screenshots, offset, limit)
}

///|
/// Returns the total count of assets matching `kind` and optional `album_id`.
pub fn PhotosHost::asset_count(
  self : PhotosHost,
  kind~ : MediaAssetKind = All,
  album_id~ : String? = None,
) -> Result[Int32, String] {
  self.0.asset_count(kind, album_id)
}

///|
/// Reads a PNG thumbnail for `asset_id` bounded by `max_size` pixels.
pub fn PhotosHost::read_thumbnail_png(
  self : PhotosHost,
  asset_id : String,
  max_size~ : Int32 = 256,
) -> Result[Bytes, String] {
  self.0.read_thumbnail_png(asset_id, max_size)
}

///|
/// Exports the original asset file to `dest_path` and returns the written path.
pub fn PhotosHost::export_original(
  self : PhotosHost,
  asset_id : String,
  dest_path : String,
) -> Result[String, String] {
  self.0.export_original(asset_id, dest_path)
}

///|
/// Lists available user and smart albums.
pub fn PhotosHost::list_albums(
  self : PhotosHost,
) -> Result[Array[PhotoAlbum], String] {
  self.0.list_albums()
}

///|
/// Creates a new user album with `title`.
pub fn PhotosHost::create_album(
  self : PhotosHost,
  title : String,
) -> Result[PhotoAlbum, String] {
  self.0.create_album(title)
}

///|
/// Adds `asset_ids` to the album identified by `album_id`.
pub fn PhotosHost::add_to_album(
  self : PhotosHost,
  album_id : String,
  asset_ids : Array[String],
) -> Result[Unit, String] {
  self.0.add_to_album(album_id, asset_ids)
}

///|
/// Deletes assets matching `asset_ids` and returns the number deleted.
pub fn PhotosHost::delete_assets(
  self : PhotosHost,
  asset_ids : Array[String],
) -> Result[Int32, String] {
  self.0.delete_assets(asset_ids)
}

///|
/// Saves a media file at `src_path` into `collection`, optionally placing it in
/// `album_name` with an explicit `mime_type`, returning the new asset ID.
pub fn PhotosHost::save_to_library(
  self : PhotosHost,
  src_path : String,
  collection : SaveTargetCollection,
  album_name~ : String? = None,
  mime_type~ : String? = None,
) -> Result[String, String] {
  self.0.save_to_library(src_path, collection, album_name, mime_type)
}

///|
/// Registers a callback invoked when the photo library changes.
/// Returns a positive subscription ID on success, or `-1` if unsupported.
pub fn PhotosHost::on_library_changed(
  self : PhotosHost,
  cb : () -> Unit,
) -> Int32 {
  self.0.on_library_changed(cb)
}

///|
/// Unregisters a previously registered library change listener.
pub fn PhotosHost::off_library_changed(self : PhotosHost, id : Int32) -> Bool {
  self.0.off_library_changed(id)
}

// ============================================================================
// JSON encoding / decoding helpers for `dispatch_op`
// ============================================================================

///|
const PHOTOS_B64 : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

///|
fn photos_b64_encode(data : Bytes) -> String {
  let sb = StringBuilder()
  let n = data.length()
  let mut i = 0
  while i < n {
    let b0 = data[i].to_int()
    let b1 = if i + 1 < n { data[i + 1].to_int() } else { 0 }
    let b2 = if i + 2 < n { data[i + 2].to_int() } else { 0 }
    let v = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(PHOTOS_B64[(v >> 18) & 63].unsafe_to_char())
    sb.write_char(PHOTOS_B64[(v >> 12) & 63].unsafe_to_char())
    sb.write_char(
      if i + 1 < n {
        PHOTOS_B64[(v >> 6) & 63].unsafe_to_char()
      } else {
        '='
      },
    )
    sb.write_char(
      if i + 2 < n {
        PHOTOS_B64[v & 63].unsafe_to_char()
      } else {
        '='
      },
    )
    i += 3
  }
  sb.to_string()
}

///|
fn photos_ok_json(fields : Array[(String, Json)]) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(true))
  for kv in fields {
    m.set(kv.0, kv.1)
  }
  Json::object(m).stringify()
}

///|
fn photos_err_json(msg : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("error", Json::string(msg))
  Json::object(m).stringify()
}

///|
fn photos_parse_payload_obj(
  payload_json : String,
) -> Result[Map[String, Json], String] {
  let trimmed = payload_json.trim().to_owned()
  if trimmed == "" {
    return Ok(Map([]))
  }
  let parsed = @json.parse(trimmed) catch {
    err => return Err("invalid json: \{err}")
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("payload must be a JSON object")
  }
}

///|
fn photos_asset_json(a : PhotoAsset) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("id", Json::string(a.id))
  m.set("kind", Json::string(a.kind.wire_name()))
  m.set("filename", Json::string(a.filename))
  m.set("width", Json::number(a.width.to_double()))
  m.set("height", Json::number(a.height.to_double()))
  m.set("duration_sec", Json::number(a.duration_sec))
  m.set("created_at_ms", Json::number(a.created_at_ms.to_double()))
  m.set("is_favorite", Json::boolean(a.is_favorite))
  m.set("is_screenshot", Json::boolean(a.is_screenshot))
  m.set("mime_type", Json::string(a.mime_type))
  Json::object(m)
}

///|
fn photos_album_json(a : PhotoAlbum) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("id", Json::string(a.id))
  m.set("title", Json::string(a.title))
  m.set("asset_count", Json::number(a.asset_count.to_double()))
  m.set("is_smart_album", Json::boolean(a.is_smart_album))
  Json::object(m)
}

///|
fn photos_opt_str(
  m : Map[String, Json],
  key : String,
) -> Result[String?, String] {
  match m.get(key) {
    None | Some(Null) => Ok(None)
    Some(String(s)) => Ok(Some(s))
    _ => Err("field '\{key}' must be a string or null")
  }
}

///|
fn photos_req_str(
  m : Map[String, Json],
  key : String,
) -> Result[String, String] {
  match m.get(key) {
    Some(String(s)) => Ok(s)
    _ => Err("missing string field '\{key}'")
  }
}

///|
fn photos_opt_bool(
  m : Map[String, Json],
  key : String,
  default : Bool,
) -> Result[Bool, String] {
  match m.get(key) {
    None | Some(Null) => Ok(default)
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("field '\{key}' must be a boolean")
  }
}

///|
fn photos_opt_int32(
  m : Map[String, Json],
  key : String,
  default : Int32,
) -> Result[Int32, String] {
  match m.get(key) {
    None | Some(Null) => Ok(default)
    Some(Number(n, ..)) => Ok(n.to_int())
    _ => Err("field '\{key}' must be a number")
  }
}

///|
fn photos_req_str_array(
  m : Map[String, Json],
  key : String,
) -> Result[Array[String], String] {
  match m.get(key) {
    Some(Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => return Err("field '\{key}' must be an array of strings")
        }
      }
      Ok(out)
    }
    _ => Err("missing string array field '\{key}'")
  }
}

///|
fn photos_parse_kind(m : Map[String, Json]) -> Result[MediaAssetKind, String] {
  match m.get("kind") {
    None | Some(Null) => Ok(MediaAssetKind::All)
    Some(String(s)) =>
      match MediaAssetKind::from_wire_name(s) {
        Some(k) => Ok(k)
        None => Err("unknown media asset kind: \{s}")
      }
    _ => Err("field 'kind' must be a string")
  }
}

///|
/// Dispatches a JSON photo library RPC operation `(op, payload_json)` and
/// returns a structured JSON response (`{"ok":true,...}` or `{"ok":false,"error":...}`).
///
/// Supported ops: `access_status`, `request_access`, `manage_limited_library`,
/// `list_assets`, `asset_count`, `read_thumbnail_png`, `export_original`,
/// `list_albums`, `create_album`, `add_to_album`, `delete_assets`,
/// `save_to_library` (plus camelCase aliases).
pub fn PhotosHost::dispatch_op(
  self : PhotosHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match photos_parse_payload_obj(payload_json) {
    Ok(m) => m
    Err(msg) => return photos_err_json(msg)
  }
  match op {
    "access_status" | "accessStatus" =>
      photos_ok_json([
        ("status", Json::string(self.access_status().wire_name())),
      ])
    "request_access" | "requestAccess" => {
      let read_write = match photos_opt_bool(obj, "read_write", true) {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let st = self.request_access(read_write~)
      photos_ok_json([("status", Json::string(st.wire_name()))])
    }
    "manage_limited_library" | "manageLimitedLibrary" =>
      match self.manage_limited_library() {
        Ok(_) => photos_ok_json([])
        Err(msg) => photos_err_json(msg)
      }
    "list_assets" | "listAssets" => {
      let kind = match photos_parse_kind(obj) {
        Ok(k) => k
        Err(msg) => return photos_err_json(msg)
      }
      let album_id = match photos_opt_str(obj, "album_id") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let include_screenshots = match
        photos_opt_bool(obj, "include_screenshots", true) {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let offset = match photos_opt_int32(obj, "offset", 0) {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let limit = match photos_opt_int32(obj, "limit", 100) {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      match
        self.list_assets(
          kind~,
          album_id~,
          include_screenshots~,
          offset~,
          limit~,
        ) {
        Ok(assets) =>
          photos_ok_json([
            ("assets", Json::array(assets.map(photos_asset_json))),
          ])
        Err(msg) => photos_err_json(msg)
      }
    }
    "asset_count" | "assetCount" => {
      let kind = match photos_parse_kind(obj) {
        Ok(k) => k
        Err(msg) => return photos_err_json(msg)
      }
      let album_id = match photos_opt_str(obj, "album_id") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      match self.asset_count(kind~, album_id~) {
        Ok(count) =>
          photos_ok_json([("count", Json::number(count.to_double()))])
        Err(msg) => photos_err_json(msg)
      }
    }
    "read_thumbnail_png" | "readThumbnailPng" => {
      let asset_id = match photos_req_str(obj, "asset_id") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let max_size = match photos_opt_int32(obj, "max_size", 256) {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      match self.read_thumbnail_png(asset_id, max_size~) {
        Ok(png) =>
          photos_ok_json([
            ("byte_length", Json::number(png.length().to_double())),
            ("png_base64", Json::string(photos_b64_encode(png))),
          ])
        Err(msg) => photos_err_json(msg)
      }
    }
    "export_original" | "exportOriginal" => {
      let asset_id = match photos_req_str(obj, "asset_id") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let dest_path = match photos_req_str(obj, "dest_path") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      match self.export_original(asset_id, dest_path) {
        Ok(path) => photos_ok_json([("path", Json::string(path))])
        Err(msg) => photos_err_json(msg)
      }
    }
    "list_albums" | "listAlbums" =>
      match self.list_albums() {
        Ok(albums) =>
          photos_ok_json([
            ("albums", Json::array(albums.map(photos_album_json))),
          ])
        Err(msg) => photos_err_json(msg)
      }
    "create_album" | "createAlbum" => {
      let title = match photos_req_str(obj, "title") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      match self.create_album(title) {
        Ok(album) => photos_ok_json([("album", photos_album_json(album))])
        Err(msg) => photos_err_json(msg)
      }
    }
    "add_to_album" | "addToAlbum" => {
      let album_id = match photos_req_str(obj, "album_id") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let asset_ids = match photos_req_str_array(obj, "asset_ids") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      match self.add_to_album(album_id, asset_ids) {
        Ok(_) => photos_ok_json([])
        Err(msg) => photos_err_json(msg)
      }
    }
    "delete_assets" | "deleteAssets" => {
      let asset_ids = match photos_req_str_array(obj, "asset_ids") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      match self.delete_assets(asset_ids) {
        Ok(deleted) =>
          photos_ok_json([("deleted", Json::number(deleted.to_double()))])
        Err(msg) => photos_err_json(msg)
      }
    }
    "save_to_library" | "saveToLibrary" => {
      let src_path = match photos_req_str(obj, "src_path") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let collection = match photos_opt_str(obj, "collection") {
        Ok(None) => SaveTargetCollection::Photos
        Ok(Some(coll_str)) =>
          match SaveTargetCollection::from_wire_name(coll_str) {
            Some(c) => c
            None =>
              return photos_err_json(
                "unknown save target collection: \{coll_str}",
              )
          }
        Err(msg) => return photos_err_json(msg)
      }
      let album_name = match photos_opt_str(obj, "album_name") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      let mime_type = match photos_opt_str(obj, "mime_type") {
        Ok(v) => v
        Err(msg) => return photos_err_json(msg)
      }
      match
        self.save_to_library(src_path, collection, album_name~, mime_type~) {
        Ok(asset_id) => photos_ok_json([("asset_id", Json::string(asset_id))])
        Err(msg) => photos_err_json(msg)
      }
    }
    other => photos_err_json("unknown photos op: \{other}")
  }
}
