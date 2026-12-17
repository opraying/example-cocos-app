///|
priv struct Res {
  mut open : Int32
  mut made : Int32
}

///|
fn res_mount(
  on_reload : @CapMount.ReloadPolicy,
  counter : Res,
) -> @CapMount.CapMount[Res] {
  @CapMount.CapMount::new(
    @CapTable.CapTable::new("res", [
      @CapTable.OpSpec::new("open", ret=Int, fn(r, _args) {
        r.open += 1
        Ok(Int(r.open))
      }),
    ]),
    make_host=fn() {
      counter.made += 1
      counter
    },
    pump=Some(fn(r) { r.open += 0 }),
    take_events=fn(r) {
      if r.open > 0 {
        [{ channel: "res", payload: Json::number(r.open.to_double()), }]
      } else {
        []
      }
    },
    has_pending=fn(r) { r.open > 0 },
    on_reload~,
    destroy=fn(r) { r.open = 0 },
  )
}

///|
test "host is created lazily, once" {
  let c : Res = { open: 0, made: 0, }
  let m = res_mount(Destroy, c).instance()
  assert_eq(m.pump().length(), 0)
  assert_false(m.has_pending())
  assert_eq(c.made, 0)
  assert_true(m.dispatch("open", []) is Ok(Int(1)))
  assert_true(m.dispatch("open", []) is Ok(Int(2)))
  assert_eq(c.made, 1)
  assert_true(m.has_pending())
  assert_eq(m.pump()[0].channel, "res")
}

///|
test "reload policy and close" {
  let kept : Res = { open: 0, made: 0, }
  let k = res_mount(Keep, kept).instance()
  ignore(k.dispatch("open", []))
  k.reload()
  assert_eq(kept.open, 1)
  let destroyed : Res = { open: 0, made: 0, }
  let d = res_mount(Destroy, destroyed).instance()
  ignore(d.dispatch("open", []))
  d.reload()
  assert_eq(destroyed.open, 0)
  assert_true(d.is_live())
  ignore(d.dispatch("open", []))
  d.close()
  assert_eq(destroyed.open, 0)
  assert_false(d.is_live())
}

///|
test "CapMount::step_frame, CapSlot pack/unpack, and AnyMountedCap erasure share live host" {
  let active = Ref(false)
  let steps = Ref(0)
  let c : Res = { open: 0, made: 0, }
  let mount = @CapMount.CapMount::new(
    @CapTable.CapTable::new("res", [
      @CapTable.OpSpec::new("open", ret=Int, fn(r : Res, _args) {
        r.open += 1
        Ok(Int(r.open))
      }),
    ]),
    make_host=fn() {
      c.made += 1
      c
    },
    step_frame=Some(fn(_r) {
      steps.val += 1
      active.val
    }),
    destroy=fn(r) { r.open = 0 },
  )
  let slot_res : @CapMount.CapSlot[Res] = @CapMount.CapSlot::new("res")
  let slot_other : @CapMount.CapSlot[Int32] = @CapMount.CapSlot::new("other")
  let erased = mount.erase(slot=slot_res)
  // Not live yet -> step_frame is false without instantiating the host.
  assert_false((erased.is_live)())
  assert_false((erased.step_frame)())
  assert_eq(c.made, 0)
  assert_eq(steps.val, 0)
  // Wrong slot rejects type-safe unpack.
  let packed = slot_res.pack(c)
  assert_true(slot_other.unpack(packed) is None)
  // Dispatch lazily creates host once; host(slot_res) recovers the exact same instance.
  assert_true((erased.dispatch)("open", []) is Ok(Int(1)))
  assert_eq(c.made, 1)
  let recovered = erased.host(slot_res).unwrap()
  assert_eq(recovered.open, 1)
  active.val = true
  assert_true((erased.step_frame)())
  assert_eq(steps.val, 1)
  (erased.close)()
  assert_eq(c.open, 0)
}

