/// - **Overlay**: builder-values — Tailwind v4 CSS sheet options (`DarkStrategy`, `TailwindSheetOptions`), shorthand-before-longhand cascade layer ordering, and `@property` declarations.

///|
/// Dark mode CSS selector / media query emission strategy for `TailwindSheet`.
#derive(Eq, Debug)
#unsafe_cycle_free
pub(all) enum DarkStrategy {
  ClassLegacy
  ClassWhere
  Media
}

///|
/// Configuration options for `TailwindSheet::to_css_with_options`.
#derive(Eq, Debug)
#unsafe_cycle_free
pub(all) struct TailwindSheetOptions {
  include_theme_vars : Bool
  include_preflight : Bool
  use_layers : Bool
  include_properties : Bool
  dark_strategy : DarkStrategy
  hover_media : Bool
}

///|
/// Return backward-compatible default `TailwindSheetOptions` (no `@layer`, `.dark ` selector, no `@media (hover: hover)`).
pub fn TailwindSheetOptions::default() -> TailwindSheetOptions {
  {
    include_theme_vars: false,
    include_preflight: false,
    use_layers: false,
    include_properties: false,
    dark_strategy: DarkStrategy::ClassLegacy,
    hover_media: false,
  }
}

///|
/// Return Tailwind CSS v4 recommended `TailwindSheetOptions` (`@layer`, `@property`, `:where(.dark, .dark *)`, `@media (hover: hover)`).
pub fn TailwindSheetOptions::tailwind_v4() -> TailwindSheetOptions {
  {
    include_theme_vars: true,
    include_preflight: false,
    use_layers: true,
    include_properties: true,
    dark_strategy: DarkStrategy::ClassWhere,
    hover_media: true,
  }
}

///|
/// Return Tailwind CSS v4 recommended `TailwindSheetOptions` including the built-in
/// Tailwind v4 Preflight CSS reset inside `@layer base`.
pub fn TailwindSheetOptions::tailwind_v4_with_preflight() -> TailwindSheetOptions {
  { ..TailwindSheetOptions::tailwind_v4(), include_preflight: true, }
}

///|
const TW_PREFLIGHT_CSS : String =
  #|*, ::after, ::before, ::backdrop, ::file-selector-button {
  #|  box-sizing: border-box;
  #|  margin: 0;
  #|  padding: 0;
  #|  border: 0 solid;
  #|}
  #|html, :host {
  #|  line-height: 1.5;
  #|  -webkit-text-size-adjust: 100%;
  #|  tab-size: 4;
  #|  font-family: var(--font-sans, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif);
  #|  -webkit-tap-highlight-color: transparent;
  #|}
  #|body { line-height: inherit; }
  #|hr { height: 0; color: inherit; border-top-width: 1px; }
  #|abbr:where([title]) { -webkit-text-decoration: underline dotted; text-decoration: underline dotted; }
  #|h1, h2, h3, h4, h5, h6 { font-size: inherit; font-weight: inherit; }
  #|a { color: inherit; -webkit-text-decoration: inherit; text-decoration: inherit; }
  #|b, strong { font-weight: bolder; }
  #|code, kbd, samp, pre { font-family: var(--font-mono, ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace); font-feature-settings: normal; font-variation-settings: normal; font-size: 1em; }
  #|small { font-size: 80%; }
  #|sub, sup { font-size: 75%; line-height: 0; position: relative; vertical-align: baseline; }
  #|sub { bottom: -0.25em; }
  #|sup { top: -0.5em; }
  #|table { text-indent: 0; border-color: inherit; border-collapse: collapse; }
  #|:-moz-focusring { outline: auto; }
  #|progress { vertical-align: baseline; }
  #|summary { display: list-item; }
  #|ol, ul, menu { list-style: none; }
  #|img, svg, video, canvas, audio, iframe, embed, object { display: block; vertical-align: middle; }
  #|img, video { max-width: 100%; height: auto; }
  #|button, input, select, optgroup, textarea, ::file-selector-button {
  #|  font: inherit;
  #|  font-feature-settings: inherit;
  #|  font-variation-settings: inherit;
  #|  letter-spacing: inherit;
  #|  color: inherit;
  #|  border-radius: 0;
  #|  background-color: transparent;
  #|  opacity: 1;
  #|}
  #|:where(select:is([multiple], [size])) optgroup { font-weight: bolder; }
  #|:where(select:is([multiple], [size])) optgroup option { padding-inline-start: 20px; }
  #|::file-selector-button { margin-inline-end: 4px; }
  #|::placeholder { opacity: 1; color: color-mix(in oklab, currentColor 50%, transparent); }
  #|textarea { resize: vertical; }
  #|::-webkit-search-decoration { -webkit-appearance: none; }
  #|::-webkit-date-and-time-value { min-height: 1lh; text-align: inherit; }
  #|::-webkit-datetime-edit { display: inline-flex; }
  #|::-webkit-datetime-edit-fields-wrapper { padding: 0; }
  #|::-webkit-datetime-edit, ::-webkit-datetime-edit-year-field, ::-webkit-datetime-edit-month-field, ::-webkit-datetime-edit-day-field, ::-webkit-datetime-edit-hour-field, ::-webkit-datetime-edit-minute-field, ::-webkit-datetime-edit-second-field, ::-webkit-datetime-edit-millisecond-field, ::-webkit-datetime-edit-meridiem-field { padding-block: 0; }
  #|:-moz-ui-invalid { box-shadow: none; }
  #|button, input:where([type="button"], [type="reset"], [type="submit"]), ::file-selector-button { appearance: button; }
  #|::-webkit-inner-spin-button, ::-webkit-outer-spin-button { height: auto; }
  #|[hidden]:where(:not([hidden="until-found"])) { display: none !important; }

