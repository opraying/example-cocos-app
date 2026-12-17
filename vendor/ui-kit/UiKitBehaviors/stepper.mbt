///|
/// Headless stepper model (`StepperModel`): bounded step arithmetic without float
/// drift, increment/decrement bounds, and adjustable keyboard controls.

///|
pub const STEPPER_PAGE_STEPS : Double = 10.0

///|
pub fn stepper_effective_step(step : Double) -> Double {
  if step > 0.0 && !step.is_inf() {
    step
  } else {
    1.0
  }
}

///|
pub fn stepper_range(min : Double, max : Double, step : Double) -> NumericRange {
  NumericRange::new(min, max, stepper_effective_step(step), Linear)
}

///|
pub fn stepper_clamp(v : Double, lo : Double, hi : Double) -> Double {
  NumericRange::new(lo, hi, 0.0, Linear).clamp(v)
}

///|
pub fn stepper_step_by(
  shown : Double,
  min : Double,
  max : Double,
  step : Double,
  steps : Double,
) -> Double {
  let range = stepper_range(min, max, step)
  range.clamp(
    numeric_offset(range.clamp(shown), numeric_steps(range.step(), steps)),
  )
}

///|
pub fn stepper_press_next(
  shown : Double,
  min : Double,
  max : Double,
  step : Double,
) -> Double {
  stepper_step_by(shown, min, max, step, 1.0)
}

///|
pub fn stepper_press_prev(
  shown : Double,
  min : Double,
  max : Double,
  step : Double,
) -> Double {
  stepper_step_by(shown, min, max, step, -1.0)
}

///|
pub struct StepperModel {
  mut value : Double
  min : Double
  max : Double
  step : Double
  disabled : Bool
}

///|
pub fn StepperModel::new(
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 1.0,
  disabled~ : Bool = false,
) -> StepperModel {
  { value, min, max, step, disabled, }
}

///|
pub fn StepperModel::range(self : StepperModel) -> NumericRange {
  stepper_range(self.min, self.max, self.step)
}

///|
pub fn StepperModel::step_by(self : StepperModel, steps : Double) -> Double? {
  if self.disabled {
    return None
  }
  let next = stepper_step_by(self.value, self.min, self.max, self.step, steps)
  self.value = next
  Some(next)
}

///|
pub fn StepperModel::increment(self : StepperModel) -> Double? {
  self.step_by(1.0)
}

///|
pub fn StepperModel::decrement(self : StepperModel) -> Double? {
  self.step_by(-1.0)
}

///|
pub fn StepperModel::handle_key(
  self : StepperModel,
  key : String,
) -> (Bool, Double?) {
  if self.disabled {
    return (false, None)
  }
  let range = self.range()
  let next = match key {
    "ArrowRight" | "ArrowUp" =>
      stepper_step_by(self.value, self.min, self.max, self.step, 1.0)
    "ArrowLeft" | "ArrowDown" =>
      stepper_step_by(self.value, self.min, self.max, self.step, -1.0)
    "PageUp" =>
      stepper_step_by(
        self.value,
        self.min,
        self.max,
        self.step,
        STEPPER_PAGE_STEPS,
      )
    "PageDown" =>
      stepper_step_by(
        self.value,
        self.min,
        self.max,
        self.step,
        -STEPPER_PAGE_STEPS,
      )
    "Home" => range.min()
    "End" => range.max()
    _ => return (false, None)
  }
  self.value = next
  (true, Some(next))
}
