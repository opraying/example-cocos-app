# opraying/tailwind — Consumer Guide

## Architecture

`opraying/tailwind` is a zero-FFI Tailwind v4 compiler and styling foundation for MoonBit (`native+js`). It splits token tables (`TailwindTokens`), conflict-aware utility merging (`TailwindMerge`), verified cascade/color arithmetic (`TailwindKernel`), and cached rule compilation plus CSS emission (`Tailwind`) so native renderers and browser/SSR apps share identical utility resolution.

## Packages

- `opraying/tailwind/Tailwind` — `TailwindCompiler`, `CompiledClassList`, `TwContext`, `ResolvedStyle`, `TailwindSheet`, `TailwindSheetOptions`, `cn_merge`, `cn_merge_all`, and built-in `*_design_system()` presets (`default_design_system`, `shadcn_design_system`, `cupertino_glass_design_system`, `material_tonal_design_system`, `fluent_mica_design_system`, etc.)
- `opraying/tailwind/TailwindMerge` — Lightweight conflict-group merger (`cn_merge`, `cn_merge_all`) without pulling in the full compiler or CSS sheet emitter
- `opraying/tailwind/TailwindTokens` — Static v3/v4 token tables (`palette_rgb`, `palette_v4_rgb`, `spacing_px`, `breakpoint_px`), IR types, `DesignSystemSpec` presets, `generate_tailwind_theme`, `solve_surface_scheme`, and color helpers (`rgba_u32_to_hex`, `rgba_u32_to_css`)
- `opraying/tailwind/TailwindKernel` — Low-level color clamping/RGBA32 packing, breakpoint/rank total order (`rank_cmp`), and bitmask primitives

## Common Usage Patterns

```moonbit
// 1. Merge overrides and compile once; resolve across multiple states
let merged = @Tailwind.cn_merge_all(["p-2 bg-blue-600 text-white", "px-4 hover:bg-blue-700"])
let compiler = @Tailwind.TailwindCompiler::new(design=@Tailwind.shadcn_design_system())
let compiled = compiler.compile(merged)
let hovered : @Tailwind.TwContext = {
  ..@Tailwind.TwContext::default(),
  states: @Tailwind.TW_STATE_HOVERED,
}
let style = compiled.resolve(hovered)

// 2. Collect utility classes into a deduplicated CSS stylesheet
let sheet = @Tailwind.TailwindSheet::new()
sheet.add_compiled(compiled)
let css = sheet.to_css()
```

## Consumer Invariants & Pitfalls

- **Reuse `TailwindCompiler`**: Creating a fresh `TailwindCompiler::new()` per widget discards the LRU parse cache; hold one compiler per `DesignSystemSpec` and call `set_design` only when the active theme changes.
- **Check `deps` before re-resolving**: `compiled.deps` is a bitmask of `TW_DEP_*` flags (`TW_DEP_DARK`, `TW_DEP_STATE`, `TW_DEP_WIDTH`, `TW_DEP_SAFE_AREA`, etc.); if `(compiled.deps & changed_mask) == 0U`, the previously resolved `ResolvedStyle` remains valid.
- **Use `cn_merge` for overrideable props**: Concatenating strings with `" "` relies on cascade order, whereas `cn_merge` / `cn_merge_all` strips earlier conflicting utilities in the same group (such as `p-2` followed by `px-4` or `bg-red-500` followed by `bg-blue-600`).
- **Import `TailwindMerge` alone when no resolution is needed**: Packages that only normalize class lists on the client or server can depend solely on `opraying/tailwind/TailwindMerge`.
