///|
/// Real-GPU parity on Linux: the shared HDB1 parity scenes drawn by the Cairo
/// replay (`gtk_render_hdb1_to_rgba`, the `native` gpu backend) and by the
/// ui-host WebGPU renderer on wgpu-native (Vulkan; lavapipe in CI) with
/// `PangoCanvasText`. Skips when no WebGPU adapter is available.
test "Cairo vs WebGPU (Vulkan) parity scenes" {
  let gpu = @HostWebGPU.WebGpuOffscreen::new(
    text=@HostGtk.PangoCanvasText::new(),
  ) catch {
    e => {
      println("GTK_WEBGPU_PARITY: skipped (no WebGPU adapter: \{e})")
      return
    }
  }
  let lines : Array[String] = []
  for sc in @UiCanvasWebGPU.canvas_parity_scenes() {
    let (name, w, h, bytes) = sc
    guard @HostGtk.gtk_render_hdb1_to_rgba(w, h, bytes, scale=2.0)
      is Some((_, _, cairo)) else {
      fail("cairo replay failed for \{name}")
    }
    let wg = gpu.render_rgba(w, h, bytes, scale=2.0)
    assert_eq(wg.length(), cairo.length())
    let d = @UiCanvasWebGPU.rgba_diff(cairo, wg)
    lines.push("\{name}: psnr=\{d.psnr} mean=\{d.mean_abs} over32=\{d.over_32}")
    let (min_psnr, max_mean) = match name {
      // Both draw the same grayscale Pango run coverage.
      "text" => (50.0, 0.4)
      // Cairo's scaled-image filter differs from the GPU's bilinear sampler
      // (pre-existing; not text).
      "bitmap" => (25.0, 2.5)
      _ => (45.0, 0.5)
    }
    if d.psnr < min_psnr || d.mean_abs > max_mean {
      fail("\{name} diverges from Cairo: \{lines.join("; ")}")
    }
  }
  println("GTK_WEBGPU_PARITY: \{gpu.label()} \{lines.join("; ")}")
  gpu.destroy()
}
