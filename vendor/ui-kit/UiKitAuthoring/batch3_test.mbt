///|
/// P6a batch 3 & pure-Msg `with_kit_ctx` bridge verification.

///|
enum PureMsg {
  Clicked
  SlideAction
}

///|
struct PureModel {
  env_ref : @UiKitAuthoring.KitEnvRef
  clicks : Int32
  slide_clicks : Int32
  alert_open : @Reactive.Signal[Bool]
  term_lines : @Reactive.Signal[Array[@UiKitBehaviors.TerminalLine]]
  carousel_idx : @Reactive.Signal[Int32]
  scroll_y : @Reactive.Signal[Double]
  hover_open : @Reactive.Signal[Bool]
  menu_active : @Reactive.Signal[String]
  insp_expanded : @Reactive.Signal[Array[String]]
  coll_open : @Reactive.Signal[Bool]
  roller_val : @Reactive.Signal[Int32]
  log : Ref[Array[String]]
}

///|
let pure_content_key : @Ui.SlotKey[PureMsg] = @Ui.SlotKey::new()

///|
fn pure_app_view(model : PureModel) -> @Ui.ViewNode[PureMsg, @Ui.NoEnv] {
  @UiKitAuthoring.with_kit_ctx(content_key=pure_content_key, fn(h) {
    @Ui.ViewBuilder::make("ui:vstack").children([
      @UiKitAuthoring.button(
        h,
        "PureClick",
        on_press_msg=PureMsg::Clicked,
        msg_key=pure_content_key,
        class="extra-cls",
        testid="pure-btn",
      ),
      @UiKitAuthoring.alert_dialog(
        h,
        open=model.alert_open,
        title="Delete item?",
        description="Cannot be undone.",
        on_confirm=fn(_) { model.log.val.push("alert-confirm") },
        on_cancel=fn(_) { model.log.val.push("alert-cancel") },
        id="ad",
      ),
      @UiKitAuthoring.terminal_view(
        h,
        model.term_lines,
        on_command=fn(cmd, _) { model.log.val.push("term:" + cmd) },
        on_clear=fn(_) { model.log.val.push("term-clear") },
        id="term",
      ),
      @UiKitAuthoring.carousel(
        h,
        [
          @UiKitAuthoring.button(
            h,
            "SlideOneAction",
            on_press_msg=PureMsg::SlideAction,
            msg_key=pure_content_key,
            testid="slide-btn",
          ),
          @Ui.ViewNode::text("Slide 2"),
        ],
        active_index=model.carousel_idx,
        on_change=fn(idx, _) { model.log.val.push("car:\{idx}") },
        id="car",
        content_key=pure_content_key,
      ),
      @UiKitAuthoring.collapsing_header(
        h,
        "Inbox",
        model.scroll_y,
        subtitle="All caught up",
        id="chdr",
      ),
      @UiKitAuthoring.hover_card(
        h,
        open=model.hover_open,
        trigger=@Ui.ViewNode::text("HoverMe"),
        title="CardTitle",
        description="Details",
        id="hc",
        content_key=pure_content_key,
      ),
      @UiKitAuthoring.menu_bar(
        h,
        [
          @UiKitBehaviors.MenubarMenu::new("file", "File", [
            @UiKitBehaviors.menu_item("save", "Save", shortcut="Cmd+S"),
          ]),
        ],
        active_menu=model.menu_active,
        on_select=fn(item, _) { model.log.val.push("menu:" + item) },
        id="mb",
      ),
      @UiKitAuthoring.object_inspector(
        h,
        @UiKitBehaviors.ObjectValue::VObj([
          ("count", @UiKitBehaviors.ObjectValue::VNum(42.0)),
        ]),
        expanded=model.insp_expanded,
        id="insp",
      ),
      @UiKitAuthoring.collapsible(
        h,
        "Advanced",
        open=model.coll_open,
        content=@Ui.ViewNode::text("InnerSecret"),
        on_change=fn(v, _) { model.log.val.push("coll:\{v}") },
        id="coll",
        content_key=pure_content_key,
      ),
      @UiKitAuthoring.number_roller(h, model.roller_val, id="roll"),
    ])
  })
}

