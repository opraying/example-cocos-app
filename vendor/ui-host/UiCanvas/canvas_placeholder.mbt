///|
/// Placeholder `ui:custom:canvas` for a backend that has no 2D canvas
/// renderer yet. `create_label(text)` makes a host label node that says the
/// canvas is unavailable (`label`); it takes the canvas's `width` / `height` props as
/// its size (layout still wins), so the page keeps its shape instead of
/// collapsing an unknown zero-size view. Draw commands are accepted and
/// report 0 ops; `stats` names the backend as `<backend>-unavailable`;
/// `readback_rgba` fails.
pub fn canvas_placeholder_spec(
  backend~ : String,
  label~ : String,
  create_label~ : (String) -> Int32,
  destroy_node~ : (Int32) -> Unit,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let sizes : Map[Int32, (Double, Double)] = Map([])
  let frames : Map[Int32, (Double, Double)] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let id = create_label(label)
      sizes[id] = (0.0, 0.0)
      id
    },
    set_prop=fn(id, prop) {
      let (w, h) = sizes.get(id).unwrap_or((0.0, 0.0))
      match prop {
        Width(n) | CustomProp("width", Num(n)) => sizes[id] = (n, h)
        Height(n) | CustomProp("height", Num(n)) => sizes[id] = (w, n)
        _ => ()
      }
    },
    unset_prop=fn(id, key) {
      let (w, h) = sizes.get(id).unwrap_or((0.0, 0.0))
      match key {
        "width" => sizes[id] = (0.0, h)
        "height" => sizes[id] = (w, 0.0)
        _ => ()
      }
    },
    measure_leaf=fn(id, _aw, _ah) {
      let (w, h) = sizes.get(id).unwrap_or((0.0, 0.0))
      (w.max(0.0), h.max(0.0))
    },
    set_frame=fn(id, _x, _y, w, h) { frames[id] = (w, h) },
    run_command=fn(id, name, _arg) {
      match name {
        "set_batch" | "flush" => Ok(Num(0.0))
        "clear" => Ok(Bool(true))
        "stats" => {
          let (pw, ph) = sizes.get(id).unwrap_or((0.0, 0.0))
          let (lw, lh) = frames.get(id).unwrap_or((0.0, 0.0))
          let (w, h) = canvas_effective_size(lw, lh, pw, ph)
          Ok(Str(canvas_stats_json("\{backend}-unavailable", w, h, 1.0, 0, 0)))
        }
        _ => Err("ui:custom:canvas has no renderer on \{backend}")
      }
    },
    destroy=fn(id) {
      sizes.remove(id)
      frames.remove(id)
      destroy_node(id)
    },
    should_recycle=fn(_id) { false },
  )
}
