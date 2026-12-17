///|
/// One kernel event addressed to a guest node, already lowered to host values
/// so any engine can marshal it without knowing `UiHostCore`.
#derive(Eq)
pub(all) struct GuestEvent {
  node : Int32
  name : String
  args : Array[@HostValue.HostArg]
}

///|
/// What a JS engine may do to the native UI. Deliberately small:
/// - tree: create / insert / detach / destroy over kernel node ids;
/// - props: string-keyed values (`class` goes through the style engine);
/// - commands: the same host effects native apps issue (`native_focus`,
///   `scroll_into_view`, `motion_transaction`, `accessibility_announce`, …);
/// - events: pulled once per frame.
/// Text measurement, layout, styling, focus tracking and motion are the
/// kernel's job and are not part of this surface.
pub(open) trait GuestUi {
  fn root(Self) -> Int32
  fn create(Self, String) -> Result[Int32, @HostValue.HostError]
  fn set_prop(Self, Int32, String, @HostValue.HostArg) -> Result[
    Unit,
    @HostValue.HostError,
  ]
  fn unset_prop(Self, Int32, String) -> Result[Unit, @HostValue.HostError]
  fn insert_before(Self, Int32, Int32, Int32?) -> Result[
    Unit,
    @HostValue.HostError,
  ]
  fn detach(Self, Int32) -> Result[Unit, @HostValue.HostError]
  fn destroy(Self, Int32) -> Result[Unit, @HostValue.HostError]
  fn listen(Self, Int32, Bool) -> Result[Unit, @HostValue.HostError]
  fn command(Self, String, Int32?, String) -> Result[
    String,
    @HostValue.HostError,
  ]
  fn run_op(Self, String, Int32?, @HostValue.HostArg) -> Result[
    @HostValue.HostRet,
    @HostValue.HostError,
  ]
  fn drain_events(Self) -> Array[GuestEvent]
  fn flush(Self) -> Unit
}
