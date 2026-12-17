///|
test "honest default trait implementations return Unsupported or Err" {
  let host = @photos.PhotosHost::new(@photos.UnsupportedPhotosDriver::new())
  assert_eq(host.access_status(), Unsupported)
  assert_eq(host.request_access(read_write=true), Unsupported)
  assert_eq(host.request_access(read_write=false), Unsupported)
  assert_true(host.manage_limited_library() is Err(_))
  assert_true(host.list_assets() is Err(_))
  assert_true(host.asset_count() is Err(_))
  assert_true(host.read_thumbnail_png("a1") is Err(_))
  assert_true(host.export_original("a1", "/tmp/out.jpg") is Err(_))
  assert_true(host.list_albums() is Err(_))
  assert_true(host.create_album("Trips") is Err(_))
  assert_true(host.add_to_album("alb1", ["a1"]) is Err(_))
  assert_true(host.delete_assets(["a1"]) is Err(_))
  assert_true(
    host.save_to_library("/tmp/photo.png", @photos.SaveTargetCollection::Photos)
    is Err(_),
  )
  let sub_id = host.on_library_changed(fn() { () })
  assert_eq(sub_id, -1)
  assert_false(host.off_library_changed(sub_id))
}

///|
test "wire name round-trips for enums" {
  for
    kind in [
      @photos.MediaAssetKind::Photo,
      @photos.MediaAssetKind::Video,
      @photos.MediaAssetKind::Audio,
      @photos.MediaAssetKind::All,
    ] {
    assert_eq(
      @photos.MediaAssetKind::from_wire_name(kind.wire_name()),
      Some(kind),
    )
  }
  assert_eq(@photos.MediaAssetKind::from_wire_name("unknown"), None)

  for
    status in [
      @photos.PhotoAccessStatus::NotDetermined,
      @photos.PhotoAccessStatus::Authorized,
      @photos.PhotoAccessStatus::Limited,
      @photos.PhotoAccessStatus::Denied,
      @photos.PhotoAccessStatus::Restricted,
      @photos.PhotoAccessStatus::Unsupported,
    ] {
    assert_eq(
      @photos.PhotoAccessStatus::from_wire_name(status.wire_name()),
      Some(status),
    )
  }
  assert_true(@photos.PhotoAccessStatus::Authorized.can_read())
  assert_true(@photos.PhotoAccessStatus::Limited.can_read())
  assert_false(@photos.PhotoAccessStatus::NotDetermined.can_read())
  assert_false(@photos.PhotoAccessStatus::Denied.can_read())
  assert_false(@photos.PhotoAccessStatus::Restricted.can_read())
  assert_false(@photos.PhotoAccessStatus::Unsupported.can_read())

  for
    coll in [
      @photos.SaveTargetCollection::Photos,
      @photos.SaveTargetCollection::Videos,
      @photos.SaveTargetCollection::Downloads,
      @photos.SaveTargetCollection::Music,
      @photos.SaveTargetCollection::Pictures,
    ] {
    assert_eq(
      @photos.SaveTargetCollection::from_wire_name(coll.wire_name()),
      Some(coll),
    )
  }
  assert_eq(@photos.SaveTargetCollection::from_wire_name("invalid"), None)
}

///|
test "access transitions and manage_limited_library" {
  let drv = @photos.MemoryPhotosDriver::new(status=NotDetermined)
  let host = @photos.PhotosHost::new(drv)
  assert_eq(host.access_status(), NotDetermined)
  assert_true(host.list_assets() is Err(_))
  assert_true(host.manage_limited_library() is Err(_))

  // Requesting access transitions NotDetermined -> Authorized by default.
  assert_eq(host.request_access(read_write=true), Authorized)
  assert_eq(host.access_status(), Authorized)
  assert_true(host.manage_limited_library() is Err(_))

  // Switch to Limited and verify picker invocation + change event.
  let mut notifications = 0
  let sub = host.on_library_changed(fn() { notifications += 1 })
  assert_true(sub > 0)
  drv.set_request_access_result(Some(Limited))
  assert_eq(host.request_access(read_write=true), Limited)
  assert_eq(host.manage_limited_library(), Ok(()))
  assert_eq(drv.limited_picker_calls(), 1)
  assert_eq(notifications, 1)

  // Denied blocks reads and writes.
  drv.set_access_status(Denied)
  assert_true(host.list_assets() is Err(_))
  assert_true(host.create_album("Blocked") is Err(_))
  assert_true(host.off_library_changed(sub))
  assert_false(host.off_library_changed(sub))
}

