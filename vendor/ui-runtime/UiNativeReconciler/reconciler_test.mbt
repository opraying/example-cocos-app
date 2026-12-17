///|
priv struct DiffModel {
  title : String
  show_border : Bool
  items : Array[String]
}

///|
priv enum DiffMsg {
  SetTitle(String)
  ToggleBorder
  SetItems(Array[String])
  NoOp
}

///|
test "reconciler skips unchanged props, resets removed props, and uses LIS for minimal moves" {
  let mut next_id : Int32 = 1
  let mut creates : Int32 = 0
  let mut destroys : Int32 = 0
  let mut inserts : Int32 = 0
  let mut prop_writes : Int32 = 0
  let children_map : Map[Int32, Array[Int32]] = Map([(0, [])])
  let parent_map : Map[Int32, Int32] = Map([])
  let props_map : Map[Int32, Map[String, @UiNativeReconciler.NativeProp]] = Map([
      (0, Map([])),
    ],
  )

  fn unlink(id : Int32) -> Unit {
    match parent_map.get(id) {
      Some(pid) => {
        match children_map.get(pid) {
          Some(arr) =>
            for i in 0..<arr.length() {
              if arr[i] == id {
                ignore(arr.remove(i))
                break
              }
            }
          None => ()
        }
        parent_map.remove(id)
      }
      None => ()
    }
  }

  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      creates += 1
      children_map[id] = []
      props_map[id] = Map([])
      id
    },
    insert_before=fn(parent, child, before) {
      inserts += 1
      unlink(child)
      let arr = children_map.get(parent).unwrap()
      let mut idx = arr.length()
      match before {
        Some(anchor) =>
          for i in 0..<arr.length() {
            if arr[i] == anchor {
              idx = i
              break
            }
          }
        None => ()
      }
      arr.insert(idx, child)
      parent_map[child] = parent
    },
    detach_node=fn(id) { unlink(id) },
    destroy_node=fn(id) {
      unlink(id)
      destroys += 1
      children_map.remove(id)
      props_map.remove(id)
    },
    set_prop=fn(id, prop) {
      prop_writes += 1
      match props_map.get(id) {
        Some(m) => m[prop.key()] = prop
        None => ()
      }
    },
    set_listener=fn(_id, _cb) { () },
  )

  let comp : @Ui.UiComp[Unit, DiffModel, DiffMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "DiffTest",
    init=fn(ctx) {
      ctx.set({
        title: "Hello",
        show_border: true,
        items: ["a", "b", "c", "d"],
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        SetTitle(t) => ctx.set({ ..m, title: t, })
        ToggleBorder => ctx.set({ ..m, show_border: !m.show_border, })
        SetItems(xs) => ctx.set({ ..m, items: xs, })
        NoOp => ctx.set({ ..m, })
      }
    },
    view=fn(_ctx, m) {
      let row_nodes : Array[@Ui.ViewNode[DiffMsg, @Ui.NoEnv]] = []
      for item in m.items {
        row_nodes.push(@UiNative.label(item, key=item))
      }
      @UiNative.vstack(
        spacing=8.0,
        border?=if m.show_border { Some(true) } else { None },
        [
          @UiNative.label(m.title, key="title"),
          @Ui.ViewNode::fragment(row_nodes),
        ],
      )
    },
  )

  let root = @UiNativeReconciler.mount_root(host, comp, ())
  let vstack_id = children_map.get(0).unwrap()[0]
  let initial_kids = children_map.get(vstack_id).unwrap().copy()
  // [title, a, b, c, d]
  assert_eq(initial_kids.length(), 5)
  assert_eq(props_map.get(vstack_id).unwrap().get("border"), Some(Border(true)))

  // 1. Re-rendering with no prop changes performs 0 set_prop and 0 inserts.
  creates = 0
  destroys = 0
  inserts = 0
  prop_writes = 0
  root.send(NoOp)
  assert_eq(creates, 0)
  assert_eq(destroys, 0)
  assert_eq(inserts, 0)
  assert_eq(prop_writes, 0)

  // 2. Updating only title writes exactly 1 prop.
  root.send(SetTitle("Updated"))
  assert_eq(prop_writes, 1)
  assert_eq(
    props_map.get(initial_kids[0]).unwrap().get("text"),
    Some(Text("Updated")),
  )

  // 3. Removing optional `border` resets it to `Border(false)`.
  prop_writes = 0
  root.send(ToggleBorder)
  assert_eq(prop_writes, 1)
  assert_eq(
    props_map.get(vstack_id).unwrap().get("border"),
    Some(Border(false)),
  )

  // 4. Rotating ["a","b","c","d"] -> ["d","a","b","c"] moves ONLY `d` (1 insert_before, 0 creates, 0 destroys)!
  creates = 0
  destroys = 0
  inserts = 0
  prop_writes = 0
  root.send(SetItems(["d", "a", "b", "c"]))
  assert_eq(creates, 0)
  assert_eq(destroys, 0)
  assert_eq(inserts, 1)
  assert_eq(prop_writes, 0)
  let after_rotate = children_map.get(vstack_id).unwrap()
  assert_eq(after_rotate, [
    initial_kids[0],
    initial_kids[4],
    initial_kids[1],
    initial_kids[2],
    initial_kids[3],
  ])

  // 5. Dispose destroys all created nodes cleanly.
  destroys = 0
  root.dispose()
  assert_eq(destroys, 6) // vstack + 5 labels
  assert_eq(children_map.get(0).unwrap().length(), 0)
}

