///|
fn main {
  let merged = @Tailwind.cn_merge(
    "flex items-center gap-2 p-2 px-4 rounded-lg bg-blue-600 hover:bg-blue-700 text-white",
  )
  let compiler = @Tailwind.TailwindCompiler::new()
  let compiled = compiler.compile(merged)
  let hover_ctx : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    states: @Tailwind.TW_STATE_HOVERED,
  }
  let style = compiled.resolve(hover_ctx)
  let sheet = @Tailwind.TailwindSheet::new()
  sheet.add_compiled(compiled)
  let blue_hex = @TailwindTokens.rgba_u32_to_hex(
    style.background_color.to_u32(),
  )
  println(
    "opraying/tailwind " +
    @Tailwind.version() +
    ": rules=" +
    sheet.rule_count().to_string() +
    " bg=" +
    blue_hex +
    " radius=" +
    style.border_radius.to_string(),
  )
}
