///|
/// Orbit Defender: a lane-defense mini-game exercising the full
/// engine+host stack (Director scripts/actions, input polling incl.
/// the gamepad API, synthesized SFX/music through the injectable
/// `@game.AudioDriver` seam, procedural pixel textures, and a caps
/// video attract splash). Enemies stream in from the right along
/// five lanes; the player ship — drag, WASD/arrows, or the left
/// stick — shoots them down before they breach the left edge.
///
/// States: Menu (video splash behind the title) -> Playing <->
/// Paused (P / gamepad Start; freezes the director) -> GameOver ->
/// restart. M mutes (like the fireworks hint). Esc is handled by
/// the host shells (back to menu / quit), not by the game.

///|
pub let defender_design : @math.Size = { width: 960, height: 640, }

///|
#derive(Eq)
priv enum DefState {
  Menu
  Playing
  Paused
  GameOver
}

///|
priv struct DefArt {
  ship : @scene.Image
  drone : @scene.Image
  weaver : @scene.Image
  brute : @scene.Image
  bullet : @scene.Image
  glow : @scene.Image
}

///|
priv struct DefSfx {
  audio : &@game.AudioDriver
  shoot : @audio.Sound
  explosion : @audio.Sound
  hit : @audio.Sound
  pluck : @audio.Sound
}

///|
priv struct Enemy {
  node : @scene.NodeId
  mut hp : Int32
  radius : Double
  score : Int32
  tint : @math.Color
  mut flash : Double
  mut dead : Bool
}

///|
priv struct Bullet {
  node : @scene.NodeId
  mut dead : Bool
}

///|
priv struct HudLabel {
  node : @scene.NodeId
  label : @text.Label
}

///|
priv struct DefCtx {
  d : @director.Director[Unit]
  art : DefArt
  sfx : DefSfx
  rng : @random.Rand
  state : Ref[DefState]
  score : Ref[Int32]
  lives : Ref[Int32]
  wave : Ref[Int32]
  spawned : Ref[Int32]
  spawn_t : Ref[Double]
  fire_cd : Ref[Double]
  invuln : Ref[Double]
  enter_t : Ref[Double]
  banner_t : Ref[Double]
  music_t : Ref[Double]
  music_idx : Ref[Int32]
  dragging : Ref[Bool]
  drag_pos : Ref[@math.Vec2]
  muted : Ref[Bool]
  enemies : Ref[Array[Enemy]]
  bullets : Ref[Array[Bullet]]
  ship : @scene.NodeId
  hud : HudLabel
  title : HudLabel
  subtitle : HudLabel
  hint : HudLabel
  start_hint : HudLabel
  banner : HudLabel
  video_node : @scene.NodeId?
}

///|
/// --- Pure wave tables (unit-tested in defender_wbtest.mbt) ---

///|
pub fn defender_wave_budget(wave : Int32) -> Int32 {
  5 + 3 * (if wave < 1 { 1 } else { wave })
}

///|
pub fn defender_spawn_interval(wave : Int32) -> Double {
  (1.35 - 0.07 * wave.to_double()).max(0.55)
}

///|
/// Enemy score/speed scalars per wave (before per-kind factors).
pub fn defender_wave_speed(wave : Int32) -> Double {
  80.0 + 7.0 * wave.to_double()
}

///|
/// --- Procedural pixel textures ---
///
/// A tiny RGBA pixel buffer drawn into with rects/circles/per-pixel
/// shape tests, then uploaded via `TextureHost::create_texture`.
/// Shapes are drawn near-white and tinted per instance via the
/// node color (enemy kinds, bullets, hit flashes).

///|
priv struct PixBuf {
  w : Int32
  h : Int32
  data : FixedArray[Byte]
}

///|
fn pix_new(w : Int32, h : Int32) -> PixBuf {
  { w, h, data: FixedArray::make(w * h * 4, b'\x00'), }
}

///|
fn pix_set(buf : PixBuf, x : Int32, y : Int32, c : @math.Color) -> Unit {
  if x < 0 || y < 0 || x >= buf.w || y >= buf.h {
    return
  }
  let i = (y * buf.w + x) * 4
  buf.data[i] = (c.r.clamp(min=0.0, max=1.0) * 255.0).to_int().to_byte()
  buf.data[i + 1] = (c.g.clamp(min=0.0, max=1.0) * 255.0).to_int().to_byte()
  buf.data[i + 2] = (c.b.clamp(min=0.0, max=1.0) * 255.0).to_int().to_byte()
  buf.data[i + 3] = (c.a.clamp(min=0.0, max=1.0) * 255.0).to_int().to_byte()
}

///|
fn pix_rect(
  buf : PixBuf,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
  c : @math.Color,
) -> Unit {
  for row in 0..<h {
    for col in 0..<w {
      pix_set(buf, x + col, y + row, c)
    }
  }
}