///|
fn make_pure_comp(
  init_model : PureModel,
) -> @Ui.UiComp[Unit, PureModel, PureMsg, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "PureBatch3App",
    init=fn(ctx) { ctx.set(init_model) },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        Clicked => ctx.set({ ..m, clicks: m.clicks + 1, })
        SlideAction => ctx.set({ ..m, slide_clicks: m.slide_clicks + 1, })
      }
    },
    shares=[
      @UiKitAuthoring.kit_env_share(fn(m : PureModel) { Some(m.env_ref) }),
    ],
    view=fn(_h, model) { pure_app_view(model) },
  )
}

///|
fn make_pure_model(env : @UiKitAuthoring.KitEnv) -> PureModel {
  {
    env_ref: @UiKitAuthoring.KitEnvRef::new(env),
    clicks: 0,
    slide_clicks: 0,
    alert_open: @Reactive.Signal::new(false),
    term_lines: @Reactive.Signal::new([
      @UiKitBehaviors.TerminalLine::new("boot ok"),
    ]),
    carousel_idx: @Reactive.Signal::new(0),
    scroll_y: @Reactive.Signal::new(0.0),
    hover_open: @Reactive.Signal::new(false),
    menu_active: @Reactive.Signal::new(""),
    insp_expanded: @Reactive.Signal::new(["$"]),
    coll_open: @Reactive.Signal::new(false),
    roller_val: @Reactive.Signal::new(42),
    log: Ref([]),
  }
}

///|
async test "with_kit_ctx reads shared KitEnv skin, updates reactively, and forwards on_press_msg" {
  let skin1 = @skin.Skin::new(
    "skin-v1",
    base=@tw.default_design_system(),
    parts=Map([("button.root.primary.md", "custom-btn-v1")]),
    palette=@skin.family_palette(@tw.SemanticFamily::Apple),
  )
  let skin2 = @skin.Skin::new(
    "skin-v2",
    base=@tw.default_design_system(),
    parts=Map([("button.root.primary.md", "custom-btn-v2")]),
    palette=@skin.family_palette(@tw.SemanticFamily::Apple),
  )
  let env = @UiKitAuthoring.builtin_env(skin1)
  let model = make_pure_model(env)
  let root = @UiTesting.mount_test_root(make_pure_comp(model), ())
  root.settle()
  assert_true(root.html().contains("custom-btn-v1"))
  assert_true(root.html().contains("extra-cls"))

  root.fire(@UiTesting.Locator::test_id("pure-btn"), "click")
  root.fire(@UiTesting.Locator::test_id("slide-btn"), "click")
  root.settle()
  assert_eq(root.model().clicks, 1)
  assert_eq(root.model().slide_clicks, 1)

  // Live skin update propagates through with_kit_ctx without remounting.
  ignore(env.skin.set(skin2))
  root.settle()
  assert_true(root.html().contains("custom-btn-v2"))
  root.dispose()
}

