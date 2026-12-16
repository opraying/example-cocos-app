///|
/// Raw WinRT plumbing for WinUI 3 classes that `opraying/win32` 0.1.19 does
/// not project (`PasswordBox`, `NumberBox`, `CalendarDatePicker`,
/// `TimePicker`, `ColorPicker`, `Flyout`, `CompositionTarget`). The IIDs
/// and vtable slots come from `Microsoft.UI.Xaml.winmd` (WinUI 3); objects
/// are activated by class name and driven through `ComPtr` vtable calls,
/// the same way the generated bindings call the classes they do project.

///|
extern "C" fn c_frame_clock_attach(statics_raw : UInt64) -> Unit = "uin_winui3_frame_clock_attach"

///|
extern "C" fn c_frame_clock_kind() -> Int32 = "uin_winui3_frame_clock_kind"

///|
extern "C" fn c_hook_window(hwnd : UInt64, cb_id : Int32) -> Int32 = "uin_winui3_hook_window"

///|
extern "C" fn c_unhook_window(hwnd : UInt64) -> Unit = "uin_winui3_unhook_window"

///|
extern "C" fn c_window_dpi(hwnd : UInt64) -> UInt32 = "uin_winui3_window_dpi"

///|
extern "C" fn c_high_contrast() -> Int32 = "uin_winui3_high_contrast"

///|
extern "C" fn c_local_noon_ticks(y : Int32, m : Int32, d : Int32) -> Int64 = "uin_winui3_local_noon_ticks"

///|
extern "C" fn c_ticks_local_ymd(ticks : Int64) -> Int32 = "uin_winui3_ticks_local_ymd"

///|
fn winui3_iid(s : String) -> @Win32Runtime.Guid {
  match @Win32Runtime.Guid::parse(s) {
    Some(g) => g
    None => abort("winui3: bad IID literal \{s}")
  }
}

///|
let iid_activation_factory : @Win32Runtime.Guid = winui3_iid(
  "00000035-0000-0000-C000-000000000046",
)

///|
let iid_password_box : @Win32Runtime.Guid = winui3_iid(
  "6D3CCFF7-AAEE-5ADC-8298-33300FA119DA",
)

///|
let iid_number_box : @Win32Runtime.Guid = winui3_iid(
  "C18EB0E9-29FB-525D-ABBC-D6B2110F542E",
)

///|
let iid_calendar_date_picker : @Win32Runtime.Guid = winui3_iid(
  "E3D9FAA1-0FD0-5932-A6DB-FF00C003AC21",
)

///|
let iid_time_picker : @Win32Runtime.Guid = winui3_iid(
  "ED4BAA33-C240-5934-9229-82D37B26F846",
)

///|
let iid_color_picker : @Win32Runtime.Guid = winui3_iid(
  "AE72B24B-F93F-5A19-8CE4-A18B73C3356D",
)

///|
let iid_flyout : @Win32Runtime.Guid = winui3_iid(
  "D4A1EB7D-59B8-5DF9-87C3-BD5E3856923F",
)

///|
let iid_flyout_base : @Win32Runtime.Guid = winui3_iid(
  "BB6603BF-744D-5C31-A87D-744394634D77",
)

///|
let iid_composition_target_statics : @Win32Runtime.Guid = winui3_iid(
  "12A4BE6F-6DB1-5165-B622-D57AB782745B",
)

///|
/// `Windows.Foundation.IReference`1` (generic IID).
let iid_ireference_generic : @Win32Runtime.Guid = winui3_iid(
  "61C17706-2D65-11E0-9AE8-D48564015472",
)

///|
/// `IReference<Windows.Foundation.DateTime>`.
let iid_ireference_datetime : @Win32Runtime.Guid = @Win32Runtime.winrt_parameterized_iid(
  iid_ireference_generic,
  ["struct(Windows.Foundation.DateTime;i8)"],
)

// IPasswordBox

///|
const PASSWORD_BOX_GET_PASSWORD : Int32 = 6

///|
const PASSWORD_BOX_PUT_PASSWORD : Int32 = 7

///|
const PASSWORD_BOX_PUT_PLACEHOLDER : Int32 = 19

///|
const PASSWORD_BOX_ADD_PASSWORD_CHANGED : Int32 = 35

// INumberBox

///|
const NUMBER_BOX_PUT_MINIMUM : Int32 = 7

///|
const NUMBER_BOX_PUT_MAXIMUM : Int32 = 9

///|
const NUMBER_BOX_GET_VALUE : Int32 = 10

///|
const NUMBER_BOX_PUT_VALUE : Int32 = 11

///|
const NUMBER_BOX_PUT_SMALL_CHANGE : Int32 = 13

///|
const NUMBER_BOX_PUT_SPIN_PLACEMENT : Int32 = 37

///|
const NUMBER_BOX_ADD_VALUE_CHANGED : Int32 = 44

///|
/// `NumberBoxSpinButtonPlacementMode::Inline`.
const NUMBER_BOX_SPIN_INLINE : Int32 = 2

// ICalendarDatePicker

///|
const CALENDAR_DATE_PICKER_GET_DATE : Int32 = 6

