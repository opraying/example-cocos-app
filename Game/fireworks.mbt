// Fireworks: tap anywhere to launch a rocket there; a show runs by itself.
// Each rocket is an async script — fly, trail sparks every frame, burst —
// written as straight-line code on the game clock.
//
// Adapted from upstream `examples/fireworks` (vendored under
// `vendor/cocos2d`): audio and system-font text are dropped for the
// WebGPU-backend POC; the hint line uses the upstream 3x5 pixel font
// (`examples/common`), which draws through the `Custom` geometry path.
//
// `Session` owns the `Director` plus the current texture set behind a
// `Ref`, so an embedding host can lose and regain its GPU surface
// (`rebind`) without restarting the game: live sprite visuals are
// re-pointed at freshly uploaded textures and future spawns read the
// current `Art` from the ref.

///|
pub let design : @math.Size = { width: 480, height: 320, }

///|
type Show = @director.Director[Unit]

///|
fn v(x : Double, y : Double) -> @math.Vec2 {
  @math.Vec2(x, y)
}

///|
priv struct Sfx {
  audio : &AudioDriver
  launch : @audio.Sound
  burst : @audio.Sound
}

///|
priv struct Art {
  glow : @scene.Image
  spark : @scene.Image
  sky : @scene.Image
}

///|
/// A running Fireworks game: director + the texture set currently bound
/// to the active GPU backend.
pub struct Session {
  priv director : Show
  priv art : Ref[Art]
}

///|
fn make_art(gpu : &@core.TextureHost) -> Art {
  {
    glow: @scene.Image(
      gpu.create_texture(64, 64, @common.glow_pixels(64)),
      @math.Size(64, 64),
      blend=Additive,
    ),
    spark: @scene.Image(
      gpu.create_texture(16, 16, @common.glow_pixels(16)),
      @math.Size(16, 16),
      blend=Additive,
    ),
    sky: @scene.Image(
      gpu.create_texture(
        4,
        64,
        @common.gradient_pixels(
          4,
          64,
          @math.Color::rgb8(4, 4, 18),
          @math.Color::rgb8(30, 18, 60),
        ),
      ),
      @math.Size(4, 64),
    ),
  }
}

///|
/// One firework: fly to `target` leaving a trail, then burst.
fn launch(
  d : Show,
  art : Ref[Art],
  sfx : Sfx,
  rng : @random.Rand,
  target : @math.Vec2,
) -> Unit {
  let hue = rng.double()
  let color = @common.hsv(hue, 0.65, 1.0)
  let launch_pan = (target.x / design.width * 2.0 - 1.0) * 0.7
  let launch_pitch = rng.double(min=0.9, max=1.12)
  let _ = sfx.audio.play(sfx.launch, 0.45, launch_pitch, launch_pan)
  let _ = d.script(() => {
    let rocket = d.scene.spawn(
      visual=Sprite(art.val.spark),
      pos=v(target.x + rng.double(min=-60, max=60), -10),
      color=@common.hsv(hue, 0.2, 1.0),
    )
    let fly = d.run(
      rocket,
      Eased(Out(Quad), MoveTo(target, dur=0.8 + rng.double(max=0.4))),
    )
    // A trail spark every frame while the rocket climbs.
    while d.actions.is_running(fly) {
      let p = d.scene.node(rocket).pos()
      let t = d.scene.spawn(
        visual=Sprite(art.val.spark),
        pos=p + v(rng.double(min=-2, max=2), 0),
        color=@common.hsv(hue, 0.4, 0.9),
      )
      let _ = d.run(
        t,
        (FadeTo(0, dur=0.5) | ScaleTo(v(0.2, 0.2), dur=0.5)) + RemoveSelf,
      )
      d.next_frame()
    }
    d.scene.destroy(rocket)
    burst(d, art, sfx, rng, target, hue, color)
  })
}

///|
fn burst(
  d : Show,
  art : Ref[Art],
  sfx : Sfx,
  rng : @random.Rand,
  at : @math.Vec2,
  hue : Double,
  color : @math.Color,
) -> Unit {
  let pan = (at.x / design.width * 2.0 - 1.0) * 0.75
  let pitch = rng.double(min=0.85, max=1.18)
  let _ = sfx.audio.play(sfx.burst, 0.65, pitch, pan)
  // A bright flash.
  let flash = d.scene.spawn(visual=Sprite(art.val.glow), pos=at, color~)
  d.scene.node(flash).set_scale(v(3, 3))
  let _ = d.run(
    flash,
    (Eased(Out(Quad), FadeTo(0, dur=0.35)) | ScaleTo(v(5, 5), dur=0.35)) +
    RemoveSelf,
  )
  // Three kinds of shells: a round peony, a ring, and a drooping willow.
  let kind = rng.int(limit=3)
  let n = if kind == 1 { 36 } else { 64 }
  let life = if kind == 2 { 2.2 } else { 1.4 }
  let gravity = if kind == 2 { 90.0 } else { 40.0 }
  for i in 0..<n {
    let angle = if kind == 1 {
      i.to_double() / n.to_double() * 2.0 * @libm.PI
    } else {
      rng.double(max=2.0 * @libm.PI)
    }
    let speed = if kind == 1 { 120.0 } else { rng.double(min=30, max=140) }
    let dir = v(@libm.cos(angle), @libm.sin(angle))
    let spark = d.scene.spawn(
      visual=Sprite(art.val.spark),
      pos=at,
      color=@common.hsv(hue + rng.double(min=-0.06, max=0.06), 0.6, 1.0),
    )
    // Concurrent relative moves add up: an outward burst plus gravity.
    let _ = d.run(
      spark,
      (
        Eased(Out(Expo), MoveBy(dir.scale(speed), dur=life)) |
        Eased(In(Quad), MoveBy(v(0, -gravity), dur=life)) |
        Eased(In(Cubic), FadeTo(0, dur=life)) |
        ScaleTo(v(0.3, 0.3), dur=life)
      ) +
      RemoveSelf,
    )
  }
}