///|
test "schedule_flush coalesces multiple dirty notifications" {
  let pending : Array[() -> Unit] = []
  let mut commits : Int32 = 0
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_k) { 1 },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(_n, _p) { () },
    set_listener=fn(_n, _l) { () },
    schedule_flush=fn(cb) { pending.push(cb) },
    commit=fn() { commits += 1 },
  )
  let sig = @Ui.Signal::new(0)
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "SchedTest",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) { ctx.set(msg) },
    view=fn(_ctx, m) { @UiNative.label("v=\{m}") },
    subscriptions=fn(_m, _p) {
      [@Ui.SubItem::from_signal("sig", sig, fn(v) { v })]
    },
  )
  let root = @UiNativeReconciler.mount_root(host, comp, ())
  assert_eq(commits, 1)
  commits = 0
  ignore(sig.set(1))
  ignore(sig.set(2))
  root.send(3)
  // Only one flush callback was scheduled despite multiple dirty notifications.
  assert_eq(pending.length(), 1)
  assert_eq(commits, 0)
  assert_eq(root.model(), 3)
  pending[0]()
  assert_eq(commits, 1)
  root.dispose()
}

///|
test "zero-VDOM dyn_label, dyn_progress, bind_color, bind_disabled, and RDynText patch in O(1) with zero leaks" {
  let g = @Ui.Graph::new()
  let fps_sig = g.signal("60fps")
  let pct_sig = g.signal(0.25)
  let tone_sig = g.signal(@UiNative.ColorToken::Primary)
  let disabled_sig = g.signal(false)
  let base_slots = g.topology().slots().0

  let mut next_id : Int32 = 1
  let props_map : Map[Int32, Map[String, @UiNativeReconciler.NativeProp]] = Map([],
  )
  let testid_map : Map[String, Int32] = Map([])
  let mut creates : Int32 = 0
  let mut destroys : Int32 = 0
  let mut inserts : Int32 = 0
  let mut prop_writes : Int32 = 0
  let mut commits : Int32 = 0
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      creates += 1
      props_map[id] = Map([])
      id
    },
    insert_before=fn(_p, _c, _b) { inserts += 1 },
    detach_node=fn(_n) { () },
    destroy_node=fn(n) {
      destroys += 1
      props_map.remove(n)
    },
    set_prop=fn(n, p) {
      prop_writes += 1
      match p {
        TestId(tid) => testid_map[tid] = n
        _ => ()
      }
      match props_map.get(n) {
        Some(m) => m[p.key()] = p
        None => ()
      }
    },
    set_listener=fn(_n, _l) { () },
    commit=fn() { commits += 1 },
  )

  let view_renders = Ref(0)
  let comp : @Ui.UiComp[Unit, Int32, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "HudNative",
    init=fn(ctx) { ctx.set(1) },
    update=fn(ctx, _) { ctx.set(ctx.model() + 1) },
    model_codec=@Ui.Codec::json(),
    view=fn(h, _m) {
      view_renders.val += 1
      @UiNative.vstack([
        @UiNative.bind_color(
          @UiNative.dyn_label(fn() { fps_sig.get() }, testid="hud-fps"),
          fn() { tone_sig.get() },
        ),
        @UiNative.dyn_progress(fn() { pct_sig.get() }, testid="hud-prog"),
        @UiNative.bind_disabled(
          @UiNative.button("Go", on_press=(), testid="hud-btn"),
          fn() { disabled_sig.get() },
        ),
        h.dyn_text(fn() { "raw:" + fps_sig.get() }),
      ])
    },
  )

  let root = @UiNativeReconciler.mount_root(host, comp, (), graph=g)
  assert_eq(view_renders.val, 1)
  assert_eq(commits, 1)
  let fps_id = testid_map.get("hud-fps").unwrap()
  let prog_id = testid_map.get("hud-prog").unwrap()
  let btn_id = testid_map.get("hud-btn").unwrap()
  assert_eq(props_map.get(fps_id).unwrap().get("text"), Some(Text("60fps")))
  assert_eq(
    props_map.get(prog_id).unwrap().get("num_value"),
    Some(NumValue(0.25)),
  )
  assert_eq(
    props_map.get(btn_id).unwrap().get("disabled"),
    Some(Disabled(false)),
  )

  // Drive 50 rapid signal updates bypassing VDOM completely!
  creates = 0
  destroys = 0
  inserts = 0
  prop_writes = 0
  commits = 0
  for i in 1..<=50 {
    ignore(fps_sig.set(i.to_string() + "fps"))
    ignore(pct_sig.set(i.to_double() / 50.0))
  }
  // Batch multiple property writes cleanly
  g.batch(fn() {
    ignore(tone_sig.set(@UiNative.ColorToken::Accent))
    ignore(disabled_sig.set(true))
  })

  assert_eq(view_renders.val, 1)
  assert_eq(creates, 0)
  assert_eq(destroys, 0)
  assert_eq(inserts, 0)
  assert_eq(props_map.get(fps_id).unwrap().get("text"), Some(Text("50fps")))
  assert_eq(
    props_map.get(fps_id).unwrap().get("color"),
    Some(Color(@UiNative.ColorToken::Accent)),
  )
  assert_eq(
    props_map.get(prog_id).unwrap().get("num_value"),
    Some(NumValue(1.0)),
  )
  assert_eq(
    props_map.get(btn_id).unwrap().get("disabled"),
    Some(Disabled(true)),
  )
  assert_true(prop_writes >= 102)
  assert_true(commits >= 50)

  // State snapshot hot-reload rebinds dynamic owners cleanly without leaking old observers
  let snap = root.export_state_json()
  root.reload_state_json(snap)
  assert_eq(view_renders.val, 2)
  ignore(fps_sig.set("120fps"))
  assert_eq(props_map.get(fps_id).unwrap().get("text"), Some(Text("120fps")))
  assert_eq(view_renders.val, 2)

  // Dispose reclaims every single reactive slot allocated on graph `g`
  root.dispose()
  assert_eq(g.topology().slots().0, base_slots)
}

