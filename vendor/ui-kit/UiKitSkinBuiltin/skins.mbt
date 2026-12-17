///|
/// A lazily-built builtin skin entry: `name` (public id), lookup `aliases`
/// and a constructor that runs on first `skin()` only (an app that never
/// touches an entry never constructs it, §8 P2.5).
pub struct SkinEntry {
  name : String
  aliases : Array[String]
  priv make : () -> @skin.Skin
  priv cache : Ref[@skin.Skin?]
}

///|
/// The entry's skin (constructed once, then cached).
pub fn SkinEntry::skin(self : SkinEntry) -> @skin.Skin {
  match self.cache.val {
    Some(s) => s
    None => {
      let s = (self.make)()
      self.cache.val = Some(s)
      s
    }
  }
}

///|
/// Whether `name` (trimmed, case-insensitive) names this entry.
pub fn SkinEntry::matches(self : SkinEntry, name : String) -> Bool {
  let n = name.trim().to_owned().to_lower()
  n == self.name || self.aliases.contains(n)
}

///|
fn entry(
  name : String,
  aliases : Array[String],
  make : () -> @skin.Skin,
) -> SkinEntry {
  { name, aliases, make, cache: Ref(None), }
}

///|
fn recipe_skin(
  name : String,
  recipe : @tw.StyleRecipe,
  family : @tw.SemanticFamily,
) -> @skin.Skin {
  @skin.Skin::new(
    name,
    base=recipe.semantic_design_system(),
    palette=@skin.family_palette(family),
  )
}

///|
let entries : Array[SkinEntry] = [
  entry("@ui-kit/default", ["default"], fn() { @skin.default_skin() }),
  entry("@ui-kit/shadcn", ["shadcn", "@holt/shadcn"], fn() {
    @skin.Skin::new(
      "@ui-kit/shadcn",
      base=@tw.shadcn_design_system(),
      parts=shadcn_parts(),
      palette=@skin.family_palette(@tw.SemanticFamily::Neutral),
    )
  }),
  entry("@ui-kit/8bit", ["8bit", "eightbit", "@holt/8bit"], fn() {
    @skin.Skin::new(
      "@ui-kit/8bit",
      base=@tw.eightbit_design_system(),
      parts=eightbit_parts(),
      palette=@skin.family_palette(@tw.SemanticFamily::Synth),
    )
  }),
  entry("@ui-kit/cartridge", ["cartridge", "tactile", "joyful-tactile"], fn() {
    recipe_skin(
      "@ui-kit/cartridge",
      @tw.joyful_tactile_recipe(),
      @tw.SemanticFamily::Apple,
    )
  }),
  entry("@ui-kit/tokyo90s", ["tokyo90s", "pixel", "vaporwave-pixel"], fn() {
    recipe_skin(
      "@ui-kit/tokyo90s",
      @tw.vaporwave_pixel_recipe(),
      @tw.SemanticFamily::Synth,
    )
  }),
  entry(
    "@ui-kit/material3",
    ["material", "material3", "tonal", "material-tonal"],
    fn() {
      recipe_skin(
        "@ui-kit/material3",
        @tw.material_tonal_recipe(),
        @tw.SemanticFamily::Apple,
      )
    },
  ),
  entry(
    "@ui-kit/apple-hig",
    ["cupertino", "glass", "apple-hig", "cupertino-glass"],
    fn() {
      recipe_skin(
        "@ui-kit/apple-hig",
        @tw.cupertino_glass_recipe(),
        @tw.SemanticFamily::Apple,
      )
    },
  ),
  entry("@ui-kit/winui3", ["fluent", "mica", "winui3", "fluent-mica"], fn() {
    recipe_skin(
      "@ui-kit/winui3",
      @tw.fluent_mica_recipe(),
      @tw.SemanticFamily::Apple,
    )
  }),
]

///|
/// All builtin skin entries, in gallery order. Listing constructs nothing.
pub fn builtin_skins() -> Array[SkinEntry] {
  entries.copy()
}

///|
/// Look up a builtin skin by id or alias (case-insensitive).
pub fn find_skin(name : String) -> @skin.Skin? {
  for e in entries {
    if e.matches(name) {
      return Some(e.skin())
    }
  }
  None
}

///|
/// The `"@ui-kit/default"` skin.
pub fn default_skin() -> @skin.Skin {
  entries[0].skin()
}

///|
/// The `"@ui-kit/shadcn"` skin.
pub fn shadcn() -> @skin.Skin {
  entries[1].skin()
}

///|
/// The `"@ui-kit/8bit"` skin.
pub fn eightbit() -> @skin.Skin {
  entries[2].skin()
}

///|
/// The `"@ui-kit/cartridge"` skin.
pub fn cartridge() -> @skin.Skin {
  entries[3].skin()
}

///|
/// The `"@ui-kit/tokyo90s"` skin.
pub fn tokyo90s() -> @skin.Skin {
  entries[4].skin()
}

///|
/// The `"@ui-kit/material3"` skin.
pub fn material3() -> @skin.Skin {
  entries[5].skin()
}

///|
/// The `"@ui-kit/apple-hig"` skin.
pub fn apple_hig() -> @skin.Skin {
  entries[6].skin()
}

///|
/// The `"@ui-kit/winui3"` skin.
pub fn winui3() -> @skin.Skin {
  entries[7].skin()
}