///|
const CALENDAR_DATE_PICKER_PUT_DATE : Int32 = 7

///|
const CALENDAR_DATE_PICKER_ADD_DATE_CHANGED : Int32 = 44

// ITimePicker

///|
const TIME_PICKER_PUT_CLOCK_IDENTIFIER : Int32 = 11

///|
const TIME_PICKER_GET_TIME : Int32 = 14

///|
const TIME_PICKER_PUT_TIME : Int32 = 15

///|
const TIME_PICKER_ADD_TIME_CHANGED : Int32 = 20

// IColorPicker

///|
const COLOR_PICKER_GET_COLOR : Int32 = 6

///|
const COLOR_PICKER_PUT_COLOR : Int32 = 7

///|
const COLOR_PICKER_ADD_COLOR_CHANGED : Int32 = 44

// IFlyout

///|
const FLYOUT_PUT_CONTENT : Int32 = 7

// IReference<T>

///|
const IREFERENCE_GET_VALUE : Int32 = 6

///|
/// `IWindow::add_Closed` vtable slot.
const WINUI3_IWINDOW_ADD_CLOSED : Int32 = 20

///|
fn com_put_string(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
  s : String,
) -> Unit raise @Win32Runtime.Win32Failure {
  let h = @Win32Runtime.HString::from_string(s)
  defer h.delete()
  @Win32Runtime.check_hresult(p.call1(slot, h.raw_ptr()))
}

///|
fn com_get_string(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
) -> String raise @Win32Runtime.Win32Failure {
  let out = FixedArray::make(8, b'\x00')
  @Win32Runtime.check_hresult(p.call1(slot, @Win32Runtime.fixed_bytes_ptr(out)))
  let h = @Win32Runtime.HString::from_raw(
    @Win32Runtime.read_u64_le_fixed(out, 0),
  )
  defer h.delete()
  h.to_string()
}

///|
fn com_put_f64(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
  v : Double,
) -> Unit raise @Win32Runtime.Win32Failure {
  @Win32Runtime.check_hresult(
    p
    .callf_i64(slot, @Win32Runtime.f64_arg(v), 0UL, 0UL, 0UL, 0UL, 0UL, 1)
    .to_int(),
  )
}

///|
fn com_get_f64(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
) -> Double raise @Win32Runtime.Win32Failure {
  let out = FixedArray::make(8, b'\x00')
  @Win32Runtime.check_hresult(p.call1(slot, @Win32Runtime.fixed_bytes_ptr(out)))
  @Win32Runtime.read_u64_le_fixed(out, 0).reinterpret_as_double()
}

///|
/// Pass a 4-byte enum / `Windows.UI.Color` / 8-byte `TimeSpan` by value.
fn com_put_u64(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
  v : UInt64,
) -> Unit raise @Win32Runtime.Win32Failure {
  @Win32Runtime.check_hresult(p.call1(slot, v))
}

///|
fn com_get_i64(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
) -> Int64 raise @Win32Runtime.Win32Failure {
  let out = FixedArray::make(8, b'\x00')
  @Win32Runtime.check_hresult(p.call1(slot, @Win32Runtime.fixed_bytes_ptr(out)))
  @Win32Runtime.read_i64_le_fixed(out, 0)
}

///|
fn com_get_u32(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
) -> UInt32 raise @Win32Runtime.Win32Failure {
  let out = FixedArray::make(8, b'\x00')
  @Win32Runtime.check_hresult(p.call1(slot, @Win32Runtime.fixed_bytes_ptr(out)))
  @Win32Runtime.read_u32_le_fixed(out, 0)
}

///|
fn com_put_ptr(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
  v : @Win32Runtime.ComPtr,
) -> Unit raise @Win32Runtime.Win32Failure {
  defer @Win32Runtime.keep_alive_com(v)
  @Win32Runtime.check_hresult(p.call1(slot, v.raw()))
}

///|
fn com_get_ptr(
  p : @Win32Runtime.ComPtr,
  slot : Int32,
) -> @Win32Runtime.ComPtr? raise @Win32Runtime.Win32Failure {
  let out = FixedArray::make(8, b'\x00')
  @Win32Runtime.check_hresult(p.call1(slot, @Win32Runtime.fixed_bytes_ptr(out)))
  @Win32Runtime.ComPtr::from_raw(@Win32Runtime.read_u64_le_fixed(out, 0))
}

