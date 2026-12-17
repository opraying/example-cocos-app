///|
/// Emoji catalog types and pure helpers re-exported from `UiKitBehaviors` (Ring-0).
/// The `emoji_picker` component lives in `UiKitAuthoring` / `UiKitComponents` (P6a batch 2).

///|
pub using @UiKitBehaviors {
  type EmojiCategory,
  type EmojiItem,
  all_emoji_categories,
  emoji_category_label,
  emoji_category_id,
  default_emoji_catalog,
  filter_emojis,
  push_recent_emoji,
}