///|
fn pix_circle(
  buf : PixBuf,
  cx : Int32,
  cy : Int32,
  r : Int32,
  c : @math.Color,
) -> Unit {
  for row in 0..<=(2 * r) {
    for col in 0..<=(2 * r) {
      let xx = cx - r + col
      let yy = cy - r + row
      let dx = (xx - cx).to_double()
      let dy = (yy - cy).to_double()
      if dx * dx + dy * dy <= r.to_double() * r.to_double() {
        pix_set(buf, xx, yy, c)
      }
    }
  }
}

///|
fn pix_bytes(buf : PixBuf) -> Bytes {
  Bytes::makei(buf.w * buf.h * 4, i => buf.data[i])
}

///|
fn rgb8(r : Int32, g : Int32, b : Int32) -> @math.Color {
  @math.Color::rgb8(r, g, b)
}

///|
/// Player ship, nose pointing +x (48x36): tapered hull, tail wings,
/// cockpit dome, and an engine flame at the tail.
fn ship_pixels() -> Bytes {
  let buf = pix_new(48, 36)
  let hull = rgb8(205, 225, 250)
  let shade = rgb8(120, 150, 200)
  let dark = rgb8(70, 95, 140)
  // Tapered hull: vertical half-span shrinks toward nose and tail.
  for x in 0..<48 {
    let u = x.to_double() / 47.0
    let half = 2.0 + 13.0 * (1.0 - (u - 0.35).abs() * 1.6).max(0.0)
    for y in 0..<36 {
      let dy = (y - 18).to_double().abs()
      if dy <= half {
        pix_set(buf, x, y, if y > 18 { shade } else { hull })
      }
    }
  }
  // Tail wings and spine.
  pix_rect(buf, 1, 1, 13, 5, dark)
  pix_rect(buf, 1, 30, 13, 5, dark)
  pix_rect(buf, 4, 15, 30, 6, shade)
  // Engine flame + cockpit dome.
  pix_circle(buf, 3, 18, 4, rgb8(255, 150, 60))
  pix_circle(buf, 31, 18, 5, rgb8(140, 240, 255))
  pix_circle(buf, 33, 16, 2, @math.white)
  pix_bytes(buf)
}

///|
/// Round drone (36x36): pod body, darker core ring, glowing eye.
fn drone_pixels() -> Bytes {
  let buf = pix_new(36, 36)
  pix_circle(buf, 18, 18, 14, rgb8(230, 230, 240))
  pix_circle(buf, 18, 18, 9, rgb8(140, 145, 170))
  pix_circle(buf, 14, 18, 4, rgb8(255, 255, 255))
  pix_rect(buf, 2, 8, 6, 4, rgb8(100, 105, 130))
  pix_rect(buf, 2, 24, 6, 4, rgb8(100, 105, 130))
  pix_rect(buf, 28, 8, 6, 4, rgb8(100, 105, 130))
  pix_rect(buf, 28, 24, 6, 4, rgb8(100, 105, 130))
  pix_bytes(buf)
}

///|
/// Diamond weaver (36x36): fast, tougher than a drone.
fn weaver_pixels() -> Bytes {
  let buf = pix_new(36, 36)
  for y in 0..<36 {
    for x in 0..<36 {
      let d = (x - 18).abs() + (y - 18).abs()
      if d <= 15 {
        pix_set(buf, x, y, rgb8(220, 220, 245))
      }
      if d <= 8 {
        pix_set(buf, x, y, rgb8(130, 130, 165))
      }
    }
  }
  pix_circle(buf, 18, 18, 3, rgb8(255, 255, 255))
  pix_bytes(buf)
}

///|
/// Armored brute (52x52): heavy ring hull around a bright core.
fn brute_pixels() -> Bytes {
  let buf = pix_new(52, 52)
  pix_circle(buf, 26, 26, 22, rgb8(225, 225, 240))
  pix_circle(buf, 26, 26, 16, rgb8(150, 150, 175))
  pix_circle(buf, 26, 26, 9, rgb8(200, 200, 220))
  pix_circle(buf, 26, 26, 5, @math.white)
  pix_rect(buf, 0, 10, 8, 6, rgb8(110, 110, 140))
  pix_rect(buf, 44, 10, 8, 6, rgb8(110, 110, 140))
  pix_rect(buf, 0, 36, 8, 6, rgb8(110, 110, 140))
  pix_rect(buf, 44, 36, 8, 6, rgb8(110, 110, 140))
  pix_bytes(buf)
}

///|
/// Bullet capsule (18x8), bright core.
fn bullet_pixels() -> Bytes {
  let buf = pix_new(18, 8)
  pix_rect(buf, 0, 2, 18, 4, rgb8(255, 220, 130))
  pix_circle(buf, 3, 4, 3, rgb8(255, 220, 130))
  pix_circle(buf, 15, 4, 3, rgb8(255, 220, 130))
  pix_rect(buf, 3, 3, 12, 2, @math.white)
  pix_bytes(buf)
}