///|
test "P0-3: removing last class resets visuals/layout/tracked_states and styled parent preserves unstyled child" {
  let mut next_id : Int32 = 1
  let testid_map : Map[String, Int32] = Map([])
  let visuals_map : Map[Int32, @FabricStyle.NodeVisuals] = Map([])
  let visuals_calls : Map[Int32, Int32] = Map([])
  let layouts_map : Map[Int32, @Taffy.LayoutStyle?] = Map([])
  let tracked_map : Map[Int32, UInt32] = Map([])
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(n, p) {
      match p {
        TestId(tid) => testid_map[tid] = n
        _ => ()
      }
    },
    set_listener=fn(_n, _l) { () },
    apply_visuals=fn(n, vis, _patch) {
      visuals_map[n] = vis
      visuals_calls[n] = visuals_calls.get(n).unwrap_or(0) + 1
    },
    apply_layout=fn(n, layout) { layouts_map[n] = layout },
    set_tracked_states=fn(n, mask) { tracked_map[n] = mask },
    engine_layout=true,
  )

  let comp : @Ui.UiComp[Unit, Bool, Bool, @Ui.NoEnv] = @Ui.UiComp::make(
    "StyleResetComp",
    init=fn(ctx) { ctx.set(true) },
    update=fn(ctx, next) { ctx.set(next) },
    view=fn(_ctx, styled) {
      @UiNative.vstack(
        class=if styled {
          "p-4 bg-blue-500 hover:bg-red-500 text-red-500"
        } else {
          ""
        },
        testid="parent",
        [
          @UiNative.hstack(
            surface=@UiNative.SurfaceToken::Card,
            border=true,
            testid="legacy-card",
            [@UiNative.label("Inherited text", testid="child-lbl")],
          ),
        ],
      )
    },
  )

  let root = @UiNativeReconciler.mount_root(host, comp, ())
  let parent_id = testid_map.get("parent").unwrap()
  let card_id = testid_map.get("legacy-card").unwrap()
  let lbl_id = testid_map.get("child-lbl").unwrap()

  // Styled parent gets visuals, layout, and hover tracking.
  assert_true(visuals_map.get(parent_id).unwrap().view.background.a() > 0)
  // With engine layout the kernel keeps container layout styles to itself
  // (ui-host 0.1.19: only text-like kinds and custom views get apply_layout).
  assert_true(layouts_map.get(parent_id) is None)
  assert_true(
    (
      tracked_map.get(parent_id).unwrap_or(0U) &
      @UiNativeReconciler.TRACKED_STATE_HOVERED
    ) !=
    0U,
  )
  // Unstyled legacy card must NOT be clobbered by parent's class="...".
  assert_eq(visuals_calls.get(card_id).unwrap_or(0), 0)
  // Bare child Label still inherits parent's text-red-500.
  assert_true(visuals_map.get(lbl_id).unwrap().text.color.a() > 0)

  // Removing class on parent resets its visuals, layout, and tracked_states cleanly.
  root.send(false)
  assert_eq(visuals_map.get(parent_id).unwrap().view.background.a(), 0)
  assert_true(layouts_map.get(parent_id) is None)
  assert_eq(tracked_map.get(parent_id).unwrap_or(0U), 0U)
  root.dispose()
}

