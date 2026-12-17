///|
/// Emoji catalog data and filtering (Ring-0): moved from `UiKitReactive`
/// as part of the P6a batch-2 registry migration so both the reactive
/// component and the `UiKitAuthoring` registry entry share one catalog.
/// `UiKitReactive` re-exports these names for compatibility.

///|
#derive(Eq, Debug)
pub(all) enum EmojiCategory {
  Smileys
  Gestures
  Objects
  Symbols
}

///|
#derive(Eq, Debug)
pub(all) struct EmojiItem {
  glyph : String
  name : String
  category : EmojiCategory
  keywords : Array[String]
}

///|
pub fn EmojiItem::new(
  glyph : String,
  name : String,
  category : EmojiCategory,
  keywords~ : Array[String] = [],
) -> EmojiItem {
  { glyph, name, category, keywords, }
}

///|
pub fn all_emoji_categories() -> Array[EmojiCategory] {
  [Smileys, Gestures, Objects, Symbols]
}

///|
pub fn emoji_category_label(cat : EmojiCategory) -> String {
  match cat {
    Smileys => "Smileys"
    Gestures => "Gestures"
    Objects => "Objects"
    Symbols => "Symbols"
  }
}

///|
pub fn emoji_category_id(cat : EmojiCategory) -> String {
  match cat {
    Smileys => "smileys"
    Gestures => "gestures"
    Objects => "objects"
    Symbols => "symbols"
  }
}

///|
pub fn default_emoji_catalog() -> Array[EmojiItem] {
  [
    // Smileys
    EmojiItem::new("😀", "grinning", Smileys, keywords=[
      "happy", "smile", "face",
    ]),
    EmojiItem::new("😄", "smile", Smileys, keywords=["joy", "happy", "laugh"]),
    EmojiItem::new("😎", "sunglasses", Smileys, keywords=["cool", "chill"]),
    EmojiItem::new("🥳", "party", Smileys, keywords=["celebrate", "tada"]),
    EmojiItem::new("🤔", "thinking", Smileys, keywords=[
      "hmm", "idea", "wonder",
    ]),
    EmojiItem::new("🚀", "rocket", Smileys, keywords=[
      "launch", "ship", "fast",
    ]),
    EmojiItem::new("🔥", "fire", Smileys, keywords=["hot", "lit", "flame"]),
    EmojiItem::new("✨", "sparkles", Smileys, keywords=[
      "magic", "clean", "shine",
    ]),
    // Gestures
    EmojiItem::new("👍", "thumbs-up", Gestures, keywords=[
      "ok", "yes", "approve", "like",
    ]),
    EmojiItem::new("👏", "clap", Gestures, keywords=[
      "bravo", "applause", "nice",
    ]),
    EmojiItem::new("🙌", "raised-hands", Gestures, keywords=[
      "hooray", "celebrate",
    ]),
    EmojiItem::new("🤝", "handshake", Gestures, keywords=[
      "deal", "agree", "team",
    ]),
    EmojiItem::new("👋", "wave", Gestures, keywords=["hello", "hi", "bye"]),
    EmojiItem::new("🙏", "folded-hands", Gestures, keywords=[
      "thanks", "please",
    ]),
    EmojiItem::new("💪", "flex", Gestures, keywords=["strong", "power"]),
    EmojiItem::new("👀", "eyes", Gestures, keywords=[
      "look", "review", "watch",
    ]),
    // Objects
    EmojiItem::new("💻", "laptop", Objects, keywords=[
      "code", "dev", "computer",
    ]),
    EmojiItem::new("📦", "package", Objects, keywords=[
      "box", "build", "bundle",
    ]),
    EmojiItem::new("🔧", "wrench", Objects, keywords=["tool", "fix", "config"]),
    EmojiItem::new("📝", "memo", Objects, keywords=["note", "doc", "write"]),
    EmojiItem::new("🧪", "test-tube", Objects, keywords=[
      "lab", "test", "experiment",
    ]),
    EmojiItem::new("🔒", "lock", Objects, keywords=["secure", "auth", "key"]),
    EmojiItem::new("📌", "pushpin", Objects, keywords=["pin", "bookmark"]),
    EmojiItem::new("☕", "coffee", Objects, keywords=[
      "tea", "break", "morning",
    ]),
    // Symbols
    EmojiItem::new("✅", "check", Symbols, keywords=[
      "done", "pass", "ok", "green",
    ]),
    EmojiItem::new("⚠️", "warning", Symbols, keywords=[
      "warn", "alert", "caution",
    ]),
    EmojiItem::new("❌", "cross", Symbols, keywords=["fail", "error", "no"]),
    EmojiItem::new("ℹ️", "info", Symbols, keywords=[
      "help", "about", "details",
    ]),
    EmojiItem::new("⚡", "zap", Symbols, keywords=["fast", "bolt", "perf"]),
    EmojiItem::new("🎯", "target", Symbols, keywords=["goal", "focus", "hit"]),
    EmojiItem::new("🔁", "repeat", Symbols, keywords=["loop", "sync", "soak"]),
    EmojiItem::new("⭐", "star", Symbols, keywords=[
      "favorite", "top", "rating",
    ]),
  ]
}

///|
fn emoji_ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      sb.write_char(Int32::unsafe_to_char(ch.to_int() + 32))
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Filter an emoji catalog by active category and optional keyword search query.
/// When `query` is non-empty, searches across all categories by name, glyph,
/// category label, and keywords.
pub fn filter_emojis(
  items : Array[EmojiItem],
  category : EmojiCategory,
  query : String,
) -> Array[EmojiItem] {
  let q = emoji_ascii_lower(query.trim().to_owned())
  let out : Array[EmojiItem] = []
  for item in items {
    if q == "" {
      if item.category == category {
        out.push(item)
      }
    } else {
      let mut matched = item.glyph.contains(q) ||
        emoji_ascii_lower(item.name).contains(q) ||
        emoji_ascii_lower(emoji_category_label(item.category)).contains(q)
      if !matched {
        for kw in item.keywords {
          if emoji_ascii_lower(kw).contains(q) {
            matched = true
            break
          }
        }
      }
      if matched {
        out.push(item)
      }
    }
  }
  out
}

///|
/// Prepend `glyph` to a recent-emoji list, deduplicating and capping at `limit`.
pub fn push_recent_emoji(
  recent : Array[String],
  glyph : String,
  limit~ : Int32 = 8,
) -> Array[String] {
  let cap = if limit < 1 { 1 } else { limit }
  let out : Array[String] = [glyph]
  for g in recent {
    if g != glyph && out.length() < cap {
      out.push(g)
    }
  }
  out
}