///|
test "listing, filtering, pagination, screenshots, thumbnails, and exports" {
  let drv = @photos.MemoryPhotosDriver::new()
  let p1 = @photos.PhotoAsset::new(
    "p1",
    Photo,
    "IMG_0001.HEIC",
    width=4032,
    height=3024,
    created_at_ms=1700000001000L,
    is_favorite=true,
    mime_type="image/heic",
  )
  let p2 = @photos.PhotoAsset::new(
    "p2",
    Photo,
    "Screenshot_1.png",
    width=1170,
    height=2532,
    created_at_ms=1700000002000L,
    is_screenshot=true,
    mime_type="image/png",
  )
  let v1 = @photos.PhotoAsset::new(
    "v1",
    Video,
    "MOV_0003.MP4",
    width=1920,
    height=1080,
    duration_sec=12.5,
    created_at_ms=1700000003000L,
    mime_type="video/mp4",
  )
  let a1 = @photos.PhotoAsset::new(
    "a1",
    Audio,
    "memo.m4a",
    duration_sec=4.25,
    created_at_ms=1700000004000L,
    mime_type="audio/mp4",
  )
  let custom_thumb = Bytes::from_array([
    b'\x89', b'\x50', b'\x4e', b'\x47', b'\x0d', b'\x0a', b'\x1a', b'\x0a',
  ])
  drv.seed_asset(p1, thumbnail_png=Some(custom_thumb))
  drv.seed_asset(p2)
  drv.seed_asset(v1)
  drv.seed_asset(a1)
  drv.seed_album(
    @photos.PhotoAlbum::new("smart-fav", "Favorites", is_smart_album=true),
    asset_ids=["p1", "v1"],
  )

  let host = @photos.PhotosHost::new(drv)
  assert_eq(host.asset_count(), Ok(4))
  assert_eq(host.asset_count(kind=Photo), Ok(2))
  assert_eq(host.asset_count(kind=Video), Ok(1))
  assert_eq(host.asset_count(kind=Audio), Ok(1))
  assert_eq(host.asset_count(album_id=Some("smart-fav")), Ok(2))
  assert_true(host.asset_count(album_id=Some("missing")) is Err(_))

  // Screenshot exclusion + pagination
  let non_screenshots = host.list_assets(kind=Photo, include_screenshots=false)
  assert_eq(non_screenshots, Ok([p1]))
  let page = host.list_assets(kind=All, offset=1, limit=2)
  assert_eq(page, Ok([p2, v1]))
  assert_eq(host.list_assets(offset=10, limit=5), Ok([]))
  assert_true(host.list_assets(offset=-1) is Err(_))
  assert_true(host.list_assets(limit=-1) is Err(_))

  // Thumbnails
  assert_eq(host.read_thumbnail_png("p1", max_size=128), Ok(custom_thumb))
  let default_thumb = host.read_thumbnail_png("p2", max_size=64)
  match default_thumb {
    Ok(bytes) => {
      assert_eq(bytes.length(), 73)
      assert_eq(bytes[0], b'\x89')
      assert_eq(bytes[1], b'\x50')
      assert_eq(bytes[2], b'\x4e')
      assert_eq(bytes[3], b'\x47')
    }
    Err(e) => fail("unexpected thumbnail error: \{e}")
  }
  assert_true(host.read_thumbnail_png("p1", max_size=0) is Err(_))
  assert_true(host.read_thumbnail_png("missing") is Err(_))

  // Export original
  assert_eq(
    host.export_original("v1", "/tmp/exported.mp4"),
    Ok("/tmp/exported.mp4"),
  )
  assert_eq(drv.exported_originals(), [("v1", "/tmp/exported.mp4")])
  assert_true(host.export_original("v1", "  ") is Err(_))
  assert_true(host.export_original("missing", "/tmp/x") is Err(_))
}