///|
test "P0-3: Tailwind padding and gap apply on Scroll sub-layout pass" {
  let mut next_id : Int32 = 1
  let testid_map : Map[String, Int32] = Map([])
  let frames : Map[Int32, (Double, Double, Double, Double)] = Map([])
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(n, p) {
      match p {
        TestId(tid) => testid_map[tid] = n
        _ => ()
      }
    },
    set_listener=fn(_n, _l) { () },
    viewport_size=fn() { (400.0, 300.0, 1.0) },
    set_frame=fn(n, x, y, w, h) { frames[n] = (x, y, w, h) },
    engine_layout=true,
  )
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "ScrollTwLayout",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_ctx, _) {
      @UiNative.scroll(class="w-[400] h-[300] p-4 gap-3", testid="sc", [
        @UiNative.box(class="w-[100] h-[20]", testid="item-a", []),
        @UiNative.box(class="w-[100] h-[20]", testid="item-b", []),
      ])
    },
  )
  let root = @UiNativeReconciler.mount_root(host, comp, ())
  let a_id = testid_map.get("item-a").unwrap()
  let b_id = testid_map.get("item-b").unwrap()
  let fa = frames.get(a_id).unwrap()
  let fb = frames.get(b_id).unwrap()
  assert_eq(fa.0, 16.0)
  assert_eq(fa.1, 16.0)
  assert_eq(fb.1, 48.0) // 16px pad + 20px item-a + 12px gap-3
  root.dispose()
}

///|
test "display block preserves vertical block formatting even with flex-row" {
  let mut next_id : Int32 = 1
  let testid_map : Map[String, Int32] = Map([])
  let frames : Map[Int32, (Double, Double, Double, Double)] = Map([])
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(n, p) {
      match p {
        TestId(tid) => testid_map[tid] = n
        _ => ()
      }
    },
    set_listener=fn(_n, _l) { () },
    viewport_size=fn() { (400.0, 300.0, 1.0) },
    set_frame=fn(n, x, y, w, h) { frames[n] = (x, y, w, h) },
    engine_layout=true,
  )
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "BlockFormattingComp",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(_ctx, _) {
      @UiNative.box(class="block flex-row w-[300]", testid="blk", [
        @UiNative.box(class="w-[50] h-[20]", testid="item-a", []),
        @UiNative.box(class="w-[50] h-[20]", testid="item-b", []),
      ])
    },
  )
  let root = @UiNativeReconciler.mount_root(host, comp, ())
  let blk = frames.get(testid_map.get("blk").unwrap()).unwrap()
  let fb = frames.get(testid_map.get("item-b").unwrap()).unwrap()
  assert_eq(fb.0, 0.0)
  assert_eq(fb.1, 20.0)
  assert_eq(blk.3, 40.0)
  root.dispose()
}

