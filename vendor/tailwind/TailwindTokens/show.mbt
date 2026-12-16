/// - **Overlay**: stdlib-traits — `Show` implementations for core `TailwindTokens` value and design-system types.

///|
pub impl Show for RgbaColor with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for CssLength with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for BoxShadowSpec with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for CornerRadiiSpec with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for GradientSpec with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for FilterOp with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for FilterSpec with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for TransformOp with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for TransformSpec with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for TransitionSpec with fn output(self, logger) {
  logger.write_string(self.to_css())
}

///|
pub impl Show for DesignSystemSpec with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}