///|
/// Return the built-in Tailwind CSS v4 Preflight reset stylesheet (unwrapped rules,
/// suitable for embedding inside `@layer reset` or `@layer base`).
pub fn preflight_css() -> String {
  TW_PREFLIGHT_CSS
}

///|
fn css_prop_layer(prop : String) -> Int32 {
  if prop == "scroll-margin" ||
    prop == "scroll-padding" ||
    prop == "overscroll-behavior" ||
    prop == "background" ||
    prop == "mask" ||
    prop == "border-spacing" ||
    prop == "text-shadow" {
    0
  } else if prop == "scroll-margin-inline" ||
    prop == "scroll-margin-block" ||
    prop == "scroll-padding-inline" ||
    prop == "scroll-padding-block" {
    1
  } else {
    2
  }
}

///|
/// Compute Tailwind v4 shorthand-before-longhand cascade layer for `rule`.
/// Lower layer numbers emit first so longhands always override shorthands:
/// - `0`: 4-sided / multi-axis shorthands (`p-*`, `m-*`, `inset-*`, `size-*`, `gap-*`, `overflow-*`, `rounded-*`, `border-*`, `place-*`, `flex-1/auto/initial/none`, `text-sm`, `transition-*`)
/// - `1`: 2-sided / axis-pair shorthands (`px-*`, `py-*`, `mx-*`, `my-*`, `inset-x-*`, `rounded-t-*`, `border-x-*`)
/// - `2`: 1-sided / single-property longhands (`pt-*`, `w-*`, `h-*`, `top-*`, `gap-x-*`, `overflow-x-*`, `rounded-tl-*`, `border-t-*`, `leading-*`, `duration-*`)
fn rule_property_layer(rule : CompiledRule) -> Int32 {
  let decls = rule.decls
  let n = decls.length()
  if n == 0 {
    return 2
  }
  let mut pad_count = 0
  let mut mar_count = 0
  let mut inset_count = 0
  let mut has_w = false
  let mut has_h = false
  let mut has_rg = false
  let mut has_cg = false
  let mut has_fs = false
  let mut has_def_lh = false
  let mut flex_parts = 0
  let mut min_layer = 2
  for d in decls {
    match d {
      SetPaddingTop(_)
      | SetPaddingRight(_)
      | SetPaddingBottom(_)
      | SetPaddingLeft(_)
      | SetPaddingStart(_)
      | SetPaddingEnd(_) => pad_count = pad_count + 1
      SetMarginTop(_)
      | SetMarginRight(_)
      | SetMarginBottom(_)
      | SetMarginLeft(_)
      | SetMarginStart(_)
      | SetMarginEnd(_) => mar_count = mar_count + 1
      SetTop(_)
      | SetRight(_)
      | SetBottom(_)
      | SetLeft(_)
      | SetInsetStart(_)
      | SetInsetEnd(_) => inset_count = inset_count + 1
      SetWidth(_) => has_w = true
      SetHeight(_) => has_h = true
      SetRowGap(_) => has_rg = true
      SetColumnGap(_) => has_cg = true
      SetFontSize(_) => has_fs = true
      SetDefaultLineHeightPoints(_) => has_def_lh = true
      SetFlexGrow(_) | SetFlexShrink(_) | SetFlexBasis(_) =>
        flex_parts = flex_parts + 1
      SetOverflow(_)
      | SetPlaceContent(_)
      | SetPlaceItems(_)
      | SetPlaceSelf(_)
      | SetTransition(_, _, _)
      | SetTransitionProperty(_) => if min_layer > 0 { min_layer = 0 }
      SetCornerRadius(mask, _) => {
        let l = match mask {
          All => 0
          Top | Right | Bottom | Left | Start | End => 1
          TopLeft
          | TopRight
          | BottomRight
          | BottomLeft
          | StartStart
          | StartEnd
          | EndStart
          | EndEnd => 2
        }
        if l < min_layer {
          min_layer = l
        }
      }
      SetBorderWidth(side, _)
      | SetBorderColor(side, _)
      | SetBorderCurrent(side, _)
      | SetBorderTheme(side, _, _)
      | SetSafeAreaPadding(side, _) => {
        let l = match side {
          All => 0
          Horizontal | Vertical => 1
          Top | Right | Bottom | Left | Start | End => 2
        }
        if l < min_layer {
          min_layer = l
        }
      }
      SetCssProp(k, _) => {
        let l = css_prop_layer(k)
        if l < min_layer {
          min_layer = l
        }
      }
      _ => ()
    }
  }
  if pad_count >= 4 || mar_count >= 4 || inset_count >= 4 {
    return 0
  }
  if (has_w && has_h) ||
    (has_rg && has_cg) ||
    (has_fs && has_def_lh) ||
    flex_parts >= 2 {
    return 0
  }
  if pad_count == 2 || mar_count == 2 || inset_count == 2 {
    if min_layer > 1 {
      min_layer = 1
    }
  }
  min_layer
}