///|
/// Build a new Fireworks session against `gpu` (fresh director + scene).
pub fn build(gpu : &@core.TextureHost, audio : &AudioDriver) -> Session {
  let d : Show = @director.Director::new(@render.Camera2D(design))
  let s = d.scene
  let rng = @random.Rand()
  let art : Ref[Art] = { val: make_art(gpu), }
  let sfx : Sfx = {
    audio,
    launch: audio.create_pcm(@common.sfx_launch()),
    burst: audio.create_pcm(@common.sfx_burst()),
  }
  // Pump the audio device from the fixed simulation step (60 Hz).
  let _pump = d.add_fixed_system(_dt => audio.pump(), global=true)
  // Night sky and a city skyline.
  let _ = s.spawn(
    visual=Sprite(art.val.sky),
    size=design,
    anchor=@math.zero,
    z=-10,
  )
  for x = 0.0; x < design.width; {
    let w = rng.double(min=18, max=44)
    let h = rng.double(min=20, max=70)
    let _ = s.spawn(
      visual=Solid,
      pos=v(x, 0),
      size=@math.Size(w, h),
      color=@math.Color::rgb8(8, 8, 20),
      z=10,
    )
    // A few lit windows.
    for _ in 0..<rng.int(limit=4) {
      let _ = s.spawn(
        visual=Solid,
        pos=v(x + rng.double(min=3, max=w - 6), rng.double(min=4, max=h - 6)),
        size=@math.Size(3, 4),
        color=@math.Color::rgb8(255, 210, 120, a=180),
        z=11,
      )
    }
    continue x + w + 2.0
  }
  // Hint line in a real system font (CoreText via the shared
  // ui-host rasterizer; see BackendWebGpu/font.mbt).
  let font = gpu.font_face(
    "ui-rounded, \"SF Pro Rounded\", system-ui, sans-serif",
    10.0,
    "normal",
    3.0,
    @core.ascii_chars + "\u{2665}\u{2605}",
  )
  let (hint_node, hint_label) = font.spawn(
    s,
    "TAP ANYWHERE TO LAUNCH",
    pos=v(240, 304),
    color=@math.Color(1, 1, 1, a=0.6),
    z=20,
  )
  // M mutes/unmutes (Early: global shortcut, like upstream).
  let muted = Ref(false)
  let _mute = d.input.on(Early(0), ev => {
    match ev {
      KeyDown(Char('m'), repeat=false) => {
        muted.val = !muted.val
        audio.set_master_volume(if muted.val { 0.0 } else { 1.0 })
        hint_label.set_text(
          s,
          hint_node,
          if muted.val {
            "TAP ANYWHERE TO LAUNCH - MUTED (M)"
          } else {
            "TAP ANYWHERE TO LAUNCH"
          },
        )
        Consume
      }
      _ => Pass
    }
  })
  // Taps launch rockets (a `Late` listener: nothing else wants the tap).
  let last_tap = Ref(-10.0)
  let _ = d.input.on(Late(0), ev => {
    match ev {
      PointerDown(pos~, ..) => {
        last_tap.val = d.time()
        launch(d, art, sfx, rng, pos)
        Consume
      }
      _ => Pass
    }
  })
  // The automatic show, quieter while the user is playing.
  let _ = d.script(() => {
    for ;; {
      d.wait(rng.double(min=0.5, max=1.3))
      if d.time() - last_tap.val > 4.0 {
        launch(
          d,
          art,
          sfx,
          rng,
          v(rng.double(min=60, max=420), rng.double(min=170, max=280)),
        )
      }
    }
  })
  { director: d, art, }
}

///|
/// The session's director (frame stepping and input stay host-driven).
pub fn Session::director(self : Session) -> Show {
  self.director
}

///|
/// Rebind the session to a new GPU backend after surface loss: upload a
/// fresh texture set on `gpu`, re-point every live sprite visual that
/// referenced the old textures, and swap the current `Art` so future
/// spawns (including from already-running scripts) use the new handles.
/// The director, scene graph, actions, and scripts are untouched.
pub fn rebind(session : Session, gpu : &@core.TextureHost) -> Unit {
  let old = session.art.val
  let fresh = make_art(gpu)
  let scene = session.director.scene
  for id in scene.draw_order() {
    match scene.node(id).visual() {
      Sprite(img) => {
        let texture = if img.texture == old.glow.texture {
          fresh.glow.texture
        } else if img.texture == old.spark.texture {
          fresh.spark.texture
        } else if img.texture == old.sky.texture {
          fresh.sky.texture
        } else {
          img.texture
        }
        if texture != img.texture {
          scene.node(id).set_visual(Sprite({ ..img, texture, }))
        }
      }
      _ => ()
    }
  }
  session.art.val = fresh
}