///|
test "retargeted LayoutAnimation starts from in-flight interpolated frame" {
  let mut next_id : Int32 = 1
  let testid_map : Map[String, Int32] = Map([])
  let frames : Map[Int32, (Double, Double, Double, Double)] = Map([])
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(n, p) {
      match p {
        TestId(tid) => testid_map[tid] = n
        _ => ()
      }
    },
    set_listener=fn(_n, _l) { () },
    viewport_size=fn() { (400.0, 300.0, 1.0) },
    set_frame=fn(n, x, y, w, h) { frames[n] = (x, y, w, h) },
    engine_layout=true,
  )
  let comp : @Ui.UiComp[Unit, Double, Double, @Ui.NoEnv] = @Ui.UiComp::make(
    "RetargetAnimComp",
    init=fn(ctx) { ctx.set(0.0) },
    update=fn(ctx, y) {
      ctx
      .set(y)
      .run_one(
        @UiNative.configure_next_layout_animation(
          @UiNative.LayoutAnimationConfig::linear(duration_ms=100.0),
        ),
      )
    },
    view=fn(_ctx, y) {
      let yi = y.to_int()
      @UiNative.zstack(width=400.0, height=300.0, [
        @UiNative.vstack(
          width=100.0,
          height=20.0,
          class="absolute left-[0px] top-[\{yi}px]",
          key="mover",
          testid="mover",
          [],
        ),
      ])
    },
  )
  let root = @UiNativeReconciler.mount_root(host, comp, ())
  let id = testid_map.get("mover").unwrap()
  assert_eq(frames.get(id).unwrap().1, 0.0)

  // Start animating 0 -> 100 over 100ms, advance halfway to y=50.
  root.send(100.0)
  root.flush()
  assert_true(root.advance_frame_ms(50.0))
  assert_eq(frames.get(id).unwrap().1, 50.0)

  // Reverse back to 0 mid-flight: after 50ms of 100ms, should be at 25 (not 50 from 100->0).
  root.send(0.0)
  root.flush()
  assert_true(root.advance_frame_ms(50.0))
  assert_eq(frames.get(id).unwrap().1, 25.0)
  assert_false(root.advance_frame_ms(50.0))
  assert_eq(frames.get(id).unwrap().1, 0.0)
  root.dispose()
}

///|
test "style_pass inherits leading/transform/tracking to unstyled child and resolves rich_text runs" {
  let mut next_id : Int32 = 1
  let props_map : Map[Int32, Map[String, @UiNativeReconciler.NativeProp]] = Map([
      (0, Map([])),
    ],
  )
  let visuals_map : Map[Int32, @FabricStyle.NodeVisuals] = Map([])
  let testid_map : Map[String, Int32] = Map([])
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id
      next_id += 1
      props_map[id] = Map([])
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_id) { () },
    destroy_node=fn(id) {
      props_map.remove(id)
      visuals_map.remove(id)
    },
    set_prop=fn(id, prop) {
      match props_map.get(id) {
        Some(m) => m[prop.key()] = prop
        None => ()
      }
      match prop {
        TestId(s) => testid_map[s] = id
        _ => ()
      }
    },
    set_listener=fn(_id, _cb) { () },
    apply_visuals=fn(id, vis, _patch) { visuals_map[id] = vis },
  )
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "InheritRichTest",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, m) { ctx.set(m) },
    view=fn(_ctx, _m) {
      @UiNative.box(
        class="flex flex-col leading-[22px] uppercase tracking-wider",
        [
          @UiNative.label("Plan", testid="inh-lbl"),
          @UiNative.rich_text(
            [
              @UiNative.text_run("Add "),
              @UiNative.text_run("solve_fill", class="font-mono text-xs"),
            ],
            class="text-sm text-muted-foreground line-through",
            testid="rich-p",
          ),
        ],
      )
    },
  )
  let root = @UiNativeReconciler.mount_root(host, comp, ())
  let inh_id = testid_map.get("inh-lbl").unwrap()
  let inh_vis = visuals_map.get(inh_id).unwrap()
  assert_eq(inh_vis.text.line_height, 22.0)
  assert_eq(inh_vis.text.text_transform, 1)
  assert_true(inh_vis.text.letter_spacing > 0.0)

  let rich_id = testid_map.get("rich-p").unwrap()
  let rich_props = props_map.get(rich_id).unwrap()
  guard rich_props.get("custom:__rich_resolved")
    is Some(CustomProp("__rich_resolved", Str(encoded))) else {
    fail("expected __rich_resolved custom prop")
  }
  let resolved_runs = @UiNative.decode_resolved_rich_runs(encoded)
  assert_eq(resolved_runs.length(), 2)
  assert_eq(resolved_runs[0].font_size, 14.0)
  assert_eq(resolved_runs[0].decoration, 2)
  assert_eq(resolved_runs[1].font_size, 12.0)
  assert_eq(resolved_runs[1].decoration, 2)
  assert_true(!resolved_runs[1].font_family.is_empty())
  root.dispose()
}

