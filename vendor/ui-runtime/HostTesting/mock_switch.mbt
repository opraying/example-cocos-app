///|
priv struct MockSwitchState {
  mut checked : Bool
  mut controlled : Bool
  mut disabled : Bool
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
/// Register the headless testing System `Switch` view (`ui:custom:switch`) on
/// `host` and `session` with `controlled_props=["checked"]` and
/// `get_checked` / `set_checked` commands (parity with native backends).
pub fn register_switch_view(
  host : MockNativeHost,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  let states : Map[Int32, MockSwitchState] = Map([])
  let spec : @UiHostCore.HostCustomViewSpec[Int32] = @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let id = host.alloc_custom_node("switch")
      states[id] = {
        checked: false,
        controlled: false,
        disabled: false,
        emit: None,
      }
      id
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        Checked(b) => {
          st.controlled = true
          st.checked = b
        }
        Disabled(b) => st.disabled = b
        _ => ()
      }
    },
    measure_leaf=fn(_id, _aw, _ah) { (44.0, 24.0) },
    run_command=fn(id, name, arg) {
      guard states.get(id) is Some(st) else {
        return Err("switch: unknown view id \{id}")
      }
      match name {
        "get_checked" => Ok(Bool(st.checked))
        "set_checked" => {
          let b = match arg {
            Bool(v) => v
            _ => return Err("switch: set_checked expects a Bool argument")
          }
          if st.disabled {
            return Ok(Bool(st.checked))
          }
          if !st.controlled {
            st.checked = b
          }
          match st.emit {
            Some(emit) => emit(ChangeBool(b))
            None => ()
          }
          Ok(Bool(st.checked))
        }
        _ => Err("switch: unknown command \{name}")
      }
    },
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
    controlled_props=["checked"],
  )
  @UiHost.define_native_component(host, Some(session), "switch", spec)
}