///|
fn make_defender_art(gpu : &@core.TextureHost) -> DefArt {
  let img = (w : Int32, h : Int32, px : Bytes) => {
    @scene.Image(
      gpu.create_texture(w, h, px),
      @math.Size(w.to_double(), h.to_double()),
    )
  }
  {
    ship: img(48, 36, ship_pixels()),
    drone: img(36, 36, drone_pixels()),
    weaver: img(36, 36, weaver_pixels()),
    brute: img(52, 52, brute_pixels()),
    bullet: @scene.Image(
      gpu.create_texture(18, 8, bullet_pixels()),
      @math.Size(18, 8),
      blend=Additive,
    ),
    glow: @scene.Image(
      gpu.create_texture(32, 32, @common.glow_pixels(32)),
      @math.Size(32, 32),
      blend=Additive,
    ),
  }
}

///|
/// --- Synthesized SFX + music pluck (`@audio.synth`) ---

///|
fn defender_sfx(audio : &@game.AudioDriver) -> DefSfx {
  let shoot = audio.create_pcm(
    @audio.synth([
      (
        0.0,
        @audio.Tone(
          Square,
          freq=920.0,
          end_freq=240.0,
          curve=Exp,
          duration=0.09,
          adsr=@audio.Adsr(attack=0.002, decay=0.04, sustain=0.2, release=0.04),
          gain=0.15,
          duty=0.3,
        ),
      ),
    ]),
  )
  let explosion = audio.create_pcm(
    @audio.synth([
      (
        0.0,
        @audio.Tone(
          Sine,
          freq=150.0,
          end_freq=36.0,
          curve=Exp,
          duration=0.34,
          adsr=@audio.Adsr(attack=0.003, decay=0.1, sustain=0.3, release=0.2),
          gain=0.55,
        ),
      ),
      (
        0.0,
        @audio.Tone(
          Noise,
          duration=0.4,
          adsr=@audio.Adsr(attack=0.002, decay=0.14, sustain=0.2, release=0.24),
          gain=0.5,
          lowpass=520.0,
          seed=777UL,
        ),
      ),
    ]),
  )
  let hit = audio.create_pcm(
    @audio.synth([
      (
        0.0,
        @audio.Tone(
          Saw,
          freq=210.0,
          end_freq=55.0,
          curve=Exp,
          duration=0.22,
          adsr=@audio.Adsr(attack=0.004, decay=0.07, sustain=0.35, release=0.12),
          gain=0.4,
        ),
      ),
      (
        0.0,
        @audio.Tone(
          Noise,
          duration=0.18,
          adsr=@audio.Adsr(attack=0.002, decay=0.06, sustain=0.2, release=0.1),
          gain=0.3,
          lowpass=900.0,
          seed=913UL,
        ),
      ),
    ]),
  )
  let pluck = audio.create_pcm(
    @audio.synth([
      (
        0.0,
        @audio.Tone(
          Triangle,
          freq=440.0,
          duration=0.28,
          adsr=@audio.Adsr(attack=0.005, decay=0.08, sustain=0.3, release=0.16),
          gain=0.16,
        ),
      ),
      (
        0.0,
        @audio.Tone(
          Sine,
          freq=880.0,
          duration=0.2,
          adsr=@audio.Adsr(attack=0.005, decay=0.06, sustain=0.2, release=0.1),
          gain=0.05,
        ),
      ),
    ]),
  )
  { audio, shoot, explosion, hit, pluck, }
}

///|
fn pan_for(x : Double) -> Double {
  (x / defender_design.width * 2.0 - 1.0).clamp(min=-1.0, max=1.0) * 0.6
}

///|
/// --- Scene dressing: sky, stars, splash video, labels ---

///|
fn spawn_hud(
  font : @text.FontFace,
  scene : @scene.Scene,
  text : String,
  pos : @math.Vec2,
  color : @math.Color,
) -> HudLabel {
  let (node, label) = font.spawn(scene, text, pos~, color~, z=30)
  { node, label, }
}

///|
fn set_hud_text(ctx : DefCtx, hud : HudLabel, text : String) -> Unit {
  hud.label.set_text(ctx.d.scene, hud.node, text)
}

///|
fn set_hud_visible(ctx : DefCtx, hud : HudLabel, vis : Bool) -> Unit {
  ctx.d.scene.node(hud.node).set_visible(vis)
}

///|
fn sync_hud(ctx : DefCtx) -> Unit {
  let mute = if ctx.muted.val { "  MUTED" } else { "" }
  set_hud_text(
    ctx,
    ctx.hud,
    "SCORE \{ctx.score.val}  LIVES \{ctx.lives.val}  WAVE \{ctx.wave.val}\{mute}",
  )
}

///|
fn refresh_banner(ctx : DefCtx) -> Unit {
  match ctx.state.val {
    Paused => {
      set_hud_text(ctx, ctx.banner, "PAUSED - P / START TO RESUME")
      set_hud_visible(ctx, ctx.banner, true)
    }
    GameOver => {
      set_hud_text(ctx, ctx.banner, "GAME OVER - SCORE \{ctx.score.val}")
      set_hud_visible(ctx, ctx.banner, true)
    }
    Menu => set_hud_visible(ctx, ctx.banner, false)
    Playing => set_hud_visible(ctx, ctx.banner, ctx.banner_t.val > 0.0)
  }
}

