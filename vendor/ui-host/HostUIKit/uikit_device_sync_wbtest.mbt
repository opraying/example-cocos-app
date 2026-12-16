///|
test "uikit_app_state_for maps UIApplicationState onto AppLifecycleState" {
  assert_eq(uikit_app_state_for(@UIKit.UIApplicationState::active()), Active)
  assert_eq(
    uikit_app_state_for(@UIKit.UIApplicationState::inactive()),
    Inactive,
  )
  assert_eq(
    uikit_app_state_for(@UIKit.UIApplicationState::background()),
    Background,
  )
}

///|
test "uikit_app_state_for_notification maps UIApplication lifecycle notifications" {
  assert_eq(
    uikit_app_state_for_notification("UIApplicationDidBecomeActiveNotification"),
    Some(Active),
  )
  assert_eq(
    uikit_app_state_for_notification(
      "UIApplicationWillResignActiveNotification",
    ),
    Some(Inactive),
  )
  assert_eq(
    uikit_app_state_for_notification(
      "UIApplicationWillEnterForegroundNotification",
    ),
    Some(Inactive),
  )
  assert_eq(
    uikit_app_state_for_notification(
      "UIApplicationDidEnterBackgroundNotification",
    ),
    Some(Background),
  )
  assert_eq(
    uikit_app_state_for_notification("UIWindowDidBecomeKeyNotification"),
    None,
  )
}
