/// - **Overlay**: data-only — Direct `@UiHostCore` re-exports (`HostOps`, `HostProp`, `HostCustomViewSpec`, `HostEvent`, `HostMotionOps`, `HostPropValue`) plus `@Ui.PropValue` <-> `@UiHostCore.HostPropValue` converters.

///|
pub using @UiHostCore {
  type HostProp,
  type HostCustomViewSpec,
  type HostEvent,
  type HostPropValue,
  TRACKED_STATE_HOVERED,
  TRACKED_STATE_PRESSED,
  TRACKED_STATE_FOCUSED,
  dyn_prop_key,
}

///|
pub using @UiHost {type HostOps, type HostMotionOps}

///|
pub type NativeEvent = @UiHostCore.HostEvent

///|
pub type MotionOps[Node] = @UiHost.HostMotionOps[Node]

///|
pub type NativeProp = @UiHostCore.HostProp

///|
pub type CustomViewSpec[Node] = @UiHostCore.HostCustomViewSpec[Node]

///|
/// Convert `@Ui.PropValue` to `@UiHostCore.HostPropValue`.
pub fn to_host_prop_value(v : @Ui.PropValue) -> @UiHostCore.HostPropValue {
  match v {
    Str(s) => Str(s)
    Num(n) => Num(n)
    Bool(b) => Bool(b)
    Bytes(bs) => Bytes(bs)
  }
}

///|
/// Convert `@UiHostCore.HostPropValue` to `@Ui.PropValue`.
pub fn from_host_prop_value(v : @UiHostCore.HostPropValue) -> @Ui.PropValue {
  match v {
    Str(s) => Str(s)
    Num(n) => Num(n)
    Bool(b) => Bool(b)
    Bytes(bs) => Bytes(bs)
  }
}
