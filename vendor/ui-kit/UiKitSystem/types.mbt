///|
/// Semantic OS-native control size & bezel descriptors for standalone platform
/// controls (`opraying/ui-kit/UiKitSystem`).

///|
pub using @UiHostCore {
  type ColorToken,
  type SurfaceToken,
  type Insets,
  type Align,
  type Justify,
  type WrapMode,
  type TextRole,
  type FontWeight,
}

///|
#alias(NativeControlSize)
#derive(Eq, Debug)
pub(all) enum SystemControlSize {
  Mini
  Small
  Regular
  Large
}

///|
pub impl Show for SystemControlSize with fn output(self, logger) {
  match self {
    Mini => logger.write_string("Mini")
    Small => logger.write_string("Small")
    Regular => logger.write_string("Regular")
    Large => logger.write_string("Large")
  }
}

///|
pub fn SystemControlSize::to_wire(self : SystemControlSize) -> String {
  match self {
    Regular => "regular"
    Small => "small"
    Mini => "mini"
    Large => "large"
  }
}

///|
pub fn SystemControlSize::to_system(
  self : SystemControlSize,
) -> SystemControlSize {
  self
}

///|
pub fn SystemControlSize::to_fabric(
  self : SystemControlSize,
) -> @FabricStyle.ControlSize {
  match self {
    Mini => Mini
    Small => Small
    Regular => Regular
    Large => Large
  }
}

///|
#alias(NativeBezel)
#derive(Eq, Debug)
pub(all) enum SystemBezel {
  Automatic
  Push
  AccentPush
  DestructivePush
  Glass
  Capsule
  Toolbar
  Accessory
  Inline
  Borderless
  Filled
  Tinted
  Gray
  Plain
}

///|
pub impl Show for SystemBezel with fn output(self, logger) {
  match self {
    Automatic => logger.write_string("Automatic")
    Push => logger.write_string("Push")
    AccentPush => logger.write_string("AccentPush")
    DestructivePush => logger.write_string("DestructivePush")
    Glass => logger.write_string("Glass")
    Capsule => logger.write_string("Capsule")
    Toolbar => logger.write_string("Toolbar")
    Accessory => logger.write_string("Accessory")
    Inline => logger.write_string("Inline")
    Borderless => logger.write_string("Borderless")
    Filled => logger.write_string("Filled")
    Tinted => logger.write_string("Tinted")
    Gray => logger.write_string("Gray")
    Plain => logger.write_string("Plain")
  }
}

///|
pub fn SystemBezel::to_wire(self : SystemBezel) -> String {
  match self {
    Automatic => "automatic"
    Push => "push"
    AccentPush => "accent_push"
    DestructivePush => "destructive_push"
    Glass => "glass"
    Capsule => "capsule"
    Toolbar => "toolbar"
    Accessory => "accessory"
    Inline => "inline"
    Borderless => "borderless"
    Filled => "filled"
    Tinted => "tinted"
    Gray => "gray"
    Plain => "plain"
  }
}

///|
pub fn SystemBezel::to_system(self : SystemBezel) -> SystemBezel {
  self
}

///|
#derive(Eq, Debug)
pub(all) enum NativeDateMode {
  Date
  Time
  DateAndTime
}

///|
pub fn NativeDateMode::to_wire(self : NativeDateMode) -> String {
  match self {
    Date => "date"
    Time => "time"
    DateAndTime => "datetime"
  }
}

///|
pub fn NativeDateMode::to_code(self : NativeDateMode) -> Double {
  match self {
    Date => 0.0
    Time => 1.0
    DateAndTime => 2.0
  }
}

///|
pub fn SystemBezel::to_fabric(
  self : SystemBezel,
) -> @FabricStyle.SystemButtonBezel {
  match self {
    Automatic | Push | Gray => Push
    AccentPush | Filled => AccentPush
    DestructivePush => DestructivePush
    Glass | Tinted => Glass
    Capsule | Accessory | Inline => Capsule
    Toolbar => Toolbar
    Borderless | Plain => Borderless
  }
}

///|
fn SystemBezel::to_variant_token(self : SystemBezel) -> String? {
  match self {
    Automatic | Push => None
    AccentPush | Filled => Some("accent")
    DestructivePush => Some("destructive")
    Glass | Tinted => Some("glass")
    Capsule | Accessory | Inline => Some("capsule")
    Toolbar => Some("toolbar")
    Borderless | Plain => Some("borderless")
    Gray => Some("secondary")
  }
}

///|
fn system_chrome_wire(
  kind : @FabricStyle.SystemWidgetKind,
  control_size : SystemControlSize?,
) -> String {
  let sz : @FabricStyle.ControlSize? = match control_size {
    Some(s) => Some(s.to_fabric())
    None => None
  }
  @FabricStyle.encode_chrome_mode(
    @FabricStyle.ChromeMode::System(
      @FabricStyle.SystemChromeSpec::new(kind, control_size?=sz),
    ),
  )
}