///|
fn set_menu_layer(ctx : DefCtx, in_menu : Bool) -> Unit {
  match ctx.video_node {
    Some(n) => ctx.d.scene.node(n).set_visible(in_menu)
    None => ()
  }
  set_hud_visible(ctx, ctx.title, in_menu)
  set_hud_visible(ctx, ctx.subtitle, in_menu)
  set_hud_visible(ctx, ctx.hint, in_menu)
  set_hud_visible(ctx, ctx.start_hint, in_menu)
}

///|
/// Explosion particles: a flash plus sparks on concurrent actions
/// (the fireworks burst pattern), self-removing.
fn explode(
  ctx : DefCtx,
  at : @math.Vec2,
  color : @math.Color,
  big : Bool,
) -> Unit {
  let d = ctx.d
  let flash = d.scene.spawn(visual=Sprite(ctx.art.glow), pos=at, color~, z=25)
  d.scene.node(flash).set_scale(v(2.5, 2.5))
  let _ = d.run(
    flash,
    (Eased(Out(Quad), FadeTo(0, dur=0.3)) | ScaleTo(v(5, 5), dur=0.3)) +
    RemoveSelf,
  )
  let n = if big { 26 } else { 13 }
  for _ in 0..<n {
    let angle = ctx.rng.double(max=2.0 * @libm.PI)
    let speed = ctx.rng.double(min=35, max=if big { 220.0 } else { 150.0 })
    let dir = v(@libm.cos(angle), @libm.sin(angle))
    let life = ctx.rng.double(min=0.35, max=0.75)
    let spark = d.scene.spawn(visual=Sprite(ctx.art.glow), pos=at, color~, z=25)
    d.scene.node(spark).set_scale(v(0.6, 0.6))
    let _ = d.run(
      spark,
      (
        Eased(Out(Expo), MoveBy(dir.scale(speed), dur=life)) |
        Eased(In(Quad), FadeTo(0, dur=life)) |
        ScaleTo(v(0.1, 0.1), dur=life)
      ) +
      RemoveSelf,
    )
  }
}

///|
/// --- Game flow ---

///|
fn clear_entities(ctx : DefCtx) -> Unit {
  for e in ctx.enemies.val {
    if ctx.d.scene.is_alive(e.node) {
      ctx.d.scene.destroy(e.node)
    }
  }
  ctx.enemies.val = []
  for b in ctx.bullets.val {
    if ctx.d.scene.is_alive(b.node) {
      ctx.d.scene.destroy(b.node)
    }
  }
  ctx.bullets.val = []
}

///|
fn start_game(ctx : DefCtx) -> Unit {
  clear_entities(ctx)
  ctx.score.val = 0
  ctx.lives.val = 3
  ctx.wave.val = 1
  ctx.spawned.val = 0
  ctx.spawn_t.val = 0.6
  ctx.fire_cd.val = 0.0
  ctx.invuln.val = 0.0
  ctx.enter_t.val = 0.65
  ctx.dragging.val = false
  ctx.state.val = Playing
  // Ship swoops in from off-screen (Eased MoveTo entrance).
  let ship = ctx.d.scene.node(ctx.ship)
  ship.set_visible(true)
  ship.set_opacity(1.0)
  ship.set_pos(v(-70, 320))
  let _ = ctx.d.run(ctx.ship, Eased(Out(Quad), MoveTo(v(150, 320), dur=0.6)))
  set_menu_layer(ctx, false)
  set_hud_visible(ctx, ctx.hud, true)
  set_hud_text(ctx, ctx.banner, "WAVE 1")
  ctx.banner_t.val = 1.4
  set_hud_visible(ctx, ctx.banner, true)
  sync_hud(ctx)
  // Start jingle: three rising plucks.
  let _ = ctx.sfx.audio.play(ctx.sfx.pluck, 0.16, 1.0, 0.0)
  let _ = ctx.sfx.audio.play(ctx.sfx.pluck, 0.16, 1.26, 0.0)
  let _ = ctx.sfx.audio.play(ctx.sfx.pluck, 0.16, 1.5, 0.0)
}

///|
fn toggle_pause(ctx : DefCtx) -> Unit {
  match ctx.state.val {
    Playing => {
      ctx.state.val = Paused
      ctx.dragging.val = false
      ctx.d.set_paused(true)
      refresh_banner(ctx)
    }
    Paused => {
      ctx.state.val = Playing
      ctx.d.set_paused(false)
      refresh_banner(ctx)
    }
    _ => ()
  }
}

///|
fn game_over(ctx : DefCtx) -> Unit {
  ctx.state.val = GameOver
  let pos = ctx.d.scene.node(ctx.ship).pos()
  explode(ctx, pos, rgb8(255, 180, 90), true)
  ctx.d.scene.node(ctx.ship).set_visible(false)
  refresh_banner(ctx)
}

///|
fn damage_player(ctx : DefCtx, at : @math.Vec2, by_hit : Bool) -> Unit {
  ctx.lives.val -= 1
  if ctx.invuln.val <= 0.0 {
    ctx.invuln.val = 1.5
  }
  explode(ctx, at, rgb8(255, 120, 80), false)
  let sfx = if by_hit { ctx.sfx.hit } else { ctx.sfx.explosion }
  let _ = ctx.sfx.audio.play(sfx, 0.5, 1.0, pan_for(at.x))
  sync_hud(ctx)
  if ctx.lives.val <= 0 {
    game_over(ctx)
  }
}