///|
const TW_AT_PROPERTIES : String =
  #|@property --tw-border-style { syntax: "*"; inherits: false; initial-value: solid; }
  #|@property --tw-shadow { syntax: "*"; inherits: false; initial-value: 0 0 #0000; }
  #|@property --tw-shadow-color { syntax: "*"; inherits: false; }
  #|@property --tw-inset-shadow { syntax: "*"; inherits: false; initial-value: 0 0 #0000; }
  #|@property --tw-inset-shadow-color { syntax: "*"; inherits: false; }
  #|@property --tw-ring-color { syntax: "*"; inherits: false; }
  #|@property --tw-ring-shadow { syntax: "*"; inherits: false; initial-value: 0 0 #0000; }
  #|@property --tw-inset-ring-color { syntax: "*"; inherits: false; }
  #|@property --tw-inset-ring-shadow { syntax: "*"; inherits: false; initial-value: 0 0 #0000; }
  #|@property --tw-ring-offset-width { syntax: "<length>"; inherits: false; initial-value: 0px; }
  #|@property --tw-ring-offset-color { syntax: "*"; inherits: false; initial-value: #fff; }
  #|@property --tw-ring-offset-shadow { syntax: "*"; inherits: false; initial-value: 0 0 #0000; }
  #|@property --tw-blur { syntax: "*"; inherits: false; }
  #|@property --tw-brightness { syntax: "*"; inherits: false; }
  #|@property --tw-contrast { syntax: "*"; inherits: false; }
  #|@property --tw-grayscale { syntax: "*"; inherits: false; }
  #|@property --tw-hue-rotate { syntax: "*"; inherits: false; }
  #|@property --tw-invert { syntax: "*"; inherits: false; }
  #|@property --tw-saturate { syntax: "*"; inherits: false; }
  #|@property --tw-sepia { syntax: "*"; inherits: false; }
  #|@property --tw-drop-shadow { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-blur { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-brightness { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-contrast { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-grayscale { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-hue-rotate { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-invert { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-opacity { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-saturate { syntax: "*"; inherits: false; }
  #|@property --tw-backdrop-sepia { syntax: "*"; inherits: false; }
  #|@property --tw-space-x-reverse { syntax: "*"; inherits: false; initial-value: 0; }
  #|@property --tw-space-y-reverse { syntax: "*"; inherits: false; initial-value: 0; }
  #|@property --tw-divide-x-reverse { syntax: "*"; inherits: false; initial-value: 0; }
  #|@property --tw-divide-y-reverse { syntax: "*"; inherits: false; initial-value: 0; }
  #|@property --tw-duration { syntax: "*"; inherits: false; }
  #|@property --tw-ease { syntax: "*"; inherits: false; }
  #|
