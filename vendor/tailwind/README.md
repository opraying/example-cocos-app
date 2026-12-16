# opraying/tailwind

Pure-MoonBit Tailwind v4 compiler, static v3/v4 token tables, conflict-aware class merge, multi-dimensional `DesignSystemSpec`, and CSS sheet emitter with zero FFI. Runs identically on `native` and `js` targets without Node.

- **Supported targets**: `native+js`
- **Dependencies**: `opraying/colors`

## Packages

| Package | Role |
| --- | --- |
| `opraying/tailwind/Tailwind` | Tailwind v4 parser, `VariantRank` cascade engine, bounded-LRU `TailwindCompiler`, `ResolvedStyle`, `TailwindSheet` CSS emitter, and design system presets |
| `opraying/tailwind/TailwindMerge` | Conflict-group class merger (`cn_merge`, `cn_merge_all`) |
| `opraying/tailwind/TailwindTokens` | Static v3/v4 token tables, value IR types (`RgbaColor`, `BoxShadowSpec`, `GradientSpec`, `FilterOp`, `TransformOp`), `DesignSystemSpec` codecs/presets, and theme generators |
| `opraying/tailwind/TailwindKernel` | Pure kernel primitives for color/alpha clamping, RGBA32 packing, breakpoint/cascade rank ordering, variant masks, and merge laws |

## Usage

Add `opraying/tailwind` to your `moon.mod` (and import `"opraying/tailwind/Tailwind"` and `"opraying/tailwind/TailwindTokens"` in `moon.pkg`):

```json
{
  "opraying/tailwind": "0.5.13"
}
```

Merge conflicting utilities, compile with `TailwindCompiler`, resolve styles against a `TwContext`, and emit CSS with `TailwindSheet`:

```moonbit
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
    "rules=" +
    sheet.rule_count().to_string() +
    " bg=" +
    blue_hex +
    " radius=" +
    style.border_radius.to_string(),
  )
}
```

### Runtime Notes

- **Reuse `TailwindCompiler`**: `TailwindCompiler::new` maintains a bounded LRU cache of parsed `CompiledClassList` values; keep one compiler instance per theme/session instead of reconstructing it per view.
- **Incremental restyling**: Inspect `CompiledClassList.deps` (`TW_DEP_DARK`, `TW_DEP_STATE`, `TW_DEP_WIDTH`, `TW_DEP_HEIGHT`, `TW_DEP_SAFE_AREA`, etc.) to skip re-resolving static utility lists when unrelated environment fields change.

## Changelog & License

See [CHANGELOG.md](CHANGELOG.md) for release history and [LICENSE](LICENSE) (Apache-2.0). Copyright the opraying contributors. Tailwind CSS is MIT, copyright Tailwind Labs.
