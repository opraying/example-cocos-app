///|
priv struct NativeFuzzRng {
  mut state : UInt32
}

///|
fn NativeFuzzRng::next_u32(self : NativeFuzzRng) -> UInt32 {
  self.state = self.state * 1664525U + 1013904223U
  self.state
}

///|
fn NativeFuzzRng::next_int(self : NativeFuzzRng, bound : Int32) -> Int32 {
  (self.next_u32() % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn NativeFuzzRng::next_bool(self : NativeFuzzRng) -> Bool {
  (self.next_u32() & 1U) == 1U
}

///|
priv struct NativeFuzzModel {
  count : Int32
  show_extra : Bool
  with_events : Bool
  keys : Array[Int32]
}

///|
priv enum NativeFuzzMsg {
  SetCount(Int32)
  ToggleExtra
  ToggleEvents
  Shuffle(Array[Int32])
}

///|
fn run_native_reconciler_fuzz(
  scheduled_mode : Bool,
  steps : Int32,
  seed : UInt32,
) -> Unit raise {
  let rng : NativeFuzzRng = { state: seed, }
  let g = @Reactive.Graph::new()
  let dyn_sig = g.signal("init")

  let mut next_id : Int32 = 1
  let mut creates : Int32 = 0
  let mut destroys : Int32 = 0
  let listener_map : Map[Int32, (@UiNativeReconciler.NativeEvent) -> Unit] = Map([],
  )
  let pending_flushes : Array[() -> Unit] = []

  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      creates += 1
      id
    },
    insert_before=fn(_p, _c, _a) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(id) {
      destroys += 1
      listener_map.remove(id)
    },
    set_prop=fn(_id, _prop) { () },
    set_listener=fn(id, cb) {
      match cb {
        Some(f) => listener_map[id] = f
        None => listener_map.remove(id)
      }
    },
    schedule_flush?=if scheduled_mode {
      Some(fn(cb) { pending_flushes.push(cb) })
    } else {
      None
    },
    commit=fn() { () },
  )

  let comp : @Ui.UiComp[Unit, NativeFuzzModel, NativeFuzzMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "NativeFuzz",
    init=fn(ctx) {
      ctx.set({
        count: 0,
        show_extra: true,
        with_events: true,
        keys: [0, 1, 2, 3],
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        SetCount(c) => ctx.set({ ..m, count: c, })
        ToggleExtra => ctx.set({ ..m, show_extra: !m.show_extra, })
        ToggleEvents => ctx.set({ ..m, with_events: !m.with_events, })
        Shuffle(ks) => ctx.set({ ..m, keys: ks, })
      }
    },
    view=fn(_ctx, m) {
      let kids : Array[@Ui.ViewNode[NativeFuzzMsg, @Ui.NoEnv]] = []
      if m.with_events {
        kids.push(
          @UiNative.button(
            "Btn \{m.count}",
            key="btn",
            on_press=SetCount(m.count + 1),
          ),
        )
      } else {
        kids.push(@UiNative.label("Lbl \{m.count}", key="lbl"))
      }
      kids.push(@UiNative.dyn_label(fn() { dyn_sig.get() }, key="dyn"))
      if m.show_extra {
        for k in m.keys {
          kids.push(@UiNative.label("item-\{k}", key="k-\{k}"))
        }
      }
      @UiNative.vstack(kids)
    },
  )

  let root = @UiNativeReconciler.mount_root(
    host,
    comp,
    (),
    graph=g,
    auto_flush=!scheduled_mode,
  )
  assert_false(root.needs_flush())

  for _s in 0..<steps {
    let op = rng.next_int(6)
    if op == 0 {
      root.send(SetCount(rng.next_int(100)))
      if scheduled_mode {
        assert_true(root.needs_flush())
      } else {
        assert_false(root.needs_flush())
      }
    } else if op == 1 {
      root.send(ToggleExtra)
    } else if op == 2 {
      root.send(ToggleEvents)
    } else if op == 3 {
      let n = 1 + rng.next_int(6)
      let ks : Array[Int32] = Array::makei(n, fn(i) { i })
      if rng.next_bool() {
        ks.rev_in_place()
      }
      root.send(Shuffle(ks))
    } else if op == 4 {
      ignore(dyn_sig.set("sig-\{rng.next_int(50)}"))
      if scheduled_mode {
        assert_true(root.needs_flush())
      }
    } else {
      // Fire a Press event on a live listener if any exists
      for _, cb in listener_map {
        cb(Press)
        break
      }
    }

    // Randomly flush explicitly, drain scheduled callback, or leave pending
    let action = rng.next_int(3)
    if action == 0 {
      root.flush()
      assert_false(root.needs_flush())
    } else if action == 1 && !pending_flushes.is_empty() {
      for cb in pending_flushes {
        cb()
      }
      pending_flushes.clear()
      assert_false(root.needs_flush())
    }
  }

  root.flush()
  assert_false(root.needs_flush())
  root.dispose()
  assert_eq(creates, destroys)
  assert_eq(listener_map.length(), 0)
}

///|
test "fuzz: 200+200 random Msg/flush/event interleavings (scheduled and immediate)" {
  run_native_reconciler_fuzz(true, 200, 0xCAFE_BABEU)
  run_native_reconciler_fuzz(false, 200, 0xDEAD_BEEFU)
}