///|
/// --- Spawning ---

///|
fn spawn_enemy(ctx : DefCtx) -> Unit {
  let d = ctx.d
  let wave = ctx.wave.val
  let roll = ctx.rng.double()
  let lanes : Array[Double] = [150.0, 240.0, 330.0, 420.0, 510.0]
  let lane_y = lanes[ctx.rng.int(limit=5)] + ctx.rng.double(min=-20, max=20)
  let at = v(995, lane_y)
  let base = defender_wave_speed(wave)
  let (img, hp, radius, score, speed, tint) = if wave >= 3 && roll < 0.18 {
    (
      ctx.art.brute,
      6,
      24.0,
      300,
      base * 0.62 + ctx.rng.double(max=12),
      rgb8(255, 165, 70),
    )
  } else if wave >= 2 && roll < 0.48 {
    (
      ctx.art.weaver,
      2,
      15.0,
      150,
      base * 1.3 + ctx.rng.double(max=25),
      rgb8(195, 130, 255),
    )
  } else {
    (
      ctx.art.drone,
      1,
      15.0,
      100,
      base + ctx.rng.double(max=30),
      rgb8(255, 95, 125),
    )
  }
  let node = d.scene.spawn(visual=Sprite(img), pos=at, color=tint, z=10)
  let dist = 1035.0
  let _ = d.run(node, MoveBy(v(-dist, 0), dur=dist / speed) + RemoveSelf)
  ctx.enemies.val.push({
    node,
    hp,
    radius,
    score,
    tint,
    flash: 0.0,
    dead: false,
  })
}

///|
fn fire_bullet(ctx : DefCtx) -> Unit {
  let d = ctx.d
  let ship_pos = d.scene.node(ctx.ship).pos()
  let at = v(ship_pos.x + 28, ship_pos.y)
  let node = d.scene.spawn(
    visual=Sprite(ctx.art.bullet),
    pos=at,
    color=rgb8(255, 240, 175),
    z=15,
  )
  let _ = d.run(node, MoveBy(v(700, 0), dur=1.35) + RemoveSelf)
  ctx.bullets.val.push({ node, dead: false, })
  let _ = ctx.sfx.audio.play(ctx.sfx.shoot, 0.3, 1.0, pan_for(at.x))
}

///|
/// --- Per-frame simulation (Director script loop) ---

///|
fn dist(a : @math.Vec2, b : @math.Vec2) -> Double {
  let dx = a.x - b.x
  let dy = a.y - b.y
  (dx * dx + dy * dy).sqrt()
}

///|
fn move_ship(ctx : DefCtx, dt : Double) -> Unit {
  let d = ctx.d
  let scene = d.scene
  let mut pos = scene.node(ctx.ship).pos()
  // Pointer drag: smoothly chase the drag point.
  if ctx.dragging.val {
    let target = ctx.drag_pos.val
    let k = (dt * 16.0).clamp(min=0.0, max=1.0)
    pos = pos + (target - pos).scale(k)
  }
  // Keyboard: arrows + WASD.
  let kx = d.input.axis(@input.Left, @input.Right) +
    (if d.input.is_down(@input.Char('d')) { 1.0 } else { 0.0 }) -
    (if d.input.is_down(@input.Char('a')) { 1.0 } else { 0.0 })
  let ky = d.input.axis(@input.Down, @input.Up) +
    (if d.input.is_down(@input.Char('w')) { 1.0 } else { 0.0 }) -
    (if d.input.is_down(@input.Char('s')) { 1.0 } else { 0.0 })
  // Gamepad: left stick (deadzone) + dpad.
  let ax = d.input.gamepad_axis(0, @input.GamepadAxis::LeftX)
  let ay = d.input.gamepad_axis(0, @input.GamepadAxis::LeftY)
  let stick_x = if ax.abs() > 0.2 { ax } else { 0.0 }
  let stick_y = if ay.abs() > 0.2 { -ay } else { 0.0 }
  let pad_x = stick_x +
    (if d.input.is_gamepad_down(0, @input.GamepadButton::DpadRight) {
      1.0
    } else {
      0.0
    }) -
    (if d.input.is_gamepad_down(0, @input.GamepadButton::DpadLeft) {
      1.0
    } else {
      0.0
    })
  let pad_y = stick_y +
    (if d.input.is_gamepad_down(0, @input.GamepadButton::DpadUp) {
      1.0
    } else {
      0.0
    }) -
    (if d.input.is_gamepad_down(0, @input.GamepadButton::DpadDown) {
      1.0
    } else {
      0.0
    })
  let vx = (kx + pad_x).clamp(min=-1.0, max=1.0)
  let vy = (ky + pad_y).clamp(min=-1.0, max=1.0)
  let speed = 360.0
  pos = pos + v(vx * speed * dt, vy * speed * dt)
  // Clamp to the play field (below the HUD band).
  pos = v(pos.x.clamp(min=44, max=916), pos.y.clamp(min=40, max=582))
  scene.node(ctx.ship).set_pos(pos)
}