///|
async test "batch3: user events & agent actions across all 9 typed entries" {
  let env = @UiKitAuthoring.builtin_env(@skin.default_skin())
  let model = make_pure_model(env)
  let root = @UiTesting.mount_test_root(make_pure_comp(model), ())
  root.settle()

  // AlertDialog
  let ad = find_snap(env, "AlertDialog")
  assert_eq(env.agents.act(ad.id, "open"), Ok(Json::boolean(true)))
  root.settle()
  assert_true(root.text().contains("Delete item?"))
  root.fire(@UiTesting.Locator::test_id("ad-confirm"), "click")
  root.settle()
  assert_false(model.alert_open.peek())
  assert_true(model.log.val.contains("alert-confirm"))

  // TerminalView
  let term = find_snap(env, "TerminalView")
  assert_eq(
    env.agents.act(term.id, "submit_command", payload=Json::string("status")),
    Ok(Json::boolean(true)),
  )
  assert_true(model.log.val.contains("term:status"))
  root.fire(@UiTesting.Locator::test_id("term-clear"), "click")
  root.settle()
  assert_true(model.term_lines.peek().is_empty())
  assert_true(model.log.val.contains("term-clear"))

  // Carousel
  let car = find_snap(env, "Carousel")
  root.fire(@UiTesting.Locator::test_id("car-next"), "click")
  root.settle()
  assert_eq(model.carousel_idx.peek(), 1)
  assert_true(root.text().contains("Slide 2"))
  assert_eq(env.agents.act(car.id, "prev"), Ok(Json::number(0.0)))

  // HoverCard
  let hc = find_snap(env, "HoverCard")
  assert_eq(env.agents.act(hc.id, "open"), Ok(Json::boolean(true)))
  root.settle()
  assert_true(root.text().contains("CardTitle"))
  assert_eq(env.agents.act(hc.id, "close"), Ok(Json::boolean(false)))

  // MenuBar
  let mb = find_snap(env, "MenuBar")
  assert_eq(
    env.agents.act(mb.id, "open_menu", payload=Json::string("file")),
    Ok(Json::string("file")),
  )
  root.settle()
  assert_true(root.text().contains("Save"))
  assert_eq(
    env.agents.act(mb.id, "select", payload=Json::string("save")),
    Ok(Json::string("save")),
  )
  assert_true(model.log.val.contains("menu:save"))

  // ObjectInspector & Collapsible & NumberRoller
  let insp = find_snap(env, "ObjectInspector")
  assert_eq(
    env.agents.act(insp.id, "collapse", payload=Json::string("$")),
    Ok(Json::boolean(false)),
  )
  let coll = find_snap(env, "Collapsible")
  assert_eq(env.agents.act(coll.id, "toggle"), Ok(Json::boolean(true)))
  root.settle()
  assert_true(root.text().contains("InnerSecret"))
  assert_true(model.log.val.contains("coll:true"))

  let roll = find_snap(env, "NumberRoller")
  assert_eq(
    env.agents.act(roll.id, "set_value", payload=Json::number(123.0)),
    Ok(Json::number(123.0)),
  )
  assert_eq(model.roller_val.peek(), 123)
  root.dispose()
}

///|
async test "object_inspector settles without looping when passed freshly allocated VObj per view" {
  let env = @UiKitAuthoring.builtin_env(@skin.default_skin())
  let env_ref = @UiKitAuthoring.KitEnvRef::new(env)
  let renders = Ref(0)
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    "fresh-obj-insp",
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env_ref) })],
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, n) { ctx.set(ctx.model() + n) },
    view=fn(h, m) {
      renders.val += 1
      @Ui.ViewBuilder::make("ui:vstack").children([
        @UiKitAuthoring.button(
          h,
          "Bump:\{m}",
          on_press_msg=1,
          testid="fresh-insp-bump",
        ),
        @UiKitAuthoring.object_inspector(
          h,
          @UiKitBehaviors.ObjectValue::VObj([
            ("version", @UiKitBehaviors.ObjectValue::VStr("0.7.20")),
          ]),
          id="fresh-insp",
        ),
      ])
    },
  )
  let root = @UiTesting.mount_test_root(comp, ())
  root.settle()
  assert_true(root.text().contains("0.7.20"))
  let after_mount = renders.val
  assert_true(after_mount <= 6)
  root.fire(@UiTesting.Locator::test_id("fresh-insp-bump"), "click")
  root.settle()
  assert_true(root.text().contains("Bump:1"))
  assert_true(renders.val - after_mount <= 6)
  root.dispose()
}