///|
test "needs_flush tracks pending renders and a stale scheduled flush is a no-op" {
  let pending : Array[() -> Unit] = []
  let mut renders : Int32 = 0
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_k) { 1 },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(_n, _p) { () },
    set_listener=fn(_n, _l) { () },
    schedule_flush=fn(cb) { pending.push(cb) },
    commit=fn() { () },
  )
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "NeedsFlush",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) { ctx.set(msg) },
    view=fn(_ctx, m) {
      renders += 1
      @UiNative.label("v=\{m}")
    },
  )
  let root = @UiNativeReconciler.mount_root(host, comp, ())
  assert_false(root.needs_flush())
  let after_mount = renders
  root.send(1)
  assert_true(root.needs_flush())
  assert_eq(pending.length(), 1)
  // The host flushes in its own frame before the scheduled callback runs.
  root.flush()
  assert_false(root.needs_flush())
  assert_eq(renders, after_mount + 1)
  pending[0]()
  assert_eq(renders, after_mount + 1)
  assert_eq(root.model(), 1)
  root.dispose()
}

///|
test "idle flush skips render/commit and auto_flush=false signal flush skips VDOM re-render" {
  let graph = @Reactive.Graph::new()
  let sig_text = graph.signal("init")
  let pending : Array[() -> Unit] = []
  let mut renders : Int32 = 0
  let mut commits : Int32 = 0
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_k) { 1 },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(_n, _p) { () },
    set_listener=fn(_n, _l) { () },
    schedule_flush=fn(cb) { pending.push(cb) },
    commit=fn() { commits += 1 },
  )
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "IdleSkip",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) { ctx.set(msg) },
    view=fn(_ctx, m) {
      renders += 1
      @UiNative.vstack([
        @UiNative.label("m=\{m}"),
        @UiNative.dyn_label(fn() { sig_text.get() }),
      ])
    },
  )
  let root = @UiNativeReconciler.mount_root(
    host,
    comp,
    (),
    graph~,
    auto_flush=false,
  )
  let renders_after_mount = renders
  let commits_after_mount = commits

  // Idle flush when nothing is dirty must not render or commit.
  root.flush()
  root.flush()
  assert_eq(renders, renders_after_mount)
  assert_eq(commits, commits_after_mount)

  // Reactive dyn_label update with auto_flush=false flushes patches without VDOM re-render.
  ignore(sig_text.set("updated"))
  assert_true(root.needs_flush())
  assert_eq(pending.length(), 1)
  pending[0]()
  assert_false(root.needs_flush())
  assert_eq(renders, renders_after_mount)
  assert_eq(commits, commits_after_mount + 1)

  // reload_state_json still renders even when dirty was false; the same state
  // changes nothing on the host, so the kernel skips the commit (ui-host 0.1.19).
  let snap = root.export_state_json()
  root.reload_state_json(snap)
  assert_eq(renders, renders_after_mount + 1)
  assert_eq(commits, commits_after_mount + 1)
  root.dispose()
}

///|
test "custom view controlled_props reverts unaccepted native ChangeBool back to model value" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=200.0,
  )
  let emit_ref : Ref[((@UiHostCore.HostEvent) -> Unit)?] = { val: None, }
  let applied : Array[Bool] = []
  let spec = @UiHostCore.HostCustomViewSpec::make(
    create=fn() { mock.alloc_custom_node("ctrl_switch") },
    attach=fn(_node, emit) { emit_ref.val = Some(emit) },
    set_prop=fn(_node, prop) {
      match prop {
        Checked(b) | CustomProp("checked", Bool(b)) => applied.push(b)
        _ => ()
      }
    },
    controlled_props=["checked"],
  )
  let comp : @Ui.UiComp[Unit, Bool, Bool, @Ui.NoEnv] = @Ui.UiComp::make(
    "ControlledCustom",
    init=fn(ctx) { ctx.set(false) },
    // Reject native updates intentionally (model stays false).
    update=fn(ctx, _msg) { ctx.set(false) },
    view=fn(_h, checked) {
      @Ui.ViewBuilder::make("ui:custom:ctrl_switch")
      .prop_bool("checked", checked)
      .prop_str("testid", "ctrl-sw")
      .to_node()
    },
  )
  let root = @UiNativeReconciler.mount_root_host(mock.host_ops(), comp, (), setup_session=fn(
    sess,
  ) {
    @UiHost.define_native_component(mock, Some(sess), "ctrl_switch", spec)
  })
  root.flush()
  assert_eq(applied, [false])
  emit_ref.val.unwrap()(ChangeBool(true))
  root.flush()
  // Parent rejected ChangeBool(true) -> reconciler reverted the custom node back to false.
  assert_eq(applied, [false, false])
  root.dispose()
}