///|
fn want_fire(ctx : DefCtx) -> Bool {
  let d = ctx.d
  d.input.is_down(@input.Space) ||
  d.input.is_down(@input.Char('z')) ||
  d.input.is_gamepad_down(0, @input.GamepadButton::A) ||
  d.input.is_gamepad_down(0, @input.GamepadButton::RightTrigger) ||
  ctx.dragging.val
}

///|
fn step_playing(ctx : DefCtx, dt : Double) -> Unit {
  let d = ctx.d
  let scene = d.scene
  // Ship entrance action drives the first moments; then free flight.
  if ctx.enter_t.val > 0.0 {
    ctx.enter_t.val -= dt
  } else {
    move_ship(ctx, dt)
    ctx.fire_cd.val -= dt
    if want_fire(ctx) && ctx.fire_cd.val <= 0.0 {
      fire_bullet(ctx)
      ctx.fire_cd.val = 0.16
    }
  }
  // Invulnerability blink after a hit.
  if ctx.invuln.val > 0.0 {
    ctx.invuln.val -= dt
    let on = (ctx.invuln.val * 10.0).to_int() % 2 == 0
    scene
    .node(ctx.ship)
    .set_opacity(if on || ctx.invuln.val <= 0.0 { 1.0 } else { 0.35 })
    if ctx.invuln.val <= 0.0 {
      scene.node(ctx.ship).set_opacity(1.0)
    }
  }
  // Spawner + wave progression.
  let budget = defender_wave_budget(ctx.wave.val)
  if ctx.state.val == Playing && ctx.spawned.val < budget {
    ctx.spawn_t.val -= dt
    if ctx.spawn_t.val <= 0.0 {
      spawn_enemy(ctx)
      ctx.spawned.val += 1
      ctx.spawn_t.val = defender_spawn_interval(ctx.wave.val) *
        ctx.rng.double(min=0.8, max=1.2)
    }
  }
  // Enemy edge/ship collisions (positions read back from actions).
  let ship_pos = scene.node(ctx.ship).pos()
  for e in ctx.enemies.val {
    if e.dead {
      continue
    }
    if !scene.is_alive(e.node) {
      e.dead = true
      continue
    }
    let p = scene.node(e.node).pos()
    if p.x < 26.0 {
      e.dead = true
      damage_player(ctx, v(34, p.y), false)
      if ctx.state.val != Playing {
        return
      }
    } else if dist(p, ship_pos) < e.radius + 20.0 {
      e.dead = true
      explode(ctx, p, e.tint, false)
      if ctx.invuln.val <= 0.0 {
        damage_player(ctx, p, true)
      }
      if ctx.state.val != Playing {
        return
      }
    }
  }
  // Bullet vs enemy collisions (distance checks in script).
  for b in ctx.bullets.val {
    if b.dead || !scene.is_alive(b.node) {
      b.dead = true
      continue
    }
    let bp = scene.node(b.node).pos()
    if bp.x > 985.0 {
      b.dead = true
      continue
    }
    for e in ctx.enemies.val {
      if e.dead {
        continue
      }
      let ep = scene.node(e.node).pos()
      if dist(bp, ep) < e.radius + 7.0 {
        b.dead = true
        e.hp -= 1
        e.flash = 0.07
        scene.node(e.node).set_color(@math.white)
        if e.hp <= 0 {
          e.dead = true
          ctx.score.val += e.score
          explode(ctx, ep, e.tint, e.score >= 300)
          let _ = ctx.sfx.audio.play(
            ctx.sfx.explosion,
            0.45,
            1.0,
            pan_for(ep.x),
          )
          sync_hud(ctx)
        }
        break
      }
    }
  }
  // Restore hit-flash tints.
  for e in ctx.enemies.val {
    if e.flash > 0.0 {
      e.flash -= dt
      if e.flash <= 0.0 && !e.dead {
        scene.node(e.node).set_color(e.tint)
      }
    }
  }
  // Sweep destroyed entities.
  for e in ctx.enemies.val {
    if e.dead && scene.is_alive(e.node) {
      scene.destroy(e.node)
    }
  }
  for b in ctx.bullets.val {
    if b.dead && scene.is_alive(b.node) {
      scene.destroy(b.node)
    }
  }
  ctx.enemies.val.retain(e => !e.dead)
  ctx.bullets.val.retain(b => !b.dead)
  // Wave cleared?
  if ctx.state.val == Playing &&
    ctx.spawned.val >= budget &&
    ctx.enemies.val.is_empty() {
    ctx.wave.val += 1
    ctx.spawned.val = 0
    ctx.spawn_t.val = 1.2
    if ctx.wave.val % 2 == 0 && ctx.lives.val < 5 {
      ctx.lives.val += 1
    }
    set_hud_text(ctx, ctx.banner, "WAVE \{ctx.wave.val}")
    ctx.banner_t.val = 1.4
    set_hud_visible(ctx, ctx.banner, true)
    sync_hud(ctx)
  }
}