///|
test "albums, save_to_library, deletion, and library change listeners" {
  let drv = @photos.MemoryPhotosDriver::new()
  drv.seed_asset(
    @photos.PhotoAsset::new("p1", Photo, "a.jpg", mime_type="image/jpeg"),
  )
  drv.seed_album(
    @photos.PhotoAlbum::new("smart-recents", "Recents", is_smart_album=true),
  )
  let host = @photos.PhotosHost::new(drv)

  let mut events = 0
  let sub = host.on_library_changed(fn() { events += 1 })

  // Create user album & add assets (deduped)
  let album = match host.create_album("  Vacation 2026  ") {
    Ok(a) => a
    Err(e) => fail("create_album failed: \{e}")
  }
  assert_eq(album.title, "Vacation 2026")
  assert_false(album.is_smart_album)
  assert_eq(events, 1)

  assert_eq(host.add_to_album(album.id, ["p1", "p1"]), Ok(()))
  assert_eq(events, 2)
  // Duplicate add should not fire a spurious change notification
  assert_eq(host.add_to_album(album.id, ["p1"]), Ok(()))
  assert_eq(events, 2)
  // Smart album rejects manual additions
  assert_true(host.add_to_album("smart-recents", ["p1"]) is Err(_))
  // Unknown asset rejects addition
  assert_true(host.add_to_album(album.id, ["unknown"]) is Err(_))

  // Save to library into a named album (creates or reuses album)
  let saved_id = match
    host.save_to_library(
      "/var/tmp/capture.mp4",
      @photos.SaveTargetCollection::Videos,
      album_name=Some("Vacation 2026"),
      mime_type=Some("video/mp4"),
    ) {
    Ok(id) => id
    Err(e) => fail("save_to_library failed: \{e}")
  }
  assert_eq(events, 3)
  assert_eq(drv.saved_records().length(), 1)
  assert_eq(drv.saved_records()[0].asset_id, saved_id)
  assert_eq(host.asset_count(album_id=Some(album.id)), Ok(2))

  // Albums reflect live asset counts after deletion
  assert_eq(host.delete_assets(["p1", "does-not-exist"]), Ok(1))
  assert_eq(events, 4)
  assert_eq(host.asset_count(album_id=Some(album.id)), Ok(1))

  let albums = match host.list_albums() {
    Ok(arr) => arr
    Err(e) => fail("list_albums failed: \{e}")
  }
  assert_eq(albums.length(), 2)
  assert_eq(albums[1].asset_count, 1)

  assert_true(host.off_library_changed(sub))
  assert_eq(host.delete_assets([saved_id]), Ok(1))
  // Unsubscribed listener no longer fires
  assert_eq(events, 4)
}

///|
test "PhotosHost::dispatch_op JSON RPC round-trip and error handling" {
  let drv = @photos.MemoryPhotosDriver::new(status=NotDetermined)
  drv.seed_asset(
    @photos.PhotoAsset::new(
      "a1",
      Photo,
      "hero.png",
      width=800,
      height=600,
      mime_type="image/png",
    ),
  )
  let host = @photos.PhotosHost::new(drv)

  let st1 = host.dispatch_op("access_status", "{}")
  assert_true(st1.contains("\"ok\":true"))
  assert_true(st1.contains("\"status\":\"not_determined\""))

  let req = host.dispatch_op("requestAccess", "{\"read_write\":true}")
  assert_true(req.contains("\"ok\":true"))
  assert_true(req.contains("\"status\":\"authorized\""))

  let cnt = host.dispatch_op("asset_count", "{\"kind\":\"photo\"}")
  assert_true(cnt.contains("\"ok\":true"))
  assert_true(cnt.contains("\"count\":1"))

  let listed = host.dispatch_op(
    "list_assets", "{\"kind\":\"all\",\"offset\":0,\"limit\":10}",
  )
  assert_true(listed.contains("\"filename\":\"hero.png\""))

  let created = host.dispatch_op("create_album", "{\"title\":\"Shots\"}")
  assert_true(created.contains("\"ok\":true"))
  assert_true(created.contains("\"title\":\"Shots\""))

  let added = host.dispatch_op(
    "add_to_album", "{\"album_id\":\"album-1\",\"asset_ids\":[\"a1\"]}",
  )
  assert_true(added.contains("\"ok\":true"))

  let albums = host.dispatch_op("list_albums", "")
  assert_true(albums.contains("\"asset_count\":1"))

  let thumb = host.dispatch_op(
    "read_thumbnail_png", "{\"asset_id\":\"a1\",\"max_size\":128}",
  )
  assert_true(thumb.contains("\"ok\":true"))
  assert_true(thumb.contains("\"png_base64\":"))

  let exported = host.dispatch_op(
    "export_original", "{\"asset_id\":\"a1\",\"dest_path\":\"/tmp/hero.png\"}",
  )
  assert_true(exported.contains("\"path\":\"/tmp/hero.png\""))

  let saved = host.dispatch_op(
    "save_to_library", "{\"src_path\":\"/tmp/new.png\",\"collection\":\"pictures\",\"album_name\":\"Shots\"}",
  )
  assert_true(saved.contains("\"ok\":true"))
  assert_true(saved.contains("\"asset_id\":"))

  // Omitted collection defaults to Photos (matching guest/core PhotosSaveToLibraryPayload)
  let saved_default = host.dispatch_op(
    "save_to_library", "{\"src_path\":\"/tmp/default.png\"}",
  )
  assert_true(saved_default.contains("\"ok\":true"))

  let deleted = host.dispatch_op("delete_assets", "{\"asset_ids\":[\"a1\"]}")
  assert_true(deleted.contains("\"deleted\":1"))

  // Error responses
  assert_true(host.dispatch_op("unknown_op", "{}").contains("\"ok\":false"))
  assert_true(
    host.dispatch_op("access_status", "not-json").contains("\"ok\":false"),
  )
  assert_true(
    host
    .dispatch_op(
      "save_to_library", "{\"src_path\":\"a\",\"collection\":\"bogus\"}",
    )
    .contains("\"ok\":false"),
  )
}