///|
test "custom view controlled_props reverts custom:* num/value props on ChangeNum, Edit, and matching Custom events" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=200.0,
  )
  let picker_emit : Ref[((@UiHostCore.HostEvent) -> Unit)?] = { val: None, }
  let applied_dates : Array[Double] = []
  let hover_events : Array[String] = []
  let picker_spec = @UiHostCore.HostCustomViewSpec::make(
    create=fn() { mock.alloc_custom_node("date_box") },
    attach=fn(_node, emit) { picker_emit.val = Some(emit) },
    set_prop=fn(_node, prop) {
      match prop {
        CustomProp("date_ms", Num(ms)) => applied_dates.push(ms)
        _ => ()
      }
    },
    controlled_props=["date_ms"],
  )
  let picker_comp : @Ui.UiComp[Unit, Double, Double, @Ui.NoEnv] = @Ui.UiComp::make(
    "ControlledDateBox",
    init=fn(ctx) { ctx.set(1000.0) },
    // Reject updates: keep model fixed at 1000.0.
    update=fn(ctx, _msg) { ctx.set(1000.0) },
    view=fn(_h, ms) {
      @Ui.ViewBuilder::make("ui:custom:date_box")
      .prop_num("date_ms", ms)
      .on_with("hover", fn(ev) {
        hover_events.push(ev.value())
        None
      })
      .to_node()
    },
  )
  let root1 = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    picker_comp,
    (),
    setup_session=fn(sess) {
      @UiHost.define_native_component(mock, Some(sess), "date_box", picker_spec)
    },
  )
  root1.flush()
  assert_eq(applied_dates, [1000.0])
  // Native ChangeNum rolls back custom:date_ms back to 1000.0.
  picker_emit.val.unwrap()(ChangeNum(2000.0))
  root1.flush()
  assert_eq(applied_dates, [1000.0, 1000.0])
  // Named Custom("date_ms", [Num(3000.0)]) also rolls back custom:date_ms to 1000.0.
  picker_emit.val.unwrap()(Custom("date_ms", [Num(3000.0)]))
  root1.flush()
  assert_eq(applied_dates, [1000.0, 1000.0, 1000.0])
  // Unrelated Custom("hover", [Bool(true)]) dispatches normally without touching date_ms.
  picker_emit.val.unwrap()(Custom("hover", [Bool(true)]))
  root1.flush()
  assert_eq(hover_events, ["true"])
  assert_eq(applied_dates, [1000.0, 1000.0, 1000.0])
  root1.dispose()

  // Custom view storing "value" as CustomProp("value", Num(5.0)) -> rolls back on ChangeNum and Edit.
  let box_emit : Ref[((@UiHostCore.HostEvent) -> Unit)?] = { val: None, }
  let applied_vals : Array[String] = []
  let box_spec = @UiHostCore.HostCustomViewSpec::make(
    create=fn() { mock.alloc_custom_node("num_box") },
    attach=fn(_node, emit) { box_emit.val = Some(emit) },
    set_prop=fn(_node, prop) {
      match prop {
        CustomProp("value", Num(n)) => applied_vals.push("num:\{n}")
        CustomProp("value", Str(s)) => applied_vals.push("str:\{s}")
        Value(s) => applied_vals.push("builtin:\{s}")
        _ => ()
      }
    },
    controlled_props=["value"],
  )
  let box_comp : @Ui.UiComp[Unit, Double, Double, @Ui.NoEnv] = @Ui.UiComp::make(
    "ControlledNumBox",
    init=fn(ctx) { ctx.set(5.0) },
    update=fn(ctx, _msg) { ctx.set(5.0) },
    view=fn(_h, v) {
      @Ui.ViewBuilder::make("ui:custom:num_box").prop_num("value", v).to_node()
    },
  )
  let root2 = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    box_comp,
    (),
    setup_session=fn(sess) {
      @UiHost.define_native_component(mock, Some(sess), "num_box", box_spec)
    },
  )
  root2.flush()
  assert_eq(applied_vals, ["num:5"])
  box_emit.val.unwrap()(ChangeNum(6.0))
  root2.flush()
  assert_eq(applied_vals, ["num:5", "num:5"])
  box_emit.val.unwrap()(Edit("9"))
  root2.flush()
  assert_eq(applied_vals, ["num:5", "num:5", "num:5"])
  root2.dispose()

  // Multiple same-type controlled props ("min_zoom", "max_zoom"): unnamed ChangeNum must not
  // guess the first prop, while named Custom("max_zoom", [Num(...)]) rolls back max_zoom accurately.
  let multi_emit : Ref[((@UiHostCore.HostEvent) -> Unit)?] = { val: None, }
  let applied_mins : Array[Double] = []
  let applied_maxs : Array[Double] = []
  let multi_spec = @UiHostCore.HostCustomViewSpec::make(
    create=fn() { mock.alloc_custom_node("zoom_range") },
    attach=fn(_node, emit) { multi_emit.val = Some(emit) },
    set_prop=fn(_node, prop) {
      match prop {
        CustomProp("min_zoom", Num(v)) => applied_mins.push(v)
        CustomProp("max_zoom", Num(v)) => applied_maxs.push(v)
        _ => ()
      }
    },
    controlled_props=["min_zoom", "max_zoom"],
  )
  let range_comp : @Ui.UiComp[Unit, (Double, Double), Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "MultiNumControlled",
    init=fn(ctx) { ctx.set((1.0, 4.0)) },
    update=fn(ctx, _msg) { ctx.set((1.0, 4.0)) },
    view=fn(_h, pair) {
      @Ui.ViewBuilder::make("ui:custom:zoom_range")
      .prop_num("min_zoom", pair.0)
      .prop_num("max_zoom", pair.1)
      .to_node()
    },
  )
  let root3 = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    range_comp,
    (),
    setup_session=fn(sess) {
      @UiHost.define_native_component(
        mock,
        Some(sess),
        "zoom_range",
        multi_spec,
      )
    },
  )
  root3.flush()
  assert_eq((applied_mins, applied_maxs), ([1.0], [4.0]))
  // Ambiguous unnamed ChangeNum does NOT falsely roll back min_zoom.
  multi_emit.val.unwrap()(ChangeNum(9.0))
  root3.flush()
  assert_eq((applied_mins, applied_maxs), ([1.0], [4.0]))
  // Disambiguated named Custom("max_zoom", [Num(9.0)]) rolls back max_zoom accurately.
  multi_emit.val.unwrap()(Custom("max_zoom", [Num(9.0)]))
  root3.flush()
  assert_eq((applied_mins, applied_maxs), ([1.0], [4.0, 4.0]))
  root3.dispose()
}