///|
/// Looping music: a quiet pluck pattern (pitch-shifted per note),
/// in menu and gameplay alike. The director pause freezes it too.
fn step_music(ctx : DefCtx, dt : Double) -> Unit {
  ctx.music_t.val -= dt
  if ctx.music_t.val > 0.0 {
    return
  }
  let notes : Array[Double] = [57.0, 60.0, 64.0, 67.0, 64.0, 60.0, 55.0, 59.0]
  let midi = notes[ctx.music_idx.val % notes.length()]
  let pitch = @libm.pow(2.0, (midi - 69.0) / 12.0)
  let vol = if ctx.state.val == Menu { 0.1 } else { 0.06 }
  let _ = ctx.sfx.audio.play(ctx.sfx.pluck, vol, pitch, 0.0)
  ctx.music_idx.val += 1
  ctx.music_t.val = 0.42
}

///|
fn step_frame(ctx : DefCtx, dt : Double) -> Unit {
  match ctx.state.val {
    Menu => {
      // Parked ship bobbing behind the title splash.
      let t = ctx.d.time()
      let y = 320.0 + @libm.sin(t * 1.6) * 10.0
      ctx.d.scene.node(ctx.ship).set_pos(v(150, y))
      step_music(ctx, dt)
    }
    Playing => {
      if ctx.banner_t.val > 0.0 {
        ctx.banner_t.val -= dt
        if ctx.banner_t.val <= 0.0 {
          refresh_banner(ctx)
        }
      }
      step_playing(ctx, dt)
      if ctx.state.val == Playing {
        step_music(ctx, dt)
      }
    }
    Paused => ()
    GameOver => step_music(ctx, dt)
  }
}

