///|
/// One skin admission failure (§3.7 v2 `check_skin`).
///
/// Policy (also for skin-package READMEs): the required part-key list only
/// grows; an existing skin resolves new keys through the SkinCore base, so
/// an upstream addition never turns a skin red. A skin is red only for its
/// own mistakes: an overlay key outside the list (typo / stale override), a
/// key resolving to an empty class list, a part that compiles to nothing, or
/// a unitless bracket length (`h-[32]`) in its own overlay. (Tailwind's own
/// base parts are outside a skin's control and are not token-linted here.)
#derive(Eq, Debug)
pub(all) enum SkinIssue {
  /// Overlay key not in `@skin.required_part_keys()`.
  UnknownPartKey(String)
  /// Required key resolving to an empty class list (base + overlay + fallback).
  EmptyPart(String)
  /// Part whose class list compiles to zero style rules.
  UncompiledPart(String)
  /// `(key, class)` containing a unitless `[digits]` length.
  UnitlessBracketLength(String, String)
}

///|
/// Whether `cls` contains a unitless bracket length such as `[32]`.
pub fn has_unitless_bracket_length(cls : String) -> Bool {
  let len = cls.length()
  let mut i = 0
  while i < len {
    if cls.code_unit_at(i).to_int() == '['.to_int() {
      let mut j = i + 1
      let mut all_digits = j < len
      while j < len && cls.code_unit_at(j).to_int() != ']'.to_int() {
        let cu = cls.code_unit_at(j).to_int()
        if cu < '0'.to_int() || cu > '9'.to_int() {
          all_digits = false
        }
        j += 1
      }
      if all_digits && j < len && cls.code_unit_at(j).to_int() == ']'.to_int() {
        return true
      }
    }
    i += 1
  }
  false
}

///|
/// Admission check for a skin. Returns every issue found (empty = pass).
pub fn check_skin(skin : @skin.Skin) -> Array[SkinIssue] {
  let issues : Array[SkinIssue] = []
  let keys : Array[String] = []
  skin.parts.each(fn(k, _) { keys.push(k) })
  keys.sort()
  for k in keys {
    if !@skin.is_required_part_key(k) {
      issues.push(UnknownPartKey(k))
    }
    let v = skin.parts.get(k).unwrap_or("")
    if has_unitless_bracket_length(v) {
      issues.push(UnitlessBracketLength(k, v))
    }
  }
  let design = skin.design()
  for k in @skin.required_part_keys() {
    let cls = @skin.part_class(design, k)
    if cls.is_empty() {
      issues.push(EmptyPart(k))
      continue
    }
    if @skin.compile_part(design, k).rules.length() == 0 {
      issues.push(UncompiledPart(k))
    }
  }
  issues
}
