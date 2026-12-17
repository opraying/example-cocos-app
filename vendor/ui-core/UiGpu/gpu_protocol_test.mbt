///|
test "UiGpu protocol helpers parse formats, compute drawable pixel sizes, and format JSON" {
  assert_eq(@UiGpu.parse_gpu_pixel_format("bgra8unorm"), Bgra8Unorm)
  assert_eq(@UiGpu.parse_gpu_pixel_format("BGRA8UNORM-SRGB"), Bgra8UnormSrgb)
  assert_eq(@UiGpu.parse_gpu_pixel_format("rgba8unorm"), Rgba8Unorm)
  assert_eq(@UiGpu.parse_gpu_pixel_format("rgba8unorm-srgb"), Rgba8UnormSrgb)
  assert_eq(@UiGpu.parse_gpu_pixel_format("unknown"), Bgra8Unorm)
  assert_eq(@UiGpu.gpu_pixel_format_name(Rgba8Unorm), "rgba8unorm")

  assert_eq(
    @UiGpu.gpu_effective_size(240.0, 160.0, 100.0, 80.0),
    (240.0, 160.0),
  )
  assert_eq(@UiGpu.gpu_effective_size(0.0, 0.0, 100.0, 80.0), (100.0, 80.0))
  assert_eq(@UiGpu.gpu_pixel_size(240.0, 160.0, 2.0), (480, 320))
  assert_eq(@UiGpu.gpu_pixel_size(0.0, 160.0, 2.0), (0, 0))

  let info = @UiGpu.gpu_surface_info_json(
    "appkit-metal",
    7,
    240.0,
    160.0,
    480,
    320,
    2.0,
    Bgra8Unorm,
    true,
    3,
    2,
  )
  assert_true(info.contains("\"backend\":\"appkit-metal\""))
  assert_true(info.contains("\"pixelWidth\":480"))
  assert_true(info.contains("\"pixelHeight\":320"))
  assert_true(info.contains("\"format\":\"bgra8unorm\""))
  assert_true(info.contains("\"hasDevice\":true"))

  let pinfo = @UiGpu.gpu_plugin_info_json("testing-gpu", 1, true)
  assert_true(pinfo.contains("\"view\":\"gpu\""))
  assert_true(pinfo.contains("\"nodes\":1"))
}