///|
/// Build Orbit Defender against `gpu` + the injected audio driver.
/// Starts on the attract menu (video splash + title). `video` is the
/// host's caps video driver for the splash; GameNative stays free of
/// platform video backends so the Android/iOS/macOS hosts each inject
/// their own (or none).
#cfg(target="native")
pub fn build_defender(
  gpu : &@core.TextureHost,
  audio : &@game.AudioDriver,
  video~ : &@caps_video.VideoDriver? = None,
) -> @director.Director[Unit] {
  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(defender_design),
  )
  let scene = d.scene
  let rng = @random.Rand()
  let art = make_defender_art(gpu)
  let sfx = defender_sfx(audio)
  // Pump the audio device from the fixed simulation step (60 Hz).
  let _pump = d.add_fixed_system(_dt => audio.pump(), global=true)
  // Night-sky gradient + starfield.
  let sky = @scene.Image(
    gpu.create_texture(
      8,
      64,
      @common.gradient_pixels(
        8,
        64,
        @math.Color::rgb8(4, 5, 20),
        @math.Color::rgb8(18, 10, 44),
      ),
    ),
    @math.Size(8, 64),
  )
  let _ = scene.spawn(
    visual=Sprite(sky),
    size=defender_design,
    anchor=@math.zero,
    z=-20,
  )
  for _ in 0..<80 {
    let _ = scene.spawn(
      visual=Solid,
      pos=v(rng.double(min=6, max=954), rng.double(min=44, max=634)),
      size=@math.Size(2, 2),
      color=@math.Color::rgb8(210, 220, 255, a=150),
      z=-15,
    )
  }
  // Lane guides (very dim) so the five lanes read at a glance.
  for lane_y in [150.0, 240.0, 330.0, 420.0, 510.0] {
    let _ = scene.spawn(
      visual=Solid,
      pos=v(0, lane_y - 1),
      size=@math.Size(960, 2),
      color=@math.Color::rgb8(90, 110, 170, a=40),
      z=-12,
    )
  }
  // Attract-mode splash: embedded caps video behind the title.
  // Best-effort — no host driver (`video=None`, e.g. Android) or a driver
  // that cannot open it leaves the sky.
  let video_node : @scene.NodeId? = match video {
    None => None
    Some(driver) => {
      let src = driver.open_source(
        @caps_video.VideoSource::Bytes(defender_fixture_mp4()),
      )
      if src <= 0 {
        None
      } else {
        ignore(driver.set_looping(src, true))
        ignore(driver.play(src))
        let tex = match driver.frame_rgba(src) {
          Some((w, h, first)) => gpu.create_texture(w, h, first)
          None =>
            gpu.create_texture(
              2, 2, b"\x10\x10\x30\xff\x10\x10\x30\xff\x10\x10\x30\xff\x10\x10\x30\xff",
            )
        }
        Some(
          scene.spawn(
            visual=Video(
              @scene.VideoSource(
                tex,
                () => driver.frame_rgba(src),
                size=@math.Size(960, 540),
              ),
            ),
            pos=v(480, 318),
            z=-5,
          ),
        )
      }
    }
  }
  // Ship (parked in menu; swoops in on start).
  let ship = scene.spawn(visual=Sprite(art.ship), pos=v(150, 320), z=20)
  // Text: HUD, menu title block, center banner.
  let font_big = gpu.font_face(
    "ui-rounded, \"SF Pro Rounded\", system-ui, sans-serif", 34.0, "bold", 2.0, @core.ascii_chars,
  )
  let font_hud = gpu.font_face(
    "ui-rounded, \"SF Pro Rounded\", system-ui, sans-serif", 15.0, "normal", 2.0,
    @core.ascii_chars,
  )
  let font_small = gpu.font_face(
    "ui-rounded, \"SF Pro Rounded\", system-ui, sans-serif", 11.0, "normal", 2.0,
    @core.ascii_chars,
  )
  let hud = spawn_hud(
    font_hud,
    scene,
    "SCORE 0  LIVES 3  WAVE 1",
    v(480, 616),
    @math.Color(1, 1, 1, a=0.9),
  )
  scene.node(hud.node).set_visible(false)
  let title = spawn_hud(
    font_big,
    scene,
    "ORBIT DEFENDER",
    v(480, 428),
    @math.white,
  )
  let subtitle = spawn_hud(
    font_hud,
    scene,
    "Hostile drones are breaching the lanes. Hold the line.",
    v(480, 382),
    @math.Color(1, 1, 1, a=0.85),
  )
  let hint = spawn_hud(
    font_small,
    scene,
    "DRAG / WASD / ARROWS / STICK TO FLY - SPACE FIRE - P PAUSE - M MUTE",
    v(480, 348),
    @math.Color(1, 1, 1, a=0.7),
  )
  let start_hint = spawn_hud(
    font_hud,
    scene,
    "PRESS ENTER / TAP / GAMEPAD A TO START",
    v(480, 110),
    rgb8(140, 230, 255),
  )
  let banner = spawn_hud(font_big, scene, "", v(480, 480), @math.white)
  scene.node(banner.node).set_visible(false)
  let ctx : DefCtx = {
    d,
    art,
    sfx,
    rng,
    state: Ref(Menu),
    score: Ref(0),
    lives: Ref(3),
    wave: Ref(1),
    spawned: Ref(0),
    spawn_t: Ref(0.6),
    fire_cd: Ref(0.0),
    invuln: Ref(0.0),
    enter_t: Ref(0.0),
    banner_t: Ref(0.0),
    music_t: Ref(0.3),
    music_idx: Ref(0),
    dragging: Ref(false),
    drag_pos: Ref(v(150, 320)),
    muted: Ref(false),
    enemies: Ref([]),
    bullets: Ref([]),
    ship,
    hud,
    title,
    subtitle,
    hint,
    start_hint,
    banner,
    video_node,
  }
  // Global keys (also while paused): mute, pause toggle, and
  // start/restart confirmations per state.
  let _keys = d.input.on(
    Early(0),
    ev => {
      match ev {
        KeyDown(Char('m'), repeat=false) => {
          ctx.muted.val = !ctx.muted.val
          audio.set_master_volume(if ctx.muted.val { 0.0 } else { 1.0 })
          sync_hud(ctx)
          Consume
        }
        KeyDown(Char('p'), repeat=false) =>
          if ctx.state.val == Playing || ctx.state.val == Paused {
            toggle_pause(ctx)
            Consume
          } else {
            Pass
          }
        KeyDown(Enter, repeat=false) =>
          match ctx.state.val {
            Menu | GameOver => {
              start_game(ctx)
              Consume
            }
            _ => Pass
          }
        KeyDown(Space, repeat=false) =>
          match ctx.state.val {
            Menu | GameOver => {
              start_game(ctx)
              Consume
            }
            _ => Pass
          }
        GamepadDown(button=Start, ..) =>
          if ctx.state.val == Playing || ctx.state.val == Paused {
            toggle_pause(ctx)
            Consume
          } else {
            Pass
          }
        GamepadDown(button=A, ..) =>
          match ctx.state.val {
            Menu | GameOver => {
              start_game(ctx)
              Consume
            }
            _ => Pass
          }
        _ => Pass
      }
    },
    while_paused=true,
  )
  // Pointer: tap to start/restart; drag to fly (claiming the pointer).
  let _pointer = d.input.on(Late(0), ev => {
    match ev {
      PointerDown(pos~, ..) =>
        match ctx.state.val {
          Menu | GameOver => {
            start_game(ctx)
            Consume
          }
          Playing => {
            ctx.dragging.val = true
            ctx.drag_pos.val = pos
            Consume
          }
          Paused => Pass
        }
      PointerMove(pos~, ..) =>
        if ctx.state.val == Playing && ctx.dragging.val {
          ctx.drag_pos.val = pos
          Consume
        } else {
          Pass
        }
      PointerUp(..) => {
        ctx.dragging.val = false
        Consume
      }
      PointerCancel(..) => {
        ctx.dragging.val = false
        Consume
      }
      _ => Pass
    }
  })
  // Main fixed-feel loop: simulation from the script clock.
  let _main = d.script(() => {
    while true {
      let dt = if d.delta() > 0.0 { d.delta() } else { 1.0 / 60.0 }
      step_frame(ctx, dt)
      d.next_frame()
    }
  })
  d
}
