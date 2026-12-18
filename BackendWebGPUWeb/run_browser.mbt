///|
/// Browser application host for `GpuBrowser`: `requestAnimationFrame`
/// frame loop (the web's display-link), DOM pointer/keyboard input,
/// and window resize. Mirrors the native `run_game` contract.

///|
extern "js" fn bw_request_frame(cb : (Double) -> Unit) -> Unit =
  #|(cb) => {
  #|  const f = (t) => { cb(t); requestAnimationFrame(f); };
  #|  requestAnimationFrame(f);
  #|}

///|
extern "js" fn bw_add_pointer_listeners(
  el : @JsRuntime.Any,
  on_down : (Double, Double) -> Unit,
  on_move : (Double, Double) -> Unit,
  on_up : (Double, Double) -> Unit,
) -> Unit =
  #|(el, down, move, up) => {
  #|  const pos = (e) => { const r = el.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
  #|  el.addEventListener("pointerdown", e => { const p = pos(e); down(p[0], p[1]); });
  #|  el.addEventListener("pointermove", e => { const p = pos(e); move(p[0], p[1]); });
  #|  el.addEventListener("pointerup", e => { const p = pos(e); up(p[0], p[1]); });
  #|  el.addEventListener("pointercancel", e => { const p = pos(e); up(p[0], p[1]); });
  #|}

///|
extern "js" fn bw_add_key_listeners(
  on_down : (String, Bool) -> Unit,
  on_up : (String) -> Unit,
) -> Unit =
  #|(down, up) => {
  #|  window.addEventListener("keydown", e => down(e.key, !!e.repeat));
  #|  window.addEventListener("keyup", e => up(e.key));
  #|}

///|
extern "js" fn bw_add_resize_listener(
  on_resize : (Double, Double, Double) -> Unit,
) -> Unit =
  #|(cb) => {
  #|  const fire = () => cb(window.innerWidth, window.innerHeight, window.devicePixelRatio || 1);
  #|  fire();
  #|  window.addEventListener("resize", fire);
  #|}

///|
fn browser_key(name : String) -> @input.Key {
  match name {
    "Escape" => @input.Escape
    "Enter" => @input.Enter
    "ArrowLeft" => @input.Left
    "ArrowRight" => @input.Right
    "ArrowUp" => @input.Up
    "ArrowDown" => @input.Down
    "Tab" => @input.Tab
    "Backspace" => @input.Backspace
    "Shift" => @input.Shift
    "Control" => @input.Control
    "Alt" => @input.Alt
    " " => @input.Space
    _ =>
      match name.to_lower().iter().next() {
        Some(ch) if name.length() == 1 => @input.Char(ch)
        _ => @input.Other(name)
      }
  }
}

///|
/// Run a `Director` on the page: forwards DOM input, keeps the camera
/// fitted to `design`, ticks on `requestAnimationFrame`, and presents
/// through the browser WebGPU executor. `seconds > 0` stops stepping
/// after that many seconds (smoke runs; the page stays open).
pub fn[E] run_game(
  gpu : GpuBrowser,
  director : @director.Director[E],
  design~ : @math.Size,
  clear~ : @math.Color = @math.black,
  seconds~ : Double = 0.0,
) -> Unit {
  @core.prepare_with(gpu.viewport(), director, design~)
  let last = Ref(0.0)
  let started = Ref(0.0)
  let stopped = Ref(false)
  bw_add_pointer_listeners(
    gpu.canvas_el,
    // The JS listeners already report canvas-relative coords with a
    // top-left origin (y down) — exactly the screen-point convention
    // Camera2D::screen_to_world expects (it performs the flip).
    (x, y) => director.post(@input.PointerDown(id=0, pos=@math.Vec2(x, y))),
    (x, y) => director.post(@input.PointerMove(id=0, pos=@math.Vec2(x, y))),
    (x, y) => director.post(@input.PointerUp(id=0, pos=@math.Vec2(x, y))),
  )
  bw_add_key_listeners(
    (key, repeat) => director.post(@input.KeyDown(browser_key(key), repeat~)),
    key => director.post(@input.KeyUp(browser_key(key))),
  )
  bw_add_resize_listener((w, h, dpr) => gpu.sync_size(w, h, dpr))
  bw_request_frame(ts => {
    if stopped.val {
      return
    }
    if started.val == 0.0 {
      started.val = ts
      last.val = ts
    }
    let dt = ((ts - last.val) / 1000.0).min(0.25).max(0.0)
    last.val = ts
    @core.frame_with(gpu.viewport(), director, design~, clear~, dt~, submit=plan => {
      gpu.submit(plan)
    })
    if seconds > 0.0 && (ts - started.val) / 1000.0 >= seconds {
      stopped.val = true
      println("GpuBrowser: smoke stop after limit")
      ()
    }
  })
}
