/// - **Overlay**: stdlib-traits — `Show` implementations for core `Tailwind` compiler and style-resolution types.

///|
pub impl Show for TwContext with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for ResolvedStyle with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for CompiledClassList with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for CompiledRule with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for TwDecl with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for VariantCondition with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for VariantRank with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}