///|
test "AnyMountedCap::to_dts, to_mbt_js_facade, and render_host_caps_dts support dotted namespaces" {
  let table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "com.acme.vision",
    version="0.9.0",
    [@CapTable.OpSpec::new("ping", ret=Bool, fn(_, _) { Ok(Bool(true)) })],
  )
  let erased = @CapMount.CapMount::new(table, make_host=fn() { () }).erase()
  assert_eq(erased.version, "0.9.0")
  assert_true(
    erased.to_dts().contains("export declare namespace com__acme__vision {"),
  )
  assert_true(
    erased
    .to_mbt_js_facade()
    .contains("pub extern \"js\" fn com__acme__vision_ping() -> Bool"),
  )
  let bundle_dts = @CapMount.render_host_caps_dts([erased])
  assert_true(bundle_dts.contains("export interface HostCaps {"))
  assert_true(
    bundle_dts.contains(
      "\"com.acme.vision\"?: typeof com__acme__vision | undefined;",
    ),
  )
}

///|
test "CapMount::def exposes stateless CapSchema without calling make_host and spawns isolated hosts" {
  let made = Ref(0)
  let slot : @CapMount.CapSlot[Ref[Int32]] = @CapMount.CapSlot::new(
    "com.acme.lazy",
  )
  let table : @CapTable.CapTable[Ref[Int32]] = @CapTable.CapTable::new(
    "com.acme.lazy",
    [
      @CapTable.OpSpec::new("inc", ret=Int, fn(h, _args) {
        h.val += 1
        Ok(Int(h.val))
      }),
    ],
  )
  let def = @CapMount.CapMount::new(table, make_host=fn() {
    made.val += 1
    Ref(0)
  }).def(slot~)
  assert_eq(made.val, 0)
  assert_eq(def.schema.ns, "com.acme.lazy")
  assert_eq(def.schema.op_names(), ["inc"])
  assert_true(
    def.schema.to_dts().contains("export declare namespace com__acme__lazy {"),
  )
  assert_eq(made.val, 0)

  let inst1 = def.instantiate()
  let inst2 = def.instantiate()
  assert_eq(made.val, 0)
  assert_eq((inst1.dispatch)("inc", []), Ok(Int(1)))
  assert_eq((inst1.dispatch)("inc", []), Ok(Int(2)))
  assert_eq((inst2.dispatch)("inc", []), Ok(Int(1)))
  assert_eq(made.val, 2)
  assert_eq(inst1.host(slot).unwrap().val, 2)
  assert_eq(inst2.host(slot).unwrap().val, 1)
}

///|
test "CapSchema::to_mbt_js_facade threads output_arg and ExtensionBag isolates typed tags" {
  let table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new("bag.facade", [
    @CapTable.OpSpec::new(
      "fill",
      args=[("offset", Opt(Int53)), ("dest", Bytes)],
      ret=Int,
      output_arg=1,
      fn(_, _) { Ok(Int(0)) },
    ),
  ])
  let def = @CapMount.CapMount::new(table, make_host=fn() { () }).def()
  let dts = def.schema.to_dts()
  assert_true(dts.contains("dest: Uint8Array): number;"))
  assert_true(dts.contains("@param offset Safe 53-bit integer"))
  let facade = def.schema.to_mbt_js_facade(zero_copy_input_bytes=false)
  assert_true(facade.contains("dest : FixedArray[Byte]"))
  assert_true(
    facade.contains("h[\"fill\"](__p0_ok ? __p0_v : undefined, __p1)"),
  )
  assert_false(facade.contains("new Uint8Array(__p1)"))

  let tag_str : @CapMount.ExtensionTag[String] = @CapMount.ExtensionTag::new(
    "views",
  )
  let tag_num : @CapMount.ExtensionTag[Int32] = @CapMount.ExtensionTag::new(
    "ports",
  )
  let bag1 = @CapMount.ExtensionBag::new()
  assert_true(bag1.is_empty())
  bag1.add(tag_str, "chart")
  bag1.add(tag_num, 42)
  let bag2 = @CapMount.ExtensionBag::new()
  bag2.add(tag_str, "video")
  let merged = bag1.copy()
  merged.merge(bag2)
  assert_eq(merged.length(), 3)
  assert_eq(bag1.get_all(tag_str), ["chart"])
  assert_eq(bag1.get_all(tag_num), [42])
  assert_eq(merged.get_all(tag_str), ["chart", "video"])
  assert_eq(merged.get_all(tag_num), [42])
  assert_eq(merged.get_first(tag_str), Some("chart"))
  bag2.merge(bag2)
  assert_eq(bag2.get_all(tag_str), ["video", "video"])
}
