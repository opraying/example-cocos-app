///|
/// Rasterize a system-font atlas (CoreText via the shared
/// `CoreTextCanvasText` rasterizer) and return a cocos `FontFace`.
/// Mirrors upstream `NativeGpu::system_font` arguments/semantics,
/// including resolution retry when the atlas exceeds texture limits.
pub fn CocosGpu::system_font(
  self : CocosGpu,
  family~ : String = "system-ui, sans-serif",
  size~ : Double = 16.0,
  weight~ : String = "normal",
  resolution~ : Double = 3.0,
  chars~ : String = @core.ascii_chars,
) -> @text.FontFace {
  @core.make_font_face(
    @HostAppleCg.CoreTextCanvasText::new(smooth=false),
    fn(w, h, pixels) { self.create_texture(w, h, pixels) },
    family~,
    size~,
    weight~,
    resolution~,
    chars~,
  )
}