///|
test "controlled SearchField edit with async schedule_flush never reverts accepted input" {
  let applied_vals : Array[String] = []
  let listener_ref : Ref[((@UiHostCore.HostEvent) -> Unit)?] = Ref(None)
  let pending : Array[() -> Unit] = []
  let mut next_id : Int32 = 1
  let host : @UiNativeReconciler.HostOps[Int32] = @UiNativeReconciler.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_k) {
      let id = next_id
      next_id += 1
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_n) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(_n, p) {
      match p {
        Value(v) => applied_vals.push(v)
        _ => ()
      }
    },
    set_listener=fn(n, cb) { if n != 0 { listener_ref.val = cb } },
    schedule_flush=fn(cb) { pending.push(cb) },
  )
  let comp : @Ui.UiComp[Unit, String, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "ControlledInputNoRevert",
    init=fn(ctx) { ctx.set("") },
    update=fn(ctx, msg) { ctx.set(msg) },
    view=fn(_ctx, q) {
      @UiNative.search_field(value=q, placeholder="Search", on_edit=fn(v) { v })
    },
  )
  let root = @UiNativeReconciler.mount_root(host, comp, ())
  assert_eq(applied_vals, [""])
  // Typing "a" -> "ab" -> "abc" must NEVER revert to "" / "a" / "ab" (no cursor clamp ping-pong)!
  let emit = listener_ref.val.unwrap()
  emit(Edit("a"))
  emit(Edit("ab"))
  emit(Edit("abc"))
  assert_eq(root.model(), "abc")
  assert_eq(applied_vals, ["", "a", "ab", "abc"])
  root.dispose()
}
