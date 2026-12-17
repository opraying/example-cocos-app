///|
test "BiometricsHost availability and authentication flow" {
  let drv = @biometrics.MemoryBiometricsDriver::new(
    status=@biometrics.BiometricStatus::Available(
      @biometrics.BiometricKind::FaceId,
    ),
  )
  let host = @biometrics.BiometricsHost::new(drv)
  assert_eq(
    host.availability(),
    @biometrics.BiometricStatus::Available(@biometrics.BiometricKind::FaceId),
  )
  assert_eq(
    host.authenticate("Unlock vault"),
    @biometrics.BiometricAuthResult::Authenticated,
  )
  assert_eq(drv.prompt_count(), 1)
  drv.set_next_result(@biometrics.BiometricAuthResult::Cancelled)
  assert_eq(
    host.authenticate("Confirm transfer"),
    @biometrics.BiometricAuthResult::Cancelled,
  )
}