///|
/// Activate `class_name` and query `iid` (the default interface). The
/// lifted controls (`NumberBox`, `ColorPicker`) are composable and answer
/// `IActivationFactory::ActivateInstance` with `E_NOTIMPL`; those go
/// through `factory_iid`'s `CreateInstance(null, &inner, &value)` (slot 6).
fn activate_as(
  class_name : String,
  iid : @Win32Runtime.Guid,
  factory_iid? : @Win32Runtime.Guid,
) -> (@Win32Runtime.ComPtr, @Win32Runtime.ComPtr) raise @Win32Runtime.Win32Failure {
  let raw = match factory_iid {
    None => @Roapi.ro_activate_instance(class_name)
    Some(fiid) => {
      let f = @Roapi.ro_get_activation_factory(class_name, fiid)
      defer ignore(f.release())
      let inner = FixedArray::make(8, b'\x00')
      let out = FixedArray::make(8, b'\x00')
      @Win32Runtime.check_hresult(
        f.call3(
          WINUI3_FACTORY_CREATE_INSTANCE,
          0UL,
          @Win32Runtime.fixed_bytes_ptr(inner),
          @Win32Runtime.fixed_bytes_ptr(out),
        ),
      )
      // No outer object: the inner (non-delegating) reference is a second
      // reference to the same object.
      match
        @Win32Runtime.ComPtr::from_raw(
          @Win32Runtime.read_u64_le_fixed(inner, 0),
        ) {
        Some(i) => ignore(i.release())
        None => ()
      }
      match
        @Win32Runtime.ComPtr::from_raw(@Win32Runtime.read_u64_le_fixed(out, 0)) {
        Some(v) => v
        None => @Win32Runtime.raise_hresult(-2147467261) // E_POINTER
      }
    }
  }
  (raw, raw.query_interface(iid))
}

///|
#borrow(iid)
extern "C" fn c_subscribe_event_iid(
  iface_raw : UInt64,
  add_slot : Int32,
  cb_id : Int32,
  iid : Bytes,
) -> Int64 = "uin_winui3_subscribe_event_iid"

///|
/// `TypedEventHandler<IInspectable, WindowEventArgs>`: `Window.Closed`
/// queries its handler for this IID before invoking it.
let iid_window_closed_handler : @Win32Runtime.Guid = @Win32Runtime.winrt_parameterized_iid(
  winui3_iid("9DE1C534-6AE1-11E0-84E1-18A905BCC53F"),
  [
    "cinterface(IInspectable)", "rc(Microsoft.UI.Xaml.WindowEventArgs;{1140827c-fe0a-5268-bc2b-f4492c2ccb49})",
  ],
)

///|
/// `I<Class>Factory::CreateInstance` of a composable WinUI class.
const WINUI3_FACTORY_CREATE_INSTANCE : Int32 = 6

///|
let iid_number_box_factory : @Win32Runtime.Guid = winui3_iid(
  "6B81F3CB-45A4-5D19-9BBB-A9FE4656AC4D",
)

///|
let iid_color_picker_factory : @Win32Runtime.Guid = winui3_iid(
  "72C350E2-0A20-5B9B-AC54-633B97D7FFDE",
)

///|
/// Whether the WinUI runtime can activate `class_name` (checked once per
/// surface before a native system view is registered).
fn winui3_class_available(class_name : String) -> Bool {
  try {
    let f = @Roapi.ro_get_activation_factory(class_name, iid_activation_factory)
    ignore(f.release())
    true
  } catch {
    _ => false
  }
}

///|
/// `Windows.UI.Color` passed by value: bytes `{A, R, G, B}` little-endian.
fn winui3_color_u32(a : Int32, r : Int32, g : Int32, b : Int32) -> UInt32 {
  (a.land(255) | (r.land(255) << 8) | (g.land(255) << 16) | (b.land(255) << 24)).reinterpret_as_uint()
}

///|
/// `"#rrggbb"` for a `Windows.UI.Color` read back by value (alpha dropped).
fn winui3_hex_from_color_u32(c : UInt32) -> String {
  let v = c.reinterpret_as_int()
  @UiHostCore.hex_color_from_channels(
    (v >> 8).land(255),
    (v >> 16).land(255),
    (v >> 24).land(255),
  )
}

///|
/// `FILETIME` ticks (100 ns since 1601-01-01 UTC) per epoch millisecond.
const WINUI3_TICKS_PER_MS : Int64 = 10000L

///|
/// `TimePicker.Time` (a `TimeSpan` in ticks) for the UTC time of day of
/// the epoch-ms wire value.
fn winui3_time_of_day_ticks(epoch_ms : Double) -> Int64 {
  let (_, _, _, h, mi) = @UiHostCore.date_wire_fields(epoch_ms)
  (h * 60 + mi).to_int64() * 60L * 1000L * WINUI3_TICKS_PER_MS
}

///|
/// Replace the time of day of `epoch_ms` with `TimePicker.Time` ticks.
fn winui3_with_time_of_day(epoch_ms : Double, time_ticks : Int64) -> Double? {
  let (y, m, d, _, _) = @UiHostCore.date_wire_fields(epoch_ms)
  let minutes = (time_ticks / (60L * 1000L * WINUI3_TICKS_PER_MS)).to_int()
  @UiHostCore.date_from_wire_fields(y, m, d, minutes / 60 % 24, minutes % 60)
}

///|
/// Replace the date of `epoch_ms` with `ymd` (`y * 10000 + m * 100 + d`).
fn winui3_with_date(epoch_ms : Double, ymd : Int32) -> Double? {
  if ymd <= 0 {
    return None
  }
  let (_, _, _, h, mi) = @UiHostCore.date_wire_fields(epoch_ms)
  @UiHostCore.date_from_wire_fields(
    ymd / 10000,
    ymd / 100 % 100,
    ymd % 100,
    h,
    mi,
  )
}
