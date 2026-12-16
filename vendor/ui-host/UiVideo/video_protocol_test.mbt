///|
test "UiVideo protocol helpers validate src, clamp volume/rate, and format JSON" {
  assert_eq(@UiVideo.parse_video_fit("COVER"), Cover)
  assert_eq(@UiVideo.parse_video_fit("fill"), Fill)
  assert_eq(@UiVideo.parse_video_fit("other"), Contain)
  assert_eq(@UiVideo.video_fit_name(Cover), "cover")
  assert_eq(@UiVideo.video_state_name(Playing), "playing")

  assert_eq(
    @UiVideo.validate_video_src(" https://example.com/a.mp4 "),
    Ok("https://example.com/a.mp4"),
  )
  assert_eq(@UiVideo.validate_video_src("/tmp/clip.mp4"), Ok("/tmp/clip.mp4"))
  assert_eq(
    @UiVideo.validate_video_src("file:///tmp/clip.mp4"),
    Ok("file:///tmp/clip.mp4"),
  )
  assert_eq(
    @UiVideo.validate_video_src("blob:https://example.com/1"),
    Ok("blob:https://example.com/1"),
  )
  assert_eq(
    @UiVideo.validate_video_src("data:video/mp4;base64,AA=="),
    Ok("data:video/mp4;base64,AA=="),
  )
  assert_true(@UiVideo.validate_video_src("") is Err(_))
  assert_true(@UiVideo.validate_video_src("javascript:alert(1)") is Err(_))
  assert_true(@UiVideo.validate_video_src("about:blank") is Err(_))

  assert_eq(@UiVideo.clamp_volume(-0.5), 0.0)
  assert_eq(@UiVideo.clamp_volume(1.5), 1.0)
  assert_eq(@UiVideo.clamp_volume(0.0 / 0.0), 0.0)
  assert_eq(@UiVideo.clamp_rate(0.1), 0.25)
  assert_eq(@UiVideo.clamp_rate(8.0), 4.0)
  assert_eq(@UiVideo.clamp_rate(0.0 / 0.0), 1.0)
  assert_eq(@UiVideo.sanitize_nonneg_time(0.0 / 0.0), 0.0)

  let info = @UiVideo.video_info_json(
    "appkit-avfoundation",
    3,
    "/tmp/demo.mp4",
    Ready,
    false,
    true,
    false,
    0.5,
    1.25,
    0.0,
    12.0,
    Cover,
    320.0,
    180.0,
  )
  assert_true(info.contains("\"backend\":\"appkit-avfoundation\""))
  assert_true(info.contains("\"state\":\"ready\""))
  assert_true(info.contains("\"fit\":\"cover\""))
  assert_true(info.contains("\"muted\":true"))

  let pinfo = @UiVideo.video_plugin_info_json("dom-video", 1)
  assert_true(pinfo.contains("\"view\":\"video\""))
  assert_true(pinfo.contains("\"nodes\":1"))
}
