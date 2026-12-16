///|
test "dom hub configures UNORM twins of sRGB preferred formats" {
  // HDB1 colours are sRGB-encoded already (like Canvas 2D); an *-srgb
  // canvas format would encode them twice and wash the frame out.
  assert_true(dom_hub_surface_format(BGRA8UnormSrgb) is BGRA8Unorm)
  assert_true(dom_hub_surface_format(RGBA8UnormSrgb) is RGBA8Unorm)
  assert_true(dom_hub_surface_format(BGRA8Unorm) is BGRA8Unorm)
}

///|
test "dom hub reports WebGPU unavailable without navigator.gpu" {
  // Node test runner: no navigator.gpu, so apps stay on Canvas 2D.
  assert_false(webgpu_dom_available())
  let errors : Array[String] = []
  let ready = Ref(false)
  WebGpuDomHub::request(fn(_) { ready.val = true }, fn(e) { errors.push(e) })
  assert_false(ready.val)
}
